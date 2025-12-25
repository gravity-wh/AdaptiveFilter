%% Task4: Steepest-descent estimation of w via Wiener-Hopf equations
% ① 初值随机；② 梯度采用时间平均估计的统计量；③ 步长上限由
%    时间平均自相关矩阵的最大特征值决定。

fig_dir = fullfile(pwd, 'figures');
if ~exist(fig_dir, 'dir')
	mkdir(fig_dir);
end

%% 衔接 task1/task2：若缺少输入序列则自动生成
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

%% 构造回归模型（与 task3 保持一致便于对比）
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

results_sd = struct('order', {}, 'mse_curve', {}, 'w_est', {}, 'mu_curve', {});

for idx = 1:numel(orders_to_test)
	L = orders_to_test(idx);
	R_accum = zeros(L);
	p_accum = zeros(L, 1);
	w_curr = (randn(L, 1) + 1i * randn(L, 1)) / sqrt(2 * L);  % A. 随机初值
	mse_curve = zeros(1, num_valid);
	mu_curve = zeros(1, num_valid);

	for k = 1:num_valid
		n = valid_idx(k);
		u_vec = U_buffer(1:L, n);
		d_sample = d(n);

		% B. 时间平均更新统计量
		R_accum = R_accum + u_vec * u_vec';
		p_accum = p_accum + u_vec * conj(d_sample);
		R_hat = R_accum / k;
		p_hat = p_accum / k;

		% C. 步长上限由最大特征值给出
		R_hermitian = (R_hat + R_hat') / 2;
		lambda_max = max(real(eig(R_hermitian + reg_eps * eye(L))));
		mu_max = 1 / max(lambda_max, eps);
		mu = 0.9 * mu_max;  % 使用 90% 的上限以保证收敛裕度
		mu_curve(k) = mu;

		grad = 2 * (R_hat * w_curr - p_hat);  % ∇J = 2(Rw - p)
		e_sample = d_sample - (w_curr' * u_vec);
		if k == 1
			mse_curve(k) = abs(e_sample)^2;
		else
			mse_curve(k) = mse_curve(k-1) + (abs(e_sample)^2 - mse_curve(k-1)) / k;
		end
		w_curr = w_curr - mu * grad;
	end

	results_sd(idx).order = L;
	results_sd(idx).mse_curve = mse_curve;
	results_sd(idx).w_est = w_curr;
	results_sd(idx).mu_curve = mu_curve;

	fprintf('Steepest descent (L=%d) final w^T =\n', L);
	disp(w_curr.');
end

%% 绘制误差能量曲线
fig_sd_mse = figure('Name', 'Task4: Steepest Descent MSE vs 时间');
hold on;
for idx = 1:numel(results_sd)
	plot(valid_idx, results_sd(idx).mse_curve, 'LineWidth', 1.4, ...
		'DisplayName', sprintf('L = %d', results_sd(idx).order));
end
xlabel('样本索引 n');
ylabel('时间平均 |e_n|^2');
title('最速下降法：平均误差能量收敛');
legend('Location', 'northeast');
grid on;
hold off;
exportgraphics(fig_sd_mse, fullfile(fig_dir, 'task4_sd_mse.png'), 'Resolution', 300);

%% 可选：观察步长随时间的变化
fig_sd_mu = figure('Name', 'Task4: 步长轨迹');
hold on;
for idx = 1:numel(results_sd)
	plot(valid_idx, results_sd(idx).mu_curve, 'LineWidth', 1.2, ...
		'DisplayName', sprintf('L = %d', results_sd(idx).order));
end
xlabel('样本索引 n');
ylabel('选择的步长 \mu');
title('时间平均特征值估计给出的步长上限');
legend('Location', 'best');
grid on;
hold off;
exportgraphics(fig_sd_mu, fullfile(fig_dir, 'task4_sd_mu.png'), 'Resolution', 300);

fprintf('\nTask4 提示：\n');
fprintf('- 初值随机化防止偏差，同时验证算法鲁棒性。\n');
fprintf('- 梯度所需统计量采用时间平均逐步逼近集合平均。\n');
fprintf('- 每步根据 R 的最大特征值更新步长上限，保证收敛性与收敛速度兼顾。\n');
