function specs = cameraspec_default(varargin)

specs.type = 'emccd';
specs.name = 'iXon 888';
specs.offset = 100;

specs.pixel_size = 16; % Pixel size in microns
specs.magnification = 100;

% sCMOS only (see calibrate_scmos): per-pixel calibration made by
% make_scmos_calibration, and whether to add the read noise variance
specs.calibration_fname = '';
specs.add_read_var = true;
