function check_pair_limit(nfound, noutmax, capped, bytes_per_pair)
% CHECK_PAIR_LIMIT complain if pair finding stopped because it ran out of room
%    CHECK_PAIR_LIMIT(NFOUND, NOUTMAX, CAPPED, BYTES_PER_PAIR)
%    The Fcrosspairs* mex functions silently stop once NOUTMAX pairs are found
%    (their status output is not reliable), so NFOUND == NOUTMAX means some
%    pairs were missed.
%      - If the limit was lowered to fit in memory (CAPPED), this is an error
%        with identifier 'smlm:notEnoughMemory'.
%      - Otherwise it is a warning: the result is incomplete, as it would
%        have been before these checks were added.

if nfound < noutmax
    return
end

if capped
    error('smlm:notEnoughMemory', ...
        ['Finding pairs of localizations needed room for more than %d pairs ' ...
         '(%.1f GB), which is more than the allowed share of free memory. ' ...
         'Try a smaller rmax, fewer localizations (e.g. more alignment points ' ...
         'or downsampling), or wait until other MATLAB sessions use less memory.'], ...
        noutmax, noutmax*bytes_per_pair/2^30);
else
    warning('smlm:pairLimitReached', ...
        ['Pair limit of %d reached: some pairs of localizations were not found, ' ...
         'so this result may be inaccurate.'], noutmax);
end
