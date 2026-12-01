function is = imagestruct_default(fname)

if ischar(fname) || isstring(fname)
    % the full path is saved; lab_path finds it again on other computers
    dentry = dir(lab_path(char(fname)));
    if ~isempty(dentry)
        fullname = fullfile(dentry.folder, dentry.name);
        ds = load(fullname);
        is.data_fname = fullname; %which(fname);
        fprintf('Using absolute path: %s\n', is.data_fname);
    else
        error('imagestruct_default: Can''t find file %s', char(fname));
    end
    is.data = [];
else
    ds = fname;
    is.data = ds;
    is.data_fname = [];
end

nchan = numel(ds.data);
is.channels = nchan;
is.units = ds.units;
switch is.units
    case 'nm'
        fac = 1;
    case 'um'
        fac = 1e-3;
    case 'px'
        fac = 1/160;
end
is.psize = 16*fac;
is.imageref = default_iref(ds.data{1}, is.psize);
is.sigmablur = repmat(20, 1, nchan)*fac;
is.cmin = zeros(1, nchan);
is.cmax = is.cmin + 1;
if nchan == 1
    is.color = {'white'};
else
    is.color = {'green', 'magenta'};
end

is.channel_names = cell(1,nchan);
is.maskx = cell(1,0);
is.masky = cell(1,0);
