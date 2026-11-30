function specs = validate_grouping_specs(specs)
% VALIDATE_GROUPING_SPECS fill in grouping settings missing from older records
%    SPECS = VALIDATE_GROUPING_SPECS(SPECS) returns SPECS with any missing
%    or empty fields filled in from GROUPING_DEFAULT (in the units of SPECS,
%    or nm). Settings already present are kept.
if isempty(specs) || ~isstruct(specs)
    specs = struct();
end
units = 'nm';
if isfield(specs, 'units') && ~isempty(specs.units)
    units = specs.units;
end
d = grouping_default(units);
f = fieldnames(d);
for k = 1:numel(f)
    if ~isfield(specs, f{k}) || isempty(specs.(f{k}))
        specs.(f{k}) = d.(f{k});
    end
end
if ~any(strcmp(specs.how, {'auto', 'fixed'}))
    warning('grouping_specs.how = ''%s'' is not known; using ''auto''', specs.how);
    specs.how = 'auto';
end
