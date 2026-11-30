function ok = check_memory(nbytes, what)
% CHECK_MEMORY stop before an operation that would use too much memory
%    CHECK_MEMORY(NBYTES, WHAT) throws an error with identifier
%    'smlm:notEnoughMemory' if NBYTES is more than the allowed fraction of
%    the memory currently available (see AVAILABLE_MEMORY). WHAT is a short
%    description used in the error message, e.g. 'Rendering the image'.
%
%    OK = CHECK_MEMORY(...) returns true/false instead of throwing an error.
%
%    The allowed fraction defaults to 0.5 (half of the free memory, leaving
%    room for other users and for temporary copies). To change it for your
%    MATLAB installation:
%        setpref('smlm_processing', 'memory_fraction', 0.25)
%    and to go back to the default:
%        rmpref('smlm_processing', 'memory_fraction')

if nargin < 2
    what = 'This operation';
end

frac = getpref('smlm_processing', 'memory_fraction', 0.5);
[avail, source] = available_memory();
allowed = frac*avail;

ok = nbytes <= allowed;
if nargout == 0 && ~ok
    error('smlm:notEnoughMemory', ...
        ['%s would need about %s of memory, but only %s is free right now ' ...
         '(limit: %d%% of free memory, from %s). ' ...
         'Try a larger pixel size, a smaller region or frame range, or wait ' ...
         'until other MATLAB sessions on this computer use less memory.'], ...
        what, format_bytes(nbytes), format_bytes(avail), round(100*frac), source);
end


function s = format_bytes(b)
if ~isfinite(b)
    s = 'unknown';
elseif b >= 2^30
    s = sprintf('%.1f GB', b/2^30);
else
    s = sprintf('%.0f MB', b/2^20);
end
