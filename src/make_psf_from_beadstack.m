function psf = make_psf_from_beadstack(stackdir, calibration_fname, varargin)
% MAKE_PSF_FROM_BEADSTACK measured PSF (and z labels) from a bead z-stack, drift corrected
%    PSF = MAKE_PSF_FROM_BEADSTACK(STACKDIR, CALIBRATION_FNAME) makes the
%    PSF of one bead from a z-stack taken with the lab's z-stack acquisition
%    (zstack_metadata.mat: planes, stage readbacks, times, and z0 reference
%    images before and after the scan), for training an AutoDS3D model.
%
%    1. Frames are calibrated (sCMOS, CALIBRATION_FNAME; see calibrate_scmos;
%       bad pixels repaired) and the background (median of the crop's edge)
%       is subtracted.
%    2. Drift. The bead's position relative to the focus is
%           q(t) = s(t) + d(t)
%       s: stage readback (relative to the readback at the 0 nm plane),
%       d: drift (d = 0 at the 0 nm plane). The reference images (before and
%       after the scan, at the starting stage position) are matched to the
%       stack (normalized correlation, sub-plane peak), which gives their q;
%       d at their times is q - s; d(t) is interpolated piecewise-linearly
%       through (before, 0 nm plane, after); the plane labels q = s + d are
%       updated and the matching repeated until the labels settle.
%       xy drift likewise: the references' centroids minus the PSF's own
%       centroid at their q (the double helix's centroid moves with z).
%    3. Each frame is shifted (sub-pixel, Fourier) by its interpolated xy
%       drift, so the PSF is centred on its position at z = 0, and the frames
%       of each plane are averaged.
%
%    Options: 'Bead' [row col] (in the movie; default: the brightest spot),
%    'Crop' (half size, default 19: 39 x 39 px), 'OutputDir' (write the files
%    Yuhan's train_*_empirical.ipynb reads: training_bead_mean.tif,
%    bead_centered_410frames.tif, training_labels.csv, plus psf.mat and a
%    diagnostic figure), 'Iterations' (default 5).
%
%    PSF has: mean (crop x crop x planes, photons), frames (crop x crop x
%    frames x planes), z_nm (labels), nominal_nm, stage_nm, drift_nm (z),
%    drift_xy_nm (per plane), references (table), bead (row, col in the
%    movie; sensor x, y), candidates (other beads found), settings.

p = inputParser;
p.addParameter('Bead', []);
p.addParameter('Crop', 19);
p.addParameter('OutputDir', '');
p.addParameter('Iterations', 5);
p.parse(varargin{:});
o = p.Results;
R = o.Crop;

m = load(fullfile(stackdir, 'zstack_metadata.mat'));
md = m.metadata;
cam = md.camera;
ts = struct('cropdims', [cam.AOITop, cam.AOITop + cam.AOIHeight - 1, cam.AOILeft, cam.AOILeft + cam.AOIWidth - 1], ...
    'exposure', cam.exposure);
camspec = struct('type', 'scmos', 'calibration_fname', calibration_fname, 'add_read_var', false);
cal = load(lab_path(calibration_fname), 'summary');
psize = 6500/60; % nm (Zyla 4.2 PLUS, 60x); checked against the PSF's use below
if isfield(md, 'config') && isfield(md.config, 'pixelSizeNm'), psize = md.config.pixelSizeNm; end

readmovie = @(f) calibrate_scmos(double(readTiffFast(fullfile(stackdir, strrep(f, '\', filesep)))), camspec, ts);
nplane = numel(md.files);
fprintf('make_psf_from_beadstack: %s, %d planes\n', stackdir, nplane);
M = cell(1, nplane);
for k = 1:nplane
    M{k} = readmovie(md.files{k});
end
B0 = readmovie(md.z0Before.file);
A0 = readmovie(md.z0After.file);

% ---- the bead
mx = max(cell2mat(reshape(cellfun(@(a) mean(a, 3), M, 'UniformOutput', false), 1, 1, [])), [], 3);
cand = find_beads(mx, R);
if isempty(o.Bead)
    bead = cand(1, 1:2);
else
    bead = o.Bead;
end
rr = bead(1) - R:bead(1) + R;
cc = bead(2) - R:bead(2) + R;
if rr(1) < 1 || cc(1) < 1 || rr(end) > size(mx, 1) || cc(end) > size(mx, 2)
    error('make_psf_from_beadstack:edge', 'The bead at row %d, column %d is too close to the edge.', bead);
end
fprintf('  bead at row %d, column %d of the movie (%d candidate beads)\n', bead, size(cand, 1));
crop = @(A) bgsub(A(rr, cc, :));
F = cellfun(crop, M, 'UniformOutput', false);
nf = size(F{1}, 3);
F = cat(4, F{:});                       % crop x crop x frames x planes
Rb = mean(crop(B0), 3);
Ra = mean(crop(A0), 3);

% ---- times (s, from the middle of the before reference)
t0 = mean([md.z0Before.startedAt, md.z0Before.endedAt]);
tstart = 86400*(md.captureCallStartedAt - t0);
tend = 86400*(md.captureCallEndedAt - t0);
tf = tstart(:) + (tend(:) - tstart(:)).*((0:nf - 1) + 0.5)/nf;   % planes x frames
tp = mean(tf, 2)';
tA = 86400*(mean([md.z0After.startedAt, md.z0After.endedAt]) - t0);

% ---- stage position
nominal = 1e3*md.offsetZUm(:)';
[~, zero] = min(abs(nominal));
read = 1e3*mean(md.positionReadingsUm, 2)';
s = read - read(zero);
sB = 1e3*md.z0Before.readbackUm - read(zero);
sA = 1e3*md.z0After.readbackUm - read(zero);

% ---- drift, iterated
[X, Y] = meshgrid(1:2*R + 1, 1:2*R + 1);
cen = @(A) [sum(A(:).*X(:)), sum(A(:).*Y(:))]/sum(A(:));
d = zeros(1, nplane); dxy = zeros(nplane, 2);
Pm = squeeze(mean(F, 3));
for it = 1:o.Iterations
    q = s + d;
    % plane means aligned with the current xy drift estimate
    Pm = zeros(2*R + 1, 2*R + 1, nplane);
    for k = 1:nplane
        Pm(:, :, k) = mean(shift_frames(F(:, :, :, k), -interp_xy(tf(k, :), tp, dxy)/psize), 3);
    end
    cq = zeros(nplane, 2);
    for k = 1:nplane, cq(k, :) = cen(max(Pm(:, :, k), 0)); end
    qB = match_z(Rb, Pm, q, cen);  qA = match_z(Ra, Pm, q, cen);
    dB = qB - sB; dA = qA - sA;
    dnew = interp1([0, tp(zero), tA], [dB, 0, dA], tp, 'linear');
    % xy drift at the references: centroid minus the PSF's own centroid at that q
    xyB = cen(max(Rb, 0)) - interp1(q, cq, qB, 'linear', 'extrap');
    xyA = cen(max(Ra, 0)) - interp1(q, cq, qA, 'linear', 'extrap');
    dxy = psize*interp1([0, tp(zero), tA], [xyB; 0 0; xyA], tp, 'linear');
    change = max(abs(dnew - d));
    d = dnew;
    fprintf('  iteration %d: z drift before %+.1f, after %+.1f nm; xy drift before (%+.1f, %+.1f), after (%+.1f, %+.1f) nm; label change %.2f nm\n', ...
        it, dB, dA, dxy(1, 1), dxy(1, 2), dxy(end, 1), dxy(end, 2), change);
    if change < 0.1 && it > 1, break, end
end
q = s + d;

% ---- final PSF: frames shifted by their xy drift and centred on the PSF's
% centroid at z = 0
c0 = cen(max(Pm(:, :, zero), 0)) - (R + 1);   % offset of the z = 0 centroid from the crop centre (px)
Fc = F;
for k = 1:nplane
    sh = -interp_xy(tf(k, :), tp, dxy)/psize - c0;
    Fc(:, :, :, k) = shift_frames(F(:, :, :, k), sh);
end
P = squeeze(mean(Fc, 3));

psf.mean = single(P);
psf.frames = single(Fc);
psf.z_nm = q;
psf.nominal_nm = nominal;
psf.stage_nm = s;
psf.drift_nm = d;
psf.drift_xy_nm = dxy;
psf.plane_time_s = tp;
psf.references = table({'before'; 'zero plane'; 'after'}, [0; tp(zero); tA], [sB; 0; sA], [qB; 0; qA], [dB; 0; dA], ...
    'VariableNames', {'reference', 'time_s', 'stage_nm', 'q_nm', 'drift_nm'});
psf.bead = struct('row', bead(1), 'col', bead(2), ...
    'sensor_x_px', bead(2) + cam.AOILeft - 1, 'sensor_y_px', bead(1) + cam.AOITop - 1);
psf.candidates = cand;
psf.pixel_nm = psize;
psf.settings = struct('stackdir', stackdir, 'calibration', calibration_fname, 'crop', 2*R + 1, ...
    'gain_median', cal.summary.gain_median, 'iterations', it, 'date', datetime);
fprintf('  labels: %+.0f to %+.0f nm (stage %+.0f to %+.0f); z drift during the scan %+.1f to %+.1f nm\n', ...
    q(1), q(end), s(1), s(end), min(d), max(d));

if ~isempty(o.OutputDir)
    write_outputs(psf, o.OutputDir);
end
end


function A = bgsub(A)
% subtract the median of the crop's 2-px edge, frame by frame
for k = 1:size(A, 3)
    a = A(:, :, k);
    e = [reshape(a(1:2, :), 1, []), reshape(a(end-1:end, :), 1, []), ...
         reshape(a(:, 1:2), 1, []), reshape(a(:, end-1:end), 1, [])];
    A(:, :, k) = a - median(e);
end
end

function c = find_beads(mx, R)
% bright, isolated spots: [row col peak], brightest first
b = median(mx(:)); sd = 1.4826*median(abs(mx(:) - b));
sm = imgaussfilt(mx, 2);
pk = imregionalmax(sm) & sm > b + 20*sd;
[r, k] = find(pk);
v = sm(pk);
[v, i] = sort(v, 'descend'); r = r(i); k = k(i);
keep = true(size(v));
for a = 1:numel(v)
    if ~keep(a), continue, end
    near = hypot(r - r(a), k - k(a)) < 2*R + 1 & (1:numel(v))' > a;
    keep(near) = false;                        % (a merged/neighbouring spot)
end
inside = r > R & k > R & r <= size(mx, 1) - R & k <= size(mx, 2) - R;
keep = keep & inside;
c = [r(keep), k(keep), v(keep)];
end

function qr = match_z(Rimg, Pm, q, cen)
% position q of a reference image on the stack: best normalized correlation
% (after aligning centroids), parabola through the peak
cR = cen(max(Rimg, 0));
c = zeros(1, size(Pm, 3));
for k = 1:size(Pm, 3)
    a = Pm(:, :, k);
    al = shift_frames(Rimg, cen(max(a, 0)) - cR);
    c(k) = sum(a(:).*al(:))/sqrt(sum(a(:).^2)*sum(al(:).^2));
end
[~, j] = max(c);
j = min(max(j, 2), numel(c) - 1);
y = c(j-1:j+1);
den = y(1) - 2*y(2) + y(3);
dj = 0;
if den < 0, dj = 0.5*(y(1) - y(3))/den; end
qr = interp1(1:numel(q), q, j + dj);
end

function xy = interp_xy(t, tp, dxy)
% xy drift (nm) at times t, from the per-plane drift (plane times tp)
xy = [interp1(tp, dxy(:, 1), t(:), 'linear', 'extrap'), interp1(tp, dxy(:, 2), t(:), 'linear', 'extrap')];
end

function B = shift_frames(A, sh)
% sub-pixel shift of each frame of A by sh (frames x 2, or 1 x 2: [dx dy] px)
[h, w, n] = size(A);
if size(sh, 1) == 1, sh = repmat(sh, n, 1); end
[u, v] = meshgrid(ifftshift(-floor(w/2):ceil(w/2) - 1)/w, ifftshift(-floor(h/2):ceil(h/2) - 1)/h);
B = zeros(size(A));
for k = 1:n
    B(:, :, k) = real(ifft2(fft2(A(:, :, k)).*exp(-2i*pi*(u*sh(k, 1) + v*sh(k, 2)))));
end
end

function write_outputs(psf, out)
if ~isfolder(out), mkdir(out); end
write_stack(fullfile(out, 'training_bead_mean.tif'), psf.mean);
fr = reshape(psf.frames, size(psf.frames, 1), size(psf.frames, 2), []);  % frames of plane 1, plane 2, ...
write_stack(fullfile(out, 'bead_centered_410frames.tif'), fr);
n = numel(psf.z_nm);
L = table((1:n)', psf.plane_time_s(:), psf.nominal_nm(:)/1e3, psf.stage_nm(:)/1e3, psf.drift_nm(:), ...
    psf.drift_xy_nm(:, 1), psf.drift_xy_nm(:, 2), psf.z_nm(:)/1e3, ...
    'VariableNames', {'plane', 'seconds', 'nominal_z_um', 'readback_z_um', 'drift_z_nm', ...
    'drift_x_nm', 'drift_y_nm', 'training_z_um'});
writetable(L, fullfile(out, 'training_labels.csv'));
save(fullfile(out, 'psf.mat'), '-struct', 'psf', '-v7.3');
fig = figure('Visible', 'off', 'Position', [0 0 1100 650]);
subplot(2, 2, 1); plot(psf.plane_time_s, psf.drift_nm, 'o-'); hold on
plot(psf.references.time_s, psf.references.drift_nm, 'rs', 'MarkerFaceColor', 'r');
xlabel('time (s)'); ylabel('z drift (nm)'); title('z drift (red: references)'); grid on
subplot(2, 2, 2); plot(psf.plane_time_s, psf.drift_xy_nm, 'o-'); legend('x', 'y'); xlabel('time (s)'); ylabel('xy drift (nm)'); grid on
subplot(2, 2, 3); plot(psf.nominal_nm, psf.z_nm - psf.nominal_nm, 'o-'); xlabel('nominal z (nm)'); ylabel('label - nominal (nm)'); grid on
subplot(2, 2, 4); montage(mat2gray(psf.mean(:, :, 1:4:end)), 'Size', [2 6]); title('PSF, every 4th plane');
exportgraphics(fig, fullfile(out, 'psf_diagnostics.png'), 'Resolution', 90);
close(fig);
fprintf('  wrote %s\n', out);
end

function write_stack(fn, S)
if isfile(fn), delete(fn); end
t = Tiff(fn, 'w8'); c = onCleanup(@() t.close());
tag = struct('ImageLength', size(S, 1), 'ImageWidth', size(S, 2), 'Photometric', Tiff.Photometric.MinIsBlack, ...
    'BitsPerSample', 32, 'SamplesPerPixel', 1, 'SampleFormat', Tiff.SampleFormat.IEEEFP, ...
    'PlanarConfiguration', Tiff.PlanarConfiguration.Chunky);
for k = 1:size(S, 3)
    if k > 1, t.writeDirectory(); end
    t.setTag(tag);
    t.write(single(S(:, :, k)));
end
end
