function s = cnn_setup(varargin)
% CNN_SETUP the Python program and AutoDS3D code used for 'cnn' fitting on this computer
%    S = CNN_SETUP() returns the settings saved for this computer (MATLAB
%    preferences), with fields python and autods3d_dir (and device).
%
%    CNN_SETUP('python', P, 'autods3d_dir', A) saves them:
%      python        the Python executable of an environment with torch,
%                    numpy, scipy and scikit-learn (e.g. .../envs/autods3d/python.exe
%                    on Windows, .../envs/autods3d/bin/python on macOS/Linux).
%                    Default on Linux (Great Lakes): the shared environment in
%                    /nfs/turbo/lsa-sveatch/group/Software/autods3d-python, made
%                    by batch/setup_greatlakes_python.sh
%      autods3d_dir  the AutoDS3D folder that contains DS3Dplus (default: the
%                    lab copy, L:\global mfiles\AutoDS3D)
%      device        'auto' (default: NVIDIA GPU, Apple GPU, else CPU),
%                    'cuda', 'mps' or 'cpu'
%
%    Paths on the lab drive are found on other computers too (see lab_path).
%
%    Example (Windows):
%      cnn_setup('python', 'C:\Users\me\miniforge3\envs\autods3d\python.exe')

group = 'smlm_processing';
names = {'python', 'autods3d_dir', 'device'};
if nargin > 0
    p = inputParser;
    for k = 1:numel(names)
        p.addParameter(names{k}, []);
    end
    p.parse(varargin{:});
    for k = 1:numel(names)
        v = p.Results.(names{k});
        if ~isempty(v)
            setpref(group, ['cnn_' names{k}], char(v));
        end
    end
end
s = struct();
for k = 1:numel(names)
    s.(names{k}) = getpref(group, ['cnn_' names{k}], '');
end
if isempty(s.device)
    s.device = 'auto';
end
if isempty(s.autods3d_dir)
    s.autods3d_dir = 'L:\global mfiles\AutoDS3D'; % lab copy (lab_path finds it on other computers)
end
if isempty(s.python) && isunix && ~ismac
    % Linux (Great Lakes): the shared environment made by
    % batch/setup_greatlakes_python.sh, if it is there
    p = '/nfs/turbo/lsa-sveatch/group/Software/autods3d-python/envs/autods3d/bin/python';
    if isfile(p)
        s.python = p;
    end
end
if nargout == 0 && nargin == 0
    disp(s)
    clear s
end
