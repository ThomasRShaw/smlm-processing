#!/bin/bash
# Fit many STORM datasets on Great Lakes GPUs: one job-array task per folder.
#
# Usage, on a Great Lakes login node (see README.md):
#     submit_fits.sh folders.txt
# or, by hand, with N = number of folders in folders.txt:
#     sbatch --array=1-N greatlakes_fit.sbatch folders.txt
#
# folders.txt: one dataset folder per line, as Great Lakes paths
# (L:\  ->  /nfs/turbo/lsa-sveatch/group/). Lines starting with # are ignored.
#
#SBATCH --job-name=storm-fit
#SBATCH --account=CHANGE_ME
#SBATCH --partition=spgpu
#SBATCH --gpus=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=48g
#SBATCH --time=02:00:00
#SBATCH --output=%x-%A_%a.log

LIST="$1"
if [ ! -f "$LIST" ]; then echo "usage: sbatch --array=1-N greatlakes_fit.sbatch folders.txt" >&2; exit 1; fi

# lab code: the lab copy in global mfiles by default, or set STORM_CODE to the
# src folder of a smlm-processing checkout (e.g. to test changes)
CODE="${STORM_CODE:-/nfs/turbo/lsa-sveatch/group/global mfiles}"

# the folder for this array task (tolerates Windows line endings, and quotes
# around the path as written by Windows "Copy as path")
FOLDER=$(tr -d '\r' < "$LIST" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$' \
    | sed -n "${SLURM_ARRAY_TASK_ID:-1}p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^"//' -e 's/"$//')
if [ -z "$FOLDER" ]; then echo "no folder for array task ${SLURM_ARRAY_TASK_ID} in $LIST" >&2; exit 1; fi
echo "task ${SLURM_ARRAY_TASK_ID:-1}: $FOLDER  (code: $CODE)"
nvidia-smi --query-gpu=name,driver_version --format=csv,noheader

module load matlab

# global mfiles keeps each package in its own folder; a smlm-processing
# checkout has them all under src/
matlab -batch "c = '$CODE'; \
  pk = {'STORManalysis', 'STORMprocess', 'gaussmlev2', 'STORM_culling'}; \
  if exist(fullfile(c, 'STORManalysis'), 'dir'), for k = 1:numel(pk), addpath(genpath(fullfile(c, pk{k}))); end, \
  else, addpath(genpath(c)); end; \
  fit_folders('$FOLDER')"
