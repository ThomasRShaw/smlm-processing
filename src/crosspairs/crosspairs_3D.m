function [dxout, dyout, dzout, dtout] = crosspairs_3D(x1, y1, z1, t1, x2, y2, z2, t2, rmax,...
        taumin, taumax, noutmax)
% make sure inputs are the right shape.
check_crosspairs_inputs(x1, y1, t1, z1);
check_crosspairs_inputs(x2, y2, t2, z2);
 
% Sort based on x1
[x1, s1] = sort(x1(:));
[x2, s2] = sort(x2(:));

y1 = y1(s1);
z1 = z1(s1);
t1 = t1(s1);
y2 = y2(s2);
z2 = z2(s2);
t2 = t2(s2);

% Fcrosspairs_3D allocates room for noutmax pairs (dx, dy, dz, dt) up front,
% so make sure that fits in memory, and report if the limit was reached.
bytes_per_pair = 4*8;
[noutmax, capped] = pair_limit_for_memory(noutmax, bytes_per_pair);

[dxout, dyout, dzout, dtout] = Fcrosspairs_3D(x1, y1, z1, t1, x2, y2, z2, t2,...
                                    rmax, taumin, taumax, int64(noutmax));

check_pair_limit(numel(dxout), noutmax, capped, bytes_per_pair);
