function [refValues, keptIndices, refIndices] = delay_manager(u, sampleIndices, delay, mode)
%DELAY_MANAGER  Align reference sequences for estimation/equalization modes.
%
%   [REF, KEPT, REFIDX] = DELAY_MANAGER(U, SAMPLEINDICES, DELAY, MODE)
%   shifts SAMPLEINDICES by DELAY taps to locate the reference samples in U.
%   MODE is either "estimation" or "equalization" and is used purely for
%   informative error messages and metadata.  Columns that would reference
%   out-of-range indices are discarded.  The function returns REF (row
%   vector of references), KEPT (indices in SAMPLEINDICES that remain), and
%   REFIDX (indices into U actually used).
%
%   This helper centralizes the delay bookkeeping for build_datasets so the
%   main pipeline can reason about D taps consistently and provides hooks
%   for logging/diagnostics in future steps.

arguments
    u (1,:) double
    sampleIndices (1,:) double
    delay (1,1) double {mustBeInteger}
    mode (1,:) char {mustBeMember(mode, {'estimation','equalization'})}
end

refIndices = sampleIndices - delay;
mask = refIndices >= 1 & refIndices <= numel(u);
if ~any(mask)
    error('delay_manager:NoValidSamples', ...
        'No samples remain after applying delay=%d in %s mode.', delay, mode);
end

refIndices = refIndices(mask);
keptIndices = sampleIndices(mask);
refValues = u(refIndices);

end
