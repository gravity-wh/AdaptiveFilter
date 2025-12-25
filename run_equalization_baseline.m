function summary = run_equalization_baseline(preset, delay)
%RUN_EQUALIZATION_BASELINE  Execute adaptive-filter pipeline in equalization mode.
%
%   SUMMARY = RUN_EQUALIZATION_BASELINE() runs the baseline experiment with
%   cfg.dataset.mode = 'equalization'. The equalizer attempts to recover
%   the transmitted signal u_{n-D} from the received signal y_n.
%
%   SUMMARY = RUN_EQUALIZATION_BASELINE(PRESET) uses the specified preset.
%
%   SUMMARY = RUN_EQUALIZATION_BASELINE(PRESET, DELAY) overrides the
%   equalizer delay D with the specified value.
%
%   The equalization task formulates:
%       - Input X: sliding windows of received signal y
%       - Desired D: delayed transmitted signal u_{n-D}
%       - Goal: find w such that w'*x_n ≈ u_{n-D}
%
%   Example:
%       summary = run_equalization_baseline('baseline', 3);
%       disp(summary.report.metrics);
%
%   See also RUN_DESIGN_BASELINE, BUILD_DATASETS.

arguments
    preset (1,:) char = 'baseline'
    delay (1,1) double {mustBePositive, mustBeInteger} = 2
end

% Load and configure for equalization
cfg = load_default_cfg(preset);
cfg.dataset.mode = 'equalization';
cfg.dataset.delay = delay;
cfg.evaluation.mode = 'equalization';
cfg.evaluation.reportTag = sprintf('equalization_D%d', delay);

% Update log file for equalization runs
if isfield(cfg, 'logging')
    cfg.logging.logFile = fullfile(cfg.meta.logDir, ...
        sprintf('run_equalization_D%d.json', delay));
end

fprintf('[Equalization Mode] Delay D = %d\n', delay);

% Generate signals
set_rng(cfg.tx.rngSeed);
[u, txMeta] = gen_tx_signal(cfg.tx);
fprintf('  Generated TX signal: length=%d, max|u|=%.4f\n', numel(u), max(abs(u)));

% Apply channel
set_rng(cfg.channel.rngSeed);
[x_ch, chState] = apply_channel(u, cfg.channel, txMeta);
fprintf('  Applied channel: max|x_ch|=%.4f\n', max(abs(x_ch)));

% Add noise
set_rng(cfg.noise.rngSeed);
[y, ~, noiseMeta] = add_cscg_noise(x_ch, cfg.noise);
fprintf('  Added noise: SNR=%.1f dB, max|y|=%.4f\n', cfg.noise.snr_dB, max(abs(y)));

% Build datasets for equalization
data = build_datasets(y, u, cfg.dataset);
trainX = data.train.X;
trainD = data.train.D;
fprintf('  Built dataset: train samples=%d, window L=%d\n', size(trainX, 2), size(trainX, 1));

% Verify D values are valid
if any(~isfinite(trainD(:)))
    warning('run_equalization_baseline:InvalidD', ...
        'Desired signal contains non-finite values. Check delay setting.');
end

% Configure algorithms
algoCfg = cfg.algorithms;
algoCfg.common = merge_structs(algoCfg.common, struct( ...
    'maxIter', size(trainX, 2), ...
    'mode', 'equalization'));

% Run all algorithms
algoList = {'mmse','sd','lms','rls'};
runs = struct([]);
for k = 1:numel(algoList)
    name = algoList{k};
    res = run_adaptive(name, trainX, trainD, algoCfg);
    runs(k).name = name;
    runs(k).data = res;
    
    % Print quick metric
    mse = mean(abs(res.err).^2, 'omitnan');
    fprintf('  %s: MSE = %.4e\n', upper(name), mse);
end

% For equalization, we don't have a simple "true" weight vector
% Instead, we evaluate based on output quality
truth = struct();
truth.description = 'Equalization mode: no explicit w_true available';

% Enable coefficient error tracking if channel IR is available
L = size(trainX, 1);
if isfield(chState, 'impulseResponse') && numel(chState.impulseResponse) >= L
    % For zero-forcing equalizer, ideal weights relate to channel inverse
    % This is an approximation for reference
    truth.channelIR = chState.impulseResponse(1:L).';
end

% Logging options
logOptions = struct();
if isfield(cfg, 'logging')
    logOptions.enable = cfg.logging.enable;
    logOptions.logFile = cfg.logging.logFile;
else
    logOptions.enable = false;
end

% Evaluate and generate figures
evalCfg = cfg.evaluation;
evalCfg.includeCoefficientError = false; % No w_true for equalization
report = evaluate_system(runs, evalCfg, truth, logOptions);

% Assemble summary
summary = struct();
summary.cfg = cfg;
summary.txMeta = txMeta;
summary.channelState = chState;
summary.noiseMeta = noiseMeta;
summary.dataset = data;
summary.algoRuns = runs;
summary.report = report;
summary.timestamp = report.timestamp;

% Display summary
fprintf('\n[Equalization Results]\n');
for k = 1:numel(report.metrics)
    m = report.metrics(k);
    fprintf('  %s: MSE=%.4e, Steady-State=%.4e\n', ...
        upper(m.algo), m.mse, m.steadyStateMSE);
end

if nargout == 0
    assignin('base', 'equalization_summary', summary);
end

end

function merged = merge_structs(a, b)
merged = a;
fields = fieldnames(b);
for k = 1:numel(fields)
    merged.(fields{k}) = b.(fields{k});
end
end
