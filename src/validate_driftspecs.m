function driftspecs = validate_driftspecs(driftspecs, version, datastruct)
% VALIDATE_DRIFTSPECS read driftspecs as correct version
%    VALIDATE_DRIFTSPECS(DRIFTSPECS, VERSION) update DRIFTSPECS structure to desired VERSION
%
if ~isfield(driftspecs, 'version')
    driftspecs.version = 0;
end

while driftspecs.version < version
    driftspecs = update_driftspecs(driftspecs, datastruct);
end

if driftspecs.version ~= version
    error('Could not update driftspecs to this version. Is driftspecs version newer than requested?')
end


function driftspecs = update_driftspecs(driftspecs, datastruct)
% UPDATE_driftspecs update the driftspecs struct from its current version to the next one
fprintf('input driftspecs was version %g. updating now\n', driftspecs.version);

% Options added in version 0.2. These values reproduce how records made
% before 0.2 were processed (all time blocks compared, no downsampling), so
% reprocessing an old record gives the same result. New records get the
% defaults from drift_default instead.
v02_old_behavior = struct('local_tbins_flag', 0, 'local_tbin_width', 10, ...
    'downsample_flag', 0, 'points_per_frame', 100);

if driftspecs.version < 0.1
    % 0 -> 0.1: retain settings from previous version, fill the rest from defaults
    dold = driftspecs;
    if isfield(datastruct.data{1}(1), 'z')
        driftspecs = drift_default(datastruct, 'spline');
    else
        driftspecs = drift_default(datastruct, 'gaussianPSF');
    end
    % leave the 0.2 options to the 0.1 -> 0.2 step below
    driftspecs = rmfield(driftspecs, fieldnames(v02_old_behavior));
    fs = fieldnames(dold);
    for i = 1:numel(fs)
        driftspecs.(fs{i}) = dold.(fs{i});
    end
    driftspecs.version = 0.1;
elseif driftspecs.version < 0.2
    % 0.1 -> 0.2: add local time bin and downsampling options if missing
    fs = fieldnames(v02_old_behavior);
    for i = 1:numel(fs)
        if ~isfield(driftspecs, fs{i})
            driftspecs.(fs{i}) = v02_old_behavior.(fs{i});
        end
    end
    driftspecs.version = 0.2;
elseif driftspecs.version < 0.3
    % 0.2 -> 0.3: z jump options (find_z_jumps); off, as before
    z = zjump_defaults(driftspecs);
    fs = fieldnames(z);
    for i = 1:numel(fs)
        if ~isfield(driftspecs, fs{i})
            driftspecs.(fs{i}) = z.(fs{i});
        end
    end
    driftspecs.version = 0.3;
else
    error('No update defined from driftspecs version %g', driftspecs.version)
end

function z = zjump_defaults(driftspecs)
% z jump options added in version 0.3 (see find_z_jumps)
fac = 1;
if isfield(driftspecs, 'units')
    switch driftspecs.units
        case 'um', fac = 1e-3;
        case {'px', 'pix', 'pixel', 'pixels'}, fac = 1/160;
    end
end
z.zjump_detect = 0;          % 1 = find z jumps in the data (if no notification file)
z.zjump_min = 30*fac;        % smallest jump
z.zjump_direction = 'opposite'; % 'opposite' (to the drift), 'up', 'down', 'either'
z.zjump_exclude = 15;        % frames left out on each side of a jump
z.zjump_bin_frames = 0;      % time bin length for the jump search (frames; 0 = automatic)