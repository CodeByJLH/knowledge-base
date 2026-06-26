# LaTeX 图片排版全景实战与避坑指南

---

## 1. 图片浮动体 (Floats) 的底层宿命与失控自救

### 1.1 浮动队列机制: 图片为什么会"离家出走"

LaTeX 的排版引擎并不像 Word 那样"所见即所得". 每一个 `figure` 环境在被编译器扫描到时, 都不会立刻被放置在源码对应的位置, 而是被推入一条内部的**浮动等待队列 (Float Queue)**. 编译器随后根据一套复杂的内置算法来决定将队列中的浮动体安置在何处.

这套算法的核心判断依据是:

- **可用空间**: 当前页面剩余的垂直空间是否足以容纳该图片.
- **放置参数**: `\begin{figure}[...]` 中指定的位置偏好.
- **全局平衡计数器**: LaTeX 内置的 `topfraction`, `bottomfraction`, `textfraction` 等参数, 限制了同一页面中图片区域占页面总面积的最大比例 (默认值往往非常保守).

当文档中**图片数量多而文字段落短**时, 浮动队列会迅速积压. 由于每一页的文字量不足以"消化"算法所要求的文字与图片的比例, 图片会被不断推迟, 最终在文章末尾 `\end{document}` 前被 LaTeX 强制集体倾泻出来. 这就是"图片集体离家出走"跑到文章尾部的根本原因.

---

### 1.2 放置参数的潜规则: 逐字拆解每一个选项

`\begin{figure}[htbp]` 中括号里的每个字母都是一条独立的**位置许可令**, 含义如下:

- **`h` (here)**: 允许图片放在源码的当前位置. 注意: LaTeX 只是"允许", 若当前位置剩余空间不足, 它会跳过此许可令, 尝试下一条.
- **`t` (top)**: 允许将图片放到当前页或后续页的**顶部浮动区域**.
- **`b` (bottom)**: 允许将图片放到当前页或后续页的**底部浮动区域**.
- **`p` (page)**: 允许将图片单独放到一个**专用浮动页 (Float Page)**, 该页不含正文.
- **`!` (override)**: 强制覆盖 LaTeX 的内置平衡美观算法 (忽略 `topfraction` 等限制). 写在其他参数前面, 如 `[!ht]`.

**为什么单写 `[h]` 是最危险的排版禁忌?**

单独使用 `[h]` 意味着: 只有在当前位置有足够空间时才放置, 否则... 什么都不做. LaTeX 不会尝试 `t`, `b`, `p` 作为退路. 一旦当前位置空间不足, 这张图片就会被永久悬挂在浮动队列中, **阻塞后续所有浮动体的排版**, 直到编译器在后续页面中找到满足 `[h]` 的位置. 在极端情况下这会导致排版系统**死锁**, 大量图片卡死在队列里. 正确做法是至少提供一个退路选项: `[ht]` 或 `[htbp]`.

---

### 1.3 绝对不浮动的代价: `[H]` 控制符

`float` 宏包提供了 `[H]` 参数, 它的含义是**强制将图片精确放置在源码当前位置, 不允许浮动**. 这是一个核武器级别的控制手段.

```latex
% 导言区引入 float 宏包
\usepackage{float}

\begin{figure}[H]   % [H] 强制原位放置, 绝不浮动
  \centering
  \includegraphics[width=0.8\linewidth]{example-image}
  \caption{强制定位的示意图}
  \label{fig:forced}
\end{figure}
```

**`[H]` 的代价与副作用:**

- 当图片恰好处于页面接近底部的位置时, LaTeX 会强行在当前页放置图片. 若图片高度超过剩余空间, 它会被推到下一页, 但当前页的剩余空间**不会被任何正文填充**, 从而在页面底部留下一大片刺眼的空白.
- 大量使用 `[H]` 会完全破坏 LaTeX 引以为傲的全局排版美感优化, 生成视觉上参差不齐的文档.
- **建议**: 仅在最终提交前、对少数必须锚定位置的图片使用 `[H]`, 不要作为默认习惯.

---

### 1.4 终极清除屏障: `\clearpage` 与 `\FloatBarrier`

当浮动队列积压严重时, 需要主动干预. 有两种层次的手段:

**手段一: `\clearpage` — 强行清空队列并换页**

`\clearpage` 会强制 LaTeX 立刻将浮动队列中**所有积压的浮动体全部输出**, 然后另起新页.

```latex
...这一节的正文结束...

\clearpage  % 强制输出所有积压图片, 然后换页

\section{下一节}   % 新的一节从新页开始
...
```

- **适用场景**: 章节与章节之间, 每一章结束时清空浮动队列.
- **副作用**: 必然产生换页动作, 可能在某一页留白.

**手段二: `\FloatBarrier` — 不换页的隐形死墙**

`placeins` 宏包提供的 `\FloatBarrier` 是更精细的工具. 它在当前位置竖起一道**浮动体无法逾越的屏障**, 强制所有在屏障前声明的浮动体必须在屏障位置之前被输出, 但**不强制换页**.

```latex
% 导言区
\usepackage{placeins}

...第一节的正文与图片...

\FloatBarrier   % 图片必须在此之前全部输出, 但不换页

\subsection{下一小节}   % 紧接着继续正文, 不强制换页
...
```

- **适用场景**: 需要确保某一小节的图片不"跑"到下一小节对应的页面, 同时又不想因 `\clearpage` 产生多余的空页.
- **对比总结**:
  - `\clearpage`: 彻底清空 + 强制换页.
  - `\FloatBarrier`: 彻底清空 + **不**强制换页.

---

## 2. 现代多级图形资产的工程化配置 (避坑重点)

### 2.1 路径管理黑魔法: `\graphicspath` 的正确姿势

在中大型 LaTeX 项目中, 图片文件往往分散在多个子目录下. 在每一个 `\includegraphics` 中写完整的相对路径既繁琐又难以维护. `graphicx` 宏包的 `\graphicspath` 命令允许在导言区统一声明搜索目录.

```latex
% 导言区: 声明图片搜索路径
% 语法: \graphicspath{ {路径1/} {路径2/} }
\usepackage{graphicx}
\graphicspath{
  {images/}       % 项目根目录下的 images 子目录
  {figures/}      % 项目根目录下的 figures 子目录
  {chapters/ch1/figs/}  % 更深层的嵌套路径
}

% 正文中直接用文件名引用, 无需写路径
\includegraphics[width=0.7\linewidth]{my-diagram}
```

**高频低级错误区 — 必须牢记:**

- **错误一**: 路径外层只用单层花括号 `\graphicspath{images/}`. 正确格式是**双层花括号**: 外层括号是命令参数, 内层括号是单个路径项.
- **错误二**: 路径末尾不加斜杠 `/`. `{images}` 会导致 LaTeX 找不到任何文件, 必须写成 `{images/}`.
- **错误三**: 在 Windows 系统下使用反斜杠 `\`. LaTeX 的路径分隔符**始终使用正斜杠** `/`, 与操作系统无关.

---

### 2.2 格式与分辨率修养: 矢量图 vs. 位图

在学术出版领域, 图片格式的选择直接影响印刷质量.

**矢量图 (PDF, EPS, SVG):**

- 数学本质是几何描述语言, 可以无限放大不失真.
- **强烈推荐**用于: 折线图, 柱状图, 流程图, 示意图等任何由软件生成的图表.
- 现代 `pdflatex` 和 `xelatex` 引擎**原生支持 PDF** 格式插图.
- EPS 是旧时代 PostScript 流程的产物. 现代 `xelatex` 引擎默认不能直接处理 EPS 文件.

**通过 `epstopdf` 宏包兼容 EPS 格式:**

```latex
% 导言区引入 epstopdf, 让 pdflatex/xelatex 无缝支持 EPS
\usepackage{epstopdf}
% 该宏包在编译时自动将 .eps 文件实时转换为 .pdf 并缓存
% 之后 \includegraphics{figure} 可自动匹配到转换后的 PDF

\includegraphics[width=0.6\linewidth]{old-eps-figure}  % 无需写 .eps 后缀
```

**位图 (PNG, JPG):**

- PNG: 无损压缩, 适合截图, 带透明背景的图标. 文件较大.
- JPG: 有损压缩, 适合照片. 文件小, 但多次保存会降质.
- **分辨率要求**: 印刷质量要求 300 DPI 以上; 屏幕阅读 96-150 DPI 可接受.

---

### 2.3 隐藏技巧: 省略后缀名提升跨平台可移植性

LaTeX 的 `graphicx` 宏包支持**自动文件类型匹配**. 在 `\includegraphics` 中省略文件后缀时, 编译器会按照预设优先级自动搜索同名文件.

```latex
% 省略后缀: LaTeX 自动按优先级搜索 figure.pdf, figure.eps, figure.png, figure.jpg
\includegraphics[width=0.8\linewidth]{figure}

% 不同编译器的搜索顺序不同:
% pdflatex: 优先搜索 .pdf, .png, .jpg, .jpeg, .gif
% xelatex:  优先搜索 .pdf, .eps, .png, .jpg
```

**这种写法的优势**: 当你在不同机器上协作时, 某台机器只有 `.eps` 文件, 另一台只有 `.pdf` 文件, 省略后缀名的写法使同一份源码在两台机器上都能正常编译.

---

## 3. 单张图片的微观调谐与高级修剪 (深度细化)

### 3.1 核心骨架复现: 最标准的单图模板

```latex
\begin{figure}[htbp]          % 浮动体开始; [htbp] 提供四条退路许可
  \centering                  % 水平居中对齐
  \includegraphics[
    width=0.75\linewidth      % 宽度自适应当前栏宽的 75%
  ]{diagram-name}             % 文件名, 省略后缀以提升可移植性
  \caption{这是图片的说明文字}   % 图题, 编号由 LaTeX 自动管理
  \label{fig:diagram-name}   % 标签紧随 caption 之后, 顺序不可颠倒
\end{figure}
```

---

### 3.2 尺寸控制的艺术: 固定单位 vs. 自适应单位

**固定单位 (cm, in, pt) 的僵硬感:**

```latex
% 硬编码 8cm 宽度: 换一个页面布局就会出现溢出或过小
\includegraphics[width=8cm]{figure}
```

固定单位的问题在于: 一旦文档切换到双栏格式, 或者页边距发生变化, 图片立刻会溢出页面边距或显得过小, 需要人工逐一修改.

**自适应单位 (推荐) 的优雅感:**

```latex
% \textwidth: 页面正文区总宽度 (单栏文档的全宽)
\includegraphics[width=0.9\textwidth]{wide-figure}

% \linewidth: 当前环境的行宽 (在双栏中等于单栏宽, 更通用)
\includegraphics[width=0.85\linewidth]{figure}

% \textheight: 页面正文区总高度, 用于控制超高图片
\includegraphics[height=0.4\textheight]{tall-figure}

% 同时指定宽高并保持比例, 防止变形
\includegraphics[
  width=0.7\linewidth,
  height=0.35\textheight,
  keepaspectratio         % 按比例缩放, 取宽高中更严格的限制
]{figure}
```

**原则**: 在论文写作中, `\linewidth` 是最推荐的默认宽度单位, 因为它在单栏和双栏环境中都能自适应当前栏宽.

---

### 3.3 隐形越界消灭战: 处理 `Overfull \hbox` 警告

编译日志中出现 `Overfull \hbox (XXpt too wide)` 意味着某个盒子 (通常是图片) 超出了页面边距, 会在 PDF 中显示为图片溢出到页面外.

**根因与解决方案:**

```latex
% 危险写法: 固定宽度 + 无比例约束, 很容易超出边距
\includegraphics[width=12cm]{figure}

% 安全写法: 用 \linewidth 作上限, keepaspectratio 保证不超界
\includegraphics[
  width=\linewidth,       % 最大宽度不超过当前行宽
  keepaspectratio         % 等比例缩放, 不会横向撑破边距
]{figure}
```

---

### 3.4 代码内原生裁剪: `trim` + `clip` 消除多余白边

无需任何外部图片编辑软件, LaTeX 原生支持在 `\includegraphics` 参数中直接裁剪图片.

**参数语法:**

- `trim=左 下 右 上`: 从图片四条边分别向内裁剪的距离 (单位可以是 cm, mm, pt 等).
- `clip`: 必须与 `trim` 同时使用, 告诉渲染引擎实际裁去被 `trim` 划定的区域. 若只写 `trim` 而不写 `clip`, 裁剪参数不会生效.

```latex
\begin{figure}[htbp]
  \centering
  \includegraphics[
    width=0.8\linewidth,
    trim=1cm 2cm 1cm 2cm,   % 左/下/右/上各裁剪 1cm/2cm/1cm/2cm
    clip                     % 必须加此参数才真正裁剪
  ]{figure-with-whitespace}
  \caption{裁剪白边后的图片}
  \label{fig:trimmed}
\end{figure}
```

**实战调试技巧**: `trim` 的四个数值顺序是**左 (left) — 下 (bottom) — 右 (right) — 上 (top)**, 这与通常的"上右下左"CSS 盒模型顺序不同, 是常见的记错方向.

---

## 4. 多子图 (Subfigures) 的现代排版与排雷

### 4.1 宏包正本清源: 告别过时方案

**强烈警告**: 以下两个宏包已经**正式过时 (deprecated)**, 不应在任何新文档中使用:

- `subfigure` 宏包: 已停止维护超过15年.
- `subfig` 宏包: 与现代 `caption` 宏包存在已知冲突.

**现代标准**: 使用 `subcaption` 宏包, 它提供了 `subfigure` 和 `subtable` 环境, 与 `caption` 宏包完全兼容.

```latex
% 导言区: 只需引入 subcaption, 它会自动加载 caption
\usepackage{subcaption}
```

---

### 4.2 横排与纵排的数学秘密: 宽度参数决定一切

子图的横排还是纵排, 完全由每个 `subfigure` 环境**花括号内指定的宽度之和**决定.

**横排并列 (宽度之和 ≤ 1.0\textwidth):**

```latex
\begin{figure}[htbp]
  \centering

  % 左图: 占 0.48 倍行宽
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-a}
    \caption{左图的独立标题}
    \label{fig:sub-a}
  \end{subfigure}%     % 行尾的 % 消除 subfigure 之间的空格, 防止意外换行
  \hfill               % 在两图之间插入弹性水平空白
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-b}
    \caption{右图的独立标题}
    \label{fig:sub-b}
  \end{subfigure}

  \caption{总标题: 两图横向并列示例}
  \label{fig:side-by-side}
\end{figure}
```

**为什么行尾的 `%` 至关重要?**

`\end{subfigure}` 与下一个 `\begin{subfigure}` 之间哪怕只有一个空格字符或换行符, LaTeX 都会将其解析为一个水平空格. 当两个子图宽度之和已经接近 `\linewidth` 时, 这个多余的空格会将第二个子图推到下一行, 变成纵排. `%` 是 LaTeX 的行注释符, 它会吃掉换行符及其后的空白, 彻底消除这个隐患.

**纵排堆叠 (每个子图宽度足够大):**

```latex
% 每个 subfigure 宽度设为 \linewidth, 自然垂直堆叠
\begin{subfigure}[b]{\linewidth}
  \centering
  \includegraphics[width=0.8\linewidth]{image-top}
  \caption{上图标题}
  \label{fig:sub-top}
\end{subfigure}

\vspace{4pt}  % 两图之间加少量垂直间距

\begin{subfigure}[b]{\linewidth}
  \centering
  \includegraphics[width=0.8\linewidth]{image-bottom}
  \caption{下图标题}
  \label{fig:sub-bottom}
\end{subfigure}
```

---

### 4.3 复合排版特训: 2×2 田字形四子图模板

```latex
\begin{figure}[htbp]
  \centering

  % --- 第一行: 左上 + 右上 ---
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-a}
    \caption{(a) 左上子图}
    \label{fig:2x2-a}
  \end{subfigure}%
  \hfill
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-b}
    \caption{(b) 右上子图}
    \label{fig:2x2-b}
  \end{subfigure}

  \vspace{8pt}  % 两行之间的垂直间距

  % --- 第二行: 左下 + 右下 ---
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-c}
    \caption{(c) 左下子图}
    \label{fig:2x2-c}
  \end{subfigure}%
  \hfill
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{image-d}
    \caption{(d) 右下子图}
    \label{fig:2x2-d}
  \end{subfigure}

  \caption{田字形四子图总标题: 四种方法的对比结果}
  \label{fig:2x2-grid}
\end{figure}
```

---

## 5. 跨栏, 环绕与标题样式的野兽派定制

### 5.1 双栏跨栏大图: `figure*` 环境

在双栏 (`\twocolumn` 或 `\documentclass[twocolumn]{...}`) 文档中, 普通 `figure` 环境只能在单栏内放置图片. 若需要一张图横跨两栏, 必须使用带星号的 `figure*` 环境.

```latex
% 跨双栏的大图: 使用 figure* 星号环境
\begin{figure*}[t]    % 跨栏大图只能放在页面顶部 [t], 无法使用 [h] 或 [b]
  \centering
  \includegraphics[width=\textwidth]{wide-spanning-figure}
  \caption{横跨两栏的宽幅系统架构图}
  \label{fig:wide}
\end{figure*}
```

**`figure*` 的底层局限性 (必须了解):**

- 跨栏浮动体的放置算法与普通浮动体不同. `figure*` **只能出现在页面顶部**, 放置参数实际上只有 `[t]` 和 `[p]` 有效.
- 更关键的是: `figure*` **无法在它的源码声明所在的当前页显示**. 由于双栏排版的内部机制, 跨栏图片通常会被推迟到**下一页的顶部**才出现. 这是已知的 LaTeX 历史遗留行为.
- **应对策略**: 将 `figure*` 的源码提前写在需要显示该图的前一页的文字中.

---

### 5.2 文本包裹的精细控制: `wrapfig` 宏包

```latex
% 导言区
\usepackage{wrapfig}

% 正文中使用 wrapfigure 实现文字环绕
\begin{wrapfigure}{r}{0.4\linewidth}   % {r} = 图片在右侧, 文字在左侧环绕
  \centering
  \vspace{-10pt}  % 微调顶部间距, 让图片与上方文字对齐更紧凑
  \includegraphics[width=\linewidth]{small-figure}
  \caption{文字环绕示例图}
  \label{fig:wrap}
  \vspace{-8pt}   % 微调底部间距
\end{wrapfigure}

这里是紧随图片的正文内容. 文字会自动在图片右侧 (本例中) 进行环绕排版.
需要注意的是, 环绕效果要求此段落有足够的文字内容来填充图片旁边的空间,
否则排版会出现难看的空白区域. 建议确保此段落至少有四到六行文字.
```

**方向参数详解:**

- **大写 `R` (Right)**: 强制将图片放到右侧, 不允许浮动调整位置.
- **大写 `L` (Left)**: 强制将图片放到左侧.
- **小写 `r` (right)**: 允许 LaTeX 在右侧附近灵活调整实际位置.
- **小写 `l` (left)**: 允许 LaTeX 在左侧附近灵活调整实际位置.
- **行数参数** (第三个可选参数): `\begin{wrapfigure}{r}{0.4\linewidth}` 可在第一个参数前加一个整数指定图片"占用"的文字行数, 例如 `\begin{wrapfigure}[8]{r}{0.4\linewidth}` 表示图片高度等效于8行文字.

---

### 5.3 标题的美化: `caption` 宏包的全局定制

学术期刊 (尤其是 IEEE 类) 要求图片标题使用与正文不同的小字体, 且前缀从默认的 "Figure 1:" 改为 "Fig. 1." 形式. `caption` 宏包提供了强大的全局标题样式控制.

```latex
% 导言区
\usepackage{caption}

% 全局图片标题样式定制
\captionsetup[figure]{
  labelfont={bf, small},     % 标签 (Fig. 1) 使用粗体 + 小字号
  textfont={it, small},      % 标题正文使用斜体 + 小字号
  labelsep=period,           % 标签与文字之间用句点分隔: "Fig. 1. 标题内容"
  name=Fig.,                 % 将默认的 "Figure" 替换为 "Fig."
  justification=centering    % 标题文字居中对齐 (也可用 raggedright)
}
```

---

## 6. 常用图片排版终极代码复现包

### 6.1 带白边裁剪 (trim) 的基础单图模板

```latex
% ============================================================
% 模板 1: 带 trim 裁剪的标准单图
% 使用场景: 处理边缘有大量白边的矢量图/截图
% ============================================================
\usepackage{graphicx}   % 导言区

% 正文中:
\begin{figure}[htbp]
  \centering
  \includegraphics[
    width=0.80\linewidth,     % 宽度限制在行宽的 80%
    trim=8mm 6mm 8mm 6mm,    % 裁剪: 左8mm 下6mm 右8mm 上6mm
    clip                      % 必须显式声明才能激活裁剪
  ]{your-figure-name}         % 省略后缀, 自动匹配 pdf/png/jpg
  \caption{图片标题写在这里}
  \label{fig:trimmed-single}  % label 必须在 caption 之后
\end{figure}
```

---

### 6.2 两张图片精准横向并排模板

```latex
% ============================================================
% 模板 2: 两图横向并排, 各自独立 caption 与 label
% 使用场景: 方法对比, 前后对照, 实验结果并列展示
% ============================================================
\usepackage{subcaption}   % 导言区

% 正文中:
\begin{figure}[htbp]
  \centering
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{figure-left}
    \caption{左图: 方法 A 的结果}
    \label{fig:compare-a}
  \end{subfigure}%          % 行尾 % 防止意外换行 (极其重要)
  \hfill
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{figure-right}
    \caption{右图: 方法 B 的结果}
    \label{fig:compare-b}
  \end{subfigure}
  \caption{方法 A 与方法 B 的实验结果对比}
  \label{fig:comparison}
\end{figure}
```

---

### 6.3 标准 2×2 田字形多子图复合模板

```latex
% ============================================================
% 模板 3: 2x2 田字形四子图, 含总标题与四个独立子标题
% 使用场景: 消融实验, 多参数对比, 四阶段流程展示
% ============================================================
\usepackage{subcaption}   % 导言区

% 正文中:
\begin{figure}[htbp]
  \centering

  % 第一行
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{img-00}
    \caption{(a) 基准模型}
    \label{fig:ablation-a}
  \end{subfigure}%
  \hfill
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{img-01}
    \caption{(b) 加入模块 X}
    \label{fig:ablation-b}
  \end{subfigure}

  \vspace{6pt}

  % 第二行
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{img-10}
    \caption{(c) 加入模块 Y}
    \label{fig:ablation-c}
  \end{subfigure}%
  \hfill
  \begin{subfigure}[b]{0.48\linewidth}
    \centering
    \includegraphics[width=\linewidth]{img-11}
    \caption{(d) 完整模型}
    \label{fig:ablation-d}
  \end{subfigure}

  \caption{消融实验: 各模块对最终性能的贡献 (越亮越好)}
  \label{fig:ablation}
\end{figure}
```

---

### 6.4 文字环绕图片 (wrapfigure) 实战模板

```latex
% ============================================================
% 模板 4: 文字环绕图片
% 使用场景: 文章风格报告, 小图嵌入段落, 期刊简讯类版面
% 注意: wrapfig 与某些浮动体环境有冲突, 不建议在双栏中使用
% ============================================================
\usepackage{wrapfig}    % 导言区
\usepackage{graphicx}   % 导言区

% 正文中 (必须紧接段落, 不能在段落中间插入):
\begin{wrapfigure}{R}{0.38\linewidth}   % R = 强制右侧, 宽度占行宽 38%
  \centering
  \vspace{-12pt}   % 减少图片顶部与上方文字的空隙
  \includegraphics[
    width=\linewidth,
    trim=2mm 2mm 2mm 2mm,
    clip
  ]{inline-figure}
  \caption{嵌入段落的小图}
  \label{fig:wrapped}
  \vspace{-10pt}   % 减少图片底部与下方文字的空隙
\end{wrapfigure}

这是环绕图片的正文段落. 此处的文字会自动绕着右侧的图片排列.
建议此段落包含至少五到八行文字, 否则图片底部会出现不美观的空白.
继续写足够多的正文内容以填满图片旁边的空间...
当正文行数超过图片高度后, 后续文字将恢复正常的全行宽排版.
```

---

### 6.5 双栏期刊专用跨栏大图顶置模板

```latex
% ============================================================
% 模板 5: 双栏文档的跨栏大图
% 使用场景: IEEE/ACM 双栏论文中需要展示全幅系统架构图
% 关键约束: 只能在页面顶部显示, 且通常延迟到下一页顶部
% ============================================================
\usepackage{graphicx}   % 导言区
\usepackage{caption}    % 导言区 (可选, 用于美化 caption)
\captionsetup[figure]{  % 导言区: IEEE 风格标题配置
  labelfont=bf,
  labelsep=period,
  name=Fig.
}

% 正文中 (提前一页放置此代码以补偿延迟显示):
\begin{figure*}[t]       % 星号 = 跨双栏; [t] = 顶部 (唯一有效位置)
  \centering
  \includegraphics[
    width=\textwidth,    % \textwidth 是双栏总宽度 (两栏 + 栏间距)
    keepaspectratio
  ]{system-architecture}
  \caption{系统整体架构图. (a) 训练阶段流程. (b) 推理阶段流程.}
  \label{fig:architecture}
\end{figure*}
```

---

## 7. 自动化引用与 Label 的"生死悬念"

### 7.1 引用的底层逻辑: 为什么必须用 `\ref`

LaTeX 的编号系统是**动态计算**的. 每当你新增, 删除或移动一张图片时, 后续所有图片的编号都会自动更新. 如果正文中手动硬编码了"如图3所示", 而之后你在第3张图之前插入了一张新图, 原来的第3张图变成了第4张, 但硬编码的"图3"不会自动更新, 导致引用错误.

```latex
% 错误做法: 硬编码编号, 维护噩梦
如图 3 所示, 模型的整体架构...   % 绝不这样写

% 正确做法: 用 \ref 自动捕获编号
如图~\ref{fig:architecture} 所示, 模型的整体架构...
% ~ 是不换行空格, 防止 "图" 和 "3" 被分到两行
```

**`cleveref` 宏包: 更智能的引用方案**

```latex
% 导言区
\usepackage{cleveref}

% 正文中: \cref 自动添加 "Fig." 前缀, 无需手写 "如图"
如 \cref{fig:architecture} 所示...          % 输出: "如 Fig. 3 所示"
如 \cref{fig:sub-a,fig:sub-b} 所示...       % 输出: "如 Figs. 3a and 3b 所示"
```

---

### 7.2 致命错位排雷: `\label` 必须在 `\caption` 之后

**这是 LaTeX 图片排版中最隐蔽、危害最大的错误之一, 以最高警示级别讲解.**

**为什么顺序至关重要?**

LaTeX 在处理浮动体时, 计数器的更新是由 `\caption` 命令触发的. 当编译器执行 `\caption` 时, 图片计数器 `figure` 加一, 并记录当前的计数器值. 随后执行的 `\label` 命令捕获的就是这个刚刚更新过的计数器值.

如果 `\label` 写在 `\caption` 之前, 此时图片计数器尚未更新, `\label` 捕获的是**当前所在章节 (Section)** 的最后一个计数器状态. 这会导致 `\ref{fig:xxx}` 在正文中引用时, 输出的是当前章节号 (如 "3.2") 而不是图片编号 (如 "5").

**错误示范 (切勿模仿):**

```latex
% 危险! label 在 caption 之前 — 引用将输出章节号而非图片编号
\begin{figure}[htbp]
  \centering
  \includegraphics[width=0.7\linewidth]{diagram}
  \label{fig:wrong-order}   % label 在 caption 前面: 捕获了错误的计数器
  \caption{这张图的引用编号将是错的}
\end{figure}
```

**正确示范:**

```latex
% 正确写法 1: label 紧随 caption 之后 (同一行或下一行均可)
\begin{figure}[htbp]
  \centering
  \includegraphics[width=0.7\linewidth]{diagram}
  \caption{图片标题内容}
  \label{fig:correct-after}   % label 在 caption 后面: 计数器已更新
\end{figure}

% 正确写法 2: label 直接嵌套在 caption 的花括号内部 (最保险)
\begin{figure}[htbp]
  \centering
  \includegraphics[width=0.7\linewidth]{diagram}
  \caption{图片标题内容\label{fig:correct-inside}}   % 嵌套在 caption 内, 绝对安全
\end{figure}
```

**直观对照总结:**

- `\caption{...}` 然后 `\label{...}`: 正确. 图片编号已更新, `\label` 捕获正确值.
- `\label{...}` 然后 `\caption{...}`: 错误. 图片编号未更新, `\label` 捕获上一个计数器的值.
- `\caption{...\label{...}}`: 正确且最安全. `\label` 与 `\caption` 原子性绑定.

---

## 附: 导言区配置速查

以下是本指南中所有涉及宏包的一份推荐导言区配置, 可按需启用:

```latex
% ============================================================
% 推荐导言区配置: 图片排版相关宏包全家桶
% ============================================================
\usepackage{graphicx}     % 基础: \includegraphics 图片插入
\usepackage{subcaption}   % 现代子图: \begin{subfigure} (自动加载 caption)
\usepackage{float}        % 提供 [H] 强制定位参数
\usepackage{placeins}     % 提供 \FloatBarrier 浮动屏障
\usepackage{wrapfig}      % 文字环绕图片: \begin{wrapfigure}
\usepackage{epstopdf}     % 让 pdflatex/xelatex 支持 EPS 格式图片
\usepackage{cleveref}     % 智能引用: \cref 自动添加 "Fig." 前缀

% 图片搜索路径 (按项目目录结构调整)
\graphicspath{{images/}{figures/}{assets/}}

% 全局 caption 样式 (IEEE/ACM 期刊风格)
\usepackage{caption}
\captionsetup[figure]{
  labelfont={bf, small},
  textfont=small,
  labelsep=period,
  name=Fig.,
  justification=centering
}
```
