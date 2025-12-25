clear; clc; close all;

fig_dir = fullfile(pwd, 'figures');
if ~exist(fig_dir, 'dir')
    mkdir(fig_dir);
end

% 基础参数
Fs = 10e3;          % 采样频率（10kHz，保证频率分辨率）
T = 1;              % 信号时长（1s）
N = Fs * T;         % 样本数（10000个）
sigma2 = 1;         % 复白噪声的方差 E[|z(n)|²] = sigma2
var_real = sigma2 / 2;  % 实部/虚部的方差（因E[|z|²] = Var(x)+Var(y)，且Var(x)=Var(y)）
sqrt_var = sqrt(var_real);  % 实部/虚部的标准差
K = 100;            % 任务C：功率谱平均的次数（100次足够平滑）

%% 步骤1：生成CSCG复白高斯过程
x = sqrt_var * randn(1, N);  % 实部（零均值、方差var_real的高斯白噪声）
y = sqrt_var * randn(1, N);  % 虚部（与实部独立同分布）
z = x + 1i * y;              % CSCG序列（z = 实部 + j*虚部）

%% 步骤2：验证方案（对应PPT CSCG定义）
fprintf('=== 任务A：CSCG验证结果 ===\n');

% A1：验证实部/虚部为高斯分布（K-S检验，原假设：服从正态分布）
[h1, p1] = kstest(x);  % 实部高斯性检验
[h2, p2] = kstest(y);  % 虚部高斯性检验
fprintf('A1-高斯性检验：实部p值=%.4f，虚部p值=%.4f\n', p1, p2);
fprintf('  结论：p>0.05则接受高斯假设（h=0表示接受），实部h=%d，虚部h=%d\n', h1, h2);

% A2：验证实部/虚部方差相等（相对误差+方差齐性检验）
var_x = var(x);
var_y = var(y);
rel_err = abs(var_x - var_y) / mean([var_x, var_y]);  % 相对误差
[h3, p3] = vartest2(x, y);  % 方差齐性检验（原假设：方差相等）
fprintf('A2-方差相等检验：实部方差=%.4f，虚部方差=%.4f，相对误差=%.4f\n', var_x, var_y, rel_err);
fprintf('  结论：p>0.05则接受方差相等（h=0），h=%d\n', h3);

% A3：验证伪协方差矩阵≈0（PPT定义：M_z = E[z·z^T]，非共轭转置）
z_col = z(:);  % 转为列向量
M = (z_col * z_col.') / N;  % 样本伪协方差矩阵（.''是普通转置）
max_M = max(abs(M(:)));     % 伪协方差矩阵最大元素绝对值
fprintf('A3-伪协方差检验：最大元素绝对值=%.4f\n', max_M);
fprintf('  结论：max_M<1e-2则近似为零矩阵（符合圆对称）\n');

% A4：验证实部/虚部独立（协方差+相关性检验）
cov_xy = cov(x, y);  % 协方差矩阵
R = corrcoef(x, y);  % 2x2相关系数矩阵，避免自定义corr脚本冲突
corr_xy = R(1, 2);   % 提取实虚部间的相关系数（-1~1，0表示独立）
fprintf('A4-独立性检验：实虚部协方差=%.4f，相关系数=%.4f\n', cov_xy(1,2), corr_xy);
fprintf('  结论：相关系数绝对值<0.05则近似独立\n');

% 辅助可视化：实部/虚部的Q-Q图（直观验证高斯性）
figA = figure('Name', 'A-高斯性Q-Q图');
subplot(1,2,1); qqplot(x); title('实部Q-Q图（近似直线=高斯）');
subplot(1,2,2); qqplot(y); title('虚部Q-Q图（近似直线=高斯）');
exportgraphics(figA, fullfile(fig_dir, 'task1_qqplot.png'), 'Resolution', 300);
%% 任务B：一次实现的功率谱
[pxx, f] = pwelch(z, [], [], [], Fs);  % 计算功率谱（默认汉宁窗，无重叠）
pxx_dB = 10 * log10(pxx);              % 转换为dB/Hz（便于观察）

figB = figure('Name', 'B-一次实现的功率谱');
plot(f, pxx_dB, 'LineWidth', 1);
xlabel('频率 (Hz)'); ylabel('功率谱密度 (dB/Hz)');
title('CSCG一次实现的功率谱（可见随机起伏）');
grid on; ylim([-60, 10]);  % 限制y轴范围，突出细节
exportgraphics(figB, fullfile(fig_dir, 'task1_psd_single.png'), 'Resolution', 300);

%% 任务C：多次功率谱平均
pxx_avg = zeros(size(pxx));  % 存储平均后的功率谱
for k = 1:K
    % 每次生成独立的CSCG序列
    x_k = sqrt_var * randn(1, N);
    y_k = sqrt_var * randn(1, N);
    z_k = x_k + 1i * y_k;
    
    % 计算当前功率谱并累加
    [pxx_k, ~] = pwelch(z_k, [], [], [], Fs);
    pxx_avg = pxx_avg + pxx_k;
end
pxx_avg = pxx_avg / K;  % 求平均
pxx_avg_dB = 10 * log10(pxx_avg);

% 对比绘图（单次 vs 平均）
figC = figure('Name', 'C-单次vs多次平均功率谱');
plot(f, pxx_dB, 'b', 'LineWidth', 1, 'DisplayName', '单次实现');
hold on;
plot(f, pxx_avg_dB, 'r', 'LineWidth', 2, 'DisplayName', sprintf('%d次平均', K));
xlabel('频率 (Hz)'); ylabel('功率谱密度 (dB/Hz)');
title('CSCG功率谱：单次实现 vs 多次平均（平均后更平滑）');
legend(); grid on; ylim([-60, 10]);
hold off;
exportgraphics(figC, fullfile(fig_dir, 'task1_psd_compare.png'), 'Resolution', 300);
