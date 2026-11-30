function [groupr, how_used] = grouping_radii(specs, resolution, nchannels)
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

specs = validate_grouping_specs(specs);
groupr = cell(1, nchannels);
how_used = cell(1, nchannels);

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
end

