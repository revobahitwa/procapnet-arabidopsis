#!/bin/bash
#SBATCH -J procapnet_01a_peaks
#SBATCH -N 1
#SBATCH -c 8
#SBATCH --mem=32G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.01a.%j.out
#SBATCH -e slurm.01a.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 01a — Call unidirectional and bidirectional peaks from coverage
#
# Input:  the two BedGraph files from step 00
# Output: {PREFIX}.unidirectional.bed.gz   8 columns
#         {PREFIX}.bidirectional.bed.gz    6 columns
#
# Use 01a if you are starting from coverage alone. Use 01b instead if you
# already have peak calls with annotated TSS positions from a dedicated peak
# caller (HOMER csRNA-seq, PINTS, ...).
#
# A region is called bidirectional when covered peaks are present on BOTH
# strands at the same place.
# Submit with:  sbatch 01a_call_peaks.sh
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
# (PREFIX comes from config.sh; the BedGraphs are the step 00 outputs)
# =============================================================================
MIN_COVERAGE=1     # a base is part of a peak when its 5' coverage EXCEEDS this
MIN_WIDTH=10       # discard merged peaks narrower than this many bp
# =============================================================================

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd bedtools

enter_workdir

POS_BG="${PREFIX}.5prime.pos.bg"
NEG_BG="${PREFIX}.5prime.neg.bg"
require_file "$POS_BG" "plus-strand BedGraph (run 00_generate_bigwigs.sh first)"
require_file "$NEG_BG" "minus-strand BedGraph (run 00_generate_bigwigs.sh first)"

echo "=== Step 01a: calling peaks for ${PREFIX} ==="

TMP="$(mktemp -d "./01a_tmp.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# --- Covered regions on each strand, separately -----------------------------
for strand in pos neg; do
    bg="${PREFIX}.5prime.${strand}.bg"
    awk -v OFS="\t" -v MIN="$MIN_COVERAGE" '$4 > MIN {print $1, $2, $3}' "$bg" \
        | LC_COLLATE=C sort -k1,1 -k2,2n \
        | bedtools merge -i - \
        | awk -v OFS="\t" -v W="$MIN_WIDTH" '$3 - $2 >= W' \
        > "${TMP}/${strand}.bed"
    echo "  ${strand} strand: $(wc -l < "${TMP}/${strand}.bed") regions"
done

# --- Bidirectional: a plus-strand region overlapping a minus-strand one -----
# -wa -wb keeps both source regions, so each gets its own summit.
# Columns out: chrom, start, end, confidence, summit_plus, summit_minus
bedtools intersect -a "${TMP}/pos.bed" -b "${TMP}/neg.bed" -wa -wb \
    | awk -v OFS="\t" '{
          start = ($2 < $5 ? $2 : $5);
          end   = ($3 > $6 ? $3 : $6);
          summit_plus  = int(($2 + $3) / 2);
          summit_minus = int(($5 + $6) / 2);
          print $1, start, end, ".", summit_plus, summit_minus
      }' \
    | LC_COLLATE=C sort -k1,1 -k2,2n -u \
    > "${TMP}/bi.bed"

echo "  bidirectional: $(wc -l < "${TMP}/bi.bed") peaks"

# --- Unidirectional: regions with no overlapping region on the other strand -
# Columns out: chrom, start, end, name, score, strand, summit, placeholder
# (column 6 is the strand and column 7 the summit; step 02 reads both)
bedtools intersect -a "${TMP}/pos.bed" -b "${TMP}/neg.bed" -v \
    | awk -v OFS="\t" '{print $1, $2, $3, "peak_plus_"NR, ".", "+", int(($2+$3)/2), "."}' \
    > "${TMP}/uni.bed"

bedtools intersect -a "${TMP}/neg.bed" -b "${TMP}/pos.bed" -v \
    | awk -v OFS="\t" '{print $1, $2, $3, "peak_minus_"NR, ".", "-", int(($2+$3)/2), "."}' \
    >> "${TMP}/uni.bed"

LC_COLLATE=C sort -k1,1 -k2,2n "${TMP}/uni.bed" > "${TMP}/uni.sorted.bed"

echo "  unidirectional: $(wc -l < "${TMP}/uni.sorted.bed") peaks"

gzip -nc "${TMP}/uni.sorted.bed" > "${PREFIX}.unidirectional.bed.gz"
gzip -nc "${TMP}/bi.bed"         > "${PREFIX}.bidirectional.bed.gz"

if [[ ! -s "${PREFIX}.unidirectional.bed.gz" ]]; then
    echo "WARNING: no unidirectional peaks were called. Is MIN_COVERAGE too high?" >&2
fi

echo "=== Step 01a complete ==="
echo "Unidirectional : ${PREFIX}.unidirectional.bed.gz"
echo "Bidirectional  : ${PREFIX}.bidirectional.bed.gz"
echo ""
echo "Next: 02_merge_peaks.sh"
