# GitHub Flavored Markdown (GFM) 语法完全指南

> 本指南全面覆盖 GFM 的所有核心语法, 规范扩展以及 GitHub 平台的特有渲染功能.
> 标注 ![CommonMark] 的为通用标准语法, 标注 ![GFM] 的为 GitHub 扩展语法.

---

## 目录

1. [基础文本排版](#1-基础文本排版)
2. [列表与复杂嵌套](#2-列表与复杂嵌套)
3. [区块引用与 GitHub 警告节点](#3-区块引用与-github-警告节点)
4. [代码表示与语法高亮](#4-代码表示与语法高亮)
5. [表格的高级控制](#5-表格的高级控制)
6. [GitHub 特有自动链接与引用](#6-github-特有自动链接与引用)
7. [高级扩展: 数学公式与 Mermaid 图表](#7-高级扩展-数学公式与-mermaid-图表)
8. [HTML 子集, 转义与隐藏文本](#8-html-子集-转义与隐藏文本)

---

## 1. 基础文本排版

### 1.1 标题 (Headings) ![CommonMark]

#### 语法说明

GFM 支持两种标题写法: **ATX 风格** (使用 `#` 符号) 和 **Setext 风格** (使用底划线字符). ATX 风格更为通用和推荐.

**ATX 标题**: 在行首使用 1-6 个 `#` 符号, `#` 与标题文字之间必须有一个空格.

**Setext 标题**: 仅支持 H1 和 H2, 在文字下方用 `=` 或 `-` 组成的横线表示.

**GitHub 锚点 ID 规则**: GitHub 会为每个标题自动生成可跳转的锚点, 命名规则如下:
- 所有字母转换为**小写**
- 所有空格替换为**连字符 (`-`)**
- 剥离所有特殊字符 (如 `!`, `@`, `#`, `?`, `,`, `.` 等)
- 中文字符保留原样不做转换
- 重复标题会在末尾追加 `-1`, `-2` 以区分

#### 代码示例

```markdown
# H1 标题 (ATX 风格)
## H2 标题
### H3 标题
#### H4 标题
##### H5 标题
###### H6 标题

H1 标题 (Setext 风格)
=====================

H2 标题 (Setext 风格)
---------------------
```

#### 锚点 ID 示例

| 标题文本 | 生成的锚点 ID |
| :--- | :--- |
| `## Hello World` | `#hello-world` |
| `## My Section 1` | `#my-section-1` |
| `## C++ 教程` | `#c-教程` |
| `## API Reference (v2)` | `#api-reference-v2` |

跳转语法: `[跳转到 H2](#h2-标题)`

---

### 1.2 文本强调 (Emphasis) ![CommonMark] / ![GFM]

#### 语法说明

- **斜体**: 用单个 `*` 或 `_` 包裹文字. 注意: 在单词中间使用 `_` 不会触发斜体 (如 `foo_bar_baz`), 但 `*` 在任何位置均有效.
- **粗体**: 用双 `**` 或 `__` 包裹文字.
- **粗斜体**: 用三个 `***` 或 `___` 包裹文字.
- **删除线** (GFM 扩展): 用双 `~~` 包裹文字, CommonMark 不支持此语法.
- **嵌套规则**: 不同符号可以交叉嵌套, 但开合符号类型必须匹配.

#### 代码示例

```markdown
*这是斜体文字*
_这也是斜体文字_

**这是粗体文字**
__这也是粗体文字__

***这是粗斜体文字***
___这也是粗斜体文字___

~~这是删除线文字 (GFM 扩展)~~

**粗体中嵌套 _斜体_ 文字**
*斜体中嵌套 **粗体** 文字*

foo_bar_baz (下划线在单词内部不触发斜体)
foo *bar* baz (星号在任何位置均有效)
```

#### 渲染效果预览

> *斜体* | **粗体** | ***粗斜体*** | ~~删除线~~
>
> **粗体中嵌套 _斜体_ 文字**

---

### 1.3 换行与段落 (Paragraphs & Line Breaks) ![CommonMark] / ![GFM]

#### 语法说明

GFM 中有三种产生换行效果的方式:

1. **硬换行 (新段落)**: 在两段文字之间插入一个**空行**, 渲染为独立的 `<p>` 段落, 间距较大.
2. **软换行 (行内换行)**: 在行末添加**两个或以上空格**, 然后回车, 渲染为 `<br>` 标签, 在同一段落内换行.
3. **反斜杠换行**: 在行末使用 `\`, 效果与末尾双空格相同, 可读性更好.
4. **GFM 特殊处理**: 在 GitHub 的 Issue, PR 评论, Wiki 等编辑器中, 单个回车键即视为换行 (`<br>`). 但在 `.md` 文件 (如 README) 中, 单个回车**不会**产生换行, 仍遵循 CommonMark 规范.

#### 代码示例

```markdown
这是第一个段落.
这行文字与上一行之间只有一个回车, 在 .md 文件中会与上一行合并显示.

这是第二个段落 (上方有空行, 产生新段落).

这行末尾有两个空格  
所以这行在同一段落内另起一行显示.

这行末尾使用反斜杠\
所以这行也在同一段落内另起一行显示.
```

#### 渲染效果预览

> 这是第一个段落. 这行文字与上一行之间只有一个回车, 在 .md 文件中会与上一行合并显示.
>
> 这是第二个段落 (上方有空行, 产生新段落).
>
> 这行末尾有两个空格
> 所以这行在同一段落内另起一行显示.

---

## 2. 列表与复杂嵌套

### 2.1 无序列表 (Unordered Lists) ![CommonMark]

#### 语法说明

无序列表使用 `*`, `-`, 或 `+` 作为列表标记符, 标记符与内容之间需要一个空格. **同一列表内建议统一使用同一种标记符**, 混用可能在某些解析器中被视为独立列表. 嵌套列表通过**缩进 2 或 4 个空格**实现.

#### 代码示例

```markdown
- 一级列表项 A
- 一级列表项 B
  - 二级列表项 B1 (缩进 2 空格)
  - 二级列表项 B2
    - 三级列表项 B2a (缩进 4 空格)
    - 三级列表项 B2b
- 一级列表项 C

* 也可以使用星号
* 作为无序标记

+ 也可以使用加号
+ 作为无序标记
```

---

### 2.2 有序列表 (Ordered Lists) ![CommonMark]

#### 语法说明

有序列表使用 `数字.` 格式. **GitHub 渲染时会自动重新编号**, 因此列表中的数字实际值并不影响最终显示顺序, 但**第一个数字**决定列表的起始编号. 例如, 以 `3.` 开头的列表, 渲染后会从 3 开始计数.

#### 代码示例

```markdown
1. 第一项
2. 第二项
3. 第三项
   1. 嵌套有序列表项 (缩进 3 空格)
   2. 嵌套有序列表项
4. 第四项

3. 自定义起始编号为 3
1. 这里写 1, 但渲染为 4
1. 这里写 1, 但渲染为 5
```

#### 渲染效果预览 (起始编号)

> 3. 自定义起始编号为 3
> 4. 这里写 1, 但渲染为 4
> 5. 这里写 1, 但渲染为 5

---

### 2.3 任务列表 (Task Lists) ![GFM]

#### 语法说明

任务列表是 GFM 的独有扩展, 语法为在无序列表项后紧跟 `[ ]` (未完成) 或 `[x]` (已完成). 注意:
- 方括号内的字母不区分大小写 (`[X]` 与 `[x]` 等效).
- 在 GitHub 的 **Issue 和 PR 描述**中, 任务列表支持**动态点击勾选**, 且 GitHub 会在 Issue 列表中显示完成进度.
- 在静态 `.md` 文件 (如 README) 中, 复选框默认为 **disabled** 状态, 无法直接点击, 只能通过编辑源码修改.

#### 代码示例

```markdown
- [x] 已完成: 设计数据库 Schema
- [x] 已完成: 搭建项目骨架
- [ ] 未完成: 编写单元测试
- [ ] 未完成: 部署到生产环境
- [ ] 未完成: 编写用户文档

任务列表也支持嵌套:
- [x] 后端开发
  - [x] 用户认证模块
  - [x] API 接口开发
  - [ ] 性能优化
- [ ] 前端开发
  - [x] 页面原型设计
  - [ ] 组件开发
  - [ ] 联调测试
```

---

### 2.4 列表内嵌控制 (Embedding Content in Lists) ![CommonMark]

#### 语法说明

在不破坏列表层级的前提下, 可以在列表项内部插入额外内容, 规则如下:
- **嵌套段落**: 在列表项下方空一行, 内容缩进与列表内容对齐 (通常 2-4 个空格).
- **嵌套引用块**: 缩进后使用 `>`.
- **嵌套代码块**: 使用**围栏代码块** (` ``` `) 时缩进 4 个空格; 使用**缩进代码块**时需缩进 **8 个空格** (比普通列表内容多 4 格).

#### 代码示例

```markdown
1. 第一个列表项, 包含多个段落.

   这是第一项的第二段落. 注意这里缩进了 3 个空格 (与列表内容对齐).

   > 这是嵌套在列表内部的引用块.
   > 它也需要正确缩进.

2. 第二个列表项, 包含代码块.

   ```python
   # 嵌套在列表内的围栏代码块 (缩进 3 空格)
   def hello():
       print("Hello, World!")
   ```

3. 第三个列表项, 嵌套缩进代码块:

        # 这是缩进代码块 (8 个空格 = 列表缩进 4 + 代码缩进 4)
        echo "Hello"

4. 第四个列表项, 继续保持列表层级.
```

---

## 3. 区块引用与 GitHub 警告节点

### 3.1 标准引用 (Blockquotes) ![CommonMark]

#### 语法说明

使用 `>` 符号创建引用块. 多行引用只需在每行前加 `>`, 连续的带 `>` 的行会合并为一个引用块. 使用 `>>` 可以实现多层嵌套引用. 引用块内部可以包含其他 Markdown 元素.

#### 代码示例

```markdown
> 这是一段基础引用文字.
> 同一引用块中的第二行.

> 引用块中可以使用 **粗体**, *斜体* 等格式.
>
> 通过空的 `>` 行, 可以在同一引用块中分隔段落.

> 第一层引用
>
>> 第二层嵌套引用
>>
>>> 第三层深度嵌套

> 引用块末尾内嵌列表:
> - 引用中的列表项 1
> - 引用中的列表项 2
```

#### 渲染效果预览

> 这是一段基础引用文字.
> 同一引用块中的第二行.

> 第一层引用
>> 第二层嵌套引用
>>> 第三层深度嵌套

---

### 3.2 GitHub 官方警告节点 (GFM Alerts) ![GFM]

#### 语法说明

GitHub 原生支持五种高亮提示框 (Alerts), 语法是在引用块的**第一行**写特定的关键字标注. 这是 GFM 的独有扩展, 在其他平台可能不支持渲染, 会降级显示为普通引用块. **关键字严格区分大小写, 必须全部大写.**

五种类型:
- `[!NOTE]`: 蓝色, 用于补充说明信息.
- `[!TIP]`: 绿色, 用于最佳实践或建议.
- `[!IMPORTANT]`: 紫色, 用于重要信息.
- `[!WARNING]`: 黄色, 用于需要注意的警告.
- `[!CAUTION]`: 红色, 用于危险操作的强烈警告.

#### 代码示例

```markdown
> [!NOTE]
> 这是一个 NOTE 提示框. 用于高亮用户在浏览文档时应该注意的信息, 即使在快速浏览时也应留意.

> [!TIP]
> 这是一个 TIP 提示框. 用于提供可选的、有助于用户更顺利完成任务的建议.

> [!IMPORTANT]
> 这是一个 IMPORTANT 提示框. 用于强调对用户实现目标至关重要的信息.

> [!WARNING]
> 这是一个 WARNING 提示框. 用于提醒用户某些操作存在潜在风险, 需要立即关注.

> [!CAUTION]
> 这是一个 CAUTION 提示框. 用于告知某些操作的负面后果, 以防用户不小心误操作.
```

#### 渲染效果预览 (文本模拟)

> **NOTE** 这是一个 NOTE 提示框. 用于高亮用户在浏览文档时应该注意的信息.

> **TIP** 这是一个 TIP 提示框. 用于提供可选的、有助于用户更顺利完成任务的建议.

> **IMPORTANT** 这是一个 IMPORTANT 提示框. 用于强调对用户实现目标至关重要的信息.

> **WARNING** 这是一个 WARNING 提示框. 用于提醒用户某些操作存在潜在风险.

> **CAUTION** 这是一个 CAUTION 提示框. 用于告知某些操作的负面后果.

---

## 4. 代码表示与语法高亮

### 4.1 行内代码 (Inline Code) ![CommonMark]

#### 语法说明

用单个反引号 `` ` `` 包裹文字, 渲染为等宽字体的行内代码片段.

**特殊情况: 在行内代码中包含反引号本身**: 需要使用**双反引号** ` `` ` 作为包裹符, 并在内容首尾各加一个空格, 该空格在渲染时会被消除.

#### 代码示例

```markdown
使用 `print()` 函数输出文字.

变量 `user_name` 存储了用户名.

使用双反引号包含单个反引号: `` ` ``

使用双反引号包含完整的行内代码含反引号: `` `code` ``
```

#### 渲染效果预览

> 使用 `print()` 函数输出文字.
>
> 使用双反引号包含单个反引号: `` ` ``
>
> 使用双反引号包含完整的行内代码含反引号: `` `code` ``

---

### 4.2 围栏代码块 (Fenced Code Blocks) ![CommonMark] / ![GFM]

#### 语法说明

使用三个反引号 ` ``` ` 或三个波浪线 `~~~` 作为代码块的开闭围栏. 在开围栏后紧跟语言标识符, GitHub 会对代码进行语法高亮渲染.

**重要规则**:
- 波浪线围栏内部可以包含反引号, 反之亦然.
- 围栏字符数必须匹配 (三个开, 三个关).
- 语言标识符不区分大小写.

#### 代码示例 (各语言高亮)

````markdown
```python
def fibonacci(n):
    a, b = 0, 1
    for _ in range(n):
        a, b = b, a + b
    return a
```

```javascript
const fetchData = async (url) => {
  const response = await fetch(url);
  return response.json();
};
```

```java
public class HelloWorld {
    public static void main(String[] args) {
        System.out.println("Hello, World!");
    }
}
```

```bash
#!/bin/bash
echo "当前目录: $(pwd)"
ls -la | grep "\.md$"
```

```json
{
  "name": "my-project",
  "version": "1.0.0",
  "dependencies": {
    "react": "^18.0.0"
  }
}
```

```sql
SELECT u.name, COUNT(o.id) AS order_count
FROM users u
LEFT JOIN orders o ON u.id = o.user_id
GROUP BY u.name
ORDER BY order_count DESC;
```

```yaml
name: CI/CD Pipeline
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
```

```markdown
# 这是 Markdown 代码块内的 Markdown 语法示例
**粗体** 和 *斜体* 在这里只是纯文本.
```

~~~markdown
使用波浪线围栏时, 内部可以直接使用三个反引号:
```
这段代码块使用反引号, 但被波浪线包裹
```
~~~
````

---

### 4.3 GitHub Diff 差异比对 (Diff Highlighting) ![GFM]

#### 语法说明

将语言标识符设置为 `diff`, GitHub 会以绿色高亮 `+` 开头的行 (新增), 红色高亮 `-` 开头的行 (删除). 这常用于展示代码的前后变化对比.

#### 代码示例

````markdown
```diff
- const API_URL = "http://localhost:3000";
+ const API_URL = "https://api.production.com";

  function getUser(id) {
-   return fetch(API_URL + "/user/" + id);
+   return fetch(`${API_URL}/users/${id}`);
  }
```
````

#### 渲染效果预览 (文本模拟)

```diff
- const API_URL = "http://localhost:3000";
+ const API_URL = "https://api.production.com";

  function getUser(id) {
-   return fetch(API_URL + "/user/" + id);
+   return fetch(`${API_URL}/users/${id}`);
  }
```

---

## 5. 表格的高级控制

### 5.1 基础表格与对齐 (GFM Tables) ![GFM]

#### 语法说明

表格是 GFM 的独有扩展. 使用 `|` 分隔列, 第二行的分隔符行定义列的对齐方式:
- `:---` 或 `---`: 左对齐 (默认)
- `:---:`: 居中对齐
- `---:`: 右对齐

**注意事项**:
- 首尾的 `|` 可以省略, 但建议保留以提高可读性.
- 每列的宽度不需要完全对齐, GFM 解析器会自动处理.
- 分隔符行的每格至少需要一个 `-`.

#### 代码示例

```markdown
| 左对齐列 | 居中对齐列 | 右对齐列 |
| :--- | :---: | ---: |
| 苹果 | 红色 | $1.20 |
| 香蕉 | 黄色 | $0.50 |
| 葡萄 | 紫色 | $3.80 |

不带首尾管道符的写法 (不推荐):
列 A | 列 B | 列 C
--- | --- | ---
内容 1 | 内容 2 | 内容 3
```

#### 渲染效果预览

| 左对齐列 | 居中对齐列 | 右对齐列 |
| :--- | :---: | ---: |
| 苹果 | 红色 | $1.20 |
| 香蕉 | 黄色 | $0.50 |
| 葡萄 | 紫色 | $3.80 |

---

### 5.2 表格内特殊字符 (Special Characters in Tables) ![GFM]

#### 语法说明

表格单元格内有两类特殊字符需要特殊处理:
- **管道符 `|`**: 使用反斜杠转义 `\|`, 否则会被解析为列分隔符.
- **换行**: 表格单元格内不支持直接回车换行, 需使用 HTML 标签 `<br>` 实现单元格内换行.

此外, 单元格内可以使用行内 Markdown 语法, 如粗体, 斜体, 行内代码, 链接等.

#### 代码示例

```markdown
| 功能 | 语法示例 | 说明 |
| :--- | :--- | :--- |
| 管道符转义 | `A \| B` | 使用反斜杠转义管道符 |
| 单元格换行 | 第一行<br>第二行 | 使用 HTML `<br>` 标签 |
| 粗体 | **重要内容** | 行内 Markdown 语法 |
| 行内代码 | `console.log()` | 反引号包裹 |
| 链接 | [GitHub](https://github.com) | 标准链接语法 |
| 多行内容示例 | 姓名: 张三<br>邮箱: zs@example.com<br>电话: 123-4567 | 使用多个 `<br>` |
```

#### 渲染效果预览

| 功能 | 语法示例 | 说明 |
| :--- | :--- | :--- |
| 管道符转义 | `A \| B` | 使用反斜杠转义管道符 |
| 单元格换行 | 第一行<br>第二行 | 使用 HTML `<br>` 标签 |
| 粗体 | **重要内容** | 行内 Markdown 语法 |
| 行内代码 | `console.log()` | 反引号包裹 |

---

## 6. GitHub 特有自动链接与引用

### 6.1 链接基础语法 (Links) ![CommonMark]

#### 语法说明

Markdown 提供多种链接写法:
- **行内链接**: `[链接文字](URL)` 或 `[链接文字](URL "悬浮标题")`.
- **引用链接**: 将 URL 定义在文档其他位置, 正文中用引用标识符.
- **自动链接**: 用尖括号 `<URL>` 或 `<email>` 包裹.

#### 代码示例

```markdown
[GitHub 官网](https://github.com)

[带悬浮标题的链接](https://github.com "GitHub - 全球最大的代码托管平台")

[引用链接示例][github-link]

[github-link]: https://github.com "GitHub"

<https://github.com>

<contact@example.com>
```

---

### 6.2 自动链接扩展 (Autolinks) ![GFM]

#### 语法说明

GFM 扩展了自动链接规则: 在文本中**不需要尖括号**, 直接书写标准格式的 URL (以 `http://`, `https://`, `ftp://` 开头) 或邮箱地址, GitHub 会自动将其解析为可点击的超链接.

#### 代码示例

```markdown
访问 https://github.com 获取更多信息.

发送邮件至 support@example.com 联系我们.

以下是无效的自动链接 (缺少协议头): www.github.com
```

---

### 6.3 GitHub 资源简写引用 (GitHub Shortcodes) ![GFM]

#### 语法说明

在 GitHub 平台的 Issue, PR, 评论, Commit 信息等**交互式上下文**中, 支持以下简写引用格式. **注意: 这些特性仅在 GitHub 平台内生效, 在本地渲染的 Markdown 中无效.**

#### 代码示例

```markdown
提及用户:
@octocat
@torvalds

引用当前仓库的 Issue 或 PR:
#42
#1337

引用其他仓库的 Issue 或 PR:
octocat/Hello-World#42
github/docs#12345

引用特定 Commit (使用 SHA 哈希值, 至少 7 位):
a1b2c3d
a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2

引用 Discussions (讨论区):
GH-1
GH-42

跨仓库 Commit 引用:
octocat/Hello-World@a1b2c3d
```

---

### 6.4 图片语法 (Images) ![CommonMark]

#### 语法说明

图片语法与链接类似, 在前面加感叹号 `!`. 也支持引用式写法. GitHub 还支持通过 URL 参数控制图片在暗色/亮色模式下的显示.

#### 代码示例

```markdown
行内图片:
![替代文字](https://github.githubassets.com/images/icons/emoji/octocat.png)

带悬浮标题的图片:
![GitHub Logo](https://github.githubassets.com/images/icons/emoji/octocat.png "GitHub 的吉祥物 Octocat")

引用式图片:
![Octocat][octocat-img]

[octocat-img]: https://github.githubassets.com/images/icons/emoji/octocat.png

暗色/亮色模式适配图片 (使用 HTML):
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="logo-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="logo-light.png">
  <img alt="项目 Logo" src="logo-light.png">
</picture>
```

---

## 7. 高级扩展: 数学公式与 Mermaid 图表

### 7.1 数学公式 (LaTeX Math Expressions) ![GFM]

#### 语法说明

GitHub 原生支持使用 LaTeX 语法渲染数学公式 (基于 MathJax 引擎):
- **行内公式**: 用单个美元符号 `$...$` 包裹, 公式与正文文字在同一行显示.
- **块级公式**: 用双美元符号 `$$...$$` 独占一行居中显示, 或使用 ` ```math ` 代码块.

**注意**: 此功能需要 GitHub 渲染器支持, 在纯文本编辑器或其他平台可能不渲染.

#### 代码示例

```markdown
行内公式示例:
质能方程: $E = mc^2$

爱因斯坦场方程: $G_{\mu\nu} + \Lambda g_{\mu\nu} = \frac{8\pi G}{c^4} T_{\mu\nu}$

块级公式示例 (双美元符号):

$$
\int_{-\infty}^{\infty} e^{-x^2} dx = \sqrt{\pi}
$$

$$
\frac{d}{dx}\left(\int_{a}^{x} f(t)\, dt\right) = f(x)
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

块级公式 (math 代码块写法):
```math
\sum_{i=1}^{n} i = \frac{n(n+1)}{2}
```
```

---

### 7.2 Mermaid 图表 (Mermaid Diagrams) ![GFM]

#### 语法说明

GitHub 原生支持在 Markdown 中嵌入 Mermaid 图表. 使用 ` ```mermaid ` 代码块包裹 Mermaid 语法, GitHub 会将其渲染为**矢量图形** (SVG). 支持的图表类型包括: 流程图 (Flowchart), 时序图 (Sequence Diagram), 类图 (Class Diagram), 甘特图 (Gantt Chart), 实体关系图 (ER Diagram), 状态图 (State Diagram) 等.

#### 代码示例 (流程图)

````markdown
```mermaid
flowchart TD
    A([开始]) --> B{用户是否已登录?}
    B -- 是 --> C[显示主页面]
    B -- 否 --> D[跳转登录页]
    D --> E[输入用户名和密码]
    E --> F{认证是否成功?}
    F -- 成功 --> G[生成 JWT Token]
    F -- 失败 --> H[显示错误信息]
    H --> E
    G --> C
    C --> I([结束])
```
````

#### 代码示例 (时序图)

````markdown
```mermaid
sequenceDiagram
    autonumber
    participant C as 客户端
    participant S as 服务器
    participant DB as 数据库

    C->>S: POST /login (用户名, 密码)
    S->>DB: 查询用户记录
    DB-->>S: 返回用户数据
    S->>S: 验证密码 Hash
    S-->>C: 200 OK (JWT Token)
    C->>S: GET /profile (Authorization: Bearer token)
    S-->>C: 200 OK (用户信息)
```
````

#### 代码示例 (甘特图)

````markdown
```mermaid
gantt
    title 项目开发计划
    dateFormat  YYYY-MM-DD
    section 需求阶段
    需求调研        :done, req1, 2024-01-01, 2024-01-07
    需求文档撰写    :done, req2, after req1, 5d
    section 开发阶段
    后端开发        :active, dev1, 2024-01-15, 2024-02-15
    前端开发        :dev2, 2024-01-20, 2024-02-20
    section 测试阶段
    集成测试        :test1, after dev1, 10d
    用户验收测试    :test2, after test1, 5d
```
````

---

## 8. HTML 子集, 转义与隐藏文本

### 8.1 反斜杠转义 (Backslash Escapes) ![CommonMark]

#### 语法说明

当需要在 Markdown 中显示具有特殊语法含义的字符时, 在其前面加反斜杠 `\` 进行转义. GFM 支持转义以下 12+ 个核心控制字符:

| 转义写法 | 显示字符 | 说明 |
| :--- | :---: | :--- |
| `\\` | `\` | 反斜杠本身 |
| `` \` `` | `` ` `` | 反引号 |
| `\*` | `*` | 星号 |
| `\_` | `_` | 下划线 |
| `\{` | `{` | 左花括号 |
| `\}` | `}` | 右花括号 |
| `\[` | `[` | 左方括号 |
| `\]` | `]` | 右方括号 |
| `\(` | `(` | 左圆括号 |
| `\)` | `)` | 右圆括号 |
| `\#` | `#` | 井号 |
| `\+` | `+` | 加号 |
| `\-` | `-` | 连字符 |
| `\.` | `.` | 英文句点 |
| `\!` | `!` | 感叹号 |
| `\|` | `\|` | 管道符 (表格内尤其重要) |
| `\~` | `~` | 波浪号 |
| `\>` | `>` | 大于号 |

#### 代码示例

```markdown
\*这段文字不会变成斜体\*

\# 这不是标题, 只是普通文字

\[这不是链接\](https://example.com)

1\. 这不是有序列表, 只是普通文字
```

---

### 8.2 HTML 实体字符 (HTML Entities) ![CommonMark]

#### 语法说明

GFM 支持 HTML 实体字符, 可以用实体名称或实体编号表示特殊字符.

#### 代码示例

```markdown
不换行空格: A&nbsp;B (渲染后 A 和 B 之间有一个不会折行的空格)

HTML 保留字符:
&amp; 渲染为 &
&lt; 渲染为 <
&gt; 渲染为 >
&quot; 渲染为 "
&apos; 渲染为 '

版权和商标符号:
&copy; 渲染为 ©
&reg; 渲染为 ®
&trade; 渲染为 ™

特殊标点:
&mdash; 渲染为 — (破折号)
&ndash; 渲染为 – (连接号)
&hellip; 渲染为 … (省略号)

数字编码 (以 π 为例):
&#960; 渲染为 π
&#x3C0; 渲染为 π (十六进制)
```

#### 渲染效果预览

> `&amp;` → & | `&lt;` → < | `&gt;` → > | `&copy;` → © | `&mdash;` → — | `&hellip;` → …

---

### 8.3 折叠面板 (Collapsible Sections) ![GFM]

#### 语法说明

使用 HTML 的 `<details>` 和 `<summary>` 标签, 可以在 GitHub 渲染的 Markdown 中创建可展开/折叠的内容区域. 这在以下场景非常实用:
- 折叠冗长的代码示例
- 隐藏可选的详细信息
- 在 FAQ 文档中折叠答案

**重要注意事项**: `<summary>` 和 `</details>` 标签前后需要**空一行**, 才能让内部的 Markdown 语法正常渲染.

#### 代码示例

```markdown
<details>
<summary>点击展开: 查看完整配置示例</summary>

这里是折叠面板内部的内容, 支持完整的 Markdown 语法.

```json
{
  "server": {
    "host": "0.0.0.0",
    "port": 8080,
    "debug": false
  },
  "database": {
    "url": "postgresql://localhost:5432/mydb",
    "pool_size": 10
  }
}
```

- 支持列表
- **支持粗体**
- 支持其他所有 Markdown 元素

</details>

<details open>
<summary>默认展开的面板 (使用 open 属性)</summary>

这个面板默认是展开状态.

</details>
```

---

### 8.4 注释与隐藏文本 (HTML Comments) ![CommonMark]

#### 语法说明

使用 HTML 注释语法 `<!-- 注释内容 -->` 可以在 Markdown 源码中添加**不会在渲染页面中显示**的内容. 这常用于:
- 给其他协作者留下编辑备注
- 临时注释掉某段内容
- 在文档中添加元信息或 TODO 标记

**注意**: HTML 注释在 GitHub 渲染后**完全不可见**, 但查看源码时可以看到. 因此不要在注释中放置敏感信息.

#### 代码示例

```markdown
这段文字是可见的.

<!-- 这是一段注释, 渲染后不会显示. 协作者可以在源码中看到这里. -->

<!-- 
  TODO: 这里需要补充更多内容
  FIXME: 下方的示例代码需要更新
  注意: 本节内容由 @username 负责维护
-->

这段文字也是可见的.

<!-- 临时注释掉以下内容:
## 草稿章节

这个章节还没有写完, 暂时隐藏.
-->
```

---

### 8.5 键盘文本渲染 (Keyboard Text) ![GFM]

#### 语法说明

使用 HTML `<kbd>` 标签可以将文字渲染为键盘按键样式 (灰色边框, 略带立体感). 这在技术文档中用于标注快捷键组合非常实用.

#### 代码示例

```markdown
保存文件: <kbd>Ctrl</kbd> + <kbd>S</kbd>

撤销操作: <kbd>Ctrl</kbd> + <kbd>Z</kbd>

全选: <kbd>Ctrl</kbd> + <kbd>A</kbd>

打开终端: <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd>

macOS 截图: <kbd>⌘ Command</kbd> + <kbd>⇧ Shift</kbd> + <kbd>3</kbd>

多按键组合: 先按 <kbd>Ctrl</kbd> + <kbd>K</kbd>, 再按 <kbd>Ctrl</kbd> + <kbd>V</kbd> 粘贴为纯文本.

VIM 退出: <kbd>Esc</kbd> 然后输入 <kbd>:</kbd><kbd>q</kbd><kbd>!</kbd>
```

#### 渲染效果预览

> 保存文件: <kbd>Ctrl</kbd> + <kbd>S</kbd>
>
> 撤销操作: <kbd>Ctrl</kbd> + <kbd>Z</kbd>
>
> 打开终端: <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd>

---

### 8.6 其他实用 HTML 标签 (Miscellaneous HTML Tags) ![GFM]

#### 语法说明

GFM 还支持一些其他 HTML 标签, 以下是常用的几个:

#### 代码示例

```markdown
上标与下标:
H<sub>2</sub>O (下标)
E = mc<sup>2</sup> (上标)
x<sub>i</sub><sup>2</sup> (下标和上标同时使用)

文本标注:
<mark>高亮显示的文字</mark>
<del>删除线文字 (HTML 版)</del>
<ins>下划线文字 (插入内容)</ins>

小字体:
<small>这是小字体文字, 常用于版权声明或脚注.</small>

居中对齐 (GitHub 支持):
<div align="center">

这段内容居中显示.

![居中图片](https://github.githubassets.com/images/icons/emoji/octocat.png)

</div>

右对齐:
<div align="right">

这段内容右对齐显示.

</div>
```

#### 渲染效果预览

> H<sub>2</sub>O | E = mc<sup>2</sup> | <mark>高亮文字</mark> | <kbd>Ctrl</kbd> + <kbd>C</kbd>

---

## 附录: GFM vs CommonMark 特性对照表

| 特性 | CommonMark | GFM |
| :--- | :---: | :---: |
| ATX 标题 (`#`) | ✅ | ✅ |
| Setext 标题 (底划线) | ✅ | ✅ |
| 斜体/粗体 | ✅ | ✅ |
| 删除线 (`~~`) | ❌ | ✅ |
| 有序/无序列表 | ✅ | ✅ |
| 任务列表 (`[ ]`) | ❌ | ✅ |
| 围栏代码块 | ✅ | ✅ |
| 语法高亮 | ❌ | ✅ |
| Diff 代码块 | ❌ | ✅ |
| 表格 | ❌ | ✅ |
| 标准引用块 | ✅ | ✅ |
| 警告节点 (`[!NOTE]`) | ❌ | ✅ |
| URL 自动链接 | 部分 | ✅ |
| `@username` 提及 | ❌ | ✅ |
| `#123` Issue 引用 | ❌ | ✅ |
| 数学公式 (`$...$`) | ❌ | ✅ |
| Mermaid 图表 | ❌ | ✅ |
| 反斜杠转义 | ✅ | ✅ |
| HTML 实体 | ✅ | ✅ |
| `<details>` 折叠面板 | ❌ | ✅ |
| HTML 注释 | ✅ | ✅ |
| `<kbd>` 键盘标签 | ❌ | ✅ |

---

*本文档遵循 GitHub Flavored Markdown 规范编写, 可直接保存为 `README.md` 并上传至 GitHub 仓库使用.*
