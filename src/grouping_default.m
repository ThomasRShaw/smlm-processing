function options = grouping_default(units)

fac = 1;
if nargin < 1
    units = 'px';
end

switch units
    case 'nm'
        fac = 1;
    case {'pix', 'px', 'pixel', 'pixels'}
        fac = 1/160;
        units = 'px';
    case 'um'
        fac = 1e-3;
end
        
options.how = 'auto';            % 'auto': radius = multfac x resolution; 'fixed': radius = groupr
options.groupr = 30*fac;         % radius used when how = 'fixed'
options.units = units;
options.multfac = 2;             % multiple of the resolution used when how = 'auto'
options.fallback_groupr = 30*fac;% radius used when how = 'auto' but there is no resolution yet
% 3D data: also require the z difference to be within a z radius
options.use_z = true;            % false: group by x and y only (z is averaged)
options.z_multfac = 2;           % multiple of the z resolution used when how = 'auto'
options.fallback_z_groupr = 100*fac; % z radius when how = 'auto' but there is no z resolution yet
options.z_groupr = 100*fac;      % z radius used when how = 'fixed'
