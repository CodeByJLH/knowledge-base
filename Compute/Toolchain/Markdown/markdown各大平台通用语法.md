# 一、Markdown 简介

## 1.1 什么是 Markdown？

Markdown 是一种**轻量级标记语言**，由 John Gruber 于 2004 年创建。它允许你使用纯文本格式编写文档，然后通过渲染器转换为结构化的 HTML 页面或富文本格式。

与 Microsoft Word 等"所见即所得"编辑器不同，Markdown 的核心设计理念是：

> **易读易写（Readable and Writable）**
> 
> 即便是未经渲染的原始 Markdown 文本，也应该清晰可读、结构直观。

## 1.2 常见应用场景

| 场景 | 说明 |
|------|------|
| 技术文档 | 软件说明书、API 文档、Wiki |
| 笔记工具 | Obsidian、Notion、语雀等 |
| GitHub README | 项目主页说明文件 |
| 博客写作 | Jekyll、Hugo 等静态博客 |
| 即时通讯 | Slack、Discord 支持部分 Markdown |

## 1.3 语法分类说明

Markdown 语法分为两类：

- **基础语法（CommonMark）**：几乎所有平台都支持，是标准核心。
- **扩展语法（GFM 等）**：由 GitHub 等平台扩展，部分平台支持，本教程会在使用时特别标注。

---

# 二、基础语法

## 2.1 标题

Markdown 使用 `#` 号表示标题，`#` 的数量对应标题级别（1～6 级）。

**代码：**

```markdown
# 一级标题
## 二级标题
### 三级标题
#### 四级标题
##### 五级标题
###### 六级标题
```

**效果说明：** 字号依次减小，一级标题最大，六级标题最小。

> ⚠️ **注意：** `#` 号后面必须有一个空格，`#标题` 在许多渲染器中不生效。标题层级应从一级开始，不建议跳级使用（如直接从 `##` 跳到 `####`）。

---

## 2.2 段落与换行

**段落**：两段文字之间用**空行**分隔，即可形成两个独立段落。

**软换行**（同一段落内换行）：在行末加 **2 个空格** 后回车，或直接使用 `<br>` 标签。

**代码：**

```markdown
这是第一段，内容在这里结束。

这是第二段，两段之间有空行分隔。

这一行末尾有两个空格  
所以这里是同一段落内的换行。
```

**效果说明：**
- 空行分隔 → 产生新段落（有明显间距）
- 末尾两空格 + 换行 → 软换行（间距较小，属于同一段落）

> 💡 **小贴士：** 大多数渲染器中，单纯的回车（不加空行）会被解析为同一行，不会产生换行效果。

---

## 2.3 加粗、斜体与组合

| 效果 | 语法 | 示例代码 |
|------|------|----------|
| 斜体 | `*文字*` 或 `_文字_` | `*Hello*` |
| 加粗 | `**文字**` 或 `__文字__` | `**Hello**` |
| 加粗斜体 | `***文字***` | `***Hello***` |

**代码：**

```markdown
这是 *斜体文字*，也可以写成 _斜体文字_。

这是 **加粗文字**，也可以写成 __加粗文字__。

这是 ***加粗斜体***，三个星号包裹。

可以 **混合 *嵌套* 使用**。
```

> ⚠️ **注意：** 下划线 `_` 在单词中间使用可能不生效（如 `some_variable_name`），建议正文强调一律使用 `*` 号。

---

## 2.4 列表

### 无序列表

使用 `-`、`*` 或 `+` 开头，后接空格：

```markdown
- 苹果
- 香蕉
- 橘子

* 也可以用星号
* 作为无序列表

+ 加号同样有效
```

### 有序列表

使用数字加 `.` 开头：

```markdown
1. 第一步：安装软件
2. 第二步：配置环境
3. 第三步：运行程序
```

> 💡 实际上，有序列表的数字不必连续，渲染器会自动重新排序。`1. 1. 1.` 也会渲染为 1、2、3。

### 嵌套列表

子列表使用**缩进**（推荐 2 或 4 个空格，保持一致）：

```markdown
- 水果
  - 苹果
  - 香蕉
    - 香蕉品种 A
    - 香蕉品种 B
- 蔬菜
  - 西红柿
  - 黄瓜

1. 主任务
   1. 子任务 A
   2. 子任务 B
2. 另一个主任务
```

---

## 2.5 链接

### 行内式链接

```markdown
[链接文字](URL "可选标题")

[访问 GitHub](https://github.com)
[访问 GitHub](https://github.com "GitHub 官网")
```

### 引用式链接

适合文档中多次引用同一链接，保持正文整洁：

```markdown
在正文中使用 [GitHub][github-link] 或 [OpenAI][openai-link]。

文档末尾统一定义：

[github-link]: https://github.com "GitHub"
[openai-link]: https://openai.com
```

引用标识符不区分大小写，可以是数字或文字。

### 自动链接

```markdown
<https://example.com>
<user@example.com>
```

渲染后自动变为可点击链接。

### 锚点链接（页内跳转）

Markdown 渲染后，每个标题会自动生成一个锚点 ID，可以直接跳转：

```markdown
[跳转到第二节](#二基础语法)

<!-- 锚点规则：标题文字全部小写，空格换连字符，去除特殊字符 -->
<!-- 中文标题通常保留中文，渲染器行为有差异 -->
```

---

## 2.6 图片

### 基本格式

```markdown
![替代文字](图片路径 "可选标题")

![项目 Logo](./images/logo.png)
![网络图片](https://example.com/image.jpg "图片标题")
```

### 带链接的图片（点击图片跳转）

```markdown
[![替代文字](图片路径)](跳转链接)

[![GitHub Logo](https://github.githubassets.com/images/modules/logos_page/GitHub-Mark.png)](https://github.com)
```

### 控制图片尺寸

标准 Markdown 不支持直接设置尺寸，需使用 HTML 标签：

```html
<img src="./images/logo.png" alt="Logo" width="200" height="100">
<img src="./images/logo.png" alt="Logo" width="50%">
```

---

## 2.7 引用块

使用 `>` 开头创建引用：

```markdown
> 这是一段引用文字。
> 
> 引用中可以包含多个段落。

> 一级引用
> > 二级嵌套引用
> > > 三级嵌套引用

> 引用中也支持其他语法：
> 
> - 列表项
> - **加粗**文字
> 
> ```python
> print("代码也可以在引用里")
> ```
```

---

## 2.8 分隔线

三个或以上的 `-`、`*` 或 `_`，单独成行：

```markdown
---

***

___

- - -

* * *
```

以上均可渲染为水平分隔线。

> ⚠️ **注意：** `---` 紧跟在文字下方时，会被解析为"二级标题"，而非分隔线。建议分隔线前后各留一空行。

---

## 2.9 代码

### 行内代码

用单个反引号包裹：

```markdown
使用 `print()` 函数输出内容。
变量名 `my_variable` 遵循命名规范。
```

如果代码本身含有反引号，用两个反引号包裹：

```markdown
`` 这里有 `反引号` 的代码 ``
```

### 围栏代码块

用三个反引号（` ``` `）包裹，并在开头标注语言类型以启用语法高亮：

````markdown
```python
def greet(name):
    print(f"Hello, {name}!")

greet("World")
```

```javascript
const sum = (a, b) => a + b;
console.log(sum(1, 2)); // 3
```

```bash
#!/bin/bash
echo "Hello, Shell!"
```

```json
{
  "name": "示例",
  "version": "1.0.0"
}
```
````

**常用语言标识：** `python`、`javascript`、`typescript`、`java`、`c`、`cpp`、`go`、`rust`、`bash`、`shell`、`sql`、`html`、`css`、`json`、`yaml`、`xml`、`markdown`

---

## 2.10 转义字符

使用反斜杠 `\` 转义 Markdown 特殊字符，使其按字面显示：

```markdown
\*这段文字不会变成斜体\*
\# 这不是标题
\[这不是链接\]
```

可转义的特殊字符包括：`\ ` `` ` `` `*` `_` `{}` `[]` `()` `#` `+` `-` `.` `!` `|`

---

# 三、扩展语法

> 以下语法属于扩展语法（主要基于 GitHub Flavored Markdown，GFM），大多数主流平台支持，但纯文本编辑器可能不支持，使用时请注意兼容性。

## 3.1 表格

```markdown
| 姓名 | 年龄 | 职业 |
|------|------|------|
| 张三 | 28 | 工程师 |
| 李四 | 32 | 设计师 |
| 王五 | 25 | 产品经理 |
```

**对齐方式：**

```markdown
| 左对齐 | 居中对齐 | 右对齐 |
|:-------|:--------:|-------:|
| 文字 | 文字 | 文字 |
| 较长的内容 | 内容 | 123.45 |
```

- `|:---|` → 左对齐（默认）
- `|:---:|` → 居中对齐
- `|---:|` → 右对齐

> 💡 **提示：** 表格内换行需使用 `<br>` 标签：
> 
> ```markdown
> | 多行内容 |
> |---------|
> | 第一行<br>第二行 |
> ```

---

## 3.2 任务列表

```markdown
- [x] 已完成的任务
- [x] 另一个已完成任务
- [ ] 未完成的任务
- [ ] 待办事项

1. [x] 有序任务列表也支持
2. [ ] 第二项
```

`[x]` 表示已完成（复选框打勾），`[ ]` 表示未完成。

---

## 3.3 脚注

```markdown
这是一段需要注释的文字[^1]，这里是另一个脚注[^note]。

[^1]: 这是第一个脚注的内容。
[^note]: 这是第二个脚注，可以用文字作为标识符。
```

脚注定义可以放在文档任意位置，渲染时会自动汇总到文档末尾。

---

## 3.4 删除线

```markdown
~~这段文字会显示删除线效果~~

原价 ~~¥299~~ 现价 **¥199**
```

---

## 3.5 Emoji 表情

**方法一：直接输入 Unicode Emoji**

```markdown
今天天气真好 ☀️ 心情也很愉快 😊
```

**方法二：使用简码（shortcode）**

部分平台（如 GitHub、Slack）支持：

```markdown
:smile: :thumbsup: :rocket: :warning: :bulb:
```

常用 Emoji 简码：

| 简码 | 效果 | 简码 | 效果 |
|------|------|------|------|
| `:smile:` | 😄 | `:warning:` | ⚠️ |
| `:thumbsup:` | 👍 | `:bulb:` | 💡 |
| `:rocket:` | 🚀 | `:fire:` | 🔥 |
| `:check_mark:` | ✅ | `:x:` | ❌ |

---

## 3.6 定义列表（部分平台支持）

```markdown
苹果
:   一种常见水果，富含维生素。

Markdown
:   一种轻量级标记语言。
:   由 John Gruber 于 2004 年创建。
```

> ⚠️ **兼容性：** 定义列表在 GitHub 上不支持，但在 Pandoc、kramdown 等渲染器中有效。

---

## 3.7 HTML 注释（隐藏内容）

```markdown
<!-- 这是注释，不会在渲染结果中显示 -->

正文内容在这里。

<!-- 
  多行注释
  可以这样写
-->
```

适合在文档中留下给作者自己的备注，不影响读者阅读。

---

# 四、高级进阶

## 4.1 数学公式（LaTeX）

> 需要渲染器支持。**支持的平台：** Typora、Obsidian、Jupyter Notebook、部分 GitHub 页面（需开启）、语雀、MathJax 渲染环境等。

### 行内公式

用单个 `$` 包裹：

```markdown
质能方程：$E = mc^2$

二次方程求根公式：$x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}$
```

渲染效果：质能方程 $E = mc^2$，其中 $c$ 为光速。

### 块级（独立）公式

用 `$$` 包裹，单独成段：

```markdown
$$
\sum_{i=1}^{n} i = \frac{n(n+1)}{2}
$$

$$
\begin{pmatrix}
a & b \\
c & d
\end{pmatrix}
\begin{pmatrix}
x \\
y
\end{pmatrix}
=
\begin{pmatrix}
ax + by \\
cx + dy
\end{pmatrix}
$$
```

### 常用 LaTeX 语法速查

| 效果 | LaTeX 代码 |
|------|-----------|
| 分数 | `\frac{分子}{分母}` |
| 上标 | `x^{2}` |
| 下标 | `x_{i}` |
| 根号 | `\sqrt{x}`、`\sqrt[n]{x}` |
| 求和 | `\sum_{i=1}^{n}` |
| 积分 | `\int_{0}^{\infty}` |
| 希腊字母 | `\alpha \beta \gamma \delta \pi \sigma` |
| 无穷 | `\infty` |
| 约等于 | `\approx` |
| 矩阵 | `\begin{pmatrix}...\end{pmatrix}` |

---

## 4.2 图表绘制（Mermaid）

> **支持的平台：** GitHub（README 及 Issues）、GitLab、Notion、语雀、Typora（部分版本）、Obsidian（需插件）等。

### 流程图（Flowchart）

````markdown
```mermaid
flowchart TD
    A[开始] --> B{判断条件}
    B -- 是 --> C[执行操作 A]
    B -- 否 --> D[执行操作 B]
    C --> E[结束]
    D --> E
```
````

**图示说明：**

- `TD` 表示从上到下（Top Down），也可用 `LR`（左到右）
- `[]` 表示矩形节点，`{}` 表示菱形（判断）节点，`()` 表示圆角矩形
- `-->` 表示箭头连线，`-- 文字 -->` 表示带标签的连线

### 时序图（Sequence Diagram）

````markdown
```mermaid
sequenceDiagram
    participant 用户
    participant 前端
    participant 后端
    participant 数据库

    用户->>前端: 输入登录信息
    前端->>后端: POST /api/login
    后端->>数据库: 查询用户记录
    数据库-->>后端: 返回用户数据
    后端-->>前端: 返回 JWT Token
    前端-->>用户: 登录成功，跳转首页
```
````

### 甘特图（Gantt Chart）

````markdown
```mermaid
gantt
    title 项目开发计划
    dateFormat  YYYY-MM-DD
    section 第一阶段
    需求分析     :done,    des1, 2024-01-01, 2024-01-07
    原型设计     :active,  des2, 2024-01-08, 2024-01-14
    section 第二阶段
    前端开发     :         dev1, 2024-01-15, 2024-01-28
    后端开发     :         dev2, 2024-01-15, 2024-02-05
    联调测试     :         test, 2024-02-06, 2024-02-12
```
````

### 其他支持的 Mermaid 图表类型

- **类图（classDiagram）**：描述面向对象结构
- **状态图（stateDiagram-v2）**：描述状态机
- **饼图（pie）**：展示占比数据
- **ER 图（erDiagram）**：数据库实体关系图
- **用户旅程图（journey）**：用户体验流程

---

## 4.3 HTML 原生标签

在大多数 Markdown 渲染器中，可以直接混用 HTML 标签：

### 键盘按键 `<kbd>`

```html
使用 <kbd>Ctrl</kbd> + <kbd>C</kbd> 复制，<kbd>Ctrl</kbd> + <kbd>V</kbd> 粘贴。

按 <kbd>Cmd</kbd> + <kbd>Shift</kbd> + <kbd>P</kbd> 打开命令面板。
```

渲染效果：使用 <kbd>Ctrl</kbd> + <kbd>C</kbd> 复制内容。

### 折叠块 `<details>`

```html
<details>
<summary>点击展开查看详细内容</summary>

这里是折叠起来的内容，点击标题后才会显示。

可以包含 **Markdown 语法**、代码块等内容。

```python
print("折叠块内的代码")
</details>
```

### 上标与下标

```html
水的化学式：H<sub>2</sub>O
二氧化碳：CO<sub>2</sub>

平方：x<sup>2</sup>
注释上标：正文内容<sup>[1]</sup>
```

渲染效果：H<sub>2</sub>O，x<sup>2</sup>

> **注意：** 部分 Markdown 扩展语法也支持 `~下标~` 和 `^上标^`（如 Pandoc），但兼容性不如 HTML 标签广泛。

### 文字高亮 `<mark>`

```html
这是<mark>高亮显示</mark>的文字，用于强调重要内容。
```

### 其他实用 HTML 标签

```html
<!-- 居中对齐（部分渲染器支持） -->
<p align="center">居中文字或图片</p>

<!-- 居中图片 -->
<p align="center">
  <img src="./logo.png" width="200" alt="Logo">
</p>

<!-- 换行 -->
第一行<br>第二行

<!-- 空格（不换行空格） -->
文字&nbsp;&nbsp;&nbsp;间距

<!-- 水平线 -->
<hr>
```

> ⚠️ **提醒：** HTML 标签在 GitHub README、Notion 等主流平台通常有效，但在纯文本编辑器（如 Windows 记事本）中会原样显示，不会渲染。

---

# 五、写作规范建议

良好的写作规范能让文档更专业、更易维护。以下是经过实践总结的最佳实践：

## 5.1 中英文之间加空格

```markdown
❌ 错误：使用Markdown编写文档非常方便。
✅ 正确：使用 Markdown 编写文档非常方便。

❌ 错误：这是一个README文件，用于介绍项目。
✅ 正确：这是一个 README 文件，用于介绍项目。
```

中英文之间保留一个空格，能明显提升可读性，这是中文技术写作的业界共识。数字与中文之间同理。

## 5.2 标点符号规范

```markdown
✅ 中文内容使用全角标点：，。！？；：""''（）
✅ 英文内容使用半角标点：, . ! ? ; : " ' ( )
✅ 中英混排时，跟随该句主语言使用对应标点

❌ 避免混用：这个功能非常好用, 推荐大家使用。
✅ 推荐写法：这个功能非常好用，推荐大家使用。
```

## 5.3 标题层级规范

```markdown
✅ 正确：从 H1 开始，逐级递进，不跳级
# H1 文章标题
## H2 章节标题
### H3 小节标题
#### H4 子小节（按需使用）

❌ 错误：跳级使用
# H1 标题
#### H4 标题（跳过了 H2、H3）
```

**建议：**
- 每篇文档只有一个 H1（文章大标题）
- H2 用于主要章节划分
- H3、H4 用于章节内细分
- 通常不建议超过 H4

## 5.4 文件命名规范

```
✅ 推荐：
my-project-readme.md
api-reference-v2.md
getting-started.md

❌ 避免：
My Project README.md    （含空格，大小写混乱）
API参考文档.md           （含中文，跨平台可能乱码）
doc1.md                 （无意义名称）
```

**规则：**
- 全部小写字母
- 单词间用连字符 `-` 分隔
- 文件名有明确含义
- 避免空格和中文（路径兼容性更好）

## 5.5 图片路径管理

推荐项目结构：

```
project/
├── README.md
├── docs/
│   ├── guide.md
│   └── api.md
└── assets/
    └── images/
        ├── logo.png
        └── screenshot.png
```

在 Markdown 中使用相对路径：

```markdown
<!-- 在 README.md 中引用 -->
![Logo](./assets/images/logo.png)

<!-- 在 docs/guide.md 中引用 -->
![截图](../assets/images/screenshot.png)
```

**建议：**
- 优先使用相对路径（项目可移植）
- 图片统一存放在 `assets/images/` 或 `images/` 目录
- 图片文件名同样遵循小写+连字符规范

## 5.6 链接风格选择

**行内式**（适合链接较少，简单文档）：

```markdown
请访问 [GitHub 官网](https://github.com) 了解更多。
```

**引用式**（适合链接较多，保持正文整洁）：

```markdown
请访问 [GitHub 官网][github] 了解更多，也可以查看 [官方文档][github-docs]。

[github]: https://github.com
[github-docs]: https://docs.github.com
```

---

# 六、常见问题与避坑指南

## ❓ 为什么换行不生效？

**原因：** 普通回车在 Markdown 中不产生换行，渲染器会将其视为同一行。

**解决方法：**

```markdown
方法 1：段落之间留空行（最推荐）

这是第一段。

这是第二段。

方法 2：行末加两个空格后换行（不明显，容易漏写）
这一行末尾有两个空格  
然后换行了。

方法 3：使用 HTML <br> 标签（最可靠）
这一行<br>然后换行了。
```

---

## ❓ 列表嵌套缩进混乱怎么办？

**原因：** 不同渲染器对缩进空格数要求不同（2 格或 4 格）。

**解决方法：** 选定一个缩进标准（推荐 **2 空格** 或 **4 空格**）并全文统一，**不要混用 Tab 和空格**。

```markdown
✅ 统一使用 2 个空格缩进：
- 一级
  - 二级
    - 三级

✅ 统一使用 4 个空格缩进：
- 一级
    - 二级
        - 三级
```

---

## ❓ 代码块的语言标识不生效？

**可能原因：**
1. 渲染器不支持该语言的语法高亮
2. 语言标识拼写错误（如 `Javascript` 应写 `javascript`，`C++` 应写 `cpp`）
3. 使用的是不支持语法高亮的平台

**解决：** 统一使用小写语言标识，参考第二节的语言列表。

---

## ❓ 表格中如何换行？

Markdown 表格不支持直接换行，需使用 HTML：

```markdown
| 项目 | 说明 |
|------|------|
| 特性 | 第一点<br>第二点<br>第三点 |
```

---

## ❓ `---` 变成了二级标题而不是分隔线？

**原因：** 紧跟在文字下方的 `---` 会被解析为"Setext 风格"的二级标题。

```markdown
❌ 这样会出错：
这是一段文字
---

✅ 正确做法：分隔线前后各留一空行：

这是一段文字

---

这是下一段文字
```

---

## ❓ 不同平台的兼容性差异

| 语法特性 | GitHub | 语雀 | Notion | Typora | Obsidian |
|---------|--------|------|--------|--------|---------|
| 基础语法 | ✅ | ✅ | ✅ | ✅ | ✅ |
| 表格 | ✅ | ✅ | ✅ | ✅ | ✅ |
| 任务列表 | ✅ | ✅ | ✅ | ✅ | ✅ |
| 脚注 | ✅ | ✅ | ❌ | ✅ | ✅ |
| 删除线 | ✅ | ✅ | ✅ | ✅ | ✅ |
| 数学公式 | ✅(部分) | ✅ | ✅ | ✅ | ✅(需插件) |
| Mermaid 图表 | ✅ | ✅ | ❌ | ✅(部分) | ✅(需插件) |
| HTML 标签 | ✅(部分) | ⚠️ | ❌ | ✅ | ✅ |
| 定义列表 | ❌ | ❌ | ❌ | ❌ | ❌ |

> ⚠️ 兼容性可能随平台版本更新而变化，以实际测试为准。

---

## ❓ 图片无法显示，怎么排查？

按以下顺序检查：

1. **路径是否正确**：相对路径从当前文件位置出发，`./` 表示当前目录，`../` 表示上级目录
2. **文件名大小写**：Linux/macOS 文件系统区分大小写，`Logo.png` ≠ `logo.png`
3. **文件格式是否支持**：推荐 PNG、JPG、WebP、GIF，避免使用 HEIC 等不通用格式
4. **网络图片是否可访问**：部分图床链接会过期或失效
5. **语法是否正确**：`![alt](路径)` 中方括号和圆括号不要缺少

---

## ❓ 特殊字符如何显示？

如果你需要显示 `*`、`#`、`[` 等 Markdown 特殊字符本身，使用反斜杠转义：

```markdown
\* 这不是斜体标记
\# 这不是标题
\[这不是链接开始\]
```

---

# 七、综合示例

以下是一份完整的 Markdown 项目 README 示例，综合运用了本教程中的多种语法：

---

````markdown
# 🚀 MyProject

一个基于 Python 的自动化数据处理工具，帮助团队提升数据清洗效率。

[![版本](https://img.shields.io/badge/version-1.0.0-blue)](https://github.com)
[![许可证](https://img.shields.io/badge/license-MIT-green)](./LICENSE)

---

## ✨ 功能特性

- [x] 支持 CSV / Excel / JSON 格式输入
- [x] 自动检测并清理空值、重复行
- [ ] 支持 SQL 数据库直接导入（开发中）
- [ ] 图形化界面（规划中）

---

## 📋 系统要求

| 依赖项 | 最低版本 | 推荐版本 |
|--------|----------|----------|
| Python | 3.8+ | 3.11+ |
| pandas | 1.3.0+ | 2.0.0+ |
| openpyxl | 3.0.0+ | 3.1.0+ |

---

## 🚀 快速开始

**第一步：克隆仓库**

```bash
git clone https://github.com/username/myproject.git
cd myproject
```

**第二步：安装依赖**

```bash
pip install -r requirements.txt
```

**第三步：运行示例**

```python
from myproject import DataCleaner

cleaner = DataCleaner("data/input.csv")
result = cleaner.clean()
result.to_csv("data/output.csv", index=False)
print(f"处理完成，共清理 {cleaner.removed_rows} 行数据。")
```

---

## 📁 目录结构

```
myproject/
├── myproject/       # 核心代码
│   ├── __init__.py
│   └── cleaner.py
├── tests/           # 测试用例
├── data/            # 示例数据
├── docs/            # 文档
├── requirements.txt
└── README.md
```

---

## 🔧 处理流程

```mermaid
flowchart LR
    A[读取文件] --> B{格式检测}
    B -- CSV --> C[CSV 解析器]
    B -- Excel --> D[Excel 解析器]
    C --> E[数据清洗]
    D --> E
    E --> F[输出结果]
```

---

## ❓ 常见问题

<details>
<summary>为什么处理速度很慢？</summary>

大文件处理时建议分批读取，可以使用 `chunk_size` 参数：

```python
cleaner = DataCleaner("data/large_file.csv", chunk_size=10000)
```

</details>

<details>
<summary>支持哪些编码格式？</summary>

默认使用 UTF-8 编码。如需指定编码，请使用 `encoding` 参数：

```python
cleaner = DataCleaner("data/gbk_file.csv", encoding="gbk")
```

</details>

---

## 📄 许可证

本项目基于 [MIT 许可证](./LICENSE) 开源。

---

> 如有问题，欢迎提交 [Issue](https://github.com/username/myproject/issues) 或发送邮件至 <contact@example.com>
````

---

# 附录：Markdown 语法速查表

## 基础语法

| 元素 | 语法 |
|------|------|
| H1 标题 | `# 标题` |
| H2 标题 | `## 标题` |
| 加粗 | `**文字**` |
| 斜体 | `*文字*` |
| 加粗斜体 | `***文字***` |
| 删除线 | `~~文字~~` |
| 行内代码 | `` `代码` `` |
| 代码块 | ` ```语言 ``` ` |
| 引用 | `> 引用文字` |
| 无序列表 | `- 项目` |
| 有序列表 | `1. 项目` |
| 任务列表 | `- [ ] 待办` |
| 行内链接 | `[文字](URL)` |
| 图片 | `![alt](路径)` |
| 分隔线 | `---` |
| 转义字符 | `\*` |

## HTML 增强标签

| 效果 | 代码 |
|------|------|
| 键盘按键 | `<kbd>Ctrl</kbd>` |
| 上标 | `x<sup>2</sup>` |
| 下标 | `H<sub>2</sub>O` |
| 高亮 | `<mark>文字</mark>` |
| 折叠块 | `<details><summary>标题</summary>内容</details>` |
| 换行 | `<br>` |
| 图片尺寸 | `<img src="..." width="200">` |

