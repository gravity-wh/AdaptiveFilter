//============================================================
// complex_mac.v - 复数乘累加单元
//
// 功能: 计算 y = Σ (conj(w[k]) * x[k]), k=0..NUM_TAPS-1
// 用途: FIR 滤波器核心运算
// 实现: 串行累加 (节省资源)
// 接口: 使用扁平化向量 (Verilog-2001 兼容)
//============================================================

module complex_mac #(
    parameter NUM_TAPS = 8      // 抽头数 (滤波器阶数)
)(
    input  wire        clk,
    input  wire        rst_n,
    
    // 控制接口
    input  wire        start,       // 开始计算
    output reg         done,        // 计算完成
    output reg         busy,        // 正在计算
    
    // 数据接口 (Q1.14 复数, 扁平化向量)
    // x_real_flat = {x_real[NUM_TAPS-1], ..., x_real[1], x_real[0]}
    input  wire [16*NUM_TAPS-1:0] x_real_flat,
    input  wire [16*NUM_TAPS-1:0] x_imag_flat,
    input  wire [16*NUM_TAPS-1:0] w_real_flat,
    input  wire [16*NUM_TAPS-1:0] w_imag_flat,
    
    // 输出 (Q1.14)
    output reg  signed [15:0] y_real,
    output reg  signed [15:0] y_imag
);

    //------------------------------------------------------------
    // 内部解包: 从扁平化向量提取各抽头数据
    //------------------------------------------------------------
    wire signed [15:0] x_real [0:NUM_TAPS-1];
    wire signed [15:0] x_imag [0:NUM_TAPS-1];
    wire signed [15:0] w_real [0:NUM_TAPS-1];
    wire signed [15:0] w_imag [0:NUM_TAPS-1];
    
    genvar g;
    generate
        for (g = 0; g < NUM_TAPS; g = g + 1) begin : unpack
            assign x_real[g] = x_real_flat[16*g +: 16];
            assign x_imag[g] = x_imag_flat[16*g +: 16];
            assign w_real[g] = w_real_flat[16*g +: 16];
            assign w_imag[g] = w_imag_flat[16*g +: 16];
        end
    endgenerate

    //------------------------------------------------------------
    // 状态机
    //------------------------------------------------------------
    localparam S_IDLE = 2'd0;
    localparam S_CALC = 2'd1;
    localparam S_DONE = 2'd2;
    
    reg [1:0] state;
    reg [$clog2(NUM_TAPS):0] tap_idx;  // 当前处理的抽头索引
    
    //------------------------------------------------------------
    // 累加器 (扩展位宽防止溢出)
    // Q1.14 × Q1.14 = Q2.28, 累加 NUM_TAPS 次需要额外 log2(NUM_TAPS) 位
    // 使用 40-bit: Q10.30 足够 1024 次累加
    //------------------------------------------------------------
    reg signed [39:0] acc_real;
    reg signed [39:0] acc_imag;
    
    //------------------------------------------------------------
    // 乘法中间结果
    //------------------------------------------------------------
    wire signed [31:0] prod_rr, prod_ii, prod_ri, prod_ir;
    wire signed [31:0] mult_real, mult_imag;
    
    // conj(w) * x = (w_r - j*w_i) * (x_r + j*x_i)
    //             = (w_r*x_r + w_i*x_i) + j(w_r*x_i - w_i*x_r)
    assign prod_rr = w_real[tap_idx] * x_real[tap_idx];  // w_r * x_r
    assign prod_ii = w_imag[tap_idx] * x_imag[tap_idx];  // w_i * x_i
    assign prod_ri = w_real[tap_idx] * x_imag[tap_idx];  // w_r * x_i
    assign prod_ir = w_imag[tap_idx] * x_real[tap_idx];  // w_i * x_r
    
    assign mult_real = prod_rr + prod_ii;  // conj 乘法实部
    assign mult_imag = prod_ri - prod_ir;  // conj 乘法虚部
    
    //------------------------------------------------------------
    // 状态机主逻辑
    //------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            tap_idx  <= 0;
            acc_real <= 0;
            acc_imag <= 0;
            y_real   <= 0;
            y_imag   <= 0;
            done     <= 0;
            busy     <= 0;
        end else begin
            case (state)
                S_IDLE: begin
                    done <= 0;
                    if (start) begin
                        state    <= S_CALC;
                        tap_idx  <= 0;
                        acc_real <= 0;
                        acc_imag <= 0;
                        busy     <= 1;
                    end
                end
                
                S_CALC: begin
                    // 累加当前抽头的乘积
                    // 将 Q2.28 扩展到 Q10.30 (左移 2 位对齐小数点)
                    acc_real <= acc_real + {{8{mult_real[31]}}, mult_real};
                    acc_imag <= acc_imag + {{8{mult_imag[31]}}, mult_imag};
                    
                    if (tap_idx == NUM_TAPS - 1) begin
                        state <= S_DONE;
                    end else begin
                        tap_idx <= tap_idx + 1;
                    end
                end
                
                S_DONE: begin
                    // 截断 Q10.30 -> Q1.14
                    // 右移 14 位 (小数对齐), 然后取低 16 位
                    // 加舍入: + 2^13
                    y_real <= (acc_real + 40'sd8192) >>> 14;
                    y_imag <= (acc_imag + 40'sd8192) >>> 14;
                    done   <= 1;
                    busy   <= 0;
                    state  <= S_IDLE;
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
