#!/bin/bash
# Submit one Great Lakes GPU job per dataset folder listed in a text file.
#
# Usage, on a Great Lakes login node:
#     bash submit_fits.sh folders.txt [extra sbatch options, e.g. --account=otheraccount; default: sveatch0]
#
# Writes the job logs (storm-fit-<job>_<task>.log) in the current folder.
LIST="$1"
if [ ! -f "$LIST" ]; then echo "usage: bash submit_fits.sh folders.txt [sbatch options]" >&2; exit 1; fi
shift
N=$(tr -d '\r' < "$LIST" | grep -v '^[[:space:]]*#' | grep -cv '^[[:space:]]*$')
if [ "$N" -eq 0 ]; then echo "no folders in $LIST" >&2; exit 1; fi
HERE=$(cd "$(dirname "$0")" && pwd)
echo "submitting $N fitting task(s) from $LIST"
sbatch --array=1-"$N" "$@" "$HERE/greatlakes_fit.sbatch" "$LIST"
