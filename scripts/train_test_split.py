import random
import gzip
import sys
import os

# Arabidopsis chromosome assignments — edit these if needed
ALL_CHROMS   = ["1", "2", "3", "4", "5"]
TEST_CHROMS  = ["5"]
VAL_CHROMS   = ["4"]
TRAIN_CHROMS = [c for c in ALL_CHROMS if c not in TEST_CHROMS + VAL_CHROMS]


def split_peaks_by_chrom(peaks_filename):
    train_lines, val_lines, test_lines = [], [], []
    with gzip.open(peaks_filename, "rt") as f:
        for line in f:
            line = line.rstrip()
            chrom = line.split()[0]
            if chrom in VAL_CHROMS:
                val_lines.append(line)
            elif chrom in TEST_CHROMS:
                test_lines.append(line)
            elif chrom in TRAIN_CHROMS:
                train_lines.append(line)
    return train_lines, val_lines, test_lines


def write_peaks_to_file(lines, filename):
    random.shuffle(lines)
    with gzip.open(filename, "wb") as f:
        f.write(("\n".join(lines) + "\n").encode())


def split_and_write(peaks_filename):
    train_lines, val_lines, test_lines = split_peaks_by_chrom(peaks_filename)
    base = peaks_filename.replace(".bed.gz", "")
    write_peaks_to_file(train_lines,              f"{base}_train.bed.gz")
    write_peaks_to_file(val_lines,                f"{base}_val.bed.gz")
    write_peaks_to_file(test_lines,               f"{base}_test.bed.gz")
    write_peaks_to_file(train_lines + val_lines,  f"{base}_train_and_val.bed.gz")
    print(f"Split complete: {len(train_lines)} train | {len(val_lines)} val | {len(test_lines)} test")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(f"Usage: python {sys.argv[0]} peaks_file.bed.gz")
        sys.exit(1)
    peaks_filename = sys.argv[1]
    if not os.path.exists(peaks_filename) or not peaks_filename.endswith(".gz"):
        raise ValueError("File must exist and end with .gz")
    split_and_write(peaks_filename)
