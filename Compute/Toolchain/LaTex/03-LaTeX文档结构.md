# LaTeX 大规模文档结构与自动化管理实战指南

> 本指南面向需要驾驭几十乃至数百页长文档的 LaTeX 使用者, 系统性地剖析工程化架构、自动化目录/索引/术语表、PDF 超链接、编译工具链、宏包冲突排查等核心议题, 并在最后提供开箱即用的多文件主模板直接复现包.

---

## 1. 大型文档的工程化分流: 彻底理清 `\include` 与 `\input`

### 1.1 化整为零哲学

将一篇超长文档拆分成"主控文件 + 章节子文件"的模块化架构, 其本质是软件工程中"关注点分离"原则在排版领域的直接投影. 具体收益体现在以下层面.

- **可维护性**: 每位作者/编辑只需打开并修改自己负责的 `chap3.tex`, 不会触碰整个项目的其他部分, 出错范围被严格隔离.
- **选择性编译**: 只重新编译当前正在修改的章节, 对于一本 400 页的学术专著, 可以将单次编译时间从 120 秒压缩到 8 秒以内.
- **版本控制友好**: 每个章节文件独立成 Git 跟踪单元, `diff` 结果清晰可读, 合并冲突仅局限于单个章节.
- **协作并行化**: 多位作者可以同时在各自的章节文件上工作, 而不需要串行等待彼此提交.

典型的项目目录树如下所示.

```
project/
├── main.tex          % 主控文件, 只负责调度和全局设置
├── config.tex        % 参数配置文件, 存放导言区宏包和页面设置
├── chapters/
│   ├── chap1.tex     % 第一章内容
│   ├── chap2.tex     % 第二章内容
│   └── chap3.tex     % 第三章内容
├── figures/          % 所有图片集中存放
├── appendices/
│   └── appendixA.tex % 附录文件
└── bibliography.bib  % 参考文献数据库
```

---

### 1.2 `\input{file}` 的底层本质: 纯文本复制粘贴

`\input` 的底层行为极其简单, 可以用一句话概括: **TeX 引擎在遇到 `\input{file}` 时, 会将 `file.tex` 的原始文本内容原地展开插入到当前位置, 就如同你手工复制粘贴了那段代码一样.** 它不产生任何编译边界, 不生成独立的 `.aux` 文件, 不触发换页.

正因为如此, `\input` 最适合以下两类场景.

- **导言区配置拆分**: 将冗长的宏包引入、自定义命令、页面设置等抽离到独立的 `config.tex` 文件, 再用 `\input{config}` 引入, 保持主文件整洁.
- **引入短小片断**: 引入一段公式推导、一个代码清单, 或者任何不需要独立编译边界的内容片断.

```latex
% main.tex 中使用 \input 的典型场景

\documentclass[12pt, twoside, a4paper]{book}

% 将所有宏包和自定义命令放入独立文件, 用 \input 平铺引入
% 效果完全等同于把 config.tex 的内容粘贴到这里
\input{config}

\begin{document}
  % 引入一段纯文字片断, 不触发换页
  \input{preface}
\end{document}
```

**关键约束**: `\input` 不可嵌套使用于需要独立 `.aux` 文件的场景, 且不支持 `\includeonly` 的选择性编译机制.

---

### 1.3 `\include{file}` 的神级机制

`\include` 与 `\input` 看起来功能相似, 但底层行为有三点根本性差异, 正是这三点差异使它成为多章节长文档的核心调度命令.

**差异一: 强制双向换页**

`\include{chap1}` 在展开子文件内容之前会先执行一次 `\clearpage`, 展开完毕后再执行一次 `\clearpage`. 这确保每个章节天然从新页开始、在新页结束, 无需手动插入任何换页命令.

**差异二: 独立生成 `.aux` 文件**

每个被 `\include` 引入的子文件都会生成自己的 `chap1.aux`, 其中记录了该章的标签、引用、页码等元数据. 这是实现选择性编译的技术基础.

**差异三: 配合 `\includeonly` 实现选择性编译**

这是 `\include` 最强大的特性. 在导言区声明 `\includeonly{chap2, chap4}` 后, 编译器在处理 `\include{chap1}` 时会跳过 chap1 的实际内容展开, 但**仍然读取并应用 chap1 已有的 `.aux` 文件**. 这意味着: 

- **跳过**的章节不会重新排版, 节省大量编译时间.
- **但其页码、交叉引用计数依然保持全局正确**, 不会因为跳过部分章节而导致第 2 章的页码从第 1 页重新开始.

```latex
% main.tex - 演示 \include 与 \includeonly 的黄金搭档

\documentclass[12pt, twoside, a4paper]{book}
\input{config}

% 核心魔法: 告诉编译器本次只需排版 chap2 和 chap4
% chap1, chap3 会被跳过, 但其 .aux 文件会被读取以维持全局计数器
\includeonly{chapters/chap2, chapters/chap4}

\begin{document}

\frontmatter        % 前言部分: 页码用罗马数字
\tableofcontents

\mainmatter         % 正文部分: 页码切换为阿拉伯数字
\include{chapters/chap1}   % 本次编译被跳过, 但 chap1.aux 照常读取
\include{chapters/chap2}   % 实际排版
\include{chapters/chap3}   % 本次编译被跳过
\include{chapters/chap4}   % 实际排版

\backmatter         % 后记部分: 参考文献、索引
\bibliography{bibliography}
\printindex

\end{document}
```

**约束提醒**: `\include` 不能嵌套使用, 即在被 `\include` 引入的子文件内部, 不能再使用 `\include`. 如需在子文件内部引入更小片断, 应使用 `\input`.

---

### 1.4 魔术注释 (Magic Comments): 子文件独立编写的利器

当你在编辑器中打开 `chapters/chap2.tex` 独立工作时, 按下编译快捷键, 编辑器会尝试编译 `chap2.tex` 自身, 而该文件没有 `\documentclass`, 编译必然报错.

**解决方案**: 在子文件的第一行加入魔术注释, 告知编辑器真正的编译入口.

```latex
% !TEX root = ../main.tex
% 上方这行是魔术注释, 不是 LaTeX 命令
% 它指示 TeXstudio, VSCode (LaTeX Workshop), Overleaf 等主流编辑器:
% "无论当前打开的是哪个文件, 编译时请以 ../main.tex 为根文件入口"

% 有了这行, 你可以直接在 chap2.tex 的编辑窗口按下编译快捷键,
% 编辑器会自动去编译 main.tex, 编译结果反映整个项目

\chapter{第二章: 拉格朗日力学}

\section{最小作用量原理}

这里是正文内容...
```

这一行注释对最终的 PDF 输出没有任何影响, 纯粹是给编辑器读取的元数据.

---

## 2. 主子文件样式隔离与团队多源异步开发

### 2.1 核心矛盾: 独立预览 vs. 无缝并入

多人协作编写一本书时, 每位作者都希望能够独立预览自己的章节效果. 直接将子文件设计为带有完整 `\documentclass` 和导言区的独立文件可以满足预览需求, 但当主控文件用 `\include` 将其并入时, 子文件中的 `\documentclass` 会引发严重的"文档类重复定义"错误.

**`standalone` 宏包** 是解决这一矛盾的工业级方案. 它的核心逻辑是.

- 当子文件**独立编译**时, `standalone` 让该文件正常运行自身的 `\documentclass` 和导言区.
- 当子文件被主控文件 `\input` 或 `\include` **并入编译**时, `standalone` 自动检测到当前处于从属环境, 主动剥离自身的 `\documentclass` 和 `\begin{document}...\end{document}` 包裹层, 只输出纯内容体.

---

### 2.2 `standalone` 宏包的完整工作流

```latex
% ==================================================
% 文件: chapters/chap1.tex
% 作者: 张三
% 功能: 可独立编译预览, 也可被 main.tex 无缝并入
% ==================================================

% !TEX root = ../main.tex

% standalone 作为文档类使用时, 其方括号内可传入真正的基础文档类
% 选项 varwidth 让独立编译时页面宽度自适应内容宽度
\documentclass[varwidth, class=book, 12pt]{standalone}

% ---- 子文件独立编译时所需的导言区 ----
% 当被 main.tex 并入时, 以下导言区将被 standalone 自动屏蔽
\usepackage{ctex}
\usepackage{amsmath}
\usepackage{graphicx}
% ---- 导言区结束 ----

\begin{document}
% standalone 并入时, \begin{document} 与 \end{document} 同样被自动屏蔽

\chapter{经典力学的哈密顿体系}

\section{正则方程的推导}

从拉格朗日量 $L(q, \dot{q}, t)$ 出发, 定义广义动量:
\begin{equation}
  p_i = \frac{\partial L}{\partial \dot{q}_i}
\end{equation}

\end{document}
```

```latex
% ==================================================
% 文件: main.tex (主控文件侧的配合写法)
% ==================================================

\documentclass[12pt, twoside, a4paper]{book}

% 在主控文件导言区引入 standalone 宏包
% standalone 宏包使得 \input 引入的子文件能被正确识别并剥离其文档类
\usepackage{standalone}

\input{config}

\begin{document}

\include{chapters/chap1}  % standalone 自动处理, 只保留章节内容体

\end{document}
```

**重要细节**: 主控文件中需要 `\usepackage{standalone}` 来激活识别机制. 子文件中使用 `\documentclass{standalone}` 来标记自己是可独立编译的单元. 两者配合, 缺一不可.

---

## 3. 页面宏观几何布局与页眉页脚奇偶页自适应定制

### 3.1 `geometry` 宏包: 精准的页面几何控制

`geometry` 宏包提供了对页面尺寸和各方向边距的完整控制能力, 远比在 `\documentclass` 中传递选项更灵活、更精准.

```latex
% config.tex 中的 geometry 配置示例

\usepackage{geometry}

% twoside: 启用双面排版模式, 奇偶页边距镜像对称
% bindingoffset: 额外增加装订侧的留白 (装订线)
%   奇数页 (右手页) 左侧 + 8mm, 偶数页 (左手页) 右侧 + 8mm
\geometry{
  paper      = a4paper,    % 纸张规格
  twoside    = true,       % 双面印刷模式
  top        = 25mm,       % 上边距
  bottom     = 30mm,       % 下边距 (比上边距大, 视觉重心更稳)
  inner      = 25mm,       % 内侧边距 (装订侧)
  outer      = 20mm,       % 外侧边距 (翻阅侧)
  bindingoffset = 8mm,     % 装订线额外留白, 防止内容被书脊遮挡
  headheight = 15pt,       % 页眉区高度, fancyhdr 需要此值足够大
  headsep    = 10pt,       % 页眉底部到正文顶部的距离
  footskip   = 20pt        % 正文底部到页脚的距离
}
```

- **`inner` vs `left`**: 在 `twoside` 模式下应使用 `inner`/`outer` 而非 `left`/`right`. `inner` 自动指向装订侧 (奇数页的左侧, 偶数页的右侧).
- **`bindingoffset`**: 这个值会均等地叠加到每一页的 `inner` 边距上, 确保装订后翻开的书内侧总有足够的可视空白.
- **`headheight`**: `fancyhdr` 加载后如果此值不够大, 会产生 `\headheight is too small` 警告. 对于包含中文的页眉, 建议设置为 `15pt` 以上.

---

### 3.2 `fancyhdr` 宏包: 奇偶页自适应页眉页脚

`fancyhdr` 是 LaTeX 页眉页脚定制的事实标准宏包. 激活后, 它将页面顶部和底部分别划分为左 (L)、中 (C)、右 (R) 三个区域, 并进一步区分奇数页 (O, Odd) 和偶数页 (E, Even).

```latex
% config.tex 中的 fancyhdr 完整配置

\usepackage{fancyhdr}

% 激活 fancy 页面样式, 从此刻起页面使用自定义页眉页脚
\pagestyle{fancy}

% 清除所有默认设置, 避免残留样式干扰
\fancyhf{}

% ---- 双面排版的奇偶页差异化配置 ----
% [LE]: Left on Even pages  (偶数页左侧) -> 通常放书名/章名
% [RO]: Right on Odd pages  (奇数页右侧) -> 通常放书名/章名
% [RE]: Right on Even pages (偶数页右侧) -> 通常放页码
% [LO]: Left on Odd pages   (奇数页左侧) -> 通常放页码

% 页眉: 偶数页左侧显示章标题, 奇数页右侧显示节标题
\fancyhead[LE]{\nouppercase{\leftmark}}   % \leftmark 自动获取当前章标题
\fancyhead[RO]{\nouppercase{\rightmark}}  % \rightmark 自动获取当前节标题

% 页脚: 页码居外侧 (偶数页左, 奇数页右)
\fancyfoot[LE, RO]{\thepage}

% 页眉装饰线宽度 (0pt 则隐藏装饰线)
\renewcommand{\headrulewidth}{0.4pt}
% 页脚装饰线宽度
\renewcommand{\footrulewidth}{0pt}
```

- **`\leftmark`**: 在 `book` 类中自动追踪最近一个 `\chapter` 的标题.
- **`\rightmark`**: 在 `book` 类中自动追踪最近一个 `\section` 的标题.
- **`\nouppercase`**: 默认情况下 `\leftmark` 和 `\rightmark` 会将标题转为全大写, `\nouppercase` 将其还原为正常大小写.

---

### 3.3 彻底消灭顽固页码: 重载 `plain` 样式

一个极其常见的困惑: 精心配置了 `\pagestyle{fancy}` 后, 每章的第一页 (即 `\chapter` 所在页) 的页眉却突然消失, 只剩下居中的孤零零页码.

**根本原因**: `book` 文档类的 `\chapter` 命令在排版章首页时, 会在底层硬编码调用 `\thispagestyle{plain}`, 强行将**该页**的样式切换回 `plain` (纯洁模式, 只有居中页码). 这一行为无法通过修改 `\pagestyle` 来覆盖, 因为它是在每次调用 `\chapter` 时动态注入的.

**解决方案**: 使用 `\fancypagestyle{plain}{...}` 重新定义 `plain` 样式本身, 让 `plain` 的表现与 `fancy` 保持一致.

```latex
% 在 config.tex 或 \pagestyle{fancy} 配置之后加入以下代码
% 目的: 拦截并重定义 plain 样式, 使章首页与其他页面风格一致

\fancypagestyle{plain}{%
  % 清除 plain 的所有默认设置 (它默认只有居中页码)
  \fancyhf{}
  % 重新定义: 章首页同样在外侧显示页码
  \fancyfoot[LE, RO]{\thepage}
  % 章首页隐藏页眉装饰线 (可选, 给章首页一点呼吸空间)
  \renewcommand{\headrulewidth}{0pt}
  \renewcommand{\footrulewidth}{0pt}
}
```

此后, 所有被 `\chapter` 强制设置为 `plain` 的章首页都会呈现你自定义的 `plain` 样式, 而非 LaTeX 的内置原始 `plain`.

---

## 4. 自动化目录、计数器与附录深度控制

### 4.1 目录大合集及其底层寻址逻辑

LaTeX 提供三个主要目录自动生成命令.

- **`\tableofcontents`**: 生成章节目录, 数据来源于 `.toc` 文件.
- **`\listoffigures`**: 生成图片目录, 数据来源于 `.lof` 文件.
- **`\listoftables`**: 生成表格目录, 数据来源于 `.lot` 文件.

**必须编译两次的原因**: 第一次编译时, LaTeX 扫描整个文档, 将所有章节标题及其页码写入 `.toc` 等辅助文件, 但此时还没有人来读取这些文件. 第二次编译时, LaTeX 才读取上一次写好的 `.toc` 文件, 将目录内容排版出来. 因此, 新增或删除章节后, **必须编译两次**才能使目录正确刷新. 使用 `latexmk` 工具链可以自动处理这一循环.

```latex
% main.tex 中目录命令的典型放置位置

\begin{document}

\frontmatter          % 前言部分, 罗马数字页码

\tableofcontents      % 在此处输出章节目录
\listoffigures        % 在此处输出图片目录
\listoftables         % 在此处输出表格目录

\mainmatter           % 正文部分, 阿拉伯数字页码, 编号从 1 重新开始

\include{chapters/chap1}
\include{chapters/chap2}

\end{document}
```

---

### 4.2 目录与编号深度精准控制

LaTeX 通过两个计数器控制目录和标题编号的显示层级.

- **`tocdepth`**: 控制哪些层级的标题会出现在目录中. 值越大, 目录越详细.
- **`secnumdepth`**: 控制哪些层级的标题会自动附加编号. 未达到此深度的标题仍然显示, 但没有编号.

各层级对应的数值如下.

- `-1` 对应 `\part`
- `0` 对应 `\chapter`
- `1` 对应 `\section`
- `2` 对应 `\subsection`
- `3` 对应 `\subsubsection`

```latex
% config.tex 中的目录与编号深度控制

% 目录只显示到 \subsection 层级 (深度 2)
% \subsubsection 及更深层级不出现在目录中
\setcounter{tocdepth}{2}

% 标题编号只显示到 \subsection 层级 (深度 2)
% \subsubsection 仍然会在正文中显示, 但不带编号 (如 "关于 X 的讨论")
\setcounter{secnumdepth}{2}
```

---

### 4.3 附录自动化重置机制

在正文之后调用 `\appendix` 命令, LaTeX 会执行以下一系列自动化动作.

- 将 `\chapter` 的编号格式从阿拉伯数字切换为大写字母 (A, B, C...).
- 重置章计数器为 0, 下一个 `\chapter` 从 A 开始.
- 后续章节内的图表计数器格式自动变为 `Figure A.1`, `Table B.2` 等格式 (前提是图表标签使用了 `\thechapter` 进行格式化, 这是 `book` 类的默认行为).

```latex
% main.tex 中附录的标准用法

\mainmatter
\include{chapters/chap1}    % 第一章: Chapter 1
\include{chapters/chap2}    % 第二章: Chapter 2

\appendix                   % <-- 分界线, 从这里开始所有 \chapter 变为字母编号

\include{appendices/appendixA}   % 附录 A: Appendix A
\include{appendices/appendixB}   % 附录 B: Appendix B

% 附录内的图表编号自动变为 Figure A.1, Figure A.2, Figure B.1 ...
```

若需要在附录内手动修改图表计数器的格式 (例如某些期刊模板不使用默认格式), 可以如下操作.

```latex
% appendices/appendixA.tex 内部

\chapter{补充推导}

% 手动重定义图表编号格式以匹配期刊要求
% \thefigure 决定图片编号的显示方式
\renewcommand{\thefigure}{\thechapter-\arabic{figure}}
% 此时图片编号格式变为 Figure A-1, A-2 ...
```

---

## 5. 出版级核心自动化: 多重索引与符号术语表定制

### 5.1 `imakeidx` 宏包: 关键词索引自动提取

书末索引 (Index) 是学术专著和技术书籍的标配. 手动维护索引是不可想象的工作量, `imakeidx` 宏包提供了完整的自动化流水线.

**工作原理**: 在正文中用 `\index{关键词}` 埋点 → 编译时所有埋点被写入 `.idx` 文件 → `makeindex` 或 `xindy` 程序对 `.idx` 进行排序处理生成 `.ind` 文件 → 再次编译时 `\printindex` 读取 `.ind` 文件输出格式化索引.

```latex
% config.tex 中的 imakeidx 配置

\usepackage{imakeidx}

% \makeindex 必须在导言区调用以初始化索引写入机制
% 可创建多个独立索引 (如人名索引、术语索引各一套)
\makeindex[
  name    = main,            % 索引名称标识符
  title   = {索引},          % 在文档中显示的标题
  intoc   = true,            % 将索引标题加入目录
  columns = 2,               % 索引以双栏格式排版
  columnseprule = true       % 双栏之间绘制分隔线
]
```

```latex
% 在正文中埋入索引标记

\chapter{量子纠缠与贝尔不等式}

量子\index{量子纠缠}纠缠 (Quantum Entanglement\index{Quantum Entanglement}) 是量子力学中最反直觉的现象之一.
贝尔不等式\index{贝尔不等式}的实验验证彻底否定了隐变量\index{隐变量!局域隐变量}理论.

% "!" 用于创建层级索引条目
% \index{隐变量!局域隐变量} 会在"隐变量"条目下创建子条目"局域隐变量"

% 创建带有"另见"交叉引用的索引条目
% \index{EPR佯谬|see{量子纠缠}} 会生成 "EPR佯谬, see 量子纠缠"
\index{EPR佯谬|see{量子纠缠}}
```

```latex
% main.tex 的 \backmatter 中输出索引

\backmatter
\bibliography{bibliography}
\printindex[main]    % 输出名为 main 的索引
```

---

### 5.2 `glossaries` 宏包: 缩写与符号表托管

科技论文中的"主要符号表"和"英文缩写对照表"是刚需. `glossaries` 宏包提供从定义、调用到自动汇总的完整工作流.

```latex
% config.tex 中的 glossaries 配置

\usepackage[
  toc,           % 将术语表/符号表加入目录
  acronym,       % 启用缩写词功能 (\newacronym)
  symbols        % 启用符号功能 (\newsymbol)
]{glossaries}

% \makeglossaries 必须在导言区调用
\makeglossaries

% ---- 在导言区定义缩写词 ----
% 格式: \newacronym{标签}{缩写}{全称}
\newacronym{dnn}{DNN}{Deep Neural Network}
\newacronym{sgd}{SGD}{Stochastic Gradient Descent}
\newacronym{gpu}{GPU}{Graphics Processing Unit}

% ---- 在导言区定义符号 ----
% 格式: \newglossaryentry{标签}{参数列表}
\newglossaryentry{nabla}{
  name        = {$\nabla$},           % 符号本身
  description = {梯度算子 (Nabla 算子)},
  sort        = {nabla}               % 用于排序的纯文本键
}
\newglossaryentry{lossfunc}{
  name        = {$\mathcal{L}(\theta)$},
  description = {以 $\theta$ 为参数的损失函数},
  sort        = {L theta}
}
```

```latex
% 在正文中调用术语

% \gls{标签}: 第一次出现时自动展开为"全称 (缩写)", 之后只显示缩写
本文使用\gls{dnn}进行特征提取, 并以\gls{sgd}作为优化算法.
第二次出现时自动缩略: 本文将\gls{dnn}的层数设置为 50.

% \glspl{标签}: 复数形式
多个\glspl{gpu}并行训练可以显著加速收敛.

% 引用符号条目
最小化损失函数 \gls{lossfunc} 等价于最大化似然估计.
```

```latex
% main.tex 中输出术语表的位置

\frontmatter
\tableofcontents

% 输出缩写对照表
\printglossary[type=\acronymtype, title={英文缩写对照表}]

% 输出符号表
\printglossary[type=main, title={主要符号说明}]
```

编译时需要额外运行 `makeglossaries main` (或由 `latexmk` 自动处理), 才能对术语进行排序并生成最终格式.

---

## 6. 电子出版的灵魂: 超链接与 PDF 书签高级微调

### 6.1 消除刺眼红框

引入 `hyperref` 宏包后, 所有交叉引用、目录条目、文献引用、公式标号周围都会出现彩色方框, 这在打印版中极为难看. 有两种处理方式.

- **`hidelinks`**: 完全隐藏所有链接框, 链接仍然可点击, 只是没有视觉标记. 适合打印版 PDF.
- **`colorlinks=true`**: 去掉方框, 改为彩色文字. 适合电子阅读版 PDF.

```latex
% config.tex 中 hyperref 的完整专业配置
% 重要: hyperref 必须是最后一个 \usepackage (少数例外见第8章)

\usepackage[
  % ---- PDF 文档属性 ----
  pdftitle     = {哈密顿力学导论},     % PDF 文件属性中显示的标题
  pdfauthor    = {张伟},               % PDF 文件属性中显示的作者
  pdfsubject   = {理论物理},           % PDF 文件属性中的主题
  pdfkeywords  = {经典力学, 哈密顿体系, 正则方程},

  % ---- 书签与导航 ----
  bookmarks         = true,            % 生成 PDF 侧边栏书签
  bookmarksnumbered = true,            % 书签显示章节编号 (如 "1. 经典力学")
  bookmarksopen     = true,            % PDF 打开时默认展开书签树
  bookmarksdepth    = 3,               % 书签树展开到第3层 (\subsubsection)

  % ---- 链接样式 ----
  colorlinks   = true,                 % 用彩色文字代替方框
  linkcolor    = blue!60!black,        % 内部链接颜色 (目录、交叉引用)
  citecolor    = green!50!black,       % 文献引用颜色
  urlcolor     = blue,                 % 外部 URL 颜色
  % 如需打印版, 将以上四行替换为:
  % hidelinks = true,

  % ---- 其他 ----
  unicode      = true,                 % 支持 Unicode 书签 (中文书签必须)
  pdfstartview = FitH                  % PDF 打开时的初始缩放比例
]{hyperref}

% cleveref 是少数必须在 hyperref 之后加载的宏包
\usepackage{cleveref}
```

---

### 6.2 PDF 书签中文乱码问题

在使用 XeLaTeX 或 LuaLaTeX 编译时, 中文书签一般无需额外处理. 但在使用 pdfLaTeX + CJK 方案时, 需要额外引入 `hyperref` 的中文支持.

```latex
% pdfLaTeX 环境下的中文书签修复方案

% 在 \usepackage{hyperref} 之前加入:
\usepackage{CJKutf8}      % CJK 中文支持
% hyperref 的 unicode=true 选项会自动处理 CJK 书签编码问题

% 推荐方案: 直接改用 XeLaTeX + ctex 宏包, 彻底规避编码问题
% \usepackage{ctex}  % ctex 宏包自动适配 XeLaTeX/LuaLaTeX/pdfLaTeX
```

---

## 7. 工程级编译黑魔法与多源字数统计

### 7.1 `latexmk`: 现代化一键编译终极方案

传统编译一份包含参考文献、索引、术语表的 LaTeX 文档需要按顺序运行.

```
xelatex main.tex
bibtex main
makeindex main
makeglossaries main
xelatex main.tex
xelatex main.tex
```

手动执行这 6 条命令, 且顺序不能出错. **`latexmk`** 通过分析各辅助文件的依赖关系和时间戳, 自动决定每次需要运行哪些工具、运行几次, 将上述流程压缩为一条命令.

```bash
# 基础用法: 使用 XeLaTeX 引擎编译 main.tex, 完成后打开 PDF
latexmk -xelatex -pdf -view=none main.tex

# 实时热重载模式: 监测所有源文件变化, 检测到变化后自动触发重新编译
# -pvc: Preview Continuously (持续预览)
latexmk -xelatex -pdf -pvc main.tex
```

强烈推荐在项目根目录创建 `.latexmkrc` 配置文件, 固化编译选项.

```perl
# 文件: .latexmkrc (Perl 语法)
# 放置在项目根目录, latexmk 会自动读取

# 设置默认 LaTeX 引擎为 XeLaTeX
$pdf_mode = 1;                           # 生成 PDF 输出
$pdflatex = "xelatex -synctex=1 -interaction=nonstopmode %O %S";

# 让 latexmk 自动处理 glossaries 宏包的编译
add_cus_dep('glo', 'gls', 0, 'run_makeglossaries');
add_cus_dep('acn', 'acr', 0, 'run_makeglossaries');

sub run_makeglossaries {
  my ($base_name, $path) = fileparse( $_[0] );
  pushd $path;
  my $return = system "makeglossaries '$base_name'";
  popd;
  return $return;
}

# 将生成的 PDF 命名为与 tex 文件相同的名称
$jobname = "main";

# 编译完成后不自动打开 PDF 查看器 (适合 CI/CD 环境)
$preview_mode = 0;
```

---

### 7.2 辅助垃圾文件清理与 `.gitignore` 最佳实践

一次完整的 LaTeX 编译会产生大量中间辅助文件. 这些文件不应被纳入版本控制.

以下是编译产物及其用途说明.

- **`.aux`**: 交叉引用、标签、页码的中间数据库, 每次编译更新.
- **`.log`**: 编译日志, 包含所有警告和错误信息.
- **`.toc`**, **`.lof`**, **`.lot`**: 目录、图片目录、表格目录的数据源.
- **`.out`**: `hyperref` 生成的 PDF 书签数据.
- **`.idx`**, **`.ind`**, **`.ilg`**: 索引的原始数据、处理结果和处理日志.
- **`.glo`**, **`.gls`**, **`.glg`**: 术语表的原始数据、处理结果和处理日志.
- **`.bbl`**, **`.blg`**: BibTeX 生成的参考文献格式化结果和处理日志.
- **`.synctex.gz`**: SyncTeX 文件, 支持 PDF 与源代码双向跳转.

```gitignore
# 文件: .gitignore
# LaTeX 编译产物 - 这些文件均可由源文件重新生成, 不纳入版本控制

# 核心辅助文件
*.aux
*.log
*.toc
*.lof
*.lot
*.out

# 索引相关
*.idx
*.ind
*.ilg

# 术语表相关
*.glo
*.gls
*.glg
*.acn
*.acr
*.alg

# 参考文献相关
*.bbl
*.blg

# SyncTeX (可选: 如需支持团队成员的 PDF 跳转功能则保留)
*.synctex.gz

# latexmk 的内部状态文件
*.fls
*.fdb_latexmk

# 最终 PDF 输出 (可选: 如果 CI/CD 自动部署 PDF 则保留)
# main.pdf
```

`latexmk -c` 命令清理除 PDF 外的所有中间文件, `latexmk -C` 连 PDF 一并清理.

---

### 7.3 `texcount`: 穿透多源文件的精准字数统计

学术论文常有严格的字数限制. 手动统计 LaTeX 文档的字数几乎不可能, 因为大量排版命令会干扰计数. `texcount` 工具可以智能地穿透 `\include` 和 `\input` 构成的多层文件树, 剥离所有 LaTeX 命令, 直接统计纯文本字数.

```bash
# 统计 main.tex 及其所有 \include/\input 子文件的总字数
texcount main.tex

# 显示各子文件的独立字数 (逐文件分项报告)
texcount -sub=chapter main.tex

# 仅统计正文字数, 排除注释、摘要等特殊区域
texcount -sum main.tex

# 生成详细的 HTML 格式报告
texcount -html main.tex > wordcount_report.html

# 中文文档的字数统计 (每个汉字计为一个词)
texcount -ch main.tex
```

`texcount` 统计结果示例输出.

```
File: main.tex
Words in text: 24831
Words in headers: 412
Words in captions: 198
Number of headers: 67
Number of floats/tables/figures: 23
Number of math inlines: 341
Number of math displayed: 89
```

---

## 8. 宏包冲突与大规模编译玄学报错自救

### 8.1 宏包引入的"蝴蝶效应": 理解冲突根源

LaTeX 的宏包系统本质上是一个扁平的命名空间. 每个宏包在加载时会定义、重定义或修改 LaTeX 的内部命令. 当两个宏包都试图修改同一个内部命令时, 后加载的宏包会覆盖前者的修改, 轻则产生警告, 重则引发运行时错误.

常见冲突类型及其症状如下.

- **`Option clash for package X`**: 同一个宏包被两个不同的地方用不同的选项加载了两次. 修复方法是确保在整个项目中只有**一处** `\usepackage[选项]{X}`, 且选项保持一致. 如果宏包 A 在内部已经加载了宏包 X (可在 `.log` 中搜索 `Package X`), 则你的代码中就不应再加载 X.
- **`Command \foo already defined`**: 两个宏包都定义了 `\foo` 命令. 解决方案是调整加载顺序, 或使用 `\let\oldfoo\foo` 保存旧定义后再加载冲突宏包.
- **`\end{X} occurred when \end{Y} was incomplete`**: 通常是宏包对环境结束钩子的重定义顺序冲突, 或者宏包修改了浮动体 (float) 处理逻辑造成的.

**`hyperref` 加载顺序铁律**: `hyperref` 宏包必须在导言区**最后**加载 (除少数例外). 原因是 `hyperref` 需要包裹和重定义几乎所有其他宏包定义的引用、标签、目录命令, 以将它们改造为可点击的超链接. 如果 `hyperref` 之后还加载了修改这些命令的宏包, 这些修改会绕过 `hyperref` 的包裹层, 导致链接失效或编译崩溃.

必须在 `hyperref` **之后**加载的少数例外包括.

- `cleveref`: 依赖 `hyperref` 的引用格式, 必须在其后加载.
- `nameref`: 同上.

---

### 8.2 `\listfiles`: 宏包版本拉网式排查神器

当编译崩溃且错误信息语焉不详时, 最有效的诊断工具是 `\listfiles`.

```latex
% 在 \documentclass 之前 (文件的绝对第一行) 加入:
\listfiles

\documentclass[12pt]{book}
% ... 其余内容照常 ...
```

加入 `\listfiles` 后, 编译日志 `.log` 文件的**最末尾**会追加一份所有已加载宏包的完整清单, 格式如下.

```
*File List*
 article.cls    2022/07/02 v1.4n Standard LaTeX document class
   size12.clo   2022/07/02 v1.4n Standard LaTeX file (size option)
    ctex.sty    2023/01/01 v2.5.10 ...
 geometry.sty   2020/01/02 v5.9 ...
 fancyhdr.sty   2022/11/09 v4.1 ...
hyperref.sty    2023/03/30 v7.00t ...
```

这份清单揭示每个宏包的**精确版本号和发布日期**. 当你遇到神秘崩溃时, 可以将这份清单与宏包的官方更新日志 (CTAN 上可查) 进行比对, 快速定位是否有某个宏包版本过旧、或某两个宏包的特定版本组合存在已知冲突.

---

### 8.3 系统化除错流程

遇到编译崩溃时, 建议按以下步骤逐一排查.

- **第一步: 读错误信息的第一行**. LaTeX 的错误信息通常在第一行就指出了错误类型和所在文件, 后续的 `l.XX` 表示错误发生在第 XX 行附近.
- **第二步: 二分法定位**. 如果错误信息晦涩, 在 `\includeonly{}` 中只保留一半章节, 如果问题消失则错误在另一半, 如此递归缩小范围.
- **第三步: 添加 `\listfiles`**. 对照 `.log` 末尾的宏包列表检查版本, 重点审查最近更新的宏包.
- **第四步: 注释 `\usepackage` 二分法**. 在导言区按组注释掉宏包, 找出触发冲突的那对宏包组合.
- **第五步: 查阅 CTAN 和 TeX.SE**. 确定冲突宏包组合后, 在 CTAN 的宏包主页和 tex.stackexchange.com 上搜索已知的解决方案.

---

## 9. 大型文档开箱即用多文件主模板

以下提供三个文件的完整代码, 构成一套可直接使用的大型项目模板框架. 目录结构如下.

```
project/
├── main.tex
├── config.tex
└── chapters/
    └── chap1.tex
```

---

### 模板一: 主控文件 `main.tex`

```latex
% ==================================================
% 文件: main.tex
% 描述: 大型文档主控文件 - 负责全局调度, 不含具体内容
% 编译: latexmk -xelatex -pdf main.tex
% ==================================================

\documentclass[
  12pt,        % 正文字号
  twoside,     % 双面排版, 支持奇偶页差异化布局
  openright,   % 每章从右手页 (奇数页) 开始
  a4paper      % A4 纸张
]{book}

% 引入所有宏包和全局配置 (使用 \input 平铺, 不产生换页)
\input{config}

% ---- 选择性编译控制 ----
% 正常出书时注释掉此行, 以编译全部章节
% 开发中只修改某章时, 取消注释并填入需要排版的章节
% \includeonly{chapters/chap1, chapters/chap3}

\begin{document}

% ================================================================
% 前言部分 (frontmatter): 罗马数字页码, 章节不带编号
% ================================================================
\frontmatter

% 标题页 (简化示例, 实际项目可用独立的 titlepage.tex)
\begin{titlepage}
  \centering
  \vspace*{5cm}
  {\Huge\bfseries 哈密顿力学导论\par}
  \vspace{1cm}
  {\Large 张伟 著\par}
  \vspace{0.5cm}
  {\large \today\par}
\end{titlepage}

% 目录区
\tableofcontents
\listoffigures
\listoftables

% 缩写对照表和符号表 (由 glossaries 宏包生成)
\printglossary[type=\acronymtype, title={英文缩写对照表}]
\printglossary[type=main, title={主要符号说明}]

% 前言章节 (不带编号)
\chapter*{前言}
\addcontentsline{toc}{chapter}{前言}   % 手动将无编号章节加入目录
本书旨在为读者系统介绍哈密顿力学的基本框架...

% ================================================================
% 正文部分 (mainmatter): 阿拉伯数字页码从 1 开始, 章节带编号
% ================================================================
\mainmatter

\include{chapters/chap1}    % 第一章
\include{chapters/chap2}    % 第二章
\include{chapters/chap3}    % 第三章

% ================================================================
% 后记部分 (backmatter): 页码延续, 章节不带编号
% ================================================================
\backmatter

% 附录 (章编号切换为大写字母)
\appendix
\include{appendices/appendixA}

% 参考文献
\bibliographystyle{unsrt}
\bibliography{bibliography}

% 书末索引
\printindex[main]

\end{document}
```

---

### 模板二: 配置参数文件 `config.tex`

```latex
% ==================================================
% 文件: config.tex
% 描述: 全局宏包引入与参数配置, 由 main.tex 通过 \input 引入
%       修改此文件影响整个项目的全局样式
% ==================================================

% ---- 中文支持 ----
% ctex 宏包自动适配 XeLaTeX/LuaLaTeX/pdfLaTeX, 无需手动配置字体
\usepackage[UTF8, heading=true]{ctex}

% ---- 数学 ----
\usepackage{amsmath}     % 高级数学排版环境
\usepackage{amssymb}     % 数学符号扩展
\usepackage{amsthm}      % 定理/引理/证明环境

% ---- 图形 ----
\usepackage{graphicx}              % 插图支持
\graphicspath{{figures/}{images/}} % 图片搜索路径, 引用时无需写路径前缀

% ---- 页面布局 ----
\usepackage{geometry}
\geometry{
  paper         = a4paper,
  twoside       = true,
  top           = 25mm,
  bottom        = 30mm,
  inner         = 25mm,
  outer         = 20mm,
  bindingoffset = 8mm,
  headheight    = 15pt,
  headsep       = 10pt,
  footskip      = 20pt
}

% ---- 页眉页脚 ----
\usepackage{fancyhdr}
\pagestyle{fancy}
\fancyhf{}

% 双面排版: 奇偶页差异化, 页码居外侧
\fancyhead[LE]{\nouppercase{\leftmark}}
\fancyhead[RO]{\nouppercase{\rightmark}}
\fancyfoot[LE, RO]{\thepage}
\renewcommand{\headrulewidth}{0.4pt}
\renewcommand{\footrulewidth}{0pt}

% 重载 plain 样式, 防止章首页顽固显示居中页码
\fancypagestyle{plain}{%
  \fancyhf{}
  \fancyfoot[LE, RO]{\thepage}
  \renewcommand{\headrulewidth}{0pt}
  \renewcommand{\footrulewidth}{0pt}
}

% ---- 目录与编号深度 ----
\setcounter{tocdepth}{2}       % 目录显示到 \subsection
\setcounter{secnumdepth}{2}    % 编号显示到 \subsection

% ---- 索引 ----
\usepackage{imakeidx}
\makeindex[
  name    = main,
  title   = {索引},
  intoc   = true,
  columns = 2
]

% ---- 术语表与缩写 ----
\usepackage[toc, acronym, symbols]{glossaries}
\makeglossaries

% 缩写定义
\newacronym{dnn}{DNN}{Deep Neural Network}
\newacronym{sgd}{SGD}{Stochastic Gradient Descent}

% 符号定义
\newglossaryentry{hamiltonian}{
  name        = {$H(q, p, t)$},
  description = {哈密顿量, 系统的总能量函数},
  sort        = {H}
}

% ---- standalone 宏包支持 (用于并入独立章节子文件) ----
\usepackage{standalone}

% ---- 其他常用宏包 ----
\usepackage{booktabs}    % 高质量三线表
\usepackage{microtype}   % 微排版优化, 改善行末断词和间距
\usepackage{setspace}    % 行距控制
\onehalfspacing          % 全局设置 1.5 倍行距

% ================================================================
% hyperref 必须最后引入 (cleveref 在其之后)
% ================================================================
\usepackage[
  pdftitle          = {哈密顿力学导论},
  pdfauthor         = {张伟},
  bookmarks         = true,
  bookmarksnumbered = true,
  bookmarksopen     = true,
  bookmarksdepth    = 3,
  colorlinks        = true,
  linkcolor         = blue!60!black,
  citecolor         = green!50!black,
  urlcolor          = blue,
  unicode           = true,
  pdfstartview      = FitH
]{hyperref}

% cleveref 必须在 hyperref 之后加载
\usepackage{cleveref}

% 自定义 cleveref 中文名称
\crefname{figure}{图}{图}
\crefname{table}{表}{表}
\crefname{equation}{式}{式}
```

---

### 模板三: 可独立编译的子章节文件 `chapters/chap1.tex`

```latex
% ==================================================
% 文件: chapters/chap1.tex
% 描述: 第一章内容 - 可独立编译预览, 也可被 main.tex 无缝并入
% 独立编译: xelatex chap1.tex (在此文件所在目录执行)
% 并入编译: main.tex 中的 \include{chapters/chap1} 自动处理
% ==================================================

% ---- 魔术注释: 告知编辑器真正的编译入口 ----
% !TEX root = ../main.tex

% ---- standalone 文档类: 独立/并入两用的关键 ----
% class=book: 独立编译时以 book 类为基础
% varwidth:   独立编译时页面宽度自适应内容
\documentclass[varwidth, class=book, 12pt]{standalone}

% ---- 以下导言区仅在独立编译时生效 ----
% 当 main.tex 通过 \include 并入此文件时,
% standalone 宏包会自动屏蔽此文件的 \documentclass 和全部导言区

\usepackage[UTF8, heading=true]{ctex}
\usepackage{amsmath}
\usepackage{amssymb}
\usepackage{graphicx}
\graphicspath{{../figures/}}  % 注意独立编译时路径需要加 ../

% ---- 独立编译时的最简页面设置 ----
\usepackage{geometry}
\geometry{a4paper, margin=2.5cm}

% 独立编译时 hyperref 仍然需要引入以避免 \label/\ref 报错
\usepackage[unicode=true, hidelinks]{hyperref}

% ---- 导言区结束 ----

\begin{document}
% standalone 并入时, \begin{document} 和 \end{document} 被自动屏蔽

% ================================================================
% 以下是章节的实际内容 - 这部分在独立编译和并入编译时均会出现
% ================================================================

\chapter{经典力学的哈密顿体系}

\section{从拉格朗日量到哈密顿量}

设系统的广义坐标为 $q_i$ ($i = 1, 2, \ldots, n$), 拉格朗日量定义为
\begin{equation}
  L(q, \dot{q}, t) = T - V
  \label{eq:lagrangian}
\end{equation}
其中 $T$ 为动能, $V$ 为势能. 由此定义广义动量
\begin{equation}
  p_i \equiv \frac{\partial L}{\partial \dot{q}_i}
  \label{eq:canonical_momentum}
\end{equation}

通过勒让德变换 (Legendre Transform), 从拉格朗日量过渡到哈密顿量
\begin{equation}
  H(q, p, t) = \sum_i p_i \dot{q}_i - L
  \label{eq:hamiltonian_def}
\end{equation}

如\cref{eq:lagrangian}和\cref{eq:hamiltonian_def}所示, 两种描述方式在数学上完全等价.

% 在正文中埋入索引标记
哈密顿量\index{哈密顿量}的核心优势在于, 它将系统的演化描述为相空间\index{相空间}中的一条轨线.

\section{正则方程}

对\cref{eq:hamiltonian_def}两侧取全微分, 可以导出哈密顿正则方程\index{哈密顿正则方程}
\begin{equation}
  \dot{q}_i = \frac{\partial H}{\partial p_i}, \qquad
  \dot{p}_i = -\frac{\partial H}{\partial q_i}
  \label{eq:hamilton_equations}
\end{equation}

这是一组关于 $2n$ 个变量 $(q_i, p_i)$ 的一阶常微分方程组,
比拉格朗日方程的 $n$ 个二阶方程在数值求解上具有显著优势.

\subsection{谐振子的哈密顿描述}

以一维简谐振子为例, 其哈密顿量为
\begin{equation}
  H = \frac{p^2}{2m} + \frac{1}{2}m\omega^2 q^2
\end{equation}

代入\cref{eq:hamilton_equations}立即得到
\begin{align}
  \dot{q} &= \frac{p}{m} \\
  \dot{p} &= -m\omega^2 q
\end{align}

这与牛顿第二定律的结论完全一致, 验证了哈密顿体系的正确性.

% ================================================================
% 章节内容结束
% ================================================================

\end{document}
% standalone 并入时此行被自动屏蔽
```

---

## 附录: 快速参考

### 编译命令速查

- **单次完整编译**: `latexmk -xelatex -pdf main.tex`
- **实时热重载**: `latexmk -xelatex -pdf -pvc main.tex`
- **清理中间文件**: `latexmk -c`
- **清理全部 (含 PDF)**: `latexmk -C`
- **字数统计**: `texcount -ch main.tex`
- **手动处理术语表**: `makeglossaries main`
- **手动处理索引**: `makeindex main`

### 常用计数器速查

- `\setcounter{tocdepth}{2}`: 目录深度控制.
- `\setcounter{secnumdepth}{2}`: 标题编号深度控制.
- `\setcounter{page}{1}`: 手动重置页码.
- `\setcounter{chapter}{0}`: 手动重置章编号.

### `\fancyhead` 位置代码速查

- `[L]`: 左侧 (单面模式或不区分奇偶时使用).
- `[C]`: 居中.
- `[R]`: 右侧.
- `[LE]`: 偶数页左侧.
- `[RO]`: 奇数页右侧.
- `[RE]`: 偶数页右侧.
- `[LO]`: 奇数页左侧.
- `[CO]`: 奇数页居中.
- `[CE]`: 偶数页居中.

---

*本指南覆盖了大型 LaTeX 项目从架构设计到编译部署的全部关键环节. 代码块均已添加详尽注释, 可直接复制到实际项目中使用.*
