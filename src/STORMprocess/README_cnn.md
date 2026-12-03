# Fitting with a trained network (fit method `'cnn'`)

`'cnn'` localizes emitters (x, y and z) with a network trained by
[AutoDS3D](https://github.com/dafeixiao/AutoDS3D), e.g. for the double-helix
PSF on the sCMOS camera. STORMprocess reads and calibrates each movie as for
the other fit methods (sCMOS: per-pixel calibration, bad pixels repaired; see
`calibrate_scmos`), and `cnn_fit_movie` then:

1. scales calibrated sCMOS images back to camera counts with the median gain
   (the 2026 model was trained on counts),
2. subtracts the background: the per-pixel minimum over blocks of
   `cnn_bg_frames` (100) frames, as in training,
3. runs the network in Python (`cnn_fit.py`), on the GPU if there is one.

Settings (fitting settings window, or `cnn_specs_default`): the model folder
(`net.pt` and `param.pickle`), the detection threshold (35), `calibrated` or
`raw` images, and the background block. In coriolis, choose "DoubleHelix" for
a new record.

## Setting up a computer (once)

The network needs Python with PyTorch. Any Windows, macOS or Linux computer
works; a GPU makes it ~10x faster (NVIDIA: CUDA; Apple silicon: MPS).

1. Make a Python environment (Python 3.10-3.12), for example with
   [miniforge](https://github.com/conda-forge/miniforge):

        conda create -n autods3d python=3.12
        conda activate autods3d

2. Install PyTorch (see https://pytorch.org for the command for your
   computer; for an NVIDIA GPU on Windows/Linux, e.g.
   `pip install torch==2.5.1 --index-url https://download.pytorch.org/whl/cu121`;
   on a Mac, `pip install torch==2.5.1`), then:

        pip install numpy==1.26.4 scipy scikit-learn tifffile matplotlib scikit-image tqdm

3. The AutoDS3D code and the lab's trained models are in
   `L:\global mfiles\AutoDS3D` (see its README); the code there is used by
   default, and new "DoubleHelix" records use the model
   `models\B06_20261118`.

4. In MATLAB, tell the lab code where the Python is (saved for this computer):

        cnn_setup('python', '<path to the environment''s python>')

   or use "Python setup (this computer)..." in the fitting settings window.
   The python is `...\envs\autods3d\python.exe` on Windows and
   `.../envs/autods3d/bin/python` on macOS/Linux.

Tested Dec 2026: Windows 11, Python 3.12, torch 2.5.1 (CUDA 12.1, NVIDIA T1000):
~16 s per 100 frames of 512 x 512 px. The B06 model (Yuhan, Nov 2026)
reproduces his fits exactly with `raw` images.

Note: when all channels use `'cnn'`, MATLAB does not use the GPU (the
network runs in Python). GPUs in exclusive-process mode, as on Great Lakes,
allow only one program, so a run that mixes `'cnn'` with GPU-fitted MATLAB
channels (`gaussianPSF`, `spline`, `multiemitter`) fails there.
