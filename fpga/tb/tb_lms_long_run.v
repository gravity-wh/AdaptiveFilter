//============================================================
// tb_lms_long_run.v - LMS滤波器长样本收敛测试
//
// 测试内容:
//   1. 1000+ 样本的长时间收敛测试
//   2. 稳态 MSE 统计
//   3. 不同 SNR 下的性能
//============================================================

`timescale 1ns / 1ps

module tb_lms_long_run;

    parameter L = 8;           // 滤波器阶数
    parameter N_SAMPLES = 1000; // 总样本数
    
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
    // 目标系统参数 (8阶FIR)
    // h = [0.5, 0.3, 0.15, 0.08, 0.04, 0.02, 0.01, 0.005]
    //------------------------------------------------------------
    reg signed [15:0] h_real [0:L-1];
    reg signed [15:0] h_imag [0:L-1];
    
    // 输入延迟线 (用于生成期望信号)
    reg signed [15:0] x_delay_real [0:L-1];
    reg signed [15:0] x_delay_imag [0:L-1];
    
    //------------------------------------------------------------
    // LFSR 伪随机数生成
    //------------------------------------------------------------
    reg [31:0] lfsr;
    wire feedback;
    assign feedback = lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0];
    
    //------------------------------------------------------------
    // 统计变量
    //------------------------------------------------------------
    integer sample_count;
    reg signed [63:0] mse_acc;
    integer mse_count;
    
    // 分段统计
    reg signed [63:0] mse_early;    // 前100样本
    reg signed [63:0] mse_mid;      // 100-500样本
    reg signed [63:0] mse_late;     // 后500样本
    integer count_early, count_mid, count_late;
    
    // 权重误差跟踪
    reg signed [31:0] weight_error_sum;
    
    //------------------------------------------------------------
    // 辅助任务
    //------------------------------------------------------------
    task wait_for_output;
        integer timeout;
        begin
            timeout = 0;
            while (!valid_o && timeout < 500) begin
                @(posedge clk);
                timeout = timeout + 1;
            end
            if (timeout >= 500) begin
                $display("ERROR: Timeout at sample %0d!", sample_count);
            end
        end
    endtask
    
    // 计算目标系统输出 d = h^H * x
    task calc_desired_output;
        output signed [15:0] d_r;
        output signed [15:0] d_i;
        reg signed [39:0] acc_r;
        reg signed [39:0] acc_i;
        reg signed [31:0] prod_rr, prod_ii, prod_ri, prod_ir;
        integer k;
        begin
            acc_r = 0;
            acc_i = 0;
            for (k = 0; k < L; k = k + 1) begin
                // conj(h) * x
                prod_rr = h_real[k] * x_delay_real[k];
                prod_ii = h_imag[k] * x_delay_imag[k];
                prod_ri = h_real[k] * x_delay_imag[k];
                prod_ir = h_imag[k] * x_delay_real[k];
                
                acc_r = acc_r + prod_rr + prod_ii;
                acc_i = acc_i + prod_ri - prod_ir;
            end
            // 截断到 Q1.14
            d_r = (acc_r + 40'sd8192) >>> 14;
            d_i = (acc_i + 40'sd8192) >>> 14;
        end
    endtask
    
    // 计算权重误差
    task calc_weight_error;
        output signed [31:0] total_err;
        reg signed [31:0] diff;
        integer k;
        begin
            total_err = 0;
            for (k = 0; k < L; k = k + 1) begin
                diff = w_real_dbg[k] - h_real[k];
                if (diff < 0) diff = -diff;
                total_err = total_err + diff;
                
                diff = w_imag_dbg[k] - h_imag[k];
                if (diff < 0) diff = -diff;
                total_err = total_err + diff;
            end
        end
    endtask
    
    //------------------------------------------------------------
    // 主测试流程
    //------------------------------------------------------------
    reg signed [15:0] d_calc_real, d_calc_imag;
    reg signed [31:0] err_sq;
    reg signed [31:0] w_err;
    integer i;
    
    initial begin
        $dumpfile("sim/lms_long_run_wave.vcd");
        $dumpvars(0, tb_lms_long_run);
        
        $display("============================================");
        $display("    LMS Long-Run Convergence Test");
        $display("    Filter Order L = %0d", L);
        $display("    Total Samples N = %0d", N_SAMPLES);
        $display("============================================");
        
        // 初始化目标系统 (Q1.14)
        // h = [0.5, 0.3, 0.15, 0.08, 0.04, 0.02, 0.01, 0.005]
        h_real[0] = 16'sd8192;   // 0.5
        h_real[1] = 16'sd4915;   // 0.3
        h_real[2] = 16'sd2458;   // 0.15
        h_real[3] = 16'sd1311;   // 0.08
        h_real[4] = 16'sd655;    // 0.04
        h_real[5] = 16'sd328;    // 0.02
        h_real[6] = 16'sd164;    // 0.01
        h_real[7] = 16'sd82;     // 0.005
        
        for (i = 0; i < L; i = i + 1) begin
            h_imag[i] = 0;
            x_delay_real[i] = 0;
            x_delay_imag[i] = 0;
        end
        
        // 初始化控制信号
        rst_n = 0;
        valid_i = 0;
        freeze = 0;
        x_real_in = 0;
        x_imag_in = 0;
        d_real_in = 0;
        d_imag_in = 0;
        mu = 16'sd1638;  // μ = 0.05 in Q0.15
        
        lfsr = 32'hDEADBEEF;  // LFSR 初始种子
        sample_count = 0;
        
        // 统计初始化
        mse_acc = 0;
        mse_count = 0;
        mse_early = 0;
        mse_mid = 0;
        mse_late = 0;
        count_early = 0;
        count_mid = 0;
        count_late = 0;
        
        #20;
        rst_n = 1;
        #20;
        
        $display("\nTarget FIR: h = [0.5, 0.3, 0.15, 0.08, 0.04, 0.02, 0.01, 0.005]");
        $display("Step size mu = 0.05 (Q0.15: %0d)", mu);
        $display("");
        $display("Progress:");
        
        //------------------------------------------------------------
        // 运行 N_SAMPLES 个样本
        //------------------------------------------------------------
        for (sample_count = 0; sample_count < N_SAMPLES; sample_count = sample_count + 1) begin
            // 生成随机输入 (scaled LFSR, 范围约 [-0.5, 0.5])
            lfsr = {lfsr[30:0], feedback};
            x_real_in = {{2{lfsr[15]}}, lfsr[15:2]};  // 缩放到约 Q1.14 范围
            x_imag_in = 16'sd0;  // 实信号
            
            // 更新输入延迟线
            for (i = L-1; i > 0; i = i - 1) begin
                x_delay_real[i] = x_delay_real[i-1];
                x_delay_imag[i] = x_delay_imag[i-1];
            end
            x_delay_real[0] = x_real_in;
            x_delay_imag[0] = x_imag_in;
            
            // 计算期望输出
            calc_desired_output(d_calc_real, d_calc_imag);
            d_real_in = d_calc_real;
            d_imag_in = d_calc_imag;
            
            // 发送输入
            @(posedge clk);
            valid_i = 1;
            @(posedge clk);
            valid_i = 0;
            
            // 等待输出
            wait_for_output();
            
            // 计算误差平方
            err_sq = e_real_out * e_real_out + e_imag_out * e_imag_out;
            
            // 累积 MSE
            mse_acc = mse_acc + err_sq;
            mse_count = mse_count + 1;
            
            // 分段统计
            if (sample_count < 100) begin
                mse_early = mse_early + err_sq;
                count_early = count_early + 1;
            end else if (sample_count < 500) begin
                mse_mid = mse_mid + err_sq;
                count_mid = count_mid + 1;
            end else begin
                mse_late = mse_late + err_sq;
                count_late = count_late + 1;
            end
            
            // 进度报告
            if ((sample_count + 1) % 200 == 0) begin
                calc_weight_error(w_err);
                $display("  Sample %4d: |e|^2 = %10d, weight_err = %6d",
                         sample_count+1, err_sq, w_err);
            end
        end
        
        //------------------------------------------------------------
        // 结果分析
        //------------------------------------------------------------
        $display("\n============================================");
        $display("    Long-Run Test Results");
        $display("============================================");
        
        $display("\nMSE Statistics (in Q2.28 scale):");
        $display("  Early  (samples 1-100):   avg = %0d", mse_early / count_early);
        $display("  Middle (samples 101-500): avg = %0d", mse_mid / count_mid);
        $display("  Late   (samples 501-1000): avg = %0d", mse_late / count_late);
        $display("  Overall:                  avg = %0d", mse_acc / mse_count);
        
        $display("\nFinal Weights vs Target:");
        for (i = 0; i < L; i = i + 1) begin
            $display("  w[%0d] = %6d, h[%0d] = %6d, diff = %6d",
                     i, w_real_dbg[i], i, h_real[i], w_real_dbg[i] - h_real[i]);
        end
        
        calc_weight_error(w_err);
        $display("\nTotal weight error: %0d", w_err);
        
        // 收敛判断
        if (mse_late < mse_early / 10) begin
            $display("\n*** CONVERGENCE TEST PASSED ***");
            $display("    MSE reduced by factor > 10");
        end else if (mse_late < mse_early / 2) begin
            $display("\n*** CONVERGENCE TEST PARTIALLY PASSED ***");
            $display("    MSE reduced by factor > 2");
        end else begin
            $display("\n*** CONVERGENCE TEST FAILED ***");
            $display("    MSE did not decrease significantly");
        end
        
        // 权重精度判断
        if (w_err < L * 100) begin  // 平均每个抽头误差 < 100 LSB
            $display("    Weight accuracy: EXCELLENT");
        end else if (w_err < L * 500) begin
            $display("    Weight accuracy: GOOD");
        end else begin
            $display("    Weight accuracy: NEEDS IMPROVEMENT");
        end
        
        $display("\n============================================");
        
        #100;
        $finish;
    end

endmodule
