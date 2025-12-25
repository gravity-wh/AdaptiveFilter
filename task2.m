%% 任务说明
% 在 task1 中得到的 CSCG 序列 z 作为输入，现通过自定义 r0~r3 的三阶 AR 滤波器。
% 本脚本验证：
% A. 输出是否仍为 CSCG（理论 + 数值验证）。
% B. 输出过程的理论自相关矩阵。
% C. 时间平均（样本）自相关矩阵并与理论值比较。
% D. 输出平均功率谱并与滤波器频响对比。

%% 与 task1 的衔接：若未运行 task1，自动生成一份输入
fig_dir = fullfile(pwd, 'figures');
if ~exist(fig_dir, 'dir')
    mkdir(fig_dir);
end
if ~exist('z', 'var')
    warning('未检测到 task1 的变量 z，使用默认参数重新生成。');
    Fs = 10e3;              % 与 task1 保持一致
    T = 1;
    sigma2 = 1;
    N = round(Fs * T);
    var_real = sigma2 / 2;
    sqrt_var = sqrt(var_real);
    z = sqrt_var * (randn(1, N) + 1i * randn(1, N));
else
    N = numel(z);
    if ~exist('Fs', 'var'); Fs = 10e3; end
    if ~exist('sigma2', 'var')
        sigma2 = 2 * var(real(z));  % 用样本方差推断噪声功率
    end
    var_real = sigma2 / 2;
    sqrt_var = sqrt(var_real);
end

%% 自定义 r0~r3 并求解 AR(3) 系数（Yule-Walker）
r = [2, 1 + 0.5j, 0.3 + 0.2j, 0.1 + 0.05j];  % 可按需要替换
assert(numel(r) >= 4, '需要至少给出 r0~r3');
p = 3;                    % AR 阶数
M = p + 1;                % 自相关矩阵阶数（可修改）

R_yw = toeplitz(r(1:p));  % Hermitian Toeplitz，用于 Yule-Walker
a_vec = -(R_yw \ r(2:p+1).');
a_denom = [1, a_vec.'];   % AR 分母 1 + a1 z^-1 + ... + ap z^-p
sigma_v2 = real(r(1) + a_vec.' * conj(r(2:p+1).'));  % 驱动白噪声功率
if sigma_v2 <= 0
    error('由给定 r 得到的 sigma_v^2 非正，重新选择 r0~r3。');
end

%% A. 滤波输出是否仍为 CSCG
u = filter(1, a_denom, z);
fprintf('\n=== 问题A：输出 CSCG 验证 ===\n');
fprintf('理论依据：线性时不变滤波是对高斯随机变量的线性组合，因此保持 (C)SCG 特性。\n');

% A1：实部 / 虚部高斯性（K-S 检验，标准化后测试 N(0,1)）
u_x = real(u); u_y = imag(u);
u_xn = (u_x - mean(u_x)) / std(u_x, 1);
u_yn = (u_y - mean(u_y)) / std(u_y, 1);
[h1, p1] = kstest(u_xn(:));
[h2, p2] = kstest(u_yn(:));
fprintf('A1-高斯性：实部 p=%.4f (h=%d)，虚部 p=%.4f (h=%d)\n', p1, h1, p2, h2);

% A2：伪协方差（圆对称性）
u_col = u(:);
M_u = (u_col * u_col.') / N;
fprintf('A2-伪协方差最大元素 |M_u|_max = %.4e\n', max(abs(M_u(:))));

% A3：实部 / 虚部独立性
cov_uxuy = cov(u_x, u_y);
R_xy = corrcoef(u_x, u_y);
corr_uxuy = R_xy(1, 2);
fprintf('A3-协方差=%.4e，相关系数=%.4f\n', cov_uxuy(1, 2), corr_uxuy);

%% B. 理论自相关矩阵（Toeplitz）
fprintf('\n=== 问题B：理论自相关矩阵 (阶数 %d) ===\n', M);
R_theory = toeplitz(r(1:M), conj(r(1:M)));
disp(R_theory);

%% C. 时间平均（样本）自相关矩阵
fprintf('\n=== 问题C：时间平均自相关矩阵 (阶数 %d) ===\n', M);
r_est = zeros(1, M);
for k = 0:M-1
    if k == 0
        r_est(k+1) = mean(u .* conj(u));
    else
        r_est(k+1) = mean(u(1+k:end) .* conj(u(1:end-k)));
    end
end
R_time_avg = toeplitz(r_est, conj(r_est));
disp(R_time_avg);
err_rel = norm(R_time_avg - R_theory, 'fro') / norm(R_theory, 'fro');
fprintf('理论 vs 时间平均相对误差 = %.4f\n', err_rel);

%% D. 输出平均功率谱与滤波器频响比较
fprintf('\n=== 问题D：功率谱与滤波器频响 ===\n');
window = 256;
noverlap = 128;
nfft = 1024;
K_avg = 100;  % 平均次数

% 先获取频率轴
[S_tmp, f_axis] = pwelch(u, window, noverlap, nfft, Fs);
S_u_avg = zeros(size(S_tmp));
for k = 1:K_avg
    z_k = sqrt_var * (randn(1, N) + 1i * randn(1, N));
    u_k = filter(1, a_denom, z_k);
    [S_u_k, ~] = pwelch(u_k, window, noverlap, nfft, Fs);
    S_u_avg = S_u_avg + S_u_k;
end
S_u_avg = S_u_avg / K_avg;

omega_axis = 2 * pi * f_axis / Fs;
H_on_grid = freqz(1, a_denom, omega_axis);  % 与 Welch 频率对应
H_mag2 = abs(H_on_grid) .^ 2;
S_u_theory = sigma_v2 ./ H_mag2;

figD = figure('Name', '问题D：输出功率谱与滤波器频响');
subplot(2,1,1);
plot(f_axis, 10 * log10(S_u_avg), 'b', 'LineWidth', 1.4, 'DisplayName', '平均功率谱');
hold on;
plot(f_axis, 10 * log10(S_u_theory), 'r--', 'LineWidth', 1.4, 'DisplayName', '理论功率谱');
xlabel('频率 (Hz)'); ylabel('功率谱密度 (dB/Hz)');
title('AR 输出功率谱：实测 vs 理论');
legend('Location', 'best'); grid on;

subplot(2,1,2);
plot(f_axis, 10 * log10(H_mag2), 'k', 'LineWidth', 1.4);
xlabel('频率 (Hz)'); ylabel('|H(e^{j\omega})|^2 (dB)');
title('AR 滤波器频响幅度平方');
grid on;

err_spectrum = norm(10 * log10(S_u_avg) - 10 * log10(S_u_theory)) / norm(10 * log10(S_u_theory));
fprintf('功率谱相对误差 = %.4f\n', err_spectrum);
exportgraphics(figD, fullfile(fig_dir, 'task2_psd_vs_filter.png'), 'Resolution', 300);