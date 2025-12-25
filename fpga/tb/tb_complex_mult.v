//============================================================
// tb_complex_mult.v - 复数乘法器测试平台
//
// 功能: 验证 complex_mult 模块的正确性
// 输出: 生成 VCD 波形文件
//============================================================

`timescale 1ns / 1ps

module tb_complex_mult;

    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg         clk;
    reg         rst_n;
    
    reg  signed [15:0] a_real, a_imag;
    reg  signed [15:0] b_real, b_imag;
    reg                valid_i;
    
    wire signed [15:0] p_real, p_imag;
    wire               valid_o;
    
    //------------------------------------------------------------
    // 被测模块实例化
    //------------------------------------------------------------
    complex_mult uut (
        .clk     (clk),
        .rst_n   (rst_n),
        .a_real  (a_real),
        .a_imag  (a_imag),
        .b_real  (b_real),
        .b_imag  (b_imag),
        .valid_i (valid_i),
        .p_real  (p_real),
        .p_imag  (p_imag),
        .valid_o (valid_o)
    );
    
    //------------------------------------------------------------
    // 时钟生成: 100 MHz
    //------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;
    
    //------------------------------------------------------------
    // VCD 波形输出
    //------------------------------------------------------------
    initial begin
        $dumpfile("sim/complex_mult_wave.vcd");
        $dumpvars(0, tb_complex_mult);
    end
    
    //------------------------------------------------------------
    // 测试向量
    //------------------------------------------------------------
    // Q1.14 格式: 1.0 = 16384 (0x4000)
    //            0.5 = 8192  (0x2000)
    //           -1.0 = -16384 (0xC000)
    
    localparam signed [15:0] ONE      = 16'sd16384;  // 1.0 in Q1.14
    localparam signed [15:0] HALF     = 16'sd8192;   // 0.5
    localparam signed [15:0] QUARTER  = 16'sd4096;   // 0.25
    localparam signed [15:0] NEG_HALF = -16'sd8192;  // -0.5
    
    integer i;
    integer error_count;
    
    // 预期结果 (手算)
    reg signed [15:0] exp_real, exp_imag;
    
    initial begin
        // 初始化
        rst_n   = 0;
        a_real  = 0;
        a_imag  = 0;
        b_real  = 0;
        b_imag  = 0;
        valid_i = 0;
        error_count = 0;
        
        // 复位
        #20;
        rst_n = 1;
        #10;
        
        $display("");
        $display("============================================");
        $display(" Complex Multiplier Test");
        $display(" Format: Q1.14 (1 sign, 1 int, 14 frac)");
        $display("============================================");
        $display("");
        
        //--------------------------------------------------------
        // Test 1: (0.5 + j*0.5) * (0.5 + j*0.5) = j*0.5
        //         = (0.25 - 0.25) + j(0.25 + 0.25) = 0 + j*0.5
        //--------------------------------------------------------
        @(posedge clk);
        a_real  = HALF;     // 0.5
        a_imag  = HALF;     // 0.5
        b_real  = HALF;     // 0.5
        b_imag  = HALF;     // 0.5
        valid_i = 1;
        exp_real = 0;
        exp_imag = HALF;
        
        $display("Test 1: (0.5 + j*0.5) * (0.5 + j*0.5)");
        $display("  Expected: 0 + j*0.5");
        
        @(posedge clk);
        valid_i = 0;
        
        // 等待流水线输出 (2 级)
        repeat(2) @(posedge clk);
        
        check_result(1, exp_real, exp_imag, p_real, p_imag, error_count);
        
        //--------------------------------------------------------
        // Test 2: (1.0 + j*0) * (0.5 + j*0.25) = 0.5 + j*0.25
        //--------------------------------------------------------
        @(posedge clk);
        a_real  = ONE;      // 1.0
        a_imag  = 0;        // 0
        b_real  = HALF;     // 0.5
        b_imag  = QUARTER;  // 0.25
        valid_i = 1;
        exp_real = HALF;
        exp_imag = QUARTER;
        
        $display("");
        $display("Test 2: (1.0 + j*0) * (0.5 + j*0.25)");
        $display("  Expected: 0.5 + j*0.25");
        
        @(posedge clk);
        valid_i = 0;
        
        repeat(2) @(posedge clk);
        
        check_result(2, exp_real, exp_imag, p_real, p_imag, error_count);
        
        //--------------------------------------------------------
        // Test 3: (0 + j*1.0) * (0 + j*1.0) = -1.0 + j*0
        //         注意: 1.0 * 1.0 = 1.0, 但 Q1.14 最大正数 ≈ 1.999
        //         这里用 0.5 代替避免溢出
        //         (0 + j*0.5) * (0 + j*0.5) = -0.25 + j*0
        //--------------------------------------------------------
        @(posedge clk);
        a_real  = 0;
        a_imag  = HALF;     // 0.5
        b_real  = 0;
        b_imag  = HALF;     // 0.5
        valid_i = 1;
        exp_real = -QUARTER; // -0.25
        exp_imag = 0;
        
        $display("");
        $display("Test 3: (0 + j*0.5) * (0 + j*0.5)");
        $display("  Expected: -0.25 + j*0");
        
        @(posedge clk);
        valid_i = 0;
        
        repeat(2) @(posedge clk);
        
        check_result(3, exp_real, exp_imag, p_real, p_imag, error_count);
        
        //--------------------------------------------------------
        // Test 4: (0.5 - j*0.5) * (0.5 + j*0.5) = 0.5
        //         = (0.25 + 0.25) + j(0.25 - 0.25) = 0.5 + j*0
        //--------------------------------------------------------
        @(posedge clk);
        a_real  = HALF;     // 0.5
        a_imag  = NEG_HALF; // -0.5
        b_real  = HALF;     // 0.5
        b_imag  = HALF;     // 0.5
        valid_i = 1;
        exp_real = HALF;    // 0.5
        exp_imag = 0;
        
        $display("");
        $display("Test 4: (0.5 - j*0.5) * (0.5 + j*0.5)");
        $display("  Expected: 0.5 + j*0");
        
        @(posedge clk);
        valid_i = 0;
        
        repeat(2) @(posedge clk);
        
        check_result(4, exp_real, exp_imag, p_real, p_imag, error_count);
        
        //--------------------------------------------------------
        // 测试完成
        //--------------------------------------------------------
        #50;
        $display("");
        $display("============================================");
        if (error_count == 0) begin
            $display(" ALL TESTS PASSED!");
        end else begin
            $display(" FAILED: %0d errors", error_count);
        end
        $display("============================================");
        $display("");
        
        $finish;
    end
    
    //------------------------------------------------------------
    // 结果检查任务
    //------------------------------------------------------------
    task check_result;
        input integer test_num;
        input signed [15:0] exp_r, exp_i;
        input signed [15:0] got_r, got_i;
        inout integer err_cnt;
        
        reg signed [15:0] diff_r, diff_i;
        begin
            diff_r = got_r - exp_r;
            diff_i = got_i - exp_i;
            
            // 允许 ±1 LSB 误差 (舍入)
            if ((diff_r > 1 || diff_r < -1) || (diff_i > 1 || diff_i < -1)) begin
                $display("  [FAIL] Got: %0d + j*%0d (0x%04X + j*0x%04X)", 
                         got_r, got_i, got_r, got_i);
                $display("         Exp: %0d + j*%0d", exp_r, exp_i);
                $display("         Diff: %0d, %0d", diff_r, diff_i);
                err_cnt = err_cnt + 1;
            end else begin
                $display("  [PASS] Got: %0d + j*%0d", got_r, got_i);
            end
        end
    endtask

endmodule
