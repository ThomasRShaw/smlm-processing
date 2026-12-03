#!/bin/bash
# Set up, once, the shared Python environment used by 'cnn' fitting (AutoDS3D
# networks) on Great Lakes. Run on a Great Lakes login node:
#
#     bash "/nfs/turbo/lsa-sveatch/group/global mfiles/STORManalysis/batch/setup_greatlakes_python.sh"
#
# It installs miniforge and a Python 3.12 environment with PyTorch (CUDA 12.1)
# and the other packages cnn_fit.py needs, in
#     /nfs/turbo/lsa-sveatch/group/Software/autods3d-python   (L:\Software\autods3d-python)
# (no spaces: the miniforge installer does not allow them). About 5 GB; takes
# ~10-20 minutes. The lab code (cnn_setup) uses this Python by default on Linux.
# Running it again only checks/updates the packages.
#
# Optional argument: another install folder.
set -euo pipefail

PREFIX="${1:-/nfs/turbo/lsa-sveatch/group/Software/autods3d-python}"
ENV="$PREFIX/envs/autods3d"

if [ ! -x "$PREFIX/bin/conda" ]; then
    echo "== installing miniforge in $PREFIX"
    TMP=$(mktemp -d)
    curl -fsSL -o "$TMP/Miniforge3.sh" \
        https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh
    bash "$TMP/Miniforge3.sh" -b -p "$PREFIX"
    rm -rf "$TMP"
fi

if [ ! -x "$ENV/bin/python" ]; then
    echo "== creating the Python 3.12 environment $ENV"
    "$PREFIX/bin/conda" create -y -p "$ENV" python=3.12
fi

# Use only this environment: not the user's own packages (~/.local) or
# PYTHONPATH, which otherwise make pip skip packages it thinks are installed
# (e.g. PyTorch's CUDA libraries) and remove the user's copies.
export PYTHONNOUSERSITE=1
unset PYTHONPATH PYTHONHOME
PY=("$ENV/bin/python" -s -E)
if [ -n "$(ls -A "$HOME/.local/lib/python3.12/site-packages" 2>/dev/null)" ]; then
    echo "(note: your own Python 3.12 packages in ~/.local are ignored)"
fi

echo "== installing packages (as tested on Windows, Dec 2026)"
"${PY[@]}" -m pip install --upgrade pip
"${PY[@]}" -m pip install torch==2.5.1 --index-url https://download.pytorch.org/whl/cu121
"${PY[@]}" -m pip install numpy==1.26.4 scipy==1.14.1 scikit-learn==1.5.2 tifffile==2024.2.12 \
    matplotlib==3.9.2 scikit-image==0.24.0 tqdm==4.66.5 pandas==2.2.3

echo "== checking (including everything AutoDS3D imports)"
"${PY[@]}" -c "import torch, numpy, scipy, sklearn, tifffile, matplotlib, skimage, tqdm, pandas; print('torch', torch.__version__, '| CUDA build', torch.version.cuda, '|', torch.__file__)"
MPLBACKEND=Agg "${PY[@]}" -W ignore::SyntaxWarning -c "import sys; sys.path.insert(0, '/nfs/turbo/lsa-sveatch/group/global mfiles/AutoDS3D'); import DS3Dplus.ds3d_utils, DS3Dplus.training_utils; print('AutoDS3D (DS3Dplus) imports: ok')"
chmod -R a+rX "$PREFIX" 2>/dev/null || true

cat <<EOF

Done. Python for 'cnn' fitting: $ENV/bin/python
Check the GPU from a compute node (a few minutes in the queue):
    srun --account=sveatch0 --partition=spgpu --gpus=1 --time=00:05:00 \\
        "$ENV/bin/python" -s -E -c "import torch; print(torch.cuda.is_available(), torch.cuda.get_device_name(0))"
EOF
