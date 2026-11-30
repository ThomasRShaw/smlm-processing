function [dxout, dyout, dtout, status] = crosspairs(x1, y1, t1, x2, y2, t2, rmax,...
        taumin, taumax, noutmax)
% make sure inputs are the right shape.
check_crosspairs_inputs(x1, y1, t1);
check_crosspairs_inputs(x2, y2, t2);
 
% Sort based on x
[x1, s1] = sort(x1(:));
[x2, s2] = sort(x2(:));

y1 = y1(s1);
t1 = t1(s1);
y2 = y2(s2);
t2 = t2(s2);

% Fcrosspairs allocates room for noutmax pairs (dx, dy, dt) up front, so make
% sure that fits in memory, and report if the limit was reached.
bytes_per_pair = 3*8;
[noutmax, capped] = pair_limit_for_memory(noutmax, bytes_per_pair);

[dxout, dyout, dtout, status] = Fcrosspairs(x1, y1, t1, x2, y2, t2,...
                                    rmax, taumin, taumax, int64(noutmax));

check_pair_limit(numel(dxout), noutmax, capped, bytes_per_pair);
