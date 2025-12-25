//============================================================
// complex_mult.v - 复数乘法器
//
// 功能: (a + jb)(c + jd) = (ac - bd) + j(ad + bc)
// 格式: Q1.14 输入/输出, Q2.28 中间乘积
// 流水线: 2 级
//============================================================

module complex_mult (
    input  wire        clk,
    input  wire        rst_n,
    
    // 输入接口
    input  wire signed [15:0] a_real,  // Q1.14
    input  wire signed [15:0] a_imag,
    input  wire signed [15:0] b_real,
    input  wire signed [15:0] b_imag,
    input  wire               valid_i,
    
    // 输出接口
    output reg  signed [15:0] p_real,  // Q1.14 (截断后)
    output reg  signed [15:0] p_imag,
    output reg                valid_o
);

    //------------------------------------------------------------
    // 第一级流水线: 四个实数乘法
    //------------------------------------------------------------
    reg signed [31:0] ac_r1, bd_r1, ad_r1, bc_r1;
    reg valid_r1;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ac_r1   <= 32'd0;
            bd_r1   <= 32'd0;
            ad_r1   <= 32'd0;
            bc_r1   <= 32'd0;
            valid_r1 <= 1'b0;
        end else begin
            // Q1.14 × Q1.14 = Q2.28
            ac_r1   <= a_real * b_real;
            bd_r1   <= a_imag * b_imag;
            ad_r1   <= a_real * b_imag;
            bc_r1   <= a_imag * b_real;
            valid_r1 <= valid_i;
        end
    end
    
    //------------------------------------------------------------
    // 第二级流水线: 加减法 + 截断
    //------------------------------------------------------------
    reg signed [31:0] real_full, imag_full;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            p_real  <= 16'd0;
            p_imag  <= 16'd0;
            valid_o <= 1'b0;
        end else begin
            // 复数乘法结果 (Q2.28)
            real_full = ac_r1 - bd_r1;  // ac - bd
            imag_full = ad_r1 + bc_r1;  // ad + bc
            
            // 截断 Q2.28 -> Q1.14
            // Q1.14 × Q1.14 = Q2.28, 小数部分有 28 位
            // 要回到 Q1.14 (14 位小数), 需要右移 14 位, 即取 [27:12]
            // 加 0.5 LSB 舍入: + 2048 (2^11)
            p_real  <= (real_full + 32'sd2048) >>> 14;
            p_imag  <= (imag_full + 32'sd2048) >>> 14;
            valid_o <= valid_r1;
        end
    end

endmodule
