function result = algo_mmse(X, D, cfg, common)
%ALGO_MMSE  Closed-form Wiener (MMSE) solution with regularization.
%
%   RESULT = ALGO_MMSE(X, D, CFG, COMMON) solves Rw = p where
%   R = XX^H/T and p = X D^H / T.  CFG.regularization adds λI for
%   conditioning; CFG.solver selects the linear solver ('backslash' or
%   'pinv').  COMMON is unused but kept for signature symmetry.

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

lambda = get_opt(cfg, 'regularization', 0);
solver = lower(get_opt(cfg, 'solver', 'backslash'));
commonMode = get_opt(common, 'mode', 'unspecified');

% Handle non-finite data gracefully
finMask = all(isfinite(X), 1) & isfinite(D);
if ~any(finMask)
    warning('algo_mmse:AllNonFinite', 'All data non-finite; returning zero weights.');
    w = zeros(L, 1);
    err = D;  % error equals desired (since estimate is zero)
    result = struct();
    result.w_final = w;
    result.w_hist = repmat(w, 1, T);
    result.err = err;
    result.metrics = struct('mse', NaN, 'conditionNumber', NaN);
    result.meta = struct('iterations', 0, 'solver', solver, ...
        'regularization', lambda, 'mode', commonMode, 'warning', 'AllNonFinite');
    return;
end
Xclean = X(:, finMask);
Dclean = D(finMask);
Tclean = size(Xclean, 2);

R = (Xclean * Xclean') / Tclean + lambda * eye(L);
p = (Xclean * Dclean') / Tclean;

% Check condition number before solving
condNum = cond(R);
if ~isfinite(condNum) || condNum > 1e12
    warning('algo_mmse:IllConditioned', 'R is ill-conditioned (cond=%.2e); increasing regularization.', condNum);
    R = R + 1e-3 * eye(L);
    condNum = cond(R);
end

switch solver
    case 'pinv'
        w = pinv(R) * p;
    otherwise
        w = R \ p;
end

% Fallback if solution is non-finite
if any(~isfinite(w))
    warning('algo_mmse:NonFiniteSolution', 'Solution contains NaN/Inf; using pinv fallback.');
    w = pinv(R) * p;
end

est = (w' * X);
err = D - est;

result = struct();
result.w_final = w;
result.w_hist = repmat(w, 1, T);
result.err = err;
result.metrics = struct( ...
    'mse', mean(abs(err(isfinite(err))).^2, 'omitnan'), ...
    'conditionNumber', condNum);
result.meta = struct('iterations', 1, 'solver', solver, ...
    'regularization', lambda, 'mode', commonMode);

end

function val = get_opt(s, field, default)
if isfield(s, field)
    val = s.(field);
else
    val = default;
end
end
