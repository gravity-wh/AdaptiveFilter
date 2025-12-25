function result = lms_fixed_point(x, d, cfg)
% LMS_FIXED_POINT  定点 LMS 算法参考模型
%
% 使用 Fixed-Point Designer (fi 对象) 模拟 Verilog 中的定点运算
% 与浮点版本对比，用于验证 RTL 实现的数值正确性
%
% 输入:
%   x   - 输入信号 (复数, 1×N)
%   d   - 期望信号 (复数, 1×N)
%   cfg - 配置结构体:
%         .L        滤波器阶数 (默认 8)
%         .mu       步长 (默认 0.01)
%         .wordLen  字长 (默认 16)
%         .fracLen  小数位 (默认 14, 即 Q1.14)
%
% 输出:
%   result.y_hist    - 滤波器输出历史
%   result.e_hist    - 误差历史
%   result.w_hist    - 权重历史 (L×N)
%   result.mse       - 均方误差
%   result.w_final   - 最终权重
%   result.cfg       - 使用的配置

%% 默认参数
if nargin < 3, cfg = struct(); end
L  = get_field(cfg, 'L', 8);
mu = get_field(cfg, 'mu', 0.01);
WL = get_field(cfg, 'wordLen', 16);
FL = get_field(cfg, 'fracLen', 14);

N = length(x);

%% 定点类型定义
% 数据格式: Q1.14 (1位符号, 1位整数, 14位小数)
T_data = numerictype(1, WL, FL);            % signed, 16-bit, 14 frac
T_mu   = numerictype(0, WL, WL-1);          % unsigned, Q0.15 for step size
T_prod = numerictype(1, 32, 28);            % Q2.28 乘积
T_acc  = numerictype(1, 40, 31);            % Q8.31 累加器 (防溢出)

% 溢出和舍入模式
F = fimath('RoundingMethod', 'Floor', ...
           'OverflowAction', 'Saturate', ...
           'ProductMode', 'SpecifyPrecision', ...
           'ProductWordLength', 32, ...
           'ProductFractionLength', 28, ...
           'SumMode', 'SpecifyPrecision', ...
           'SumWordLength', 40, ...
           'SumFractionLength', 31);

%% 初始化
% 量化输入信号
x_real_fi = fi(real(x), T_data, F);
x_imag_fi = fi(imag(x), T_data, F);
d_real_fi = fi(real(d), T_data, F);
d_imag_fi = fi(imag(d), T_data, F);

% 量化步长
mu_fi = fi(mu, T_mu, F);

% 权重初始化为零
w_real = fi(zeros(L, 1), T_data, F);
w_imag = fi(zeros(L, 1), T_data, F);

% 延迟线
delay_real = fi(zeros(L, 1), T_data, F);
delay_imag = fi(zeros(L, 1), T_data, F);

% 输出存储
y_hist = zeros(1, N);
e_hist = zeros(1, N);
w_hist = zeros(L, N);

%% LMS 迭代
for n = 1:N
    % 1. 更新延迟线 (移位)
    delay_real = [x_real_fi(n); delay_real(1:L-1)];
    delay_imag = [x_imag_fi(n); delay_imag(1:L-1)];
    
    % 2. FIR 滤波: y = w^H * x = sum(conj(w) .* x)
    %    conj(w) = w_real - j*w_imag
    %    y_real = sum(w_real.*x_real + w_imag.*x_imag)
    %    y_imag = sum(w_real.*x_imag - w_imag.*x_real)
    acc_real = fi(0, T_acc, F);
    acc_imag = fi(0, T_acc, F);
    
    for k = 1:L
        % 复数乘法: conj(w) * x
        prod_rr = w_real(k) * delay_real(k);  % w_r * x_r
        prod_ii = w_imag(k) * delay_imag(k);  % w_i * x_i
        prod_ri = w_real(k) * delay_imag(k);  % w_r * x_i
        prod_ir = w_imag(k) * delay_real(k);  % w_i * x_r
        
        acc_real = acc_real + prod_rr + prod_ii;  % ac + bd (conj!)
        acc_imag = acc_imag + prod_ri - prod_ir;  % ad - bc
    end
    
    % 截断回 Q1.14
    y_real_fi = fi(double(acc_real), T_data, F);
    y_imag_fi = fi(double(acc_imag), T_data, F);
    
    % 3. 误差计算: e = d - y
    e_real_fi = d_real_fi(n) - y_real_fi;
    e_imag_fi = d_imag_fi(n) - y_imag_fi;
    
    % 4. 权重更新: w = w + mu * conj(e) * x
    %    conj(e) = e_real - j*e_imag
    %    delta_w = mu * conj(e) * x
    for k = 1:L
        % mu * conj(e) * x[k]
        % = mu * (e_real - j*e_imag) * (x_real + j*x_imag)
        % = mu * [(e_real*x_real + e_imag*x_imag) + j*(e_real*x_imag - e_imag*x_real)]
        
        delta_real = mu_fi * (e_real_fi * delay_real(k) + e_imag_fi * delay_imag(k));
        delta_imag = mu_fi * (e_real_fi * delay_imag(k) - e_imag_fi * delay_real(k));
        
        % 截断并更新
        w_real(k) = w_real(k) + fi(double(delta_real), T_data, F);
        w_imag(k) = w_imag(k) + fi(double(delta_imag), T_data, F);
    end
    
    % 5. 记录历史
    y_hist(n) = double(y_real_fi) + 1j * double(y_imag_fi);
    e_hist(n) = double(e_real_fi) + 1j * double(e_imag_fi);
    w_hist(:, n) = double(w_real) + 1j * double(w_imag);
end

%% 输出结果
result.y_hist  = y_hist;
result.e_hist  = e_hist;
result.w_hist  = w_hist;
result.mse     = mean(abs(e_hist).^2);
result.w_final = w_hist(:, end);
result.cfg     = struct('L', L, 'mu', mu, 'wordLen', WL, 'fracLen', FL);

fprintf('[定点 LMS] L=%d, mu=%.4f, MSE=%.6e\n', L, mu, result.mse);

end

%% 辅助函数
function val = get_field(s, name, default)
    if isfield(s, name)
        val = s.(name);
    else
        val = default;
    end
end
