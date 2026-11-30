function [data, discvals] = mfa_collect(out, ctr, nframes, hw, dx, dy)
% MFA_COLLECT turn multi-emitter fits into STORMprocess localization data
%    [DATA, DISCVALS] = MFA_COLLECT(OUT, CTR, NFRAMES, HW, DX, DY)
%    OUT: result of FITPSF_GPUMFA; CTR: region centres from SEGMENT_MFA
%    ([frame, row, column, filter value], 0-based in the channel image);
%    HW: region half-width (r_centroid); DX, DY: camera crop offsets added by
%    STORMprocess.
%
%    Regions overlap, so the same molecule can be fitted in several of them.
%    Each emitter is kept only in the region whose centre is closest to it.
%
%    DATA is a 1 x NFRAMES struct with the same fields as the gaussianPSF
%    fits (xroi, yroi, I, widthxx, widthyy, d, errorsigma, errorx, errory,
%    bg, errorI, errorbg, LL, x, y) plus nemitters, the number of emitters in
%    the region the localization came from. x, y follow the STORMprocess
%    convention (1-based pixel coordinates of the channel image + crop
%    offset). widthxx = widthyy = d is each emitter's own fitted width.
%    DISCVALS{frame} holds the detection filter value of each localization.

fields = {'xroi', 'yroi', 'I', 'widthxx', 'widthyy', 'd', 'errorsigma', 'errorx', 'errory', ...
          'bg', 'errorI', 'errorbg', 'LL', 'x', 'y', 'nemitters'};
empty = cell2struct(repmat({zeros(1, 0)}, numel(fields), 1), fields, 1);
data = repmat(empty, 1, nframes);
discvals = repmat({zeros(1, 0)}, 1, nframes);
nmax = size(out.x, 2);

[frames, ~, which] = unique(ctr(:, 1));
regions = accumarray(which, (1:size(ctr, 1))', [], @(v) {v});
for j = 1:numel(frames)
    f = frames(j);
    in = regions{j};
    used = (1:nmax) <= out.n(in);                              % emitters fitted in each region
    if ~any(used(:)), continue, end
    [reg, slot] = find(used);                                  % local region index, emitter slot
    g = in(reg); lin = sub2ind(size(out.x), g, slot);
    col = ctr(g, 3) - hw + out.x(lin); row = ctr(g, 2) - hw + out.y(lin);
    % keep each emitter only in the region whose centre is closest
    [~, nearest] = min((col - ctr(in, 3)').^2 + (row - ctr(in, 2)').^2, [], 2);
    keep = nearest == reg;
    g = g(keep); lin = lin(keep); col = col(keep); row = row(keep);
    w = out.w(lin)';
    data(f) = cell2struct({col' - ctr(g,3)', row' - ctr(g,2)', out.I(lin)', w, w, w, out.dw(lin)', ...
        out.dx(lin)', out.dy(lin)', out.bg(g)', out.dI(lin)', out.dbg(g)', out.LL(g)', ...
        col' + 1 + dx, row' + 1 + dy, out.n(g)'}', fields, 1);
    discvals{f} = ctr(g, 4)';
end
end
