function [noutmax, capped] = pair_limit_for_memory(noutmax, bytes_per_pair)
% PAIR_LIMIT_FOR_MEMORY lower a pair-finding limit so its output fits in memory
%    [NOUTMAX, CAPPED] = PAIR_LIMIT_FOR_MEMORY(NOUTMAX, BYTES_PER_PAIR)
%    The Fcrosspairs* mex functions allocate room for NOUTMAX pairs up front.
%    This returns the smaller of the requested NOUTMAX and the number of pairs
%    that fit in the allowed fraction of free memory (see CHECK_MEMORY).
%    CAPPED is true if the limit had to be lowered. Use CHECK_PAIR_LIMIT after
%    the mex call to find out whether the limit was reached.

frac = getpref('smlm_processing', 'memory_fraction', 0.5);
allowed = floor(frac*available_memory()/bytes_per_pair);
capped = double(noutmax) > allowed;
if capped
    noutmax = max(1, allowed);
end
