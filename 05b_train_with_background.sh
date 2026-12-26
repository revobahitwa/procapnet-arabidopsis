#!/bin/bash
#SBATCH -J procapnet_05b_train
#SBATCH -N 1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -p GPU_PARTITION             # <-- replace with a GPU partition on your cluster
#SBATCH --gres=gpu:1
#SBATCH -o slurm.05b.%j.out
#SBATCH -e slurm.05b.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 05b — Train ProCapNet WITH open-chromatin background  [GPU]
#
# Requires step 03 to have been run: 
# Choose EITHER 05a or 05b. See "Which training script?" in the README.
#
# Output: {PREFIX}_atacbg.model  and  {PREFIX}_atacbg_metrics.tsv
#
# Requires a GPU. Submit with:  sbatch 05b_train_with_background.sh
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
# (GENOME, CHROM_SIZES, MASK_BW, PREFIX and GPU_ID come from config.sh)
# =============================================================================
MASK_MAX="1"       # value in MASK_BW that means "fully mappable"; see README
# =============================================================================

require_file "$GENOME"      "genome FASTA"
require_file "$CHROM_SIZES" "chrom.sizes"
require_file "$MASK_BW"     "mappability BigWig"

export GENOME="$(cd "$(dirname "$GENOME")" && pwd)/$(basename "$GENOME")"
export CHROM_SIZES="$(cd "$(dirname "$CHROM_SIZES")" && pwd)/$(basename "$CHROM_SIZES")"
export MASK_BW="$(cd "$(dirname "$MASK_BW")" && pwd)/$(basename "$MASK_BW")"

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd python

enter_workdir

export PLUS_BW="${PREFIX}.5prime.pos.bigWig"
export MINUS_BW="${PREFIX}.5prime.neg.bigWig"
export TRAIN_PEAKS="${PREFIX}.merged_peaks_train.bed.gz"
export VAL_PEAKS="${PREFIX}.merged_peaks_val.bed.gz"
export ATAC_PEAKS="${PREFIX}.atac_background.bed.gz"
export MODEL_OUTPUT="${PREFIX}_atacbg.model"
export GPU_ID MASK_MAX

require_file "$PLUS_BW"     "plus-strand BigWig (run 00_generate_bigwigs.sh first)"
require_file "$MINUS_BW"    "minus-strand BigWig (run 00_generate_bigwigs.sh first)"
require_file "$TRAIN_PEAKS" "training peaks (run 04_train_test_split.sh first)"
require_file "$VAL_PEAKS"   "validation peaks (run 04_train_test_split.sh first)"
require_file "$ATAC_PEAKS"  "filtered ATAC background (run 03_filter_atac.sh first)"

case "$MODEL_OUTPUT" in
    *.model) ;;
    *) echo "ERROR: MODEL_OUTPUT must end in .model (got '${MODEL_OUTPUT}')." >&2; exit 1 ;;
esac

echo "=== Step 05b: training ProCapNet for ${PREFIX}, with ATAC background ==="
echo "Model output: ${MODEL_OUTPUT}"
echo "Started: $(date)"

python "${PIPELINE_DIR}/scripts/train_with_background_nofold.py"

echo "=== Step 05b complete ==="
echo "Model   : $(pwd)/${MODEL_OUTPUT}"
echo "Metrics : $(pwd)/${MODEL_OUTPUT%.model}_metrics.tsv"
echo "Finished: $(date)"
echo ""
echo "Next: 06_interpret.sh"
