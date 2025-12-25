//============================================================
// delay_line.v - 参数化延迟线 (移位寄存器)
//
// 功能: 存储最近 DEPTH 个输入样本，并行输出所有抽头
// 用途: LMS 滤波器的输入缓冲
// 接口: 使用扁平化向量 (Verilog-2001 兼容)
//============================================================

module delay_line #(
    parameter WIDTH = 32,   // 数据位宽 (复数: 32-bit)
    parameter DEPTH = 8     // 延迟深度 (滤波器阶数 L)
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     shift_en,   // 移位使能
    input  wire [WIDTH-1:0]         data_in,    // 新输入数据
    output wire [WIDTH*DEPTH-1:0]   taps_flat   // 所有抽头并行输出 (扁平化)
);

    //------------------------------------------------------------
    // 移位寄存器阵列
    //------------------------------------------------------------
    reg [WIDTH-1:0] shift_reg [0:DEPTH-1];
    
    integer i;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位: 所有寄存器清零
            for (i = 0; i < DEPTH; i = i + 1) begin
                shift_reg[i] <= {WIDTH{1'b0}};
            end
        end else if (shift_en) begin
            // 移位: 数据从高索引向低索引移动
            // shift_reg[0] 是最新的, shift_reg[DEPTH-1] 是最旧的
            shift_reg[0] <= data_in;
            for (i = 1; i < DEPTH; i = i + 1) begin
                shift_reg[i] <= shift_reg[i-1];
            end
        end
    end
    
    //------------------------------------------------------------
    // 输出连接: 扁平化输出
    // taps_flat = {tap[DEPTH-1], ..., tap[1], tap[0]}
    //------------------------------------------------------------
    genvar k;
    generate
        for (k = 0; k < DEPTH; k = k + 1) begin : gen_taps
            assign taps_flat[WIDTH*(k+1)-1 : WIDTH*k] = shift_reg[k];
        end
    endgenerate

endmodule
