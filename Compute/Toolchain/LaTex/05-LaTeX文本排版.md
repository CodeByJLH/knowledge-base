# 教科书级 LaTeX 文本排版与视觉美学终极圣经

> 本文档面向所有希望排出"国家级精品教科书"质感版面的 XeLaTeX 使用者. 全文聚焦纯文本与排版层级, 不涉及数学公式与图表. 所有数值具体到 pt/em/ex, 所有代码可直接复制编译.

---

## 1. 教科书字体多维立体交叉重组

### 1.1 TeX 内核字体模型 : NFSS 三要素底层解密

LaTeX 的字体选择系统(New Font Selection Scheme, NFSS)将字体拆解为三个互相正交的维度, 任意维度的切换不会影响另外两个维度. 这是教科书排版能够做到"粗体斜体同时存在"的核心机制.

**字族(Family)** 控制字体的"种类":

- `\rmfamily` : 衬线体(Roman), 正文的首选, 衬线细节引导视线流动, 降低长文阅读疲劳.
- `\sffamily` : 无衬线体(Sans-Serif), 标题、图注的首选, 几何感强, 视觉冲击力大.
- `\ttfamily` : 等宽体(Typewriter/Monospace), 代码、文件名的首选, 每个字符宽度一致.

**字相(Series)** 控制字体的"粗细与松紧":

- `\mdseries` : 中等粗细(Medium), 正文默认.
- `\bfseries` : 粗体(Bold), 用于强调关键概念.

**字形(Shape)** 控制字体的"姿态":

- `\upshape` : 直立正体(Upright).
- `\itshape` : 意大利斜体(Italic), 真正的斜体, 字形经过重新设计.
- `\slshape` : 倾斜体(Slanted), 仅是将正体几何倾斜, 非真正斜体, 出版场合慎用.
- `\scshape` : 小型大写(Small Caps), 用于专业术语、缩略词.

这三个维度可以自由叠加. 例如, 粗体意大利斜体的声明方式如下:

```latex
% 三维度叠加演示 : 无衬线族 + 粗相 + 斜形
{\sffamily\bfseries\itshape 这是无衬线粗斜体}
```

在 `fontspec` 环境下, 上述操作会自动映射到字体文件的 `BoldItalic` 字重, 不再产生伪斜(FakeSlant)问题.

---

### 1.2 `\emph{}` 的智能翻转逻辑 : 防止强调混乱的核心技术

原生 `\emph{}` 命令具有"智能翻转"(Context-Sensitive Toggle)特性. 其实现原理是: LaTeX 在执行 `\emph` 时, 会检查当前字形(Shape)是否为 `\upshape`. 若是, 则切换到 `\itshape`；若已经是 `\itshape`, 则切回 `\upshape`. 这保证了在任何嵌套深度下, 强调文字都与周围文字在视觉上形成对比.

```latex
% 演示 \emph 的嵌套翻转
这是正常正文, \emph{这里是强调斜体, \emph{这里又回到直立正文} 再次斜体}.
% 渲染结果 : 直立 → 斜体 → 直立 → 斜体
```

在教科书中, 这种机制避免了"在已经是斜体的环境(如引文块)中再次使用 `\textit{}` 造成强调失效"的视觉灾难. 规则很简单: **永远使用 `\emph{}` 来表达语义强调, 只有在明确需要"一定是斜体"的排版场合才使用 `\textit{}`.**

---

### 1.3 外部相对路径字体挂载 : `fontspec` + `xeCJK` 六路映射

为了彻底摆脱操作系统字体安装依赖, 教科书项目应将字体文件放置在项目内部的 `fonts/` 目录下, 通过 `fontspec` 的 `Path` 参数直接加载. 以下是包含全部六路映射的完整声明代码:

```latex
% 主控文件导言区 —— 西文字体挂载(以思源宋体为主字体示例)
\usepackage{fontspec}
\usepackage{xeCJK}

% ① 西文主字体 : TeX Gyre Termes(Times New Roman 的 OFL 替代品)
%    Path 必须以斜杠结尾, 路径相对于 .tex 文件所在目录
\setmainfont{TeXGyreTermes}[
  Path           = fonts/termes/,
  Extension      = .otf,
  UprightFont    = *-regular,
  BoldFont       = *-bold,
  ItalicFont     = *-italic,
  BoldItalicFont = *-bolditalic,
  % Scale 参数控制西文字体的视觉字高, 使其与中文字体视觉等高
  % 1.0 为原始大小, 略小于 1 可让西文看起来不过于突兀
  Scale          = 1.0
]

% ② 西文无衬线字体 : TeX Gyre Heros(Helvetica 的 OFL 替代品)
\setsansfont{TeXGyreHeros}[
  Path           = fonts/heros/,
  Extension      = .otf,
  UprightFont    = *-regular,
  BoldFont       = *-bold,
  ItalicFont     = *-italic,
  BoldItalicFont = *-bolditalic,
  Scale          = 0.95
]

% ③ 中文主字体 : 思源宋体(Source Han Serif)
%    AutoFakeSlant 和 AutoFakeBold 必须显式设为 false, 彻底禁用假粗/假斜
\setCJKmainfont{SourceHanSerifCN}[
  Path           = fonts/sourcehan-serif/,
  Extension      = .otf,
  UprightFont    = *-Regular,
  BoldFont       = *-Bold,
  % 思源宋体无原生斜体字文件, 此处用 Medium 字重作为视觉区分方案
  ItalicFont     = *-Medium,
  BoldItalicFont = *-Heavy,
  AutoFakeSlant  = false,    % 禁止伪斜体
  AutoFakeBold   = false     % 禁止假粗体
]

% ④ 中文无衬线字体 : 思源黑体(Source Han Sans)
\setCJKsansfont{SourceHanSansCN}[
  Path           = fonts/sourcehan-sans/,
  Extension      = .otf,
  UprightFont    = *-Regular,
  BoldFont       = *-Bold,
  ItalicFont     = *-Light,
  BoldItalicFont = *-Heavy,
  AutoFakeSlant  = false,
  AutoFakeBold   = false
]

% ⑤ 中文等宽字体(用于行内代码、文件路径) : 方正仿宋
\setCJKmonofont{FZFangSong-Z02}[
  Path      = fonts/fzsong/,
  Extension = .ttf,
  AutoFakeSlant = false,
  AutoFakeBold  = false
]
```

---

### 1.4 彻底禁用假粗体(FakeBold) : 出版印刷的底线

"假粗体"(FakeBold)是 LaTeX 在找不到真正粗体字文件时, 通过对普通字重进行描边加宽(Stroke Expansion)来伪造粗体效果的机制. 其本质是将字符轮廓向外膨胀约 0.4pt, 导致笔画粗细不均、内白空间被侵蚀、字符轮廓模糊, 在高分辨率印刷时尤为明显.

彻底禁用的方法有两个层面:

**层面一 : `fontspec` / `xeCJK` 声明时显式关闭**

这已在 1.3 节的代码中展示(`AutoFakeBold = false`). 这是最根本的解决方案, 一旦 LaTeX 在找不到粗体文件时将报错而非静默生成假粗体, 迫使排版师提供真实的粗体字文件.

**层面二 : 在 `xeCJK` 全局禁用所有字体的假相**

```latex
% 在所有 \setCJKmainfont 声明之前加入此行
% 确保 xeCJK 在任何情况下都不使用伪字形
\xeCJKsetup{
  AutoFakeBold = false,
  AutoFakeSlant = false
}
```

从出版学角度看, 假粗体在 300 dpi 以上的印刷品中会产生"墨水渗出"感, 是国家级教材审定委员会重点排查的质量问题之一.

---

### 1.5 中西文混排视觉字高控制 : `Scale` 参数的精确应用

当中文字体(通常设计为全角方块字, 字面率约 0.88)与西文字体(通常字面率约 0.72)在同一行内混排时, 视觉上西文会显得比中文矮小. 这是两种文字体系设计哲学不同导致的固有矛盾.

解决方案是通过 `fontspec` 的 `Scale` 参数, 将西文字体的渲染尺寸适当放大, 使其视觉字高与中文字高达到视觉平衡. 经验数值如下:

```latex
% 以正文字号 10.5pt(小四号)为基准
% TeX Gyre Termes(Times New Roman 风格)与思源宋体混排
% Scale = 1.05 意味着西文实际渲染为 10.5 × 1.05 = 11.025pt
\setmainfont{TeXGyreTermes}[
  Scale = 1.05,
  % ... 其他参数
]

% 若使用 Palatino 风格的 TeX Gyre Pagella
% Pagella 字面率较大, 通常 Scale = 1.0 即可达到视觉平衡
\setmainfont{TeXGyrePagella}[
  Scale = 1.0,
  % ...
]
```

精确的 `Scale` 值需要通过打印小样比对来最终确定. 一般原则: x 字高(小写字母 "x" 的高度)接近中文汉字重心高度(约字面高度的 45%)时, 混排效果最佳.

---

## 2. 字号体系与高级色彩的严谨对应

### 2.1 学术色彩美学 : 高教教科书色谱的配置

教科书配色的最高原则是"功能第一, 装饰第二". 颜色的功能是建立视觉层级, 引导读者注意力. 颜色种类过多将破坏层级感, 造成视觉疲劳. 国内外顶级教材(如 Springer 的 Lecture Notes、Oxford 的 Very Short Introductions 系列)通常将有色元素控制在 3 种以内.

以下是一套经典"理工科高教教材色谱"的完整配置代码:

```latex
\usepackage[dvipsnames, svgnames, x11names]{xcolor}

% ——— 教科书专用色彩系统 ———
% 主色 : 深邃学术蓝 (来自普鲁士蓝与午夜蓝的调和)
% 用途 : 章标题、关键定义框边框
\definecolor{TextbookBlue}{RGB}{0, 58, 120}

% 辅色 : 学术石墨灰
% 用途 : 节标题、图注文字、页眉页脚文字
\definecolor{TextbookGray}{RGB}{88, 88, 96}

% 正文色 : 深炭黑 (非纯黑, 降低纸面与文字的极端对比, 减少视觉疲劳)
% 原理 : 纯黑(0,0,0)在白纸上产生极高对比, 长时间阅读引发眼肌紧张
\definecolor{TextbookInk}{RGB}{28, 28, 35}

% 强调色 : 暗朱砂红
% 用途 : 重点词汇、警告框、关键公式标注
% 刻意压低饱和度, 避免廉价感
\definecolor{TextbookRed}{RGB}{168, 32, 42}

% 辅助底色 : 极淡灰(用于知识框背景)
% L*a*b* 空间中 L ≈ 96, 视觉上几乎是白色但有质感区别
\definecolor{TextbookBg}{RGB}{245, 245, 248}

% 辅助底色 : 极淡蓝(用于定义框背景)
\definecolor{TextbookBlueBg}{RGB}{237, 243, 252}

% 将正文颜色设置为深炭黑而非默认纯黑
\color{TextbookInk}
```

---

### 2.2 严谨的教科书字号级配表

中国高等教育出版社等机构的内部排版规范对字号有严格要求. 以下级配表针对 B5 开本(正文版心约 127mm × 187mm)的理工科教材:

```latex
% 使用 ctex 宏包, 中文字号用 \zihao{} 命令
% \zihao{} 参数与字号对照 : 
%   -0 = 初号(42pt), 0 = 初号(42pt), 1 = 一号(26pt), -1 = 小一(24pt)
%   2 = 二号(22pt), -2 = 小二(18pt), 3 = 三号(16pt), -3 = 小三(15pt)
%   4 = 四号(14pt), -4 = 小四(12pt), 5 = 五号(10.5pt), -5 = 小五(9pt)
%   6 = 六号(7.5pt), -6 = 小六(6.5pt)

% 字号级配完整声明
% 章标题 : 一号 + TextbookBlue + 无衬线粗体
% → 26pt 在 B5 版心内视觉冲击足够, 不显压迫
\ctexset{
  chapter = {
    format = \zihao{1}\sffamily\bfseries\color{TextbookBlue},
  },
  % 节标题 : 小二 + TextbookBlue + 无衬线粗体
  section = {
    format = \zihao{-2}\sffamily\bfseries\color{TextbookBlue},
  },
  % 小节标题 : 四号 + TextbookGray + 无衬线粗体
  subsection = {
    format = \zihao{4}\sffamily\bfseries\color{TextbookGray},
  },
  % 小小节标题 : 小四 + TextbookGray + 衬线粗体(回归正文族)
  subsubsection = {
    format = \zihao{-4}\rmfamily\bfseries\color{TextbookGray},
  },
}

% 正文 : 小四(12pt), 这是国内高教教材正文的事实标准
% 在 B5 版心每行约 35-38 个汉字, 视觉阅读舒适度最佳
\zihao{-4}\rmfamily

% 脚注 : 六号(7.5pt)
% 注 : 脚注字号在 \footnotesize 命令中由全局字号自动推算
% 通过 footnote 宏包精确控制

% 页眉页脚 : 小五(9pt)
% 见第九章 fancyhdr 配置节

% 图注/表注 : 五号(10.5pt)
% 见第九章
```

**各层级字号联动总览:**

- 章标题 → 一号(26pt), 无衬线粗体, 深蓝色
- 节标题 → 小二(18pt), 无衬线粗体, 深蓝色
- 小节标题 → 四号(14pt), 无衬线粗体, 石墨灰
- 小小节标题 → 小四(12pt), 衬线粗体, 石墨灰
- 正文 → 小四(12pt), 衬线常规体, 深炭黑
- 脚注 → 六号(7.5pt), 衬线常规体
- 边注 → 小五(9pt), 衬线常规体, 石墨灰
- 页眉页脚 → 小五(9pt), 无衬线常规体

---

### 2.3 行距联动底层逻辑 : `\fontsize` 的正确用法

LaTeX 的行距(Baseline Skip)在底层由 `\baselineskip` 寄存器控制. 当字号改变时, 若不同步修改 `\baselineskip`, 相邻两行文字的基线间距将保持原值, 导致大字号下行间距过窄(字符上下重叠)或小字号下行间距过宽(版面稀疏浪费).

`\fontsize{size}{baselineskip}\selectfont` 是同时设置字号与行距的原子命令. 其中第二个参数 `baselineskip` 的黄金比例是字号的 **1.2 倍(西文)** 至 **1.4 倍(中文)**. 中文需要更大的行距倍数, 原因在于汉字字面率高, 行间留白需要更多才能清晰区分行间界限.

```latex
% 正确示例 : 正文 12pt, 行距 16.8pt(12 × 1.4 = 16.8)
% 这是中文教材正文的推荐行距
\fontsize{12pt}{16.8pt}\selectfont

% 脚注 7.5pt, 行距 10.5pt(7.5 × 1.4 = 10.5)
\fontsize{7.5pt}{10.5pt}\selectfont

% 章标题 26pt, 行距 31.2pt(26 × 1.2 = 31.2)
% 标题通常行数少, 可适当缩小行距倍数
\fontsize{26pt}{31.2pt}\selectfont

% 错误示例(会导致重叠) : 
% \fontsize{26pt}{16.8pt}\selectfont  % 行距没有随字号放大！
```

在使用 `linespread` 宏包进行全局行距设置时, 需要理解其参数含义. `\linespread{1.5}` 不是将行距设为字号的 1.5 倍, 而是在 LaTeX 内部基准行距(约字号的 1.2 倍)的基础上再乘以 1.5. 因此:

```latex
% 以下两者等价, 均实现"字号的 1.5 倍行距"
\linespread{1.25}  % 1.25 × 1.2 = 1.5 倍字号
% 或
\usepackage{setspace}
\setstretch{1.5}   % setspace 宏包直接指定倍数, 更直观
```

---

## 3. 标题样式的像素级爆改与版面几何学重构

### 3.1 `titlesec` 宏包 : `\titleformat` 逐参数解析

`titlesec` 宏包提供了对 LaTeX 所有层级标题的完全控制权. `\titleformat` 命令的完整语法如下:

```
\titleformat{命令}{形状}{标题编号格式}{编号与标题文字间距}{前置代码}[后置代码]
```

六个参数的详细说明:

- **{命令}** : 目标标题命令, 如 `\chapter`, `\section`, `\subsection`.
- **{形状}** : 整体布局形状.
  - `hang` : 编号悬挂于左侧(最常用于节级标题).
  - `display` : 编号独占一行, 标题文字另起一行(最适合章级标题).
  - `block` : 整体作为一个块, 文字在编号后换行并对齐到编号末端.
  - `frame` : 用方框包围整个标题(配合背景色使用).
- **{标题编号格式}** : 控制"第一章"中"第一章"三个字的字体与颜色.
- **{编号与标题文字间距}** : 编号结束后到标题文字开始前的水平距离, 建议 `1em`.
- **{前置代码}** : 标题文字渲染之前执行的代码, 通常在此设置字体、颜色、字号.
- **[后置代码]** : (可选)标题文字渲染之后执行的代码.

**实战 : 将章标题改造为带背景色块的出版样式**

```latex
\usepackage{titlesec}

% 章标题 : display 形状, 编号单独一行, 带背景色块装饰
\titleformat{\chapter}
  [display]                          % 形状 : 编号与文字分两行
  {%
    % 前置代码 : 绘制一条横贯版心的深蓝色色条
    \color{TextbookBlue}%
    \sffamily\bfseries%
  }
  {%
    % 编号格式 : "第 X 章" , 字号小二, 字母间距加大
    \zihao{-2}\color{TextbookGray}%
    \MakeUppercase{\chaptertitlename}\thechapter
  }
  {0pt}                              % 编号行与标题行的垂直间距
  {%
    % 标题文字前置 : 一号字, 深蓝色
    \zihao{1}\color{TextbookBlue}%
    % 在标题上方绘制一条 3pt 宽的横线(使用 titlerule)
    \titlerule[3pt]\vspace{6pt}%
  }
  [%
    % 后置代码 : 标题下方绘制一条 1pt 宽的横线, 与上方3pt形成视觉层次
    \vspace{4pt}\titlerule[1pt]%
  ]

% 节标题 : hang 形状, 左侧色条装饰
\titleformat{\section}
  [hang]
  {\zihao{-2}\sffamily\bfseries\color{TextbookBlue}}
  {%
    % 在编号左侧绘制一条 4pt 宽 × 0.9em 高的竖色条
    \colorbox{TextbookBlue}{\hspace{2pt}\vphantom{X}\hspace{2pt}}%
    \hspace{4pt}\thesection
  }
  {0.8em}
  {}

% 小节标题 : 简洁的 hang 形状
\titleformat{\subsection}
  [hang]
  {\zihao{4}\sffamily\bfseries\color{TextbookGray}}
  {\thesubsection}
  {0.8em}
  {}
```

---

### 3.2 `\titlespacing` : 章节标题留白的视觉心理学

大面积留白(Whitespace)在教科书设计中具有深刻的认知心理学意义: 它为读者的大脑提供"缓冲区", 暗示"一个重要的新单元即将开始", 降低认知负荷. 顶级学术出版社(如 Cambridge University Press)的章标题通常在上方保留页面高度约 15%–20% 的空白.

```latex
% \titlespacing{命令}{左缩进}{上方间距}{下方间距}[右侧间距]
% 所有距离均支持弹性长度语法

% 章标题上方留白 50pt, 下方留白 30pt
% 左缩进 0pt(章标题通常顶格)
\titlespacing{\chapter}
  {0pt}             % 左缩进
  {50pt}            % 上方留白 : 约两行正文高度, 暗示"新章节开始"
  {30pt}            % 下方留白 : 大于节标题下方留白, 建立层级差异

% 节标题上方留白 24pt, 下方留白 12pt
% 24pt = 2倍正文行高, 提供充足的"段落间视觉气口"
\titlespacing{\section}
  {0pt}
  {24pt plus 4pt minus 2pt}   % 弹性长度, 允许 TeX 在分页时适当调整
  {12pt plus 2pt minus 1pt}

% 小节标题上方留白 18pt, 下方留白 8pt
\titlespacing{\subsection}
  {0pt}
  {18pt plus 3pt minus 1.5pt}
  {8pt plus 1pt minus 0.5pt}
```

---

### 3.3 奇偶页标题的左右对称对齐

高级教科书的一个标志性细节是: 奇数页(右手页)的节标题靠右对齐, 偶数页(左手页)的章标题靠左对齐. 这与翻开书本时的视觉对称性相吻合——阅读者的视线在奇偶页之间形成"镜像平衡".

```latex
% titlesec 支持通过 \titleformat 的第一参数实现奇偶页差异化
% 需要配合 changepage 宏包检测奇偶页

\usepackage{changepage}

% 节标题奇偶页对齐控制
\titleformat{\section}
  [hang]
  {\zihao{-2}\sffamily\bfseries\color{TextbookBlue}}
  {\thesection}
  {0.8em}
  {%
    % 在标题前置代码中检测奇偶页并设置对齐
    \checkoddpage
    \ifoddpage\raggedright\else\raggedleft\fi
  }

% 注 : 上述方案对长标题的断行行为有影响
% 更稳健的方案是通过 fancyhdr 的 \fancyhead 实现奇偶页页眉差异
% 见第九章完整实现
```

---

## 4. 段落几何学、断字孤行控制与现代微版式调整

### 4.1 缩进、行距与段距的黄金比例

**首行缩进**

中文教科书的首行缩进标准为 2 个全角汉字宽度(2em). 这一规范来源于国家标准 GB/T 15834-2011《标点符号用法》, 也是《普通高中语文课程标准》等文件对出版物的明确要求.

```latex
% 全局首行缩进 2em(中文环境, em 即一个全角汉字宽)
\setlength{\parindent}{2em}

% 注 : 在 ctex 宏包下, \parindent 默认已设为 2em
% 若使用 indentfirst 宏包, 可确保每章第一段也有缩进
\usepackage{indentfirst}
```

**全局行距**

```latex
\usepackage{setspace}
% 1.4 倍行距 : 中文正文的推荐基准
% 经验依据 : 字面率 0.88 的汉字在 1.4 倍行距下, 行间白空间约为字高的 0.17 倍
% 这一比例使视线能清晰区分行界, 同时不浪费纸张
\setstretch{1.4}
```

**段落间距**

教科书中的"段距"(Paragraph Skip)控制正文内相邻段落的纵向间隔. 通常有两种设计哲学:

- **无段距流派**(英美顶级出版社主流) : 完全依靠首行缩进区分段落, `\parskip = 0pt`. 优点是版面紧凑、字符密度高, 单位信息量大.
- **有段距流派**(国内理工科教材主流) : 在首行缩进的基础上, 添加约 `0.5ex`–`1ex` 的段距. 优点是视觉更宽松、适合非连续阅读的参考类用途.

```latex
% 段距设置 : 0.8ex(约正文行高的 1/13)
% 选择 ex 单位而非 pt : ex 随字号自动缩放, 具有字体自适应性
\setlength{\parskip}{0.8ex plus 0.3ex minus 0.2ex}
```

---

### 4.2 断字与孤行死锁控制

**孤字(Widow)与孤行(Orphan)** 是专业出版中必须消灭的两种版面缺陷:

- **孤字**(Widow) : 一个段落的最后一行(通常只有 1–3 个字)被单独推到下一页顶部.
- **孤行**(Orphan / Club Line) : 一个段落的第一行(或标题)被单独留在上一页底部.

LaTeX 通过对应的惩罚参数来阻止这类情况. 惩罚值越高, TeX 越努力避免对应情况:

```latex
% 孤字惩罚(防止段落最后一行出现在下一页顶部)
% 取值范围 0–10000；10000 表示绝对禁止
\widowpenalty  = 10000

% 孤行惩罚(防止段落第一行出现在上一页底部)
\clubpenalty   = 10000

% 防止章节标题出现在页面底部(无正文跟随)
% 此参数控制标题与其后文字分离的惩罚
\predisplaypenalty = 10000

% 允许 TeX 在必要时拉伸段落末尾的空白以调整分页
% (当严格的孤行控制导致版面过松时, 适当放宽)
\emergencystretch = 3em
```

---

### 4.3 `microtype` 宏包 : 亚像素级的视觉修正

`microtype` 宏包实现了 Hermann Zapf 等字体设计大师倡导的微版式(Microtypography)技术, 是现代专业排版与"普通 LaTeX 输出"之间最重要的质量分水岭. 它包含两个核心技术:

**字符伸缩(Font Expansion / hz Program)**: 允许字体在极小范围内(约 ±2%)水平缩放, 从而让 TeX 在寻找最优断行点时拥有更大的调整空间. 结果是: 行尾的大段空白(overfull/underfull hbox)大幅减少, 单词间距更均匀.

**标点凸排(Character Protrusion / Margin Kerning)**: 将行首/行尾的特定标点符号(如连字符、句号、引号)微微突出到版心边界之外, 使文字块的视觉边缘呈现为一条直线, 消除因标点符号较窄导致的"锯齿感".

```latex
\usepackage[
  % 开启字符伸缩
  expansion  = true,
  % 开启标点凸排
  protrusion = true,
  % 开启追踪(字符间距微调, 用于小型大写字母等特殊场景)
  tracking   = true,
  % 开启字距调整(配合 OpenType 字体的 kern 特性)
  kerning    = true,
  % 开启连字(fi, fl 等标准连字)
  % 注 : 中文排版中此项对西文部分有效
  activate   = {basic, protrusion, expansion, tracking, kerning},
  % 对 CJK 字符禁用伸缩(汉字不适合水平缩放)
  % 通过 DisableLigatures 防止等宽字体触发连字
  DisableLigatures = {encoding = T1, family = tt*},
  verbose    = false,         % 不在日志中输出微版式统计信息
  babel      = true           % 与 babel/polyglossia 协同
]{microtype}
```

---

### 4.4 弹性间距微调 : 网格对齐(Grid Alignment)

专业教科书的版面设计遵循"基线网格"(Baseline Grid)原则 : 正文区域内的所有文字, 无论所在何处, 其基线都应对齐到一条固定间距的水平网格. 这使得正文内容在翻透纸张时能够完美对位, 是印刷品"精度感"的核心来源.

在 LaTeX 中, 弹性长度(Rubber Length)是实现近似网格对齐的工具:

```latex
% 弹性长度语法 : 固定值 plus 正弹性 minus 负弹性
% 解读 : TeX 首选 10pt, 最大可拉伸到 12pt, 最小可压缩到 9pt
\vspace{10pt plus 2pt minus 1pt}

% 教科书中的典型应用场景一 : 插入弹性空白作为"垂直弹簧"
% 使章节引言块与正文之间的间距自动适应页面余量
\vspace{12pt plus 4pt minus 3pt}

% 典型应用场景二 : 段前段后的弹性控制
% (在 titlesec 的 \titlespacing 中已大量使用)

% 典型应用场景三 : tcolorbox 内部的弹性 padding
% 见第七章
```

---

## 5. 学术装饰线大集结

### 5.1 彻底解决 `\underline` 的换行灾难

原生 `\underline{}` 命令存在两个根本性缺陷:

- **不能自动换行** : `\underline` 通过 `\hbox` 实现, 将内容装入一个不可断行的盒子, 导致长句下划线在行尾直接溢出版心.
- **压迫字母下脚(Descender)** : 下划线的默认位置距离基线 0.4pt, 会直接与 g、p、y 等字母的下伸部分(Descender)发生碰撞叠压.

解决方案是引入 `ulem` 宏包. `ulem` 通过重新实现为可断行的命令链克服了上述问题:

```latex
% [normalem] 参数至关重要 : 防止 ulem 将 \emph 语义替换为下划线
% 不加此参数时, ulem 会将全书的 \emph{} 渲染为下划线而非斜体
% 这是一个全局性的灾难性改变
\usepackage[normalem]{ulem}

% 若需要同时支持中文下划线折行, 引入 xeCJKfnteph 宏包
\usepackage{xeCJKfnteph}
```

---

### 5.2 丰富的划线与着重号特效展示

```latex
% ① 普通下划线(自动换行版)
\uline{这是一段能够自动换行的下划线文本, 适合批改注记和重点标注场合使用}

% ② 双下划线(适合法律条文中的特殊强调)
\uuline{双下划线文本 : 法律文书中标注绝对禁止事项}

% ③ 波浪线(适合语文教材中的形容词、拟声词标注)
\uwave{波浪线文本 : 适合标注需要学生特别注意的语言现象}

% ④ 删除线/中划线(适合代码废弃提示、文稿修订标注)
\sout{这段文字已被废弃, 对应的 API 在 v3.0 中移除}

% ⑤ 虚线下划线(适合待填写空白的视觉提示)
\dashuline{待填入内容的占位空间}

% ⑥ 着重号(中文出版规范中替代斜体的强调方式)
% 需要 xeCJK 的着重号支持
\CJKunderline{着重号文字}      % 单下划线
\CJKunderdot{需要着重的文字}    % 字下加圆点(最符合中文出版规范)
\CJKunderwave{波浪形着重号}     % 字下波浪线

% ⑦ 组合使用示例 : 带颜色的下划线
% ulem 支持通过 \color 命令自定义下划线颜色
{\color{TextbookRed}\uline{红色下划线强调文字}}
```

**各类装饰线的适用场景总结 : **

- `\uline` : 一般重点标注、批改符号
- `\uuline` : 最高级别强调、法规条文关键字
- `\uwave` : 外语教材的语音特征标注、语文教材的修辞手法标注
- `\sout` : 版本变更记录、代码废弃提示
- `\dashuline` : 填空题、问卷调查题
- `\CJKunderdot` : 符合 GB/T 15834 规范的中文着重号

---

### 5.3 防止 `ulem` 污染 `\emph` 语义

这是一个被大量中文 LaTeX 用户忽视的陷阱. `ulem` 宏包的默认行为会将 `\emph` 的渲染方式从斜体强行替换为下划线. 原因是 `ulem` 的开发初衷是用于添加标注的场景, 在这类场景中下划线比斜体更明显.

验证问题是否存在:

```latex
% 如果你的文档中出现以下现象, 说明 ulem 污染了 \emph : 
% 原本应该是斜体的 \emph{强调词} 却被渲染为了下划线
这是正文, \emph{这段应该是斜体} 应该是斜体而不是下划线.
```

正确的解决方案已在 5.1 节给出 : **务必在 `\usepackage` 时加上 `[normalem]` 可选参数**:

```latex
\usepackage[normalem]{ulem}  % 正确
% \usepackage{ulem}          % 错误！会污染全书的 \emph
```

---

## 6. 纯文本语境下的高精度上下标与字母特效

### 6.1 文本模式上下标 : `\textsuperscript` 与 `\textsubscript`

在纯文本语境(即非数学公式环境)中, 排版上下标有两种方案, 其质量差异显著:

**方案一 : 原生命令(质量一般)**

```latex
% 上标 : 适合脚注编号、序数词
第1\textsuperscript{st}次实验得到的结果
北京\textsuperscript{①}

% 下标 : 适合化学名称的纯文本表达
H\textsubscript{2}SO\textsubscript{4}(纯文本化学式)
```

原生 `\textsuperscript` 的实现方式是: 将正文字体缩小到约 70%, 再垂直上移约 0.45em. 这种机制产生的上标字符与正文的粗细对比(由于字体缩小导致的笔画相对变粗)有时显得突兀.

**方案二 : `realscripts` 宏包(出版级质量)**

```latex
\usepackage{realscripts}
% realscripts 重新定义了 \textsuperscript 和 \textsubscript
% 它优先调用 OpenType 字体中内置的上下标字形(sup/subs OpenType Feature)
% 这些字形是字体设计师专门为上下标尺寸优化的, 笔画粗细与正文协调
% 效果 : 上标字符的视觉粗细与正文完全一致, 无"微缩感"

第1\textsuperscript{st} 次实验  % 调用字体的 sup 字形
参考文献\textsuperscript{[3]}    % 调用 sup 字形的数字
```

注意: `realscripts` 仅在 `fontspec` 加载且字体具有对应 OpenType 特性时才能发挥最大效果. 对于不具备 `sups` / `subs` 特性的字体, 它会自动降级到传统的缩放方案.

---

### 6.2 字母文本特效

**小型大写字母(Small Caps)**

小型大写字母是指字形与大写字母相同, 但高度约等于小写字母 x 字高的字母. 它是西文排版中处理缩略词(NATO, ISBN, HTML)和专有名词的经典方案, 能避免全大写字母在正文中"视觉暴力".

```latex
% 使用 fontspec 时, 确保字体文件包含 smcp OpenType 特性
{\scshape Nato}       % → N ATO(小型大写)
\textsc{isbn 978-0}   % → ISBN 978-0(小型大写)

% 在章头部分使用小型大写的作者名 : 视觉高雅, 符合学术惯例
\begin{center}
  {\scshape Zhang San \and Li Si}\\[0.5em]
  {\footnotesize 北京大学计算机学院}
\end{center}
```

**英文全大写时的字距微调(Letter-Spacing / Tracking)**

全大写字母序列(如标题中的 CHAPTER)在字距为零时视觉上显得拥挤. 专业的解决方案是适当增加字母间距:

```latex
% microtype 宏包的追踪功能(需在导言区开启 tracking=true)
% \textls[追踪值]{文字}
% 追踪值单位是 1/1000 em；100 = 在每两字母间增加 0.1em 间距
\textls[120]{CHAPTER ONE}       % 字母间距加宽 0.12em

% 更精确的方案 : 使用 fontspec 的 LetterSpace 特性
{\addfontfeature{LetterSpace=12} CHAPTER ONE}
% LetterSpace 值 12 = 每千字宽增加 12 单位 = 约 0.012em per pair
```

---

## 7. 结构化纯文本块与视觉焦点设计

### 7.1 名言与引言(Blockquote)的出版级排版

教科书每章开头的"引言名言"是建立章节氛围的重要视觉元素. 标准的出版处理方式是: 左右缩进各约 3em, 字体切换为衬线斜体, 左侧附一条细色条, 背景填充极浅灰.

```latex
\usepackage{tcolorbox}
\tcbuselibrary{skins, breakable}

% 定义"章首引言"环境
\newtcolorbox{chapterquote}{
  % 无圆角, 无边框, 极浅灰背景
  enhanced,
  sharp corners,
  boxrule    = 0pt,               % 外边框线宽为 0(无边框)
  frame code = {},                % 清除默认 frame
  % 左侧 3pt 宽的深蓝色装饰竖条
  borderline west = {3pt}{0pt}{TextbookBlue},
  % 内部 padding : 左 12pt, 右 12pt, 上下各 8pt
  left       = 12pt,
  right      = 12pt,
  top        = 8pt,
  bottom     = 8pt,
  % 背景色 : 极浅灰(几乎白色, 有质感区别)
  colback    = TextbookBg,
  % 允许跨页断行(长引言保护)
  breakable,
}

% 使用示例
\begin{chapterquote}
  \itshape\zihao{-4}%
  教育不是注满一桶水, 而是点燃一把火.\\[4pt]
  {\upshape\color{TextbookGray}\small ——威廉·巴特勒·叶芝}
\end{chapterquote}
```

---

### 7.2 提示与注意(Callout) : 无色线条提示框的层次设计

根据视觉疲劳学研究, 大面积彩色背景(尤其是暖色)会在长时间阅读后加速眼肌疲劳. 因此, 出版规范要求功能性提示框**仅通过线条粗细、虚实、字体切换和内部留白来建立层次**, 而非依赖彩色背景.

以下设计三种纯文本提示框:

```latex
% ——— 框体一 : "知识链接"(细实线, 正常字体)———
\newtcolorbox{knowledgelink}[1][]{
  enhanced,
  sharp corners,
  % 仅顶部和底部各一条 0.5pt 的细横线, 无左右边框
  borderline north = {0.5pt}{0pt}{TextbookGray},
  borderline south = {0.5pt}{0pt}{TextbookGray},
  boxrule    = 0pt,
  frame code = {},
  colback    = white,
  left       = 6pt, right = 6pt, top = 6pt, bottom = 6pt,
  % 标题 : 小五号无衬线粗体, 石墨灰
  title      = {\zihao{-5}\sffamily\bfseries\color{TextbookGray}知识链接},
  coltitle   = TextbookGray,
  attach boxed title to top left = {yshift=-2pt, xshift=6pt},
  boxed title style = {colback=white, boxrule=0pt, sharp corners},
  #1
}

% ——— 框体二 : "思维拓展"(左侧单边细实线, 仿宋字体)———
\newtcolorbox{thinkingextend}[1][]{
  enhanced,
  sharp corners,
  boxrule    = 0pt,
  frame code = {},
  % 左侧 1.5pt 宽的石墨灰竖条
  borderline west = {1.5pt}{0pt}{TextbookGray},
  colback    = white,
  left       = 10pt, right = 6pt, top = 4pt, bottom = 4pt,
  % 字体切换为仿宋体, 以区别于正文
  fontupper  = {\CJKfamily{zhfs}\zihao{-5}},
  #1
}

% ——— 框体三 : "警告注意"(左侧 3pt 宽暗红竖条, 加粗虚线顶部横线)———
\newtcolorbox{warningbox}[1][]{
  enhanced,
  sharp corners,
  boxrule    = 0pt,
  frame code = {},
  % 左侧 3pt 宽的暗红色竖条 : 视觉上比"思维拓展"更紧迫
  borderline west = {3pt}{0pt}{TextbookRed},
  % 顶部 0.8pt 宽的暗红色横线(虚线, 通过 dash pattern 实现)
  borderline north = {0.8pt}{0pt}{TextbookRed},
  colback    = white,
  left       = 12pt, right = 6pt, top = 6pt, bottom = 6pt,
  % 标题 : 小五号无衬线粗体, 暗红色
  title      = {\zihao{-5}\sffamily\bfseries\color{TextbookRed}⚠ 注意},
  coltitle   = TextbookRed,
  attach boxed title to top left = {yshift=-2pt, xshift=8pt},
  boxed title style = {colback=white, boxrule=0pt, sharp corners},
  #1
}

% 使用示例
\begin{knowledgelink}
  本节内容与第三章 3.4 节的线性代数基础密切相关, 建议复习向量空间的基本定义.
\end{knowledgelink}

\begin{thinkingextend}
  试从信息论的角度重新审视本节提出的算法 : 其时间复杂度是否触及了理论下界？
\end{thinkingextend}

\begin{warningbox}
  在调用本函数之前, 必须确保已完成初始化序列, 否则将导致未定义行为.
\end{warningbox}
```

---

### 7.3 重点文本框 : 带彩色边框与背景的知识总结块

```latex
% 利用 \fcolorbox 实现简单的带彩色边框+背景的文本块
% 语法 : \fcolorbox{边框色}{背景色}{内容}
% 注意 : \fcolorbox 不支持自动换行, 需配合 minipage 使用

\fcolorbox{TextbookBlue}{TextbookBlueBg}{%
  \begin{minipage}{\dimexpr\linewidth-2\fboxsep-2\fboxrule\relax}
    \vspace{4pt}
    {\sffamily\bfseries\color{TextbookBlue}\zihao{-4}本章重点总结}\\[4pt]
    \zihao{-4}\rmfamily
    \begin{itemize}[nosep, leftmargin=1.5em]
      \item NFSS 字体模型将字族、字相、字形三要素正交分离.
      \item \texttt{fontspec} 通过 \texttt{Path} 参数实现项目内字体挂载.
      \item \texttt{microtype} 宏包的字符伸缩技术是专业排版的关键分水岭.
    \end{itemize}
    \vspace{4pt}
  \end{minipage}
}
```

---

## 8. 列表美学与段落微排版

### 8.1 `enumitem` 宏包 : 消灭列表的垂直间距灾难

LaTeX 默认的列表环境(`itemize`, `enumerate`)在列表项之间、列表与上下正文之间保留了约 `\parsep + \topsep` 的垂直间距. 这些间距在孤立使用时尚可, 但在教科书正文中大量嵌套使用时会造成严重的版面稀疏感.

```latex
\usepackage{enumitem}

% 全局消灭默认列表的多余间距
% [nosep] 等价于同时设置 noitemsep + topsep=0pt + partopsep=0pt
\setlist{nosep}

% 但过于紧凑有时也不好看, 推荐为教科书列表设置一个平衡值
\setlist[itemize]{
  topsep     = 4pt,     % 列表与上方正文的间距
  parsep     = 0pt,     % 列表项内段落间距(通常 0)
  itemsep    = 2pt,     % 列表项之间的间距
  leftmargin = 1.8em,   % 左缩进(比默认值略小, 与正文对齐感更好)
  labelsep   = 0.5em    % 序号/项目符号与文字之间的间距
}

\setlist[enumerate]{
  topsep     = 4pt,
  parsep     = 0pt,
  itemsep    = 2pt,
  leftmargin = 2em,
  labelsep   = 0.5em
}

% 嵌套列表的缩进控制(默认嵌套层级会越来越缩进, 需要限制)
\setlist[itemize,2]{leftmargin=1.5em}
\setlist[enumerate,2]{leftmargin=1.5em}
```

---

### 8.2 序号样式个性化定制

`enumitem` 通过 `label=` 参数精确控制列表序号的样式. 以下演示国内教材中常用的各种序号格式:

```latex
% ① 带圈数字序号(符合国家教材规范的正式步骤列表)
\begin{enumerate}[
  label  = \protect\circled{\arabic*},   % ①②③ 格式
  leftmargin = 2.5em,
  labelsep   = 0.5em
]
  \item 第一步 : 安装依赖环境
  \item 第二步 : 配置初始参数
\end{enumerate}

% 辅助命令 : 生成带圈数字(需要 tikz 或简单实现)
\newcommand{\circled}[1]{%
  \tikz[baseline=(char.base)]{%
    \node[shape=circle, draw, inner sep=1.2pt,
          minimum size=1.4em, line width=0.4pt,
          font=\small] (char) {#1};%
  }%
}

% ② 中文大写序号(适合规范性条款、政策文件型教材)
\begin{enumerate}[
  label  = (\chinese*),   % (一)(二)(三)格式
  leftmargin = 3em
]
  \item 第一条规定
  \item 第二条规定
\end{enumerate}

% ③ 小括号数字序号(常见于习题集、练习题列表)
\begin{enumerate}[
  label  = (\arabic*),      % (1)(2)(3) 格式
  leftmargin = 2.5em
]
  \item 请描述冒泡排序的时间复杂度.
  \item 请给出快速排序的最坏情况.
\end{enumerate}

% ④ 阿拉伯数字加句点(标准教材步骤列表)
\begin{enumerate}[
  label  = \arabic*.,       % 1. 2. 3. 格式
  leftmargin = 2em
]
  \item 打开终端
  \item 输入命令
\end{enumerate}

% ⑤ 嵌套列表(多级目录/知识结构)
\begin{enumerate}[label=\arabic*., leftmargin=2em]
  \item 第一级项目
    \begin{enumerate}[label=\alph*), leftmargin=1.8em]
      \item 第二级子项目
      \item 第二级子项目
    \end{enumerate}
  \item 第一级项目
\end{enumerate}
```

---

## 9. 出版级页眉页脚与边缘导读艺术

### 9.1 `fancyhdr` : 动态双线页眉的完整实现

教科书的页眉设计标准: 偶数页(左手页)显示章标题, 奇数页(右手页)显示节标题. 页眉与正文之间用双线分隔(上粗下细). 此设计源于让读者在快速翻页时能即时定位当前位置.

```latex
\usepackage{fancyhdr}

% 定义主体页面样式
\fancypagestyle{mainmatter}{%
  % 清除所有默认设置
  \fancyhf{}
  % 偶数页(左手页)页眉 : 章标题居左
  \fancyhead[LE]{%
    \zihao{-5}\sffamily\color{TextbookGray}%
    \leftmark            % \leftmark 自动抓取当前章标题
  }
  % 偶数页页码 : 外侧(左侧)
  \fancyhead[RE]{%
    \zihao{-5}\sffamily\color{TextbookGray}%
    \thepage
  }
  % 奇数页(右手页)页眉 : 节标题居右
  \fancyhead[RO]{%
    \zihao{-5}\sffamily\color{TextbookGray}%
    \rightmark           % \rightmark 自动抓取当前节标题
  }
  % 奇数页页码 : 外侧(右侧)
  \fancyhead[LO]{%
    \zihao{-5}\sffamily\color{TextbookGray}%
    \thepage
  }
  % 页眉分割线 : 上方 1.5pt 粗线 + 下方 0.5pt 细线(双线效果)
  \renewcommand{\headrulewidth}{1.5pt}
  % 自定义 headrule 颜色
  \renewcommand{\headrule}{%
    {\color{TextbookBlue}\hrule width\headwidth height\headrulewidth}%
    \vspace{1.5pt}%
    {\color{TextbookGray}\hrule width\headwidth height 0.5pt}%
  }
  % 无页脚线
  \renewcommand{\footrulewidth}{0pt}
}

% 定义章首页样式(章首页通常无页眉)
\fancypagestyle{plain}{%
  \fancyhf{}
  \fancyfoot[C]{\zihao{-5}\sffamily\color{TextbookGray}\thepage}
  \renewcommand{\headrulewidth}{0pt}
  \renewcommand{\footrulewidth}{0pt}
}

% 自定义 \leftmark 和 \rightmark 的内容
% 默认 \leftmark = "第X章 章标题", \rightmark = "X.Y 节标题"
% 以下代码去除自动生成的大写转换并精简格式
\renewcommand{\chaptermark}[1]{%
  \markboth{\thechapter\quad #1}{}%
}
\renewcommand{\sectionmark}[1]{%
  \markright{\thesection\quad #1}%
}
```

---

### 9.2 页码设计 : 罗马数字与阿拉伯数字的体系切分

教科书的页码体系通常分为两段: 前言/目录部分使用罗马数字(i, ii, iii...); 正文部分重新从 1 开始计数, 使用阿拉伯数字.

```latex
% ——— 前言部分(\frontmatter)———
\frontmatter             % ctex/book 类命令, 自动切换为罗马数字页码
\pagestyle{plain}        % 前言通常使用简洁样式
\tableofcontents
\include{preface}

% ——— 正文部分(\mainmatter)———
\mainmatter              % 自动重置页码为 1, 切换为阿拉伯数字
\pagestyle{mainmatter}   % 应用双线页眉样式

% 若不使用 \frontmatter/\mainmatter(如非 book 类文档)
% 手动切换方法 : 
\setcounter{page}{1}              % 重置页码计数器
\pagenumbering{roman}             % 切换为罗马数字
% ... 前言内容 ...
\setcounter{page}{1}              % 再次重置为 1
\pagenumbering{arabic}            % 切换为阿拉伯数字
```

---

### 9.3 边注(Marginpar)控制 : 教科书导读辅助系统

边注是教科书版式设计中最能体现"读者服务意识"的元素之一. 它将词汇解释、思考题、小贴士放置在版心外侧的页边空白中, 允许读者在阅读正文的同时获取辅助信息, 而不打断正文的阅读节奏.

```latex
\usepackage{marginnote}
% marginnote 宏包相比原生 \marginpar 的优势 : 
% 1. 支持在浮动体内使用
% 2. 可以精确控制边注的垂直位置偏移
% 3. 不会因 TeX 的分页算法导致边注位置"漂移"

% 配置边注样式
\renewcommand*{\marginfont}{\zihao{-5}\color{TextbookGray}\rmfamily}

% 基本使用 : \marginnote{内容}[垂直偏移]
正文中的关键概念\marginnote{%
  \textbf{关键概念 : }\\
  此处对正文中首次出现的专业术语进行简明定义.
}出现在正文行内.

% 带垂直偏移的边注(向上偏移 12pt, 使边注与正文关键词对齐)
某个需要注释的名词\marginnote{%
  \textbf{注 : }此名词由德国学者 Weber 于 1920 年提出.
}[-12pt], 在此继续正文叙述.

% 配置版面的边注区域宽度(需在导言区的 geometry 设置中预留)
\usepackage{geometry}
\geometry{
  paper      = b5paper,
  inner      = 25mm,          % 内侧(装订侧)页边距
  outer      = 35mm,          % 外侧页边距(比内侧宽, 为边注留空间)
  top        = 25mm,
  bottom     = 25mm,
  marginpar  = 22mm,          % 边注区域宽度
  marginparsep = 4mm          % 边注区域与版心之间的间距
}
```

---

### 9.4 脚注(Footnote)微调 : 分割线与悬挂缩进

```latex
% ① 自定义脚注分割线的长度与粗细
% 原生 \footnoterule 绘制一条 0.4pt × 0.4\columnwidth 的横线
% 以下代码将其改为 1pt 粗、占版心 30% 宽的横线
\renewcommand{\footnoterule}{%
  \kern -3pt                    % 向上移动 3pt(补偿线的高度)
  {\color{TextbookGray}%
   \hrule width 0.3\columnwidth height 0.8pt}%
  \kern 2pt                     % 向下移动 2pt(在线下留出间距)
}

% ② 精确控制脚注字号与行距
\usepackage{footmisc}
\renewcommand{\footnotesize}{\fontsize{7.5pt}{11pt}\selectfont}
% 脚注字号 7.5pt(六号), 行距 11pt(约 1.47 倍)

% ③ 脚注编号与文字之间的悬挂缩进
% 确保第二行文字与第一行文字对齐(而非与编号对齐)
\setlength{\footnotemargin}{1.5em}   % 编号 + 间距总宽度

% ④ 脚注整体与正文之间的间距
\setlength{\skip\footins}{10pt plus 4pt minus 2pt}
```

---

## 10. 教科书级全特效完整模板(开箱即用)

### `main.tex`——含双章节 Mock 正文的完整可编译模板

以下提供一份完整的、没有任何省略号的 XeLaTeX 可编译文档. 包含完整导言区和两章 Mock 正文, 可直接用 `xelatex main.tex` 编译(需要两次编译以生成交叉引用).

```latex
% !TEX program = xelatex
% !TEX encoding = UTF-8 Unicode
% 文件名 : main.tex
% 编译方式 : xelatex → xelatex(两次), 或使用 latexmk -xelatex main.tex
% ================================================================

\documentclass[
  b5paper,         % B5 开本(国内高教教材主流开本)
  twoside,         % 双面打印(激活奇偶页差异排版)
  openright,       % 章节从右手页(奇数页)开始
  zihao = -4,      % 全局正文字号 : 小四(12pt)
  linespread = 1.4 % 全局行距 : 1.4 倍
]{ctexbook}

% ================================================================
% 一、页面几何布局
% ================================================================
\usepackage{geometry}
\geometry{
  b5paper,
  inner      = 25mm,     % 内侧(装订侧)页边距
  outer      = 32mm,     % 外侧页边距(为边注预留空间)
  top        = 25mm,
  bottom     = 28mm,
  marginpar  = 20mm,     % 边注区域宽度
  marginparsep = 4mm,    % 边注区域与版心之间的间距
  headheight = 15pt,     % 页眉高度(必须足够容纳 fancyhdr 内容)
  headsep    = 8mm       % 页眉底部到版心顶部的间距
}

% ================================================================
% 二、字体系统(fontspec + xeCJK)
% ================================================================
\usepackage{fontspec}
\usepackage{xeCJK}

% 禁用 xeCJK 全局假相
\xeCJKsetup{AutoFakeBold=false, AutoFakeSlant=false}

% 西文主字体(TeX Gyre Termes, 系统需安装或本地 fonts/ 目录存放)
% 若本机未安装 TeX Gyre, 可改为 \setmainfont{Times New Roman}
\setmainfont{TeX Gyre Termes}[
  Scale = 1.05
]

% 西文无衬线字体
\setsansfont{TeX Gyre Heros}[
  Scale = 0.95
]

% 中文主字体(以思源宋体为例, 若未安装请修改字体名称)
% 国内用户可改为 : 方正书宋、华文宋体、宋体 等已安装字体
\setCJKmainfont{Source Han Serif SC}[
  UprightFont    = * Light,
  BoldFont       = * Bold,
  ItalicFont     = * Medium,
  BoldItalicFont = * Heavy,
  AutoFakeSlant  = false,
  AutoFakeBold   = false
]

% 中文无衬线字体
\setCJKsansfont{Source Han Sans SC}[
  UprightFont    = * Regular,
  BoldFont       = * Bold,
  AutoFakeSlant  = false,
  AutoFakeBold   = false
]

% 中文等宽字体(用于仿宋体场景)
\newCJKfontfamily\zhfs{FZFangSong-Z02}[AutoFakeBold=false]

% ================================================================
% 三、色彩系统
% ================================================================
\usepackage[dvipsnames, svgnames]{xcolor}

\definecolor{TextbookBlue}   {RGB}{0,   58, 120}
\definecolor{TextbookGray}   {RGB}{88,  88,  96}
\definecolor{TextbookInk}    {RGB}{28,  28,  35}
\definecolor{TextbookRed}    {RGB}{168, 32,  42}
\definecolor{TextbookBg}     {RGB}{245, 245, 248}
\definecolor{TextbookBlueBg} {RGB}{237, 243, 252}

% 将全局正文颜色设为深炭黑(非纯黑)
\color{TextbookInk}

% ================================================================
% 四、标题样式(titlesec)
% ================================================================
\usepackage{titlesec}

% 章标题 : display 形状, 带顶部装饰线, 一号无衬线粗体深蓝色
\titleformat{\chapter}
  [display]
  {\sffamily\bfseries\color{TextbookBlue}}
  {\zihao{-2}\color{TextbookGray}第 \thechapter{} 章}
  {0pt}
  {\zihao{1}\titlerule[2.5pt]\vspace{6pt}}
  [\vspace{4pt}\titlerule[0.8pt]]

% 章标题留白 : 上方 50pt 大留白, 下方 30pt
\titlespacing{\chapter}{0pt}{50pt}{30pt}

% 节标题 : hang 形状, 左侧色条, 小二无衬线粗体深蓝色
\titleformat{\section}
  [hang]
  {\zihao{-2}\sffamily\bfseries\color{TextbookBlue}}
  {\thesection}
  {0.8em}
  {}

\titlespacing{\section}{0pt}{24pt plus 4pt minus 2pt}{12pt plus 2pt minus 1pt}

% 小节标题 : hang 形状, 四号无衬线粗体石墨灰
\titleformat{\subsection}
  [hang]
  {\zihao{4}\sffamily\bfseries\color{TextbookGray}}
  {\thesubsection}
  {0.8em}
  {}

\titlespacing{\subsection}{0pt}{18pt plus 3pt minus 1.5pt}{8pt plus 1pt minus 0.5pt}

% ================================================================
% 五、页眉页脚(fancyhdr)
% ================================================================
\usepackage{fancyhdr}

\fancypagestyle{mainmatter}{
  \fancyhf{}
  \fancyhead[LE]{\zihao{-5}\sffamily\color{TextbookGray}\leftmark}
  \fancyhead[RE]{\zihao{-5}\sffamily\color{TextbookGray}\thepage}
  \fancyhead[RO]{\zihao{-5}\sffamily\color{TextbookGray}\rightmark}
  \fancyhead[LO]{\zihao{-5}\sffamily\color{TextbookGray}\thepage}
  \renewcommand{\headrule}{%
    {\color{TextbookBlue}\hrule width\headwidth height 1.5pt}
    \vspace{1.5pt}
    {\color{TextbookGray}\hrule width\headwidth height 0.4pt}
  }
  \renewcommand{\headrulewidth}{1.5pt}
  \renewcommand{\footrulewidth}{0pt}
}

\fancypagestyle{plain}{
  \fancyhf{}
  \fancyfoot[C]{\zihao{-5}\sffamily\color{TextbookGray}\thepage}
  \renewcommand{\headrulewidth}{0pt}
  \renewcommand{\footrulewidth}{0pt}
}

% 自定义 \leftmark 和 \rightmark
\renewcommand{\chaptermark}[1]{\markboth{\thechapter\quad #1}{}}
\renewcommand{\sectionmark}[1]{\markright{\thesection\quad #1}}

% ================================================================
% 六、段落控制
% ================================================================
% 首行缩进 2em(ctexbook 默认已设置, 此处显式确认)
\setlength{\parindent}{2em}
% 段落间距 : 0.8ex, 给正文以"呼吸感"
\setlength{\parskip}{0.8ex plus 0.3ex minus 0.2ex}

% 孤字/孤行控制(最高惩罚)
\widowpenalty  = 10000
\clubpenalty   = 10000
\predisplaypenalty = 10000

% ================================================================
% 七、微版式调整(microtype)
% ================================================================
\usepackage[
  expansion  = true,
  protrusion = true,
  tracking   = true,
  kerning    = true,
  activate   = {basic, protrusion, expansion},
  verbose    = false
]{microtype}

% ================================================================
% 八、装饰线(ulem)
% ================================================================
% [normalem] : 防止 ulem 将全书 \emph 替换为下划线(关键保护参数)
\usepackage[normalem]{ulem}
\usepackage{xeCJKfnteph}

% ================================================================
% 九、上下标(realscripts)
% ================================================================
\usepackage{realscripts}

% ================================================================
% 十、文本提示框(tcolorbox)
% ================================================================
\usepackage{tcolorbox}
\tcbuselibrary{skins, breakable}

% 章首引言框
\newtcolorbox{chapterquote}{
  enhanced, sharp corners,
  boxrule = 0pt, frame code = {},
  borderline west = {3pt}{0pt}{TextbookBlue},
  left = 12pt, right = 12pt, top = 8pt, bottom = 8pt,
  colback = TextbookBg,
  breakable
}

% 知识链接框
\newtcolorbox{knowledgelink}{
  enhanced, sharp corners,
  borderline north = {0.5pt}{0pt}{TextbookGray},
  borderline south = {0.5pt}{0pt}{TextbookGray},
  boxrule = 0pt, frame code = {},
  colback = white,
  left = 6pt, right = 6pt, top = 6pt, bottom = 6pt
}

% 警告注意框
\newtcolorbox{warningbox}{
  enhanced, sharp corners,
  boxrule = 0pt, frame code = {},
  borderline west  = {3pt}{0pt}{TextbookRed},
  borderline north = {0.8pt}{0pt}{TextbookRed},
  colback = white,
  left = 12pt, right = 6pt, top = 6pt, bottom = 6pt
}

% ================================================================
% 十一、紧凑型列表(enumitem)
% ================================================================
\usepackage{enumitem}

\setlist[itemize]{
  topsep   = 4pt, parsep  = 0pt,
  itemsep  = 2pt, leftmargin = 1.8em, labelsep = 0.5em
}
\setlist[enumerate]{
  topsep   = 4pt, parsep  = 0pt,
  itemsep  = 2pt, leftmargin = 2em,   labelsep = 0.5em
}

% ================================================================
% 十二、边注(marginnote)
% ================================================================
\usepackage{marginnote}
\renewcommand*{\marginfont}{\zihao{-5}\color{TextbookGray}\rmfamily}

% ================================================================
% 十三、脚注微调
% ================================================================
\renewcommand{\footnoterule}{%
  \kern -3pt
  {\color{TextbookGray}\hrule width 0.3\columnwidth height 0.8pt}
  \kern 2pt
}
\setlength{\footnotemargin}{1.5em}
\setlength{\skip\footins}{10pt plus 4pt minus 2pt}

% ================================================================
% 正文开始
% ================================================================
\begin{document}

% ——— 前言部分(罗马数字页码)———
\frontmatter
\pagestyle{plain}

\begin{titlepage}
  \centering
  \vspace*{60pt}
  {\zihao{-0}\sffamily\bfseries\color{TextbookBlue}
   算法设计与分析\\[8pt]
   \zihao{2}\color{TextbookGray}第三版}\\[30pt]
  {\zihao{-2}\sffamily\color{TextbookGray} 张三 李四 王五 编著}\\[20pt]
  {\zihao{4}\rmfamily\color{TextbookGray}
   \textsc{Peking University Press}}\\[10pt]
  {\zihao{4}\rmfamily\color{TextbookGray} 2025 年 1 月}
  \vfill
\end{titlepage}

\tableofcontents

% ——— 正文部分(阿拉伯数字页码)———
\mainmatter
\pagestyle{mainmatter}

% ================================================================
% 第一章 Mock 正文
% ================================================================
\chapter{算法复杂度理论基础}

% 章首引言
\begin{chapterquote}
  \itshape\zihao{-4}%
  "计算机科学中的一个核心问题, 是如何区分哪些问题可以被高效解决, 哪些本质上是困难的."
  \\[4pt]
  {\upshape\color{TextbookGray}\small ——司提芬·库克(Stephen Cook), 1971}
\end{chapterquote}

\vspace{12pt}

\section{算法与计算模型}

算法\marginnote{\textbf{算法}(Algorithm) : 对问题求解过程的精确数学描述, 具有有穷性、确定性、可行性、输入与输出五大要素.}
是指在有限步骤内解决某一类问题的明确程序. 对算法性能的分析须建立在严格的计算模型之上. 本节介绍图灵机(Turing Machine)模型与随机存取机(RAM)模型, 并阐明两者在渐近复杂度分析中的等价性\textsuperscript{①}.

\begin{knowledgelink}
  \textbf{知识链接 : }本节内容与第二章 2.3 节的递归树展开方法密切相关, 建议读者在学习主定理之前先完成本节的所有例题.
\end{knowledgelink}

\subsection{图灵机计算模型}

图灵机由以下四元组正式定义 : $M = (Q, \Sigma, \delta, q_0)$, 其中 $Q$ 为有穷状态集, $\Sigma$ 为带字母表, $\delta: Q \times \Sigma \to Q \times \Sigma \times \{L, R\}$ 为转移函数, $q_0 \in Q$ 为初始状态. 此定义的详细展开见附录 A.

图灵机的计算时间复杂度定义为 : 对于输入长度为 $n$ 的任意输入, 机器到达接受/拒绝状态所需的最大步骤数 $T(n)$. 当 $T(n) = O(n^k)$($k$ 为常数)时, 称该问题为\emph{多项式时间可解}的问题, 记为 $\mathbf{P}$ 类.

\subsection{渐近符号体系}

渐近分析使用以下三种核心符号描述算法的极限行为 : 

\begin{enumerate}[label=\arabic*., leftmargin=2em]
  \item $O$(大 O 符号) : 描述上界. $f(n) = O(g(n))$ 当且仅当存在常数 $c > 0$ 与 $n_0$, 使得当 $n \geq n_0$ 时有 $f(n) \leq c \cdot g(n)$.
  \item $\Omega$(大 Omega 符号) : 描述下界. $f(n) = \Omega(g(n))$ 当且仅当存在常数 $c > 0$ 与 $n_0$, 使得当 $n \geq n_0$ 时有 $f(n) \geq c \cdot g(n)$.
  \item $\Theta$(大 Theta 符号) : 描述紧界. $f(n) = \Theta(g(n))$ 当且仅当 $f(n) = O(g(n))$ 且 $f(n) = \Omega(g(n))$.
\end{enumerate}

\begin{warningbox}
  {\sffamily\bfseries\color{TextbookRed}\zihao{-5}⚠ 常见错误}\\[4pt]
  \zihao{-4}许多初学者将"$O(n^2)$ 算法一定比 $O(n \log n)$ 算法慢"视为普遍真理, 这是\uline{错误的}. 渐近符号仅描述 $n \to \infty$ 时的行为趋势, 对于有界输入规模, 常数因子的影响可能远大于阶数差异.
\end{warningbox}

\section{时间复杂度分析方法}

\subsection{迭代展开法}

迭代展开法(Iteration Method)通过\emph{反复展开递推关系式}, 将递推化为求和式, 再利用级数公式得到封闭解\textsuperscript{[1]}. 步骤如下 : 

\begin{enumerate}[label=(\chinese*), leftmargin=3em]
  \item 写出递推关系 $T(n)$, 将右侧的 $T(\cdot)$ 用同一递推式再次展开；
  \item 重复展开 $k$ 次, 找到规律, 写出含 $k$ 的通项式；
  \item 令基础情况($T(1)$ 或 $T(0)$)生效, 确定 $k$ 的值, 化简得到封闭式.
\end{enumerate}

例 1.1 \quad 分析 $T(n) = 2T(n/2) + n$ 的时间复杂度($T(1) = 1$).

\noindent\textit{解 : }展开三步——

\begin{itemize}[topsep=2pt, itemsep=1pt, leftmargin=2em]
  \item $T(n) = 2T(n/2) + n$
  \item $\phantom{T(n)} = 2[2T(n/4) + n/2] + n = 4T(n/4) + 2n$
  \item $\phantom{T(n)} = 4[2T(n/8) + n/4] + 2n = 8T(n/8) + 3n$
  \item 通项 : $T(n) = 2^k T(n/2^k) + kn$；令 $2^k = n$, 则 $k = \log_2 n$；
  \item $T(n) = n \cdot T(1) + n\log_2 n = n + n\log_2 n = \Theta(n \log n)$.
\end{itemize}

脚注文字示例 : {\footnotesize 此结论亦可由主定理(Master Theorem)的第二种情况直接得出, 见定理 2.3.}
\footnote{主定理(Master Theorem)的完整陈述与证明见附录 B, 第 285 页. 本教材所有定理的证明均保留原始推导过程, 不使用省略步骤.}

% ================================================================
% 第二章 Mock 正文
% ================================================================
\chapter{分治策略与递归结构}

\begin{chapterquote}
  \itshape\zihao{-4}%
  "每一个复杂的问题都有一个简单、优雅但错误的解法."
  \\[4pt]
  {\upshape\color{TextbookGray}\small ——亨利·路易斯·门肯(H. L. Mencken)}
\end{chapterquote}

\vspace{12pt}

\section{分治范式}

分治(Divide and Conquer)策略将一个规模为 $n$ 的问题分解为 $a$ 个规模为 $n/b$ 的\emph{子问题}, 递归求解各子问题, 再将子问题的解合并为原问题的解\marginnote{\textbf{分治三步骤 : }\\分解(Divide)\\解决(Conquer)\\合并(Combine)}.

该范式产生如下标准递推关系 : 
\[
  T(n) = a \cdot T\!\left(\frac{n}{b}\right) + f(n), \quad a \geq 1,\; b > 1
\]
其中 $f(n)$ 为分解与合并阶段的额外开销.

\subsection{归并排序的完整分析}

归并排序(Merge Sort)是分治策略最经典的应用之一. 算法将 $n$ 个元素的数组均分为两半, 分别\emph{递归排序}, 再\emph{线性时间合并}.

\begin{knowledgelink}
  \textbf{知识链接 : }归并排序的稳定性分析(即相等元素的相对顺序不变)是算法竞赛中的高频考点, 详见第五章 5.2 节"排序的稳定性理论".
\end{knowledgelink}

其递推关系为 $T(n) = 2T(n/2) + \Theta(n)$, 由第一章例 1.1 的分析结果, $T(n) = \Theta(n \log n)$.

归并排序的下界同样是 $\Omega(n \log n)$, 这意味着在基于比较的排序模型下, 归并排序是渐近\emph{最优}的\textsuperscript{②}. 具体证明依赖决策树(Decision Tree)模型, 见定理 2.1.

\subsection{主定理(Master Theorem)}

主定理给出分治递推式 $T(n) = aT(n/b) + f(n)$ 的渐近解, 分三种情况讨论 : 

\begin{enumerate}[label=\textbf{情况 \arabic* : }, leftmargin=5em, itemsep=6pt]
  \item 若 $f(n) = O(n^{\log_b a - \varepsilon})$($\varepsilon > 0$), 则 $T(n) = \Theta(n^{\log_b a})$.\\
        直觉 : 递归树的叶节点层主导总开销.
  \item 若 $f(n) = \Theta(n^{\log_b a})$, 则 $T(n) = \Theta(n^{\log_b a} \log n)$.\\
        直觉 : 每层开销相同, 总层数为 $\log_b n$, 乘积得 $\Theta$ 界.
  \item 若 $f(n) = \Omega(n^{\log_b a + \varepsilon})$($\varepsilon > 0$)且满足正规条件, 则 $T(n) = \Theta(f(n))$.\\
        直觉 : 根节点(合并阶段)的开销主导总开销.
\end{enumerate}

\begin{warningbox}
  {\sffamily\bfseries\color{TextbookRed}\zihao{-5}⚠ 主定理的适用限制}\\[4pt]
  \zihao{-4}主定理\uwave{不能}处理 $f(n) = n \log n$ 且 $n^{\log_b a} = n$ 的情况(即情况 2 和情况 3 之间的"间隙"). 此类递推式须退回迭代展开法或 Akra-Bazzi 方法求解.
\end{warningbox}

\section{快速排序的期望分析}

快速排序(Quicksort)采用随机化策略选取主元(Pivot), 其\emph{期望}时间复杂度为 $\Theta(n \log n)$, \uline{最坏情况}时间复杂度为 $O(n^2)$.

期望分析的核心工具是\emph{指示器随机变量}(Indicator Random Variable)$X_{ij}$, 定义为元素 $i$ 与元素 $j$ 在整个排序过程中\emph{被比较}的事件的指示器. 可以证明 : 

\begin{itemize}[leftmargin=2em]
  \item $\Pr[X_{ij} = 1] = \dfrac{2}{j - i + 1}$(对于排名第 $i$ 和第 $j$ 的两个元素, $i < j$)
  \item 总比较次数的期望 : $E\!\left[\sum_{i<j} X_{ij}\right] = \sum_{i=1}^{n}\sum_{j=i+1}^{n} \dfrac{2}{j-i+1} = O(n \log n)$
\end{itemize}

本章\sout{曾采用 Lomuto 划分方案}(此方案在第 5 版中已替换), 现统一采用 Hoare 划分方案, 其常数因子约为 Lomuto 方案的 $2/3$.

本章小结文字后接脚注\footnote{关于随机化快速排序的完整期望分析, 可参阅 T. H. Cormen 等人的经典著作《算法导论》第四版第 7 章, 或本教材附录 C 的详细推导过程.}, 演示脚注的正确排版格式. 上标脚注编号采用 OpenType 原生 \texttt{sups} 字形, 笔画粗细与正文协调.

\end{document}
```

---

## 附录一 常用宏包速查清单

以下是本文档涉及的所有宏包及其核心用途的完整清单, 按功能分组整理:

**字体与编码类**

- `fontspec` : XeLaTeX/LuaLaTeX 字体加载系统, 支持 OpenType 特性.
- `xeCJK` : XeLaTeX 环境下的中文排版核心宏包.
- `realscripts` : 调用 OpenType 原生上下标字形.

**页面布局类**

- `geometry` : 精确控制版心、页边距、边注区域.
- `titlesec` : 完全自定义所有层级标题的样式与间距.

**色彩类**

- `xcolor` : 扩展颜色模型, 支持 RGB、HEX 颜色定义与混合.

**文本装饰类**

- `ulem`(参数 `[normalem]`) : 可自动换行的下划线、波浪线、删除线.
- `xeCJKfnteph` : 中文文本的字下装饰线(着重号、字下加点).
- `microtype` : 字符伸缩与标点凸排(微版式调整).

**段落控制类**

- `setspace` : 全局行距精确控制.
- `indentfirst` : 确保每章第一段也有首行缩进.

**列表类**

- `enumitem` : 列表间距控制、序号样式定制.

**文本框类**

- `tcolorbox`(库 `skins, breakable`) : 高度可定制的文本框框体.

**页眉页脚类**

- `fancyhdr` : 完全自定义奇偶页页眉页脚.

**边注类**

- `marginnote` : 位置稳定的边注命令, 避免 `\marginpar` 的漂移问题.

---

## 附录二 XeLaTeX 编译工作流建议

**推荐使用 `latexmk` 自动化编译**, 它能自动检测是否需要多次编译(处理交叉引用、目录、页眉页脚的 `\leftmark`/`\rightmark`):

```bash
# 完整编译(自动处理所有依赖)
latexmk -xelatex -interaction=nonstopmode main.tex

# 清理辅助文件(保留 PDF)
latexmk -c

# 持续监听文件变化, 实时编译(写作模式)
latexmk -xelatex -pvc main.tex
```

**字体缺失排查流程**:

```bash
# 列出系统中所有已安装字体(过滤思源字体)
fc-list :lang=zh | grep -i "source"

# 查看字体详细信息(验证 Bold、Light 等字重是否存在)
fc-query /path/to/FontFile.otf
```

**Overleaf 平台适配说明**:

在 Overleaf 上使用本模板时, 由于无法通过 `Path` 参数加载本地字体, 需将所有 `Path` 和 `Extension` 参数替换为 Overleaf 预装的字体名称(如 `Fandol Song`、`AR PL UMing CN` 等), 或在项目根目录上传字体文件并使用相对路径加载.

---

*本文档覆盖 XeLaTeX 教科书排版的全套技术链路, 从 NFSS 字体模型到微版式调整, 从页眉页脚动态抓取到边注系统, 所有配置均提供可直接复制的完整代码. 排版质量的最终呈现取决于字体文件的选择——请尽量使用由专业字体设计师发布的高质量 OpenType 字体(如思源系列、TeX Gyre 系列), 而非系统捆绑的低质量字体.*
