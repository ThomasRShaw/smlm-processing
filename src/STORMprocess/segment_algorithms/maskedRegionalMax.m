function [ out ] = maskedRegionalMax( I, BW )
% MASKEDREGIONALMAX keep candidate pixels that are local maxima
%    OUT = MASKEDREGIONALMAX(I, BW) returns I .* BW with every candidate
%    pixel (BW true) set to 0 if any of its 8 neighbours in I .* BW is
%    larger. Neighbours outside the image, and NaN neighbours, are ignored.
%
%    Vectorized version of the original per-candidate loop; gives identical
%    results.

I = I .* BW;
out = I;

[h, w] = size(I);
P = -Inf(h + 2, w + 2);
P(2:end-1, 2:end-1) = I;
P(isnan(P)) = -Inf;          % a NaN neighbour never wins (NaN > val is false)
M = -Inf(h, w);              % largest of the 8 neighbours
for dr = -1:1
    for dc = -1:1
        if dr || dc
            M = max(M, P((2:h+1) + dr, (2:w+1) + dc));
        end
    end
end
out(BW & M > I) = 0;

end
