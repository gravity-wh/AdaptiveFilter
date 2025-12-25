function results = run_parameter_scan(scanType, scanValues, varargin)
%RUN_PARAMETER_SCAN  Batch experiments sweeping a single parameter.
%
%   RESULTS = RUN_PARAMETER_SCAN(SCANTYPE, SCANVALUES) runs the baseline
%   experiment multiple times, varying the parameter specified by SCANTYPE.
%
%   Supported SCANTYPE values:
%       'filterOrder'   - Sweep dataset.windowLength (filter order L)
%       'noiseVariance' - Sweep noise.sigma2
%       'snr'           - Sweep noise.snr_dB
%       'stepSize'      - Sweep LMS step size
%       'forgetting'    - Sweep RLS forgetting factor lambda
%       'delay'         - Sweep equalizer delay D
%
%   RESULTS = RUN_PARAMETER_SCAN(..., 'Name', Value) optional parameters:
%       'preset'      - Base preset name (default: 'baseline')
%       'saveFigures' - Save individual run figures (default: false)
%       'verbose'     - Print progress (default: true)
%       'parallel'    - Use parallel pool if available (default: false)
%       'outputDir'   - Directory for scan results (default: 'scans')
%
%   Returns RESULTS struct array with fields:
%       paramValue  - The parameter value for this run
%       metrics     - Algorithm metrics (MSE, settling, etc.)
%       summary     - Full run summary (optional)
%
%   Example:
%       % Sweep filter order from 4 to 16
%       results = run_parameter_scan('filterOrder', 4:2:16);
%       plot_scan_results(results, 'filterOrder');
%
%       % Sweep SNR from 0 to 30 dB
%       results = run_parameter_scan('snr', 0:5:30, 'verbose', true);
%
%   See also RUN_DESIGN_BASELINE, PLOT_SCAN_RESULTS.

arguments
    scanType (1,:) char {mustBeMember(scanType, {'filterOrder','noiseVariance','snr','stepSize','forgetting','delay'})}
    scanValues (1,:) double
end
arguments (Repeating)
    varargin
end

% Parse options
p = inputParser;
p.addParameter('preset', 'baseline', @ischar);
p.addParameter('saveFigures', false, @islogical);
p.addParameter('verbose', true, @islogical);
p.addParameter('parallel', false, @islogical);
p.addParameter('outputDir', fullfile(pwd, 'scans'), @ischar);
p.addParameter('keepSummary', false, @islogical);
p.parse(varargin{:});
opts = p.Results;

% Ensure output directory exists
if ~exist(opts.outputDir, 'dir')
    mkdir(opts.outputDir);
end

nRuns = numel(scanValues);
results = struct([]);

if opts.verbose
    fprintf('[Parameter Scan] Type: %s, Values: %d points\n', scanType, nRuns);
    fprintf('  Range: [%.4g, %.4g]\n', min(scanValues), max(scanValues));
end

for idx = 1:nRuns
    val = scanValues(idx);
    
    if opts.verbose
        fprintf('  [%d/%d] %s = %.4g ... ', idx, nRuns, scanType, val);
    end
    
    try
        % Load base config and modify
        cfg = load_default_cfg(opts.preset);
        cfg = apply_scan_param(cfg, scanType, val);
        
        % Suppress individual figures during scan
        if ~opts.saveFigures
            cfg.evaluation.saveFigures = false;
        else
            cfg.evaluation.reportTag = sprintf('%s_%.4g', scanType, val);
        end
        
        % Run experiment
        summary = run_single_experiment(cfg);
        
        % Extract metrics
        results(idx).paramValue = val;
        results(idx).paramType = scanType;
        results(idx).metrics = extract_metrics(summary);
        
        if opts.keepSummary
            results(idx).summary = summary;
        end
        
        if opts.verbose
            mse = results(idx).metrics.mmse_mse;
            fprintf('MSE(MMSE)=%.4e\n', mse);
        end
        
    catch ME
        warning('run_parameter_scan:RunFailed', ...
            'Run %d (%s=%.4g) failed: %s', idx, scanType, val, ME.message);
        results(idx).paramValue = val;
        results(idx).paramType = scanType;
        results(idx).metrics = struct('error', ME.message);
    end
end

% Save scan results
scanFile = fullfile(opts.outputDir, sprintf('scan_%s_%s.mat', scanType, ...
    datestr(now, 'yyyymmdd_HHMMSS')));
save(scanFile, 'results', 'scanType', 'scanValues', 'opts');

if opts.verbose
    fprintf('[Parameter Scan] Complete. Results saved to: %s\n', scanFile);
end

end

function cfg = apply_scan_param(cfg, scanType, val)
%APPLY_SCAN_PARAM  Modify config based on scan type and value.

switch scanType
    case 'filterOrder'
        cfg.dataset.windowLength = round(val);
        
    case 'noiseVariance'
        cfg.noise.sigma2 = val;
        % Update SNR accordingly (approximate)
        if val > 0
            cfg.noise.snr_dB = 10 * log10(1 / val);
        else
            cfg.noise.snr_dB = inf;
        end
        
    case 'snr'
        cfg.noise.snr_dB = val;
        cfg.noise.sigma2 = 10^(-val/10);
        
    case 'stepSize'
        cfg.algorithms.lms.stepSize = val;
        cfg.algorithms.lms.stepCap = val * 2;
        
    case 'forgetting'
        cfg.algorithms.rls.lambda = val;
        
    case 'delay'
        cfg.dataset.delay = round(val);
        
    otherwise
        error('apply_scan_param:Unknown', 'Unknown scan type: %s', scanType);
end
end

function summary = run_single_experiment(cfg)
%RUN_SINGLE_EXPERIMENT  Execute pipeline with custom config.

% Generate signals
[u, txMeta] = gen_tx_signal(cfg.tx);
[x_ch, chState] = apply_channel(u, cfg.channel, txMeta);
[y, ~, noiseMeta] = add_cscg_noise(x_ch, cfg.noise);

% Build datasets
data = build_datasets(y, u, cfg.dataset);
trainX = data.train.X;
trainD = data.train.D;

% Configure algorithms
algoCfg = cfg.algorithms;
algoCfg.common.maxIter = size(trainX, 2);
algoCfg.common.mode = cfg.dataset.mode;

% Run all algorithms
algoList = {'mmse','sd','lms','rls'};
runs = struct([]);
for k = 1:numel(algoList)
    name = algoList{k};
    res = run_adaptive(name, trainX, trainD, algoCfg);
    runs(k).name = name;
    runs(k).data = res;
end

% Build truth for coefficient error
truth = struct();
L = size(trainX, 1);
if isfield(chState, 'impulseResponse') && numel(chState.impulseResponse) >= L
    truth.w_true = chState.impulseResponse(1:L).';
end

% Evaluate
logOpts = struct('enable', false);
report = evaluate_system(runs, cfg.evaluation, truth, logOpts);

% Assemble summary
summary = struct();
summary.cfg = cfg;
summary.txMeta = txMeta;
summary.channelState = chState;
summary.noiseMeta = noiseMeta;
summary.dataset = data;
summary.algoRuns = runs;
summary.report = report;
end

function m = extract_metrics(summary)
%EXTRACT_METRICS  Pull key metrics from summary for scan analysis.

m = struct();
if ~isfield(summary, 'report') || ~isfield(summary.report, 'metrics')
    return;
end

metrics = summary.report.metrics;
for k = 1:numel(metrics)
    algoRaw = metrics(k).algo;
    if isstring(algoRaw)
        algoRaw = char(algoRaw);
    end
    algo = matlab.lang.makeValidName(algoRaw);
    m.([algo '_mse']) = metrics(k).mse;
    m.([algo '_ss']) = metrics(k).steadyStateMSE;
    m.([algo '_settling']) = metrics(k).settlingIndex;
end
end
