function [P, CRLB, LL] = gaussmlev2_cuda_ptx(data, PSFSigma, iterations, fittype, varargin)
% GAUSSMLEV2_CUDA_PTX same fits as gaussmlev2_cuda, without a compiled MEX file
%    [P, CRLB, LL] = GAUSSMLEV2_CUDA_PTX(DATA, PSFSIGMA, ITERATIONS, FITTYPE, ...)
%    takes the same inputs and returns the same outputs as the gaussmlev2_cuda
%    MEX files (see GAUSSMLEV2), using the same CUDA kernels
%    (src/updated/GPUgaussMLEv2.cu) compiled to PTX (ptx/gaussmlev2.ptx) and
%    run through MATLAB's parallel.gpu.CUDAKernel.
%
%    The MEX files are linked to a particular CUDA runtime library (for example
%    gaussmlev2_cuda.mexa64 needs libcudart.so.7.5) and fail where it is not
%    installed, e.g. on the Great Lakes cluster. PTX is compiled for the local
%    GPU by the NVIDIA driver when loaded, so this works on Windows and Linux
%    with any GPU of compute capability >= 5.2 and a driver supporting CUDA 12.2.
%    Requires the Parallel Computing Toolbox.
%
%    Extra inputs: fittype 3: Ax, Ay, Bx, By, gamma, d[, PSFSigma_y];
%                  fittypes 5, 6: background array (same size as DATA).
%    Outputs (single): P and CRLB are Nfits x number of parameters, LL is Nfits x 1.
%    Parameters in the same order as the MEX files (the first two are the
%    positions along the 1st and 2nd array dimension; see FITPSF_GPUMLE), with
%    4 (fittype 1), 5 (fittypes 2, 3, 5), 6 (fittype 4) or 3 (fittype 6) columns.

persistent kernels ptxfile
here = fileparts(mfilename('fullpath'));
f = fullfile(here, 'ptx', 'gaussmlev2.ptx');
if isempty(kernels) || ~strcmp(ptxfile, f)
    kernels = containers.Map('KeyType', 'double', 'ValueType', 'any');
    ptxfile = f;
end

if ~isa(data, 'single'), data = single(data); end
sz = size(data, 1);
if size(data, 2) ~= sz, error('gaussmlev2_cuda_ptx: fit box must be square'); end
if sz > 21, error('gaussmlev2_cuda_ptx: fit box must be at most 21 x 21 pixels'); end
n = size(data, 3);
if n == 0
    P = zeros(0, nparams(fittype), 'single'); CRLB = P; LL = zeros(0, 1, 'single');
    return
end

% kernel name and prototype (from GPUgaussMLEv2.cu); non-const pointers are outputs
plain = 'float *, float, int, int, float *, float *, float *, int';
nobg  = 'float *, float, float *, int, int, float *, float *, float *, int';
switch fittype
    case 1, name = 'kernel_MLEFit';           proto = plain;
    case 2, name = 'kernel_MLEFit_sigma';     proto = plain;
    case 3, name = 'kernel_MLEFit_z';         proto = 'float *, float, float, float, float, float, float, float, float, int, int, float *, float *, float *, int';
    case 4, name = 'kernel_MLEFit_sigmaxy';   proto = plain;
    case 5, name = 'kernel_MLEFit_sigma_no_b'; proto = nobg;
    case 6, name = 'kernel_MLEFit_no_b';      proto = nobg;
    otherwise, error('gaussmlev2_cuda_ptx: unknown fittype %d', fittype);
end
if ~isKey(kernels, fittype)
    kernels(fittype) = parallel.gpu.CUDAKernel(ptxfile, proto, name);
end
k = kernels(fittype);

% same block size as the MEX file: the kernels keep BlockSize regions in shared
% memory of 3872 floats
bs = min(64, max(4, floor(15000/4/sz/sz)));
k.ThreadBlockSize = bs;
k.GridSize = ceil(n/bs);

np = nparams(fittype);
z = @(m) zeros(m, 1, 'single', 'gpuArray');
d = gpuArray(data);
switch fittype
    case {1, 2, 4}
        [~, Pg, Cg, Lg] = feval(k, d, single(PSFSigma), int32(sz), int32(iterations), ...
            z(n*np), z(n*np), z(n), int32(n));
    case 3
        a = cellfun(@single, varargin(1:6), 'UniformOutput', false);
        if numel(varargin) >= 7, sy = single(varargin{7}); else, sy = single(PSFSigma); end
        [~, Pg, Cg, Lg] = feval(k, d, single(PSFSigma), a{:}, sy, int32(sz), int32(iterations), ...
            z(n*np), z(n*np), z(n), int32(n));
    case {5, 6}
        if isempty(varargin), error('gaussmlev2_cuda_ptx: fittype %d needs a background array', fittype); end
        bg = gpuArray(single(varargin{1}));
        [~, ~, Pg, Cg, Lg] = feval(k, d, single(PSFSigma), bg, int32(sz), int32(iterations), ...
            z(n*np), z(n*np), z(n), int32(n));
end
P = reshape(gather(Pg), n, np);
CRLB = reshape(gather(Cg), n, np);
LL = gather(Lg);
end

function np = nparams(fittype)
np = [4 5 5 6 5 3];
np = np(fittype);
end
