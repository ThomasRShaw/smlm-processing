# Multi-emitter fitting kernel (`mfa_free`)

GPU kernel used by `fitpsf_gpumfa.m` when STORMprocess specs have
`fit_method = 'multiemitter'`.

- `mfa_free.cu`: CUDA source.
- `mfa_free.ptx`: compiled kernel, loaded by MATLAB with
  `parallel.gpu.CUDAKernel`. PTX is translated for the local GPU when it is
  loaded, so the same file works on Windows and Linux. It runs on any NVIDIA
  GPU with compute capability 5.2 or newer (for example the T1000, V100, A40,
  A100 and RTX 6000 GPUs). The NVIDIA driver must support CUDA 12.2 or newer,
  because that toolkit version was used to compile it.

## Method

Each GPU thread fits one square region with 1, 2, ... `mfa_nmax` (at most 5)
emitters. Each emitter is a pixel-integrated symmetric Gaussian of fixed width
(`PSFwidth`) with its own x, y and intensity, and the region has one shared
background. The fit is Poisson maximum likelihood (Newton-Raphson).

- **Adding emitters.** Emitter N+1 starts at the largest 3x3 residual. It is
  kept only if three conditions hold:
  - the nested likelihood-ratio test 2(LL(N+1) - LL(N)) (chi-square, 3 degrees
    of freedom) gives p < `mfa_pvalue`;
  - every emitter has at least `mfa_minI` photons;
  - no two emitters are closer than `mfa_minsep` pixels.
- **Uncertainties** are Cramer-Rao lower bounds from the Fisher information.
- **Widths.** Each kept emitter's PSF width is measured afterwards. Its x, y,
  intensity, width and the background are refitted while the other emitters
  are held fixed. The widths do not affect how many emitters are kept, and
  they are reported for culling.

## Credits and license

This is based on the method of F Huang, SL Schwartz, JM Byars and KA Lidke
(2011), "Simultaneous multiple-emitter fitting for single molecule
super-resolution imaging", Biomed Opt Express 2:1377.

It is also adapted from the CUDA kernels in smite
(<https://github.com/LidkeLab/smite>): `kernel_gaussMFA`,
`kernel_MLEFit_XYNB_` and `GPUgaussLib.cuh`. Their MIT license is:

> MIT License
>
> Copyright (c) 2020 Keith A. Lidke
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

How `mfa_free` differs from `kernel_gaussMFA`:

- intensities are fitted rather than fixed;
- the number of emitters is chosen by a nested likelihood-ratio test rather
  than a goodness-of-fit p-value;
- emitters must meet a minimum intensity and a minimum separation;
- Cramer-Rao uncertainties are reported;
- each emitter's width is measured separately;
- pixel centres are at integer coordinates.

## Recompiling

After editing `mfa_free.cu`, rebuild the PTX with the NVIDIA CUDA toolkit.

On Linux, for example on Great Lakes after `module load cuda`:

    nvcc -ptx -arch=compute_52 -o mfa_free.ptx mfa_free.cu

On Windows, give nvcc the Visual C++ compiler, for example:

    nvcc -ptx -arch=compute_52 -ccbin "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Tools\MSVC\14.39.33519\bin\Hostx64\x64" -o mfa_free.ptx mfa_free.cu

If you change the kernel's arguments, update the prototype string in
`fitpsf_gpumfa.m` to match.
