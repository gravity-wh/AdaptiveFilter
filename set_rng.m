function state = set_rng(seed)
%SET_RNG  Centralised RNG handler for reproducible experiments.
%
%   SET_RNG(SEED) sets MATLAB's global random stream to SEED using the
%   'twister' generator.  When SEED is empty or the string "shuffle", the
%   stream is shuffled from the current system time.
%
%   S = SET_RNG(SEED) also returns the previous RNG state so that callers can
%   reestablish it after running stochastic code blocks (useful for unit
%   tests and Monte-Carlo sweeps).
%
%   The helper accepts either a scalar numeric seed or a structure with the
%   fields `seed` and `generator`.  The structure form makes it easy to store
%   configuration fragments such as cfg.tx or cfg.noise directly:
%
%       prev = set_rng(cfg.tx);
%       ... % stochastic operations
%       set_rng(prev); % restore
%
%   The function always returns the *new* RNG state when an output is
%   requested.
%
%   See also RNG, LOAD_DEFAULT_CFG.

if nargin == 0 || isempty(seed)
    seed = 'shuffle';
end

if isstruct(seed)
    if isfield(seed, 'seed')
        numericSeed = seed.seed;
    else
        numericSeed = seed.rngSeed;
    end
    if isfield(seed, 'generator')
        generator = seed.generator;
    else
        generator = 'twister';
    end
else
    numericSeed = seed;
    generator = 'twister';
end

prevState = rng; %#ok<NASGU> Used to capture state for callers.

if ischar(numericSeed) || (isstring(numericSeed) && numericSeed == "shuffle")
    rng('shuffle');
else
    rng(numericSeed, generator);
end

if nargout
    state = rng;
end

end
