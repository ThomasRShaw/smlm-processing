function [cullspec, changed] = cullspecs_for_fit_method(cullspec, fit_method)
% CULLSPECS_FOR_FIT_METHOD adapt one channel's cull specs to its fit method
%    [CULLSPEC, CHANGED] = CULLSPECS_FOR_FIT_METHOD(CULLSPEC, FIT_METHOD)
%    For FIT_METHOD 'multiemitter', switches off (culltype 'none') any culling
%    on xroi or yroi, the position relative to the fitting-region centre:
%    with several emitters in one region, correctly separated neighbours lie
%    far from the centre and would be removed (16% of the localizations from
%    multi-emitter regions in a test dataset). The rows are kept, so they can
%    be switched back on in the culling window. Other settings are unchanged.
%    CHANGED is true if anything was switched off.
%
%    For FIT_METHOD 'cnn' (trained network), whose fits have only x, y, z
%    and score: if CULLSPEC culls on any other field (e.g. the 2D defaults
%    of a record switched to 'cnn'), it is replaced by cull_defaults('cnn').
%
%    For other fit methods CULLSPEC is returned unchanged.

changed = false;
if strcmp(fit_method, 'cnn')
    cnnfields = {'x', 'y', 'z', 'score', 'discval'};
    used = ~strcmp({cullspec.culltype}, 'none');
    if isempty(cullspec) || any(~ismember({cullspec(used).field}, cnnfields))
        cullspec = cull_defaults('cnn');
        changed = true;
    end
    return
end
if ~strcmp(fit_method, 'multiemitter') || isempty(cullspec)
    return
end
for k = 1:numel(cullspec)
    if any(strcmp(cullspec(k).field, {'xroi', 'yroi'})) && ~strcmp(cullspec(k).culltype, 'none')
        cullspec(k).culltype = 'none';
        changed = true;
    end
end
end
