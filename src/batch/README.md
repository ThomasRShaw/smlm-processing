# Fitting many datasets on Great Lakes

Fitting (STORMprocess) is the only step that needs a GPU. These files let you
fit many datasets with one Great Lakes batch job, with no interactive session
and nothing to compile. Every other step runs as usual in coriolis_gui on any
lab computer.

- `fit_folders.m`: for each dataset folder, does what the "Do fits" button
  does. It loads `record.mat`, runs STORMprocess, saves `fits.mat` and updates
  `record.mat`.
- `greatlakes_fit.sbatch`: the Slurm job. Each dataset folder gets its own job
  array task, and each task gets its own GPU.
- `submit_fits.sh`: counts the folders in a list and submits the job array.

## 1. Set up each dataset (any lab computer)

1. Open coriolis_gui in the dataset folder.
2. Set the fitting settings ("Fit specs"): movies, fit method, PSF sigma, and
   so on. For `'multiemitter'`, use "Measure PSF width" to set PSF sigma.
3. Click "Save". Don't click "Do fits".

## 2. Make a list of folders

Write a text file with one dataset folder per line:

    # folders.txt
    /nfs/turbo/lsa-sveatch/group/data/Adam/060922_MPAct_GG_JSP/Sample 2/roi1(1uMJsp)
    L:\data\Adam\060922_MPAct_GG_JSP\Sample 2\roi2

Paths can be written as any lab computer sees them: `L:\...` or `X:\group\...`
on Windows (any drive letter), or `/lipid/group/...` or
`/nfs/turbo/lsa-sveatch/group/...` on Linux. On Great Lakes they are found
under `/nfs/turbo/lsa-sveatch/group/`; see `lab_path`. Paths saved inside
records, such as movies, the z calibration and the dual-view transform, are
found the same way.

Blank lines and lines starting with `#` are ignored. Quotes around a path are
removed, and the file can be written on Windows.

## 3. Submit (Great Lakes login node)

Log in with `ssh <uniqname>@greatlakes.arc-ts.umich.edu`, `cd` to the folder
that has the list (job logs are written there), then run:

    bash "/nfs/turbo/lsa-sveatch/group/global mfiles/STORManalysis/batch/submit_fits.sh" folders.txt

Jobs are charged to the lab's Slurm account, `sveatch0`. To use a different
account, add it at the end, for example `--account=otheraccount`;
`my_accounts` lists yours.

Useful commands:

- `squeue --me`: show your jobs.
- `scancel <jobid>`: cancel a job.

Each folder writes a log, `storm-fit-<job>_<task>.log`, that ends with a
summary.

## Notes

- **Already-fitted folders are skipped.** A folder that already has `fits.mat`
  is not refitted. To refit it, delete `fits.mat` first, or call
  `fit_folders(folders, 'Overwrite', true)` yourself.
- **Errors in one folder don't stop the others.** A failing folder's log
  shows the error; the most common causes are a missing movie and the PSF
  width check of `'multiemitter'`. Its task is marked as failed.
- **Resources per task:** one A40 GPU (`spgpu`), 4 CPUs, 48 GB memory, and
  2 hours. Change these on the `sbatch` command line if needed, for example
  `--time=04:00:00`. A 30-movie dataset takes a few minutes.
- **Code used:** the lab copy in `global mfiles`. To test other code, point
  the job at the `src` folder of a smlm-processing checkout:
  `STORM_CODE=/path/to/smlm-processing/src bash submit_fits.sh folders.txt ...`
- **Running locally:** `fit_folders` also works on any computer with a GPU, for
  example `fit_folders('folders.txt')` in MATLAB.

## Deep-learning fits (`'cnn'`, e.g. double helix)

Datasets set up with fit method `'cnn'` (coriolis: "DoubleHelix") are fitted
the same way; the network runs in Python on the job's GPU. Once for the lab,
set up the shared Python environment (on a login node, ~10-20 minutes, ~5 GB
in `/nfs/turbo/lsa-sveatch/group/Software/autods3d-python`):

    bash "/nfs/turbo/lsa-sveatch/group/global mfiles/STORManalysis/batch/setup_greatlakes_python.sh"

The lab code uses that Python by default on Linux (see `cnn_setup`), with the
AutoDS3D code and models in `global mfiles/AutoDS3D` and the sCMOS
calibration from the record. Nothing needs to be set up per user.
