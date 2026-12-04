function [jump_frames, info] = find_z_jumps(data, specs, record)
% FIND_Z_JUMPS find sudden z jumps (e.g. from focus hardware) in 3D data
%    [JUMP_FRAMES, INFO] = FIND_Z_JUMPS(DATA, SPECS, RECORD) looks for frames
%    where all localizations suddenly shift in z, as happens when a focus
%    stabilization system corrects the z drift in a step. JUMP_FRAMES are the
%    first frames after each jump (frames numbered through all movies).
%    compute_drift_block passes them to compute_drift_meanshift_3D, which then
%    fits the z drift separately between jumps and leaves out
%    SPECS.zjump_exclude frames on each side of each jump.
%
%    DATA is the culled data of one channel (movies x frames struct with x, y,
%    z), SPECS the drift specs, RECORD the record (for frame times).
%
%    Two passes:
%      1. the usual pairwise drift (compute_drift_meanshift_3D) with short time
%         bins (SPECS.zjump_bin_frames frames; 0, the default, chooses at
%         least 100 frames and about 6000 localizations). At each bin edge a straight
%         line is fitted to the z drift of the 5 bins on each side; the
%         difference between the two lines at the edge is the step there, so
%         steady drift does not count. Steps of at least SPECS.zjump_min, in
%         the direction SPECS.zjump_direction, are candidate jumps.
%      2. near each candidate, the z shift of the localizations in the
%         zjump_bin_frames frames after a split frame relative to those
%         before it is computed for split frames every 2 frames; the jump is
%         where this is largest.
%
%    SPECS.zjump_direction: 'opposite' (default: opposite to the overall z
%    drift, as when hardware pulls the focus back), 'up', 'down' or 'either'.
%
%    Tested on a dataset with logged focus adjustments (old frank 3D): all 4
%    found, within 10 frames of the logged times.

o = zjump_options(specs);
d = reshape(data', 1, []);
nframes = numel(d);
if ~(o.bin_frames > 0)
    % automatic: at least 100 frames and about 6000 localizations per bin
    perframe = sum(arrayfun(@(q) numel(q.x), d))/nframes;
    o.bin_frames = max(100, 10*round(6000/max(perframe, 1)/10));
end

% ---- pass 1: z drift with short time bins
s = specs;
s.nframes_per_alignment = o.bin_frames;
s.npoints_for_alignment = max(2, floor(nframes/o.bin_frames));
s.fix_nframes_per_alignment = 1;
s.correctz = 1;
s.calc_error = 1;
s.local_tbins_flag = 1;
s.local_tbin_width = 10;
s.progress_label = 'z jump search, with its own time bins'; % (not the drift settings)
[~, di] = compute_drift_meanshift_3D(data, s, record, []);
D = di.drift(:, 3);
mf = di.midtiming_frames(:);
nb = numel(D);
edges = (mf(1:end-1) + mf(2:end))/2;

K = 5;
step = nan(nb - 1, 1);
slopes = nan(nb - 1, 2);
for b = K:nb - K
    i1 = b-K+1:b;
    i2 = b+1:b+K;
    p1 = robust_line(mf(i1) - edges(b), D(i1));
    p2 = robust_line(mf(i2) - edges(b), D(i2));
    step(b) = p2(2) - p1(2);
    slopes(b, :) = [p1(1), p2(1)];
end

switch lower(o.direction)
    case 'opposite'
        % opposite to the steady drift: the median of the line slopes (bin
        % to bin changes are too noisy to tell the drift direction)
        sgn = -sign(median(slopes(:), 'omitnan'));
    case 'up'
        sgn = 1;
    case 'down'
        sgn = -1;
    otherwise % 'either'
        sgn = 0;
end
if ~isfinite(sgn)
    sgn = 0; % too few time bins to tell the drift direction (and no jumps can be found)
end
if nb < 2*K
    fprintf(['find_z_jumps: only %d time bins of %d frames: too short to look for z jumps ' ...
        '(needs %d bins)\n'], nb, o.bin_frames, 2*K);
end
if sgn == 0
    isjump = abs(step) >= o.min_jump;
else
    isjump = sgn*step >= o.min_jump;
end

% group neighboring edges (a jump in the middle of a bin shows at 2 edges)
cand = find(isjump)';
groups = {};
for b = cand
    if ~isempty(groups) && b - groups{end}(end) <= 2
        groups{end}(end+1) = b; %#ok<AGROW>
    else
        groups{end+1} = b; %#ok<AGROW>
    end
end

% ---- pass 2: place each jump
W = o.bin_frames;
delta_narrow = di.delta_narrow;
jump_frames = zeros(1, numel(groups));
sizes = zeros(1, numel(groups));
scans = cell(1, numel(groups));
for g = 1:numel(groups)
    fprintf('find_z_jumps: placing candidate jump %d of %d (near frame %.0f)\n', g, numel(groups), edges(groups{g}(1)));
    lo = max(W + 1, round(mf(groups{g}(1))));
    hi = min(nframes - W + 1, round(mf(groups{g}(end) + 1)));
    f = lo:2:hi;
    z = nan(size(f));
    for k = 1:numel(f)
        z(k) = zshift_between(d, f(k) - W:f(k) - 1, f(k):f(k) + W - 1, specs, delta_narrow);
    end
    if sgn == 0
        [~, best] = max(abs(z));
    else
        [~, best] = max(sgn*z);
    end
    jump_frames(g) = f(best);
    % size from the line fits of pass 1 (the largest value of the noisy scan
    % overestimates it)
    [~, ib] = max(abs(step(groups{g})));
    sizes(g) = step(groups{g}(ib));
    scans{g} = [f(:), z(:)];
end

info.jump_frames = jump_frames;
info.jump_sizes = sizes;          % z step at each jump, from pass 1 (specs.units)
info.direction = sgn;             % +1 up, -1 down, 0 either
info.options = o;
info.rough.midframes = mf;        % pass 1: z drift with short bins
info.rough.zdrift = D;
info.rough.zdrift_err = di.stderr(:, 3);
info.rough.edges = edges;
info.rough.step = step;           % step at each bin edge
info.scans = scans;               % pass 2: [split frame, z shift]
dirs = {'down', 'either direction', 'up'};
fprintf('find_z_jumps: looking for jumps %s of at least %g %s (%d-frame bins)\n', ...
    dirs{sgn + 2}, o.min_jump, specs.units, o.bin_frames);
for g = 1:numel(groups)
    fprintf('find_z_jumps: jump of %+.0f %s at frame %d\n', sizes(g), specs.units, jump_frames(g));
end
if isempty(groups)
    fprintf('find_z_jumps: no z jumps of at least %g %s found\n', o.min_jump, specs.units);
end
end


function o = zjump_options(specs)
o.min_jump = get_opt(specs, 'zjump_min', 30);
o.direction = get_opt(specs, 'zjump_direction', 'opposite');
o.bin_frames = get_opt(specs, 'zjump_bin_frames', 0); % 0: automatic
o.exclude = get_opt(specs, 'zjump_exclude', 15);
end

function v = get_opt(s, name, default)
if isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = default;
end
end

function p = robust_line(x, y)
% straight line [slope, intercept], with one pass down-weighting outliers
p = polyfit(x, y, 1);
r = y - polyval(p, x);
sc = 1.4826*median(abs(r)) + eps;
w = 1./max(1, abs(r)/(2*sc));
A = [x, ones(size(x))];
p = ((A'*(w.*A)) \ (A'*(w.*y)))';
end

function dz = zshift_between(d, fr1, fr2, specs, delta_narrow)
% z shift of the localizations in frames fr2 relative to those in frames fr1
[x1, y1, z1, t1] = pts(d, fr1);
[x2, y2, z2, t2] = pts(d, fr2);
[dx, dy, ddz] = crosspairs_3D(x1, y1, z1, t1, x2, y2, z2, t2, specs.rmax, -1e9, 1e9, 1e8);
[~, ~, zb] = meanshift_3D(dx, dy, ddz, 0, 0, 0, specs.delta_broad, 1000);
[~, ~, zs] = meanshift_3D(dx, dy, ddz, 0, 0, zb(end), delta_narrow, 1000);
dz = zs(end);
end

function [x, y, z, t] = pts(d, fr)
fr = fr(fr >= 1 & fr <= numel(d));
x = [d(fr).x]; y = [d(fr).y]; z = [d(fr).z];
n = arrayfun(@(s) numel(s.x), d(fr));
t = repelem(fr, n);
end
