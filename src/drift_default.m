function options = drift_default(units, fit_type)

if isstruct(units) % they passed in data
    data = units.data;
    units = units.units;
    hasdata = true;
else
    hasdata = false;
end

fac = 1;
if nargin < 1
    units = 'px';
end

if nargin < 2
    fit_type = 'gaussianPSF';
    if hasdata && ~isempty(data) && isfield(data{1}, 'z')
        fit_type = 'spline'; % 3D data: correct z drift too
    end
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
        
options.channel = 1;
      
if hasdata
    options.npoints_for_alignment = size(data{1},1);
    options.nframes_per_alignment = size(data{1},2);
else
    options.npoints_for_alignment= 10;
    options.nframes_per_alignment= 500;
end
options.interp_method= 'linear';
options.psize_for_alignment= 30*fac;
options.rmax_shift = 2000*fac;
options.rmax= 400*fac;
options.sigma_startpt = 50*fac;
options.update_reference_flag= true;
options.include_diagnostics = true;
options.units = units;
switch fit_type
    case 'gaussianPSF'
        options.correctz = 0;
    case {'spline', 'cnn'}
        options.correctz = 1;
    otherwise
        options.correctz = 0;
end

% new driftspecs for the mean shift algorithm
options.outlier_error = 50*fac;
options.delta_broad = 100*fac;
options.delta_narrow_ratio = 3;
options.calc_error = 1;
options.broadsweep = 0;
options.fix_nframes_per_alignment = 1;
options.skip_correction = 0;

% options for limiting which data are compared (used by compute_drift_meanshift_2D)
options.local_tbins_flag = 1;   % 1 = only compare time blocks that are close in time
options.local_tbin_width = 10;  % how many time blocks ahead each block is compared with
options.downsample_flag = 0;    % 1 = randomly downsample localizations in each frame
options.points_per_frame = 100; % localizations kept per frame when downsampling

% z jumps, e.g. from focus hardware (see find_z_jumps; used when there is no
% notification file)
options.zjump_detect = 0;
options.zjump_min = 30*fac;
options.zjump_direction = 'opposite';
options.zjump_exclude = 15;
options.zjump_bin_frames = 0; % 0 = automatic

options.version = 0.3;


