function result = run_adaptive(algo_name, X, D, cfg)
%RUN_ADAPTIVE  Dispatch adaptive filtering algorithms with shared metadata.
%
%   RESULT = RUN_ADAPTIVE(ALGO_NAME, X, D, CFG) routes the dataset (X, D)
%   through the algorithm specified by ALGO_NAME ∈ {"mmse","sd","lms","rls"}.
%   X must be L×T (column-wise latest-sample convention) and D is 1×T.  CFG
%   is expected to contain a `common` field plus per-algorithm sub-structs
%   (e.g., `cfg.mmse`).  The returned RESULT struct consolidates `w_hist`,
%   `w_final`, `err`, `metrics`, and `meta` details suitable for logging and
%   inclusion in the experiment report.
%
%   See also ALGO_MMSE, ALGO_SD, ALGO_LMS, ALGO_RLS.

arguments
    algo_name (1,:) char {mustBeMember(algo_name, {'mmse','sd','lms','rls'})}
    X double
    D double
    cfg struct
end

if size(X, 2) ~= numel(D)
    error('run_adaptive:DimMismatch', 'Number of columns in X must match length of D.');
end

algo = lower(string(algo_name));
common = struct();
if isfield(cfg, 'common')
    common = cfg.common;
end
if ~isfield(cfg, algo)
    error('run_adaptive:MissingConfig', 'cfg.%s is required.', algo);
end
algoCfg = cfg.(algo);

startTic = tic;
switch algo
    case "mmse"
        detail = algo_mmse(X, D, algoCfg, common);
    case "sd"
        detail = algo_sd(X, D, algoCfg, common);
    case "lms"
        detail = algo_lms(X, D, algoCfg, common);
    case "rls"
        detail = algo_rls(X, D, algoCfg, common);
end

detail.meta.algorithm = algo;
detail.meta.runTime = toc(startTic);
detail.meta.numSamples = size(X, 2);

result = detail;

end
