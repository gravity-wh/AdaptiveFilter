//============================================================
// lms_update.v - LMS权重更新模块
//
// 功能: w_new[k] = w_old[k] + μ * conj(e) * x[k]
// 格式: 
//   - 权重/输入/误差: Q1.14 (16-bit)
//   - 步长 μ: Q0.15 (16-bit, 0~0.99997)
//   - 中间乘积: Q2.28 → Q1.29 → Q2.28
// 接口: 使用扁平化向量 (Verilog-2001 兼容)
//============================================================

module lms_update #(
    parameter L = 8     // 滤波器阶数
)(
    input  wire        clk,
    input  wire        rst_n,
    
    // 控制接口
    input  wire        start,       // 开始更新
    output reg         done,        // 更新完成
    output reg         busy,        // 正在更新
    
    // 误差信号 (Q1.14)
    input  wire signed [15:0] e_real,
    input  wire signed [15:0] e_imag,
    
    // 输入向量 x[n-k] (Q1.14, 扁平化)
    input  wire [16*L-1:0] x_real_flat,
    input  wire [16*L-1:0] x_imag_flat,
    
    // 步长 (Q0.15)
    input  wire signed [15:0] mu,
    
    // 当前权重 (Q1.14, 扁平化)
    input  wire [16*L-1:0] w_old_real_flat,
    input  wire [16*L-1:0] w_old_imag_flat,
    
    // 更新后权重 (Q1.14, 扁平化)
    output wire [16*L-1:0] w_new_real_flat,
    output wire [16*L-1:0] w_new_imag_flat
);

    //------------------------------------------------------------
    // 内部解包和打包
    //------------------------------------------------------------
    wire signed [15:0] x_real [0:L-1];
    wire signed [15:0] x_imag [0:L-1];
    wire signed [15:0] w_old_real [0:L-1];
    wire signed [15:0] w_old_imag [0:L-1];
    reg  signed [15:0] w_new_real [0:L-1];
    reg  signed [15:0] w_new_imag [0:L-1];
    
    genvar g;
    generate
        for (g = 0; g < L; g = g + 1) begin : unpack
            assign x_real[g]     = x_real_flat[16*g +: 16];
            assign x_imag[g]     = x_imag_flat[16*g +: 16];
            assign w_old_real[g] = w_old_real_flat[16*g +: 16];
            assign w_old_imag[g] = w_old_imag_flat[16*g +: 16];
            assign w_new_real_flat[16*g +: 16] = w_new_real[g];
            assign w_new_imag_flat[16*g +: 16] = w_new_imag[g];
        end
    endgenerate

    //------------------------------------------------------------
    // 状态机
    //------------------------------------------------------------
    localparam S_IDLE    = 3'd0;
    localparam S_MU_ERR  = 3'd1;  // 计算 μ*conj(e)
    localparam S_UPDATE  = 3'd2;  // 逐个更新权重
    localparam S_DONE    = 3'd3;
    
    reg [2:0] state;
    reg [$clog2(L):0] tap_idx;
    
    //------------------------------------------------------------
    // 中间计算结果
    //------------------------------------------------------------
    // conj(e) = e_real - j*e_imag
    wire signed [15:0] e_conj_real = e_real;
    wire signed [15:0] e_conj_imag = -e_imag;
    
    // μ * conj(e), μ 是实数
    // Q0.15 × Q1.14 = Q1.29
    reg signed [31:0] mu_e_real_full;
    reg signed [31:0] mu_e_imag_full;
    
    // 截断到 Q1.14
    reg signed [15:0] mu_e_real;
    reg signed [15:0] mu_e_imag;
    
    //------------------------------------------------------------
    // 权重更新计算
    // delta_w = mu_e * x = (mu_e_r + j*mu_e_i)(x_r + j*x_i)
    //         = (mu_e_r*x_r - mu_e_i*x_i) + j(mu_e_r*x_i + mu_e_i*x_r)
    //------------------------------------------------------------
    wire signed [31:0] delta_rr, delta_ii, delta_ri, delta_ir;
    wire signed [31:0] delta_real_full, delta_imag_full;
    
    assign delta_rr = mu_e_real * x_real[tap_idx];
    assign delta_ii = mu_e_imag * x_imag[tap_idx];
    assign delta_ri = mu_e_real * x_imag[tap_idx];
    assign delta_ir = mu_e_imag * x_real[tap_idx];
    
    assign delta_real_full = delta_rr - delta_ii;  // Q2.28
    assign delta_imag_full = delta_ri + delta_ir;
    
    // 截断 Q2.28 → Q1.14 (右移14位)
    wire signed [15:0] delta_real = (delta_real_full + 32'sd8192) >>> 14;
    wire signed [15:0] delta_imag = (delta_imag_full + 32'sd8192) >>> 14;
    
    //------------------------------------------------------------
    // 状态机主逻辑
    //------------------------------------------------------------
    integer i;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= S_IDLE;
            tap_idx <= 0;
            done    <= 0;
            busy    <= 0;
            mu_e_real <= 0;
            mu_e_imag <= 0;
            mu_e_real_full <= 0;
            mu_e_imag_full <= 0;
            for (i = 0; i < L; i = i + 1) begin
                w_new_real[i] <= 0;
                w_new_imag[i] <= 0;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    done <= 0;
                    if (start) begin
                        state <= S_MU_ERR;
                        busy  <= 1;
                    end
                end
                
                S_MU_ERR: begin
                    // 计算 μ * conj(e)
                    // Q0.15 × Q1.14 = Q1.29
                    mu_e_real_full <= mu * e_conj_real;
                    mu_e_imag_full <= mu * e_conj_imag;
                    
                    // 截断到 Q1.14: 右移15位 (对齐到Q1.14)
                    // 但 Q0.15 × Q1.14 = Q1.29, 要到 Q1.14 需要右移 15 位
                    mu_e_real <= (mu * e_conj_real + 32'sd16384) >>> 15;
                    mu_e_imag <= (mu * e_conj_imag + 32'sd16384) >>> 15;
                    
                    tap_idx <= 0;
                    state   <= S_UPDATE;
                end
                
                S_UPDATE: begin
                    // 更新当前抽头的权重
                    // w_new = w_old + delta
                    w_new_real[tap_idx] <= w_old_real[tap_idx] + delta_real;
                    w_new_imag[tap_idx] <= w_old_imag[tap_idx] + delta_imag;
                    
                    if (tap_idx == L - 1) begin
                        state <= S_DONE;
                    end else begin
                        tap_idx <= tap_idx + 1;
                    end
                end
                
                S_DONE: begin
                    done <= 1;
                    busy <= 0;
                    state <= S_IDLE;
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
