//============================================================
// tb_lms_matlab_compare.v - MATLAB对比验证测试
//
// 功能: 生成可与MATLAB比较的输出数据
// 输出: 权重轨迹、误差序列（通过$display输出）
//============================================================

`timescale 1ns / 1ps

module tb_lms_matlab_compare;

    parameter L = 4;           // 与MATLAB一致
    parameter N_SAMPLES = 50;  // 较少样本便于对比
    
    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg         clk;
    reg         rst_n;
    
    reg  signed [15:0] x_real_in;
    reg  signed [15:0] x_imag_in;
    reg  signed [15:0] d_real_in;
    reg  signed [15:0] d_imag_in;
    reg         valid_i;
    
    reg  signed [15:0] mu;
    reg         freeze;
    
    wire signed [15:0] y_real_out;
    wire signed [15:0] y_imag_out;
    wire signed [15:0] e_real_out;
    wire signed [15:0] e_imag_out;
    wire        valid_o;
    
    // 扁平化权重输出
    wire [16*L-1:0] w_real_dbg_flat;
    wire [16*L-1:0] w_imag_dbg_flat;
    
    // 从扁平化向量提取权重(便于测试验证)
    wire signed [15:0] w_real_dbg [0:L-1];
    wire signed [15:0] w_imag_dbg [0:L-1];
    
    genvar gi;
    generate
        for (gi = 0; gi < L; gi = gi + 1) begin : unpack_w
            assign w_real_dbg[gi] = w_real_dbg_flat[16*gi +: 16];
            assign w_imag_dbg[gi] = w_imag_dbg_flat[16*gi +: 16];
        end
    endgenerate
    
    //------------------------------------------------------------
    // DUT 实例化
    //------------------------------------------------------------
    lms_filter #(
        .L(L)
    ) uut (
        .clk            (clk),
        .rst_n          (rst_n),
        .x_real_in      (x_real_in),
        .x_imag_in      (x_imag_in),
        .d_real_in      (d_real_in),
        .d_imag_in      (d_imag_in),
        .valid_i        (valid_i),
        .mu             (mu),
        .freeze         (freeze),
        .y_real_out     (y_real_out),
        .y_imag_out     (y_imag_out),
        .e_real_out     (e_real_out),
        .e_imag_out     (e_imag_out),
        .valid_o        (valid_o),
        .w_real_dbg_flat(w_real_dbg_flat),
        .w_imag_dbg_flat(w_imag_dbg_flat)
    );
    
    //------------------------------------------------------------
    // 时钟生成
    //------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;
    
    //------------------------------------------------------------
    // 预定义输入序列 (确定性，可在MATLAB复现)
    // 使用简单的正弦序列: x[n] = 0.5*sin(2*pi*n/16)
    //------------------------------------------------------------
    reg signed [15:0] x_sequence [0:N_SAMPLES-1];
    
    // 目标系统 h = [0.5, 0.25, 0.125, 0.0625]
    reg signed [15:0] h_real [0:L-1];
    reg signed [15:0] x_delay [0:L-1];
    
    integer sample_count;
    integer i;
    
    //------------------------------------------------------------
    // 辅助任务
    //------------------------------------------------------------
    task wait_for_output;
        integer timeout;
        begin
            timeout = 0;
            while (!valid_o && timeout < 200) begin
                @(posedge clk);
                timeout = timeout + 1;
            end
        end
    endtask
    
    // 计算期望输出
    task calc_desired;
        output signed [15:0] d_out;
        reg signed [39:0] acc;
        integer k;
        begin
            acc = 0;
            for (k = 0; k < L; k = k + 1) begin
                acc = acc + h_real[k] * x_delay[k];
            end
            d_out = (acc + 40'sd8192) >>> 14;
        end
    endtask
    
    //------------------------------------------------------------
    // 主测试流程
    //------------------------------------------------------------
    reg signed [15:0] d_calc;
    
    initial begin
        $dumpfile("sim/lms_matlab_compare_wave.vcd");
        $dumpvars(0, tb_lms_matlab_compare);
        
        // 初始化输入序列 (正弦波, Q1.14)
        // sin values scaled by 0.5 * 16384 = 8192
        x_sequence[0]  = 16'sd0;
        x_sequence[1]  = 16'sd3196;   // sin(pi/8)*8192
        x_sequence[2]  = 16'sd5793;   // sin(pi/4)*8192
        x_sequence[3]  = 16'sd7568;   // sin(3pi/8)*8192
        x_sequence[4]  = 16'sd8192;   // sin(pi/2)*8192
        x_sequence[5]  = 16'sd7568;
        x_sequence[6]  = 16'sd5793;
        x_sequence[7]  = 16'sd3196;
        x_sequence[8]  = 16'sd0;
        x_sequence[9]  = -16'sd3196;
        x_sequence[10] = -16'sd5793;
        x_sequence[11] = -16'sd7568;
        x_sequence[12] = -16'sd8192;
        x_sequence[13] = -16'sd7568;
        x_sequence[14] = -16'sd5793;
        x_sequence[15] = -16'sd3196;
        // 重复周期
        for (i = 16; i < N_SAMPLES; i = i + 1) begin
            x_sequence[i] = x_sequence[i % 16];
        end
        
        // 目标系统
        h_real[0] = 16'sd8192;   // 0.5
        h_real[1] = 16'sd4096;   // 0.25
        h_real[2] = 16'sd2048;   // 0.125
        h_real[3] = 16'sd1024;   // 0.0625
        
        for (i = 0; i < L; i = i + 1) begin
            x_delay[i] = 0;
        end
        
        // 初始化
        rst_n = 0;
        valid_i = 0;
        freeze = 0;
        x_real_in = 0;
        x_imag_in = 0;
        d_real_in = 0;
        d_imag_in = 0;
        mu = 16'sd3277;  // μ = 0.1
        
        #20;
        rst_n = 1;
        #20;
        
        $display("============================================");
        $display("    MATLAB Comparison Test");
        $display("    L = %0d, N = %0d, mu = 0.1", L, N_SAMPLES);
        $display("============================================");
        $display("");
        $display("Target: h = [0.5, 0.25, 0.125, 0.0625]");
        $display("");
        $display("--- Data for MATLAB comparison ---");
        $display("n, x, d, y, e, w0, w1, w2, w3");
        
        for (sample_count = 0; sample_count < N_SAMPLES; sample_count = sample_count + 1) begin
            // 获取输入
            x_real_in = x_sequence[sample_count];
            x_imag_in = 16'sd0;
            
            // 更新延迟线
            for (i = L-1; i > 0; i = i - 1) begin
                x_delay[i] = x_delay[i-1];
            end
            x_delay[0] = x_real_in;
            
            // 计算期望输出
            calc_desired(d_calc);
            d_real_in = d_calc;
            d_imag_in = 16'sd0;
            
            // 发送输入
            @(posedge clk);
            valid_i = 1;
            @(posedge clk);
            valid_i = 0;
            
            wait_for_output();
            
            // 输出CSV格式数据
            $display("%3d, %6d, %6d, %6d, %6d, %6d, %6d, %6d, %6d",
                     sample_count, x_real_in, d_real_in, 
                     y_real_out, e_real_out,
                     w_real_dbg[0], w_real_dbg[1], w_real_dbg[2], w_real_dbg[3]);
        end
        
        $display("");
        $display("--- Final Results ---");
        $display("Final weights: [%d, %d, %d, %d]",
                 w_real_dbg[0], w_real_dbg[1], w_real_dbg[2], w_real_dbg[3]);
        $display("Target:        [%d, %d, %d, %d]",
                 h_real[0], h_real[1], h_real[2], h_real[3]);
        $display("Difference:    [%d, %d, %d, %d]",
                 w_real_dbg[0]-h_real[0], w_real_dbg[1]-h_real[1],
                 w_real_dbg[2]-h_real[2], w_real_dbg[3]-h_real[3]);
        
        $display("\n============================================");
        
        #100;
        $finish;
    end

endmodule
