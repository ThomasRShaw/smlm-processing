function [res, info] = calc_resolution_lsf_3d(data, record, options)
% CALC_RESOLUTION_LSF_3D lateral and axial resolution of one 3D channel
%    [RES, INFO] = CALC_RESOLUTION_LSF_3D(DATA, RECORD, OPTIONS) estimates
%    the resolution (localization spread function) of the 3D localizations
%    in DATA (movies x frames struct array with fields x, y, z, in nm) by
%    extending the published method of SPACETIME_RESOLUTION
%
%      TR Shaw, FJ Fazekas, S Kim, JC Flanagan-Natoli, ER Sumrall, SL Veatch.
%      2022. Estimating the localization spread function of static
%      single-molecule localization microscopy images. Biophys J 121,
%      2906-2920.
%
%    to z. As in the published method, pairs of localizations are counted by
%    separation in space and in time (tau), normalized with the published
%    spatial and temporal edge corrections, averaged into tau bins, and the
%    correlation at the longest tau is subtracted from that at each shorter
%    tau. What remains is the contribution of repeated localizations of the
%    same molecules, which is fitted with A*exp(-d^2/(4 s^2)):
%
%      xy: pairs with |dz| < OPTIONS.lsf3d_zcut, by lateral separation r.
%          This is the published 2D calculation, restricted to pairs at
%          similar depth (fewer unrelated pairs from other depths). The cut
%          removes the same fraction of pairs at every r, so it does not
%          change the fitted width.
%      z:  pairs with lateral separation < OPTIONS.lsf3d_xycut, by |dz|,
%          fitted for |dz| < OPTIONS.lsf3d_zfit.
%
%    RES = [s_xy, s_z]: the weighted averages over tau bins, as corrdata.S of
%    SPACETIME_RESOLUTION. OPTIONS is a res_specs struct (RESOLUTION_DEFAULT):
%    lsf_rmax, lsf_binsize, lsf_NTauBin, lsf_SigmaStartpoint, lsf_TEdgeMethod,
%    lsf_show_plot, spacewin (lateral region of interest), and the lsf3d_*
%    settings above. Bootstrap errors are not available for 3D.
%
%    Uses the edge corrections of smlm-analysis (published code; must be on
%    the MATLAB path) and the 3D pair finder crosspairs_3D of the lab
%    crosspairs package, in chunks to bound memory.

require_code();
t0 = tic; % progress notes: note(t0, ...)
if ~isfield(options, 'spacewin') || isempty(options.spacewin) || ~spacewin_isvalid(options.spacewin)
    error('calc_resolution_lsf_3d:noSpacewin', ...
        'No valid region of interest (options.spacewin). Draw one with spacewin_gui.');
end
o = fill_3d_defaults(options);

% ---- points, in frames (see calc_resolution_lsf: avoids rounding problems
% in the published tau checks); converted back to seconds at the end
[x, y, z, t, timewin, frame_time] = points_with_times(data, record);
t = t/frame_time; timewin = timewin/frame_time;
inds = spacewin_isinside(x, y, o.spacewin) & timewin_isinside(t, timewin);
x = x(inds); y = y(inds); z = z(inds); t = t(inds);
note(t0, '%d localizations in the region of interest (%s, %s), %d movies\n', numel(x), ...
    o.spacewin.type, region_size(o.spacewin), size(timewin, 1));

% ---- separations, as in spacetime_resolution / spacetime_acor
Dr = o.lsf_binsize;
redges = 0:Dr:o.lsf_rmax;     r = redges(2:end) - Dr/2;
zedges = 0:Dr:o.lsf_rmax;     dzc = zedges(2:end) - Dr/2;
timevec = sort(unique(t));
dtau = timevec(2) - timevec(1);
tau = dtau:dtau:(timevec(end) - timevec(1));
tauedges = [tau - dtau/2, tau(end) + dtau/2];

note(t0, 'counting pairs (%d time separations, up to %.0f frames)\n', numel(tau), tau(end));
[Nxy, Nz] = count_pairs_3d(x, y, z, t, redges, zedges, o.lsf3d_zcut, o.lsf3d_xycut, tauedges, t0);

% ---- normalization (published spacetime_acor), times a constant for the cuts
area = spacewin_area(o.spacewin);
T = timewin_duration(timewin);
density = numel(x)/area/T;
note(t0, 'time edge correction (%s)\n', o.lsf_TEdgeMethod);
switch lower(o.lsf_TEdgeMethod)
    case 'actual', time_edge_cor = time_edge_correction_density(t, tauedges, timewin);
    otherwise,     time_edge_cor = time_edge_correction_unif(tauedges, timewin);
end
time_edge_cor = time_edge_cor(:)';
note(t0, 'spatial edge correction (%s region, %d distances)\n', o.spacewin.type, numel(r));
edge_cor = spatial_edge_correction(o.spacewin, r);
edge_cor = edge_cor(:);
[fz, pz0] = z_pair_fraction(z, o.lsf3d_zcut);   % fraction of random pairs with |dz| < zcut; density at dz = 0
basic = T*area*density^2*dtau;
Norm_xy = basic * (2*pi*r(:)*Dr) .* edge_cor * fz .* time_edge_cor;
rin = r(r < o.lsf3d_xycut);                          % lateral disk for the z pairs
disk = sum(2*pi*rin(:)*Dr .* edge_cor(r < o.lsf3d_xycut)); % (edge correction at rin: already calculated)
Norm_z = basic * disk * (2*Dr*pz0) * ones(numel(dzc), 1) .* time_edge_cor;
g_xy = Nxy./Norm_xy;

% ---- tau bins: published 'logspace' method, chosen from the xy correlation
taumaxind = guess_taumax_from_g(g_xy, r, tau, 25, .5);
bins = unique(round(logspace(log10(1), log10(taumaxind), o.lsf_NTauBin)));
bins(end+1) = numel(tau);
taubinedges = tau(bins);
taubincenters = taubinedges(2:end) - diff(taubinedges)/2;

note(t0, 'fitting %d time bins\n', numel(bins) - 1);
xy = lsf_fit(Nxy, Norm_xy, bins, r, 100, o.lsf_SigmaStartpoint);
zz = lsf_fit(Nz, Norm_z, bins, dzc, o.lsf3d_zfit, 2*o.lsf_SigmaStartpoint);
res = [xy.S, zz.S];
note(t0, 'done: xy %.1f, z %.1f %s\n', xy.S, zz.S, o.units);

% times back to seconds
info.method = 'spacetime_resolution, extended to 3D (calc_resolution_lsf_3d)';
info.time_units = 's';
info.taubincenters = taubincenters*frame_time;
info.taubinedges = taubinedges*frame_time;
info.xy = xy; info.xy.r = r;
info.z = zz;  info.z.dz = dzc;
info.cuts = struct('zcut', o.lsf3d_zcut, 'xycut', o.lsf3d_xycut, 'zfit', o.lsf3d_zfit, ...
    'fraction_of_pairs_within_zcut', fz);
info.code = which('spacetime_resolution');

if o.lsf_show_plot
    tc = info.taubincenters(1:end-1);
    % own figure and axes, so nothing is drawn into a GUI window (coriolis)
    ax = axes(figure('Name', 'Resolution (3D)'));
    errorbar(ax, tc, xy.s, xy.ds, 'o-', 'MarkerFaceColor', 'auto'); hold(ax, 'on')
    errorbar(ax, tc, zz.s, zz.ds, 's-', 'MarkerFaceColor', 'auto');
    set(ax, 'XScale', 'log'); xlabel(ax, '\tau (s)'); ylabel(ax, sprintf('resolution estimate (%s)', o.units));
    legend(ax, sprintf('xy (|dz| < %g)', o.lsf3d_zcut), sprintf('z (r_{xy} < %g)', o.lsf3d_xycut), 'Location', 'best');
    title(ax, sprintf('Average resolution: xy %.1f \\pm %.1f, z %.1f \\pm %.1f %s', xy.S, xy.dS, zz.S, zz.dS, o.units));
end
end


function out = lsf_fit(counts_all, norm_all, bins, d, fitmax, startsigma)
% average into tau bins, subtract the longest tau bin, normalize and fit
% A*exp(-d^2/4/s^2), as in spacetime_resolution
nb = numel(bins) - 1;
counts_g = zeros(numel(d), nb); norm_g = counts_g;
for i = 1:nb
    k = bins(i):bins(i+1)-1;
    counts_g(:, i) = sum(counts_all(:, k), 2);
    norm_g(:, i) = sum(norm_all(:, k), 2);
end
g = counts_g./norm_g;
g_diff = g(:, 1:end-1) - g(:, end);
g_diff_norm = g_diff./g_diff(1, :);
fitpts = d < fitmax;
lower_bound = sum(d([1 2]))/2;   % upper edge of the smallest bin, as published
s = nan(1, nb - 1); ds = s;
for i = 1:nb - 1
    F = fit(d(fitpts)', g_diff_norm(fitpts, i), 'A*exp(-x.^2/4/s^2)', ...
        'startpoint', [1 startsigma], 'lower', [0 lower_bound]);
    s(i) = F.s;
    ci = diff(confint(F, .68));
    ds(i) = ci(2)/2;
end
weights = sum(counts_g, 1);
S = sum(weights.*[s s(end)])/sum(weights);
dS = sqrt(sum([ds, ds(end)].^2.*weights.^2))/sum(weights);
out = struct('S', S, 'dS', dS, 's', s, 'ds', ds, 'Dg', g_diff, 'nDg', g_diff_norm, ...
    'cWA', g, 'counts', counts_g);
end


function [Nxy, Nz] = count_pairs_3d(x, y, z, t, redges, zedges, zcut, xycut, tauedges, t0)
% pair counts binned by (lateral r, tau) for |dz| < zcut and by (|dz|, tau)
% for lateral r < xycut. Each pair is counted once (earlier point first).
% Pairs are found with crosspairs_3D in chunks of points so the pair lists
% stay small; a chunk that fills its pair list is split and redone.
rmax3 = max(hypot(redges(end), zcut), hypot(xycut, zedges(end)));
[t, s] = sort(t); x = x(s); y = y(s); z = z(s);
n = numel(x);
Nxy = zeros(numel(redges) - 1, numel(tauedges) - 1);
Nz = zeros(numel(zedges) - 1, numel(tauedges) - 1);
noutmax = 1e7; chunk = 5000; first = 1;
w = warning('off', 'smlm:pairLimitReached'); restore = onCleanup(@() warning(w));
npairs = 0; nextnote = 0.1;
while first <= n
    last = min(n, first + chunk - 1); c = first:last;
    [dx, dy, dz, dt] = crosspairs_3D(x(c), y(c), z(c), t(c), x, y, z, t, rmax3, tauedges(1), tauedges(end), noutmax);
    if numel(dx) >= noutmax && chunk > 1
        chunk = max(1, floor(chunk/4)); continue  % too many pairs: smaller chunk
    end
    rxy = hypot(dx, dy); adz = abs(dz);
    k = adz < zcut & rxy < redges(end);
    Nxy = Nxy + histcounts2(rxy(k), dt(k), redges, tauedges);
    k = rxy < xycut & adz < zedges(end);
    Nz = Nz + histcounts2(adz(k), dt(k), zedges, tauedges);
    first = last + 1;
    npairs = npairs + numel(dx);
    if numel(dx) < noutmax/8, chunk = chunk*2; end
    if (first - 1)/n >= nextnote && first <= n
        note(t0, '  pairs: %3.0f%% of localizations, %.3g pairs so far\n', 100*(first - 1)/n, npairs);
        nextnote = floor(10*(first - 1)/n)/10 + 0.1;
    end
end
note(t0, '  pairs: done, %.3g pairs\n', npairs);
end


function note(t0, fmt, varargin)
% progress note with the elapsed time
fprintf(['calc_resolution_lsf_3d [%4.0f s] ' fmt], toc(t0), varargin{:});
end

function s = region_size(W)
switch W.type
    case 'image', s = sprintf('%d x %d pixels', size(W.im, 1), size(W.im, 2));
    case 'polygon', s = sprintf('%d corners', numel(W.x));
    case 'polyshape', s = sprintf('%d corners', size(W.p.Vertices, 1));
    otherwise, s = W.type;
end
end


function [fz, pz0] = z_pair_fraction(z, zcut)
% for two random localizations: probability that |dz| < zcut, and the
% probability density of dz at 0 (per unit z), from the z histogram
bw = 2;
e = floor(min(z)/bw)*bw : bw : ceil(max(z)/bw)*bw + bw;
p = histcounts(z, e); p = p/sum(p);
ac = conv(p, fliplr(p));
lags = (-(numel(p)-1):(numel(p)-1))*bw;
fz = sum(ac(abs(lags) < zcut));
pz0 = ac(lags == 0)/bw;
end


function taumaxind = guess_taumax_from_g(g, r, tau, rmax, threshold)
% as in spacetime_resolution
inds = r <= rmax;
dr = r(2) - r(1);
gvstau_shortr = 2*pi*dr*sum(r(inds)'.*g(inds, :))/pi/rmax^2;
taumaxind = find(gvstau_shortr/mean(gvstau_shortr(round(end/4*3):end)) < (threshold+1), 1);
if isempty(taumaxind) || taumaxind > numel(tau)/4*3
    taumaxind = round(numel(tau)/4*3);
end
end


function o = fill_3d_defaults(o)
d = resolution_default(o.units);
f = {'lsf3d_zcut', 'lsf3d_xycut', 'lsf3d_zfit', 'lsf_rmax', 'lsf_binsize', 'lsf_NTauBin', ...
     'lsf_SigmaStartpoint', 'lsf_TEdgeMethod', 'lsf_show_plot'};
for k = 1:numel(f)
    if ~isfield(o, f{k}) || isempty(o.(f{k})), o.(f{k}) = d.(f{k}); end
end
end


function [x, y, z, t, timewin, frame_time] = points_with_times(data, record)
% as in calc_resolution_lsf, plus z
movienum = size(data, 1);
framespermovie = size(data, 2);
if isfield(record, 'metadata') && isfield(record.metadata, 'frame_time')
    frame_time = record.metadata(1).frame_time;
else
    frame_time = 1;
    warning('calc_resolution_lsf_3d:noFrameTime', 'No frame_time in record.metadata; using frames as time units.');
end
start = zeros(movienum, 1);
if isfield(record, 'metadata') && isfield(record.metadata, 'start_time') && numel(record.metadata) >= movienum
    for m = 1:movienum
        start(m) = 60*60*24*rem(record.metadata(m).start_time, 1);
    end
    start = start - start(1);
else
    start = (0:movienum-1)' * (framespermovie + 1) * frame_time;
end
frametimes = frame_time*(1:framespermovie) + start;
timewin = [frametimes(:,1) - frame_time/2, frametimes(:,end) + frame_time/2];
d = reshape(data', 1, []);
ft = reshape(frametimes', 1, []);
n = arrayfun(@(s) numel(s.x), d);
x = [d.x]; y = [d.y]; z = [d.z];
t = repelem(ft, n);
x = x(:)'; y = y(:)'; z = z(:)'; t = t(:)';
end


function require_code()
if ~exist('spacetime_resolution', 'file') || ~exist('spatial_edge_correction', 'file')
    error('calc_resolution_lsf_3d:missingCode', ['The resolution calculation needs the smlm-analysis ' ...
        'code on the MATLAB path (global mfiles/smlm-analysis).']);
end
if ~exist('crosspairs_3D', 'file')
    error('calc_resolution_lsf_3d:missingCode', 'crosspairs_3D (global mfiles/crosspairs) is not on the MATLAB path.');
end
end
