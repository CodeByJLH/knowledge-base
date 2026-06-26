# LaTeX 数学公式实际使用与语法教学指南

> **导言区标准配置** — 所有示例均依赖以下宏包, 请在文档开头引入:
>
> ```latex
> \usepackage{amsmath}   % 多行公式、align 等核心环境
> \usepackage{amssymb}   % 额外数学符号, 如 \mathbb
> \usepackage{bm}        % 完美加粗希腊字母等所有数学符号
> ```

---

## 1. 数学模式基础与结构

### 1.1 行内公式 vs. 独行公式

LaTeX 提供三种主要的数学书写环境, 核心区别在于排版位置与是否自动编号.

- `$ ... $` — 行内公式, 嵌入正文流中, 符号尺寸被压缩以适应行高.
- `\[ ... \]` — 独行居中公式, 不编号, 等价于 `equation*`.
- `\begin{equation} ... \end{equation}` — 独行公式, **自动添加编号**.

```latex
% 行内公式: 能量方程 $E = mc^2$ 是物理学的基石.

% 独行无编号公式
\[
  E = mc^2
\]

% 独行有编号公式
\begin{equation}
  E = mc^2
\end{equation}

% 在 equation 环境中取消编号 (用于多公式中单行抑制)
\begin{equation}
  a^2 + b^2 = c^2 \notag   % \nonumber 等价
\end{equation}
```

### 1.2 上标与下标的高级组合

`^` 表示上标, `_` 表示下标. **多字符时必须用花括号 `{}` 包裹**, 否则只有第一个字符生效.

```latex
% 错误写法 vs. 正确写法
$e^x^2$       % 编译报错, LaTeX 不允许连续上标
$e^{x^2}$     % 正确: 嵌套上标, 先计算内层 x^2

% 同时带上下标
$a_i^{(k)}$   % 下标 i, 上标 (k)

% 多字符必须加花括号
$x_{n+1}$     % 正确, 下标为 n+1
$x_n+1$       % 错误: 下标只有 n, +1 在公式外
```

---

## 2. 基础数学符号与算式绘制

### 2.1 分式与根式

三种分式命令在视觉尺寸上有明显差异:

- `\frac{}{}` — 自适应尺寸, 行内偏小, 独行正常.
- `\tfrac{}{}` — 强制使用行内(text)尺寸, 即使在独行公式中也小.
- `\dfrac{}{}` — 强制使用独行(display)尺寸, 即使在行内也大.

```latex
% 标准分式
\[
  \frac{a+b}{c-d}
\]

% 行内场景对比: $\tfrac{1}{2}$ 比 $\dfrac{1}{2}$ 更紧凑

% 根式: \sqrt[n]{x}
\[
  \sqrt{x^2 + y^2}, \quad \sqrt[3]{8} = 2
\]
```

### 2.2 希腊字母与直立体常数

常用希腊字母列举:

- 小写: `\alpha` `\beta` `\gamma` `\delta` `\epsilon` `\lambda` `\mu` `\pi` `\sigma` `\theta` `\omega`
- 大写: `\Gamma` `\Delta` `\Lambda` `\Sigma` `\Omega` `\Phi`

数学常数应使用直立体 `\mathrm{}` 以区别于变量:

```latex
% 变量 e 是斜体, 常数 e 应直立
$e$           % 斜体 — 表示一个普通变量
$\mathrm{e}$  % 直立体 — 表示自然常数

% 虚数单位与圆周率同理
$\mathrm{i}, \quad \pi$

% 完整示例
\[
  \mathrm{e}^{\mathrm{i}\pi} + 1 = 0
\]
```

### 2.3 常见数学运算符

直接输入英文字母(如 `sin`)会产生斜体, 必须使用专属命令以得到正确的直立体:

```latex
\[
  \lim_{x \to \infty} \frac{1}{x} = 0
\]

\[
  \sin^2\theta + \cos^2\theta = 1
\]

\[
  \ln(\mathrm{e}^x) = x, \quad \log_{10} 100 = 2
\]
```

### 2.4 关系运算符与箭头

```latex
% 关系运算符
$a \equiv b$      % 等价于 (恒等)
$a \approx b$     % 约等于
$a \neq b$        % 不等于
$a \propto b$     % 正比于
$x \in A$         % 属于
$A \subseteq B$   % 包含于

% 推导箭头
$x \rightarrow 0$     % 趋向
$P \Rightarrow Q$     % 蕴含
$P \iff Q$            % 当且仅当
```

---

## 3. 复杂公式与多行排版

### 3.1 多行公式对齐: `align` 与 `align*`

`align` 环境为每行自动编号, `align*` 取消所有编号. `&` 标记对齐锚点, `\\` 换行.

```latex
% 每行独立编号
\begin{align}
  f(x) &= (x+1)^2 \\
       &= x^2 + 2x + 1
\end{align}

% 无编号版本
\begin{align*}
  f(x) &= (x+1)^2 \\
       &= x^2 + 2x + 1
\end{align*}

% 多行中只让最后一行编号: 前面各行加 \notag
\begin{align}
  S &= 1 + 2 + \cdots + n \notag \\
    &= \frac{n(n+1)}{2}
\end{align}
```

### 3.2 矩阵排版

四种矩阵环境对应不同的边框样式:

- `matrix` — 无边框
- `pmatrix` — 圆括号 `( )`
- `bmatrix` — 方括号 `[ ]`
- `vmatrix` — 竖线 `| |`, 用于行列式

```latex
% 圆括号矩阵
\[
  \mathbf{A} =
  \begin{pmatrix}
    a_{11} & a_{12} & \cdots & a_{1n} \\
    a_{21} & a_{22} & \cdots & a_{2n} \\
    \vdots & \vdots & \ddots & \vdots \\  % \ddots 为对角线省略号
    a_{m1} & a_{m2} & \cdots & a_{mn}
  \end{pmatrix}
\]

% 行列式 (竖线边框)
\[
  \det(\mathbf{A}) =
  \begin{vmatrix}
    a & b \\
    c & d
  \end{vmatrix}
  = ad - bc
\]
```

### 3.3 分段函数与大括号

`cases` 环境是分段函数的标准写法. `\text{}` 用于在公式内插入普通文字.

```latex
% 标准 cases 用法
\[
  f(x) =
  \begin{cases}
    x^2,      & x \geq 0 \\
    -x,       & x < 0
  \end{cases}
\]

% 自定义单侧大括号: \left\{ 与 \right. (右侧为隐形点)
\[
  \left\{
  \begin{aligned}
    2x + y  &= 5 \\
    x  - y  &= 1
  \end{aligned}
  \right.
\]

% 使用 \text{} 插入中文条件说明
\[
  f(x) =
  \begin{cases}
    1, & \text{若 } x > 0 \\
    0, & \text{其他}
  \end{cases}
\]
```

---

## 4. 符号修饰, 间距微调与字体控制

### 4.1 弹性定界符

括号高度必须与内容匹配, 使用 `\left` 和 `\right` 实现自动缩放:

```latex
% 没有自动缩放 — 括号太小, 视觉难看
\[
  ( \frac{a}{b} )
\]

% 正确写法 — 括号随分式自动伸缩
\[
  \left( \frac{a}{b} \right)
\]

% 同样适用于方括号与花括号
\[
  \left[ \frac{d}{dx} f(x) \right]_{x=0}
\]

\[
  \left\{ \frac{n(n+1)}{2} \right\}
\]
```

### 4.2 变量顶部修饰

```latex
$\vec{v}$          % 向量箭头
$\hat{x}$          % 估计量/单位向量 (小帽)
$\widehat{XY}$     % 宽帽, 覆盖多字符
$\bar{x}$          % 均值符号 (短横线)
$\overline{AB}$    % 宽上横线
$\dot{x}$          % 一阶导数 (牛顿记法)
$\ddot{x}$         % 二阶导数
```

### 4.3 数学字体

```latex
$\mathbb{R}$       % 实数集 (需 amssymb)
$\mathbb{C}$       % 复数集
$\mathbb{Z}$       % 整数集

$\mathbf{A}$       % 数学黑体 — 矩阵与向量 (仅拉丁字母有效)
$\bm{\alpha}$      % bm 宏包 — 可加粗希腊字母等所有符号

$\mathcal{L}$      % 花体算子 — 拉普拉斯变换, 损失函数
$\mathcal{F}$      % 傅里叶变换
```

### 4.4 微观间距调整

积分符号与微分算子之间需要手动插入小空格 `\,`:

```latex
% 无间距 vs. 有间距 (排版标准推荐后者)
$\int f(x)dx$        % 拥挤
$\int f(x) \, dx$    % 正确: 微分算子前加 \,

% 常用间距命令由小到大
% \,   细空格  (约 3/18 em)
% \;   中空格  (约 5/18 em)
% \quad    一个 em 宽
% \qquad   两个 em 宽

\[
  \int_{0}^{\infty} f(x) \, dx
  \quad \text{vs.} \quad
  \sum_{i=1}^{n} a_i \; b_i
\]
```

---

## 5. 经典公式复现集

### 5.1 勾股定理与二次方程求根公式

```latex
% 勾股定理
\[
  a^2 + b^2 = c^2
\]

% 二次方程 ax^2 + bx + c = 0 的求根公式
% \pm 表示正负号
\[
  x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}
\]
```

**排版要点:** `\pm` 输出 ±, 分子分母用花括号整体包裹传入 `\frac`.

---

### 5.2 欧拉公式与正态分布概率密度函数

```latex
% 欧拉公式: 常数用直立体
\[
  \mathrm{e}^{\mathrm{i}\pi} + 1 = 0
\]

% 正态分布 PDF: 上下标嵌套 + 弹性括号
\[
  f(x) = \frac{1}{\sigma\sqrt{2\pi}}
         \exp\!\left( -\frac{(x-\mu)^2}{2\sigma^2} \right)
\]
```

**排版要点:** `\exp` 是运算符命令, `\!` 是负间距, 消除 `\exp` 与括号之间的多余空白.

---

### 5.3 傅里叶变换 (积分上下限)

```latex
% 连续傅里叶变换
% \hat{f} 表示频域函数, \mathrm{e}^{...} 为指数核
\[
  \hat{f}(\xi) = \int_{-\infty}^{+\infty} f(x) \,
                 \mathrm{e}^{-2\pi\mathrm{i} x \xi} \, dx
\]
```

**排版要点:** 积分上下限直接跟在 `\int` 后以 `_` 和 `^` 写出, 独行公式中会自动显示为上下方式.

---

### 5.4 麦克斯韦方程组 (偏微分与向量加粗)

```latex
% 麦克斯韦方程组微分形式 (高斯单位制)
% \nabla 为哈密顿算子, \partial 为偏微分符号
% \cdot 为点积, \times 为叉积
\begin{align*}
  \nabla \cdot \bm{E}  &= \frac{\rho}{\varepsilon_0} \\[6pt]
  \nabla \cdot \bm{B}  &= 0 \\[6pt]
  \nabla \times \bm{E} &= -\frac{\partial \bm{B}}{\partial t} \\[6pt]
  \nabla \times \bm{B} &= \mu_0 \bm{J}
                          + \mu_0\varepsilon_0 \frac{\partial \bm{E}}{\partial t}
\end{align*}
```

**排版要点:** `\\[6pt]` 在换行的同时增加 6pt 行间距, 改善多行公式的可读性.

---

### 5.5 带约束的优化问题

```latex
% 带约束条件的最小化问题
% \text{} 插入 "subject to" 等说明性文字
\begin{align*}
  \min_{\bm{w}} \quad & \frac{1}{2} \|\bm{w}\|^2 \\
  \text{s.t.}   \quad & y_i (\bm{w}^\top \bm{x}_i + b) \geq 1,
                        \quad \forall i = 1, \ldots, n
\end{align*}
```

**排版要点:** `\min_{\bm{w}}` 将 `\bm{w}` 置于 min 正下方 (独行模式), `\|\|` 输出双竖线范数符号, `\top` 输出矩阵转置符号 ⊤.

---

## 6. 公式标签与交叉引用

### 6.1 为公式设置标签

在 `equation` 或 `align` 环境中使用 `\label{eq:名称}` 绑定唯一标识符:

```latex
\begin{equation}
  \label{eq:quadratic}   % 绑定标签, 命名前缀 eq: 是约定俗成
  x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}
\end{equation}

% align 中为特定行贴标签
\begin{align}
  E &= mc^2 \label{eq:einstein} \\
  F &= ma   \label{eq:newton}
\end{align}
```

### 6.2 在正文中引用公式

```latex
% \ref 输出纯数字编号, \eqref 输出带括号的编号 — 推荐使用后者
见公式~\eqref{eq:quadratic}, 可以求得方程的两根.

% 实际渲染效果示例:
% 见公式 (1), 可以求得方程的两根.
```

**核心优势:** 当文档结构调整导致公式顺序变化时, 所有 `\eqref` 引用处的编号会在下次编译后**自动更新**, 彻底消除手动维护编号的风险.

> **编译提示:** 交叉引用需要**编译两次**才能正确显示编号 (第一次写入 `.aux` 文件, 第二次读取).

---

## 附录: 高频符号速查

**求和与积分:**

- `\sum_{i=1}^{n}` — 求和 ∑
- `\prod_{i=1}^{n}` — 连乘 ∏
- `\int_{a}^{b}` — 积分
- `\iint` / `\iiint` — 二重/三重积分
- `\oint` — 环路积分

**集合与逻辑:**

- `\forall` — 全称量词 ∀
- `\exists` — 存在量词 ∃
- `\emptyset` — 空集 ∅
- `\cup` / `\cap` — 并集/交集

**其他常用:**

- `\infty` — 无穷大 ∞
- `\partial` — 偏微分符号 ∂
- `\nabla` — 哈密顿算子 ∇
- `\cdot` — 点乘 ·
- `\times` — 叉乘 ×
- `\oplus` — 直和/异或 ⊕
