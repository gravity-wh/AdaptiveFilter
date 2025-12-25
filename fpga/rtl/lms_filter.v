//============================================================
// lms_filter.v - LMS自适应滤波器顶层模块
//
// 功能: 完整的LMS算法实现
//   1. y[n] = w^H * x[n]     (FIR滤波)
//   2. e[n] = d[n] - y[n]    (误差计算)
//   3. w[n+1] = w[n] + μ*conj(e)*x[n]  (权重更新)
//
// 接口:
//   - x_in: 输入样本 (复数 Q1.14)
//   - d_in: 期望信号 (复数 Q1.14)
//   - y_out: 滤波输出
//   - e_out: 误差信号
// 接口: 使用扁平化向量 (Verilog-2001 兼容)
//============================================================

module lms_filter #(
    parameter L = 8     // 滤波器阶数
)(
    input  wire        clk,
    input  wire        rst_n,
    
    // 数据接口
    input  wire signed [15:0] x_real_in,  // 输入样本实部 (Q1.14)
    input  wire signed [15:0] x_imag_in,  // 输入样本虚部
    input  wire signed [15:0] d_real_in,  // 期望信号实部
    input  wire signed [15:0] d_imag_in,  // 期望信号虚部
    input  wire               valid_i,     // 输入有效
    
    // 配置接口
    input  wire signed [15:0] mu,          // 步长 (Q0.15)
    input  wire               freeze,      // 冻结权重 (1=不更新)
    
    // 输出接口
    output reg  signed [15:0] y_real_out,  // 滤波输出实部
    output reg  signed [15:0] y_imag_out,  // 滤波输出虚部
    output reg  signed [15:0] e_real_out,  // 误差实部
    output reg  signed [15:0] e_imag_out,  // 误差虚部
    output reg                valid_o,     // 输出有效
    
    // 调试接口: 权重输出 (扁平化)
    output wire [16*L-1:0] w_real_dbg_flat,
    output wire [16*L-1:0] w_imag_dbg_flat
);

    //------------------------------------------------------------
    // 状态机
    //------------------------------------------------------------
    localparam S_IDLE   = 3'd0;
    localparam S_FILTER = 3'd1;  // FIR滤波
    localparam S_ERROR  = 3'd2;  // 误差计算
    localparam S_UPDATE = 3'd3;  // 权重更新
    localparam S_OUTPUT = 3'd4;  // 输出结果
    
    reg [2:0] state;
    
    //------------------------------------------------------------
    // 权重寄存器 (内部使用数组, 端口使用扁平化)
    //------------------------------------------------------------
    reg  signed [15:0] w_real [0:L-1];
    reg  signed [15:0] w_imag [0:L-1];
    
    // 权重打包输出
    wire [16*L-1:0] w_real_flat;
    wire [16*L-1:0] w_imag_flat;
    
    genvar g;
    generate
        for (g = 0; g < L; g = g + 1) begin : pack_w
            assign w_real_flat[16*g +: 16] = w_real[g];
            assign w_imag_flat[16*g +: 16] = w_imag[g];
        end
    endgenerate
    
    // 调试输出
    assign w_real_dbg_flat = w_real_flat;
    assign w_imag_dbg_flat = w_imag_flat;
    
    //------------------------------------------------------------
    // 更新后权重 (从 lms_update 模块输出)
    //------------------------------------------------------------
    wire [16*L-1:0] w_new_real_flat;
    wire [16*L-1:0] w_new_imag_flat;
    
    //------------------------------------------------------------
    // 输入锁存 (保存当前采样周期的输入)
    //------------------------------------------------------------
    reg signed [15:0] x_real_lat, x_imag_lat;
    reg signed [15:0] d_real_lat, d_imag_lat;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x_real_lat <= 0;
            x_imag_lat <= 0;
            d_real_lat <= 0;
            d_imag_lat <= 0;
        end else if (valid_i) begin
            x_real_lat <= x_real_in;
            x_imag_lat <= x_imag_in;
            d_real_lat <= d_real_in;
            d_imag_lat <= d_imag_in;
        end
    end
    
    //------------------------------------------------------------
    // FIR 滤波器实例
    //------------------------------------------------------------
    wire signed [15:0] fir_y_real, fir_y_imag;
    wire               fir_valid;
    wire [16*L-1:0]    x_tap_real_flat;
    wire [16*L-1:0]    x_tap_imag_flat;
    
    reg  fir_start;
    
    fir_filter #(
        .L(L)
    ) u_fir (
        .clk             (clk),
        .rst_n           (rst_n),
        .x_real_in       (x_real_in),
        .x_imag_in       (x_imag_in),
        .valid_i         (fir_start),
        .w_real_flat     (w_real_flat),
        .w_imag_flat     (w_imag_flat),
        .y_real          (fir_y_real),
        .y_imag          (fir_y_imag),
        .valid_o         (fir_valid),
        .x_tap_real_flat (x_tap_real_flat),
        .x_tap_imag_flat (x_tap_imag_flat)
    );
    
    //------------------------------------------------------------
    // 误差计算
    //------------------------------------------------------------
    reg signed [15:0] e_real_reg, e_imag_reg;
    
    //------------------------------------------------------------
    // 权重更新模块
    //------------------------------------------------------------
    reg  update_start;
    wire update_done;
    wire update_busy;
    
    lms_update #(
        .L(L)
    ) u_update (
        .clk             (clk),
        .rst_n           (rst_n),
        .start           (update_start),
        .done            (update_done),
        .busy            (update_busy),
        .e_real          (e_real_reg),
        .e_imag          (e_imag_reg),
        .x_real_flat     (x_tap_real_flat),
        .x_imag_flat     (x_tap_imag_flat),
        .mu              (mu),
        .w_old_real_flat (w_real_flat),
        .w_old_imag_flat (w_imag_flat),
        .w_new_real_flat (w_new_real_flat),
        .w_new_imag_flat (w_new_imag_flat)
    );
    
    //------------------------------------------------------------
    // 主状态机
    //------------------------------------------------------------
    integer i;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            fir_start    <= 0;
            update_start <= 0;
            valid_o      <= 0;
            y_real_out   <= 0;
            y_imag_out   <= 0;
            e_real_out   <= 0;
            e_imag_out   <= 0;
            e_real_reg   <= 0;
            e_imag_reg   <= 0;
            
            // 初始化权重为零
            for (i = 0; i < L; i = i + 1) begin
                w_real[i] <= 0;
                w_imag[i] <= 0;
            end
        end else begin
            // 默认值
            fir_start    <= 0;
            update_start <= 0;
            valid_o      <= 0;
            
            case (state)
                S_IDLE: begin
                    if (valid_i) begin
                        fir_start <= 1;
                        state     <= S_FILTER;
                    end
                end
                
                S_FILTER: begin
                    // 等待 FIR 滤波完成
                    if (fir_valid) begin
                        state <= S_ERROR;
                    end
                end
                
                S_ERROR: begin
                    // 计算误差 e = d - y
                    e_real_reg <= d_real_lat - fir_y_real;
                    e_imag_reg <= d_imag_lat - fir_y_imag;
                    
                    // 锁存滤波输出
                    y_real_out <= fir_y_real;
                    y_imag_out <= fir_y_imag;
                    
                    if (!freeze) begin
                        update_start <= 1;
                        state <= S_UPDATE;
                    end else begin
                        state <= S_OUTPUT;
                    end
                end
                
                S_UPDATE: begin
                    // 等待权重更新完成
                    if (update_done) begin
                        // 从扁平化向量复制更新后的权重
                        for (i = 0; i < L; i = i + 1) begin
                            w_real[i] <= w_new_real_flat[16*i +: 16];
                            w_imag[i] <= w_new_imag_flat[16*i +: 16];
                        end
                        state <= S_OUTPUT;
                    end
                end
                
                S_OUTPUT: begin
                    // 输出结果
                    e_real_out <= e_real_reg;
                    e_imag_out <= e_imag_reg;
                    valid_o    <= 1;
                    state      <= S_IDLE;
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
