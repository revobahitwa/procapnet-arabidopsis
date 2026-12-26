#!/bin/bash
#SBATCH -J procapnet_08_finemo
#SBATCH -N 1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -p GPU_PARTITION             # <-- replace with a GPU partition on your cluster
#SBATCH --gres=gpu:1
#SBATCH -o slurm.08.%j.out
#SBATCH -e slurm.08.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 08 — Fi-NeMo motif hit calling  [GPU]
#
# MoDISco says which motifs exist. Fi-NeMo says where each one occurs across
# every scored region, with a confidence per hit, and summarises how often
# each motif is found.
#
# Input:  onehot_sequences.npy and the profile scores from step 06,
#         plus the profile MoDISco H5 from step 07
# Output: hit tables and an HTML report
#
# Submit with:  sbatch 08_finemo.sh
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
MODISCO_DIR="modisco"     # same subdirectory used in step 07
OUTPUT_DIR="finemo"       # subdirectory of WORK_DIR for the results
WINDOW=1000               # must match the -w used in step 07
HIT_THRESHOLD=0.3         # lower = more, weaker hits
# =============================================================================

activate_env "$CONDA_ENV_FINEMO"
require_cmd finemo

enter_workdir

SEQS_NPY="onehot_sequences.npy"
SCORES_NPY="${PREFIX}.profile_scores_onehot.npy"
MODISCO_H5="${MODISCO_DIR}/${PREFIX}.profile_modisco.h5"

require_file "$SEQS_NPY"   "onehot_sequences.npy (run 06_interpret.sh in this same directory)"
require_file "$SCORES_NPY" "profile scores (run 06_interpret.sh first)"
require_file "$MODISCO_H5" "profile MoDISco output (run 07_modisco.sh first)"

mkdir -p "$OUTPUT_DIR"

echo "=== Step 08: Fi-NeMo hit calling for ${PREFIX} ==="

echo "--- 1/3 extracting regions ---"
finemo extract-regions-modisco-fmt \
    -s "$SEQS_NPY" \
    -a "$SCORES_NPY" \
    -o "${OUTPUT_DIR}/regions.npz" \
    -w "$WINDOW"

echo "--- 2/3 calling hits ---"
finemo call-hits \
    -r "${OUTPUT_DIR}/regions.npz" \
    -m "$MODISCO_H5" \
    -o "${OUTPUT_DIR}/hits" \
    -t "$HIT_THRESHOLD" \
    -l 0.7 \
    -b 2000 \
    -J

echo "--- 3/3 report ---"
finemo report \
    -r "${OUTPUT_DIR}/regions.npz" \
    -H "${OUTPUT_DIR}/hits" \
    -m "$MODISCO_H5" \
    -o "${OUTPUT_DIR}/report" \
    -W "$WINDOW"

echo "=== Step 08 complete ==="
echo "Regions : ${OUTPUT_DIR}/regions.npz"
echo "Hits    : ${OUTPUT_DIR}/hits/"
echo "Report  : ${OUTPUT_DIR}/report/   (open motifs.html in a browser)"
