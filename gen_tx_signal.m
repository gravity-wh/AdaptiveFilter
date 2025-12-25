function [u, meta] = gen_tx_signal(cfg)
%GEN_TX_SIGNAL  Generate complex AR transmitter sequence with optional stats.
%
%   [U, META] = GEN_TX_SIGNAL(CFG) produces a 1xN CSCG AR process according
%   to cfg fields: arCoeffs, sigma2, length, rngSeed, validateStats.  META
%   returns bookkeeping information useful for experiment logs.
%
%   Required cfg fields:
%       arCoeffs      : vector of AR recursion coefficients a_k in
%                       u_n = sum_k a_k u_{n-k} + v_n
%       sigma2        : driving noise variance (scalar)
%       length        : number of samples
%       rngSeed       : seed for reproducibility
%       validateStats : logical; when true compute diagnostics
%
%   See also SET_RNG, APPLY_CHANNEL.

arguments
    cfg struct
end

coeffs = cfg.arCoeffs(:).';
N = cfg.length;
if N <= 0
    error('gen_tx_signal:BadLength', 'cfg.length must be positive.');
end

if ~isfield(cfg, 'rngSeed')
    error('gen_tx_signal:MissingSeed', 'cfg.rngSeed is required for reproducibility.');
end
set_rng(cfg.rngSeed);

noise = sqrt(cfg.sigma2/2) * (randn(1, N) + 1j*randn(1, N));
guardInfo = struct('enabled', false, 'originalMaxPole', NaN, ...
    'adjustedMaxPole', NaN, 'scaleFactor', 1, 'targetMaxPole', NaN);

if get_opt(cfg, 'stabilityGuard', false)
    guardInfo.enabled = true;
    guardInfo.targetMaxPole = get_opt(cfg, 'maxPoleRadius', 0.98);
    candidateDen = [1, -coeffs];
    poles = roots(candidateDen);
    if isempty(poles)
        poleRadius = 0;
    else
        poleRadius = max(abs(poles));
    end
    guardInfo.originalMaxPole = poleRadius;
    if poleRadius >= guardInfo.targetMaxPole && poleRadius > 0
        safeRadius = min(guardInfo.targetMaxPole, 0.999);
        scale = safeRadius / poleRadius;
        coeffs = coeffs * scale;
        guardInfo.scaleFactor = scale;
        candidateDen = [1, -coeffs];
        poles = roots(candidateDen);
        if isempty(poles)
            guardInfo.adjustedMaxPole = 0;
        else
            guardInfo.adjustedMaxPole = max(abs(poles));
        end
    else
        guardInfo.adjustedMaxPole = poleRadius;
    end
else
    candidateDen = [1, -coeffs];
end

arDen = candidateDen;
% Filter the white CSCG noise through 1/A(z) to obtain AR output.
u = filter(1, arDen, noise);

% Sanity check for numerical stability
if any(~isfinite(u))
    warning('gen_tx_signal:Unstable', 'AR filter produced non-finite values; clamping output.');
    u(~isfinite(u)) = 0;
end

meta = struct();
meta.rngSeed = cfg.rngSeed;
meta.arCoeffs = coeffs;
meta.sigma2 = cfg.sigma2;
meta.length = N;
meta.stabilityGuard = guardInfo;

if isfield(cfg, 'validateStats') && cfg.validateStats
    stats = struct();
    stats.mean = mean(u);
    stats.var = mean(abs(u - stats.mean).^2);
    stats.pseudoCov = mean(u.^2) - stats.mean.^2;
    stats.kurtosis = kurtosis(u);
    stats.autocorrLag1 = mean(u(2:end) .* conj(u(1:end-1)));
    meta.stats = stats;
end

end

function val = get_opt(cfg, field, default)
if isfield(cfg, field)
    val = cfg.(field);
else
    val = default;
end
end
