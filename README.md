# ProCapNet pipeline for plant csRNA-seq

Train a [ProCapNet](https://github.com/kundajelab/ProCapNet) model on capped small RNA-seq
(csRNA-seq) data to predict nascent transcription profiles from DNA sequence alone, then
work out which sequence features the model learned by discovering and naming the
transcription-factor motifs it relies on.It was written for *Arabidopsis thaliana*.

Each step is one bash script. They are SLURM batch scripts, but every one of them also
runs directly with `bash`.

---

## What the pipeline does

```
BAM from csRNA-seq
   │
   ▼  00_generate_bigwigs.sh            strand-specific 5' coverage
   │
   ├── 01a_call_peaks.sh                 ─┐  choose ONE
   └── 01b_peaks_from_existing_bed.sh    ─┘  (01a from coverage; 01b from existing peak calls)
   │
   ▼  02_merge_peaks.sh                  one standardised peak file
   │
   ▼  03_filter_atac.sh                  optional — only needed before 05b
   │
   ▼  04_train_test_split.sh             split by chromosome
   │
   ├── 05a_train_no_background.sh        ─┐  choose ONE                        GPU
   └── 05b_train_with_background.sh      ─┘  (05b adds open-chromatin background)
   │
   ▼  06_interpret.sh                    per-base contribution scores          GPU
   │
   ▼  07_modisco.sh                      motif discovery, profile + counts heads
   │
   ▼  07b_modisco_postprocess.sh         MEME conversion, TomTom, HTML reports
   │
   ▼  08_finemo.sh                       genome-wide motif hit calling         GPU
```

Each step must finish before the next begins. Under SLURM, submit with `sbatch` and either
wait for each job or chain them with `--dependency=afterok:<jobid>`.

---

## What you need

| File | Description |
|------|-------------|
| `sample.sorted.bam` | Sorted, indexed BAM from csRNA-seq (or PRO-cap / CAGE / any 5'-end assay) |
| `genome.fa` | Reference genome FASTA |
| `chrom.sizes` | `samtools faidx genome.fa && cut -f1,2 genome.fa.fai > chrom.sizes` |
| Mappability BigWig | A track marking which bases are uniquely mappable|
| Motif database, MEME format | Known TF motifs for your organism — step 07b |
| ATAC-seq peaks | Only if you use 05b |

**The mappability track** tells the model which positions to ignore when comparing its
predicted profile to the observed data, so that unmappable regions — where the absence of
reads is an artefact rather than biology — do not look like real zero signal. 

**The motif database:** public sources include [JASPAR](https://jaspar.elixir.no/) (plants
collection), [CIS-BP](https://cisbp.ccbr.utoronto.ca/) and
[PlantTFDB](https://planttfdb.gao-lab.org/). Prepare or download one in MEME format and point
`MEME_DB` in `config.sh` at it.

---

## Setting up the environments

Three conda environments, because the three tool stacks have incompatible dependencies:

```bash
conda env create -f envs/procapnet.yml   # steps 00-06
conda env create -f envs/modisco.yml     # steps 07 and 07b
conda env create -f envs/finemo.yml      # step 08
```

Check them before starting a long run:

```bash
conda activate procapnet && python -c "import torch, captum, pyBigWig, pyfaidx; print(torch.cuda.is_available())"
conda activate modisco   && modisco --help && tomtom -version
conda activate finemo    && finemo --help
```

If your site provides these as modules instead, set the `CONDA_ENV_*` variables in
`config.sh` to `""`, load the modules yourself, and the scripts will use your `PATH`.

**GPU:** steps 05a, 05b, 06 and 08 need an NVIDIA GPU. The training and interpretation
scripts call `.cuda()` unconditionally, so they will not fall back to CPU. If the PyTorch
build in `envs/procapnet.yml` does not match your CUDA driver, install torch separately
from [pytorch.org](https://pytorch.org/get-started/locally/) — but keep it **below 2.6**,
for the reason explained in that file.

---

## How to run

1. **Edit `config.sh` once.** Dataset name, working directory, genome, chrom.sizes,
   mappability track, motif database, environment names.
2. **Edit the `USER INPUTS` block** at the top of the step you are running. Most steps
   have nothing to change; 00, 01b and 03 need the path to your own data.
3. **Run it**, with `bash 00_generate_bigwigs.sh` or `sbatch 00_generate_bigwigs.sh`.

Every step changes into `WORK_DIR` and finds the previous step's output there by name, so
you do not pass filenames between steps. **Keep `WORK_DIR` the same for all steps of one
dataset, and use a separate `WORK_DIR` for each dataset** — step 06 writes a file called
`onehot_sequences.npy` under that fixed name, and steps 07 and 08 read it back, so two
datasets sharing a working directory would overwrite each other's results.

If you submit with `sbatch`, replace `CPU_PARTITION` and `GPU_PARTITION` in the
`#SBATCH -p` lines with real partition names on your cluster (`sinfo -s` lists them), and
adjust `-c`, `--mem` and `--gres` to what your site allows. The values in the headers are
starting points for an *Arabidopsis*-sized genome, not tuned requirements. E-mail
notification lines are commented out; uncomment and set your own address if you want them.

---

## Choosing between 01a and 01b

| | 01a — from coverage | 01b — from existing peak calls |
|---|---|---|
| **Input** | The BedGraphs from step 00 | A BED file with per-peak TSS positions |
| **How peaks are found** | A simple coverage threshold | Whatever caller you already used |
| **Summit used for training** | The peak midpoint | The annotated TSS |
| **When to use** | You have no peak caller set up | You have output from HOMER csRNA-seq, PINTS or similar |

01b is the better option when you have it. A dedicated caller models background and
identifies the initiation site properly, while a coverage threshold does neither, and the
summit position is what centres each training window.

Both scripts produce exactly the same two files, so step 02 onwards is identical either way.

---

## Which training script?

| | 05a — no background | 05b — with ATAC background |
|---|---|---|
| **What the model sees** | csRNA peaks only | csRNA peaks plus open-chromatin regions that carry no csRNA signal |
| **What it learns to do** | Predict where and how much initiation occurs within transcribed regions | The same, while also distinguishing transcribed from open-but-untranscribed |
| **Extra input** | None | Filtered ATAC peaks from step 03 |
| **Run step 03 first?** | No | Yes, always |

Step 03 is not optional for 05b. Open chromatin and transcription initiation co-occur, so
unfiltered ATAC peaks overlap csRNA peaks and would be partly positive examples. A model
trained that way can score well by detecting open chromatin rather than by learning the
sequence grammar of initiation.

---

## Chromosome naming

This is the most common cause of a failed first run. Chromosome names must match
**exactly** across your BAM, genome FASTA, `chrom.sizes` and peak files — `Chr1`, `chr1`
and `1` are three different names.

Two places need your attention:

1. **`scripts/train_test_split.py`** has `ALL_CHROMS`, `TEST_CHROMS` and `VAL_CHROMS` at
   the top, set to `"1"` … `"5"` (TAIR10 numeric naming). Edit them to match your genome.
   Step 04 checks the result and stops with a clear message if a split comes out empty.
2. **`EXCLUDE_SEQS` in step 00** names the organellar sequences to drop, `Mt Pt` by
   default. Other assemblies call them `ChrM` and `ChrC`.
---

## Outputs

All paths are relative to `WORK_DIR`.

| Step | Output | Used by |
|------|--------|---------|
| 00 | `{PREFIX}.5prime.pos.bigWig` / `.neg.bigWig` | 05a, 05b |
| 01 | `{PREFIX}.unidirectional.bed.gz` / `.bidirectional.bed.gz` | 02 |
| 02 | `{PREFIX}.merged_peaks.bed.gz` | 03, 04, 06 |
| 03 | `{PREFIX}.atac_background.bed.gz` | 05b |
| 04 | `{PREFIX}.merged_peaks_train.bed.gz` / `_val.bed.gz` | 05a, 05b |
| 04 | `{PREFIX}.merged_peaks_test.bed.gz` | held out for your own evaluation |
| 05 | `{PREFIX}_nobg.model` or `{PREFIX}_atacbg.model` | 06 |
| 05 | `{PREFIX}_*_metrics.tsv` | per-epoch training metrics |
| 06 | `{PREFIX}.profile_scores_onehot.npy` | 07, 08 |
| 06 | `{PREFIX}.counts_scores_onehot.npy` | 07 |
| 06 | `onehot_sequences.npy` | 07, 08 |
| 07 | `modisco/{PREFIX}.profile_modisco.h5` | 07b, 08 |
| 07b | `modisco/profile_report/motifs.html` | browse the motifs |
| 07b | `modisco/tomtom_profile/` | TF identities |
| 08 | `finemo/hits/` | per-motif hit locations |
| 08 | `finemo/report/` | enrichment summary |

---

## Notes and known limitations

The Python under `scripts/` is adapted from the
[ProCapNet](https://github.com/kundajelab/ProCapNet) implementation by the Kundaje lab,
with minimal changes, and is kept here as it was used. 

- **`scripts/run_modisco.py` is a reference implementation, not part of the pipeline.**
  Step 07 uses the `modisco` command-line tool instead.

---

## Citing the tools

This repository is an adaptation around published methods. If you publish results produced
with it, cite them:

- **ProCapNet** — Cochran et al., *Dissecting the cis-regulatory syntax of transcription
  initiation with deep learning*. See the
  [ProCapNet repository](https://github.com/kundajelab/ProCapNet) for the current citation.
- **TF-MoDISco / modisco-lite** — Shrikumar et al.,
  [tfmodisco-lite](https://github.com/jmschrei/tfmodisco-lite).
- **DeepLIFT / DeepSHAP** — Shrikumar et al. 2017; Lundberg & Lee 2017.
- **Fi-NeMo** — [Fi-NeMo](https://github.com/kundajelab/Fi-NeMo).
- **MEME Suite / TomTom** — Gupta et al., *Quantifying similarity between motifs*,
  Genome Biology 2007.
- **bedtools** — Quinlan & Hall 2010. **samtools** — Danecek et al. 2021.

---

