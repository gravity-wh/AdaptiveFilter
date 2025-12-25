//============================================================
// tb_delay_line.v - 延迟线测试平台
//
// 功能: 验证 delay_line 模块的移位和输出正确性
//============================================================

`timescale 1ns / 1ps

module tb_delay_line;

    //------------------------------------------------------------
    // 参数
    //------------------------------------------------------------
    parameter WIDTH = 32;
    parameter DEPTH = 4;    // 使用较小深度便于观察
    
    //------------------------------------------------------------
    // 信号定义
    //------------------------------------------------------------
    reg                     clk;
    reg                     rst_n;
    reg                     shift_en;
    reg  [WIDTH-1:0]        data_in;
    wire [WIDTH*DEPTH-1:0]  taps_flat;
    
    // 从扁平化向量提取各抽头 (便于测试验证)
    wire [WIDTH-1:0] tap_out [0:DEPTH-1];
    genvar gi;
    generate
        for (gi = 0; gi < DEPTH; gi = gi + 1) begin : unpack_taps
            assign tap_out[gi] = taps_flat[WIDTH*gi +: WIDTH];
        end
    endgenerate
    
    //------------------------------------------------------------
    // 被测模块实例化
    //------------------------------------------------------------
    delay_line #(
        .WIDTH(WIDTH),
        .DEPTH(DEPTH)
    ) uut (
        .clk       (clk),
        .rst_n     (rst_n),
        .shift_en  (shift_en),
        .data_in   (data_in),
        .taps_flat (taps_flat)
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
        $dumpfile("sim/delay_line_wave.vcd");
        $dumpvars(0, tb_delay_line);
    end
    
    //------------------------------------------------------------
    // 测试序列
    //------------------------------------------------------------
    integer i;
    integer error_count;
    reg [WIDTH-1:0] expected [0:DEPTH-1];
    
    initial begin
        // 初始化
        rst_n    = 0;
        shift_en = 0;
        data_in  = 0;
        error_count = 0;
        
        for (i = 0; i < DEPTH; i = i + 1) expected[i] = 0;
        
        // 复位
        #20;
        rst_n = 1;
        #10;
        
        $display("");
        $display("============================================");
        $display(" Delay Line Test (WIDTH=%0d, DEPTH=%0d)", WIDTH, DEPTH);
        $display("============================================");
        $display("");
        
        //--------------------------------------------------------
        // Test 1: 依次输入 1, 2, 3, 4 观察移位
        //--------------------------------------------------------
        $display("Test 1: Sequential input 1, 2, 3, 4");
        
        for (i = 1; i <= DEPTH; i = i + 1) begin
            @(posedge clk);
            shift_en = 1;
            data_in  = i;  // 输入 1, 2, 3, 4
        end
        
        @(posedge clk);
        shift_en = 0;
        
        // 验证: tap[0]=4, tap[1]=3, tap[2]=2, tap[3]=1
        #1;
        $display("  After 4 shifts:");
        $display("    tap[0]=%0d (expect 4)", tap_out[0]);
        $display("    tap[1]=%0d (expect 3)", tap_out[1]);
        $display("    tap[2]=%0d (expect 2)", tap_out[2]);
        $display("    tap[3]=%0d (expect 1)", tap_out[3]);
        
        if (tap_out[0] !== 4 || tap_out[1] !== 3 || 
            tap_out[2] !== 2 || tap_out[3] !== 1) begin
            $display("  [FAIL] Mismatch!");
            error_count = error_count + 1;
        end else begin
            $display("  [PASS]");
        end
        
        //--------------------------------------------------------
        // Test 2: 继续输入 5, 观察最旧数据被挤出
        //--------------------------------------------------------
        $display("");
        $display("Test 2: Input 5, oldest should be pushed out");
        
        @(posedge clk);
        shift_en = 1;
        data_in  = 5;
        
        @(posedge clk);
        shift_en = 0;
        
        #1;
        $display("  After 1 more shift:");
        $display("    tap[0]=%0d (expect 5)", tap_out[0]);
        $display("    tap[1]=%0d (expect 4)", tap_out[1]);
        $display("    tap[2]=%0d (expect 3)", tap_out[2]);
        $display("    tap[3]=%0d (expect 2)", tap_out[3]);
        
        if (tap_out[0] !== 5 || tap_out[1] !== 4 || 
            tap_out[2] !== 3 || tap_out[3] !== 2) begin
            $display("  [FAIL] Mismatch!");
            error_count = error_count + 1;
        end else begin
            $display("  [PASS]");
        end
        
        //--------------------------------------------------------
        // Test 3: shift_en=0 时保持不变
        //--------------------------------------------------------
        $display("");
        $display("Test 3: Hold when shift_en=0");
        
        @(posedge clk);
        shift_en = 0;
        data_in  = 99;  // 不应该被采样
        
        @(posedge clk);
        @(posedge clk);
        
        #1;
        $display("  After 2 clocks with shift_en=0:");
        $display("    tap[0]=%0d (expect 5, unchanged)", tap_out[0]);
        
        if (tap_out[0] !== 5) begin
            $display("  [FAIL] Data changed when shift_en=0!");
            error_count = error_count + 1;
        end else begin
            $display("  [PASS]");
        end
        
        //--------------------------------------------------------
        // Test 4: 验证扁平化输出
        //--------------------------------------------------------
        $display("");
        $display("Test 4: Verify flattened output");
        
        $display("  taps_flat = 0x%08X_%08X_%08X_%08X", 
                 taps_flat[127:96], taps_flat[95:64], 
                 taps_flat[63:32], taps_flat[31:0]);
        $display("  Expected:   0x00000002_00000003_00000004_00000005");
        
        if (taps_flat[31:0] !== 5 || taps_flat[63:32] !== 4 ||
            taps_flat[95:64] !== 3 || taps_flat[127:96] !== 2) begin
            $display("  [FAIL] Flattened output mismatch!");
            error_count = error_count + 1;
        end else begin
            $display("  [PASS]");
        end
        
        //--------------------------------------------------------
        // Test 5: 复位测试
        //--------------------------------------------------------
        $display("");
        $display("Test 5: Reset clears all taps");
        
        @(posedge clk);
        rst_n = 0;
        @(posedge clk);
        rst_n = 1;
        
        #1;
        $display("  After reset:");
        $display("    tap[0]=%0d, tap[1]=%0d, tap[2]=%0d, tap[3]=%0d",
                 tap_out[0], tap_out[1], tap_out[2], tap_out[3]);
        
        if (tap_out[0] !== 0 || tap_out[1] !== 0 || 
            tap_out[2] !== 0 || tap_out[3] !== 0) begin
            $display("  [FAIL] Reset did not clear all taps!");
            error_count = error_count + 1;
        end else begin
            $display("  [PASS]");
        end
        
        //--------------------------------------------------------
        // 测试完成
        //--------------------------------------------------------
        #20;
        $display("");
        $display("============================================");
        if (error_count == 0) begin
            $display(" ALL TESTS PASSED! (5/5)");
        end else begin
            $display(" FAILED: %0d errors", error_count);
        end
        $display("============================================");
        $display("");
        
        $finish;
    end

endmodule
