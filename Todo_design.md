# 自适应滤波器系统设计 TODO（阶段规划稿）

> **状态更新**：2025-11-28 - 所有核心任务已完成 ✓

## 1. 设计目标与难点洞察
- **双视角统一性**：同一条信号链既要支持信道估计（识别传输特性）又要支持信道均衡（逆向还原输入）。核心难点在于抽象出统一的 FIR 自适应器接口，使 `x=y_n`、`d=u_n`/`u_{n-D}` 的差异仅体现在配置层。
- **复数随机过程建模**：发射机与噪声均使用 CSCG/CSGS 模型，需要保证随机数生成可复现（种子管理）并在脚本中保留统计验证钩子。
- **时变信道**：4 阶以上复 IIR + 旋转因子 `e^{jω_i n}` 使得系统存在慢变参数。需设计"静态调试 -> 时变扰动"两阶段流程，并在算法参数中暴露遗忘因子/步长等自适应手段。
- **算法多样性**：MMSE、最速下降、LMS、RLS 需共用同一数据视图与函数原型，同时允许不同的控制参数（步长、正则、遗忘、迭代次数）。

## 2. 模块划分与接口规划
| 模块 | 职责 | I/O 接口 (建议函数原型) | 备注 |
| --- | --- | --- | --- |
| `Transmitter` | 生成 3 阶复 AR 基带序列 `u_n` | `[u, meta] = gen_tx_signal(cfg_tx)`<br>Inputs: `cfg_tx` 包含 AR 系数、长度、随机种子。 | `meta` 返回真实 AR、噪声功率、随机种子，供复现实验。 |
| `Channel` | 复 IIR 信道 + 可选旋转扰动 | `[x_ch, state] = apply_channel(u, cfg_ch, meta)` | `state` 包含瞬时极点、零点历史，方便估计模块用于 ground truth。 |
| `NoiseInjector` | 叠加 CSCG 观测噪声 | `y = add_cscg_noise(x_ch, cfg_noise)` | 参数化 SNR；支持一次生成多条噪声以便蒙特卡洛平均。 |
| `DatasetBuilder` | 统一构造 `(x_n, d_n)` 滑动窗口 | `[X, D] = build_datasets(y, u, cfg_ds)` | 负责延迟 `D`、窗口长度 `L`、拆分训练/验证集。 |
| `AdaptiveCore` | 算法调度层 | `result = run_adaptive(algo, X, D, cfg_algo)` | `algo ∈ {"mmse","sd","lms","rls"}`；返回 `w_hist`, `e_hist`, `metrics`。 |
| `Evaluation` | 指标 & 图形输出 | `report = evaluate_system(results, cfg_eval)` | 统一生成 MSE 曲线、收敛表格、频谱图等，保存到 `figures/`. |

### 数据/配置统一约定
- **结构化配置**：采用 `cfg = struct('tx',..., 'ch',..., 'algo',...)`，并提供 `default_cfg = load_default_cfg(preset)`。
- **复数据格式**：全部信号均为行向量 `1×N`；滑动窗口输出 `X` 尺寸为 `L×T`（列向量表示最新样本）。
- **随机性管理**：在 `cfg_tx`/`cfg_noise` 中显式设置 `rng_seed`，所有模块统一调用 `rng(cfg.rng_seed,'twister')`。

## 3. 算法模块统一接口
```matlab
function result = run_adaptive(algo_name, X, D, cfg)
% X: L×T 输入滑动窗口；D: 1×T 参考序列
% cfg.common: struct('maxIter',..., 'initW', 'mode' ('est'/'eq'))
% cfg.algoSpecific: 子字段，如 stepSize, lambda, delta
```
**输出**：
- `result.w_hist` (L×T) 或最终权向量 `w_final`
- `result.err`：逐次误差、MSE
- `result.meta`：运行时间、迭代次数、是否收敛

**算法关注点**：
1. **MMSE**：基于 `R = X*X^H/T`、`p = X*conj(D)'/T` 解线性方程；提供 Tikhonov 正则。
2. **最速下降**：批量 `R,p` 先验；允许传入 `maxIter`、`mu_scale`；需保存 `μ(k)`。
3. **LMS**：逐点更新；需要支持 NLMS 选项与步长上限裁剪。
4. **RLS**：递归矩阵 `P` 更新；参数 `lambda`、`delta` 可多组试验。

## 4. 实验流程（Matlab 脚本级别）
1. `init_project.m`: 加载默认配置、创建输出目录、写入日志。
2. `run_design_baseline.m`: 静态信道估计基准实验，输出表格/图像。
3. `run_equalization_baseline.m`: 均衡模式实验，支持延迟 D 参数。
4. `run_parameter_scan.m`: 参数扫描批处理（SNR、滤波器阶数等）。
5. `analyze_results.m`: 汇总多次实验，生成报告所需的 `.mat` 与 `.md` 片段。

## 5. TODO 列表（按优先级）

### 配置层 ✓
- [x] 设计 `cfg_default = load_default_cfg(preset)`；涵盖 TX/Channel/Noise/Algo。
- [x] 实现统一的随机种子管理函数 `set_rng(seed)`。

### 信号链实现 ✓
- [x] `gen_tx_signal`: 生成 3 阶 CSCG AR 序列，并嵌入统计验证（可开关）。
- [x] `apply_channel`: 支持固定极点 + 可选旋转；输出中保留真实冲激响应。
- [x] `add_cscg_noise`: 根据目标 SNR 自动计算噪声方差。

### 数据集与参考构建 ✓
- [x] `build_datasets`: 根据模式（估计/均衡）输出 `(X,D)`，并可拆分 train/val。
- [x] 提供 `delay_manager` 工具，统一处理均衡器所需的 D taps。

### 算法核心 ✓
- [x] `run_adaptive`: 主调度，依据 `algo_name` 路由到子函数。
- [x] `algo_mmse`: 支持正则、矩阵条件数检测、发散保护。
- [x] `algo_sd`: 批量梯度 + 自适应步长（λ_max 估计）。
- [x] `algo_lms`: 标准 & NLMS；加入步长裁剪和数值监控。
- [x] `algo_rls`: 多 `(lambda, delta)` 组合批处理；暴露运行日志。

### 评估与可视化 ✓
- [x] `evaluate_system`: 输出 MSE 曲线、误差能量、系数误差图。
- [x] `plot_learning_curves`: 统一函数，可叠加多条曲线。
- [x] `plot_coeff_error`: 系数误差轨迹可视化。
- [x] `plot_scan_results`: 参数扫描结果可视化。
- [x] 生成 `figures/` 下统一命名（`design_taskX_caseY.png`），便于报告引用。

### 报告与自动化 ✓
- [x] `log_experiment`: 将配置、关键指标写入 `.json` 以便复现。
- [x] 更新 `report_design.md` 系统设计报告（中文版）。
- [x] 编写调试控制指南 `debug_guide.md`。

## 6. 新增实验与报告要求 ✓

### 收敛曲线 ✓
- [x] 对信道估计 & 均衡两种任务，分别输出四种算法的学习曲线。
- [x] 设计统一函数 `plot_learning_curves(results, mode)`。
- [x] 生成：`figures/design_estimation_mse_baseline.png`
- [x] 生成：`figures/design_estimation_coeff_baseline.png`
- [x] 生成：`figures/design_equalization_mse_equalization_D3.png`

### 参数扫描 ✓
- [x] 搭建 `run_parameter_scan.m` 批处理脚本。
- [x] 实现 SNR 扫描：`scans/scan_snr_*.mat`
- [x] 实现滤波器阶数扫描：`scans/scan_filterOrder_*.mat`
- [x] 生成：`figures/scan_snr_mse.png`
- [x] 生成：`figures/scan_filterOrder_mse.png`

### 调试流程 ✓
- [x] 在配置中加入 `cfg.debug.noise_free` 标志。
- [x] 提供 `noisefree` 预设。
- [x] 均衡器显式延迟 `D` 设置与文档说明。
- [x] 编写 `debug_guide.md` 调试控制指南。

### 报告撰写 ✓
- [x] 对每种算法撰写设计说明：目标函数、关键公式、实现细节。
- [x] 每幅性能图配套文字分析。
- [x] 调试过程与问题解决完整记录于 `report_design.md` 第 3 节。

## 7. 生成产物清单

### 核心脚本
| 文件 | 功能 |
|------|------|
| `load_default_cfg.m` | 配置加载（baseline/noisefree） |
| `run_design_baseline.m` | 信道估计基准实验 |
| `run_equalization_baseline.m` | 信道均衡基准实验 |
| `run_parameter_scan.m` | 参数扫描批处理 |
| `log_experiment.m` | JSON 日志序列化 |
| `evaluate_system.m` | 结果评估与图表生成 |

### 可视化工具
| 文件 | 功能 |
|------|------|
| `plot_learning_curves.m` | MSE 学习曲线 |
| `plot_coeff_error.m` | 系数误差轨迹 |
| `plot_scan_results.m` | 参数扫描结果 |

### 文档
| 文件 | 内容 |
|------|------|
| `report_design.md` | 综合实验报告（中文） |
| `debug_guide.md` | 调试控制指南 |
| `Todo_design.md` | 任务规划（本文件） |

## 8. 备注
- 所有 MATLAB 函数使用复数兼容的数据类型，并保持列向量习惯。
- 先完成静态信道闭环验证，再引入时变因素，防止问题难以定位。
- 每个模块编写独立单元测试（例如用已知 FIR/AR 系数验证估计器）。
- 所有随机过程使用显式种子保证可复现性。

---
*最后更新：2025-11-28*
