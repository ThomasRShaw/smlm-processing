function cal = make_scmos_calibration(darks, flats, varargin)
% MAKE_SCMOS_CALIBRATION per-pixel sCMOS camera calibration from dark and flat movies
%    CAL = MAKE_SCMOS_CALIBRATION(DARKS, FLATS) measures, for every pixel of
%    the full sensor:
%      offset       counts with no light, at zero exposure
%      dark_current counts per second (offset grows with exposure)
%      read_var     read noise variance, counts^2
%      gain         counts per photo-electron
%      bad          pixels to repair before fitting (see below)
%
%    DARKS and FLATS are cell arrays of movie file names (full-sensor movies
%    with Andor *_timestamp.mat files; the exposure is read from those).
%      - darks: no light, at two or more exposures (offset and dark current).
%      - flats: uniform light at several intensities, at least two of them
%        at the same exposure as one of the darks (gain).
%    Movies are read one frame at a time (full-sensor movies are several GB).
%
%    Variances are measured from differences of consecutive frames,
%    var = mean((I(k+1) - I(k)).^2)/2, so slow changes of the light level
%    and fixed patterns do not count as noise. The gain is the slope of
%    (flat variance - dark variance) against (flat mean - dark mean) at one
%    exposure: the photon transfer curve, fitted through the origin.
%
%    Bad pixels: read noise above BadNoise x the median (default 5, e.g.
%    "telegraph" pixels that jump between levels), gain outside BadGain x the
%    median (default [0.5 2]), or dark current above BadDark x the median plus
%    5 counts/s (default 10).
%
%    CAL = MAKE_SCMOS_CALIBRATION(..., 'Camera', name, 'SaveAs', file) also
%    names the camera and saves CAL to a .mat file, used through
%    camera_specs.calibration_fname (see calibrate_scmos).
%
%    Example (Zyla 4.2 PLUS, Dec 2026):
%      D = 'L:\data\Yuhan\20261201\sCOMS_cal';
%      darks = fullfile(D, {'01_dark_0.1','01_dark_0.2','01_dark_0.5','01_dark_1.4'}, 'movie001.tif');
%      flats = fullfile(D, {'flat_01_30mw_0.2s','flat_02_60mw_0.2s','flat_03_90mw_0.2s', ...
%                           'flat_04_120mw_0.2s','flat_05_150mw_0.2s'}, 'movie001.tif');
%      cal = make_scmos_calibration(darks, flats, 'Camera', 'ZYLA-4.2P-USB3', 'SaveAs', 'zyla_cal.mat');

p = inputParser;
p.addParameter('Camera', '');
p.addParameter('SaveAs', '');
p.addParameter('BadNoise', 5);
p.addParameter('BadGain', [0.5 2]);
p.addParameter('BadDark', 10);
p.addParameter('MaxFrames', Inf); % (for quick tests)
p.parse(varargin{:});
o = p.Results;
darks = cellstr(darks);
flats = cellstr(flats);

% ---- per-movie mean and frame-difference variance
D = cellfun(@(f) movie_stats(f, o.MaxFrames), darks);
F = cellfun(@(f) movie_stats(f, o.MaxFrames), flats);
sz = size(D(1).mean);
assert(all(arrayfun(@(s) isequal(size(s.mean), sz), [D, F])), ...
    'make_scmos_calibration: all movies must have the same size (the full sensor).');

% ---- offset and dark current: dark mean = offset + dark_current*exposure
td = [D.exposure];
assert(numel(unique(td)) >= 2, 'make_scmos_calibration: darks at two or more exposures are needed.');
[offset, dark_current] = line_fit(td, cat(3, D.mean));

% ---- read noise: dark variance extrapolated to zero exposure (dark current adds noise)
[read_var, ~] = line_fit(td, cat(3, D.var));
read_var = max(read_var, min(cat(3, D.var), [], 3)*0.5); % (guard against a negative fit)

% ---- gain: photon transfer curve at the exposure that has the most flats
tf = [F.exposure];
texp = mode(tf);
use = abs(tf - texp) < 1e-6;
id = find(abs(td - texp) < 1e-6, 1);
assert(nnz(use) >= 2 && ~isempty(id), ['make_scmos_calibration: need at least two flats ' ...
    'at the exposure of one of the darks (%.3g s).'], texp);
x = cat(3, F(use).mean) - D(id).mean;   % signal, counts
y = cat(3, F(use).var) - D(id).var;     % shot noise variance, counts^2
gain = sum(x.*y, 3)./sum(x.^2, 3);      % counts per electron
signal_e = squeeze(median(median(x, 1), 2))'./median(gain(:));

% ---- bad pixels
mg = median(gain(:));
md = median(dark_current(:));
bad_noise = sqrt(read_var) > o.BadNoise*median(sqrt(read_var(:)));
bad_gain = ~(gain > o.BadGain(1)*mg & gain < o.BadGain(2)*mg);
bad_dark = dark_current > o.BadDark*abs(md) + 5;
bad = bad_noise | bad_gain | bad_dark;

cal.camera = o.Camera;
cal.date = datetime;
cal.sensor_size = sz;
cal.offset = single(offset);
cal.dark_current = single(dark_current);
cal.read_var = single(read_var);
cal.gain = single(gain);
cal.bad = bad;
cal.summary = struct('offset_median', median(offset(:)), ...
    'dark_current_median', md, 'read_noise_median_counts', median(sqrt(read_var(:))), ...
    'read_noise_median_e', median(sqrt(read_var(:)))/mg, 'gain_median', mg, ...
    'gain_percentiles_1_99', prctile(gain(:), [1 99]), 'flat_signal_e', signal_e, ...
    'bad_pixels', nnz(bad), 'bad_noise', nnz(bad_noise), 'bad_gain', nnz(bad_gain), ...
    'bad_dark', nnz(bad_dark));
cal.source.darks = darks;
cal.source.dark_exposures = td;
cal.source.flats = flats;
cal.source.flat_exposures = tf;
cal.source.gain_exposure = texp;
cal.source.frames = [D.nframes, F.nframes];
cal.method = ['make_scmos_calibration: frame-difference variances; offset and dark current ' ...
    'from a line fit of dark mean vs exposure; gain from the photon transfer curve through the origin'];
cal.version = 1;

s = cal.summary;
fprintf(['make_scmos_calibration: offset %.1f counts, dark current %.2f counts/s, read noise %.2f counts ' ...
    '(%.2f e-), gain %.3f counts/e- (1-99%%: %.3f-%.3f), bad pixels %d (%.2f%%: noise %d, gain %d, dark %d)\n'], ...
    s.offset_median, s.dark_current_median, s.read_noise_median_counts, s.read_noise_median_e, ...
    s.gain_median, s.gain_percentiles_1_99, s.bad_pixels, 100*s.bad_pixels/numel(bad), ...
    s.bad_noise, s.bad_gain, s.bad_dark);
if ~isempty(o.SaveAs)
    save(o.SaveAs, '-struct', 'cal', '-v7.3');
    fprintf('saved %s\n', o.SaveAs);
end
end


function s = movie_stats(fname, maxframes)
% per-pixel mean and frame-difference variance, one frame at a time
ts = get_timestamp(fname);
t = Tiff(fname, 'r');
cleanup = onCleanup(@() t.close());
prev = double(t.read());
s1 = prev;
sd = zeros(size(prev));
n = 1;
tic
while ~t.lastDirectory() && n < maxframes
    try
        t.nextDirectory();
        I = double(t.read());
    catch ME % e.g. a movie cut short while saving
        warning('make_scmos_calibration:badFrame', '%s: frame %d unreadable (%s); using the first %d frames', ...
            fname, n + 1, ME.message, n);
        break
    end
    s1 = s1 + I;
    sd = sd + (I - prev).^2;
    prev = I;
    n = n + 1;
end
s.mean = s1/n;
s.var = sd/(2*(n - 1));
s.nframes = n;
s.exposure = ts.exposure;
[~, name, ext] = fileparts(fileparts(fname)); name = [name ext];
fprintf('  %s: %d frames, %.3g s exposure, mean %.1f, var %.1f counts (%.0f s)\n', ...
    name, n, ts.exposure, median(s.mean(:)), median(s.var(:)), toc);
end

function [a, b] = line_fit(t, Y)
% per-pixel least-squares line Y = a + b*t (Y: rows x cols x numel(t))
t = reshape(t, 1, 1, []);
tm = mean(t);
Ym = mean(Y, 3);
b = sum((t - tm).*(Y - Ym), 3)./sum((t - tm).^2);
a = Ym - b*tm;
end
