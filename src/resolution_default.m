function options = resolution_default(units)

fac = 1;
if nargin < 1
    units = 'px';
end

switch units
    case 'nm'
        fac = 1;
    case {'pix', 'px', 'pixel', 'pixels'}
        fac = 1/160;
        units = 'px';
    case 'um'
        fac = 1e-3;
end
   
options.Npts = 12;
options.rmax = 200*fac;
options.binsize = 5*fac;
options.units = units;
options.show_diagnostics = 0;
options.version = 0.1;

% add in fields from prior version
options.maxr = 500*fac;
options.how = 'sequential';
options.niter = 5;
options.binsize = 10*fac;
options.units = units;
options.range = [.1 .9 .1 .9 .2 .8];

% options for the published method (calc_resolution_lsf -> spacetime_resolution
% from smlm-analysis), used for 2D (gaussianPSF) channels. The fields above
% are used by the older method, which is still used for 3D (spline) channels.
options.lsf_rmax = 250*fac;           % largest separation r used
options.lsf_binsize = 5*fac;          % r bin width (r = binsize/2 : binsize : rmax)
options.lsf_NTauBin = 10;             % number of time-separation (tau) bins
options.lsf_Bootstrap = false;        % bootstrapped confidence intervals (slow)
options.lsf_SigmaStartpoint = 10*fac; % starting guess for the fit
options.lsf_TEdgeMethod = 'actual';   % 'actual' or 'unif' time edge correction
options.lsf_show_plot = true;         % plot resolution vs. tau
options.spacewin = [];                % region of interest, drawn with spacewin_gui

% 3D (spline) channels: the published method extended to z (calc_resolution_lsf_3d);
% also uses the lsf_* options above
options.lsf3d_zcut = 100*fac;         % xy resolution: only pairs with |dz| below this
options.lsf3d_xycut = 60*fac;         % z resolution: only pairs closer than this laterally
options.lsf3d_zfit = 200*fac;         % z resolution: fit |dz| up to this
options.version = 0.3;


end