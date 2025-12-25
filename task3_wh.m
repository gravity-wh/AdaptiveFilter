%% Wiener-Hopf based regression experiment (task3)
% 输入：task1/task2 生成的 AR(3) 输出 u。若不存在则自动生成。
% 目标：已知真实回归系数 a (长度 M)，构造 d_n = a^H U_n + v_n，
% 通过时间平均估计 R 和 p，利用 W-H 方程求解 w，并观察误差能量收敛。

fig_dir = fullfile(pwd, 'figures');
if ~exist(fig_dir, 'dir')
	mkdir(fig_dir);
end

%% 衔接前序脚本（确保有 CSCG 输入 z 以及 AR(3) 输出 u）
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

% 若 task2 尚未运行，则根据 r0~r3 构造 AR(3) 系统得到 u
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

%% 构造回归模型参数
M = 4;  % 真实系数长度
a_true = [1 + 0.2j; 0.6 - 0.1j; -0.3 + 0.15j; 0.2j];
assert(length(a_true) == M, 'a_true 长度必须为 M');
sigma_v2_reg = 0.05;  % 观测噪声功率
v = sqrt(sigma_v2_reg / 2) * (randn(1, N) + 1i * randn(1, N));

max_order = M + 2;
if max_order >= N
	error('样本长度不足以支撑最大回归阶数。');
end

% 构造滑动窗口 U_n，按 [u_n, u_{n-1}, ...] 顺序
U_buffer = zeros(max_order, N);
for n = max_order:N
	U_buffer(:, n) = u(n:-1:n - max_order + 1).';
end

% 构造理想观测 d_n
d = zeros(1, N);
for n = max_order:N
	u_vec_true = U_buffer(1:M, n);
	d(n) = a_true' * conj(u_vec_true) + v(n);
end

valid_idx = max_order:N;
num_valid = numel(valid_idx);
orders_to_test = unique([max(1, M - 1), M, M + 2]);
reg_eps = 1e-6;  % 数值正则化

results = struct('order', {}, 'mse_curve', {}, 'w_final', {}, 'time_axis', {});

for idx = 1:numel(orders_to_test)
	L = orders_to_test(idx);
	R_accum = zeros(L);
	p_accum = zeros(L, 1);
	err_curve = zeros(1, num_valid);
	mse_curve = zeros(1, num_valid);
	for k = 1:num_valid
		n = valid_idx(k);
		u_vec = U_buffer(1:L, n);
		d_sample = d(n);
		R_accum = R_accum + u_vec * u_vec';
		p_accum = p_accum + u_vec * conj(d_sample);
		R_hat = R_accum / k;
		p_hat = p_accum / k;
		w_hat = (R_hat + reg_eps * eye(L)) \ p_hat;
		e_sample = d_sample - (w_hat' * u_vec);
		err_curve(k) = e_sample;
		if k == 1
			mse_curve(k) = abs(e_sample)^2;
		else
			mse_curve(k) = mse_curve(k-1) + (abs(e_sample)^2 - mse_curve(k-1)) / k;
		end
	end
	results(idx).order = L;
	results(idx).mse_curve = mse_curve;
	results(idx).w_final = w_hat;
	results(idx).time_axis = valid_idx;
	fprintf('Order %d: final w (transpose) =\n', L);
	disp(w_hat.');
end

%% 绘制不同阶数的误差能量时间平均曲线
fig_wh = figure('Name', 'Wiener-Hopf: 平均误差能量 vs 时间');
hold on;
for idx = 1:numel(results)
	plot(results(idx).time_axis, results(idx).mse_curve, 'LineWidth', 1.4, ...
		'DisplayName', sprintf('L = %d', results(idx).order));
end
xlabel('样本索引 n');
ylabel('时间平均 |e_n|^2');
title('不同滤波阶数的时间平均误差能量');
legend('Location', 'northeast');
grid on;
hold off;
exportgraphics(fig_wh, fullfile(fig_dir, 'task3_wh_mse.png'), 'Resolution', 300);

%% 分析提示
fprintf('\n分析建议：\n');
fprintf('1) 当 L < M 时，模型能力不足，误差地板较高。\n');
fprintf('2) 当 L = M 时，可逼近真实 a，误差能量收敛到最小。\n');
fprintf('3) 当 L > M 时，额外自由度会拟合噪声，稳态误差略高且收敛稍慢。\n');
