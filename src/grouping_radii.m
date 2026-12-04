function [groupr, how_used, zgroupr, zhow_used] = grouping_radii(specs, resolution, nchannels)
% GROUPING_RADII grouping radius for each channel
%    [GROUPR, HOW_USED] = GROUPING_RADII(SPECS, RESOLUTION, NCHANNELS)
%    SPECS is a grouping_specs struct (see GROUPING_DEFAULT). RESOLUTION is
%    record.resolution (a cell array with one entry per channel; for 3D
%    channels the first element, the xy resolution, is used), or [] if the
%    resolution has not been calculated.
%
%    GROUPR is a 1 x NCHANNELS cell array of radii. HOW_USED{i} describes
%    how the radius of channel i was chosen, e.g. '2 x resolution (9.8)',
%    'fixed', or 'no resolution: fallback'.
%
%    ZGROUPR{i} is the z radius for 3D data (see GROUPSTORM; used only if the
%    data have z): SPECS.z_multfac x the z resolution (RESOLUTION{i}(2)) for
%    'auto', SPECS.z_groupr for 'fixed', or Inf if SPECS.use_z is false.
%    ZHOW_USED{i} describes how it was chosen.

specs = validate_grouping_specs(specs);
groupr = cell(1, nchannels);
how_used = cell(1, nchannels);
zgroupr = cell(1, nchannels);
zhow_used = cell(1, nchannels);

for i = 1:nchannels
    switch specs.how
        case 'fixed'
            groupr{i} = specs.groupr;
            how_used{i} = 'fixed';
        otherwise % 'auto'
            r = [];
            if iscell(resolution) && numel(resolution) >= i && ~isempty(resolution{i})
                r = resolution{i}(1);
            end
            if ~isempty(r) && isfinite(r) && r > 0
                groupr{i} = specs.multfac*r;
                how_used{i} = sprintf('%g x resolution (%.3g)', specs.multfac, r);
            else
                groupr{i} = specs.fallback_groupr;
                how_used{i} = 'no resolution yet: fallback radius';
            end
    end

    % z radius (3D data)
    if ~specs.use_z
        zgroupr{i} = Inf;
        zhow_used{i} = 'z not used';
    elseif strcmp(specs.how, 'fixed')
        zgroupr{i} = specs.z_groupr;
        zhow_used{i} = 'fixed';
    else
        rz = [];
        if iscell(resolution) && numel(resolution) >= i && numel(resolution{i}) >= 2
            rz = resolution{i}(2);
        end
        if ~isempty(rz) && isfinite(rz) && rz > 0
            zgroupr{i} = specs.z_multfac*rz;
            zhow_used{i} = sprintf('%g x z resolution (%.3g)', specs.z_multfac, rz);
        else
            zgroupr{i} = specs.fallback_z_groupr;
            zhow_used{i} = 'no z resolution: fallback radius';
        end
    end
end
