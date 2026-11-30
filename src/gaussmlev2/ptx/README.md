# gaussmlev2 kernels as PTX

`gaussmlev2.ptx` contains the single-emitter fitting kernels from
`../src/updated/GPUgaussMLEv2.cu` (Keith Lidke, Lidke lab), compiled to PTX.
`../gaussmlev2_cuda_ptx.m` runs them through MATLAB's
`parallel.gpu.CUDAKernel`, and `gaussmlev2` tries it first.

## Why PTX

The `gaussmlev2_cuda*.mex*` files are linked to one specific CUDA runtime
library. For example, `gaussmlev2_cuda.mexa64` needs `libcudart.so.7.5`, so
they fail on computers that don't have that library installed, such as the
Great Lakes cluster.

PTX doesn't have that problem. The NVIDIA driver compiles it for the local GPU
when it is loaded, so the same file works on Windows and Linux. It needs:

- an NVIDIA GPU with compute capability 5.2 or newer;
- a driver that supports CUDA 12.2 or newer;
- the Parallel Computing Toolbox.

## Testing

On `movie1` of `060922_MPAct_GG_JSP` (37,676 regions), the PTX results are
bit-for-bit identical to `gaussmlev2_cuda.mexw64` for fittypes 1, 2, 4, 5
and 6.

## Rebuilding

Rebuild after changing `GPUgaussMLEv2.cu`. The source includes `mex.h`, so
nvcc needs MATLAB's `extern/include` folder.

On Linux, for example on Great Lakes after `module load cuda`:

    nvcc -ptx -arch=compute_52 -I <matlabroot>/extern/include \
         -o gaussmlev2.ptx ../src/updated/GPUgaussMLEv2.cu

On Windows, also give nvcc the Visual C++ compiler:

    nvcc -ptx -arch=compute_52 -I "C:\Program Files\MATLAB\R2022a\extern\include" ^
         -ccbin "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Tools\MSVC\14.39.33519\bin\Hostx64\x64" ^
         -o gaussmlev2.ptx ..\src\updated\GPUgaussMLEv2.cu

If you change a kernel's arguments, update the prototype strings in
`gaussmlev2_cuda_ptx.m` to match.
