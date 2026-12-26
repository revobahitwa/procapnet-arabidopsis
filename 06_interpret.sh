#!/bin/bash
#SBATCH -J procapnet_06_interpret
#SBATCH -N 1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -p GPU_PARTITION             # <-- replace with a GPU partition on your cluster
#SBATCH --gres=gpu:1
#SBATCH -o slurm.06.%j.out
#SBATCH -e slurm.06.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 06 — Per-base contribution scores (DeepSHAP)  [GPU]
#
# Asks the trained model, for every base of every peak, how much that base
# contributed to the prediction. Two sets of scores are produced: for the
# profile head (where initiation happens) and the counts head (how much).
#
# Scored over ALL peaks, not just the training split, because the motifs
# discovered downstream should describe the whole dataset.
#
# Outputs, written into WORK_DIR:
#   {PREFIX}.profile_scores.npy          hypothetical scores, all four bases
#   {PREFIX}.profile_scores_onehot.npy   projected onto the actual sequence
#   {PREFIX}.counts_scores.npy
#   {PREFIX}.counts_scores_onehot.npy
#   onehot_sequences.npy                 the sequences the scores line up with
#   plus BigWig versions for genome-browser viewing
#
# IMPORTANT: onehot_sequences.npy is written with that fixed name into the
# working directory, and steps 07 and 08 read it back by that name. Keep
# WORK_DIR the same across steps 06-08, and do not run two datasets in one
# working directory — the second would overwrite the first.
#
# Requires a GPU. Submit with:  sbatch 06_interpret.sh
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
MODEL_FILE="${PREFIX}_nobg.model"    # from step 05a, or "${PREFIX}_atacbg.model" from 05b
# =============================================================================

require_file "$GENOME"      "genome FASTA"
require_file "$CHROM_SIZES" "chrom.sizes"

export GENOME="$(cd "$(dirname "$GENOME")" && pwd)/$(basename "$GENOME")"
export CHROM_SIZES="$(cd "$(dirname "$CHROM_SIZES")" && pwd)/$(basename "$CHROM_SIZES")"

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd python

enter_workdir

export MODEL_INPUT="$MODEL_FILE"
export ALL_PEAKS="${PREFIX}.merged_peaks.bed.gz"
export PROFILE_SCORES="${PREFIX}.profile_scores.npy"
export PROFILE_SCORES_ONEHOT="${PREFIX}.profile_scores_onehot.npy"
export COUNTS_SCORES="${PREFIX}.counts_scores.npy"
export COUNTS_SCORES_ONEHOT="${PREFIX}.counts_scores_onehot.npy"
export GPU_ID

require_file "$MODEL_INPUT" "trained model (run 05a or 05b first)"
require_file "$ALL_PEAKS"   "merged peaks (run 02_merge_peaks.sh first)"

echo "=== Step 06: contribution scores for ${PREFIX} ==="
echo "Model: ${MODEL_INPUT}"
echo "Started: $(date)"

python "${PIPELINE_DIR}/scripts/interpret.py"

echo "=== Step 06 complete ==="
echo "Profile scores        : ${PROFILE_SCORES}"
echo "Profile scores onehot : ${PROFILE_SCORES_ONEHOT}"
echo "Counts scores         : ${COUNTS_SCORES}"
echo "Counts scores onehot  : ${COUNTS_SCORES_ONEHOT}"
echo "One-hot sequences     : onehot_sequences.npy"
echo "Finished: $(date)"
echo ""
echo "Next: 07_modisco.sh"
