function summary = run_design_baseline(preset)
%RUN_DESIGN_BASELINE  Execute the end-to-end adaptive-filter pipeline once.
%
%   SUMMARY = RUN_DESIGN_BASELINE(PRESET) loads the configuration preset
%   (default 'baseline'), generates signals, runs the four adaptive
%   algorithms on the training dataset, and calls EVALUATE_SYSTEM to
%   produce figures/logs for reporting.  The returned SUMMARY struct
%   contains cfg, datasets, algorithm outputs, and evaluation metadata.

arguments
    preset (1,:) char = 'baseline'
end

cfg = load_default_cfg(preset);
if ~isfield(cfg.evaluation, 'mode')
    cfg.evaluation.mode = cfg.dataset.mode;
end

[u, txMeta] = gen_tx_signal(cfg.tx);
[x_ch, chState] = apply_channel(u, cfg.channel, txMeta);
[y, ~, noiseMeta] = add_cscg_noise(x_ch, cfg.noise);

data = build_datasets(y, u, cfg.dataset);
trainX = data.train.X;
trainD = data.train.D;

algoCfg = cfg.algorithms;
algoCfg.common = merge_structs(algoCfg.common, struct( ...
    'maxIter', size(trainX, 2), ...
    'mode', cfg.dataset.mode));

algoList = {'mmse','sd','lms','rls'};
runs = struct([]);
for k = 1:numel(algoList)
    name = algoList{k};
    res = run_adaptive(name, trainX, trainD, algoCfg);
    runs(k).name = name; %#ok<AGROW>
    runs(k).data = res;
end

truth = struct();
L = size(trainX, 1);
if isfield(chState, 'impulseResponse') && numel(chState.impulseResponse) >= L
    truth.w_true = chState.impulseResponse(1:L).';
end
truth.description = 'Channel impulse response truncated to dataset length';

logOptions = struct();
if isfield(cfg, 'logging')
    logOptions.enable = cfg.logging.enable;
    logOptions.logFile = cfg.logging.logFile;
else
    logOptions.enable = false;
end

report = evaluate_system(runs, cfg.evaluation, truth, logOptions);

summary = struct();
summary.cfg = cfg;
summary.txMeta = txMeta;
summary.channelState = chState;
summary.noiseMeta = noiseMeta;
summary.dataset = data;
summary.algoRuns = runs;
summary.report = report;
summary.timestamp = report.timestamp;

% Auto-log experiment using log_experiment helper
if logOptions.enable
    try
        logPath = log_experiment(summary, ...
            'logDir', fileparts(logOptions.logFile), ...
            'prefix', cfg.meta.tag, ...
            'append', true, ...
            'verbose', true);
        summary.logPath = logPath;
    catch ME
        warning('run_design_baseline:LogFailed', 'log_experiment failed: %s', ME.message);
    end
end

if nargout == 0
    assignin('base', 'design_summary', summary);
end

end

function merged = merge_structs(a, b)
merged = a;
fields = fieldnames(b);
for k = 1:numel(fields)
    merged.(fields{k}) = b.(fields{k});
end
end
