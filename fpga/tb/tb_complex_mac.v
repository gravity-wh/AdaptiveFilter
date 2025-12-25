//============================================================
// tb_complex_mac.v - 复数乘累加测试平台
//
// 功能: 验证 complex_mac 模块的 conj(w)·x 累加
//============================================================

`timescale 1ns / 1ps

module tb_complex_mac;

    //------------------------------------------------------------
    // 参数
    //------------------------------------------------------------
    parameter NUM_TAPS = 4;  // 使用较小值便于手算验证
    
    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg         clk;
    reg         rst_n;
    reg         start;
    wire        done;
    wire        busy;
    
    // 内部数组形式(便于测试操作)
    reg  signed [15:0] x_real [0:NUM_TAPS-1];
    reg  signed [15:0] x_imag [0:NUM_TAPS-1];
    reg  signed [15:0] w_real [0:NUM_TAPS-1];
    reg  signed [15:0] w_imag [0:NUM_TAPS-1];
    
    // 扁平向量形式(连接到DUT)
    wire [16*NUM_TAPS-1:0] x_real_flat;
    wire [16*NUM_TAPS-1:0] x_imag_flat;
    wire [16*NUM_TAPS-1:0] w_real_flat;
    wire [16*NUM_TAPS-1:0] w_imag_flat;
    
    wire signed [15:0] y_real;
    wire signed [15:0] y_imag;
    
    // 数组到扁平向量的转换
    genvar gi;
    generate
        for (gi = 0; gi < NUM_TAPS; gi = gi + 1) begin : pack_arrays
            assign x_real_flat[16*gi +: 16] = x_real[gi];
            assign x_imag_flat[16*gi +: 16] = x_imag[gi];
            assign w_real_flat[16*gi +: 16] = w_real[gi];
            assign w_imag_flat[16*gi +: 16] = w_imag[gi];
        end
    endgenerate
    
    //------------------------------------------------------------
    // 被测模块实例化
    //------------------------------------------------------------
    complex_mac #(
        .NUM_TAPS(NUM_TAPS)
    ) uut (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (start),
        .done       (done),
        .busy       (busy),
        .x_real_flat(x_real_flat),
        .x_imag_flat(x_imag_flat),
        .w_real_flat(w_real_flat),
        .w_imag_flat(w_imag_flat),
        .y_real     (y_real),
        .y_imag     (y_imag)
    );
    
    //------------------------------------------------------------
    // 时钟生成
    //------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;
    
    //------------------------------------------------------------
    // VCD 波形
    //------------------------------------------------------------
    initial begin
        $dumpfile("sim/complex_mac_wave.vcd");
        $dumpvars(0, tb_complex_mac);
    end
    
    //------------------------------------------------------------
    // Q1.14 常量
    //------------------------------------------------------------
    localparam signed [15:0] ONE      = 16'sd16384;  // 1.0
    localparam signed [15:0] HALF     = 16'sd8192;   // 0.5
    localparam signed [15:0] QUARTER  = 16'sd4096;   // 0.25
    localparam signed [15:0] NEG_HALF = -16'sd8192;  // -0.5
    
    //------------------------------------------------------------
    // 测试序列
    //------------------------------------------------------------
    integer i;
    integer error_count;
    reg signed [15:0] exp_real, exp_imag;
    
    initial begin
        // 初始化
        rst_n = 0;
        start = 0;
        error_count = 0;
        
        for (i = 0; i < NUM_TAPS; i = i + 1) begin
            x_real[i] = 0; x_imag[i] = 0;
            w_real[i] = 0; w_imag[i] = 0;
        end
        
        // 复位
        #20;
        rst_n = 1;
        #10;
        
        $display("");
        $display("============================================");
        $display(" Complex MAC Test (NUM_TAPS=%0d)", NUM_TAPS);
        $display(" Operation: y = Σ conj(w[k]) * x[k]");
        $display("============================================");
        $display("");
        
        //--------------------------------------------------------
        // Test 1: 全部 w=1, x=0.5 => y = 4 * 0.5 = 2.0
        //         但 Q1.14 最大 ≈ 2.0, 接近饱和
        //         改用 x=0.25 => y = 4 * 0.25 = 1.0
        //--------------------------------------------------------
        $display("Test 1: w = [1,1,1,1], x = [0.25, 0.25, 0.25, 0.25]");
        $display("  Expected: y = 1.0 + j*0");
        
        for (i = 0; i < NUM_TAPS; i = i + 1) begin
            w_real[i] = ONE;     // 1.0
            w_imag[i] = 0;
            x_real[i] = QUARTER; // 0.25
            x_imag[i] = 0;
        end
        exp_real = ONE;  // 1.0
        exp_imag = 0;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        // 等待完成
        wait(done);
        @(posedge clk);
        
        check_result(1, exp_real, exp_imag, y_real, y_imag, error_count);
        
        //--------------------------------------------------------
        // Test 2: 复数累加
        //         w = [0.5+j*0.5, 0.5+j*0.5, 0, 0]
        //         x = [0.5+j*0.5, 0.5+j*0.5, 0, 0]
        //         conj(w)*x = (0.5-j*0.5)*(0.5+j*0.5) = 0.5
        //         y = 2 * 0.5 = 1.0
        //--------------------------------------------------------
        $display("");
        $display("Test 2: w = [0.5+j0.5, 0.5+j0.5, 0, 0]");
        $display("        x = [0.5+j0.5, 0.5+j0.5, 0, 0]");
        $display("  conj(w)*x = (0.5-j0.5)*(0.5+j0.5) = 0.25+0.25 = 0.5");
        $display("  Expected: y = 1.0 + j*0");
        
        w_real[0] = HALF; w_imag[0] = HALF;
        w_real[1] = HALF; w_imag[1] = HALF;
        w_real[2] = 0;    w_imag[2] = 0;
        w_real[3] = 0;    w_imag[3] = 0;
        
        x_real[0] = HALF; x_imag[0] = HALF;
        x_real[1] = HALF; x_imag[1] = HALF;
        x_real[2] = 0;    x_imag[2] = 0;
        x_real[3] = 0;    x_imag[3] = 0;
        
        exp_real = ONE;  // 1.0
        exp_imag = 0;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait(done);
        @(posedge clk);
        
        check_result(2, exp_real, exp_imag, y_real, y_imag, error_count);
        
        //--------------------------------------------------------
        // Test 3: 虚部累加
        //         w = [1, 0, 0, 0], x = [0+j*0.5, 0, 0, 0]
        //         conj(w)*x = 1 * (0+j*0.5) = j*0.5
        //--------------------------------------------------------
        $display("");
        $display("Test 3: w = [1, 0, 0, 0], x = [j*0.5, 0, 0, 0]");
        $display("  Expected: y = 0 + j*0.5");
        
        w_real[0] = ONE;  w_imag[0] = 0;
        w_real[1] = 0;    w_imag[1] = 0;
        w_real[2] = 0;    w_imag[2] = 0;
        w_real[3] = 0;    w_imag[3] = 0;
        
        x_real[0] = 0;    x_imag[0] = HALF;
        x_real[1] = 0;    x_imag[1] = 0;
        x_real[2] = 0;    x_imag[2] = 0;
        x_real[3] = 0;    x_imag[3] = 0;
        
        exp_real = 0;
        exp_imag = HALF;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait(done);
        @(posedge clk);
        
        check_result(3, exp_real, exp_imag, y_real, y_imag, error_count);
        
        //--------------------------------------------------------
        // Test 4: 负数测试
        //         w = [0.5, 0, 0, 0], x = [-0.5, 0, 0, 0]
        //         y = 0.5 * (-0.5) = -0.25
        //--------------------------------------------------------
        $display("");
        $display("Test 4: w = [0.5, 0, 0, 0], x = [-0.5, 0, 0, 0]");
        $display("  Expected: y = -0.25 + j*0");
        
        w_real[0] = HALF;     w_imag[0] = 0;
        w_real[1] = 0;        w_imag[1] = 0;
        w_real[2] = 0;        w_imag[2] = 0;
        w_real[3] = 0;        w_imag[3] = 0;
        
        x_real[0] = NEG_HALF; x_imag[0] = 0;
        x_real[1] = 0;        x_imag[1] = 0;
        x_real[2] = 0;        x_imag[2] = 0;
        x_real[3] = 0;        x_imag[3] = 0;
        
        exp_real = -QUARTER;  // -0.25
        exp_imag = 0;
        
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        
        wait(done);
        @(posedge clk);
        
        check_result(4, exp_real, exp_imag, y_real, y_imag, error_count);
        
        //--------------------------------------------------------
        // 测试完成
        //--------------------------------------------------------
        #50;
        $display("");
        $display("============================================");
        if (error_count == 0) begin
            $display(" ALL TESTS PASSED! (4/4)");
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
            
            // 允许 ±2 LSB 误差 (累加舍入)
            if ((diff_r > 2 || diff_r < -2) || (diff_i > 2 || diff_i < -2)) begin
                $display("  [FAIL] Got: %0d + j*%0d (0x%04X + j*0x%04X)", 
                         got_r, got_i, got_r[15:0], got_i[15:0]);
                $display("         Exp: %0d + j*%0d", exp_r, exp_i);
                $display("         Diff: %0d, %0d LSB", diff_r, diff_i);
                err_cnt = err_cnt + 1;
            end else begin
                $display("  [PASS] Got: %0d + j*%0d", got_r, got_i);
            end
        end
    endtask

endmodule
