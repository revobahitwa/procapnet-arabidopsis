#!/bin/bash
#SBATCH -J procapnet_04_split
#SBATCH -N 1
#SBATCH -c 4
#SBATCH --mem=16G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.04.%j.out
#SBATCH -e slurm.04.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 04 — Split the peaks into train / validation / test by chromosome
#
# Input:  {PREFIX}.merged_peaks.bed.gz (step 02)
# Output: {PREFIX}.merged_peaks_train.bed.gz
#         {PREFIX}.merged_peaks_val.bed.gz
#         {PREFIX}.merged_peaks_test.bed.gz
#         {PREFIX}.merged_peaks_train_and_val.bed.gz
#
# WHICH CHROMOSOMES GO WHERE is set at the top of scripts/train_test_split.py,
# in ALL_CHROMS / TEST_CHROMS / VAL_CHROMS. The defaults are the TAIR10
# chromosomes named "1" to "5", with 5 held out for testing and 4 for
# validation. If your chrom.sizes says "Chr1" or "chr1" instead, edit those
# lists to match — this script checks the result and will tell you if they
# do not.
#
# The test split is never read by the training or interpretation steps. It is
# there for you to evaluate on afterwards.
#
# Submit with:  sbatch 04_train_test_split.sh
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
# (PREFIX comes from config.sh; chromosome assignment lives in the Python file)
# =============================================================================
# Normally nothing to change here.
# =============================================================================

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd python

enter_workdir

MERGED_PEAKS="${PREFIX}.merged_peaks.bed.gz"
require_file "$MERGED_PEAKS" "merged peaks (run 02_merge_peaks.sh first)"

echo "=== Step 04: splitting peaks for ${PREFIX} ==="
echo "Chromosomes present in the peaks file:"
zcat "$MERGED_PEAKS" | cut -f1 | sort -u | paste -sd' ' -

python "${PIPELINE_DIR}/scripts/train_test_split.py" "$MERGED_PEAKS"

BASE="${MERGED_PEAKS%.bed.gz}"

# A split that produced nothing almost always means the chromosome names in
# train_test_split.py do not match the names in the peaks file.
for part in train val test; do
    count=$(zcat "${BASE}_${part}.bed.gz" | grep -c . || true)
    echo "  ${part}: ${count} peaks"
    if (( count == 0 )); then
        echo "ERROR: the ${part} split is empty." >&2
        echo "       Edit ALL_CHROMS / TEST_CHROMS / VAL_CHROMS at the top of" >&2
        echo "       ${PIPELINE_DIR}/scripts/train_test_split.py so that the names" >&2
        echo "       match the chromosome names listed above." >&2
        exit 1
    fi
done

echo "=== Step 04 complete ==="
echo "Train         : ${BASE}_train.bed.gz"
echo "Validation    : ${BASE}_val.bed.gz"
echo "Test          : ${BASE}_test.bed.gz   (held out; not used by later steps)"
echo "Train + val   : ${BASE}_train_and_val.bed.gz"
echo ""
echo "Next: 05a_train_no_background.sh or 05b_train_with_background.sh"
