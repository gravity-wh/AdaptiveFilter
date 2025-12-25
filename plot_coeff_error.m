function figPath = plot_coeff_error(errors, labels, cfg, mode, fileTag)
%PLOT_COEFF_ERROR  Plot coefficient error norms vs. iteration.
%
%   FIGPATH = PLOT_COEFF_ERROR(ERRORS, LABELS, CFG, MODE, FILETAG) saves a
%   PNG graph comparing ||w_n - w_true||_2 across algorithms.  ERRORS is a
%   cell array of vectors; LABELS contains matching legends.  MODE is used
%   in the title/filename.

arguments
    errors cell
    labels cell
    cfg struct
    mode (1,:) char = 'estimation'
    fileTag (1,:) char = 'coeff'
end

if ~isfield(cfg, 'figDir')
    error('plot_coeff_error:MissingFigDir', 'cfg.figDir is required.');
end
if ~exist(cfg.figDir, 'dir')
    mkdir(cfg.figDir);
end

fig = figure('Visible', 'off');
set(fig, 'Color', 'w');
hold on;
for k = 1:numel(errors)
    curve = errors{k};
    plot(1:numel(curve), curve, 'LineWidth', 1.2);
end
hold off;
legend(labels, 'Interpreter', 'none', 'Location', 'northeast');
xlabel('Iteration');
ylabel('||w_n - w_{true}||_2');
title(sprintf('Coefficient error trajectories (%s)', mode));
grid on;

fileName = sprintf('design_%s_coeff_%s.png', mode, fileTag);
figPath = fullfile(cfg.figDir, fileName);
saveas(fig, figPath);
close(fig);

end
