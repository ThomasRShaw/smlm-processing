function [Iall, var] = calibrate_scmos(Iall, specs, timestamp)
% CALIBRATE_SCMOS convert sCMOS camera counts to photo-electrons, pixel by pixel
%    [I, VAR] = CALIBRATE_SCMOS(I, CAMERA_SPECS, TIMESTAMP) uses the
%    per-pixel calibration in CAMERA_SPECS.calibration_fname (made by
%    make_scmos_calibration; found on any lab computer via lab_path) for
%    the part of the sensor the movie was taken with (TIMESTAMP.cropdims, see
%    fix_scmos_timestamp):
%
%      I = (counts - offset - dark_current*exposure) ./ gain   (photo-electrons)
%
%    Bad pixels (cal.bad, e.g. "telegraph" pixels that jump between levels)
%    are replaced in each frame by the mean of their good neighbours.
%
%    VAR is the read noise variance in photo-electrons^2 (read_var/gain^2;
%    bad pixels get the median). Unless CAMERA_SPECS.add_read_var is false,
%    VAR is also added to I, so that pixel variance = mean, as Poisson
%    fitting assumes (the approximation of Huang et al., Nat Methods 2013;
%    calibrate_emccd adds the read noise for the same reason).

if ~isfield(specs, 'calibration_fname') || isempty(specs.calibration_fname)
    error('calibrate_scmos:noCalibration', ['sCMOS camera: no calibration file. Set one ' ...
        '(camera_specs.calibration_fname, "sCMOS calibration" in the fitting settings); ' ...
        'make it with make_scmos_calibration.']);
end
cal = load_calibration(specs.calibration_fname);

rows = timestamp.cropdims(1):timestamp.cropdims(2);
cols = timestamp.cropdims(3):timestamp.cropdims(4);
[h, w, nf] = size(Iall);
if numel(rows) ~= h || numel(cols) ~= w
    error('calibrate_scmos:size', ['calibrate_scmos: the movie is %d x %d pixels, but its ' ...
        'timestamp says %d x %d (AOI).'], h, w, numel(rows), numel(cols));
end
if rows(end) > cal.sensor_size(1) || cols(end) > cal.sensor_size(2)
    error('calibrate_scmos:sensor', 'calibrate_scmos: the AOI is outside the calibrated sensor.');
end

exposure = timestamp.exposure;
offset = double(cal.offset(rows, cols)) + double(cal.dark_current(rows, cols))*exposure;
gain = double(cal.gain(rows, cols));
bad = cal.bad(rows, cols);
var = double(cal.read_var(rows, cols))./gain.^2;
var(bad) = median(var(~bad));
gain(bad) = median(gain(~bad));

Iall = (double(Iall) - offset)./gain;

if any(bad(:))
    good = double(~bad);
    k = ones(3);
    nn = conv2(good, k, 'same');
    for f = 1:nf
        I = Iall(:, :, f);
        fill = conv2(I.*good, k, 'same')./nn;
        I(bad) = fill(bad);
        Iall(:, :, f) = I;
    end
    still = bad & ~(nn > 0); % no good neighbour at all (clusters): local median
    if any(still(:))
        Iall(repmat(still, 1, 1, nf)) = median(Iall(:));
    end
end

if ~isfield(specs, 'add_read_var') || specs.add_read_var
    Iall = Iall + var;
end
end


function cal = load_calibration(fname)
% load once per MATLAB session (the full-sensor maps are ~80 MB)
persistent cache
f = lab_path(fname);
d = dir(f);
if isempty(d)
    error('calibrate_scmos:noFile', 'sCMOS calibration file %s not found.', fname);
end
key = [f, '|', num2str(d.datenum)];
if isempty(cache) || ~strcmp(cache.key, key)
    cache.cal = load(f, 'offset', 'dark_current', 'read_var', 'gain', 'bad', 'sensor_size', 'camera');
    cache.key = key;
end
cal = cache.cal;
end
