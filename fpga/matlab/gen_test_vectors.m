function gen_test_vectors(cfg)
% GEN_TEST_VECTORS  生成 Verilog 仿真所需的测试向量 (.hex 文件)
%
% 使用与主项目相同的信号链，确保 MATLAB 与 Verilog 使用相同的输入
%
% 输入:
%   cfg - 配置结构体 (可选)
%         .N        样本数 (默认 256)
%         .L        滤波器阶数 (默认 8)
%         .mu       步长 (默认 0.01)
%         .SNR_dB   信噪比 (默认 20)
%         .seed     随机种子 (默认 42)
%         .wordLen  字长 (默认 16)
%         .fracLen  小数位 (默认 14)
%
% 输出文件 (保存到 ../vectors/):
%   input_x_real.hex, input_x_imag.hex  - 输入信号
%   input_d_real.hex, input_d_imag.hex  - 期望信号
%   expected_y_real.hex, expected_y_imag.hex  - 预期输出 (定点)
%   expected_w_real.hex, expected_w_imag.hex  - 预期权重 (定点)

%% 添加主项目路径
addpath('../../');  % 访问 gen_tx_signal, apply_channel 等

%% 默认参数
if nargin < 1, cfg = struct(); end
N      = get_field(cfg, 'N', 256);
L      = get_field(cfg, 'L', 8);
mu     = get_field(cfg, 'mu', 0.01);
SNR_dB = get_field(cfg, 'SNR_dB', 20);
seed   = get_field(cfg, 'seed', 42);
WL     = get_field(cfg, 'wordLen', 16);
FL     = get_field(cfg, 'fracLen', 14);

%% 设置随机种子
rng(seed, 'twister');

%% 生成信号 (复用主项目函数)
fprintf('[测试向量生成] N=%d, L=%d, SNR=%ddB\n', N, L, SNR_dB);

% 尝试加载主项目配置
try
    main_cfg = load_default_cfg('baseline');
    main_cfg.tx.numSymbols = N;
    main_cfg.tx.rngSeed = seed;
    main_cfg.noise.SNR_dB = SNR_dB;
    
    % 生成发射信号
    [u, ~] = gen_tx_signal(main_cfg.tx);
    
    % 信道处理
    [y_ch, ch_meta] = apply_channel(u, main_cfg.channel);
    
    % 加噪声
    y = add_cscg_noise(y_ch, main_cfg.noise);
    
    fprintf('  使用主项目信号链\n');
catch
    % 如果主项目函数不可用，使用简化版本
    fprintf('  使用简化信号生成\n');
    
    % 简单 AR 过程
    ar_coeffs = [1, -0.5 + 0.3j, 0.2 - 0.1j];
    u = filter(1, ar_coeffs, (randn(1, N) + 1j*randn(1, N))/sqrt(2));
    
    % 简单 FIR 信道
    h_true = [0.8, 0.4-0.2j, 0.1+0.1j, zeros(1, L-3)];
    y_ch = filter(h_true, 1, u);
    
    % 加噪声
    signal_power = mean(abs(y_ch).^2);
    noise_power = signal_power / 10^(SNR_dB/10);
    noise = sqrt(noise_power/2) * (randn(1, N) + 1j*randn(1, N));
    y = y_ch + noise;
end

% 归一化到 [-1, 1) 范围
max_val = max([max(abs(real(y))), max(abs(imag(y))), ...
               max(abs(real(u))), max(abs(imag(u)))]);
scale = 0.9 / max_val;  % 留一点余量
y = y * scale;
u = u * scale;

% 输入 x = 接收信号 y
x = y;
% 期望 d = 发射信号 u (信道估计模式)
d = u;

%% 运行定点 LMS 获取预期输出
lms_cfg = struct('L', L, 'mu', mu, 'wordLen', WL, 'fracLen', FL);
result = lms_fixed_point(x, d, lms_cfg);

%% 定点量化函数
quantize_to_hex = @(val, wl, fl) fix_to_hex(val, wl, fl);

%% 创建输出目录
vec_dir = fullfile(fileparts(mfilename('fullpath')), '..', 'vectors');
if ~exist(vec_dir, 'dir')
    mkdir(vec_dir);
end

%% 写入 HEX 文件
fprintf('  写入测试向量到 %s\n', vec_dir);

% 输入信号 x
write_hex_file(fullfile(vec_dir, 'input_x_real.hex'), real(x), WL, FL);
write_hex_file(fullfile(vec_dir, 'input_x_imag.hex'), imag(x), WL, FL);

% 期望信号 d
write_hex_file(fullfile(vec_dir, 'input_d_real.hex'), real(d), WL, FL);
write_hex_file(fullfile(vec_dir, 'input_d_imag.hex'), imag(d), WL, FL);

% 预期输出 y
write_hex_file(fullfile(vec_dir, 'expected_y_real.hex'), real(result.y_hist), WL, FL);
write_hex_file(fullfile(vec_dir, 'expected_y_imag.hex'), imag(result.y_hist), WL, FL);

% 最终权重 w
write_hex_file(fullfile(vec_dir, 'expected_w_real.hex'), real(result.w_final), WL, FL);
write_hex_file(fullfile(vec_dir, 'expected_w_imag.hex'), imag(result.w_final), WL, FL);

% 保存配置和完整结果供对比
save(fullfile(vec_dir, 'test_vectors.mat'), 'x', 'd', 'result', 'cfg', 'lms_cfg');

fprintf('[完成] 生成 %d 个样本的测试向量\n', N);
fprintf('  输入文件: input_x_*.hex, input_d_*.hex\n');
fprintf('  期望文件: expected_y_*.hex, expected_w_*.hex\n');

end

%% 辅助函数
function val = get_field(s, name, default)
    if isfield(s, name)
        val = s.(name);
    else
        val = default;
    end
end

function write_hex_file(filename, data, wordLen, fracLen)
% 将浮点数据转换为定点并写入 HEX 文件
    fid = fopen(filename, 'w');
    if fid < 0
        error('无法创建文件: %s', filename);
    end
    
    % 量化
    scale = 2^fracLen;
    max_val = 2^(wordLen-1) - 1;
    min_val = -2^(wordLen-1);
    
    for i = 1:length(data)
        % 定点转换
        fixed_val = round(data(i) * scale);
        fixed_val = max(min(fixed_val, max_val), min_val);
        
        % 转换为无符号表示 (2's complement)
        if fixed_val < 0
            fixed_val = fixed_val + 2^wordLen;
        end
        
        % 写入 HEX
        fprintf(fid, '%04X\n', fixed_val);
    end
    
    fclose(fid);
end
