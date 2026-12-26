#!/bin/bash
#SBATCH -J procapnet_01b_peaks
#SBATCH -N 1
#SBATCH -c 8
#SBATCH --mem=32G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.01b.%j.out
#SBATCH -e slurm.01b.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 01b — Classify existing peak calls as unidirectional or bidirectional
#
# Use this instead of 01a when you already have peaks from a dedicated caller
# (HOMER csRNA-seq, PINTS, ...) that annotates a TSS position per peak.
#
# Input:  a BED file with, at minimum:
#           column 1  chromosome
#           column 2  peak start
#           column 3  peak end
#           column 6  strand, "+" or "-"
#           column N  TSS position (1-based), set TSS_COLUMN below
# Output: {PREFIX}.unidirectional.bed.gz   8 columns
#         {PREFIX}.bidirectional.bed.gz    6 columns
#
# A peak is bidirectional when a peak on the opposite strand has its TSS within
# PAIR_WINDOW bp.
# Submit with:  sbatch 01b_peaks_from_existing_bed.sh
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
# (PREFIX comes from config.sh)
# =============================================================================
PEAKS_IN="/path/to/sample.peaks.bed"   # your existing peak calls
TSS_COLUMN=8                           # which column holds the TSS position
PAIR_WINDOW=500                        # bp; opposite-strand TSS within this = bidirectional
# =============================================================================

require_file "$PEAKS_IN" "input peaks BED"

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd bedtools

PEAKS_IN="$(cd "$(dirname "$PEAKS_IN")" && pwd)/$(basename "$PEAKS_IN")"
enter_workdir

echo "=== Step 01b: classifying peaks from $(basename "$PEAKS_IN") ==="

# Sanity-check the input before doing any work.
ncol=$(awk -F'\t' 'NR==1{print NF; exit}' "$PEAKS_IN")
if (( ncol < TSS_COLUMN )); then
    echo "ERROR: ${PEAKS_IN} has ${ncol} columns, but TSS_COLUMN is ${TSS_COLUMN}." >&2
    exit 1
fi
if ! awk -F'\t' 'NR==1 && ($6=="+" || $6=="-"){ok=1} END{exit !ok}' "$PEAKS_IN"; then
    echo "ERROR: column 6 of ${PEAKS_IN} is not a strand ('+' or '-')." >&2
    echo "       This script needs stranded peak calls; use 01a otherwise." >&2
    exit 1
fi

TMP="$(mktemp -d "./01b_tmp.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# One TSS interval per peak, carrying the peak's own coordinates along:
#   chrom, tss-1, tss, strand, peak_start, peak_end, tss
awk -F'\t' -v OFS="\t" -v TC="$TSS_COLUMN" '
    $0 !~ /^(track|browser|#)/ {
        tss = $TC + 0
        print $1, tss - 1, tss, $6, $2, $3, tss
    }' "$PEAKS_IN" \
  | LC_COLLATE=C sort -k1,1 -k2,2n > "${TMP}/tss.bed"

awk -F'\t' '$4=="+"' "${TMP}/tss.bed" > "${TMP}/plus.bed"
awk -F'\t' '$4=="-"' "${TMP}/tss.bed" > "${TMP}/minus.bed"

echo "  plus-strand peaks : $(wc -l < "${TMP}/plus.bed")"
echo "  minus-strand peaks: $(wc -l < "${TMP}/minus.bed")"

# --- Bidirectional pairs ----------------------------------------------------
# Columns out: chrom, start, end, confidence, summit_plus, summit_minus
bedtools window -a "${TMP}/plus.bed" -b "${TMP}/minus.bed" -w "$PAIR_WINDOW" \
    | awk -v OFS="\t" '{
          plus_start = $5;  plus_end = $6;  plus_tss  = $7
          minus_start = $12; minus_end = $13; minus_tss = $14
          start = (plus_start < minus_start ? plus_start : minus_start)
          end   = (plus_end   > minus_end   ? plus_end   : minus_end)
          print $1, start, end, ".", plus_tss, minus_tss
      }' \
    | LC_COLLATE=C sort -k1,1 -k2,2n -u \
    > "${TMP}/bi.bed"

echo "  bidirectional     : $(wc -l < "${TMP}/bi.bed") pairs"

# --- Unidirectional: every peak whose TSS is in no bidirectional pair -------
# Columns out: chrom, start, end, name, score, strand, summit, placeholder
cut -f1,5,6 "${TMP}/bi.bed" > "${TMP}/bi_regions.bed"   # chrom, plus_tss, minus_tss
awk -v OFS="\t" '{print $1, $2-1, $2; print $1, $3-1, $3}' "${TMP}/bi_regions.bed" \
    | LC_COLLATE=C sort -k1,1 -k2,2n -u > "${TMP}/paired_tss.bed"

bedtools intersect -a "${TMP}/tss.bed" -b "${TMP}/paired_tss.bed" -v \
    | awk -v OFS="\t" '{print $1, $5, $6, "peak_"NR, ".", $4, $7, "."}' \
    | LC_COLLATE=C sort -k1,1 -k2,2n \
    > "${TMP}/uni.bed"

echo "  unidirectional    : $(wc -l < "${TMP}/uni.bed") peaks"

gzip -nc "${TMP}/uni.bed" > "${PREFIX}.unidirectional.bed.gz"
gzip -nc "${TMP}/bi.bed"  > "${PREFIX}.bidirectional.bed.gz"

echo "=== Step 01b complete ==="
echo "Unidirectional : ${PREFIX}.unidirectional.bed.gz"
echo "Bidirectional  : ${PREFIX}.bidirectional.bed.gz"
echo ""
echo "Next: 02_merge_peaks.sh"
