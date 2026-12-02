function p = lab_path(p, here)
% LAB_PATH find a saved file path on this computer
%    P = LAB_PATH(P) returns P unchanged if it exists. Otherwise, if P points
%    into the lab's shared drive as seen from another computer, it returns the
%    same file as seen from this one. Records and imagestructs store full paths
%    (e.g. the spline z calibration, the dual-view transform, is.data_fname),
%    so a record made on one computer can be used on all of them:
%
%      Linux lab computer   /lipid/group/...   or  /nfs/turbo/lsa-sveatch/group/...
%      Great Lakes          /nfs/turbo/lsa-sveatch/group/...
%      Windows              X:\...  or  X:\group\...   (any drive letter)
%                           \\lsa-sveatch.turbo.storage.umich.edu\lsa-sveatch\group\...
%
%    P = LAB_PATH(P, HERE) also looks for a file of the same name in folder
%    HERE (usually the dataset folder) if it is found nowhere else, e.g. a
%    calibration file copied next to the data after its original was moved.
%
%    If nothing is found, P is returned unchanged, so the caller's error
%    message shows the saved path. Works for files and folders.
%
%    Other mount points can be added for this MATLAB installation with
%        setpref('smlm_processing', 'lab_roots', {'/Volumes/group'})
%    (folders that correspond to the lab drive's group folder).

if nargin < 2, here = ''; end
if isstring(p), p = char(p); end
if isempty(p) || ~ischar(p) || exists(p)
    return
end

rel = lab_relative(p);
if ~isempty(rel)
    for root = lab_roots()
        c = fullfile(root{1}, rel);
        if exists(c)
            remember_root(root{1});
            p = c;
            return
        end
    end
end

% last resort: same file name in the given folder
if ~isempty(here)
    [~, name, ext] = fileparts(strrep(p, '\', '/'));
    c = fullfile(here, [name ext]);
    if exists(c)
        fprintf('lab_path: %s not found; using %s\n', p, c);
        p = c;
    end
end
end


function tf = exists(p)
tf = exist(p, 'file') == 2 || exist(p, 'dir') == 7;
end

function rel = lab_relative(p)
% part of p below the lab drive's group folder ('' if p is not a lab path),
% with this computer's file separators
q = strrep(p, '\', '/');
prefixes = {'^//lsa-sveatch[^/]*/lsa-sveatch/group/', ...  % Windows network path
            '^/nfs/turbo/lsa-sveatch/group/', ...         % Linux, Great Lakes
            '^/lipid/group/', ...                         % Linux lab computer
            '^[A-Za-z]:/group/', ...                      % Windows, drive = lsa-sveatch
            '^[A-Za-z]:/'};                               % Windows, drive = group
rel = '';
for k = 1:numel(prefixes)
    m = regexp(q, prefixes{k}, 'end', 'once', 'ignorecase');
    if ~isempty(m)
        rel = q(m+1:end);
        break
    end
end
rel = strrep(rel, '/', filesep);
end

function roots = lab_roots()
% folders on this computer that may be the lab drive's group folder; the one
% that worked last time first
last = remember_root();
user = getpref('smlm_processing', 'lab_roots', {});
if ischar(user), user = {user}; end
if ispc
    roots = {};
    for d = 'C':'Z'
        if exist([d ':\'], 'dir') == 7
            roots = [roots, {[d ':\']}, {[d ':\group']}]; %#ok<AGROW>
        end
    end
    roots{end+1} = '\\lsa-sveatch.turbo.storage.umich.edu\lsa-sveatch\group';
else
    roots = {'/nfs/turbo/lsa-sveatch/group', '/lipid/group'};
end
roots = [user(:)', roots];
if ~isempty(last)
    roots = [{last}, roots(~strcmp(roots, last))];
end
roots = unique(roots, 'stable');
end

function out = remember_root(root)
% the lab root that worked most recently (kept for this MATLAB session)
persistent saved
if nargin > 0
    saved = root;
end
out = saved;
end
