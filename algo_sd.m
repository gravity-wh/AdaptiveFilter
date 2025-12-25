function result = algo_sd(X, D, cfg, common)
%ALGO_SD  Steepest-descent solver with adaptive step-size control.
%
%   RESULT = ALGO_SD(X, D, CFG, COMMON) iteratively minimizes the batch
%   cost function J = E{|d - w^H x|^2} using estimated statistics R and p.
%   Key parameters:
%       cfg.maxIter / common.maxIter : iteration budget
%       cfg.muScale                  : scaling of theoretical μ_max
%       cfg.tol                      : gradient norm tolerance
%
%   Outputs include weight history, error sequence (based on final w), and
%   metadata capturing the realized step-size.

arguments
    X double
    D double
    cfg struct
    common struct = struct()
end

[L, ~] = size(X);
if size(D, 1) ~= 1
    D = reshape(D, 1, []);
end

maxIter = get_priority_field(cfg, common, 'maxIter', 1000);
muScale = get_opt(cfg, 'muScale', 0.9);
tol = get_opt(cfg, 'tol', 1e-6);

% Filter out non-finite samples for R/p estimation
finMask = all(isfinite(X), 1) & isfinite(D);
if ~any(finMask)
    warning('algo_sd:AllNonFinite', 'All data non-finite; returning zero weights.');
    w = zeros(L, 1);
    result = struct();
    result.w_final = w;
    result.w_hist = w;
    result.err = D;
    result.metrics = struct('mse', NaN, 'gradNorm', NaN);
    result.meta = struct('iterations', 0, 'mu', NaN, 'lambdaMax', NaN, ...
        'mode', get_opt(common, 'mode', 'unspecified'));
    return;
end
Xclean = X(:, finMask);
Dclean = D(finMask);
Tclean = size(Xclean, 2);

R = (Xclean * Xclean') / Tclean;
p = (Xclean * Dclean') / Tclean;

% Estimate largest eigenvalue for μ_max.
try
    lambdaMax = max(real(eig((R + R') / 2)));
catch
    lambdaMax = norm(R, 2);
end
if lambdaMax == 0
    lambdaMax = 1;
end
mu = muScale / lambdaMax;

w = zeros(L, 1);
w_hist = zeros(L, maxIter);
gradNorm = zeros(1, maxIter);

for k = 1:maxIter
    grad = R * w - p;
    gradNorm(k) = norm(grad);
    if gradNorm(k) < tol
        w_hist(:, k) = w;
        w_hist = w_hist(:, 1:k);
        break;
    end
    w = w - mu * grad;
    w_hist(:, k) = w;
end
iterations = find(any(w_hist, 1), 1, 'last');
if isempty(iterations)
    iterations = 0;
end
w_hist = w_hist(:, 1:iterations);

est = w' * X;
err = D - est;

result = struct();
result.w_final = w;
result.w_hist = w_hist;
result.err = err;
gradTrace = gradNorm(1:max(iterations, 1));
result.metrics = struct( ...
    'mse', mean(abs(err(isfinite(err))).^2, 'omitnan'), ...
    'gradNorm', gradTrace);
result.meta = struct( ...
    'iterations', iterations, ...
    'mu', mu, ...
    'lambdaMax', lambdaMax, ...
    'mode', get_opt(common, 'mode', 'unspecified'));

end

function val = get_opt(s, field, default)
if isfield(s, field)
    val = s.(field);
else
    val = default;
end
end

function val = get_priority_field(primary, fallback, field, default)
if isfield(primary, field)
    val = primary.(field);
elseif isfield(fallback, field)
    val = fallback.(field);
else
    val = default;
end
end
