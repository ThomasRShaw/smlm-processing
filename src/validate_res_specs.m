function res_specs = validate_res_specs(res_specs, version)
% VALIDATE_DRIFTSPECS read res_specs as correct version
%    VALIDATE_DRIFTSPECS(DRIFTSPECS, VERSION) update DRIFTSPECS structure to desired VERSION
%
if ~isfield(res_specs, 'version')
    res_specs.version = 0;
end

while res_specs.version < version
    res_specs = update_res_specs(res_specs);
end

if res_specs.version ~= version
    error('Could not update res_specs to this version. Is res_specs version newer than requested?')
end


function res_specs = update_res_specs(res_specs)
% UPDATE_res_specs update the res_specs struct to the current version
%   0 -> 0.1: fill in missing settings from defaults
%   0.1 -> 0.2: add options for the published method (lsf_*, spacewin)
%   0.2 -> 0.3: add options for 3D channels (lsf3d_*)
% Settings already in res_specs are kept; missing ones come from
% resolution_default.
fprintf('input res_specs was version %g. updating now\n', res_specs.version);
rold = res_specs;
if isfield(rold, 'units') && ~isempty(rold.units)
    res_specs = resolution_default(rold.units);
else
    res_specs = resolution_default('nm');
end
fs = fieldnames(rold);
for i = 1:numel(fs)
    if ~strcmp(fs{i}, 'version')
        res_specs.(fs{i}) = rold.(fs{i});
    end
end

res_specs.version = 0.3;