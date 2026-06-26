# LaTeX 表格排版全景实战与避坑指南

> 本文面向需要在学术期刊 (IEEE, ACM, Elsevier, Springer) 投稿的作者, 旨在从底层逻辑彻底剖析 LaTeX 表格排版的每一个技术细节. 文档正文不含任何表格排版, 所有参数对比均以多级列表与代码块呈现.

---

## 1. 表格的双层生命周期: `table` 与 `tabular` 的本质区别

### 1.1 浮动体包裹层: `table` 环境

`table` 环境的本质是一个**浮动体 (float)**, 它自身不绘制任何内容, 只负责告诉 LaTeX 调度引擎: "请帮我找一个合适的位置来放置这个对象."

- **放置参数 `[htbp]` 的语义解析:**
  - `h` (here): 尝试放在当前代码所在位置
  - `t` (top): 尝试放在当前页或下一页的顶部
  - `b` (bottom): 尝试放在当前页或下一页的底部
  - `p` (page): 单独占一页浮动体页
  - LaTeX 会按照顺序依次尝试, 全部失败则推迟到后续页面
- **`[H]` 强制定位 (需引入 `float` 宏包):**
  - 完全禁止浮动, 强制将表格钉死在代码当前位置
  - 副作用: 可能造成页面底部出现大块空白, 慎用于生产文档

### 1.2 实际排版对齐层: `tabular` 环境

`tabular` 才是真正绘制表格线条、填充单元格数据的核心环境. 它是一个**盒子 (box)**, 可以独立存在, 也可以嵌套在 `table` 浮动体内.

- **两者正确的嵌套姿势:**
  - `table` 在外层负责浮动调度与标题 (`\caption`)
  - `tabular` 在内层负责实际的格线绘制与数据填充
  - `\centering` 写在 `tabular` 之前, 确保表格在页面水平居中

```latex
% 正确的双层嵌套结构
\begin{table}[htbp]
  \caption{这是表格标题}        % 学术规范: 标题必须在上方
  \label{tab:example}           % label 必须紧随 caption
  \centering
  \begin{tabular}{l c r}
    % 表格数据
  \end{tabular}
\end{table}
```

### 1.3 导言区必备宏包清单

```latex
% 粘贴到 \documentclass{} 之后, \begin{document} 之前
\usepackage{booktabs}       % 学术三线表核心: \toprule \midrule \bottomrule
\usepackage{multirow}       % 跨行合并: \multirow
\usepackage{array}          % 列格式增强: >{\cmd} 前置命令
\usepackage{siunitx}        % 数据小数点对齐: S 列格式
\usepackage{longtable}      % 跨页超长表格
\usepackage{threeparttable} % 表格专用脚注
\usepackage{makecell}       % 单元格内强制换行: \makecell
\usepackage{graphicx}       % 表格等比例缩放: \resizebox
\usepackage{float}          % 强制定位 [H] 参数
```

---

## 2. 列格式控制符微观解密: 定宽与对齐

### 2.1 基础对齐三剑客

`tabular` 环境的必填参数 `{列格式}` 控制每一列的对齐方式. **每个符号代表一整列**, 符号之间不加任何分隔符.

- **`l`**: 左对齐 (left), 文本顶格靠左
- **`c`**: 居中对齐 (center), 文本水平居中
- **`r`**: 右对齐 (right), 文本顶格靠右
- **语法铁律:**
  - 单元格之间用 `&` 分隔 (n 列需要 n-1 个 `&`)
  - 每行末尾用 `\\` 换行 (最后一行的 `\\` 可省略)

```latex
\begin{tabular}{l c r}
  左对齐 & 居中对齐 & 右对齐 \\
  Apple  & Banana   & Cherry \\
\end{tabular}
```

### 2.2 竖线 `|` 的视觉陷阱

在列格式中加入竖线 (如 `{|c|c|c|}`) 会让表格看起来像 Excel 电子表格, 在现代学术排版中被视为**极度低俗的美学错误**.

- **学术期刊的黄金标准:**
  - 绝对零容忍纵向竖线
  - 横向线条也要极度克制 (只保留三条: 顶线、头线分割、底线)
  - 所有视觉层次靠留白与 `\midrule` 传达

### 2.3 定宽自动换行: `p{width}`

当单元格文字过长时, `l/c/r` 不会自动换行, 导致表格宽度超出页边距发生**溢出灾难**. 解决方案是使用 `p{宽度}`.

- **`p{width}` 的行为:**
  - 固定列宽为 `width`
  - 超出宽度的文字自动折行
  - 默认对齐方式为**左对齐** (这是 `p` 的先天局限)

```latex
\begin{tabular}{l p{5cm} r}
  编号 & 说明文字 (超长文本将在 5cm 处自动换行) & 状态 \\
\end{tabular}
```

### 2.4 高级对齐扩展: `array` 宏包的 `>{}` 前置命令

`p{}` 只能左对齐的痛点可以用 `array` 宏包的 `>{\command}` 语法解决. **`>{}` 中的命令会在每个单元格内容之前自动执行.**

- **实现定宽居中对齐:**
  - `>{\centering\arraybackslash}p{3cm}`: 定宽 3cm, 水平居中
  - `\arraybackslash` 必须写, 用于恢复 `\\` 换行符在 `p{}` 列中被覆盖的功能
- **实现定宽右对齐:**
  - `>{\raggedleft\arraybackslash}p{3cm}`: 定宽 3cm, 右对齐
- **实现定宽左对齐 (等同于 `p{}` 默认):**
  - `>{\raggedright\arraybackslash}p{3cm}`: 定宽 3cm, 左对齐

```latex
% 需要导言区已引入 array 宏包
\begin{tabular}{
  >{\centering\arraybackslash}p{3cm}   % 定宽居中列
  >{\raggedleft\arraybackslash}p{2cm}  % 定宽右对齐列
}
  居中内容 & 右对齐内容 \\
\end{tabular}
```

---

## 3. 学术界黄金标准: 完美三线表

### 3.1 审美哲学: 为什么要用三线表

三线表 (Three-line Table) 的核心思想是**线条极度克制**, 只用三条水平线来传达全部层次信息, 完全去除所有竖线与多余横线. 这符合学术排版"内容优先、格式隐形"的最高美学原则.

### 3.2 三大核心线条命令

`booktabs` 宏包提供三个核心命令, 必须按固定语义使用:

- **`\toprule`**: 表格最顶端的粗线, 视觉上封闭表格顶部
- **`\midrule`**: 表头与数据区之间的细线, 起分割语义作用
- **`\bottomrule`**: 表格最底端的粗线, 视觉上封闭表格底部
- **绝对禁止使用 `\hline`**: `\hline` 是原始命令, 不会在线条上下添加额外空白, 与 `booktabs` 的精心调整冲突

```latex
\begin{tabular}{l c r}
  \toprule
  列标题 A & 列标题 B & 列标题 C \\
  \midrule
  数据 1  & 数据 2   & 数据 3   \\
  数据 4  & 数据 5   & 数据 6   \\
  \bottomrule
\end{tabular}
```

### 3.3 局部装饰线: `\cmidrule`

当表头有多级子分组时, 需要在特定列范围内绘制局部横线. `\cmidrule` 是专为此场景设计的命令.

- **完整语法:** `\cmidrule(修剪参数){起始列-结束列}`
- **修剪参数 `l{0.5em}r{0.5em}` 的作用:**
  - `l{0.5em}`: 从左端截去 0.5em 的线条长度, 避免与相邻 `\cmidrule` 视觉粘连
  - `r{0.5em}`: 从右端截去 0.5em 的线条长度, 同理
  - `{2-4}`: 该局部线覆盖第 2 到第 4 列

```latex
\begin{tabular}{l c c c}
  \toprule
  % 第一行表头: 一个主标题跨第2-4列
  名称 & \multicolumn{3}{c}{性能指标} \\
  % 在第2-4列下方画局部分割线, 两端各缩进0.5em
  \cmidrule(l{0.5em}r{0.5em}){2-4}
  % 第二行表头: 三个子标题分别对应第2/3/4列
       & 精度  & 召回率 & F1 \\
  \midrule
  模型 A & 0.91 & 0.88   & 0.89 \\
  \bottomrule
\end{tabular}
```

---

## 4. 复杂单元格合并: 跨列、跨行与交织地狱

### 4.1 跨列合并: `\multicolumn`

- **完整语法:** `\multicolumn{合并列数}{对齐格式}{单元格内容}`
- **关键机制:**
  - 合并后的对齐格式 (第二个参数) **完全覆盖** `tabular` 全局定义的列格式
  - 合并后只占用一个 `&` 计数位, 其后续被合并的列不再需要 `&` 占位
  - 常见用途: 创建贯穿多列的大表头

```latex
\begin{tabular}{l c c c}
  \toprule
  % \multicolumn{3}{c}{} 独自占用第2/3/4列, 不再需要额外的 &&
  类别 & \multicolumn{3}{c}{子项目得分} \\
  \cmidrule(lr){2-4}
  & 子项 1 & 子项 2 & 子项 3 \\
  \midrule
  A & 10 & 20 & 30 \\
  \bottomrule
\end{tabular}
```

### 4.2 跨行合并: `\multirow`

- **需要在导言区引入 `multirow` 宏包**
- **完整语法:** `\multirow{合并行数}{宽度}{单元格内容}`
- **宽度参数使用 `*` 的神级技巧:**
  - `*` 表示让 LaTeX 自动根据内容计算所需宽度, 无需手动指定
  - 手动指定宽度 (如 `{2cm}`) 几乎没有必要, `*` 覆盖 99% 场景
- **跨行占位规则:**
  - `\multirow` 写在合并区域的**第一行**
  - 后续被合并的行, 对应位置必须留空 (什么都不写, 但 `&` 占位符必须保留)

```latex
\begin{tabular}{l c c}
  \toprule
  分组 & 实验 & 结果 \\
  \midrule
  % \multirow{2}{*}{A组} 跨越下方 2 行, 宽度自适应
  \multirow{2}{*}{A 组} & 实验 1 & 优 \\
                         & 实验 2 & 良 \\ % 第一列留空, & 占位符保留
  \midrule
  \multirow{2}{*}{B 组} & 实验 3 & 中 \\
                         & 实验 4 & 差 \\
  \bottomrule
\end{tabular}
```

### 4.3 垂直居中对齐修正: `\makecell`

当 `\multirow` 配合 `p{}` 定宽列使用时, 文字常出现上下错位. 使用 `makecell` 宏包的 `\makecell` 命令可在单元格内强制手动换行并保持垂直居中.

- **`\makecell[c]{第一行\\第二行}`**: 单元格内换行, `[c]` 表示垂直居中
- **`\makecell[t]{...}`**: 单元格内换行, 顶部对齐
- **`\makecell[b]{...}`**: 单元格内换行, 底部对齐

```latex
% 需要导言区 \usepackage{makecell}
\begin{tabular}{l >{\centering\arraybackslash}p{3cm}}
  \toprule
  标题 & 内容 \\
  \midrule
  % 手动换行并强制垂直居中
  项目名 & \makecell[c]{第一行内容 \\ 第二行内容} \\
  \bottomrule
\end{tabular}
```

### 4.4 复合交织: `\multicolumn` 与 `\multirow` 同时嵌套

**骨灰级难点:** 两者嵌套时, `&` 的计数逻辑最容易出错导致编译报错.

- **核心计数规则:**
  - 每行的 `&` 总数必须等于列数减一
  - `\multicolumn{n}{}{}`消耗 n 个列计数位 (写一个 `\multicolumn` 代替 n 列)
  - `\multirow` 的后续行对应列**必须留空**, 但 `&` 占位不能省略
- **`\multicolumn{1}{c}{}` 技巧:** 在 `\multirow` 的后续空白行, 用 `\multicolumn{1}{c}{}` 替代纯空白, 可以覆盖该位置继承的列格式 (如 `p{}` 宽度约束), 避免布局异常

```latex
% 一个 3 列表格, 同时使用 \multicolumn 和 \multirow
\begin{tabular}{l c c}
  \toprule
  \multicolumn{2}{c}{合并前两列的大标题} & 第三列标题 \\
  \cmidrule(r){1-2}
  子标题 1 & 子标题 2 & 子标题 3 \\
  \midrule
  % \multirow{2}{*}{跨行} 跨第1列的两行, 第2/3列正常填写
  \multirow{2}{*}{跨行项目} & 数据 A & 数据 B \\
  % 第二行: 第一列留空 (用 \multicolumn{1}{c}{} 覆盖列格式), 其余正常
  \multicolumn{1}{c}{} & 数据 C & 数据 D \\
  \bottomrule
\end{tabular}
```

---

## 5. 现代学术高阶扩展场景

### 5.1 数据小数点完美对齐: `siunitx` 宏包

实验数据中若使用 `c` 列对齐, 不同位数的浮点数小数点会错位, 视觉极度混乱. `siunitx` 宏包的 `S` 列格式可以**以小数点为基准线自动对齐所有数值**.

- **`S` 列格式关键选项:**
  - `table-format=整数位.小数位`: 预告数据的最大格式, 用于精确计算留白
  - `table-sign-mantissa`: 为有正负号的数据预留符号位空间
  - `table-number-alignment=center`: 整体居中 (默认以小数点为轴)
- **处理非数值单元格:** 表头文字或非数值内容必须用 `{}` 包裹, 告知 `siunitx` 跳过对齐处理

```latex
% 需要导言区 \usepackage{siunitx}
\begin{tabular}{
  l                         % 普通左对齐列
  S[table-format=3.4]       % S 列: 最多3位整数, 4位小数
  S[table-format=-1.3]      % S 列: 带负号, 1位整数, 3位小数
}
  \toprule
  {方法名称} & {准确率 (\%)} & {误差} \\  % 表头用 {} 包裹
  \midrule
  基线方法 & 87.3200 & -0.150 \\
  本文方法 & 91.0050 &  0.032 \\
  改进版本 & 91.8700 & -0.008 \\
  \bottomrule
\end{tabular}
```

### 5.2 跨页超长表格: `longtable` 宏包

当表格数据超过数十行时, 普通 `tabular` 会直接冲出页面底部. `longtable` 是唯一正确的解决方案.

- **`longtable` 与 `tabular` 的关键区别:**
  - `longtable` **不能**嵌套在 `table` 浮动体内, 它本身就是一个浮动体
  - `\caption` 和 `\label` 直接写在 `longtable` 环境内部
  - 需要**编译两次**才能正确生成续表表头 (第一次计算宽度, 第二次应用)
- **四个表头/表尾控制命令:**
  - `\endfirsthead`: 标记**仅在第一页**出现的表头区域的结束位置
  - `\endhead`: 标记**从第二页起**每页自动重复的表头区域的结束位置
  - `\endfoot`: 标记**除最后一页外**每页底部自动出现的内容的结束位置
  - `\endlastfoot`: 标记**仅在最后一页**底部出现的内容 (通常是 `\bottomrule`) 的结束位置

```latex
% 需要导言区 \usepackage{longtable} \usepackage{booktabs}
\begin{longtable}{l c r}
  % === 仅第一页的表头 ===
  \caption{跨页超长数据表示例} \label{tab:long} \\
  \toprule
  列 A & 列 B & 列 C \\
  \midrule
  \endfirsthead  % 第一页表头到此结束

  % === 第二页及之后每页自动出现的续表头 ===
  \multicolumn{3}{c}{\tablename~\thetable~(续)} \\ % 自动生成"表X (续)"
  \toprule
  列 A & 列 B & 列 C \\
  \midrule
  \endhead  % 续表头到此结束

  % === 除最后页外, 每页底部自动出现的内容 ===
  \midrule
  \multicolumn{3}{r}{接下页...} \\
  \endfoot  % 每页页脚到此结束

  % === 仅最后一页底部出现的内容 ===
  \bottomrule
  \endlastfoot  % 尾页底线到此结束

  % === 正式数据区 (可以有几十上百行) ===
  数据 1 & 数值 & 备注 \\
  数据 2 & 数值 & 备注 \\
  % ... 更多数据行 ...

\end{longtable}
```

### 5.3 表格专用脚注: `threeparttable` 宏包

在 `table/tabular` 中直接使用 `\footnote{}`, 脚注会出现在**页面最底部**而非表格正下方, 这是 LaTeX 浮动体机制导致的底层缺陷. `threeparttable` 是唯一干净的解决方案.

- **`threeparttable` 的三层结构:**
  - 第一层: 表格正文 (`tabular` 环境)
  - 第二层: 表内引用标记 (`\tnote{a}`, `\tnote{b}` 等)
  - 第三层: `tablenotes` 环境, 在表格正下方紧凑输出所有备注
- **`\tnote{标签}` 使用方式:** 写在需要标注的单元格内容之后, 会生成上标字母

```latex
% 需要导言区 \usepackage{threeparttable} \usepackage{booktabs}
\begin{table}[htbp]
  \caption{带脚注的学术表格}
  \label{tab:footnote}
  \centering
  \begin{threeparttable}          % threeparttable 包裹 tabular
    \begin{tabular}{l c c}
      \toprule
      方法 & AUC\tnote{a} & P 值\tnote{b} \\ % \tnote 生成上标引用
      \midrule
      基线  & 0.823 & < 0.05 \\
      本文  & 0.901 & < 0.01 \\
      \bottomrule
    \end{tabular}
    \begin{tablenotes}            % 脚注内容写在此环境内
      \footnotesize               % 脚注字号稍小
      \item[a] AUC: Area Under the ROC Curve.
      \item[b] P 值采用双侧检验, 置信水平 95\%.
    \end{tablenotes}
  \end{threeparttable}
\end{table}
```

---

## 6. 表格微观美学微调

### 6.1 行高大解救: `\arraystretch`

LaTeX 默认行高极度拥挤, 文字几乎紧贴线条. 通过临时重定义 `\arraystretch` 可以优雅地拉伸行高.

- **`\renewcommand{\arraystretch}{倍数}`**: 倍数 1.0 是默认, 1.3~1.5 是学术推荐范围
- **写在 `table` 环境内部**: 只影响当前表格, 不污染全局行高设置
- **恢复全局设置**: 表格结束后无需手动恢复, 局部作用域自动失效

```latex
\begin{table}[htbp]
  \caption{行高调整示例}
  \centering
  \renewcommand{\arraystretch}{1.3}  % 行高拉伸为默认的 1.3 倍
  \begin{tabular}{l c}
    \toprule
    项目 & 数值 \\
    \midrule
    A & 100 \\
    B & 200 \\
    \bottomrule
  \end{tabular}
\end{table}
```

### 6.2 列间距动态微调: `\tabcolsep`

`\tabcolsep` 控制每个单元格左右两侧的内边距 (默认 6pt). 当表格太宽越界时, 压缩此值可以显著减小表格总宽度.

- **`\setlength{\tabcolsep}{新值}`**: 同样建议写在 `table` 内部实现局部作用
- **4pt~6pt**: 适合列数较多的宽表
- **2pt~3pt**: 极度紧凑模式, 谨慎使用

```latex
\begin{table}[htbp]
  \caption{列间距压缩示例}
  \centering
  \setlength{\tabcolsep}{4pt}    % 默认 6pt, 压缩为 4pt
  \begin{tabular}{l c c c c c}
    % 多列宽表内容...
  \end{tabular}
\end{table}
```

### 6.3 自动缩放救命药: `\resizebox`

当表格数据实在过多, 调整列间距也无法解决越界问题时, 可以使用 `graphicx` 宏包的 `\resizebox` 强制等比例缩放整个表格.

- **`\resizebox{\textwidth}{!}{...}`**: 强制缩放到页面文字宽度, `!` 表示高度等比例自动计算
- **副作用警告:** 缩放会导致表格内字号变小, 可能低于期刊最小字号要求 (通常 8pt). 这是**最后的兜底手段**, 优先考虑重新设计列宽.

```latex
% 需要导言区 \usepackage{graphicx}
\begin{table}[htbp]
  \caption{强制缩放到页面宽度}
  \centering
  % \resizebox 将整个 tabular 等比例缩放到 \textwidth
  \resizebox{\textwidth}{!}{
    \begin{tabular}{l c c c c c c c}
      % 超宽表格内容...
    \end{tabular}
  }
\end{table}
```

---

## 7. 终极代码复现包: 七大标准模板

### 模板 1: 标准学术三线表 (含行高调整与定宽居中列)

```latex
\documentclass{article}
\usepackage{booktabs}
\usepackage{array}

\begin{document}

\begin{table}[htbp]
  \caption{方法性能对比}          % 标题在上
  \label{tab:performance}         % label 紧随 caption
  \centering
  \renewcommand{\arraystretch}{1.3}  % 行高拉伸
  \begin{tabular}{
    l                                      % 左对齐: 方法名
    >{\centering\arraybackslash}p{2.5cm}   % 定宽居中: 指标1
    >{\centering\arraybackslash}p{2.5cm}   % 定宽居中: 指标2
    >{\centering\arraybackslash}p{2.5cm}   % 定宽居中: 指标3
  }
    \toprule
    方法 & 精度 (\%) & 召回率 (\%) & F1 分数 \\
    \midrule
    基线方法     & 85.3 & 82.1 & 83.7 \\
    改进方法 A   & 88.6 & 86.4 & 87.5 \\
    本文方法     & 91.2 & 90.8 & 91.0 \\
    \bottomrule
  \end{tabular}
\end{table}

\end{document}
```

### 模板 2: 带多级子表头与 `\cmidrule` 的高级三线表

```latex
\documentclass{article}
\usepackage{booktabs}

\begin{document}

\begin{table}[htbp]
  \caption{多组实验结果对比}
  \label{tab:multihead}
  \centering
  \begin{tabular}{l c c c c c c}
    \toprule
    % 第一行: 两个大表头分别跨 3 列
    & \multicolumn{3}{c}{数据集 A} & \multicolumn{3}{c}{数据集 B} \\
    % 在第2-4列和第5-7列分别画局部分割线, 两端各缩进
    \cmidrule(l{0.5em}r{0.5em}){2-4}
    \cmidrule(l{0.5em}r{0.5em}){5-7}
    % 第二行: 各列子标题
    模型 & P & R & F1 & P & R & F1 \\
    \midrule
    BERT    & 90.1 & 89.3 & 89.7 & 88.5 & 87.9 & 88.2 \\
    RoBERTa & 91.4 & 90.8 & 91.1 & 90.2 & 89.6 & 89.9 \\
    \bottomrule
  \end{tabular}
\end{table}

\end{document}
```

### 模板 3: 跨行跨列交织、垂直完美居中的复合数据表格

```latex
\documentclass{article}
\usepackage{booktabs}
\usepackage{multirow}
\usepackage{makecell}

\begin{document}

\begin{table}[htbp]
  \caption{跨行跨列复合数据表}
  \label{tab:complex}
  \centering
  \renewcommand{\arraystretch}{1.4}
  \begin{tabular}{l l c c}
    \toprule
    \multicolumn{2}{c}{分类体系} & 数量 & 占比 (\%) \\
    \cmidrule(lr){1-2}
    大类 & 子类 & & \\
    \midrule
    % 大类 A 跨 2 行, 使用 \makecell 确保垂直居中
    \multirow{2}{*}{\makecell[c]{类别 \\ A}}
              & 子类 A-1 & 120 & 35.2 \\
    \multicolumn{1}{c}{}  % 覆盖第一列格式, 保持布局稳定
              & 子类 A-2 &  80 & 23.5 \\
    \midrule
    \multirow{3}{*}{\makecell[c]{类别 \\ B}}
              & 子类 B-1 &  60 & 17.6 \\
    \multicolumn{1}{c}{} & 子类 B-2 &  45 & 13.2 \\
    \multicolumn{1}{c}{} & 子类 B-3 &  36 & 10.5 \\
    \bottomrule
  \end{tabular}
\end{table}

\end{document}
```

### 模板 4: 科学实验数据专用 — 小数点自动对齐

```latex
\documentclass{article}
\usepackage{booktabs}
\usepackage{siunitx}

\sisetup{
  table-number-alignment = center,  % 数值整体居中
}

\begin{document}

\begin{table}[htbp]
  \caption{神经网络实验结果 (5 次独立重复)}
  \label{tab:siunitx}
  \centering
  \begin{tabular}{
    l                         % 方法名列
    S[table-format=2.2]       % 准确率: 最多2位整数, 2位小数
    S[table-format=1.4]       % AUC: 1位整数, 4位小数
    S[table-format=-1.3]      % 增益: 带符号, 1位整数, 3位小数
  }
    \toprule
    {方法} & {准确率 (\%)} & {AUC} & {$\Delta$ 增益} \\
    \midrule
    基线 CNN    & 87.30 & 0.9120 & -0.050 \\
    ResNet-50   & 90.05 & 0.9350 &  0.215 \\
    本文模型    & 91.87 & 0.9612 &  0.262 \\
    EfficientB4 & 91.10 & 0.9580 &  0.195 \\
    \bottomrule
  \end{tabular}
\end{table}

\end{document}
```

### 模板 5: 跨页超长数据表 (longtable 工程模板)

```latex
\documentclass{article}
\usepackage{booktabs}
\usepackage{longtable}
\usepackage{array}

\begin{document}

% longtable 不能嵌套在 table 环境内
\begin{longtable}{
  l
  >{\centering\arraybackslash}p{3cm}
  r
}
  % ====== 仅第一页的表头 ======
  \caption{完整样本统计列表} \label{tab:longtable} \\
  \toprule
  样本 ID & 描述 & 数值 \\
  \midrule
  \endfirsthead  % 第一页表头结束标记

  % ====== 第二页起每页自动重复的表头 ======
  \multicolumn{3}{c}{\tablename~\thetable~(续表)} \\  % 自动插入"表N (续表)"
  \toprule
  样本 ID & 描述 & 数值 \\
  \midrule
  \endhead  % 续表头结束标记

  % ====== 除最后页外, 每页底部自动出现 ======
  \midrule
  \multicolumn{3}{r}{\small 接下页...} \\
  \endfoot  % 页脚结束标记

  % ====== 仅最后一页底部出现 ======
  \bottomrule
  \endlastfoot  % 尾页底线标记

  % ====== 数据区 ======
  S-001 & 对照组样本, 未经任何处理 & 1.023 \\
  S-002 & 实验组样本, 低剂量干预   & 1.187 \\
  S-003 & 实验组样本, 高剂量干预   & 1.394 \\
  % ... 大量数据行继续 ...

\end{longtable}

\end{document}
```

### 模板 6: 带科学备注与 P 值脚注的标准学术表格

```latex
\documentclass{article}
\usepackage{booktabs}
\usepackage{threeparttable}
\usepackage{siunitx}

\begin{document}

\begin{table}[htbp]
  \caption{临床对照试验结果}
  \label{tab:threeparttable}
  \centering
  \begin{threeparttable}
    \begin{tabular}{l S[table-format=3.2] S[table-format=1.3]}
      \toprule
      {组别} & {均值 $\pm$ SD\tnote{a}} & {P 值\tnote{b}} \\
      \midrule
      对照组  & 125.30 & 0.052 \\
      干预组  & 143.78 & 0.031 \\
      联合组  & 158.02 & 0.001 \\
      \bottomrule
    \end{tabular}
    \begin{tablenotes}
      \footnotesize
      \item[a] SD: Standard Deviation, 数据以均值 $\pm$ 标准差形式呈现.
      \item[b] P 值采用独立样本 $t$ 检验, 双侧, 置信水平 95\%; P < 0.05 视为差异显著.
    \end{tablenotes}
  \end{threeparttable}
\end{table}

\end{document}
```

### 模板 7: 双栏期刊专用跨栏大表 (`table*` 顶置模板)

```latex
\documentclass[twocolumn]{article}  % 双栏文档
\usepackage{booktabs}
\usepackage{array}

\begin{document}

% table* 环境: 双栏文档中跨越两栏的大表格
% [t] 参数: 强制将跨栏浮动体放置在页面顶部 (学术期刊标准要求)
\begin{table*}[t]
  \caption{大型跨栏对比实验表格 (横跨双栏)}
  \label{tab:twocolumn}
  \centering
  \renewcommand{\arraystretch}{1.3}
  \begin{tabular}{
    l                                      % 方法名
    >{\centering\arraybackslash}p{1.8cm}   % 指标 1
    >{\centering\arraybackslash}p{1.8cm}   % 指标 2
    >{\centering\arraybackslash}p{1.8cm}   % 指标 3
    >{\centering\arraybackslash}p{1.8cm}   % 指标 4
    >{\centering\arraybackslash}p{1.8cm}   % 指标 5
    >{\centering\arraybackslash}p{1.8cm}   % 指标 6
  }
    \toprule
    方法 & 数据集 1 & 数据集 2 & 数据集 3
        & 数据集 4 & 数据集 5 & 数据集 6 \\
    \midrule
    方法 A  & 87.3 & 82.1 & 90.4 & 78.9 & 85.6 & 91.2 \\
    方法 B  & 89.1 & 84.7 & 91.8 & 80.3 & 87.2 & 92.5 \\
    本文方法 & 91.5 & 88.3 & 93.6 & 83.7 & 89.9 & 94.1 \\
    \bottomrule
  \end{tabular}
\end{table*}

\end{document}
```

---

## 8. 表格标题、标签与交叉引用

### 8.1 标题位置的学术铁律

学术排版有一条**雷打不动的规则:**

- **图片 (figure)**: 标题 `\caption` 写在 `\includegraphics` 的**下方**
- **表格 (table)**: 标题 `\caption` 写在 `\begin{tabular}` 的**上方**

这条规则来自读者的阅读习惯: 读表格时先看标题再看数据, 读图片时先看图再看说明.

- **`\label` 的绝对位置规则:**
  - `\label` 必须写在 `\caption` **之后或其参数内部**
  - 如果 `\label` 写在 `\caption` 之前, LaTeX 引用时会跳转到错误的位置 (通常是上一节的编号)

```latex
% 正确示范
\begin{table}[htbp]
  \caption{正确的标题与标签顺序}  % 1. caption 在 tabular 之前
  \label{tab:correct}              % 2. label 紧随 caption 之后
  \centering
  \begin{tabular}{l c}
    % 数据...
  \end{tabular}
\end{table}
```

### 8.2 交叉引用: 永不过时的动态跳转

使用 `\ref{tab:标签名}` 在正文中引用表格编号, LaTeX 编译时自动生成正确的编号, **彻底杜绝手动修改编号带来的错漏风险**.

- **`\ref{}`**: 只输出编号数字, 如 `1`
- **`\autoref{}`** (需引入 `hyperref` 宏包): 自动输出 "表 1" 的完整形式, 推荐使用

```latex
% 正文中的引用写法
如表~\ref{tab:performance} 所示, 本文方法在所有指标上均取得最优结果.

% 使用 hyperref + \autoref 的更优写法 (自动加"表"字)
% 需导言区: \usepackage[colorlinks=true]{hyperref}
\autoref{tab:performance} 展示了完整的对比实验结果.
```

- **命名规范建议: 使用 `tab:` 前缀**
  - 表格: `\label{tab:experiment1}`
  - 图片: `\label{fig:architecture}`
  - 公式: `\label{eq:loss}`
  - 章节: `\label{sec:method}`
  - 前缀命名法使大型项目中的标签一目了然, 消除交叉引用的歧义

---

*文档终. 所有代码块均可直接复制到你的 `.tex` 文件中使用, 确保导言区已引入对应宏包.*
