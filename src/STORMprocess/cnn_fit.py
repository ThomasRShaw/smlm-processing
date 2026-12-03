"""Localize emitters with a trained AutoDS3D network (called by cnn_fit_movie.m).

Usage:  python cnn_fit.py request.json

request.json (written by cnn_fit_movie.m):
  autods3d_dir  folder containing the AutoDS3D package DS3Dplus
  model_dir     folder with net.pt and param.pickle (from AutoDS3D training)
  input         raw float32 file: frames of the preprocessed movie, C order (frame, row, column)
  shape         [frames, rows, columns]
  output        CSV file to write: frame, x_px, y_px, z_nm, score
  threshold     detection threshold of the AutoDS3D decoder
  device        'auto' (CUDA GPU, Apple GPU, else CPU), 'cuda', 'mps' or 'cpu'
  pixel_nm      expected pixel size in the sample (camera pixel / magnification), checked
                against the model (optional)

Coordinates: x_px, y_px are 1-based pixel coordinates in the input image (the centre of the
first pixel is 1); the AutoDS3D decoder gives positions relative to the image centre.
z_nm is in the axial coordinate of the model (nm). score is the decoder's peak value.

Works on Windows, macOS and Linux; needs torch, numpy, and for DS3Dplus scipy, scikit-learn,
scikit-image and matplotlib.
"""
import csv
import json
import os
import pickle
import sys
import time
from pathlib import Path

import numpy as np
import torch

os.environ.setdefault('MPLBACKEND', 'Agg')  # DS3Dplus imports matplotlib; batch nodes have no display


def pick_device(name):
    if name == 'auto':
        if torch.cuda.is_available():
            return torch.device('cuda:0')
        if getattr(torch.backends, 'mps', None) is not None and torch.backends.mps.is_available():
            return torch.device('mps')
        return torch.device('cpu')
    return torch.device(name)


def main(request_file):
    req = json.loads(Path(request_file).read_text(encoding='utf-8'))
    sys.path.insert(0, str(Path(req['autods3d_dir'])))
    from DS3Dplus.ds3d_utils import Volume2XYZ  # also needed to unpickle the network

    device = pick_device(req.get('device', 'auto'))
    model_dir = Path(req['model_dir'])
    with open(model_dir / 'param.pickle', 'rb') as f:
        params = pickle.load(f)
    params = dict(params, device=device, threshold=float(req['threshold']))
    # net.pt holds the whole network object (AutoDS3D saves it that way)
    checkpoint = torch.load(model_dir / 'net.pt', map_location='cpu', weights_only=False)
    net = checkpoint['net']
    net.load_state_dict(checkpoint['state_dict'])
    net = net.to(device).eval()
    decoder = Volume2XYZ(params)

    ps_um = float(params['ps_xy'])
    if req.get('pixel_nm') and abs(ps_um * 1000 - req['pixel_nm']) > 0.01 * req['pixel_nm']:
        raise ValueError(f"The model was trained for {ps_um * 1000:.2f} nm pixels, but the camera "
                         f"settings give {req['pixel_nm']:.2f} nm (pixel size / magnification).")
    if params.get('project_01', False):
        print('cnn_fit: this model normalizes each frame to 0-1 (project_01)', flush=True)

    n, h, w = (int(v) for v in req['shape'])
    stack = np.fromfile(req['input'], dtype=np.float32).reshape(n, h, w)
    print(f'cnn_fit: {n} frames of {h} x {w} px on {device}; model z range '
          f'{params["zrange"][0] * 1000:.0f} to {params["zrange"][1] * 1000:.0f} nm', flush=True)

    t0 = time.time()
    rows = []
    for k in range(n):
        im = np.ascontiguousarray(stack[k])
        if params.get('project_01', False):
            span = float(im.max() - im.min())
            im = (im - im.min()) / span if span > 0 else np.zeros_like(im)
        with torch.inference_mode():
            vol = net(torch.from_numpy(im)[None, None].to(device))
            xyz, scores = decoder(vol)
        if xyz is None:
            continue
        for (x, y, z), s in zip(xyz, scores):
            rows.append((k + 1, x / ps_um + (w + 1) / 2, y / ps_um + (h + 1) / 2, z * 1000, float(s)))
    with open(req['output'], 'w', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['frame', 'x_px', 'y_px', 'z_nm', 'score'])
        writer.writerows(rows)
    print(f'cnn_fit: {len(rows)} localizations ({time.time() - t0:.0f} s)', flush=True)


if __name__ == '__main__':
    main(sys.argv[1])
