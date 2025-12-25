function figPath = plot_scan_results(results, scanType, varargin)
%PLOT_SCAN_RESULTS  Visualize parameter scan metrics.
%
%   FIGPATH = PLOT_SCAN_RESULTS(RESULTS, SCANTYPE) creates a figure showing
%   how algorithm performance varies with the scanned parameter.
%
%   RESULTS is the struct array returned by RUN_PARAMETER_SCAN.
%   SCANTYPE is a string describing the parameter (for axis labels).
%
%   Optional parameters:
%       'metric'    - Which metric to plot: 'mse' (default), 'ss', 'settling'
%       'algorithms'- Cell array of algorithm names to include
%       'logScale'  - Use log scale for y-axis (default: true)
%       'figDir'    - Output directory (default: 'figures')
%       'saveFig'   - Save figure to file (default: true)
%
%   Example:
%       results = run_parameter_scan('snr', 0:5:30);
%       plot_scan_results(results, 'snr', 'metric', 'ss');
%
%   See also RUN_PARAMETER_SCAN.

arguments
    results (1,:) struct
    scanType (1,:) char
end
arguments (Repeating)
    varargin
end

p = inputParser;
p.addParameter('metric', 'mse', @ischar);
p.addParameter('algorithms', {'mmse','sd','lms','rls'}, @iscell);
p.addParameter('logScale', true, @islogical);
p.addParameter('figDir', fullfile(pwd, 'figures'), @ischar);
p.addParameter('saveFig', true, @islogical);
p.addParameter('title', '', @ischar);
p.parse(varargin{:});
opts = p.Results;

if ~exist(opts.figDir, 'dir')
    mkdir(opts.figDir);
end

% Extract data
paramVals = [results.paramValue];
nPoints = numel(paramVals);
nAlgos = numel(opts.algorithms);

metricData = nan(nAlgos, nPoints);
for k = 1:nPoints
    m = results(k).metrics;
    if isfield(m, 'error')
        continue; % Skip failed runs
    end
    for a = 1:nAlgos
        algoName = matlab.lang.makeValidName(opts.algorithms{a});
        fieldName = sprintf('%s_%s', algoName, opts.metric);
        if isfield(m, fieldName)
            metricData(a, k) = m.(fieldName);
        end
    end
end

% Create figure
fig = figure('Position', [100 100 800 500], 'Color', 'w');

colors = lines(nAlgos);
markers = {'o', 's', 'd', '^', 'v', '>', '<', 'p', 'h'};

hold on;
legendEntries = {};
for a = 1:nAlgos
    yData = metricData(a, :);
    validIdx = ~isnan(yData) & ~isinf(yData);
    if any(validIdx)
        marker = markers{mod(a-1, numel(markers)) + 1};
        plot(paramVals(validIdx), yData(validIdx), ...
            ['-' marker], 'Color', colors(a,:), 'LineWidth', 1.5, ...
            'MarkerSize', 8, 'MarkerFaceColor', colors(a,:));
        legendEntries{end+1} = upper(opts.algorithms{a}); %#ok<AGROW>
    end
end
hold off;

if opts.logScale && all(metricData(~isnan(metricData)) > 0)
    set(gca, 'YScale', 'log');
end

grid on;
xlabel(get_param_label(scanType), 'FontSize', 12);
ylabel(get_metric_label(opts.metric), 'FontSize', 12);

if isempty(opts.title)
    titleStr = sprintf('%s vs %s', get_metric_label(opts.metric), get_param_label(scanType));
else
    titleStr = opts.title;
end
title(titleStr, 'FontSize', 14);

legend(legendEntries, 'Location', 'best', 'FontSize', 10);
set(gca, 'FontSize', 11);

% Save figure
if opts.saveFig
    figPath = fullfile(opts.figDir, sprintf('scan_%s_%s.png', scanType, opts.metric));
    exportgraphics(fig, figPath, 'Resolution', 150);
    fprintf('[plot_scan_results] Saved: %s\n', figPath);
else
    figPath = '';
end

end

function label = get_param_label(scanType)
switch scanType
    case 'filterOrder'
        label = '滤波器阶数 L';
    case 'noiseVariance'
        label = '噪声方差 \sigma_0^2';
    case 'snr'
        label = '信噪比 SNR (dB)';
    case 'stepSize'
        label = 'LMS 步长 \mu';
    case 'forgetting'
        label = 'RLS 遗忘因子 \lambda';
    case 'delay'
        label = '均衡器延迟 D';
    otherwise
        label = scanType;
end
end

function label = get_metric_label(metric)
switch metric
    case 'mse'
        label = '均方误差 MSE';
    case 'ss'
        label = '稳态 MSE';
    case 'settling'
        label = '收敛样本数';
    otherwise
        label = upper(metric);
end
end
