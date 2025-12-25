function result = algo_lms(X, D, cfg, common)
%ALGO_LMS  (N)LMS adaptive filter with safety clamps.
%
%   RESULT = ALGO_LMS(X, D, CFG, COMMON) runs a sample-by-sample LMS (or
%   NLMS when cfg.nlms=true).  Key parameters:
%       cfg.stepSize : base μ
%       cfg.stepCap  : hard upper bound on effective μ (optional)
%       cfg.nlms     : logical toggle for normalized LMS
%
%   COMMON.maxIter, if present, can truncate the number of processed
%   samples for quick experiments.

arguments
    X double
    D double
    cfg struct
    common struct = struct()
end

[L, T] = size(X);
if size(D, 1) ~= 1
    D = reshape(D, 1, []);
end

maxIter = get_opt(common, 'maxIter', T);
maxIter = min(maxIter, T);
mu = get_opt(cfg, 'stepSize', 0.01);
stepCap = get_opt(cfg, 'stepCap', inf);
useNLMS = isfield(cfg, 'nlms') && cfg.nlms;

w = zeros(L, 1);
w_hist = zeros(L, maxIter);
err = zeros(1, maxIter);
mu_trace = zeros(1, maxIter);

for n = 1:maxIter
    x = X(:, n);
    d_n = D(n);
    % Skip non-finite samples
    if ~all(isfinite(x)) || ~isfinite(d_n)
        w_hist(:, n) = w;
        err(n) = NaN;
        mu_trace(n) = 0;
        continue;
    end
    y_hat = w' * x;
    e = d_n - y_hat;
    if useNLMS
        power = (x' * x) + eps;
        mu_eff = min(mu / power, stepCap);
    else
        mu_eff = min(mu, stepCap);
    end
    w_new = w + mu_eff * conj(e) * x;
    % Divergence protection
    if any(~isfinite(w_new))
        warning('algo_lms:Divergence', 'LMS diverged at iteration %d; halting.', n);
        w_hist = w_hist(:, 1:n-1);
        err = err(1:n-1);
        mu_trace = mu_trace(1:n-1);
        break;
    end
    w = w_new;
    w_hist(:, n) = w;
    err(n) = e;
    mu_trace(n) = mu_eff;
end

result = struct();
result.w_final = w;
result.w_hist = w_hist;
result.err = err;
result.metrics = struct( ...
    'mse', mean(abs(err(isfinite(err))).^2, 'omitnan'), ...
    'muTrace', mu_trace);
result.meta = struct( ...
    'iterations', maxIter, ...
    'mode', get_opt(common, 'mode', 'unspecified'), ...
    'nlms', useNLMS);

end

function val = get_opt(s, field, default)
if isfield(s, field)
    val = s.(field);
else
    val = default;
end
end
