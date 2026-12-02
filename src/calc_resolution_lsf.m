function [res, info] = calc_resolution_lsf(data, record, options)
% CALC_RESOLUTION_LSF resolution (localization spread function) of one channel
%    [RES, INFO] = CALC_RESOLUTION_LSF(DATA, RECORD, OPTIONS) estimates the
%    resolution of the localizations in DATA (one channel: a movies x frames
%    struct array with fields x and y) with the published method
%    SPACETIME_RESOLUTION:
%
%      TR Shaw, FJ Fazekas, S Kim, JC Flanagan-Natoli, ER Sumrall, SL Veatch.
%      2022. Estimating the localization spread function of static
%      single-molecule localization microscopy images. Biophys J 121,
%      2906-2920. doi:10.1016/j.bpj.2022.06.036
%
%    SPACETIME_RESOLUTION and its helpers come from the smlm-analysis
%    repository (https://github.com/VeatchLab/smlm-analysis), which must be
%    on the MATLAB path:
%        addpath(genpath('<path to smlm-analysis>/src'))
%
%    RECORD.metadata gives frame_time and start_time of each movie, used to
%    convert frames to seconds. OPTIONS is a res_specs struct (see
%    RESOLUTION_DEFAULT); OPTIONS.spacewin must be a valid spatial window
%    (region of interest), e.g. drawn with SPACEWIN_GUI.
%
%    RES is the average resolution (corrdata.S), in the units of the data.
%    INFO contains the full output of SPACETIME_RESOLUTION (corrdata, params)
%    and which copy of the code was used.

require_smlm_analysis();

if ~isfield(options, 'spacewin') || isempty(options.spacewin) || ~spacewin_isvalid(options.spacewin)
    error('calc_resolution_lsf:noSpacewin', ...
        'No valid region of interest (options.spacewin). Draw one with spacewin_gui.');
end

[x, y, t, timewin, frame_time] = points_with_times(data, record);

r = (options.lsf_binsize/2):options.lsf_binsize:options.lsf_rmax;

% Give spacetime_resolution times in units of frames, then convert its time
% outputs back to seconds. With times in seconds, rounding makes the
% tau = frame_time:frame_time:taumax values it builds unequal by more than
% spacetime_acor's 1e-13 tolerance for recordings longer than a few seconds,
% and it stops with "requested tau values must be equally spaced". The
% resolution itself is a distance and does not depend on the time units.
[corrdata, params] = spacetime_resolution(x, y, t/frame_time, options.spacewin, ...
    timewin/frame_time, ...
    'r', r, 'NTauBin', options.lsf_NTauBin, 'Bootstrap', logical(options.lsf_Bootstrap), ...
    'SigmaStartpoint', options.lsf_SigmaStartpoint, 'TEdgeMethod', options.lsf_TEdgeMethod);
for f = {'tau', 'taubincenters', 'taubinedges'}
    corrdata.(f{1}) = corrdata.(f{1})*frame_time; % frames -> seconds
end

res = corrdata.S;

% plot resolution vs. tau, as in the published example
if ~isfield(options, 'lsf_show_plot') || options.lsf_show_plot
    tau = corrdata.taubincenters(1:end-1);
    if options.lsf_Bootstrap
        err = corrdata.confint; errlabel = 'bootstrap';
    else
        err = corrdata.ds; errlabel = 'fit';
    end
    % own figure and axes, so nothing is drawn into a GUI window (coriolis)
    ax = axes(figure('Name', 'Resolution'));
    errorbar(ax, tau, corrdata.s, err, 'o-', 'MarkerFaceColor', 'auto');
    set(ax, 'XScale', 'log');
    xlabel(ax, '\tau (s)');
    ylabel(ax, sprintf('resolution estimate (%s)', options.units));
    title(ax, sprintf('Average resolution %.1f \\pm %.1f %s (%s errors)', ...
        corrdata.S, corrdata.dS, options.units, errlabel));
end

info.method = 'spacetime_resolution';
info.time_units = 's';
info.corrdata = corrdata;
info.params = params;
info.code = code_version('spacetime_resolution');


function [x, y, t, timewin, frame_time] = points_with_times(data, record)
% coordinates of all points, with the time of each point in seconds, the
% time window (one interval per movie), and the frame time in seconds
movienum = size(data, 1);
framespermovie = size(data, 2);

if isfield(record, 'metadata') && isfield(record.metadata, 'frame_time')
    frame_time = record.metadata(1).frame_time;
else
    frame_time = 1;
    warning('calc_resolution_lsf:noFrameTime', ...
        'No frame_time in record.metadata; using frames as time units.');
end
start = zeros(movienum, 1);
if isfield(record, 'metadata') && isfield(record.metadata, 'start_time') ...
        && numel(record.metadata) >= movienum
    for m = 1:movienum
        start(m) = 60*60*24*rem(record.metadata(m).start_time, 1); % s since midnight
    end
    start = start - start(1);
else
    start = (0:movienum-1)' * (framespermovie + 1) * frame_time; % back to back
end

frametimes = frame_time*(1:framespermovie) + start; % movienum x framespermovie
timewin = [frametimes(:,1) - frame_time/2, frametimes(:,end) + frame_time/2];

d = reshape(data', 1, []);            % frames in time order
ft = reshape(frametimes', 1, []);
n = arrayfun(@(s) numel(s.x), d);
x = [d.x];
y = [d.y];
t = repelem(ft, n);
x = x(:)'; y = y(:)'; t = t(:)';


function require_smlm_analysis()
% make sure the published code (smlm-analysis) is on the path, with its mex
if ~exist('spacetime_resolution', 'file') || ~exist('spacewin_gui', 'file')
    error('calc_resolution_lsf:missingCode', ...
        ['The resolution calculation needs the smlm-analysis code ' ...
         '(https://github.com/VeatchLab/smlm-analysis) on the MATLAB path. ' ...
         'Add it with: addpath(genpath(''<path to smlm-analysis>/src''))']);
end
if exist('Fclosepairs_st_binned', 'file') ~= 3
    error('calc_resolution_lsf:missingMex', ...
        ['Fclosepairs_st_binned is not compiled for this computer (%s). ' ...
         'In MATLAB, cd to smlm-analysis/src/closepairs and run compile_closepairs.'], ...
        mexext);
end


function v = code_version(fname)
% where a function came from, and the git commit of its repository if known
v.file = which(fname);
v.commit = '';
d = fileparts(v.file);
for k = 1:6 % look for a .git folder up to 6 levels up
    g = fullfile(d, '.git');
    if exist(fullfile(g, 'HEAD'), 'file')
        try
            head = strtrim(fileread(fullfile(g, 'HEAD')));
            if startsWith(head, 'ref: ')
                ref = strtrim(head(6:end));
                if exist(fullfile(g, ref), 'file')
                    v.commit = strtrim(fileread(fullfile(g, ref)));
                else % packed refs
                    pr = fileread(fullfile(g, 'packed-refs'));
                    tok = regexp(pr, ['(\w{40}) ' regexptranslate('escape', ref)], 'tokens', 'once');
                    if ~isempty(tok), v.commit = tok{1}; end
                end
                v.branch = ref;
            else
                v.commit = head;
            end
        catch
        end
        return
    end
    d = fileparts(d);
end
