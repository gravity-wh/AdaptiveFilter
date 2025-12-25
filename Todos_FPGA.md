# LMS 自适应滤波器 FPGA 实现规划

> **目标**：将 MATLAB 仿真验证的 **LMS 算法**移植到 Verilog，使用 **iverilog + GTKWave** 完成 RTL 设计与仿真验证。

---

## 1. 工具链与工作流程

### 1.1 仿真工具链

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Verilog   │     │    VVP      │     │  GTKWave    │
│   源代码    │ ──→ │   仿真器    │ ──→ │  波形查看   │
│  (.v 文件)  │     │ (执行仿真)  │     │ (.vcd 文件) │
└─────────────┘     └─────────────┘     └─────────────┘
       ↑                   │
       │              iverilog
       │              (编译)
       │                   ↓
       │           ┌─────────────┐
       │           │  可执行文件  │
       │           │  (a.out)    │
       └───────────┴─────────────┘
```

**命令流程**：
```powershell
# 1. 编译 Verilog
iverilog -o sim/tb_lms.out rtl/*.v tb/tb_lms_core.v

# 2. 运行仿真
vvp sim/tb_lms.out

# 3. 查看波形
gtkwave sim/lms_wave.vcd
```

### 1.2 定点格式规范

| 信号类型 | 格式 | 位宽 | 范围 | 说明 |
|----------|------|------|------|------|
| 输入 x[n] | Q1.14 | 16-bit | [-2, 2) | 复数实部/虚部 |
| 期望 d[n] | Q1.14 | 16-bit | [-2, 2) | 参考信号 |
| 权重 w[k] | Q1.14 | 16-bit | [-2, 2) | 滤波器系数 |
| 步长 μ | Q0.15 | 16-bit | [0, 1) | 通常 0.01 |
| 乘积 | Q2.28 | 32-bit | 中间结果 | 乘法输出 |
| 累加器 | Q4.27 | 32-bit | 扩展范围 | 防止溢出 |

**复数表示**：
```verilog
// 32-bit 复数 = {16-bit real, 16-bit imag}
wire [31:0] complex_x;
wire [15:0] x_real = complex_x[31:16];
wire [15:0] x_imag = complex_x[15:0];
```

---

## 2. LMS 硬件架构

### 2.1 算法核心

```
LMS 更新公式：
  y[n] = w^H[n] * x[n]           // FIR 滤波输出
  e[n] = d[n] - y[n]             // 误差计算
  w[n+1] = w[n] + μ·conj(e[n])·x[n]  // 权重更新
```

### 2.2 模块层次

```
lms_filter (顶层)
├── delay_line        # 输入延迟线 (L 级移位寄存器)
├── fir_filter        # L 阶复数 FIR
│   └── complex_mac   # 复数乘累加
│       └── complex_mult  # 复数乘法器
├── lms_update        # 权重更新模块
│   └── complex_mult  # 复用乘法器
└── control_fsm       # 状态机控制
```

### 2.3 数据流时序

```
时钟  │ T0   │ T1   │ T2   │ T3   │ T4   │ T5   │ T6   │
──────┼──────┼──────┼──────┼──────┼──────┼──────┼──────┤
采样  │ x[n] │      │      │      │      │      │ x[n+1]
FIR   │      │ 计算 │ 计算 │ 累加 │ y[n] │      │      │
误差  │      │      │      │      │      │ e[n] │      │
更新  │      │      │      │      │      │      │ w更新│
```

---

## 3. TODO 列表

### Phase 0：环境准备 ✅ 已完成

- [x] **T0.1** 安装仿真工具链
  - [x] 安装 Icarus Verilog (iverilog 12.0)
  - [x] 安装 GTKWave (3.3.100)
  - [x] 验证工具可用 (`iverilog -v`, `gtkwave --version`)
  - [x] 端到端验证: complex_mult 4/4 测试通过, VCD 已生成
  
- [x] **T0.2** 创建项目目录结构
  ```
  fpga/
  ├── rtl/           # Verilog 源码 (complex_mult.v)
  ├── tb/            # 测试平台 (tb_complex_mult.v)
  ├── sim/           # 仿真输出 (.vcd, .out)
  ├── vectors/       # 测试向量 (.hex)
  ├── matlab/        # MATLAB 辅助脚本
  ├── scripts/       # 仿真脚本 (run_sim.bat)
  └── doc/           # 设计文档
  ```

- [x] **T0.3** 编写 MATLAB 定点参考模型
  - [x] `lms_fixed_point.m`: 使用 `fi()` 对象实现 Q1.14 量化
  - [x] 支持对比浮点 vs 定点 MSE 性能
  - [x] 定义各节点位宽: Q1.14数据, Q0.15步长, Q2.28乘积, Q8.31累加

- [x] **T0.4** 生成测试向量
  - [x] `gen_test_vectors.m`: 生成 .hex 文件
  - [x] `compare_results.m`: Verilog vs MATLAB 对比分析
  - [x] 输出格式: 16-bit HEX, 每行一个样本

- [x] **T0.5** 编写仿真运行脚本
  - [x] `run_sim.bat`: 支持参数化 TB 选择
  - [x] 自动编译 → 仿真 → 打开波形

---

### Phase 1：基础模块 ✅ 已完成

- [x] **T1.1** `complex_mult.v` - 复数乘法器
  ```verilog
  // 接口定义
  module complex_mult (
      input  wire        clk,
      input  wire        rst_n,
      input  wire [31:0] a,      // {a_real, a_imag}
      input  wire [31:0] b,      // {b_real, b_imag}
      input  wire        valid_i,
      output reg  [31:0] result, // {r_real, r_imag}
      output reg         valid_o
  );
  // (a_r + j*a_i)(b_r + j*b_i) = (a_r*b_r - a_i*b_i) + j(a_r*b_i + a_i*b_r)
  ```
  - 4 个实数乘法 + 2 个加法
  - 2 级流水线
  - ✅ 4/4 测试通过

- [x] **T1.2** `delay_line.v` - 参数化延迟线
  ```verilog
  module delay_line #(
      parameter WIDTH = 32,
      parameter DEPTH = 8
  )(
      input  wire             clk,
      input  wire             rst_n,
      input  wire             shift_en,
      input  wire [WIDTH-1:0] data_in,
      output wire [WIDTH*DEPTH-1:0] taps  // 所有抽头并行输出
  );
  ```
  - ✅ 5/5 测试通过

- [x] **T1.3** `complex_mac.v` - 复数乘累加
  ```verilog
  module complex_mac #(
      parameter NUM_TAPS = 8
  )(
      input  wire        clk,
      input  wire        rst_n,
      input  wire        start,
      input  wire [31:0] x [0:NUM_TAPS-1],  // 输入向量
      input  wire [31:0] w [0:NUM_TAPS-1],  // 权重向量
      output reg  [31:0] y,                  // 累加结果
      output reg         done
  );
  ```
  - ✅ 4/4 测试通过

- [x] **T1.4** `tb_complex_mult.v` - 复数乘法测试
  - 测试边界值：最大正数、最大负数、零
  - 对比 MATLAB 计算结果
  - ✅ 全部通过

---

### Phase 2：LMS 核心 ✅ 已完成

- [x] **T2.1** `fir_filter.v` - L 阶复数 FIR
  ```verilog
  module fir_filter #(
      parameter L = 8
  )(
      input  wire        clk,
      input  wire        rst_n,
      input  wire [31:0] x_in,           // 新输入样本
      input  wire [31:0] w [0:L-1],      // 当前权重
      input  wire        valid_i,
      output reg  [31:0] y_out,          // 滤波输出
      output reg         valid_o
  );
  ```
  - ✅ 4/4 测试通过: 脉冲响应、延迟响应、恒定输入、复数权重

- [x] **T2.2** `lms_update.v` - 权重更新
  ```verilog
  module lms_update #(
      parameter L = 8
  )(
      input  wire        clk,
      input  wire        rst_n,
      input  wire [31:0] error,          // e[n] = d[n] - y[n]
      input  wire [31:0] x [0:L-1],      // 延迟线抽头
      input  wire [15:0] mu,             // 步长 (Q0.15)
      input  wire        update_en,
      input  wire [31:0] w_old [0:L-1],  // 当前权重
      output reg  [31:0] w_new [0:L-1],  // 更新后权重
      output reg         done
  );
  // w_new[k] = w_old[k] + mu * conj(error) * x[k]
  ```
  - ✅ 4/4 测试通过: 基本更新、复数误差、累积更新、多抽头

- [x] **T2.3** `lms_filter.v` - LMS 顶层模块
  ```verilog
  module lms_filter #(
      parameter L = 8
  )(
      input  wire        clk,
      input  wire        rst_n,
      // 数据接口
      input  wire [31:0] x_in,           // 输入样本 (复数)
      input  wire [31:0] d_in,           // 期望信号 (复数)
      input  wire        valid_i,
      output wire [31:0] y_out,          // 滤波输出
      output wire [31:0] e_out,          // 误差输出
      output wire        valid_o,
      // 配置接口
      input  wire [15:0] mu,             // 步长
      input  wire        freeze_weights  // 冻结权重 (用于测试)
  );
  ```
  - ✅ 系统辨识测试通过: 100样本内权重完全收敛
  - ✅ MSE 从 29M 下降到 1 (降幅 > 7 个数量级)
  - ✅ 冻结功能测试通过

- [x] **T2.4** 状态机设计
  ```
  IDLE → FILTER → ERROR → UPDATE → OUTPUT → IDLE
    ↑                                        │
    └────────────────────────────────────────┘
  ```
  - ✅ 状态转换正确，无死锁

---

### Phase 3：验证与调试 ✅ 已完成

- [x] **T3.1** `tb_lms_long_run.v` - 长样本收敛测试
  - 运行 1000 个样本的收敛测试
  - 8 阶滤波器，μ = 0.05 (Q0.15: 1638)
  - ✅ MSE 下降 22 倍 (Early: 3.9M → Late: 181K)
  - ✅ 生成 `sim/lms_long_run_wave.vcd`

- [x] **T3.2** `tb_lms_matlab_compare.v` - MATLAB 联合验证
  - 确定性正弦波输入 (x = 0.5·sin(2πn/16))
  - 输出 CSV 格式数据 (n, x, d, y, e, w0-w3)
  - 50 样本对比，权重趋势与 MATLAB 一致
  - ✅ 生成 `sim/lms_matlab_compare_wave.vcd`

- [x] **T3.3** `tb_lms_boundary.v` - 边界条件测试
  - Test 1: μ = 0 权重不更新 ✅ PASS
  - Test 2: 全零输入 ✅ PASS
  - Test 3: 大步长发散测试 ✅ PASS (稳定)
  - Test 4: 最大值输入 (溢出测试) ✅ PASS
  - Test 5: 负值输入 ✅ PASS
  - ✅ 5/5 测试通过
  - 🐛 修复 Bug: 嵌套循环变量冲突 (i→j)
  - ✅ 生成 `sim/lms_boundary_wave.vcd`

- [x] **T3.4** 波形调试检查清单
  - [x] 确认复数乘法结果正确
  - [x] 确认累加器无溢出
  - [x] 确认权重更新时序正确
  - [x] 确认误差收敛趋势

**Bug 修复记录**:
| Bug | 文件 | 症状 | 根因 | 修复 |
|-----|------|------|------|------|
| 无限循环 | `tb_lms_boundary.v` | 程序挂起 | 嵌套 for 循环都用变量 `i` | 内层改用 `j` |

---

### Phase 4：文档整理 ✅ 已完成

- [x] **T4.1** 编写设计文档 `report_FPGA_design.md`
  - 模块接口说明
  - 时序图
  - 定点格式详解

- [x] **T4.2** 仿真结果报告
  - 收敛曲线数据
  - MATLAB vs Verilog 对比表
  - 测试结果统计

- [x] **T4.3** 问题与解决方案记录
  - Phase 1 Bug: SystemVerilog 语法需 `-g2012` 编译参数
  - Phase 2 Bug: FIR 滤波器端口声明语法修复
  - Phase 3 Bug: 嵌套循环变量冲突修复

---

## 4. 项目目录结构

```
e:\自适应滤波器\fpga\
├── doc\                          # 设计文档
│   └── lms_design.md
├── rtl\                          # Verilog 源代码
│   ├── complex_mult.v            # 复数乘法器
│   ├── delay_line.v              # 延迟线
│   ├── complex_mac.v             # 复数乘累加
│   ├── fir_filter.v              # FIR 滤波器
│   ├── lms_update.v              # 权重更新
│   └── lms_filter.v              # LMS 顶层
├── tb\                           # 测试平台
│   ├── tb_complex_mult.v
│   ├── tb_fir_filter.v
│   └── tb_lms_filter.v
├── sim\                          # 仿真输出
│   ├── *.vcd                     # 波形文件
│   └── *.out                     # 编译输出
├── scripts\                      # 仿真脚本
│   └── run_sim.bat
├── vectors\                      # 测试向量
│   ├── input_x.hex
│   ├── input_d.hex
│   ├── expected_y.hex
│   └── expected_w.hex
└── matlab\                       # MATLAB 辅助
    ├── lms_fixed_point.m         # 定点参考模型
    ├── gen_test_vectors.m        # 测试向量生成
    └── compare_results.m         # 结果对比
```

---

## 5. 仿真脚本模板

### run_sim.bat (Windows)

```batch
@echo off
echo === LMS Filter Simulation ===

REM 编译
echo [1/3] Compiling...
iverilog -o sim\tb_lms.out rtl\*.v tb\tb_lms_filter.v
if errorlevel 1 (
    echo Compile FAILED!
    pause
    exit /b 1
)

REM 仿真
echo [2/3] Simulating...
cd sim
vvp tb_lms.out
cd ..

REM 查看波形
echo [3/3] Opening waveform...
start gtkwave sim\lms_wave.vcd

echo === Done ===
pause
```

---

## 6. 关键设计要点

### 6.1 复数乘法实现

```verilog
// (a + jb)(c + jd) = (ac - bd) + j(ad + bc)
// 需要 4 次实数乘法，2 次加法

wire signed [31:0] ac = a_real * c_real;  // Q2.28
wire signed [31:0] bd = b_imag * d_imag;
wire signed [31:0] ad = a_real * d_imag;
wire signed [31:0] bc = b_imag * c_real;

wire signed [31:0] real_part = ac - bd;   // Q2.28
wire signed [31:0] imag_part = ad + bc;

// 截断回 Q1.14
wire signed [15:0] result_real = real_part[28:13];
wire signed [15:0] result_imag = imag_part[28:13];
```

### 6.2 防溢出策略

```verilog
// 累加器使用更宽位宽
reg signed [35:0] accumulator;  // Q4.31，防止 L=8 次累加溢出

// 饱和截断
function [15:0] saturate;
    input signed [35:0] value;
    begin
        if (value > 36'sd16383)       // > 0.99997 in Q1.14
            saturate = 16'h3FFF;
        else if (value < -36'sd16384) // < -1.0
            saturate = 16'hC000;
        else
            saturate = value[14:0];
    end
endfunction
```

### 6.3 权重更新核心

```verilog
// w_new = w_old + mu * conj(e) * x
// 步骤分解：
// 1. 计算 conj(e) = e_real - j*e_imag
// 2. 计算 mu_e = mu * conj(e)  (mu 是实数)
// 3. 对每个 k: delta_w[k] = mu_e * x[k]
// 4. w_new[k] = w_old[k] + delta_w[k]
```

---

## 7. 验证检查清单

### 7.1 单元测试

| 模块 | 测试项 | 通过标准 |
|------|--------|----------|
| complex_mult | 特殊值测试 | 结果与 MATLAB 一致 |
| complex_mult | 随机测试 100 组 | 误差 < 1 LSB |
| delay_line | 移位正确性 | 各抽头值正确 |
| fir_filter | 固定权重输出 | 与 MATLAB conv() 一致 |
| lms_update | 单步更新 | 与 MATLAB 定点模型一致 |

### 7.2 系统测试

| 场景 | 测试项 | 通过标准 |
|------|--------|----------|
| 收敛性 | 1000 样本 | MSE 下降 >20dB |
| 稳定性 | 长时间运行 | 无溢出、不发散 |
| 精度 | 与 MATLAB 对比 | 权重误差 < 5% |

---

## 8. 常见问题排查

| 问题 | 可能原因 | 解决方法 |
|------|----------|----------|
| 权重不更新 | update_en 未触发 | 检查状态机逻辑 |
| 输出全零 | 复数乘法错误 | 单独测试 complex_mult |
| 结果发散 | μ 太大或溢出 | 减小 μ，检查截断 |
| 与 MATLAB 不一致 | 定点格式不匹配 | 对齐 Q 格式 |

---

*更新日期：2025-11-28*
*工具链：iverilog + VVP + GTKWave*
*项目路径：`e:\自适应滤波器\fpga\`*
