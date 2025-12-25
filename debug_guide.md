# 调试控制指南

本文档说明自适应滤波器系统中的调试功能与开关配置。

---

## 1. 调试开关 (`cfg.debug`)

### 1.1 噪声关闭模式

```matlab
cfg.debug.noise_free = true;  % 关闭观测噪声
```

**用途**：
- 验证算法在无噪声条件下的收敛性
- 确认信道估计是否达到理论最优
- 排查因噪声导致的数值问题

**使用方法**：
```matlab
% 方法 1：使用 noisefree 预设
cfg = load_default_cfg('noisefree');

% 方法 2：手动设置
cfg = load_default_cfg('baseline');
cfg.noise.sigma2 = 0;
cfg.noise.snr_dB = inf;
cfg.debug.noise_free = true;
```

**预期行为**：
- MMSE 应达到接近零的 MSE（受浮点精度限制）
- LMS/RLS 应收敛至与 MMSE 相同的稳态

### 1.2 断言级别

```matlab
cfg.debug.assertionLevel = 'basic';   % 基础检查
cfg.debug.assertionLevel = 'strict';  % 严格检查
cfg.debug.assertionLevel = 'none';    % 关闭检查
```

**检查内容**：
| 级别 | 检查项 |
|------|--------|
| none | 不执行任何检查 |
| basic | 信号有限性、配置完整性 |
| strict | 极点稳定性、条件数、统计验证 |

### 1.3 中间结果保存

```matlab
cfg.debug.saveIntermediate = true;
```

启用后，各模块将保存中间变量供调试：
- `gen_tx_signal`: 保存驱动噪声序列
- `apply_channel`: 保存滤波器状态
- `build_datasets`: 保存索引映射

---

## 2. 延迟管理 (`delay_manager.m`)

### 2.1 延迟参数 D

```matlab
cfg.dataset.delay = D;  % 参考信号延迟
```

**信道估计模式** (`mode = 'estimation'`)：
- 期望信号：$d_n = y_{n+D}$（未来的接收信号）
- 滤波器估计信道冲激响应

**信道均衡模式** (`mode = 'equalization'`)：
- 期望信号：$d_n = u_{n-D}$（过去的发送信号）
- 滤波器补偿信道失真

### 2.2 延迟选择建议

| 场景 | 推荐 D | 理由 |
|------|--------|------|
| 信道估计 | 0 | 估计当前信道响应 |
| 信道均衡（因果） | L/2 ~ L | 平衡预测与平滑 |
| 信道均衡（非因果） | 0 | 仅用于离线处理 |

### 2.3 延迟验证

```matlab
% 检查延迟设置的有效性
[refValues, keptIdx, refIdx] = delay_manager(u, sampleIdx, D, mode);
fprintf('有效样本数: %d (原始: %d)\n', numel(keptIdx), numel(sampleIdx));
fprintf('延迟 D = %d, 模式 = %s\n', D, mode);
```

---

## 3. 稳定性检查

### 3.1 AR 发射机极点检查

```matlab
% 检查 AR 滤波器稳定性
arCoeffs = cfg.tx.arCoeffs;
poles = roots([1, -arCoeffs]);
maxPole = max(abs(poles));
fprintf('AR 最大极点模: %.4f\n', maxPole);
if maxPole >= 1
    warning('AR 滤波器不稳定！');
end
```

### 3.2 IIR 信道极点检查

```matlab
% 检查信道稳定性
denom = cfg.channel.denominator;
poles = roots(denom);
maxPole = max(abs(poles));
fprintf('信道最大极点模: %.4f\n', maxPole);
if maxPole >= 1
    warning('IIR 信道不稳定！');
end
```

### 3.3 自动稳定化

启用 `cfg.tx.stabilityGuard = true` 后，`gen_tx_signal` 将自动检测并缩放不稳定系数：

```matlab
cfg.tx.stabilityGuard = true;
cfg.tx.maxPoleRadius = 0.95;  % 最大允许极点模
```

---

## 4. 算法发散检测

### 4.1 LMS/RLS 发散保护

当权向量范数超过阈值时自动终止：

```matlab
% 在 algo_lms.m 和 algo_rls.m 中
if norm(w) > 1e6
    warning('算法发散，提前终止');
    break;
end
```

### 4.2 MMSE 条件数检查

```matlab
% 在 algo_mmse.m 中
condR = cond(R);
if condR > 1e12
    warning('矩阵病态，增加正则化');
    R = R + (condR * 1e-12) * eye(size(R));
end
```

---

## 5. 日志与可视化

### 5.1 启用详细日志

```matlab
cfg.logging.enable = true;
cfg.logging.logFile = 'logs/debug_run.json';
```

### 5.2 使用 log_experiment

```matlab
summary = run_design_baseline('baseline');
logPath = log_experiment(summary, 'prefix', 'debug', 'verbose', true);
```

### 5.3 诊断图表

```matlab
% 生成学习曲线
plot_learning_curves(mseCurves, labels, cfg, 'estimation', 'mse', 'debug');

% 生成系数误差曲线
plot_coeff_error(coeffCurves, labels, cfg, 'estimation', 'debug');
```

---

## 6. 常见问题排查

### 6.1 NaN/Inf 输出

**症状**：MSE 返回 NaN，信号包含 Inf

**检查步骤**：
1. 验证 AR 极点：`max(abs(roots([1, -cfg.tx.arCoeffs])))`
2. 验证信道极点：`max(abs(roots(cfg.channel.denominator)))`
3. 检查信号有限性：`max(abs(u))`, `max(abs(y))`

### 6.2 算法不收敛

**症状**：MSE 不下降或持续震荡

**检查步骤**：
1. LMS 步长过大？降低 `cfg.algorithms.lms.stepSize`
2. RLS 遗忘因子过小？增加 `cfg.algorithms.rls.lambda`
3. 数据集过短？增加 `cfg.tx.length`

### 6.3 均衡效果差

**症状**：均衡模式 MSE 远高于估计模式

**检查步骤**：
1. 延迟 D 设置是否合理？尝试 D = L/2
2. 信道零点是否位于单位圆附近？（难以均衡）
3. 滤波器阶数是否足够？增加 `cfg.dataset.windowLength`

---

*最后更新：2025-11-28*
