//============================================================
// fir_filter.v - L阶复数FIR滤波器
//
// 功能: y[n] = Σ conj(w[k]) * x[n-k], k=0..L-1
// 实现: 内部包含延迟线 + 复数乘累加
// 用途: LMS滤波器的前向滤波部分
// 接口: 使用扁平化向量 (Verilog-2001 兼容)
//============================================================

module fir_filter #(
    parameter L = 8     // 滤波器阶数
)(
    input  wire        clk,
    input  wire        rst_n,
    
    // 输入接口
    input  wire signed [15:0] x_real_in,  // 新输入样本实部 (Q1.14)
    input  wire signed [15:0] x_imag_in,  // 新输入样本虚部
    input  wire               valid_i,     // 输入有效
    
    // 权重接口 (外部提供, 扁平化)
    input  wire [16*L-1:0] w_real_flat,
    input  wire [16*L-1:0] w_imag_flat,
    
    // 输出接口
    output wire signed [15:0] y_real,     // 滤波输出实部 (Q1.14)
    output wire signed [15:0] y_imag,     // 滤波输出虚部
    output wire               valid_o,    // 输出有效
    
    // 延迟线抽头输出 (供权重更新使用, 扁平化)
    output wire [16*L-1:0] x_tap_real_flat,
    output wire [16*L-1:0] x_tap_imag_flat
);

    //------------------------------------------------------------
    // 内部延迟线 - 分别存储实部和虚部
    //------------------------------------------------------------
    // 实部延迟线
    delay_line #(
        .WIDTH(16),
        .DEPTH(L)
    ) u_delay_real (
        .clk       (clk),
        .rst_n     (rst_n),
        .shift_en  (valid_i),
        .data_in   (x_real_in),
        .taps_flat (x_tap_real_flat)
    );
    
    // 虚部延迟线
    delay_line #(
        .WIDTH(16),
        .DEPTH(L)
    ) u_delay_imag (
        .clk       (clk),
        .rst_n     (rst_n),
        .shift_en  (valid_i),
        .data_in   (x_imag_in),
        .taps_flat (x_tap_imag_flat)
    );
    
    //------------------------------------------------------------
    // MAC 控制逻辑
    //------------------------------------------------------------
    reg mac_start;
    wire mac_done;
    wire mac_busy;
    
    // 输入有效后延迟一拍启动 MAC (等待延迟线更新)
    reg valid_i_d1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_i_d1 <= 1'b0;
            mac_start  <= 1'b0;
        end else begin
            valid_i_d1 <= valid_i;
            // 在延迟线更新后的下一拍启动 MAC
            mac_start  <= valid_i_d1 && !mac_busy;
        end
    end
    
    //------------------------------------------------------------
    // 复数乘累加单元
    //------------------------------------------------------------
    complex_mac #(
        .NUM_TAPS(L)
    ) u_mac (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (mac_start),
        .done        (mac_done),
        .busy        (mac_busy),
        .x_real_flat (x_tap_real_flat),
        .x_imag_flat (x_tap_imag_flat),
        .w_real_flat (w_real_flat),
        .w_imag_flat (w_imag_flat),
        .y_real      (y_real),
        .y_imag      (y_imag)
    );
    
    assign valid_o = mac_done;

endmodule
