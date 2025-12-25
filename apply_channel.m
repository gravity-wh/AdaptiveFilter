function [y, state] = apply_channel(u, cfg, txMeta)
%APPLY_CHANNEL  Propagate signal through complex IIR with optional rotation.
%
%   [Y, STATE] = APPLY_CHANNEL(U, CFG, TXMETA) filters input sequence U
%   (row vector) through the channel described by CFG.  When
%   cfg.enableRotation is true, pole coefficients experience a slow phase
%   rotation defined by cfg.omega.  STATE aggregates diagnostics for later
%   analysis/reporting (e.g., impulse responses, instantaneous poles).
%
%   CFG fields:
%       numerator        : FIR numerator coefficients (row vector)
%       denominator      : IIR denominator, a(1) assumed 1
%       enableRotation   : logical toggle
%       omega            : per-coefficient rotation rates (rad/sample)
%       rngSeed (opt)    : reserved for stochastic fading extensions
%       fadingProfile    : string label stored in STATE
%
%   TXMETA is optional; when provided its content is forwarded into STATE
%   for traceability (e.g., linking back to transmitter seeds).
%
%   See also GEN_TX_SIGNAL, ADD_CSCG_NOISE.

arguments
    u (1,:) double
    cfg struct
    txMeta struct = struct()
end

b = cfg.numerator(:).';
a = cfg.denominator(:).';
if isempty(b)
    error('apply_channel:EmptyNumerator', 'cfg.numerator must be non-empty.');
end
if isempty(a)
    error('apply_channel:EmptyDenominator', 'cfg.denominator must be non-empty.');
end
if abs(a(1) - 1) > 1e-9
    b = b ./ a(1);
    a = a ./ a(1);
end

N = numel(u);
y = zeros(1, N);
orderA = numel(a) - 1;
orderB = numel(b) - 1;

denHist = zeros(N, orderA);

rotEnabled = isfield(cfg, 'enableRotation') && cfg.enableRotation;
omega = zeros(1, orderA);
if rotEnabled
    if ~isfield(cfg, 'omega') || numel(cfg.omega) < orderA
        error('apply_channel:OmegaMismatch', 'cfg.omega must match denominator order.');
    end
    omega = cfg.omega(1:orderA);
end

for n = 1:N
    if rotEnabled
        rotPhase = exp(1j * omega * (n - 1));
        a_dyn = [1, a(2:end) .* rotPhase];
        denHist(n, :) = a_dyn(2:end);
    else
        a_dyn = a;
    end
    acc = b(1) * u(n);
    for k = 1:orderB
        idx = n - k;
        if idx >= 1
            acc = acc + b(k + 1) * u(idx);
        end
    end
    for k = 1:orderA
        idx = n - k;
        if idx >= 1
            acc = acc - a_dyn(k + 1) * y(idx);
        end
    end
    y(n) = acc;
end

state = struct();
if rotEnabled
    state.mode = "time-varying";
else
    state.mode = "static";
end
state.fadingProfile = cfg.fadingProfile;
state.outputPower = mean(abs(y).^2);
if rotEnabled
    state.denHistory = denHist;
else
    impulse = filter(b, a, [1, zeros(1, min(256, N) - 1)]);
    state.impulseResponse = impulse;
end
if ~isempty(fieldnames(txMeta))
    state.tx = txMeta;
end

end
