function [culled, cullinds] = cull_block(data, record)

cs = record.cullspecs;

% multi-emitter fits: culling on xroi/yroi removes correctly separated
% neighbours (coriolis_gui switches it off after fitting; warn if it is on)
if isfield(record, 'SPspecs')
    for i = 1:min(numel(cs), numel(record.SPspecs))
        [~, active] = cullspecs_for_fit_method(cs{i}, record.SPspecs(i).fit_method);
        if active
            warning('cull_block:xroiMultiemitter', ['Channel %d was fitted with ''multiemitter'' ' ...
                'but is culled on xroi/yroi, which removes correctly separated neighbours. ' ...
                'Set those rows to ''none'' in the culling window unless this is intended.'], i);
        end
    end
end

[culled.data, cullinds] = cellfun(@cullSTORM, data.data, cs,...
    'UniformOutput', false);

culled.date = datetime;
culled.produced_by = 'cullSTORM';
culled.units = data.units;