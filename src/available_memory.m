function [bytes, source] = available_memory(meminfo_file)
% AVAILABLE_MEMORY estimate how much memory MATLAB can use right now, in bytes
%    [BYTES, SOURCE] = AVAILABLE_MEMORY() returns the memory currently free
%    for new data and a short description of where the number came from.
%
%    On Linux this is MemAvailable from /proc/meminfo (memory that can be
%    used without swapping, shared with everyone logged in), further limited
%    by a cgroup memory limit if one is set (e.g. on a cluster). On Windows
%    it comes from MATLAB's MEMORY function. If no estimate is possible,
%    BYTES is Inf.
%
%    AVAILABLE_MEMORY(MEMINFO_FILE) reads MEMINFO_FILE instead of
%    /proc/meminfo (for testing).
%
%    Note: on Linux, MATLAB usually cannot catch running out of memory --
%    the operating system kills the whole MATLAB process instead. That is why
%    large requests should be checked against this number first (see
%    CHECK_MEMORY).

bytes = Inf;
source = 'unknown (no memory check possible on this system)';

if nargin > 0 || (isunix && ~ismac)
    if nargin < 1
        meminfo_file = '/proc/meminfo';
    end
    try
        txt = fileread(meminfo_file);
        tok = regexp(txt, 'MemAvailable:\s*(\d+)\s*kB', 'tokens', 'once');
        if isempty(tok) % very old kernels: approximate with free + cached
            free = regexp(txt, 'MemFree:\s*(\d+)\s*kB', 'tokens', 'once');
            cached = regexp(txt, '\nCached:\s*(\d+)\s*kB', 'tokens', 'once');
            bytes = 1024*(str2double(free{1}) + str2double(cached{1}));
            source = [meminfo_file ' (MemFree + Cached)'];
        else
            bytes = 1024*str2double(tok{1});
            source = [meminfo_file ' (MemAvailable)'];
        end
    catch
        % leave as Inf
    end
    if nargin < 1
        cg = cgroup_available();
        if cg < bytes
            bytes = cg;
            source = 'cgroup memory limit';
        end
    end
elseif ispc
    try
        [user, sys] = memory;
        bytes = min(sys.PhysicalMemory.Available, user.MemAvailableAllArrays);
        source = 'MATLAB memory()';
    catch
        % leave as Inf
    end
end


function bytes = cgroup_available()
% memory left under a cgroup limit (v2, then v1); Inf if there is no limit
bytes = Inf;
pairs = {'/sys/fs/cgroup/memory.max', '/sys/fs/cgroup/memory.current'; ...
         '/sys/fs/cgroup/memory/memory.limit_in_bytes', '/sys/fs/cgroup/memory/memory.usage_in_bytes'};
for i = 1:size(pairs, 1)
    try
        lim = str2double(strtrim(fileread(pairs{i,1})));
        used = str2double(strtrim(fileread(pairs{i,2})));
        if isfinite(lim) && isfinite(used) && lim < 2^60 % "max" or huge = no limit
            bytes = max(0, lim - used);
            return
        end
    catch
    end
end
