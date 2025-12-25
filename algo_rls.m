function result = algo_rls(X, D, cfg, common)
%ALGO_RLS  Recursive least-squares adaptive filter.
%
%   RESULT = ALGO_RLS(X, D, CFG, COMMON) runs the RLS recursion with
%   forgetting factor lambda and initialization delta.  Optional cfg.beta
%   placeholder reserved for custom forgetting schedules.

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

lambda = get_opt(cfg, 'lambda', 0.995);
delta = get_opt(cfg, 'delta', 1);
maxIter = get_opt(common, 'maxIter', T);
maxIter = min(maxIter, T);

P = (1 / delta) * eye(L);
w = zeros(L, 1);
w_hist = zeros(L, maxIter);
err = zeros(1, maxIter);

for n = 1:maxIter
    x = X(:, n);
    d_n = D(n);
    % Skip non-finite samples
    if ~all(isfinite(x)) || ~isfinite(d_n)
        w_hist(:, n) = w;
        err(n) = NaN;
        continue;
    end
    pi_vec = P * x;
    denom = lambda + x' * pi_vec;
    if abs(denom) < eps
        denom = denom + eps;
    end
    k = pi_vec / denom;
    e = d_n - w' * x;
    w_new = w + k * conj(e);
    P_new = (P - k * x' * P) / lambda;
    % Divergence protection
    if any(~isfinite(w_new)) || any(~isfinite(P_new(:)))
        warning('algo_rls:Divergence', 'RLS diverged at iteration %d; halting.', n);
        w_hist = w_hist(:, 1:n-1);
        err = err(1:n-1);
        break;
    end
    w = w_new;
    P = P_new;
    w_hist(:, n) = w;
    err(n) = e;
end

result = struct();
result.w_final = w;
result.w_hist = w_hist;
result.err = err;
result.metrics = struct( ...
    'mse', mean(abs(err(isfinite(err))).^2, 'omitnan'));
result.meta = struct( ...
    'iterations', maxIter, ...
    'lambda', lambda, ...
    'delta', delta, ...
    'mode', get_opt(common, 'mode', 'unspecified'));

end

function val = get_opt(s, field, default)
if isfield(s, field)
    val = s.(field);
else
    val = default;
end
end
