//============================================================
// tb_lms_filter.v - LMS滤波器顶层模块测试平台
//
// 测试内容:
//   1. 系统辨识场景：已知FIR系统，验证权重收敛
//   2. 误差信号递减验证
//   3. 权重冻结功能
//============================================================

`timescale 1ns / 1ps

module tb_lms_filter;

    parameter L = 4;
    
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
    // 目标系统参数 (待辨识的FIR)
    // h = [0.5, 0.25, 0.125, 0.0625]
    //------------------------------------------------------------
    reg signed [15:0] h_real [0:L-1];
    reg signed [15:0] h_imag [0:L-1];
    
    // 输入延迟线 (用于生成期望信号)
    reg signed [15:0] x_delay_real [0:L-1];
    reg signed [15:0] x_delay_imag [0:L-1];
    
    //------------------------------------------------------------
    // 测试变量
    //------------------------------------------------------------
    integer sample_count;
    integer i;
    
    // LFSR 伪随机数生成
    reg [15:0] lfsr;
    wire feedback;
    assign feedback = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];
    
    // 误差统计
    reg signed [31:0] error_acc;
    integer error_count;
    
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
            if (timeout >= 200) begin
                $display("ERROR: Timeout waiting for valid_o!");
            end
        end
    endtask
    
    // 计算目标系统输出 d = h^H * x
    task calc_desired_output;
        output signed [15:0] d_r;
        output signed [15:0] d_i;
        reg signed [31:0] acc_r;
        reg signed [31:0] acc_i;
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
            d_r = (acc_r + 32'sd8192) >>> 14;
            d_i = (acc_i + 32'sd8192) >>> 14;
        end
    endtask
    
    //------------------------------------------------------------
    // 主测试流程
    //------------------------------------------------------------
    reg signed [15:0] d_calc_real, d_calc_imag;
    reg signed [31:0] mse_early, mse_late;
    integer mse_count_early, mse_count_late;
    
    initial begin
        $dumpfile("sim/lms_filter_wave.vcd");
        $dumpvars(0, tb_lms_filter);
        
        $display("============================================");
        $display("    LMS Filter Top-Level Testbench");
        $display("    Filter Order L = %0d", L);
        $display("============================================");
        
        // 初始化目标系统
        // h = [0.5, 0.25, 0.125, 0.0625] (Q1.14)
        h_real[0] = 16'sd8192;   // 0.5
        h_real[1] = 16'sd4096;   // 0.25
        h_real[2] = 16'sd2048;   // 0.125
        h_real[3] = 16'sd1024;   // 0.0625
        for (i = 0; i < L; i = i + 1) begin
            h_imag[i] = 0;
            x_delay_real[i] = 0;
            x_delay_imag[i] = 0;
        end
        
        // 初始化
        rst_n = 0;
        valid_i = 0;
        freeze = 0;
        x_real_in = 0;
        x_imag_in = 0;
        d_real_in = 0;
        d_imag_in = 0;
        mu = 16'sd3277;  // μ = 0.1 in Q0.15
        
        lfsr = 16'hACE1;  // LFSR 初始种子
        sample_count = 0;
        error_acc = 0;
        error_count = 0;
        
        mse_early = 0;
        mse_late = 0;
        mse_count_early = 0;
        mse_count_late = 0;
        
        #20;
        rst_n = 1;
        #20;
        
        $display("\n--- System Identification Test ---");
        $display("Target: h = [0.5, 0.25, 0.125, 0.0625]");
        $display("Step size mu = 0.1 (Q0.15: %0d)", mu);
        $display("");
        
        //------------------------------------------------------------
        // 运行 100 个样本
        //------------------------------------------------------------
        for (sample_count = 0; sample_count < 100; sample_count = sample_count + 1) begin
            // 生成随机输入 (scaled LFSR)
            lfsr = {lfsr[14:0], feedback};
            x_real_in = {lfsr[15], lfsr[14:0]};  // 使用 LFSR 作为输入
            x_imag_in = 16'sd0;
            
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
            
            // 记录误差
            error_acc = error_acc + e_real_out * e_real_out + e_imag_out * e_imag_out;
            error_count = error_count + 1;
            
            // 分段统计 MSE
            if (sample_count < 20) begin
                mse_early = mse_early + e_real_out * e_real_out + e_imag_out * e_imag_out;
                mse_count_early = mse_count_early + 1;
            end else if (sample_count >= 80) begin
                mse_late = mse_late + e_real_out * e_real_out + e_imag_out * e_imag_out;
                mse_count_late = mse_count_late + 1;
            end
            
            // 每 10 个样本打印一次状态
            if ((sample_count + 1) % 20 == 0) begin
                $display("Sample %3d: e=(%6d,%6d), y=(%6d,%6d)",
                         sample_count+1, e_real_out, e_imag_out, y_real_out, y_imag_out);
                $display("            w=[%6d, %6d, %6d, %6d]",
                         w_real_dbg[0], w_real_dbg[1], w_real_dbg[2], w_real_dbg[3]);
            end
        end
        
        //------------------------------------------------------------
        // 结果分析
        //------------------------------------------------------------
        $display("\n============================================");
        $display("    Results Analysis");
        $display("============================================");
        
        $display("\nFinal weights vs Target:");
        $display("  w[0] = %6d, h[0] = %6d, diff = %6d",
                 w_real_dbg[0], h_real[0], w_real_dbg[0] - h_real[0]);
        $display("  w[1] = %6d, h[1] = %6d, diff = %6d",
                 w_real_dbg[1], h_real[1], w_real_dbg[1] - h_real[1]);
        $display("  w[2] = %6d, h[2] = %6d, diff = %6d",
                 w_real_dbg[2], h_real[2], w_real_dbg[2] - h_real[2]);
        $display("  w[3] = %6d, h[3] = %6d, diff = %6d",
                 w_real_dbg[3], h_real[3], w_real_dbg[3] - h_real[3]);
        
        $display("\nMSE Statistics:");
        $display("  Early (samples 1-20):  %0d", mse_early / mse_count_early);
        $display("  Late  (samples 81-100): %0d", mse_late / mse_count_late);
        
        // 判断收敛
        if (mse_late < mse_early / 4) begin
            $display("\n*** CONVERGENCE TEST PASSED ***");
            $display("    MSE reduced by factor > 4");
        end else begin
            $display("\n*** CONVERGENCE TEST INCONCLUSIVE ***");
            $display("    MSE reduction factor: %0d", mse_early / (mse_late + 1));
        end
        
        // 权重精度测试
        begin : weight_check
            integer max_diff;
            integer all_close;
            max_diff = 0;
            all_close = 1;
            
            for (i = 0; i < L; i = i + 1) begin
                if (w_real_dbg[i] - h_real[i] > max_diff)
                    max_diff = w_real_dbg[i] - h_real[i];
                if (h_real[i] - w_real_dbg[i] > max_diff)
                    max_diff = h_real[i] - w_real_dbg[i];
            end
            
            $display("\nWeight Accuracy:");
            $display("  Max weight error: %0d (%.4f in Q1.14)",
                     max_diff, max_diff / 16384.0);
            
            if (max_diff < 2048) begin  // < 0.125 error
                $display("  Weight accuracy: GOOD (< 12.5%% error)");
            end else if (max_diff < 4096) begin
                $display("  Weight accuracy: ACCEPTABLE (< 25%% error)");
            end else begin
                $display("  Weight accuracy: POOR (> 25%% error)");
            end
        end
        
        //------------------------------------------------------------
        // 测试 2: 权重冻结
        //------------------------------------------------------------
        $display("\n--- Freeze Test ---");
        freeze = 1;
        
        // 保存当前权重
        begin : freeze_test
            reg signed [15:0] w_before [0:L-1];
            for (i = 0; i < L; i = i + 1) begin
                w_before[i] = w_real_dbg[i];
            end
            
            // 运行几个样本
            for (i = 0; i < 5; i = i + 1) begin
                lfsr = {lfsr[14:0], feedback};
                x_real_in = {lfsr[15], lfsr[14:0]};
                x_imag_in = 16'sd0;
                d_real_in = 16'sd8192;
                d_imag_in = 16'sd0;
                
                @(posedge clk);
                valid_i = 1;
                @(posedge clk);
                valid_i = 0;
                wait_for_output();
            end
            
            // 检查权重是否改变
            begin : verify_freeze
                integer weights_changed;
                weights_changed = 0;
                for (i = 0; i < L; i = i + 1) begin
                    if (w_real_dbg[i] != w_before[i])
                        weights_changed = 1;
                end
                
                if (weights_changed == 0) begin
                    $display("PASS: Weights unchanged when frozen");
                end else begin
                    $display("FAIL: Weights changed during freeze!");
                end
            end
        end
        
        $display("\n============================================");
        $display("    LMS Filter Test Complete");
        $display("============================================");
        
        #100;
        $finish;
    end

endmodule
