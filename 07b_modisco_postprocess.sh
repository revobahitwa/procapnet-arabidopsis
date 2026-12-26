#!/bin/bash
#SBATCH -J procapnet_07b_modisco_post
#SBATCH -N 1
#SBATCH -c 8
#SBATCH --mem=32G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.07b.%j.out
#SBATCH -e slurm.07b.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 07b — Name the discovered motifs
#
#   1. convert the MoDISco patterns to MEME format
#   2. match them against a database of known TF motifs with TomTom
#   3. build browsable HTML reports
#
# TomTom comes from the MEME Suite, which is installed as part of the modisco
# environment (envs/modisco.yml). If your site provides MEME as a module
# instead, load it here and set CONDA_ENV_MODISCO="" in config.sh.
#
# Submit with:  sbatch 07b_modisco_postprocess.sh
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
# (MEME_DB comes from config.sh)
# =============================================================================
MODISCO_DIR="modisco"    # same subdirectory used in step 07
# =============================================================================

require_file "$MEME_DB" "MEME motif database"
MEME_DB_ABS="$(cd "$(dirname "$MEME_DB")" && pwd)/$(basename "$MEME_DB")"

activate_env "$CONDA_ENV_MODISCO"
require_cmd modisco
require_cmd tomtom

enter_workdir

require_file "${MODISCO_DIR}/${PREFIX}.profile_modisco.h5" "profile MoDISco output (run 07_modisco.sh first)"
require_file "${MODISCO_DIR}/${PREFIX}.counts_modisco.h5"  "counts MoDISco output (run 07_modisco.sh first)"

# Make the H5 paths absolute before changing directory, so they still resolve.
MODISCO_ABS="$(cd "$MODISCO_DIR" && pwd)"
PROFILE_H5="${MODISCO_ABS}/${PREFIX}.profile_modisco.h5"
COUNTS_H5="${MODISCO_ABS}/${PREFIX}.counts_modisco.h5"

cd "$MODISCO_ABS"

echo "=== Step 07b: naming motifs for ${PREFIX} ==="

echo "--- converting to MEME format ---"
modisco meme -i "$PROFILE_H5" -t PFM -o profile_modisco.meme
modisco meme -i "$COUNTS_H5"  -t PFM -o counts_modisco.meme

echo "--- TomTom against the known-motif database ---"
tomtom -oc tomtom_profile -dist pearson -evalue profile_modisco.meme "$MEME_DB_ABS"
tomtom -oc tomtom_counts  -dist pearson -evalue counts_modisco.meme  "$MEME_DB_ABS"

echo "--- HTML reports ---"
modisco report -i "$PROFILE_H5" -o profile_report -m "$MEME_DB_ABS"
modisco report -i "$COUNTS_H5"  -o counts_report  -m "$MEME_DB_ABS"

echo "=== Step 07b complete ==="
echo "MEME files     : ${MODISCO_ABS}/profile_modisco.meme  /  counts_modisco.meme"
echo "TomTom results : ${MODISCO_ABS}/tomtom_profile/  /  tomtom_counts/"
echo "HTML reports   : ${MODISCO_ABS}/profile_report/motifs.html  /  counts_report/motifs.html"
echo ""
echo "Next: 08_finemo.sh"
