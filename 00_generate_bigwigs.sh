#!/bin/bash
#SBATCH -J procapnet_00_bigwigs
#SBATCH -N 1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -p CPU_PARTITION             # <-- replace with a CPU partition on your cluster
#SBATCH -o slurm.00.%j.out
#SBATCH -e slurm.00.%j.err
## Uncomment both lines below if you want job e-mails:
##SBATCH --mail-type=END,FAIL
##SBATCH --mail-user=you@example.com

# =============================================================================
# STEP 00 — Strand-specific 5' coverage tracks
#
# Input:  sorted BAM from capped small RNA-seq (csRNA-seq)
# Output: 5' coverage BedGraph and BigWig, one per strand
#
# Run once per sample. Skip it if you already have the BigWigs.
# Submit with:  sbatch 00_generate_bigwigs.sh
# Or run with:  bash 00_generate_bigwigs.sh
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
# (CHROM_SIZES and PREFIX come from config.sh)
# =============================================================================
BAM_IN="/path/to/sample.sorted.bam"   # sorted input BAM
THREADS=16                            # keep in step with #SBATCH -c above

# Sequences to drop before counting coverage: organellar genomes, plastids,
# unplaced scaffolds. Space-separated, and the names must match your BAM header
# exactly (check with: samtools idxstats your.bam | cut -f1).
# TAIR10 names the organelles Mt and Pt; other assemblies use ChrM/ChrC.
# Set to "" to keep everything.
EXCLUDE_SEQS="Mt Pt"
# =============================================================================

require_file "$BAM_IN"      "input BAM"
require_file "$CHROM_SIZES" "chrom.sizes"

activate_env "$CONDA_ENV_PROCAPNET"
require_cmd samtools
require_cmd bedtools
require_cmd bedGraphToBigWig

BAM_IN="$(cd "$(dirname "$BAM_IN")" && pwd)/$(basename "$BAM_IN")"
enter_workdir

echo "=== Step 00: coverage tracks for ${PREFIX} ==="

if [[ -n "$EXCLUDE_SEQS" ]]; then
    # Build a samtools filter expression: rname!="Mt" && rname!="Pt"
    FILTER=""
    for seq in $EXCLUDE_SEQS; do
        [[ -n "$FILTER" ]] && FILTER="${FILTER} && "
        FILTER="${FILTER}rname!=\"${seq}\""
    done
    echo "Removing reads on: ${EXCLUDE_SEQS}"
    samtools view -@ "$THREADS" -b -e "$FILTER" "$BAM_IN" \
        | samtools sort -@ "$THREADS" -o "${PREFIX}.nuclear.sorted.bam"
else
    echo "Keeping all sequences"
    samtools sort -@ "$THREADS" -o "${PREFIX}.nuclear.sorted.bam" "$BAM_IN"
fi
samtools index "${PREFIX}.nuclear.sorted.bam"

echo "Counting 5' coverage, plus strand..."
bedtools genomecov -ibam "${PREFIX}.nuclear.sorted.bam" -bg -strand + -5 \
    | LC_COLLATE=C sort -k1,1 -k2,2n \
    > "${PREFIX}.5prime.pos.bg"

echo "Counting 5' coverage, minus strand..."
bedtools genomecov -ibam "${PREFIX}.nuclear.sorted.bam" -bg -strand - -5 \
    | LC_COLLATE=C sort -k1,1 -k2,2n \
    > "${PREFIX}.5prime.neg.bg"

echo "Converting to BigWig..."
bedGraphToBigWig "${PREFIX}.5prime.pos.bg" "$CHROM_SIZES" "${PREFIX}.5prime.pos.bigWig"
bedGraphToBigWig "${PREFIX}.5prime.neg.bg" "$CHROM_SIZES" "${PREFIX}.5prime.neg.bigWig"

echo "=== Step 00 complete ==="
echo "BedGraph : ${PREFIX}.5prime.pos.bg  /  ${PREFIX}.5prime.neg.bg"
echo "BigWig   : ${PREFIX}.5prime.pos.bigWig  /  ${PREFIX}.5prime.neg.bigWig"
echo ""
echo "Next: 01a_call_peaks.sh (from these BedGraphs) or 01b_peaks_from_existing_bed.sh"
