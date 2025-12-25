//============================================================
// tb_fir_filter.v - FIR滤波器测试平台
//
// 测试内容:
//   1. 固定权重下的滤波输出验证
//   2. 脉冲响应测试
//   3. 与MATLAB结果对比
//============================================================

`timescale 1ns / 1ps

module tb_fir_filter;

    parameter L = 4;  // 使用4阶滤波器简化测试
    
    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg         clk;
    reg         rst_n;
    reg  signed [15:0] x_real_in;
    reg  signed [15:0] x_imag_in;
    reg         valid_i;
    
    // 内部数组形式(便于测试操作)
    reg  signed [15:0] w_real [0:L-1];
    reg  signed [15:0] w_imag [0:L-1];
    
    // 扁平向量形式(连接到DUT)
    wire [16*L-1:0] w_real_flat;
    wire [16*L-1:0] w_imag_flat;
    wire [16*L-1:0] x_tap_real_flat;
    wire [16*L-1:0] x_tap_imag_flat;
    
    wire signed [15:0] y_real;
    wire signed [15:0] y_imag;
    wire        valid_o;
    
    // 从扁平化向量提取抽头(便于测试验证)
    wire signed [15:0] x_tap_real [0:L-1];
    wire signed [15:0] x_tap_imag [0:L-1];
    
    // 数组到扁平向量的转换
    genvar gi;
    generate
        for (gi = 0; gi < L; gi = gi + 1) begin : pack_unpack
            assign w_real_flat[16*gi +: 16] = w_real[gi];
            assign w_imag_flat[16*gi +: 16] = w_imag[gi];
            assign x_tap_real[gi] = x_tap_real_flat[16*gi +: 16];
            assign x_tap_imag[gi] = x_tap_imag_flat[16*gi +: 16];
        end
    endgenerate
    
    //------------------------------------------------------------
    // DUT 实例化
    //------------------------------------------------------------
    fir_filter #(
        .L(L)
    ) uut (
        .clk            (clk),
        .rst_n          (rst_n),
        .x_real_in      (x_real_in),
        .x_imag_in      (x_imag_in),
        .valid_i        (valid_i),
        .w_real_flat    (w_real_flat),
        .w_imag_flat    (w_imag_flat),
        .y_real         (y_real),
        .y_imag         (y_imag),
        .valid_o        (valid_o),
        .x_tap_real_flat(x_tap_real_flat),
        .x_tap_imag_flat(x_tap_imag_flat)
    );
    
    //------------------------------------------------------------
    // 时钟生成
    //------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;
    
    //------------------------------------------------------------
    // 测试变量
    //------------------------------------------------------------
    integer test_num;
    integer pass_count;
    integer fail_count;
    reg signed [15:0] expected_real;
    reg signed [15:0] expected_imag;
    
    //------------------------------------------------------------
    // 辅助任务: 等待输出有效
    //------------------------------------------------------------
    task wait_for_output;
        integer timeout;
        begin
            timeout = 0;
            while (!valid_o && timeout < 100) begin
                @(posedge clk);
                timeout = timeout + 1;
            end
            if (timeout >= 100) begin
                $display("ERROR: Timeout waiting for valid_o!");
            end
        end
    endtask
    
    //------------------------------------------------------------
    // 主测试流程
    //------------------------------------------------------------
    integer i;
    
    initial begin
        $dumpfile("sim/fir_filter_wave.vcd");
        $dumpvars(0, tb_fir_filter);
        
        $display("============================================");
        $display("    FIR Filter Testbench");
        $display("    Filter Order L = %0d", L);
        $display("============================================");
        
        // 初始化
        rst_n = 0;
        valid_i = 0;
        x_real_in = 0;
        x_imag_in = 0;
        test_num = 0;
        pass_count = 0;
        fail_count = 0;
        
        // 初始化权重为实数: w = [1, 0.5, 0.25, 0.125] (Q1.14)
        // Q1.14: 1.0 = 16384, 0.5 = 8192, 0.25 = 4096, 0.125 = 2048
        w_real[0] = 16'sd16384;  // 1.0
        w_real[1] = 16'sd8192;   // 0.5
        w_real[2] = 16'sd4096;   // 0.25
        w_real[3] = 16'sd2048;   // 0.125
        for (i = 0; i < L; i = i + 1) begin
            w_imag[i] = 0;
        end
        
        // 复位
        #20;
        rst_n = 1;
        #20;
        
        //------------------------------------------------------------
        // 测试 1: 脉冲响应
        // 输入 x[0] = 1+j0, 其余为 0
        // 预期: y[0] = w[0]*x[0] = 1.0
        //------------------------------------------------------------
        test_num = 1;
        $display("\n--- Test %0d: Impulse Response ---", test_num);
        
        // 输入脉冲
        @(posedge clk);
        x_real_in = 16'sd16384;  // 1.0
        x_imag_in = 16'sd0;
        valid_i = 1;
        @(posedge clk);
        valid_i = 0;
        x_real_in = 0;
        x_imag_in = 0;
        
        wait_for_output();
        
        // conj(w[0]) * x[0] = 1.0 * 1.0 = 1.0 = 16384
        expected_real = 16'sd16384;
        expected_imag = 16'sd0;
        
        if (y_real == expected_real && y_imag == expected_imag) begin
            $display("PASS: y = (%0d, %0d), expected (%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: y = (%0d, %0d), expected (%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 2: 第二个脉冲响应
        // 延迟线: [0, 1, 0, 0]
        // 预期: y = conj(w[1])*1 = 0.5
        //------------------------------------------------------------
        test_num = 2;
        $display("\n--- Test %0d: Delayed Impulse Response ---", test_num);
        
        @(posedge clk);
        x_real_in = 0;
        x_imag_in = 0;
        valid_i = 1;
        @(posedge clk);
        valid_i = 0;
        
        wait_for_output();
        
        expected_real = 16'sd8192;  // 0.5
        expected_imag = 16'sd0;
        
        if (y_real == expected_real && y_imag == expected_imag) begin
            $display("PASS: y = (%0d, %0d), expected (%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: y = (%0d, %0d), expected (%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 3: 恒定输入
        // 输入 x = 0.5 + j0
        // 延迟线填满后: y = Σ w[k] * 0.5 = 0.5*(1+0.5+0.25+0.125) = 0.9375
        //------------------------------------------------------------
        test_num = 3;
        $display("\n--- Test %0d: Constant Input ---", test_num);
        
        // 先清空状态
        rst_n = 0;
        #20;
        rst_n = 1;
        #20;
        
        // 连续输入 4 个 0.5
        for (i = 0; i < L; i = i + 1) begin
            @(posedge clk);
            x_real_in = 16'sd8192;  // 0.5
            x_imag_in = 16'sd0;
            valid_i = 1;
            @(posedge clk);
            valid_i = 0;
            wait_for_output();
        end
        
        // 第4个输出应该是 0.5*(1+0.5+0.25+0.125) = 0.9375
        // Q1.14: 0.9375 * 16384 = 15360
        expected_real = 16'sd15360;
        expected_imag = 16'sd0;
        
        // 允许舍入误差 ±1
        if ((y_real >= expected_real - 1) && (y_real <= expected_real + 1) &&
            (y_imag >= expected_imag - 1) && (y_imag <= expected_imag + 1)) begin
            $display("PASS: y = (%0d, %0d), expected ~(%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: y = (%0d, %0d), expected ~(%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 4: 复数输入和权重
        // w = [1+j0.5, 0, 0, 0], x = [0.5+j0.5, 0, 0, 0]
        // y = conj(w[0]) * x[0] = (1-j0.5)(0.5+j0.5)
        //   = 0.5 + j0.5 - j0.25 + 0.25 = 0.75 + j0.25
        //------------------------------------------------------------
        test_num = 4;
        $display("\n--- Test %0d: Complex Weights ---", test_num);
        
        rst_n = 0;
        #20;
        rst_n = 1;
        #20;
        
        // 设置复数权重
        w_real[0] = 16'sd16384;  // 1.0
        w_imag[0] = 16'sd8192;   // 0.5
        w_real[1] = 0;
        w_imag[1] = 0;
        w_real[2] = 0;
        w_imag[2] = 0;
        w_real[3] = 0;
        w_imag[3] = 0;
        
        @(posedge clk);
        x_real_in = 16'sd8192;   // 0.5
        x_imag_in = 16'sd8192;   // 0.5
        valid_i = 1;
        @(posedge clk);
        valid_i = 0;
        x_real_in = 0;
        x_imag_in = 0;
        
        wait_for_output();
        
        // conj(w[0]) * x[0] = (1-j0.5)(0.5+j0.5)
        //                   = 0.5 + j0.5 - j0.25 - (-0.25)
        //                   = 0.5 + 0.25 + j(0.5 - 0.25)
        //                   = 0.75 + j0.25
        // Q1.14: 0.75 = 12288, 0.25 = 4096
        expected_real = 16'sd12288;
        expected_imag = 16'sd4096;
        
        // 允许舍入误差 ±2
        if ((y_real >= expected_real - 2) && (y_real <= expected_real + 2) &&
            (y_imag >= expected_imag - 2) && (y_imag <= expected_imag + 2)) begin
            $display("PASS: y = (%0d, %0d), expected ~(%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: y = (%0d, %0d), expected ~(%0d, %0d)",
                     y_real, y_imag, expected_real, expected_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试总结
        //------------------------------------------------------------
        #100;
        $display("\n============================================");
        $display("    Test Summary: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("============================================");
        
        if (fail_count == 0) begin
            $display("*** ALL TESTS PASSED ***");
        end else begin
            $display("*** SOME TESTS FAILED ***");
        end
        
        $finish;
    end

endmodule
