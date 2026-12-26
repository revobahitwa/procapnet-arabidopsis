import gzip
import sys
import os


# File format: chrom, start, end, strand, confidence, uni-or-bi-directional,
# summit(s) on + strand, summit(s) on - strand.
# Bidirectional peaks get strand="Both"; unidirectional peaks get confidence=".".


def merge_uni_bi_peaks(uni_peaks_filename, bi_peaks_filename):
    uni_peaks = []
    with gzip.open(uni_peaks_filename) as f:
        for line in f:
            line = line.decode().split()
            chrom, start, end = line[:3]
            strand = line[5]
            summit = line[-2]
            if strand == "+":
                uni_peaks.append((chrom, start, end, strand, ".", "Unidirectional", summit, "."))
            else:
                uni_peaks.append((chrom, start, end, strand, ".", "Unidirectional", ".", summit))

    bi_peaks = []
    with gzip.open(bi_peaks_filename) as f:
        for line in f:
            line = line.decode().split()
            chrom, start, end, confidence, summits_pos, summits_neg = line[:6]
            bi_peaks.append((chrom, start, end, "Both", confidence, "Bidirectional", summits_pos, summits_neg))

    all_peaks = sorted(uni_peaks + bi_peaks, key=lambda tup: (tup[0], int(tup[1])))
    return all_peaks


def write_to_tsv(filename, line_tuples):
    with gzip.open(filename, "wb") as f:
        for line in line_tuples:
            f.write(("\t".join(line) + "\n").encode())


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print(f"Usage: python {sys.argv[0]} <uni_peaks.bed.gz> <bi_peaks.bed.gz> <merged_output.bed.gz>")
        sys.exit(1)

    uni_peaks_filename, bi_peaks_filename, merged_peaks_filename = sys.argv[1:]

    assert os.path.exists(uni_peaks_filename), f"File not found: {uni_peaks_filename}"
    assert os.path.exists(bi_peaks_filename), f"File not found: {bi_peaks_filename}"

    all_peaks = merge_uni_bi_peaks(uni_peaks_filename, bi_peaks_filename)
    write_to_tsv(merged_peaks_filename, all_peaks)
    print(f"Merged peaks written to: {merged_peaks_filename}")
