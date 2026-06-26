# Pandoc 全格式互转高级实操指南

> **定位**：本指南跳过安装配置，直接进入生产级 Pandoc 使用。目标读者是需要在 Markdown、LaTeX、HTML、Word 之间高频互转的工程师、研究员和技术写作者。

---

## 目录

1. [帮助命令：你的第一个调试工具](#1-帮助命令你的第一个调试工具)
2. [自省命令：了解当前环境的能力边界](#2-自省命令了解当前环境的能力边界)
3. [核心转换场景实战](#3-核心转换场景实战)
   - [场景一：Markdown ↔ Word（公司/学术文档）](#场景一markdown--word公司学术文档)
   - [场景二：Markdown ↔ LaTeX（学术论文）](#场景二markdown--latex学术论文)
   - [场景三：Markdown ↔ HTML（网页发布）](#场景三markdown--html网页发布)
   - [场景四：LaTeX ↔ Word / HTML（论文交付）](#场景四latex--word--html论文交付)
4. [高级控制：元数据、变量注入与目录](#4-高级控制元数据变量注入与目录)
5. [复杂场景处理：公式、交叉引用与故障排查](#5-复杂场景处理公式交叉引用与故障排查)
6. [补充模块：过滤器、批处理与模板工程](#6-补充模块过滤器批处理与模板工程)
7. [快速参考：参数对照表](#7-快速参考参数对照表)

---

## 1. 帮助命令：你的第一个调试工具

### 1.1 `pandoc --help`：精准检索参数

直接执行 `pandoc --help` 会输出数百行参数说明，实用价值有限。**正确姿势是结合 `grep` 进行关键词检索**：

```bash
# 查找与 resource-path 相关的所有参数说明
pandoc --help | grep -A 3 "resource-path"

# 查找所有与模板（template）相关的参数
pandoc --help | grep -A 2 "template"

# Windows PowerShell 等效命令
pandoc --help | Select-String -Context 0,3 "resource-path"
```

**`--resource-path` 的实际意义**：

当 Markdown 文档引用相对路径图片（如 `![图](./images/fig1.png)`），且你在**不同目录**执行 pandoc 时，Pandoc 默认只在当前工作目录查找资源。`--resource-path` 允许你指定额外的搜索路径列表：

```bash
# 冒号分隔（Linux/macOS）；分号分隔（Windows）
pandoc input.md -o output.docx \
  --resource-path=".:./images:./assets"
```

| 参数 | 作用 |
|------|------|
| `--resource-path=PATH` | 追加资源搜索路径，不覆盖默认路径 |
| `--extract-media=DIR` | 转换时将嵌入媒体提取到指定目录 |

---

### 1.2 `pandoc --version`：定位 Data Directory

```bash
pandoc --version
```

**典型输出**（关键行已标注）：

```
pandoc 3.1.12
Features: +server +lua
Scripting engine: Lua 5.4
User data directory: /home/username/.local/share/pandoc   ← ★ 核心信息
Copyright (C) 2006-2024 John MacFarlane...
```

**为什么 Data Directory 至关重要？**

Pandoc 按照以下优先级查找模板、过滤器和引用样式文件（CSL）：

```
① 命令行显式指定路径（最高优先级）
② User data directory（用户级自定义）
③ Pandoc 内置默认路径（最低优先级）
```

因此，**将你的自定义模板放入 Data Directory 后，无需每次在命令行指定路径**：

```
~/.local/share/pandoc/
├── templates/          # 自定义模板（.latex, .html5, .docx 等）
│   ├── default.latex   # 覆盖 LaTeX 默认模板
│   └── custom.html5    # 自定义 HTML 模板
├── filters/            # Lua 过滤器 (.lua)
│   └── fix-tables.lua
└── csl/                # 引用样式文件
    └── gb-t-7714-2015-numeric.csl
```

```bash
# 验证：将自定义模板放入 Data Directory 后，以下命令即可生效
pandoc input.md -o output.pdf --template=default.latex
# 等价于（无需写完整路径）
pandoc input.md -o output.pdf --template=/home/user/.local/share/pandoc/templates/default.latex
```

---

## 2. 自省命令：了解当前环境的能力边界

在转换前，先用以下命令"侦查"当前 Pandoc 安装的能力，可以避免大量试错。

### 2.1 格式自查

```bash
pandoc --list-input-formats   # 查询所有可读入格式
pandoc --list-output-formats  # 查询所有可输出格式
```

**关键输出片段解读**：

```
# --list-output-formats 输出（部分）
beamer          ← LaTeX Beamer 幻灯片
docx            ← Word 文档
html / html5
icml            ← InDesign 格式
latex
markdown
odt             ← OpenDocument（LibreOffice）
pdf             ← 需要 LaTeX 引擎或 weasyprint
rst
typst           ← 新兴排版语言（3.x 起支持）
```

> **实用技巧**：如果你的 `--list-output-formats` 中没有 `pdf`，说明 Pandoc 编译时未包含 PDF 后端，需要单独安装 `pdflatex` / `xelatex` 或 `weasyprint`。

---

### 2.2 语法探测：确认扩展支持

```bash
# # 查看 Markdown 支持的所有插件/扩展
pandoc --list-extensions=markdown
```

输出形如：

```
+abbreviations
+all_symbols_escapable
+angle_brackets_escapable
+ascii_identifiers
+auto_identifiers
+autolink_bare_uris
+backtick_code_blocks
+citations                  ← 文献引用支持
+definition_lists
+emoji
+fancy_lists
+fenced_code_attributes
+footnotes                  ← 脚注支持（+ 表示默认启用）
+gfm_auto_identifiers
+grid_tables                ← 网格表格
+hard_line_breaks
+implicit_figures
+inline_notes
+latex_macros               ← LaTeX 宏内联支持
+line_blocks
+link_attributes
+lists_without_preceding_blankline
+markdown_in_html_blocks
+multiline_tables            ← 多行表格
+native_divs
+pipe_tables                ← 管道表格（GitHub 风格）
+raw_html
+raw_tex                    ← 嵌入原始 LaTeX
+smart                      ← 智能引号/破折号
+strikeout
+subscript
+superscript
+table_captions
+task_lists
+tex_math_dollars           ← $...$ 数学公式
+yaml_metadata_block        ← YAML 元数据块
```

**`+` 表示默认启用，`-` 表示默认禁用但可手动开启**。

实际使用时可以精细控制扩展：

```bash
# 显式启用 hard_line_breaks，禁用 smart 引号
pandoc input.md -o output.html \
  --from=markdown+hard_line_breaks-smart
```

---

### 2.3 代码高亮语言查询

```bash
pandoc --list-highlight-languages
```

输出数十种语言名称（`python`, `javascript`, `haskell`, `latex`, `bash` 等）。

**实用意义**：若你的代码块语言标识符（如 ` ```py `）不在列表中，代码块将被当作纯文本，不会着色。建议统一使用 `python` 而非 `py`。

```bash
# 查看所有可用高亮主题
pandoc --list-highlight-styles
# 输出：pygments(默认), kate, monochrome, breezeDark, espresso, zenburn, haddock, tango

# 在转换时指定主题
pandoc input.md -o output.html -s --highlight-style=zenburn
```

---

## 3. 核心转换场景实战

### 场景一：Markdown ↔ Word（公司/学术文档）

#### 3.1 基础转换

```bash
# Markdown → Word
pandoc input.md -o output.docx

# Word → Markdown（保留基本结构）
pandoc input.docx -o output.md
```

#### 3.2 关键痛点：样式不符合公司规范

**解决方案：`--reference-doc`**

`--reference-doc` 是 Pandoc 最重要的 Word 相关参数。它的工作原理是：
- Pandoc **不套用** reference doc 的内容，只**提取其样式表**
- 然后将这套样式应用到新生成的 Word 文档中

```bash
# 第一步：导出 Pandoc 内置默认参考文档（只需做一次）
pandoc --print-default-data-file reference.docx > my-reference.docx

# 第二步：用 Word 打开 my-reference.docx，修改以下样式：
#   - Heading 1 / Heading 2 / Heading 3（标题层级）
#   - Body Text（正文）
#   - Code Block（代码块）
#   - Table（表格）
# 修改完毕后保存。

# 第三步：使用自定义参考文档转换
pandoc input.md -o output.docx \
  --reference-doc=my-reference.docx
```

> ⚠️ **注意**：修改 reference.docx 时，**只改样式，不改内容**。Pandoc 只读取样式，内容来自你的 Markdown 源文件。

#### 3.3 解决图片嵌入问题

```bash
# 图片路径为相对路径时，指定资源搜索路径
pandoc input.md -o output.docx \
  --reference-doc=my-reference.docx \
  --resource-path=".:./images"

# 控制图片宽度（在 Markdown 中使用属性语法）
# ![图注](figure.png){width=80%}
# ![图注](figure.png){width=12cm}
```

对于 Word 中的图片宽度，也可在 Markdown 源文件中直接用属性控制：

```markdown
![销售趋势图](sales.png){width=14cm}

<!-- 或使用百分比（相对于页面宽度）-->
![架构图](arch.png){width=90%}
```

#### 3.4 表格对齐问题

Pandoc 的管道表格（Pipe Table）支持列对齐语法：

```markdown
| 左对齐 | 居中     | 右对齐 |
|:-------|:--------:|-------:|
| Apple  | $1.00    | 5      |
| Banana | $0.50    | 12     |
```

转换为 Word 时，对齐属性会被保留。如果表格在 Word 中仍有问题，可以用 Lua 过滤器修复（见第 6 节）。

#### 3.5 Word → Markdown（逆向转换）

```bash
# 基础逆转，提取正文文本
pandoc input.docx -o output.md

# 提取媒体文件（图片等）到指定目录
pandoc input.docx -o output.md \
  --extract-media=./extracted-media

# 保留 Word 的批注（转为 Pandoc span）
pandoc input.docx -o output.md \
  --track-changes=accept    # 接受所有修订
  # 或 --track-changes=reject / --track-changes=all
```

---

### 场景二：Markdown ↔ LaTeX（学术论文）

#### 3.6 Markdown → LaTeX 源码

```bash
# 生成完整的 .tex 源码（含 preamble）
pandoc input.md -o output.tex -s

# 生成 PDF（直接调用 xelatex，支持中文）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -V mainfont="SimSun" \
  -V CJKmainfont="SimSun"
```

#### 3.7 导出并自定义默认 LaTeX 模板

```bash
# 导出内置默认 LaTeX 模板到文件
pandoc -D latex > my-latex-template.tex
```

导出的模板使用 Pandoc 模板语法（`$变量名$`）。以下是常见自定义位置：

```latex
% my-latex-template.tex（片段）

\documentclass[
$if(fontsize)$
  $fontsize$,
$endif$
$if(lang)$
  $babel-lang$,          % 语言设置
$endif$
  a4paper                % ← 修改：固定为 A4 纸
]{$documentclass$}

% ← 在此处插入自定义宏包
\usepackage{booktabs}    % 专业表格线
\usepackage{hyperref}    % 超链接

$if(csl-refs)$
\newlength{\cslhangindent}
$endif$
```

修改完成后，使用自定义模板：

```bash
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  --template=my-latex-template.tex \
  -V documentclass=article \
  -V fontsize=12pt \
  -V geometry:margin=2.5cm
```

#### 3.8 LaTeX → Markdown（逆向）

```bash
# 将 .tex 源码转换为 Pandoc Markdown
pandoc input.tex -o output.md -f latex -t markdown

# 保留 LaTeX 数学公式不转换（推荐）
pandoc input.tex -o output.md \
  -f latex \
  -t markdown+tex_math_dollars+raw_tex
```

> ⚠️ **局限性**：复杂的 LaTeX 自定义宏（`\newcommand`）可能无法被正确解析，建议在转换后手动检查数学公式。

---

### 场景三：Markdown ↔ HTML（网页发布）

#### 3.9 `-s`（Standalone）参数的核心作用

```bash
# 不加 -s：生成 HTML 片段（无 <html><head><body> 等标签）
pandoc input.md -o fragment.html

# 加 -s：生成完整独立网页（可直接在浏览器打开）
pandoc input.md -o output.html -s
```

**典型 `-s` 生成的 HTML 结构**：

```html
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" lang="zh" xml:lang="zh">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>文档标题</title>      ← 从 YAML 元数据中读取
  <style>...</style>            ← 内联 Pandoc 默认 CSS
</head>
<body>
  <header>...</header>
  <main>...</main>
</body>
</html>
```

#### 3.10 集成自定义 CSS

```bash
# 方式一：链接外部 CSS 文件（生成 <link> 标签）
pandoc input.md -o output.html -s \
  -c ./styles/academic.css

# 方式二：内联 CSS（将 CSS 内容嵌入 <style> 标签，适合单文件分发）
pandoc input.md -o output.html -s \
  --embed-resources \
  -c ./styles/academic.css

# 方式三：使用 CDN 链接（无需本地文件）
pandoc input.md -o output.html -s \
  -c "https://cdn.jsdelivr.net/npm/github-markdown-css/github-markdown.min.css"
```

#### 3.11 数学公式渲染

| 方案 | 命令参数 | 特点 |
|------|----------|------|
| MathJax（在线） | `--mathjax` | 效果最好，需联网加载 |
| KaTeX（在线） | `--katex` | 比 MathJax 快，需联网 |
| MathML | `--mathml` | 内联 XML，无需 JS，浏览器兼容性有限 |
| WebTeX | `--webtex` | 将公式转为图片 URL |
| 内联 MathJax（离线） | `--mathjax=./mathjax/` | 离线使用，需本地 MathJax |

```bash
# 推荐方案：在线 KaTeX（速度快）
pandoc input.md -o output.html -s \
  --mathjax \
  -c ./styles/custom.css \
  --highlight-style=breezeDark

# 完整学术网页生成示例
pandoc paper.md -o paper.html \
  -s \
  --mathjax \
  --toc \
  --toc-depth=3 \
  -N \
  -c ./styles/academic.css \
  --highlight-style=pygments \
  --csl=gb-t-7714-2015-numeric.csl \
  --bibliography=references.bib
```

---

### 场景四：LaTeX ↔ Word / HTML（论文交付）

#### 3.12 LaTeX → Word（导师可编辑版本）

这是最常见的"无损交付"需求。

```bash
# 基础转换
pandoc paper.tex -o paper.docx

# 推荐：指定参考文档 + 保留数学公式
pandoc paper.tex -o paper.docx \
  --reference-doc=academic-template.docx
```

**公式处理策略对比**：

| 方式 | 命令 | 效果 |
|------|------|------|
| 转为 OMML（Word 原生公式） | 默认行为 | Word 可编辑，但复杂公式可能变形 |
| 转为图片 | `--webtex` | 显示稳定，但不可编辑 |
| 保留 LaTeX 源码 | `--from=latex+raw_tex` | 转换后以代码块形式保留 |

```bash
# 推荐方案：转为 Word 原生公式（OMML）
pandoc paper.tex -o paper.docx \
  --reference-doc=academic-template.docx \
  -f latex \
  -t docx
```

#### 3.13 LaTeX → HTML（论文在线发布）

```bash
pandoc paper.tex -o paper.html \
  -s \
  --mathjax \
  --toc \
  -N \
  -c academic.css
```

---

## 4. 高级控制：元数据、变量注入与目录

### 4.1 YAML 元数据块

在 Markdown 文件顶部放置 YAML 块，可向所有目标格式传递结构化信息：

```yaml
---
title: "基于深度学习的图像分割研究"
subtitle: "毕业论文"
author:
  - name: "张三"
    affiliation: "清华大学计算机系"
  - name: "李四"
    affiliation: "北京大学信息学院"
date: "2024年6月"
lang: zh                        # 文档语言，影响断字和引号风格
toc: true                       # 生成目录
toc-depth: 3                    # 目录深度
number-sections: true           # 标题编号
bibliography: references.bib    # 参考文献库
csl: gb-t-7714-2015-numeric.csl # 引用样式
link-citations: true            # 引用链接化
abstract: |
  本文提出了一种新型图像分割方法...
  第二段摘要内容。
keywords:
  - 深度学习
  - 图像分割
  - Transformer
geometry: "margin=2.5cm"        # LaTeX 页边距（直接传入 LaTeX 变量）
fontsize: "12pt"
documentclass: article
---
```

**元数据在各格式中的映射关系**：

| YAML 字段 | Word | LaTeX | HTML |
|-----------|------|-------|------|
| `title` | 文档属性/首页标题 | `\title{}` | `<title>` + `<h1>` |
| `author` | 文档属性 | `\author{}` | `<meta name="author">` |
| `date` | 文档属性 | `\date{}` | `<meta name="date">` |
| `abstract` | 正文前段落 | `\begin{abstract}` | `<div class="abstract">` |
| `toc` | 插入目录域 | `\tableofcontents` | `<nav>` 目录块 |
| `geometry` | 忽略 | `\usepackage[...]{geometry}` | 忽略 |

---

### 4.2 变量注入：`-V` 参数

`-V KEY=VALUE` 用于在**命令行层面**强制覆盖或注入模板变量，适合批处理场景（无需修改源文件）：

```bash
# 注入字体（LaTeX + XeLaTeX）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -V mainfont="Microsoft YaHei" \
  -V sansfont="Microsoft YaHei" \
  -V monofont="Courier New" \
  -V CJKmainfont="微软雅黑"

# 注入页面布局
pandoc input.md -o output.pdf \
  --pdf-engine=pdflatex \
  -V geometry:margin=1in \
  -V geometry:"top=2cm,bottom=2cm,left=3cm,right=2cm"

# 注入多个变量
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -V documentclass=ctexart \      # 中文文档类
  -V fontsize=11pt \
  -V linestretch=1.5 \            # 行距 1.5 倍
  -V colorlinks=true \             # 彩色超链接
  -V linkcolor=blue
```

**`-V` vs YAML 元数据的优先级**：

```
命令行 -V（最高）> 文件内 YAML 元数据 > 模板默认值（最低）
```

因此，`-V` 非常适合在 CI/CD 流程中**动态覆盖**文档的排版参数，而无需修改源文件。

---

### 4.3 目录与标题编号

```bash
# 生成目录（需配合 -s 使用，或在 YAML 中设置）
pandoc input.md -o output.html -s --toc

# 控制目录深度（默认 3 级）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  --toc \
  --toc-depth=4

# 为标题添加自动编号（1.1 / 1.2 / 2.1 ...）
pandoc input.md -o output.docx \
  --toc \
  -N                    # 等价于 --number-sections

# 从指定偏移量开始编号（如第 3 章起从 3.1 开始）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -N \
  --number-offset=2     # 第一章编号偏移 +2，即从 3 开始
```

---

## 5. 复杂场景处理：公式、交叉引用与故障排查

### 5.1 数学公式跨格式迁移

**Pandoc 的数学公式内部表示（MathML AST）** 确保公式在转换中不丢失语义，但**渲染方式**因目标格式不同而异：

```
Markdown ($E=mc^2$) → Pandoc AST (Math InlineMath "E=mc^2")
    ↓                         ↓
  Word            → OMML（Office Math Markup Language）
  LaTeX           → $E=mc^2$（原样还原）
  HTML + MathJax  → <span class="math inline">\(E=mc^2\)</span>
  HTML + MathML   → <math><mi>E</mi><mo>=</mo>...</math>
```

**各格式公式兼容性矩阵**：

| 源格式 → 目标 | 公式质量 | 建议参数 |
|--------------|---------|---------|
| Markdown → PDF | ★★★★★ | `--pdf-engine=xelatex` |
| Markdown → HTML | ★★★★★ | `--mathjax` 或 `--katex` |
| Markdown → Word | ★★★★☆ | 默认（OMML）|
| LaTeX → Word | ★★★☆☆ | 复杂公式需人工校验 |
| LaTeX → HTML | ★★★★★ | `--mathjax` |
| Word → Markdown | ★★★☆☆ | 公式可能转为图片 |

---

### 5.2 交叉引用（Cross-References）

Pandoc 原生不支持 `\ref{}` 风格的交叉引用，需要借助 **`pandoc-crossref`** 过滤器：

```bash
# 安装 pandoc-crossref（需与 Pandoc 版本匹配）
# https://github.com/lierdakil/pandoc-crossref/releases

# 使用 pandoc-crossref 过滤器
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  --filter pandoc-crossref \
  --citeproc
```

**Markdown 中的交叉引用语法**（pandoc-crossref）：

```markdown
# 图片引用
![图注 {#fig:arch}](architecture.png)

如图 @fig:arch 所示，系统架构分为三层。

# 公式引用
$$ E = mc^2 $$ {#eq:einstein}

如公式 @eq:einstein 所示。

# 表格引用
| A | B |
|---|---|
| 1 | 2 |
: 数据汇总 {#tbl:data}

见表 @tbl:data。

# 章节引用（需开启 --number-sections）
## 方法论 {#sec:method}

详见 @sec:method 节。
```

---

### 5.3 文献引用（Citations）

```bash
# 使用 CSL 样式 + BibTeX 数据库
pandoc paper.md -o paper.pdf \
  --pdf-engine=xelatex \
  --citeproc \
  --bibliography=references.bib \
  --csl=gb-t-7714-2015-numeric.csl
```

**Markdown 中的引用语法**：

```markdown
如文献 [@smith2023deep] 所述，深度学习在该领域取得了重要进展。

多文献引用 [@alice2021; @bob2022] 表明该趋势具有普遍性。

# 文末自动生成参考文献列表（无需手写）
## 参考文献

::: {#refs}
:::
```

---

### 5.4 转换失败排查指南

#### 故障类型一：找不到图片资源

**报错**：`Could not find image: ./images/fig1.png`

```bash
# 排查步骤
# 1. 确认当前工作目录
pwd

# 2. 添加资源路径
pandoc input.md -o output.pdf \
  --resource-path=".:./images:$(dirname input.md)"

# 3. 使用绝对路径测试
pandoc input.md -o output.pdf \
  --resource-path="/absolute/path/to/project/images"
```

#### 故障类型二：路径含空格

```bash
# 错误写法（空格导致参数解析失败）
pandoc My Document.md -o My Output.pdf

# 正确写法：用引号包裹
pandoc "My Document.md" -o "My Output.pdf"

# Windows 路径（用双引号）
pandoc "C:\Users\Zhang San\docs\input.md" -o "C:\Users\Zhang San\docs\output.docx"
```

#### 故障类型三：编码错误（Windows 常见）

```bash
# 强制指定输入/输出编码为 UTF-8
# Linux/macOS：Pandoc 默认 UTF-8，通常无问题

# Windows：在命令前设置代码页
chcp 65001  # 切换到 UTF-8 代码页
pandoc input.md -o output.docx

# 或用 Python 管道包装
python -c "import sys; sys.stdout.buffer.write(open('input.md','rb').read())" | \
  pandoc -f markdown -o output.docx
```

#### 故障类型四：PDF 引擎找不到

```bash
# 确认已安装的 LaTeX 引擎
which xelatex    # Linux/macOS
where xelatex    # Windows

# pandoc --version 中确认 PDF 支持
pandoc --version | grep -i pdf

# 显式指定引擎路径
pandoc input.md -o output.pdf \
  --pdf-engine=/usr/bin/xelatex
```

#### 故障类型五：中文 PDF 乱码/缺字

```bash
# 方案一：使用 xelatex + 系统中文字体
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -V CJKmainfont="Noto Serif CJK SC" \
  -V CJKsansfont="Noto Sans CJK SC"

# 方案二：使用 ctex 文档类（最兼容中文的方案）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex \
  -V documentclass=ctexart \
  -V classoption=UTF8
```

---

## 6. 补充模块：过滤器、批处理与模板工程

### 6.1 Lua 过滤器：精细控制 AST

Pandoc 在内部将文档解析为 **抽象语法树（AST）**。Lua 过滤器允许你在转换流水线中间修改 AST，实现任意精细的格式控制。

**流水线示意**：
```
源文件 → [Reader] → AST → [Lua Filters] → AST' → [Writer] → 目标文件
```

**示例：为所有图片自动添加"图X"编号**

```lua
-- auto-figure-number.lua
local figure_count = 0

function Image(img)
  figure_count = figure_count + 1
  -- 在 caption 前插入编号
  local prefix = pandoc.Str("图 " .. figure_count .. "：")
  table.insert(img.caption, 1, prefix)
  return img
end
```

```bash
pandoc input.md -o output.docx \
  --lua-filter=auto-figure-number.lua
```

**示例：将所有外部链接在 Word 中设为蓝色**

```lua
-- blue-links.lua
function Link(el)
  -- 给所有链接添加 color 属性（仅对 HTML 生效）
  el.attributes['style'] = 'color: blue'
  return el
end
```

### 6.2 批处理与 Makefile

**使用 Makefile 管理多文档转换**：

```makefile
# Makefile
SOURCES := $(wildcard src/*.md)
PDFS    := $(SOURCES:src/%.md=dist/%.pdf)
DOCS    := $(SOURCES:src/%.md=dist/%.docx)

all: pdf docx

pdf: $(PDFS)
docx: $(DOCS)

dist/%.pdf: src/%.md
	@mkdir -p dist
	pandoc $< -o $@ \
	  --pdf-engine=xelatex \
	  --template=templates/academic.tex \
	  --toc -N \
	  -V CJKmainfont="Noto Serif CJK SC"

dist/%.docx: src/%.md
	@mkdir -p dist
	pandoc $< -o $@ \
	  --reference-doc=templates/company.docx \
	  --toc

clean:
	rm -rf dist/

.PHONY: all pdf docx clean
```

```bash
# 执行全量构建
make all

# 只构建 PDF
make pdf

# 清理输出目录
make clean
```

---

### 6.3 多文件合并转换

```bash
# 按顺序合并多个 Markdown 文件转换为单个输出
pandoc chapter1.md chapter2.md chapter3.md \
  -o full-book.pdf \
  --pdf-engine=xelatex \
  --toc -N

# 使用文件列表（适合文件数量多的场景）
ls chapters/*.md | sort | xargs pandoc \
  -o full-book.docx \
  --reference-doc=template.docx \
  --toc

# 指定分隔符（每个文件之间强制分页）
pandoc --file-scope chapter*.md \
  -o combined.pdf \
  --pdf-engine=xelatex
```

---

### 6.4 模板工程：自定义 HTML 模板

```bash
# 导出内置 HTML5 模板
pandoc -D html5 > my-template.html5
```

模板片段示例（展示 Pandoc 模板语法）：

```html
<!-- my-template.html5（片段）-->
<!DOCTYPE html>
<html lang="$lang$">
<head>
  <meta charset="utf-8">
  <title>$title$</title>
  $if(css)$
  $for(css)$
  <link rel="stylesheet" href="$css$">
  $endfor$
  $endif$
  $if(mathjax)$
  <script src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js"></script>
  $endif$
</head>
<body>
  $if(toc)$
  <nav id="TOC">$table-of-contents$</nav>
  $endif$
  <main>$body$</main>
  <footer>
    $if(date)$<p>最后更新：$date$</p>$endif$
  </footer>
</body>
</html>
```

```bash
# 使用自定义 HTML 模板
pandoc input.md -o output.html \
  --template=my-template.html5 \
  -c styles.css \
  --mathjax
```

---

## 7. 快速参考：参数对照表

### 7.1 全局通用参数

| 参数 | 说明 | 示例 |
|------|------|------|
| `-f FORMAT` / `--from` | 指定输入格式 | `-f markdown+raw_tex` |
| `-t FORMAT` / `--to` | 指定输出格式 | `-t latex` |
| `-o FILE` / `--output` | 输出文件路径 | `-o output.pdf` |
| `-s` / `--standalone` | 生成完整独立文档 | `-s` |
| `-N` / `--number-sections` | 标题自动编号 | `-N` |
| `--toc` | 生成目录 | `--toc` |
| `--toc-depth=N` | 目录深度 | `--toc-depth=3` |
| `-V KEY=VAL` | 注入模板变量 | `-V mainfont="Arial"` |
| `--template=FILE` | 使用自定义模板 | `--template=my.tex` |
| `--filter=PROG` | 使用外部过滤器 | `--filter pandoc-crossref` |
| `--lua-filter=FILE` | 使用 Lua 过滤器 | `--lua-filter=fix.lua` |
| `--metadata=KEY:VAL` | 命令行注入元数据 | `--metadata=lang:zh` |
| `--resource-path=PATH` | 资源文件搜索路径 | `--resource-path=.:./img` |
| `--data-dir=DIR` | 覆盖 Data Directory | `--data-dir=./pandoc-data` |
| `--verbose` | 输出详细调试信息 | `--verbose` |
| `--log=FILE` | 将日志写入文件 | `--log=pandoc.log` |

---

### 7.2 格式专属参数

| 目标格式 | 参数 | 说明 |
|---------|------|------|
| Word | `--reference-doc=FILE` | 指定样式模板 |
| Word | `--track-changes=accept/reject/all` | 处理修订标记 |
| LaTeX/PDF | `--pdf-engine=xelatex/pdflatex/lualatex` | 指定 PDF 引擎 |
| LaTeX/PDF | `-V documentclass=ctexart` | 指定文档类 |
| HTML | `-c FILE` / `--css=FILE` | 链接 CSS 样式表 |
| HTML | `--mathjax` / `--katex` | 数学公式渲染方式 |
| HTML | `--embed-resources` | 将所有资源内联（生成单文件 HTML） |
| HTML | `--self-contained` | 旧版 `--embed-resources`（已废弃） |
| 所有 | `--highlight-style=STYLE` | 代码高亮主题 |
| 引用 | `--bibliography=FILE` | 指定文献数据库 |
| 引用 | `--csl=FILE` | 指定引用样式 |
| 引用 | `--citeproc` | 启用文献处理器 |

---

### 7.3 常用转换命令速查

```bash
# ── Markdown → PDF（中文学术）
pandoc input.md -o output.pdf \
  --pdf-engine=xelatex -V documentclass=ctexart \
  --toc -N --citeproc --bibliography=refs.bib

# ── Markdown → Word（公司模板）
pandoc input.md -o output.docx \
  --reference-doc=company.docx --toc -N

# ── Markdown → HTML（学术网页）
pandoc input.md -o output.html \
  -s --mathjax --toc -N -c academic.css

# ── LaTeX → Word（论文交付）
pandoc paper.tex -o paper.docx \
  --reference-doc=academic.docx

# ── LaTeX → HTML（论文在线版）
pandoc paper.tex -o paper.html \
  -s --mathjax --toc -N

# ── Word → Markdown（逆向工程）
pandoc input.docx -o output.md \
  --extract-media=./media --track-changes=accept

# ── 多文件合并 → PDF
pandoc ch1.md ch2.md ch3.md -o book.pdf \
  --pdf-engine=xelatex -V documentclass=ctexbook \
  --toc -N

# ── 导出并自定义模板
pandoc -D latex > custom.tex   # LaTeX
pandoc -D html5 > custom.html5 # HTML
pandoc --print-default-data-file reference.docx > custom.docx  # Word
```

---

> **延伸阅读**
> - 官方文档：https://pandoc.org/MANUAL.html
> - Pandoc 模板语法：https://pandoc.org/MANUAL.html#templates
> - pandoc-crossref 文档：https://lierdakil.github.io/pandoc-crossref/
> - CSL 样式库（含中文国标 GB/T 7714）：https://www.zotero.org/styles
