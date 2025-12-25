function logPath = log_experiment(summary, varargin)
%LOG_EXPERIMENT  Serialize experiment summary to JSON for reproducibility.
%
%   LOGPATH = LOG_EXPERIMENT(SUMMARY) writes the experiment summary to a
%   timestamped JSON file in the default logs directory. Returns the full
%   path of the created log file.
%
%   LOGPATH = LOG_EXPERIMENT(SUMMARY, 'Name', Value, ...) accepts optional
%   parameters:
%       'logDir'      - Directory for log files (default: 'logs')
%       'prefix'      - Filename prefix (default: 'experiment')
%       'append'      - Append timestamp to filename (default: true)
%       'verbose'     - Print confirmation message (default: true)
%       'includeData' - Include full dataset in log (default: false)
%       'compact'     - Use compact JSON format (default: false)
%
%   The log file contains:
%       - Experiment configuration (cfg)
%       - Algorithm metrics (MSE, settling time, etc.)
%       - Signal chain metadata
%       - Timestamp and reproducibility seeds
%
%   Example:
%       summary = run_design_baseline('baseline');
%       logPath = log_experiment(summary, 'prefix', 'baseline_run');
%
%   See also RUN_DESIGN_BASELINE, EVALUATE_SYSTEM.

arguments
    summary struct
end
arguments (Repeating)
    varargin
end

% Parse optional arguments
p = inputParser;
p.addParameter('logDir', fullfile(pwd, 'logs'), @ischar);
p.addParameter('prefix', 'experiment', @ischar);
p.addParameter('append', true, @islogical);
p.addParameter('verbose', true, @islogical);
p.addParameter('includeData', false, @islogical);
p.addParameter('compact', false, @islogical);
p.parse(varargin{:});
opts = p.Results;

% Ensure log directory exists
if ~exist(opts.logDir, 'dir')
    mkdir(opts.logDir);
end

% Build filename
if opts.append
    ts = datestr(now, 'yyyymmdd_HHMMSS');
    filename = sprintf('%s_%s.json', opts.prefix, ts);
else
    filename = sprintf('%s.json', opts.prefix);
end
logPath = fullfile(opts.logDir, filename);

% Build log payload
payload = struct();

% Metadata
payload.meta = struct();
payload.meta.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
payload.meta.matlabVersion = version;
payload.meta.hostname = getenv('COMPUTERNAME');
if isempty(payload.meta.hostname)
    payload.meta.hostname = getenv('HOSTNAME');
end

% Configuration snapshot
if isfield(summary, 'cfg')
    payload.config = sanitize_for_json(summary.cfg);
end

% Reproducibility seeds
payload.seeds = struct();
if isfield(summary, 'cfg')
    cfg = summary.cfg;
    if isfield(cfg, 'tx') && isfield(cfg.tx, 'rngSeed')
        payload.seeds.tx = cfg.tx.rngSeed;
    end
    if isfield(cfg, 'channel') && isfield(cfg.channel, 'rngSeed')
        payload.seeds.channel = cfg.channel.rngSeed;
    end
    if isfield(cfg, 'noise') && isfield(cfg.noise, 'rngSeed')
        payload.seeds.noise = cfg.noise.rngSeed;
    end
end

% Signal chain metadata
if isfield(summary, 'txMeta')
    payload.txMeta = sanitize_for_json(summary.txMeta);
end
if isfield(summary, 'channelState')
    cs = summary.channelState;
    payload.channelMeta = struct();
    if isfield(cs, 'poles')
        payload.channelMeta.maxPoleRadius = max(abs(cs.poles));
    end
    if isfield(cs, 'impulseResponse')
        payload.channelMeta.irLength = numel(cs.impulseResponse);
    end
end
if isfield(summary, 'noiseMeta')
    payload.noiseMeta = sanitize_for_json(summary.noiseMeta);
end

% Dataset statistics (compact)
if isfield(summary, 'dataset')
    ds = summary.dataset;
    payload.dataset = struct();
    if isfield(ds, 'train')
        payload.dataset.trainSamples = size(ds.train.X, 2);
    end
    if isfield(ds, 'test')
        payload.dataset.testSamples = size(ds.test.X, 2);
    end
    if isfield(ds, 'all')
        payload.dataset.totalSamples = size(ds.all.X, 2);
        payload.dataset.windowLength = size(ds.all.X, 1);
    end
    
    % Optionally include full data
    if opts.includeData
        payload.datasetFull = sanitize_for_json(ds);
    end
end

% Algorithm results
if isfield(summary, 'report') && isfield(summary.report, 'metrics')
    metrics = summary.report.metrics;
    payload.algorithms = struct();
    for k = 1:numel(metrics)
        m = metrics(k);
        algoName = matlab.lang.makeValidName(m.algo);
        payload.algorithms.(algoName) = struct( ...
            'mse', m.mse, ...
            'steadyStateMSE', m.steadyStateMSE, ...
            'settlingIndex', m.settlingIndex);
    end
end

% Figure paths
if isfield(summary, 'report') && isfield(summary.report, 'figures')
    payload.figures = summary.report.figures;
end

% Write JSON
try
    jsonStr = jsonencode(payload, 'PrettyPrint', ~opts.compact);
    fid = fopen(logPath, 'w', 'n', 'UTF-8');
    if fid == -1
        error('log_experiment:FileOpenFailed', 'Cannot open %s for writing.', logPath);
    end
    fwrite(fid, jsonStr, 'char');
    fclose(fid);
    
    if opts.verbose
        fprintf('[log_experiment] Saved: %s\n', logPath);
    end
catch ME
    warning('log_experiment:WriteFailed', 'Failed to write log: %s', ME.message);
    logPath = '';
end

end

function out = sanitize_for_json(s)
%SANITIZE_FOR_JSON  Convert struct fields to JSON-compatible types.
%   Handles complex numbers, function handles, and nested structs.

if isstruct(s)
    out = struct();
    fields = fieldnames(s);
    for k = 1:numel(fields)
        fn = fields{k};
        out.(fn) = sanitize_for_json(s.(fn));
    end
elseif iscell(s)
    out = cell(size(s));
    for k = 1:numel(s)
        out{k} = sanitize_for_json(s{k});
    end
elseif isnumeric(s)
    if ~isreal(s)
        % Convert complex to struct with real/imag
        out = struct('real', real(s), 'imag', imag(s), '_complex', true);
    elseif any(isinf(s(:))) || any(isnan(s(:)))
        % Handle Inf/NaN as strings for JSON compatibility
        out = arrayfun(@num2jsonval, s, 'UniformOutput', false);
        if numel(out) == 1
            out = out{1};
        end
    else
        out = s;
    end
elseif islogical(s)
    out = s;
elseif ischar(s) || isstring(s)
    out = char(s);
elseif isa(s, 'function_handle')
    out = func2str(s);
elseif isdatetime(s)
    out = char(s);
else
    out = class(s); % fallback: store type name
end
end

function val = num2jsonval(x)
if isnan(x)
    val = 'NaN';
elseif isinf(x) && x > 0
    val = 'Inf';
elseif isinf(x) && x < 0
    val = '-Inf';
else
    val = x;
end
end
