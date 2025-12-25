function report = evaluate_system(runs, cfg, truth, logOptions)
%EVALUATE_SYSTEM  Aggregate algorithm results, plots, and metrics.
%
%   REPORT = EVALUATE_SYSTEM(RUNS, CFG, TRUTH, LOGOPTIONS) consumes a
%   struct array RUNS where each element has fields `name` (string) and
%   `data` (output from RUN_ADAPTIVE).  CFG controls plotting/logging via
%   fields:
%       saveFigures (logical, default true)
%       figDir      (string)
%       reportTag   (string)
%       includeCoefficientError (logical)
%       smoothingWindow (int, optional)
%       settlingThreshold (scalar, optional)
%
%   TRUTH can provide `w_true` for coefficient error evaluation.  Optional
%   LOGOPTIONS struct with fields `enable` and `logFile` triggers JSON
%   serialization of metrics for reproducibility.

arguments
    runs (1,:) struct
    cfg struct
    truth struct = struct()
    logOptions struct = struct()
end

if ~isfield(cfg, 'figDir')
    cfg.figDir = fullfile(pwd, 'figures');
end
if ~exist(cfg.figDir, 'dir')
    mkdir(cfg.figDir);
end

saveFigures = get_opt(cfg, 'saveFigures', true);
includeCoeff = get_opt(cfg, 'includeCoefficientError', false);
window = get_opt(cfg, 'smoothingWindow', []);
settlingThr = get_opt(cfg, 'settlingThreshold', 1.1);
reportTag = get_opt(cfg, 'reportTag', 'baseline');

metricRows = [];
learningCurves = {};
learningLabels = {};
coeffCurves = {};
coeffLabels = {};
figurePaths = struct();

for idx = 1:numel(runs)
    entry = runs(idx);
    algoName = string(entry.name);
    data = entry.data;
    err = data.err;
    mseCurve = abs(err).^2;
    if isempty(window)
        smoothCurve = movmean(mseCurve, max(1, floor(0.01 * numel(mseCurve))));
    else
        smoothCurve = movmean(mseCurve, window);
    end
    learningCurves{end+1} = smoothCurve; %#ok<AGROW>
    learningLabels{end+1} = algoName; %#ok<AGROW>

    tailLen = max(1, floor(0.1 * numel(mseCurve)));
    steadyState = mean(mseCurve(end - tailLen + 1:end));
    bestCurve = min(smoothCurve);
    thr = settlingThr * bestCurve;
    settlingIdx = find(smoothCurve <= thr, 1, 'first');
    if isempty(settlingIdx)
        settlingIdx = NaN;
    end

    if includeCoeff && isfield(truth, 'w_true') && ~isempty(data.w_hist)
        wTrue = truth.w_true(:);
        if size(data.w_hist, 1) >= numel(wTrue)
            diffVec = data.w_hist(1:numel(wTrue), :) - wTrue;
            coeffError = vecnorm(diffVec, 2, 1);
            coeffCurves{end+1} = coeffError; %#ok<AGROW>
            coeffLabels{end+1} = algoName; %#ok<AGROW>
        end
    end

    metricRows = [metricRows; struct( ...
        'algo', algoName, ...
        'mse', mean(mseCurve), ...
        'steadyStateMSE', steadyState, ...
        'settlingIndex', settlingIdx)]; %#ok<AGROW>
end

if saveFigures && ~isempty(learningCurves)
    figurePaths.learning = plot_learning_curves(learningCurves, learningLabels, cfg, ...
        get_opt(cfg, 'mode', 'estimation'), 'mse', reportTag);
end
if saveFigures && includeCoeff && ~isempty(coeffCurves)
    figurePaths.coeff = plot_coeff_error(coeffCurves, coeffLabels, cfg, ...
        get_opt(cfg, 'mode', 'estimation'), reportTag);
end

report = struct();
report.metrics = metricRows;
report.figures = figurePaths;
report.tag = reportTag;
report.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');

if isfield(logOptions, 'enable') && logOptions.enable
    logPayload = struct();
    logPayload.report = report;
    logPayload.runs = summarize_runs(runs);
    if ~isfield(logOptions, 'logFile')
        error('evaluate_system:MissingLogFile', 'logOptions.logFile is required when enable=true.');
    end
    logDir = fileparts(logOptions.logFile);
    if ~exist(logDir, 'dir') && ~isempty(logDir)
        mkdir(logDir);
    end
    fid = fopen(logOptions.logFile, 'w');
    if fid == -1
        warning('evaluate_system:LogWriteFailed', 'Could not open %s for writing.', logOptions.logFile);
    else
        fwrite(fid, jsonencode(logPayload), 'char');
        fclose(fid);
    end
end

end

function val = get_opt(s, field, default)
if isfield(s, field)
    val = s.(field);
else
    val = default;
end
end

function out = summarize_runs(runs)
out = struct([]);
for k = 1:numel(runs)
    data = runs(k).data;
    out(k).name = runs(k).name; %#ok<AGROW>
    if isfield(data, 'metrics')
        out(k).metrics = data.metrics;
    end
    if isfield(data, 'meta')
        out(k).meta = data.meta;
    end
end
end
