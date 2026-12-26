#!/bin/bash
#SBATCH -J procapnet_03_filter_atac
#SBATCH -N 1
#SBATCH -c 4
#SBATCH --mem=16G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.03.%j.out
#SBATCH -e slurm.03.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 03 — Remove ATAC peaks that overlap transcribed sites
#
# OPTIONAL: only needed if you are going to train with 05b.
#
# Input:  {PREFIX}.merged_peaks.bed.gz (step 02) and your ATAC peaks
# Output: {PREFIX}.atac_background.bed.gz
#
# Submit with:  sbatch 03_filter_atac.sh
# =============================================================================

set -euo pipefail

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
if [[ ! -f "${PIPELINE_DIR}/config.sh" && -n "${SLURM_SUBMIT_DIR:-}" ]]; then
    PIPELINE_DIR="$SLURM_SUBMIT_DIR"
fi
# shellcheck source=config.sh
source "${PIPELINE_DIR}/config.sh"

# =============================================================================
# USER INPUTS — edit this section
# =============================================================================
ATAC_PEAKS="/path/to/atac_peaks.bed.gz"   # ATAC-seq peaks, gzipped BED
WINDOW=500                                # bp either side of a csRNA peak centre to protect
MERGE_DIST=100                            # merge surviving ATAC peaks closer than this
# =============================================================================

require_file "$ATAC_PEAKS" "ATAC peaks"

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd bedtools

ATAC_PEAKS="$(cd "$(dirname "$ATAC_PEAKS")" && pwd)/$(basename "$ATAC_PEAKS")"
enter_workdir

CSRNA_PEAKS="${PREFIX}.merged_peaks.bed.gz"
OUTPUT="${PREFIX}.atac_background.bed.gz"
require_file "$CSRNA_PEAKS" "merged csRNA peaks (run 02_merge_peaks.sh first)"

echo "=== Step 03: filtering ATAC peaks for ${PREFIX} ==="

num_before=$(zcat "$ATAC_PEAKS" | wc -l)

# Build ±WINDOW regions around each csRNA peak centre, then drop every ATAC
# peak that touches one of them.
zcat "$CSRNA_PEAKS" \
    | awk -v W="$WINDOW" -v OFS="\t" \
        '{mid = int(($2 + $3) / 2); start = mid - W; if (start < 0) start = 0; print $1, start, mid + W}' \
    | LC_COLLATE=C sort -k1,1 -k2,2n \
    > csrna_windows.tmp.bed

zcat "$ATAC_PEAKS" \
    | LC_COLLATE=C sort -k1,1 -k2,2n \
    | bedtools intersect -v -a - -b csrna_windows.tmp.bed \
    | bedtools merge -i - -d "$MERGE_DIST" \
    | gzip -nc > "$OUTPUT"

rm -f csrna_windows.tmp.bed

num_after=$(zcat "$OUTPUT" | wc -l)

echo "=== Step 03 complete ==="
echo "ATAC peaks before : ${num_before}"
echo "ATAC peaks after  : ${num_after}"
echo "Background peaks  : ${OUTPUT}"

if (( num_after == 0 )); then
    echo "WARNING: nothing survived filtering. Check that the chromosome names in" >&2
    echo "         your ATAC peaks match those in the csRNA peaks." >&2
elif (( num_after < num_before / 10 )); then
    echo "NOTE: over 90% of ATAC peaks were removed. That can be genuine, but it is" >&2
    echo "      also what a chromosome-name mismatch looks like — worth a check." >&2
fi

echo ""
echo "Next: 04_train_test_split.sh"
