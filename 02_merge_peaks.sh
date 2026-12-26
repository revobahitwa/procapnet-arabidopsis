#!/bin/bash
#SBATCH -J procapnet_02_merge
#SBATCH -N 1
#SBATCH -c 4
#SBATCH --mem=16G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.02.%j.out
#SBATCH -e slurm.02.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 02 — Merge the unidirectional and bidirectional peaks
#
# Input:  {PREFIX}.unidirectional.bed.gz and {PREFIX}.bidirectional.bed.gz
#         (from step 01a or 01b)
# Output: {PREFIX}.merged_peaks.bed.gz, 8 columns:
#           chrom, start, end, strand, confidence, uni_or_bi,
#           summit_plus, summit_minus
#
# Bidirectional peaks get strand "Both"; unidirectional peaks get confidence ".".
#
# Submit with:  sbatch 02_merge_peaks.sh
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
# (PREFIX comes from config.sh; both inputs are step 01 outputs)
# =============================================================================
# Normally nothing to change here.
# =============================================================================

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd python

enter_workdir

UNI_PEAKS="${PREFIX}.unidirectional.bed.gz"
BI_PEAKS="${PREFIX}.bidirectional.bed.gz"
MERGED_OUTPUT="${PREFIX}.merged_peaks.bed.gz"

require_file "$UNI_PEAKS" "unidirectional peaks (run 01a or 01b first)"
require_file "$BI_PEAKS"  "bidirectional peaks (run 01a or 01b first)"

echo "=== Step 02: merging peaks for ${PREFIX} ==="

python "${PIPELINE_DIR}/scripts/merge_uni_bi_peaks.py" \
    "$UNI_PEAKS" \
    "$BI_PEAKS" \
    "$MERGED_OUTPUT"

echo "Merged peaks: $(zcat "$MERGED_OUTPUT" | wc -l) total"
echo "First few lines:"
# `|| true` because head closes the pipe early, which `set -o pipefail` would
# otherwise treat as a failure of zcat.
{ zcat "$MERGED_OUTPUT" | head -3; } || true

echo "=== Step 02 complete ==="
echo "Merged peaks : ${MERGED_OUTPUT}"
echo ""
echo "Next: 03_filter_atac.sh (only if you will use 05b) or 04_train_test_split.sh"
