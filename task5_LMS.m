%% Task5: LMS estimation of w (随机梯度)
% ② LMS：A) 初始值随机；B) 梯度使用瞬时样本；C) 最大步长由时间平均
%    自相关矩阵的最大特征值估计。

fig_dir = fullfile(pwd, 'figures');
if ~exist(fig_dir, 'dir')
	mkdir(fig_dir);
end

%% 复用 task1/task2 数据，如不存在则自动生成
if ~exist('z', 'var')
	warning('未检测到 task1 的变量 z，使用默认参数重新生成。');
	Fs = 10e3;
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
		sigma2 = 2 * var(real(z));
	end
	var_real = sigma2 / 2;
	sqrt_var = sqrt(var_real);
end

if ~exist('u', 'var')
	r = [2, 1 + 0.5j, 0.3 + 0.2j, 0.1 + 0.05j];
	p_ar = 3;
	R_yw = toeplitz(r(1:p_ar));
	a_vec = -(R_yw \ r(2:p_ar+1).');
	a_denom = [1, a_vec.'];
	u = filter(1, a_denom, z);
else
	p_ar = 3;
end

%% 回归模型参数（保持与 task3/task4 一致）
M = 4;
a_true = [1 + 0.2j; 0.6 - 0.1j; -0.3 + 0.15j; 0.2j];
sigma_v2_reg = 0.05;
v = sqrt(sigma_v2_reg / 2) * (randn(1, N) + 1i * randn(1, N));

max_order = M + 2;
if max_order >= N
	error('样本长度不足以支撑最大回归阶数。');
end

U_buffer = zeros(max_order, N);
for n = max_order:N
	U_buffer(:, n) = u(n:-1:n - max_order + 1).';
end

d = zeros(1, N);
for n = max_order:N
	u_vec_true = U_buffer(1:M, n);
	d(n) = a_true' * conj(u_vec_true) + v(n);
end

valid_idx = max_order:N;
num_valid = numel(valid_idx);
orders_to_test = unique([max(1, M - 1), M, M + 2]);
reg_eps = 1e-6;

results_lms = struct('order', {}, 'mse_curve', {}, 'w_est', {}, 'mu_curve', {});

for idx = 1:numel(orders_to_test)
	L = orders_to_test(idx);
	R_accum = zeros(L);
	w_curr = (randn(L, 1) + 1i * randn(L, 1)) / sqrt(2 * L);  % A. 随机初值
	mse_curve = zeros(1, num_valid);
	mu_curve = zeros(1, num_valid);

	for k = 1:num_valid
		n = valid_idx(k);
		u_vec = U_buffer(1:L, n);
		d_sample = d(n);

		% 时间平均估计 R，用于步长限制
		R_accum = R_accum + u_vec * u_vec';
		R_hat = R_accum / k;
		R_hermitian = (R_hat + R_hat') / 2;
		lambda_max = max(real(eig(R_hermitian + reg_eps * eye(L))));
		lambda_max = max(lambda_max, eps);
		mu_max = min(2 / lambda_max, 0.01);  % 严格限制绝对步长，避免早期高估
		if ~isfinite(mu_max)
			mu_max = 0.01;
		end
		mu = 0.9 * mu_max;       % 取 90% 保守值
		mu_curve(k) = mu;

		% B. 随机梯度（瞬时值）
		e_sample = d_sample - (w_curr' * u_vec);
		w_curr = w_curr + mu * conj(e_sample) * u_vec;  % 标准 LMS 更新

		if k == 1
			mse_curve(k) = abs(e_sample)^2;
		else
			mse_curve(k) = mse_curve(k-1) + (abs(e_sample)^2 - mse_curve(k-1)) / k;
		end
	end

	results_lms(idx).order = L;
	results_lms(idx).mse_curve = mse_curve;
	results_lms(idx).w_est = w_curr;
	results_lms(idx).mu_curve = mu_curve;

	fprintf('LMS (L=%d) final w^T =\n', L);
	disp(w_curr.');
end

%% 绘制误差能量收敛曲线
fig_lms_mse = figure('Name', 'Task5: LMS MSE vs 时间');
set(fig_lms_mse, 'ToolBar', 'none');
hold on;
for idx = 1:numel(results_lms)
	plot(valid_idx, results_lms(idx).mse_curve, 'LineWidth', 1.4, ...
		'DisplayName', sprintf('L = %d', results_lms(idx).order));
end
xlabel('样本索引 n');
ylabel('时间平均 |e_n|^2');
title('LMS：平均误差能量收敛');
legend('Location', 'northeast');
grid on;
hold off;
exportgraphics(fig_lms_mse, fullfile(fig_dir, 'task5_lms_mse.png'), 'Resolution', 300);

%% 步长轨迹
fig_lms_mu = figure('Name', 'Task5: LMS 步长轨迹');
set(fig_lms_mu, 'ToolBar', 'none');
hold on;
for idx = 1:numel(results_lms)
	plot(valid_idx, results_lms(idx).mu_curve, 'LineWidth', 1.2, ...
		'DisplayName', sprintf('L = %d', results_lms(idx).order));
end
xlabel('样本索引 n');
ylabel('\mu_n');
title('基于时间平均特征值的步长估计 (LMS)');
legend('Location', 'best');
grid on;
hold off;
exportgraphics(fig_lms_mu, fullfile(fig_dir, 'task5_lms_mu.png'), 'Resolution', 300);

fprintf('\nTask5 提示：\n');
fprintf('- LMS 采用瞬时梯度，收敛速度与噪声敏感度取决于步长。\n');
fprintf('- 步长上限通过时间平均 R 的最大特征值在线估计，避免手动调参。\n');
fprintf('- L 与 M 的关系仍决定模型能力，便于与 task3/task4 比较。\n');
