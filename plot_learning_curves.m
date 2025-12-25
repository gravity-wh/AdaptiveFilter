function figPath = plot_learning_curves(curves, labels, cfg, mode, metricName, fileTag)
%PLOT_LEARNING_CURVES  Overlay learning curves for multiple algorithms.
%
%   FIGPATH = PLOT_LEARNING_CURVES(CURVES, LABELS, CFG, MODE, METRICNAME,
%   FILETAG) plots |curves{i}| vs. iteration index with legends LABELS{i}.
%   CFG.figDir determines where the PNG is stored.  MODE and METRICNAME are
%   used to build the title and filename, e.g., design_estimation_lms_mse.

arguments
    curves cell
    labels cell
    cfg struct
    mode (1,:) char = 'estimation'
    metricName (1,:) char = 'mse'
    fileTag (1,:) char = 'learning'
end

if ~isfield(cfg, 'figDir')
    error('plot_learning_curves:MissingFigDir', 'cfg.figDir is required.');
end
if ~exist(cfg.figDir, 'dir')
    mkdir(cfg.figDir);
end

fig = figure('Visible', 'off');
set(fig, 'Color', 'w');
hold on;
for k = 1:numel(curves)
    curve = curves{k};
    plot(1:numel(curve), 10*log10(abs(curve) + eps), 'LineWidth', 1.2);
end
hold off;
legend(labels, 'Interpreter', 'none', 'Location', 'best');
xlabel('Iteration');
ylabel(sprintf('%s (dB)', upper(metricName)));
title(sprintf('%s learning curves (%s)', upper(metricName), mode));
grid on;

fileName = sprintf('design_%s_%s_%s.png', mode, metricName, fileTag);
figPath = fullfile(cfg.figDir, fileName);
saveas(fig, figPath);
close(fig);

end
