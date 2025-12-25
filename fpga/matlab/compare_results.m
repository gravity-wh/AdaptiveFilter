function compare_results(verilog_log, matlab_mat)
% COMPARE_RESULTS  对比 Verilog 仿真结果与 MATLAB 定点模型
%
% 输入:
%   verilog_log - Verilog 仿真输出文件路径 (可选, 默认 '../sim/output_log.txt')
%   matlab_mat  - MATLAB 测试向量文件路径 (可选, 默认 '../vectors/test_vectors.mat')

if nargin < 1 || isempty(verilog_log)
    verilog_log = fullfile(fileparts(mfilename('fullpath')), '..', 'sim', 'output_log.txt');
end
if nargin < 2 || isempty(matlab_mat)
    matlab_mat = fullfile(fileparts(mfilename('fullpath')), '..', 'vectors', 'test_vectors.mat');
end

%% 加载 MATLAB 参考结果
if ~exist(matlab_mat, 'file')
    error('MATLAB 测试向量文件不存在: %s\n请先运行 gen_test_vectors.m', matlab_mat);
end
load(matlab_mat, 'result');
matlab_y = result.y_hist;
matlab_e = result.e_hist;
matlab_w = result.w_final;

fprintf('=== MATLAB vs Verilog 结果对比 ===\n\n');
fprintf('MATLAB 参考:\n');
fprintf('  样本数: %d\n', length(matlab_y));
fprintf('  MSE: %.6e\n', result.mse);
fprintf('  最终权重 (前4个):\n');
for k = 1:min(4, length(matlab_w))
    fprintf('    w[%d] = %.6f + j*%.6f\n', k-1, real(matlab_w(k)), imag(matlab_w(k)));
end

%% 加载 Verilog 仿真结果
if ~exist(verilog_log, 'file')
    fprintf('\n[警告] Verilog 输出文件不存在: %s\n', verilog_log);
    fprintf('请先运行 Verilog 仿真并确保输出日志已生成。\n');
    fprintf('\n--- 仅显示 MATLAB 参考结果 ---\n');
    
    % 绘制 MATLAB 参考曲线
    figure('Name', 'MATLAB 定点 LMS 参考');
    
    subplot(2,1,1);
    plot(10*log10(abs(matlab_e).^2 + 1e-12));
    xlabel('样本 n');
    ylabel('误差能量 (dB)');
    title('学习曲线 (MATLAB 定点模型)');
    grid on;
    
    subplot(2,1,2);
    stem(real(matlab_w), 'b', 'DisplayName', 'Real');
    hold on;
    stem(imag(matlab_w), 'r', 'DisplayName', 'Imag');
    xlabel('权重索引');
    ylabel('权重值');
    title('最终权重');
    legend('Location', 'best');
    grid on;
    
    return;
end

%% 解析 Verilog 日志 (根据实际格式调整)
fprintf('\n加载 Verilog 结果: %s\n', verilog_log);
fid = fopen(verilog_log, 'r');
verilog_data = textscan(fid, '%s', 'Delimiter', '\n');
fclose(fid);
lines = verilog_data{1};

% 示例解析: 假设格式为 "y_real=XXXX y_imag=XXXX"
verilog_y = [];
for i = 1:length(lines)
    line = lines{i};
    % 根据实际 Verilog $display 格式解析
    % 这里提供一个通用模板，需要根据实际 TB 输出格式修改
    tokens = regexp(line, 'y_real=([0-9A-Fa-f]+)\s+y_imag=([0-9A-Fa-f]+)', 'tokens');
    if ~isempty(tokens)
        y_real_hex = tokens{1}{1};
        y_imag_hex = tokens{1}{2};
        % 转换为有符号整数
        y_real = hex_to_signed(y_real_hex, 16);
        y_imag = hex_to_signed(y_imag_hex, 16);
        % 转换为浮点 (Q1.14)
        y_real = y_real / 2^14;
        y_imag = y_imag / 2^14;
        verilog_y = [verilog_y, y_real + 1j*y_imag];
    end
end

if isempty(verilog_y)
    fprintf('[警告] 未能从日志中解析出有效数据\n');
    fprintf('请检查 Verilog TB 的输出格式\n');
    return;
end

%% 对比分析
N = min(length(matlab_y), length(verilog_y));
fprintf('\n对比样本数: %d\n', N);

% 计算误差
diff_y = matlab_y(1:N) - verilog_y(1:N);
mae = mean(abs(diff_y));
mse = mean(abs(diff_y).^2);
max_err = max(abs(diff_y));

fprintf('\n误差统计:\n');
fprintf('  MAE (平均绝对误差): %.6e\n', mae);
fprintf('  MSE (均方误差): %.6e\n', mse);
fprintf('  最大误差: %.6e\n', max_err);

% LSB 误差 (Q1.14 下 1 LSB = 2^-14 ≈ 6.1e-5)
lsb = 2^-14;
fprintf('  MAE / LSB: %.2f\n', mae / lsb);
fprintf('  Max / LSB: %.2f\n', max_err / lsb);

%% 可视化
figure('Name', 'MATLAB vs Verilog 对比');

subplot(3,1,1);
plot(real(matlab_y(1:N)), 'b', 'DisplayName', 'MATLAB');
hold on;
plot(real(verilog_y(1:N)), 'r--', 'DisplayName', 'Verilog');
xlabel('样本');
ylabel('输出实部');
title('输出对比 (实部)');
legend('Location', 'best');
grid on;

subplot(3,1,2);
plot(imag(matlab_y(1:N)), 'b', 'DisplayName', 'MATLAB');
hold on;
plot(imag(verilog_y(1:N)), 'r--', 'DisplayName', 'Verilog');
xlabel('样本');
ylabel('输出虚部');
title('输出对比 (虚部)');
legend('Location', 'best');
grid on;

subplot(3,1,3);
plot(abs(diff_y) / lsb);
xlabel('样本');
ylabel('误差 (LSB)');
title('逐样本误差');
grid on;

fprintf('\n[完成] 对比分析已保存为图像\n');

end

%% 辅助函数
function val = hex_to_signed(hex_str, bits)
% 将 HEX 字符串转换为有符号整数
    val = hex2dec(hex_str);
    if val >= 2^(bits-1)
        val = val - 2^bits;
    end
end
