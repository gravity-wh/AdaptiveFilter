//============================================================
// tb_lms_update.v - LMS权重更新模块测试平台
//
// 测试内容:
//   1. 单次权重更新验证
//   2. 多种步长测试
//   3. 复数误差处理
//============================================================

`timescale 1ns / 1ps

module tb_lms_update;

    parameter L = 4;
    
    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg         clk;
    reg         rst_n;
    reg         start;
    wire        done;
    wire        busy;
    
    reg  signed [15:0] e_real;
    reg  signed [15:0] e_imag;
    
    // 内部数组形式(便于测试操作)
    reg  signed [15:0] x_real [0:L-1];
    reg  signed [15:0] x_imag [0:L-1];
    reg  signed [15:0] mu;
    reg  signed [15:0] w_old_real [0:L-1];
    reg  signed [15:0] w_old_imag [0:L-1];
    
    // 扁平向量形式(连接到DUT)
    wire [16*L-1:0] x_real_flat;
    wire [16*L-1:0] x_imag_flat;
    wire [16*L-1:0] w_old_real_flat;
    wire [16*L-1:0] w_old_imag_flat;
    wire [16*L-1:0] w_new_real_flat;
    wire [16*L-1:0] w_new_imag_flat;
    
    // 从扁平化向量提取新权重(便于测试验证)
    wire signed [15:0] w_new_real [0:L-1];
    wire signed [15:0] w_new_imag [0:L-1];
    
    // 数组到扁平向量的转换
    genvar gi;
    generate
        for (gi = 0; gi < L; gi = gi + 1) begin : pack_unpack
            assign x_real_flat[16*gi +: 16] = x_real[gi];
            assign x_imag_flat[16*gi +: 16] = x_imag[gi];
            assign w_old_real_flat[16*gi +: 16] = w_old_real[gi];
            assign w_old_imag_flat[16*gi +: 16] = w_old_imag[gi];
            assign w_new_real[gi] = w_new_real_flat[16*gi +: 16];
            assign w_new_imag[gi] = w_new_imag_flat[16*gi +: 16];
        end
    endgenerate
    
    //------------------------------------------------------------
    // DUT 实例化
    //------------------------------------------------------------
    lms_update #(
        .L(L)
    ) uut (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start),
        .done           (done),
        .busy           (busy),
        .e_real         (e_real),
        .e_imag         (e_imag),
        .x_real_flat    (x_real_flat),
        .x_imag_flat    (x_imag_flat),
        .mu             (mu),
        .w_old_real_flat(w_old_real_flat),
        .w_old_imag_flat(w_old_imag_flat),
        .w_new_real_flat(w_new_real_flat),
        .w_new_imag_flat(w_new_imag_flat)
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
    integer i;
    
    reg signed [31:0] expected_delta_real;
    reg signed [31:0] expected_delta_imag;
    reg signed [15:0] expected_w_real;
    reg signed [15:0] expected_w_imag;
    
    //------------------------------------------------------------
    // 辅助任务
    //------------------------------------------------------------
    task wait_for_done;
        integer timeout;
        begin
            timeout = 0;
            while (!done && timeout < 100) begin
                @(posedge clk);
                timeout = timeout + 1;
            end
            if (timeout >= 100) begin
                $display("ERROR: Timeout waiting for done!");
            end
        end
    endtask
    
    //------------------------------------------------------------
    // 主测试流程
    //------------------------------------------------------------
    initial begin
        $dumpfile("sim/lms_update_wave.vcd");
        $dumpvars(0, tb_lms_update);
        
        $display("============================================");
        $display("    LMS Update Testbench");
        $display("    Number of Taps L = %0d", L);
        $display("============================================");
        
        // 初始化
        rst_n = 0;
        start = 0;
        test_num = 0;
        pass_count = 0;
        fail_count = 0;
        
        e_real = 0;
        e_imag = 0;
        mu = 0;
        
        for (i = 0; i < L; i = i + 1) begin
            x_real[i] = 0;
            x_imag[i] = 0;
            w_old_real[i] = 0;
            w_old_imag[i] = 0;
        end
        
        #20;
        rst_n = 1;
        #20;
        
        //------------------------------------------------------------
        // 测试 1: 基本更新
        // e = 1.0 + j0, x[0] = 1.0 + j0, μ = 0.5
        // w_new[0] = w_old[0] + μ * conj(e) * x[0]
        //          = 0 + 0.5 * 1.0 * 1.0 = 0.5
        //------------------------------------------------------------
        test_num = 1;
        $display("\n--- Test %0d: Basic Update ---", test_num);
        
        e_real = 16'sd16384;    // 1.0
        e_imag = 16'sd0;
        mu = 16'sd16384;        // 0.5 in Q0.15 (0.5 * 32768 = 16384)
        
        x_real[0] = 16'sd16384; // 1.0
        x_imag[0] = 16'sd0;
        w_old_real[0] = 16'sd0;
        w_old_imag[0] = 16'sd0;
        
        for (i = 1; i < L; i = i + 1) begin
            x_real[i] = 0;
            x_imag[i] = 0;
            w_old_real[i] = 0;
            w_old_imag[i] = 0;
        end
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait_for_done();
        
        // w_new[0] = 0 + 0.5 * 1.0 * 1.0 = 0.5 = 8192 in Q1.14
        expected_w_real = 16'sd8192;
        expected_w_imag = 16'sd0;
        
        // 允许舍入误差
        if ((w_new_real[0] >= expected_w_real - 2) && (w_new_real[0] <= expected_w_real + 2) &&
            (w_new_imag[0] >= expected_w_imag - 2) && (w_new_imag[0] <= expected_w_imag + 2)) begin
            $display("PASS: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 2: 复数误差更新
        // e = 0.5 + j0.5, x[0] = 1.0 + j0, μ = 0.25 (Q0.15: 8192)
        // conj(e) = 0.5 - j0.5
        // μ * conj(e) = 0.125 - j0.125
        // delta = (0.125 - j0.125)(1 + j0) = 0.125 - j0.125
        // w_new = w_old + delta = 0.125 - j0.125
        //------------------------------------------------------------
        test_num = 2;
        $display("\n--- Test %0d: Complex Error Update ---", test_num);
        
        e_real = 16'sd8192;     // 0.5
        e_imag = 16'sd8192;     // 0.5
        mu = 16'sd8192;         // 0.25 in Q0.15
        
        x_real[0] = 16'sd16384; // 1.0
        x_imag[0] = 16'sd0;
        w_old_real[0] = 16'sd0;
        w_old_imag[0] = 16'sd0;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait_for_done();
        
        // μ * conj(e) = 0.25 * (0.5 - j0.5) = 0.125 - j0.125
        // delta = (0.125 - j0.125)(1 + j0) = 0.125 - j0.125
        // Q1.14: 0.125 = 2048
        expected_w_real = 16'sd2048;
        expected_w_imag = -16'sd2048;
        
        if ((w_new_real[0] >= expected_w_real - 10) && (w_new_real[0] <= expected_w_real + 10) &&
            (w_new_imag[0] >= expected_w_imag - 10) && (w_new_imag[0] <= expected_w_imag + 10)) begin
            $display("PASS: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 3: 累积更新
        // 在现有权重基础上继续更新
        //------------------------------------------------------------
        test_num = 3;
        $display("\n--- Test %0d: Cumulative Update ---", test_num);
        
        w_old_real[0] = 16'sd4096;   // 0.25
        w_old_imag[0] = 16'sd0;
        
        e_real = 16'sd8192;     // 0.5
        e_imag = 16'sd0;
        mu = 16'sd16384;        // 0.5 in Q0.15
        
        x_real[0] = 16'sd8192;  // 0.5
        x_imag[0] = 16'sd0;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait_for_done();
        
        // delta = 0.5 * 0.5 * 0.5 = 0.125 = 2048
        // w_new = 4096 + 2048 = 6144 = 0.375
        expected_w_real = 16'sd6144;
        expected_w_imag = 16'sd0;
        
        if ((w_new_real[0] >= expected_w_real - 10) && (w_new_real[0] <= expected_w_real + 10) &&
            (w_new_imag[0] >= expected_w_imag - 10) && (w_new_imag[0] <= expected_w_imag + 10)) begin
            $display("PASS: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: w_new[0] = (%0d, %0d), expected ~(%0d, %0d)",
                     w_new_real[0], w_new_imag[0], expected_w_real, expected_w_imag);
            fail_count = fail_count + 1;
        end
        
        //------------------------------------------------------------
        // 测试 4: 多抽头更新
        //------------------------------------------------------------
        test_num = 4;
        $display("\n--- Test %0d: Multi-Tap Update ---", test_num);
        
        e_real = 16'sd16384;    // 1.0
        e_imag = 16'sd0;
        mu = 16'sd3277;         // 0.1 in Q0.15 (0.1 * 32768 ≈ 3277)
        
        for (i = 0; i < L; i = i + 1) begin
            x_real[i] = 16'sd16384;  // 1.0
            x_imag[i] = 16'sd0;
            w_old_real[i] = 16'sd0;
            w_old_imag[i] = 16'sd0;
        end
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait_for_done();
        
        // delta = 0.1 * 1.0 * 1.0 = 0.1 ≈ 1638 in Q1.14
        expected_w_real = 16'sd1638;
        expected_w_imag = 16'sd0;
        
        // 检查所有抽头是否更新一致
        begin : check_taps
            integer all_pass;
            all_pass = 1;
            for (i = 0; i < L; i = i + 1) begin
                if (!((w_new_real[i] >= expected_w_real - 20) && (w_new_real[i] <= expected_w_real + 20))) begin
                    all_pass = 0;
                    $display("  Tap[%0d] FAIL: (%0d, %0d), expected ~(%0d, %0d)",
                             i, w_new_real[i], w_new_imag[i], expected_w_real, expected_w_imag);
                end else begin
                    $display("  Tap[%0d] OK: (%0d, %0d)", i, w_new_real[i], w_new_imag[i]);
                end
            end
            if (all_pass) begin
                $display("PASS: All taps updated correctly");
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL: Some taps incorrect");
                fail_count = fail_count + 1;
            end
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
