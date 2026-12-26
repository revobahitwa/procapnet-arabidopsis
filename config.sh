#!/bin/bash
# =============================================================================
# Shared configuration for the ProCapNet pipeline.
#
# Every step script sources this file, so settings that are the same across
# steps live HERE, once. Step-specific inputs stay in the "USER INPUTS" block
# at the top of each step script.
#
# Nothing in this file is specific to any particular compute cluster.
# =============================================================================

# --- A name for this dataset ------------------------------------------------
# Used as the prefix of nearly every output file.
PREFIX="my_csrna"

# --- Working directory ------------------------------------------------------
# All steps change into this directory before running, and all intermediate
# files are written here.
#
# The interpretation step writes "onehot_sequences.npy"
# into the current working directory, and steps 07 and 08 read it back by that
# bare name. Running every step from the same directory is what keeps them
# connected, so change WORK_DIR only between datasets, never between steps.
WORK_DIR="./work"

# --- Reference files --------------------------------------------------------
# Absolute paths are strongly recommended, since the steps change directory.
GENOME="/path/to/genome.fa"             # reference FASTA (e.g. TAIR10)
CHROM_SIZES="/path/to/chrom.sizes"      # two columns: chromosome <TAB> length
MASK_BW="/path/to/mappability.bigWig"   # mappability track; see README
MEME_DB="/path/to/motifs.meme"          # known TF motif database, for step 07b

# --- Conda environments -----------------------------------------------------
# Built from the files in envs/ (see README). Set any of these to "" if the
# tools are already on your PATH and you do not use conda.
CONDA_ENV_PROCAPNET="procapnet"   # steps 00-06
CONDA_ENV_MODISCO="modisco"       # steps 07 and 07b
CONDA_ENV_FINEMO="finemo"         # step 08

# --- GPU --------------------------------------------------------------------
# Index of the GPU to use, as seen by this process. Under a scheduler that
# already allocates a single GPU per job (SLURM with --gres=gpu:1), leave this
# at 0: the scheduler has already hidden every other device.
GPU_ID="0"

# =============================================================================
# Helper functions — you should not need to edit below this line.
# =============================================================================

activate_env() {
    local env_name="$1"
    [[ -z "$env_name" ]] && return 0

    if ! command -v conda >/dev/null 2>&1; then
        echo "ERROR: conda not found on PATH, but CONDA_ENV is set to '$env_name'." >&2
        echo "       Either install/load conda, or set the CONDA_ENV_* variables in" >&2
        echo "       config.sh to \"\" and put the tools on your PATH yourself." >&2
        exit 1
    fi

    # conda's shell functions read variables such as PS1 that are not set in a
    # batch job, so relax `set -u` across the activation and restore it after.
    local had_u=0
    case "$-" in *u*) had_u=1 ;; esac
    set +u

    local status=0
    # shellcheck disable=SC1090
    eval "$(conda shell.bash hook)"
    conda activate "$env_name" || status=$?

    (( had_u )) && set -u

    if (( status != 0 )); then
        echo "ERROR: could not activate conda environment '$env_name'." >&2
        echo "       Create it first:  conda env create -f envs/${env_name}.yml" >&2
        exit 1
    fi
}

require_file() {
    local path="$1" label="$2"
    if [[ ! -e "$path" ]]; then
        echo "ERROR: ${label} not found: ${path}" >&2
        echo "       Edit config.sh or the USER INPUTS block of this script." >&2
        exit 1
    fi
}

require_cmd() {
    local cmd="$1"
    command -v "$cmd" >/dev/null 2>&1 || {
        echo "ERROR: '${cmd}' not found on PATH." >&2
        echo "       See 'Setting up the environments' in the README." >&2
        exit 1
    }
}

# Enter the shared working directory. Every step calls this.
enter_workdir() {
    mkdir -p "$WORK_DIR"
    cd "$WORK_DIR" || exit 1
    echo "Working directory: $(pwd)"
}
