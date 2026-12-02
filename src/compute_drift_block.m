function [aligned, drift_info] = compute_drift_block(data, record)

nchannels = numel(data.data);

driftspecs = record.driftspecs;
cull_channel = driftspecs.channel;

% load notification file, if one exists
if exist(fullfile(pwd,'activenotif.mat'), 'file')
    activenotif = load('activenotif.mat');
elseif exist(fullfile(pwd,'activenotif.txt'), 'file')
    activenotif = load('activenotif.txt');
else
%     warning(strcat('No active notification file found in this folder. Please rename to', ...
%         ' activenotif.mat if one exists. Proceeding assuming the ZDC was off.'))
    activenotif = [];
end
       
if ~isfield(driftspecs, 'delta_narrow_ratio')
    driftspecs = drift_default_meanshift();
    driftspecs = driftspecs_meanshift_gui(driftspecs);
end

if driftspecs.skip_correction
    aligned.data{cull_channel} = data.data{cull_channel};
    drift_info = [];
    aligned.date = datetime;
    aligned.produced_by = 'compute_drift';
    aligned.units = 'nm';
    aligned.drift_info = drift_info;
    return
end

    
    



if driftspecs.correctz
    % z jumps (e.g. from focus hardware): from the notification file if there
    % is one, otherwise found in the data if switched on in the drift specs
    zjumps = [];
    if ~isempty(activenotif)
        zjumps.source = 'notification file (activenotif)';
    elseif isfield(driftspecs, 'zjump_detect') && driftspecs.zjump_detect
        [jf, zjumps] = find_z_jumps(data.data{cull_channel}, driftspecs, record);
        zjumps.source = 'found in the data (find_z_jumps)';
        activenotif = struct('jump_frames', jf, 'exclude', driftspecs.zjump_exclude);
    end
    [aligned.data{cull_channel}, drift_info] = compute_drift_meanshift_3D(data.data{cull_channel}, driftspecs, record, activenotif);
    drift_info.zjumps = zjumps;
    plot_z_drift(drift_info);
else
    [aligned.data{cull_channel}, drift_info] = compute_drift_meanshift_2D(data.data{cull_channel}, driftspecs, record);
end

% (own figures and axes, so nothing is drawn into the coriolis window)
ax = axes(figure('Name', 'XY drift'));
errorbar(ax, drift_info.drift(:,1), drift_info.drift(:,2), drift_info.stderr(:,2), drift_info.stderr(:,2), drift_info.stderr(:,1), drift_info.stderr(:,1), 'b-o')
xlabel(ax, 'X-Drift (nm)')
ylabel(ax, 'Y-Drift (nm)')
axis(ax, 'equal')

if nchannels > 1
    for i=find((1:nchannels) ~= cull_channel)
        [aligned.data{i}] = apply_shifts(data.data{i}, drift_info);
        if isfield(drift_info, 'zfit') && any(isnan(drift_info.zfit))
            % frames without a z drift (next to z jumps) are left out of
            % every channel, as in the drift channel
            aligned.data{i} = empty_frames(aligned.data{i}, isnan(drift_info.zfit));
        end
    end
end

aligned.date = datetime;
aligned.produced_by = 'compute_drift';
aligned.units = 'nm';
aligned.drift_info = drift_info;


function plot_z_drift(di)
% z drift with the segment edges (z jumps); with find_z_jumps, also the step
% size it found at each time bin edge
t = di.timings_frames(:);
zj = [];
if isfield(di, 'zjumps')
    zj = di.zjumps;
end
detected = isstruct(zj) && isfield(zj, 'rough');
fig = figure('Name', 'Z drift');
if detected
    ax = subplot(2, 1, 1, 'Parent', fig);
else
    ax = axes(fig);
end
errorbar(ax, di.midtiming_frames, di.drift(:,3), di.stderr(:,3), 'bo')
hold(ax, 'on');
plot(ax, t, di.zfit, 'b-')
starts = cellfun(@(s) s(1), di.segments(2:end));
if ~isempty(starts)
    xline(ax, t(starts), '--m');
end
xlabel(ax, 'frame');
ylabel(ax, 'z drift (nm)');
if numel(di.segments) > 1
    title(ax, sprintf('%d z jumps (%s); frames next to them left out', ...
        numel(di.segments) - 1, zj.source), 'Interpreter', 'none');
end
if detected
    ax2 = subplot(2, 1, 2, 'Parent', fig);
    r = zj.rough;
    stem(ax2, r.edges, r.step, 'k', 'Marker', 'none');
    hold(ax2, 'on');
    yline(ax2, zj.options.min_jump*[-1 1], ':b');
    if ~isempty(zj.jump_frames)
        xline(ax2, zj.jump_frames, '--m');
    end
    xlabel(ax2, 'frame');
    ylabel(ax2, 'step (nm)');
    title(ax2, sprintf('z jump search: step at each %d-frame bin edge (threshold %g)', ...
        zj.options.bin_frames, zj.options.min_jump));
end


function data = empty_frames(data, drop)
% remove all localizations in the frames where DROP is true (frames numbered
% through all movies, as in drift_info.zfit)
[nmov, nfr] = size(data);
f = fieldnames(data);
for k = find(drop(:))'
    i = ceil(k/nfr);
    j = k - (i - 1)*nfr;
    if i <= nmov
        for q = 1:numel(f)
            data(i, j).(f{q}) = [];
        end
    end
end
