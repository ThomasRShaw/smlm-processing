function [mdata, bgi] = cnn_fit_movie(I, specs, camera, dx, dy)
% CNN_FIT_MOVIE localize emitters in one movie with a trained AutoDS3D network
%    [MDATA, BGI] = CNN_FIT_MOVIE(I, SPECS, CAMERA, DX, DY) is used by
%    STORMprocess for specs.fit_method = 'cnn'. I is the movie (rows x
%    columns x frames) of one channel: calibrated (photo-electrons, see
%    calibrate) or raw camera counts (specs.cnn_preprocess = 'raw').
%
%    Preprocessing, as for the model's training (AutoDS3D, B06 model, 2026):
%      - calibrated sCMOS images are scaled back to camera counts with the
%        median gain of the calibration (the model was trained on counts);
%      - background: the per-pixel minimum over blocks of specs.cnn_bg_frames
%        frames is subtracted.
%    The network runs in Python (cnn_fit.py; Python and AutoDS3D set with
%    cnn_setup) on the GPU if there is one.
%
%    MDATA(f) has x, y (pixels, camera coordinates: DX, DY added, as for the
%    other fit methods), z (nm, as given by the model) and score (decoder
%    peak value) for frame f. BGI has pts (per frame, in movie pixels) and
%    discvals (the scores), as STORMprocess keeps for the other methods.

[h, w, nf] = size(I);
I = double(I);

% ---- preprocessing
if strcmp(specs.cnn_preprocess, 'calibrated') && strcmp(camera.type, 'scmos')
    I = I*scmos_median_gain(camera);
end
B = max(2, round(specs.cnn_bg_frames));
for s = 1:B:nf
    blk = s:min(s + B - 1, nf);
    ref = blk;
    if numel(blk) == 1 && s > 1 % a one-frame remainder borrows the frame before
        ref = [s - 1, s];
    end
    I(:, :, blk) = I(:, :, blk) - min(I(:, :, ref), [], 3);
end

% ---- run the network (Python)
setup = cnn_setup();
if isempty(setup.python) || isempty(setup.autods3d_dir)
    error('cnn_fit_movie:setup', ['''cnn'' fitting: Python and AutoDS3D are not set up on this ' ...
        'computer. Run cnn_setup(''python'', ..., ''autods3d_dir'', ...) once (see help cnn_setup).']);
end
python = lab_path(setup.python);
model = lab_path(specs.cnn_model_dir);
if ~isfile(fullfile(model, 'net.pt')) || ~isfile(fullfile(model, 'param.pickle'))
    error('cnn_fit_movie:model', ['''cnn'' fitting: no AutoDS3D model (net.pt and param.pickle) ' ...
        'in "%s". Choose the model folder in the fitting settings.'], specs.cnn_model_dir);
end
tmp = [tempname, '_cnn'];
inputfile = [tmp, '.bin'];
fid = fopen(inputfile, 'w');
fwrite(fid, single(permute(I, [2 1 3])), 'single'); % C order for numpy: (frame, row, column)
fclose(fid);
clear I
cleanup = onCleanup(@() delete_files({inputfile, [tmp, '.json'], [tmp, '.csv']}));
req = struct('autods3d_dir', lab_path(setup.autods3d_dir), 'model_dir', model, ...
    'input', inputfile, 'shape', [nf h w], 'output', [tmp, '.csv'], ...
    'threshold', specs.cnn_threshold, 'device', setup.device, ...
    'pixel_nm', 1e3*camera.pixel_size/camera.magnification);
fid = fopen([tmp, '.json'], 'w');
fwrite(fid, jsonencode(req), 'char');
fclose(fid);
script = fullfile(fileparts(mfilename('fullpath')), 'cnn_fit.py');
% (quoting works with spaces, also on Windows; -s -E: only the environment's
% own packages, not the user's ~/.local or PYTHONPATH; -W hides AutoDS3D's
% harmless "invalid escape sequence" warnings)
cmd = sprintf('"%s" -s -E -B -W ignore::SyntaxWarning "%s" "%s"', python, script, [tmp, '.json']);
for attempt = 1:2 % the Python step occasionally dies while starting (GPU/memory); try again once
    status = system(cmd, '-echo');
    if status == 0 && isfile([tmp, '.csv'])
        break
    end
    if attempt == 1
        fprintf(2, '\n''cnn'' fitting: the Python step stopped (exit code %d); trying again\n', status);
        pause(5);
    else
        error('cnn_fit_movie:python', ['''cnn'' fitting: the Python step failed twice ' ...
            '(exit code %d; see the messages above).'], status);
    end
end
L = readmatrix([tmp, '.csv']);
if isempty(L)
    L = zeros(0, 5);
end

% ---- collect per frame
n = accumarray(L(:, 1), 1, [nf, 1])';
[~, order] = sort(L(:, 1));
L = L(order, :);
col = @(c) mat2cell(L(:, c)', 1, n);
x = col(2); y = col(3); z = col(4); sc = col(5);
mdata = struct('x', cellfun(@(v) v + dx, x, 'UniformOutput', false), ...
               'y', cellfun(@(v) v + dy, y, 'UniformOutput', false), ...
               'z', z, 'score', sc);
bgi.pts = cellfun(@(a, b) [a(:), b(:)], x, y, 'UniformOutput', false);
bgi.discvals = sc; % (rows, like the other fields: STORMprocess copies them to data.discval)
end


function g = scmos_median_gain(camera)
persistent cache
f = lab_path(camera.calibration_fname);
if isempty(cache) || ~strcmp(cache.f, f)
    s = load(f, 'summary');
    cache = struct('f', f, 'g', s.summary.gain_median);
end
g = cache.g;
end

function delete_files(files)
for k = 1:numel(files)
    if isfile(files{k})
        delete(files{k});
    end
end
end
