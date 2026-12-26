#!/bin/bash
#SBATCH -J procapnet_07_modisco
#SBATCH -N 1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.07.%j.out
#SBATCH -e slurm.07.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 07 — TF-MoDISco motif discovery  (CPU only)
#
# Collects the high-contribution stretches found in step 06 and clusters them
# into recurring patterns: candidate TF binding motifs. Run separately on the
# profile and counts heads
#
# Input:  onehot_sequences.npy and the *_onehot.npy scores from step 06
# Output: {PREFIX}.profile_modisco.h5 and {PREFIX}.counts_modisco.h5
#
# CPU only, but it can run for many hours. Give it a long time limit.
# Submit with:  sbatch 07_modisco.sh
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
MAX_SEQLETS=1000000   # upper bound on seqlets used; lower it if memory is tight
WINDOW=1000           # bp around each region centre to search
MODISCO_DIR="modisco" # subdirectory of WORK_DIR for the results
# =============================================================================

activate_env "$CONDA_ENV_MODISCO"
require_cmd modisco

enter_workdir

SEQS_NPY="onehot_sequences.npy"
PROFILE_SCORES_NPY="${PREFIX}.profile_scores_onehot.npy"
COUNTS_SCORES_NPY="${PREFIX}.counts_scores_onehot.npy"

require_file "$SEQS_NPY"           "onehot_sequences.npy (run 06_interpret.sh in this same directory)"
require_file "$PROFILE_SCORES_NPY" "profile scores (run 06_interpret.sh first)"
require_file "$COUNTS_SCORES_NPY"  "counts scores (run 06_interpret.sh first)"

mkdir -p "$MODISCO_DIR"

echo "=== Step 07: TF-MoDISco for ${PREFIX} ==="
echo "Started: $(date)"

echo "--- profile head ---"
modisco motifs \
    -s "$SEQS_NPY" \
    -a "$PROFILE_SCORES_NPY" \
    -o "${MODISCO_DIR}/${PREFIX}.profile_modisco.h5" \
    -n "$MAX_SEQLETS" \
    -w "$WINDOW" \
    -v

echo "--- counts head ---"
modisco motifs \
    -s "$SEQS_NPY" \
    -a "$COUNTS_SCORES_NPY" \
    -o "${MODISCO_DIR}/${PREFIX}.counts_modisco.h5" \
    -n "$MAX_SEQLETS" \
    -w "$WINDOW" \
    -v

echo "=== Step 07 complete ==="
echo "Profile motifs : ${MODISCO_DIR}/${PREFIX}.profile_modisco.h5"
echo "Counts motifs  : ${MODISCO_DIR}/${PREFIX}.counts_modisco.h5"
echo "Finished: $(date)"
echo ""
echo "Next: 07b_modisco_postprocess.sh"
