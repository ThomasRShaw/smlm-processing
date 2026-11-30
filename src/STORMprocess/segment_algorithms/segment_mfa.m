function [boxes, ctr, bginfo] = segment_mfa(Iall, specs)
% SEGMENT_MFA find candidate regions for multi-emitter fitting
%    [BOXES, CTR, BGINFO] = SEGMENT_MFA(IALL, SPECS) finds local maxima of a
%    band-pass filtered version of the calibrated movie IALL (height x width
%    x frames, photons) and cuts out a square region around each one.
%    Unlike SEGMENT, neighbouring spots are kept: overlapping molecules are
%    separated by the multi-emitter fit.
%
%    BOXES  (2*r_centroid+1) x (2*r_centroid+1) x N single, the regions
%           (edges padded with the median background)
%    CTR    N x 4: [frame, row, column, filter value] of each region centre
%           (row/column 0-based in IALL)
%    BGINFO struct with fields Imed, Imean (median and mean image), pts and
%           discvals (filled in by STORMprocess after fitting)
%
%    Detection: (Gaussian of width PSFwidth) - (9x9 mean) filter of each frame
%    minus the median image; a pixel is a candidate if it is the maximum of
%    its 3x3 neighbourhood and above specs.mfa_thresh times the noise expected
%    from the background level (calibrated EMCCD data: variance ~ sqrt(2) x
%    mean), so crowded frames do not raise the threshold.

[h, w, nfr] = size(Iall);
hw = specs.r_centroid; sz = 2*hw + 1;
Imed = median(Iall, 3);
bginfo = struct('Imed', Imed, 'Imean', mean(Iall, 3), 'pts', {cell(1, nfr)}, 'discvals', {cell(1, nfr)});

kern = fspecial('gaussian', 9, specs.PSFwidth) - fspecial('average', 9);
noise = sqrt(sqrt(2)*max(median(Imed(:)), eps)) * norm(kern(:));
thr = specs.mfa_thresh * noise;

found = cell(nfr, 1);
for f = 1:nfr
    F = imfilter(Iall(:,:,f) - Imed, kern, 'replicate');
    M = F == imdilate(F, ones(3)) & F > thr;
    [r, c] = find(M);
    found{f} = [repmat(f, numel(r), 1), r - 1, c - 1, F(M)];
end
ctr = vertcat(found{:});
n = size(ctr, 1);

% cut out the regions from a padded copy of the movie
P = padarray(single(Iall), [hw hw 0], single(median(Imed(:))));
boxes = zeros(sz, sz, n, 'single');
for k = 1:n
    boxes(:,:,k) = P(ctr(k,2) + (1:sz), ctr(k,3) + (1:sz), ctr(k,1));
end
end
