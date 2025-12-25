# MMSE (LS) 算法的信道估计与均衡

## 1. 概述

在现代通信系统中，信道估计和均衡是确保可靠数据传输的关键技术。最小均方误差（MMSE）和最小二乘（LS）算法作为经典的自适应滤波方法，广泛应用于信道估计和均衡领域。本章节将详细介绍这两种算法的原理、实现过程以及在通信系统中的应用。

## 2. 系统模型

### 2.1 发射机模型

发射机使用至少三阶的复AR过程生成训练序列 $n_u[k]$：

$$n_u[k] = \sum_{i=1}^{p} a_i n_u[k-i] + w[k]$$

其中：
- $p \ge 3$ 为AR过程的阶数
- $a_i$ 为复系数
- $w[k]$ 为复高斯白噪声（CSCG），方差 $\sigma_w^2$

**具体参数设置**：
- 阶数：$p = 3$
- 系数：$a_1 = 0.5 + 0.2j, a_2 = -0.3 + 0.1j, a_3 = 0.1 - 0.2j$
- 噪声方差：$\sigma_w^2 = 0.1$

### 2.2 信道模型

信道采用至少四阶的复IIR（AR）滤波器模型：

$$n_y[k] = \sum_{j=1}^{M} b_j n_y[k-j] + n_u[k] + n_v[k]$$

其中：
- $M \ge 4$ 为IIR滤波器的阶数
- $b_j$ 为复系数
- $n_v[k]$ 为观测噪声（CSCG），方差 $\sigma_0^2$

**具体参数设置**：
- 阶数：$M = 4$
- 系数：$b_1 = 0.8 - 0.1j, b_2 = -0.4 + 0.2j, b_3 = 0.2 + 0.1j, b_4 = -0.1 - 0.1j$
- 观测噪声方差：$\sigma_0^2 = 0.01$

### 2.3 信道估计与均衡模型

#### 2.3.1 信道估计

信道估计器采用 $N$ 阶FIR滤波器结构，输入为 $n_u[k]$，输出为 $\hat{n}_y[k]$：

$$\hat{n}_y[k] = \mathbf{w}_e^H \mathbf{x}_e[k]$$

其中：
- $\mathbf{w}_e = [w_{e,0}, w_{e,1}, \dots, w_{e,N-1}]^H$ 为估计器的复系数向量
- $\mathbf{x}_e[k] = [n_u[k], n_u[k-1], \dots, n_u[k-N+1]]^H$ 为输入向量

#### 2.3.2 信道均衡

信道均衡器采用 $K$ 阶FIR滤波器结构，输入为 $n_y[k]$，输出为 $\hat{n}_u[k]$：

$$\hat{n}_u[k] = \mathbf{w}_q^H \mathbf{x}_q[k]$$

其中：
- $\mathbf{w}_q = [w_{q,0}, w_{q,1}, \dots, w_{q,K-1}]^H$ 为均衡器的复系数向量
- $\mathbf{x}_q[k] = [n_y[k], n_y[k-1], \dots, n_y[k-K+1]]^H$ 为输入向量

### 2.4 信号演变具体案例

为了直观理解信号在系统中的流动，我们观察前两个时刻的数值演变（假设初始状态为零，且忽略微小的观测噪声 $n_v$）：

**时刻 $k=0$：**
1. **发射机**：产生激励 $w[0] = 1.0 + 0.0j$。
   - 训练序列：$n_u[0] = a_1(0) + a_2(0) + a_3(0) + w[0] = 1.0 + 0.0j$
2. **信道**：接收 $n_u[0]$。
   - 输出序列：$n_y[0] = b_1(0) + \dots + n_u[0] = 1.0 + 0.0j$

**时刻 $k=1$：**
1. **发射机**：产生激励 $w[1] = 0$。
   - 训练序列：$n_u[1] = a_1 n_u[0] + w[1] = (0.5 + 0.2j)(1.0) = 0.5 + 0.2j$
   - *注：发射机 AR 模型使信号产生了时间相关性。*
2. **信道**：接收 $n_u[1]$。
   - 输出序列：$n_y[1] = b_1 n_y[0] + n_u[1] = (0.8 - 0.1j)(1.0) + (0.5 + 0.2j) = 1.3 + 0.1j$
   - *注：信道 IIR 特性进一步叠加了历史输出的影响，导致信号幅度增大且相位偏移。*

**时刻 $k=2$：**
1. **发射机**：
   - 训练序列：$n_u[2] = a_1 n_u[1] + a_2 n_u[0] = (0.5 + 0.2j)(0.5 + 0.2j) + (-0.3 + 0.1j)(1.0) = -0.09 + 0.3j$
2. **信道**：
   - 输出序列：$n_y[2] = b_1 n_y[1] + b_2 n_y[0] + n_u[2] = (0.8 - 0.1j)(1.3 + 0.1j) + (-0.4 + 0.2j)(1.0) + (-0.09 + 0.3j) = 0.56 + 0.45j$

**时刻 $k=3$：**
1. **发射机**：
   - 训练序列：$n_u[3] = a_1 n_u[2] + a_2 n_u[1] + a_3 n_u[0] = -0.175 - 0.078j$
2. **信道**：
   - 输出序列：$n_y[3] = b_1 n_y[2] + b_2 n_y[1] + b_3 n_y[0] + n_u[3] = -0.022 + 0.546j$

通过此案例可见，接收端信号 $n_y[k]$ 是发送激励 $w[k]$ 经过发射机“着色”和信道“畸变”后的复杂叠加，自适应滤波器的任务便是从 $n_y[k]$ 中逆向提取出 $n_u[k]$ 或估计信道参数。

## 3. MMSE 算法原理

### 3.1 基本思想

MMSE算法的目标是最小化估计误差的均方值：

$$J(\mathbf{w}) = E[ | d(k) - \mathbf{w}^H \mathbf{x}(k) |^2 ]$$

其中：
- $d(k)$ 为期望输出
- $\mathbf{w}$ 为滤波器系数向量
- $\mathbf{x}(k)$ 为输入向量

### 3.2 最优解推导

将代价函数展开：

$$J(\mathbf{w}) = E[|d(k)|^2] - \mathbf{w}^H \mathbf{r}_{xd} - \mathbf{r}_{xd}^H \mathbf{w} + \mathbf{w}^H \mathbf{R}_{xx} \mathbf{w}$$

其中：
- $\mathbf{R}_{xx} = E[ \mathbf{x}(k) \mathbf{x}^H(k) ]$ 为输入自相关矩阵
- $\mathbf{r}_{xd} = E[ \mathbf{x}(k) d^*(k) ]$ 为输入与期望输出的互相关向量

对 $\mathbf{w}$ 求导并令其为零：

$$\nabla J(\mathbf{w}) = -2\mathbf{r}_{xd} + 2\mathbf{R}_{xx}\mathbf{w} = \mathbf{0}$$

得到最优解：

$$\mathbf{w}_{\text{opt}} = \mathbf{R}_{xx}^{-1} \mathbf{r}_{xd}$$

## 4. LS 算法原理

### 4.1 基本思想

LS算法的目标是最小化有限数据窗口内的误差平方和：

$$J(\mathbf{w}) = \sum_{k=1}^{L} | d(k) - \mathbf{w}^H \mathbf{x}(k) |^2$$

其中：
- $L$ 为数据窗口长度

### 4.2 最优解推导

将代价函数表示为矩阵形式：

$$J(\mathbf{w}) = \| \mathbf{d} - \mathbf{X}\mathbf{w} \|^2$$

其中：
- $\mathbf{d} = [d(1), d(2), \dots, d(L)]^H$
- $\mathbf{X} = [\mathbf{x}(1), \mathbf{x}(2), \dots, \mathbf{x}(L)]^H$

对 $\mathbf{w}$ 求导并令其为零：

$$\nabla J(\mathbf{w}) = -2\mathbf{X}^H(\mathbf{d} - \mathbf{X}\mathbf{w}) = \mathbf{0}$$

得到最优解：

$$\hat{\mathbf{w}} = (\mathbf{X}^H \mathbf{X})^{-1} \mathbf{X}^H \mathbf{d}$$

## 5. 信道估计应用

### 5.1 基于MMSE的信道估计

对于信道估计，期望输出 $d(k) = n_y(k)$，输入向量 $\mathbf{x}(k) = \mathbf{x}_e(k)$。因此：

$$\mathbf{R}_{xx} = E[ \mathbf{x}_e(k) \mathbf{x}_e^H(k) ]$$
$$\mathbf{r}_{xd} = E[ \mathbf{x}_e(k) n_y^*(k) ]$$

最优估计器系数为：

$$\mathbf{w}_{e,\text{opt}} = \mathbf{R}_{xx}^{-1} \mathbf{r}_{xd}$$

### 5.2 基于LS的信道估计

使用长度为 $L$ 的训练序列，构造数据矩阵：

$$\mathbf{X}_e = [\mathbf{x}_e(1), \mathbf{x}_e(2), \dots, \mathbf{x}_e(L)]^H$$
$$\mathbf{y} = [n_y(1), n_y(2), \dots, n_y(L)]^H$$

LS估计器系数为：

$$\hat{\mathbf{w}}_e = (\mathbf{X}_e^H \mathbf{X}_e)^{-1} \mathbf{X}_e^H \mathbf{y}$$

## 6. 信道均衡应用

### 6.1 基于MMSE的信道均衡

对于信道均衡，期望输出 $d(k) = n_u(k-D)$（$D$ 为延迟），输入向量 $\mathbf{x}(k) = \mathbf{x}_q(k)$。因此：

$$\mathbf{R}_{xx} = E[ \mathbf{x}_q(k) \mathbf{x}_q^H(k) ]$$
$$\mathbf{r}_{xd} = E[ \mathbf{x}_q(k) n_u^*(k-D) ]$$

最优均衡器系数为：

$$\mathbf{w}_{q,\text{opt}} = \mathbf{R}_{xx}^{-1} \mathbf{r}_{xd}$$

### 6.2 基于LS的信道均衡

使用长度为 $L$ 的训练序列，构造数据矩阵：

$$\mathbf{X}_q = [\mathbf{x}_q(1), \mathbf{x}_q(2), \dots, \mathbf{x}_q(L)]^H$$
$$\mathbf{u} = [n_u(1-D), n_u(2-D), \dots, n_u(L-D)]^H$$

LS均衡器系数为：

$$\hat{\mathbf{w}}_q = (\mathbf{X}_q^H \mathbf{X}_q)^{-1} \mathbf{X}_q^H \mathbf{u}$$

## 7. 具体案例分析

### 7.1 信道估计案例

**参数设置**：
- 发射机：三阶AR过程，系数 $a_1 = 0.5 + 0.2j, a_2 = -0.3 + 0.1j, a_3 = 0.1 - 0.2j$
- 信道：四阶IIR滤波器，系数 $b_1 = 0.8 - 0.1j, b_2 = -0.4 + 0.2j, b_3 = 0.2 + 0.1j, b_4 = -0.1 - 0.1j$
- 噪声方差：$\sigma_0^2 = 0.01$
- 估计器阶数：$N = 5$
- 训练序列长度：$L = 20$

**训练序列生成**：

使用上述参数生成训练序列 $n_u[k]$ 和接收序列 $n_y[k]$。

**LS估计过程**：

1. 构造输入矩阵 $\mathbf{X}_e$（示意）：

   $$\mathbf{X}_e = \begin{bmatrix} n_u[1] & n_u[0] & n_u[-1] & n_u[-2] & n_u[-3] \\ n_u[2] & n_u[1] & n_u[0] & n_u[-1] & n_u[-2] \\ \vdots & \vdots & \vdots & \vdots & \vdots \\ n_u[20] & n_u[19] & n_u[18] & n_u[17] & n_u[16] \end{bmatrix}$$

2. 构造输出向量 $\mathbf{y}$：

   $$\mathbf{y} = [n_y[1], n_y[2], \dots, n_y[20]]^H$$

3. 计算自相关矩阵：$\mathbf{X}_e^H \mathbf{X}_e$

4. 计算逆矩阵：$(\mathbf{X}_e^H \mathbf{X}_e)^{-1}$

5. 计算LS估计器系数：

   $$\hat{\mathbf{w}}_e = (\mathbf{X}_e^H \mathbf{X}_e)^{-1} \mathbf{X}_e^H \mathbf{y}$$

**结果示例**：

$$\hat{\mathbf{w}}_e = [0.98 + 0.02j, 0.79 - 0.11j, -0.38 + 0.21j, 0.19 + 0.09j, -0.09 - 0.11j]^H$$

### 7.2 信道均衡案例

**参数设置**：
- 均衡器阶数：$K = 6$
- 延迟：$D = 3$
- 训练序列长度：$L = 20$

**LS均衡过程**：

1. 构造输入矩阵 $\mathbf{X}_q$（示意）：

   $$\mathbf{X}_q = \begin{bmatrix} n_y[1] & n_y[0] & n_y[-1] & n_y[-2] & n_y[-3] & n_y[-4] \\ n_y[2] & n_y[1] & n_y[0] & n_y[-1] & n_y[-2] & n_y[-3] \\ \vdots & \vdots & \vdots & \vdots & \vdots & \vdots \\ n_y[20] & n_y[19] & n_y[18] & n_y[17] & n_y[16] & n_y[15] \end{bmatrix}$$

2. 构造期望输出向量 $\mathbf{u}$：

   $$\mathbf{u} = [n_u[-2], n_u[-1], n_u[0], n_u[1], \dots, n_u[17]]^H$$

3. 计算自相关矩阵：$\mathbf{X}_q^H \mathbf{X}_q$

4. 计算逆矩阵：$(\mathbf{X}_q^H \mathbf{X}_q)^{-1}$

5. 计算LS均衡器系数：

   $$\hat{\mathbf{w}}_q = (\mathbf{X}_q^H \mathbf{X}_q)^{-1} \mathbf{X}_q^H \mathbf{u}$$

**结果示例**：

$$\hat{\mathbf{w}}_q = [0.12 + 0.03j, 0.56 - 0.12j, 0.98 + 0.01j, -0.45 + 0.23j, 0.18 - 0.11j, -0.07 + 0.05j]^H$$

## 8. 性能分析

### 8.1 均方误差（MSE）

MSE是衡量估计/均衡性能的重要指标：

$$\text{MSE} = E[ | d(k) - \hat{d}(k) |^2 ]$$

对于信道估计：
$$\text{MSE}_e = E[ | n_y(k) - \hat{n}_y(k) |^2 ]$$

对于信道均衡：
$$\text{MSE}_q = E[ | n_u(k) - \hat{n}_u(k) |^2 ]$$

### 8.2 MMSE与LS的比较

| 性能指标 | MMSE | LS |
|---------|------|----|
| 理论最优性 | 最优（统计意义上） | 最优（有限数据） |
| 计算复杂度 | 高（需要统计信息） | 中（矩阵求逆） |
| 收敛性能 | 好 | 依赖数据长度 |
| 噪声鲁棒性 | 强 | 中等 |

## 9. 结论

MMSE和LS算法作为经典的自适应滤波方法，在信道估计和均衡领域具有重要的应用价值。MMSE算法在统计意义上具有最优性能，但需要知道信道的统计特性；而LS算法仅需要有限的训练数据，实现相对简单。在实际应用中，应根据具体系统需求选择合适的算法。

通过本章节的学习，我们深入理解了MMSE和LS算法的原理、实现过程以及在通信系统中的应用。这些知识将为后续学习更复杂的自适应滤波算法奠定基础。