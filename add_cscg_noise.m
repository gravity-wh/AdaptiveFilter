function [y, noise, meta] = add_cscg_noise(x, cfg, signalPower)
%ADD_CSCG_NOISE  Inject CSCG observation noise with reproducible seeds.
%
%   Y = ADD_CSCG_NOISE(X, CFG) adds complex Gaussian noise to signal X
%   using parameters from CFG (sigma2, snr_dB, rngSeed, mode).  Optional
%   outputs return the generated noise vector and metadata about the noise
%   process.  If CFG includes noise_free=true the function simply returns X
%   unchanged while still reporting the metadata fields.
%
%   [Y, NOISE, META] = ADD_CSCG_NOISE(X, CFG, SIGNALPOWER) allows
%   overriding the reference signal power used when converting SNR_dB into
%   a variance.  When SIGNALPOWER is omitted the mean squared magnitude of
%   X is used.
%
%   See also GEN_TX_SIGNAL, APPLY_CHANNEL.

arguments
    x (1,:) double
    cfg struct
    signalPower double = []
end

if isfield(cfg, 'rngSeed')
    set_rng(cfg.rngSeed);
end

if isempty(signalPower)
    signalPower = mean(abs(x).^2);
end

noiseFree = isfield(cfg, 'noise_free') && cfg.noise_free;

if isfield(cfg, 'sigma2') && ~isempty(cfg.sigma2)
    sigma2 = cfg.sigma2;
elseif isfield(cfg, 'snr_dB') && ~isempty(cfg.snr_dB)
    snrLinear = 10.^(cfg.snr_dB / 10);
    sigma2 = signalPower ./ snrLinear;
else
    error('add_cscg_noise:MissingVariance', ...
        'Provide either cfg.sigma2 or cfg.snr_dB.');
end

if noiseFree
    noise = zeros(size(x));
    sigma2Applied = 0;
else
    noise = sqrt(sigma2 / 2) .* (randn(size(x)) + 1j * randn(size(x)));
    sigma2Applied = sigma2;
end

y = x + noise;

meta = struct();
meta.sigma2Target = sigma2;
meta.sigma2Applied = sigma2Applied;
if isfield(cfg, 'snr_dB')
    meta.snr_dB = cfg.snr_dB;
else
    meta.snr_dB = 10 * log10(signalPower / max(sigma2Applied, eps));
end
meta.noiseFree = noiseFree;
if isfield(cfg, 'rngSeed')
    meta.rngSeed = cfg.rngSeed;
else
    meta.rngSeed = NaN;
end

end
