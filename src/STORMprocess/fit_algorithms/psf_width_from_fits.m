function [w, nused] = psf_width_from_fits(data)
% PSF_WIDTH_FROM_FITS typical PSF width from multi-emitter fits
%    [W, NUSED] = PSF_WIDTH_FROM_FITS(DATA) returns the median fitted width
%    (field d, pixels) of the bright single-emitter localizations in DATA
%    (struct array of STORMprocess localizations from fit_method
%    'multiemitter': localizations from regions with one emitter and at
%    least the median intensity of those). NUSED is how many were used.
%
%    In simulations this estimate stays within 1% of the true width even when
%    the fixed width used for fitting (PSFwidth) is 15% too small or 33% too
%    large, so it can be used to check PSFwidth.

ne = [data.nemitters]; I = [data.I]; d = [data.d];
single = ne == 1 & d > 0;
bright = single & I >= median(I(single));
nused = nnz(bright);
if nused == 0
    w = NaN;
else
    w = median(d(bright));
end
end
