% plot_vcd_compare.m
% Batch plot helper for LMS comparison waveforms.
% Usage examples:
%   plot_vcd_compare();
%   plot_vcd_compare({'..\sim\lms_matlab_compare.csv','..\sim\other.csv'}, '..\sim\figs');

function plot_vcd_compare(csvFiles, outDir)
if nargin < 1 || isempty(csvFiles)
    csvFiles = {fullfile('..','sim','lms_matlab_compare.csv')};
elseif ischar(csvFiles) || (isstring(csvFiles) && isscalar(csvFiles))
    csvFiles = {char(csvFiles)};
elseif isstring(csvFiles)
    csvFiles = cellstr(csvFiles);
end

if nargin < 2 || isempty(outDir)
    outDir = fullfile('..','sim');
end

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

for i = 1:numel(csvFiles)
    csvfile = csvFiles{i};
    if ~isfile(csvfile)
        warning('CSV not found: %s (skip)', csvfile);
        continue;
    end

    T = readtable(csvfile);
    samples = (0:height(T)-1).';

    cols = T.Properties.VariableNames;
    signames = {'x_real_in','d_real_in','y_real_out','e_real_out'};

    f = figure('Visible','off','Name',['LMS Compare: ' csvfile],'NumberTitle','off','Position',[100 100 800 600]);
    tiledlayout(f,4,1,'Padding','compact','TileSpacing','compact');

    for row = 1:numel(signames)
        nexttile;
        sig = signames{row};
        if ismember(sig, cols)
            plot(samples, T.(sig), '-','LineWidth',1.1);
        else
            plot(samples, zeros(size(samples)),'-');
            text(0.5,0.5,['Missing: ' sig],'Units','normalized');
        end
        grid on;
        ylabel(sig, 'Interpreter','none');
        if row == numel(signames)
            xlabel('sample index');
        end
    end

    [~, base, ~] = fileparts(csvfile);
    sgtitle(sprintf('%s (%d samples)', base, numel(samples)),'Interpreter','none');

    outPath = fullfile(outDir, [base '_compare.png']);
    exportgraphics(f, outPath, 'Resolution', 150);
    fprintf('Saved %s\n', outPath);
    close(f);
end

end
