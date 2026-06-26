# 1. grep - 高效过滤器

## 1.1 定位与原理

`grep`(**G**lobal **R**egular **E**xpression **P**rint)的核心职责只有一件事: **逐行扫描输入, 将匹配正则表达式的行输出**。

```
输入流 (stdin / 文件)
     │
     ▼
  [grep 引擎] ── 逐行读取 ──▶ 正则匹配？
                                 │
                    是 ◀─────────┤
                    │            │ 否
                    ▼            ▼
                 输出该行     静默丢弃
```

它不修改文件, 不做计算, 只做**过滤**。正因如此, 它是管道中天然的"守门员", 性能极高(底层由高度优化的 Boyer-Moore 算法驱动)。

---

## 1.2 核心参数详解

| 参数 | 全称 | 作用 | 典型场景 |
|------|------|------|----------|
| `-i` | `--ignore-case` | 忽略大小写匹配 | 搜索日志中不区分大小写的关键词 |
| `-v` | `--invert-match` | 反向匹配(输出**不**包含模式的行) | 过滤掉注释行、空行 |
| `-n` | `--line-number` | 在每行前显示行号 | 定位问题行 |
| `-c` | `--count` | 只输出匹配行的**数量** | 快速统计出现次数 |
| `-E` | `--extended-regexp` | 启用扩展正则(ERE), 支持 `+`, `?`, `\|`, `{}` | 复杂模式匹配, 等价于 `egrep` |
| `-r` / `-R` | `--recursive` | 递归搜索目录 | 在代码库中全局搜索 |
| `-l` | `--files-with-matches` | 只输出**文件名**, 不输出匹配内容 | 快速定位哪些文件含有关键词 |
| `-A n` | `--after-context` | 显示匹配行**之后** n 行 | 查看错误的后续影响 |
| `-B n` | `--before-context` | 显示匹配行**之前** n 行 | 查看错误发生的前置条件 |
| `-C n` | `--context` | 同时显示前后各 n 行(`-A n -B n` 的合并写法) | 查看错误上下文 |
| `-o` | `--only-matching` | 只输出**匹配的部分**, 而非整行 | 提取特定模式的字段 |
| `--color` | `--color=auto` | 高亮匹配内容 | 视觉调试 |

---

## 1.3 实战示例

### 示例一: 递归搜索目录中的关键词

```bash
# 在当前目录下所有 .py 文件中递归搜索 "import os"
# -r: 递归搜索  --include: 只搜索匹配的文件名
grep -r --include="*.py" "import os" ./src/

# 只列出包含该模式的文件名(不显示匹配内容), 适合大型项目
grep -rl --include="*.py" "import os" ./src/

# 统计每个文件中出现的次数(-c 与 -r 联用)
grep -rc --include="*.py" "import os" ./src/
```

### 示例二: 使用扩展正则匹配邮箱地址

```bash
# 从文件 users.txt 中提取所有邮箱地址
# -E: 启用扩展正则  -o: 只输出匹配部分
grep -Eo "[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}" users.txt

# 示例输出: 
# admin@example.com
# user.name+tag@sub.domain.org
```

> **正则解读**: 
> - `[a-zA-Z0-9._%+-]+` — 用户名部分, 允许字母、数字及特殊符号
> - `@` — 必须的 @ 符号
> - `[a-zA-Z0-9.-]+` — 域名主体
> - `\.[a-zA-Z]{2,}` — 顶级域名(至少 2 个字母)

### 示例三: 显示匹配行的上下文(-A, -B, -C)

```bash
# 在 Nginx 访问日志中查找 HTTP 500 错误, 并显示前后各 2 行上下文
grep -C 2 " 500 " /var/log/nginx/access.log

# 只看错误发生之前 3 行(排查触发原因)
grep -B 3 "FATAL" /var/log/app/application.log

# 只看错误发生之后 5 行(查看错误影响)
grep -A 5 "OutOfMemoryError" /var/log/app/application.log
```

### 示例四: 组合过滤(管道应用)

```bash
# 从进程列表中找到 nginx 进程, 排除 grep 自身
ps aux | grep "nginx" | grep -v "grep"

# 忽略大小写搜索, 并显示行号
grep -in "error" /var/log/syslog | head -20

# 同时匹配多个模式(-E 配合 | 操作符)
grep -E "ERROR|WARN|FATAL" /var/log/app/application.log
```

---

## 1.4 Cheat Sheet — grep 速查表

```
┌─────────────────────────────────────────────────────────────────┐
│                      grep 核心速查表                             │
├──────────────────────────┬──────────────────────────────────────┤
│ 命令                      │ 说明                                 │
├──────────────────────────┼──────────────────────────────────────┤
│ grep "pat" file          │ 基础匹配                              │
│ grep -i "pat" file       │ 忽略大小写                            │
│ grep -v "pat" file       │ 反向匹配(排除)                      │
│ grep -n "pat" file       │ 显示行号                              │
│ grep -c "pat" file       │ 统计匹配行数                          │
│ grep -E "p1|p2" file     │ 扩展正则(多模式)                    │
│ grep -o "pat" file       │ 只输出匹配内容                        │
│ grep -r "pat" dir/       │ 递归搜索目录                          │
│ grep -l "pat" dir/       │ 只列出匹配的文件名                    │
│ grep -A 3 "pat" file     │ 匹配行后 3 行                         │
│ grep -B 3 "pat" file     │ 匹配行前 3 行                         │
│ grep -C 3 "pat" file     │ 匹配行前后各 3 行                     │
│ grep -rn --include="*.log" "pat" ./ │ 递归搜索指定类型文件      │
└──────────────────────────┴──────────────────────────────────────┘
```

---

# 2. sed - 流编辑器与文本转换

## 2.1 定位与核心机制

`sed`(**S**tream **Ed**itor)是一个**非交互式行编辑器**。它的工作原理建立在两个核心概念之上: 

```
┌─────────────────────────────────────────────────────┐
│                    sed 执行模型                       │
│                                                       │
│  文件/stdin ──▶ 逐行读入 ──▶ [模式空间 Pattern Space]│
│                               │                       │
│                           执行脚本命令                │
│                               │                       │
│                ┌──────────────▼──────────────────┐   │
│                │  保持空间 Hold Space(持久缓存)  │   │
│                └──────────────────────────────────┘   │
│                               │                       │
│                           默认打印 ──▶ stdout         │
│                               │                       │
│                          读取下一行(循环)            │
└─────────────────────────────────────────────────────┘
```

- **模式空间(Pattern Space)**: 每次循环读入一行文本的工作区, sed 命令在此操作, 处理完毕后默认输出并清空。
- **保持空间(Hold Space)**: 一个持久性的辅助缓冲区, 可通过 `h/H/g/G` 等命令在多行间传递数据(高级用法)。

---

## 2.2 核心语法: 替换命令 `s`

替换是 sed 最常用的功能, 完整语法为: 

```
s/REGEXP/REPLACEMENT/[FLAGS]
```

| 变体 | 说明 | 示例 |
|------|------|------|
| `s/old/new/` | 替换每行**第一个**匹配 | `sed 's/foo/bar/'` |
| `s/old/new/g` | 替换每行**所有**匹配(global) | `sed 's/foo/bar/g'` |
| `s/old/new/2` | 替换每行**第 2 个**匹配 | `sed 's/foo/bar/2'` |
| `s/old/new/gi` | 全局替换 + 忽略大小写 | `sed 's/foo/bar/gi'` |
| `s/old/new/p` | 替换并**额外打印**被修改的行 | 配合 `-n` 只输出改动行 |
| `2s/old/new/` | 只在**第 2 行**执行替换 | `sed '2s/foo/bar/'` |
| `2,5s/old/new/` | 在**第 2 到 5 行**执行替换 | `sed '2,5s/foo/bar/'` |
| `/pat/s/old/new/` | 只在**匹配 pat 的行**执行替换 | `sed '/ERROR/s/old/new/'` |
| `s/\(group\)/\1/` | 使用**捕获组**反向引用 | `sed 's/\(hello\) world/\1 earth/'` |
| `s|/path|/new|g` | 使用 `\|` 作为**分隔符**(处理含 `/` 的路径时更清晰) | `sed 's|/usr/bin|/opt/bin|g'` |

> **替换中的特殊字符**: 
> - `&` — 代表整个匹配到的内容, 例如 `sed 's/[0-9]*/[&]/'` 会用方括号包裹所有数字。
> - `\n` — 在 replacement 中插入换行符(GNU sed)。

---

## 2.3 其他核心命令: `d` 删除与 `p` 打印

```bash
# d 命令: 删除匹配的行(匹配行不进入输出)
sed '/^#/d' config.ini           # 删除所有以 # 开头的注释行
sed '/^$/d' file.txt             # 删除所有空行
sed '3,7d' file.txt              # 删除第 3 到 7 行

# p 命令: 打印(通常配合 -n 使用以抑制默认输出)
sed -n '/ERROR/p' app.log        # 只打印包含 ERROR 的行(等价于 grep)
sed -n '5,10p' file.txt          # 只打印第 5 到 10 行(等价于 head/tail 组合)
sed -n '/START/,/END/p' file.txt # 打印 START 到 END 之间的所有行(区间打印)
```

---

## 2.4 避坑指南: `sed -i` 在 GNU/Linux 与 macOS/BSD 的差异

这是跨平台 Shell 脚本中**最常见的兼容性陷阱**之一。

| | GNU sed(Linux) | BSD sed(macOS) |
|---|---|---|
| **原地编辑(无备份)** | `sed -i 's/a/b/' file` | `sed -i '' 's/a/b/' file` |
| **原地编辑(带备份)** | `sed -i.bak 's/a/b/' file` | `sed -i .bak 's/a/b/' file`(注意空格) |
| **`-i` 后的参数** | `-i` 后的字符串是**可选的**备份后缀 | `-i` 后的字符串是**必须的**(空字符串 `''` 表示不备份) |

**跨平台兼容写法**(推荐): 

```bash
# 方法一: 始终提供备份后缀(两个平台均兼容)
sed -i.bak 's/old/new/g' file.txt
# Linux 和 macOS 都会创建 file.txt.bak 备份, 并修改 file.txt

# 方法二: 在脚本中检测系统类型
if [[ "$(uname)" == "Darwin" ]]; then
    sed -i '' 's/old/new/g' file.txt  # macOS
else
    sed -i 's/old/new/g' file.txt     # Linux
fi

# 方法三: macOS 上安装 GNU sed(推荐开发环境统一化)
# brew install gnu-sed
# 使用 gsed 替代 sed
gsed -i 's/old/new/g' file.txt
```

---

## 2.5 实战示例

### 示例一: 删除空行与注释行

```bash
# 删除所有空行(^$ 匹配开头紧接结尾的行)
sed '/^$/d' file.txt

# 删除所有空行和以 # 开头的注释行(多条件用 -e 或分号)
sed -e '/^$/d' -e '/^#/d' config.conf

# 等价的单条命令写法(使用 \| 的扩展正则, 需 GNU sed)
sed -E '/^$|^#/d' config.conf
```

### 示例二: 替换特定行范围内的内容

```bash
# 只将第 10 到 20 行中的 "debug" 替换为 "info"
sed '10,20s/debug/info/g' app.log

# 从匹配 [START] 的行到匹配 [END] 的行, 删除其中的空行
sed '/\[START\]/,/\[END\]/{/^$/d}' file.txt

# 在匹配 "version:" 的行中, 将版本号递增(结合 Shell 变量)
NEW_VER="2.1.0"
sed "s/^version:.*/version: ${NEW_VER}/" config.yaml
```

### 示例三: 多点编辑(`-e` 与脚本文件)

```bash
# 使用 -e 链接多个编辑指令(按顺序执行)
sed -e 's/ERROR/CRITICAL/g' \
    -e 's/WARN/WARNING/g'   \
    -e '/^DEBUG/d'           \
    app.log

# 更复杂的场景: 将脚本写入文件, 提升可维护性
cat > fix_log.sed << 'EOF'
# 将 ERROR 替换为 CRITICAL
s/ERROR/CRITICAL/g
# 删除 DEBUG 行
/^DEBUG/d
# 在每个 CRITICAL 行前添加分隔线
/CRITICAL/i\----------------------------------------
EOF

sed -f fix_log.sed app.log
```

### 示例四: 在行前/后插入内容

```bash
# i\ 在匹配行之前插入一行
sed '/^server {/i\# Auto-generated config' nginx.conf

# a\ 在匹配行之后追加一行
sed '/listen 80;/a\    listen 443 ssl;' nginx.conf

# 在文件末尾追加内容
sed '$a\# End of configuration' config.conf
```

---

## 2.6 Cheat Sheet — sed 速查表

```
┌──────────────────────────────────────────────────────────────────┐
│                       sed 核心速查表                              │
├───────────────────────────────┬──────────────────────────────────┤
│ 命令                           │ 说明                             │
├───────────────────────────────┼──────────────────────────────────┤
│ sed 's/old/new/' file         │ 替换每行第一个匹配                │
│ sed 's/old/new/g' file        │ 全局替换                          │
│ sed 's/old/new/gi' file       │ 全局替换(忽略大小写)            │
│ sed -n 's/old/new/p' file     │ 只输出被修改的行                  │
│ sed '2s/old/new/' file        │ 只替换第 2 行                     │
│ sed '2,5s/old/new/' file      │ 替换第 2 到 5 行                  │
│ sed '/pat/s/old/new/' file    │ 只替换匹配 pat 的行               │
│ sed '/^$/d' file              │ 删除空行                          │
│ sed '/^#/d' file              │ 删除注释行                        │
│ sed -n '5,10p' file           │ 打印第 5 到 10 行                 │
│ sed -n '/START/,/END/p' file  │ 打印区间内的行                    │
│ sed -i.bak 's/a/b/' file      │ 原地编辑(带备份, 跨平台兼容)    │
│ sed -e 'cmd1' -e 'cmd2' file  │ 多指令编辑                        │
│ sed -f script.sed file        │ 从脚本文件读取指令                │
│ sed '/pat/i\text' file        │ 在匹配行前插入文本                │
│ sed '/pat/a\text' file        │ 在匹配行后追加文本                │
└───────────────────────────────┴──────────────────────────────────┘
```

---

# 3. awk - 文本分析与报告生成语言

## 3.1 定位: 一门编程语言

`awk` 不仅仅是工具, 它是一门**完整的领域特定编程语言**(DSL), 由 Aho、Weinberger、Kernighan 三位计算机科学家共同设计(名字取自三人姓氏首字母)。

它的核心能力是**列(字段)处理**: 将每行自动按分隔符切分为字段, 结合丰富的内置变量、控制流、函数与关联数组, 可以直接在命令行完成过去需要 Python/Perl 才能完成的数据处理任务。

```
输入行: "John  25  Engineer  80000"
         │     │      │        │
        $1    $2     $3       $4         ← 字段变量
        ↑
   $0 = 整行内容
```

---

## 3.2 程序生命周期: BEGIN / BODY / END

```
awk '
  BEGIN {
    # 初始化阶段: 程序开始前执行一次
    # 用途: 初始化变量、打印表头、设置 FS
  }

  /pattern/ {
    # 主体阶段: 对每一行, 检查 pattern 是否匹配
    # 若匹配(或没有 pattern), 则执行 action
    # 用途: 字段提取、条件处理、计算累加
  }

  END {
    # 收尾阶段: 所有行处理完毕后执行一次
    # 用途: 打印汇总结果、报告统计数据
  }
' input_file
```

三个块均为**可选**: 可以只有 `BEGIN`, 只有 `END`, 或只有主体模式块。

---

## 3.3 内置变量详解

| 变量 | 含义 | 示例值(对于行 `"Alice 30 Engineer"`) |
|------|------|--------------------------------------|
| `$0` | **整行**内容 | `"Alice 30 Engineer"` |
| `$1` | 第 1 个字段 | `"Alice"` |
| `$2` | 第 2 个字段 | `"30"` |
| `$NF` | **最后一个**字段(NF = Number of Fields) | `"Engineer"` |
| `$(NF-1)` | 倒数第二个字段 | `"30"` |
| `NR` | 当前行号(Number of Record, 全局累计) | `1`, `2`, `3`... |
| `NF` | 当前行的字段总数 | `3` |
| `FS` | 输入字段分隔符(默认: 空白字符) | `" "` 或 `","` |
| `OFS` | 输出字段分隔符(默认: 空格) | 重建 `$0` 时使用 |
| `RS` | 输入记录分隔符(默认: 换行符) | 可设为 `""` 实现段落模式 |
| `ORS` | 输出记录分隔符(默认: 换行符) | — |
| `FILENAME` | 当前处理的文件名 | `"data.csv"` |
| `FNR` | 当前文件内的行号(多文件时从 1 重置) | `1`, `2`, `3`... |

---

## 3.4 实战示例

### 示例一: 按条件筛选列

```bash
# 打印 /etc/passwd 的用户名(第1列)和 shell(第7列)
# -F: 指定字段分隔符
awk -F: '{print $1, $7}' /etc/passwd

# 只打印 UID(第3列)大于 1000 的普通用户(条件筛选)
awk -F: '$3 >= 1000 {print $1, $3, $7}' /etc/passwd

# 打印第 2 列大于 50 的所有行, 并格式化输出(printf)
awk '$2 > 50 {printf "Name: %-10s Age: %d\n", $1, $2}' employees.txt

# 使用 OFS 重组字段输出, 以逗号分隔
awk 'BEGIN{OFS=","} {print $1,$3,$5}' data.txt
```

### 示例二: 在 END 块中进行数值计算

```bash
# 统计 Nginx 访问日志中所有请求的传输字节总量
# 日志格式示例: 127.0.0.1 - - [日期] "GET /path" 200 1234
awk '{total += $NF} END {print "Total bytes:", total}' access.log

# 计算 CSV 文件中第 3 列(薪资)的总和、平均值、最大值
awk -F',' '
  NR > 1 {          # 跳过表头行
    sum  += $3
    count++
    if ($3 > max) max = $3
  }
  END {
    printf "总计: %d\n平均: %.2f\n最大: %d\n", sum, sum/count, max
  }
' salary.csv
```

### 示例三: 使用关联数组统计词频

```bash
# 统计文本文件中每个单词出现的频率, 并按频率降序输出
awk '
  {
    # 将每行按空白字符分割为单词, 逐个统计
    for (i = 1; i <= NF; i++) {
      word = tolower($i)          # 统一转为小写
      gsub(/[^a-z]/, "", word)    # 去除非字母字符(标点等)
      if (word != "") freq[word]++
    }
  }
  END {
    # 将关联数组输出, 交给 sort 排序
    for (w in freq) {
      print freq[w], w
    }
  }
' article.txt | sort -rn | head -20
# sort -rn: 按数字降序排序
# head -20: 只显示频率最高的前 20 个词
```

### 示例四(高级): 用 FS 处理 JSON 字符串

> **场景**: 在没有 `jq` 工具的环境中, 用 awk 从简单 JSON 行(NDJSON/JSON Lines 格式)中提取字段。

```bash
# 输入文件 events.json(每行一个 JSON 对象): 
# {"timestamp":"2024-01-15T10:23:01","level":"ERROR","code":"E5001","msg":"disk full"}
# {"timestamp":"2024-01-15T10:23:02","level":"INFO","code":"I1001","msg":"service started"}
# {"timestamp":"2024-01-15T10:23:03","level":"ERROR","code":"E5002","msg":"oom killed"}

# 技巧: 将 FS 设置为正则表达式, 同时匹配多种分隔符
# 这里用 FS 匹配 `":"` 或 `","` 来分割 JSON 键值对
awk '
  BEGIN {
    FS = "[:,]"   # 以冒号或逗号作为字段分隔符
  }
  /ERROR/ {
    # 分割后字段布局(以第一行为例): 
    # $1={"timestamp"  $2="2024-01-15T10:23:01"  $3="level"  $4="ERROR"
    # $5="code"        $6="E5001"                 $7="msg"    $8="disk full"}

    # 清理字段中的引号(gsub 全局替换)
    gsub(/"/, "", $2)   # 时间戳字段去引号
    gsub(/"/, "", $6)   # 错误码字段去引号
    gsub(/"/, "", $8)   # 消息字段去引号
    gsub(/}/, "", $8)   # 消息字段去尾括号

    printf "[%s] CODE=%-8s MSG=%s\n", $2, $6, $8
  }
' events.json

# 输出: 
# [2024-01-15T10:23:01] CODE=E5001    MSG=disk full
# [2024-01-15T10:23:03] CODE=E5002    MSG=oom killed
```

> **进阶说明**: 
> - `FS` 支持完整的正则表达式, `FS = "[ \t,:|]+"` 可同时匹配空格、Tab、逗号、冒号、竖线等任意多个分隔符组合。
> - 对于嵌套 JSON 或生产环境, 推荐使用专用工具 `jq`。此技巧适用于轻量脚本或受限环境。

---

## 3.5 Cheat Sheet — awk 速查表

```
┌──────────────────────────────────────────────────────────────────────┐
│                         awk 核心速查表                                │
├────────────────────────────────────┬─────────────────────────────────┤
│ 命令                                │ 说明                            │
├────────────────────────────────────┼─────────────────────────────────┤
│ awk '{print $1}' file              │ 打印第 1 列                      │
│ awk '{print $NF}' file             │ 打印最后一列                     │
│ awk '{print NR, $0}' file          │ 打印行号和整行                   │
│ awk -F: '{print $1}' file          │ 以 : 为分隔符                   │
│ awk 'NR==5' file                   │ 打印第 5 行                      │
│ awk 'NR>=5 && NR<=10' file         │ 打印第 5 到 10 行                │
│ awk '$2 > 100' file                │ 按列值过滤行                     │
│ awk '/pattern/' file               │ 正则匹配过滤(同 grep)          │
│ awk '{sum+=$3} END{print sum}'     │ 累加第 3 列求和                  │
│ awk 'BEGIN{OFS=","}{print $1,$2}'  │ 指定输出分隔符                   │
│ awk 'BEGIN{FS=",";OFS="|"}{...}'   │ 同时指定输入和输出分隔符         │
│ awk '{a[$1]++} END{for(k in a)..}' │ 关联数组统计                     │
│ awk 'FNR==1{print FILENAME}'       │ 打印每个文件的文件名             │
│ awk '{gsub(/old/,"new"); print}'   │ 全局替换(类似 sed)             │
│ awk '{print toupper($0)}'          │ 转大写                           │
│ awk 'length($0) > 80'              │ 过滤超过 80 字符的行             │
└────────────────────────────────────┴─────────────────────────────────┘
```

---

# 4. 三剑客大合体 - Pipeline Power

## 4.1 综合实战场景

**目标**: 从系统日志中过滤错误信息 → 提取时间与错误码字段 → 统计各错误码频率 → 输出美化报表

**模拟日志格式** (`/var/log/app/application.log`): 
```
2024-01-15 10:23:01 INFO  [auth]    User login successful uid=1001
2024-01-15 10:23:05 ERROR [disk]    Write failed errno=E5001 path=/data
2024-01-15 10:23:07 WARN  [net]     Connection slow latency=320ms
2024-01-15 10:23:09 ERROR [mem]     Allocation failed errno=E5002 pid=4821
2024-01-15 10:23:11 ERROR [disk]    Write failed errno=E5001 path=/tmp
2024-01-15 10:23:13 INFO  [auth]    User logout uid=1001
2024-01-15 10:23:15 ERROR [net]     Timeout errno=E5003 host=db-01
2024-01-15 10:23:17 ERROR [disk]    Read failed errno=E5001 path=/data
```

**完整管道命令与逐步拆解**: 

```bash
# ─── 步骤 1: grep ───────────────────────────────────────────────────────
# 只保留包含 "ERROR" 的行, 排除 DEBUG 和注释行
# -E: 扩展正则  -v: 反向过滤(排除)
grep -E "^[0-9]{4}-[0-9]{2}-[0-9]{2}.+ERROR" /var/log/app/application.log \
  | grep -v "^#" \

# ─── 步骤 2: sed ────────────────────────────────────────────────────────
# 从每行中提取 errno= 后的错误码, 将整行替换为 "日期 错误码" 格式
# 利用捕获组 \1 \2 重组字段
  | sed -E 's/^([0-9-]+ [0-9:]+) .* errno=([^ ]+).*/\1 \2/' \

# ─── 步骤 3: awk ────────────────────────────────────────────────────────
# 以提取后的数据进行统计: 计算各错误码频率, 输出格式化报表
  | awk '
      BEGIN {
        print "╔══════════════════════════════════════════╗"
        print "║         错误码频率统计报表                ║"
        print "╠══════════════════════╦═══════════╦══════╣"
        print "║ 错误码               ║ 出现次数  ║ 占比 ║"
        print "╠══════════════════════╬═══════════╬══════╣"
      }
      {
        count[$2]++    # $2 是错误码字段
        total++        # 累计总错误数
        # 记录每个错误码的最后出现时间
        last_time[$2] = $1
      }
      END {
        # 将关联数组内容输出, 借助外部 sort 排序(此处内联处理)
        for (code in count) {
          pct = count[code] / total * 100
          printf "║ %-20s ║ %-9d ║ %4.1f%%║\n", code, count[code], pct
        }
        print "╠══════════════════════╬═══════════╬══════╣"
        printf "║ %-20s ║ %-9d ║  100%%║\n", "合计", total
        print "╚══════════════════════╩═══════════╩══════╝"
      }
    '
```

**输出效果**: 
```
╔══════════════════════════════════════════╗
║         错误码频率统计报表                ║
╠══════════════════════╦═══════════╦══════╣
║ 错误码               ║ 出现次数  ║ 占比 ║
╠══════════════════════╬═══════════╬══════╣
║ E5001                ║ 3         ║ 60.0%║
║ E5002                ║ 1         ║ 20.0%║
║ E5003                ║ 1         ║ 20.0%║
╠══════════════════════╬═══════════╬══════╣
║ 合计                 ║ 5         ║  100%║
╚══════════════════════╩═══════════╩══════╝
```

---

## 4.2 更多三剑客联动模式

### 模式一: 日志字段提取与去重统计

```bash
# 提取 Nginx 访问日志中独立访客 IP 数量
# 格式: IP - - [时间] "方法 路径 协议" 状态码 字节数
grep " 200 " /var/log/nginx/access.log \       # 只看成功请求
  | awk '{print $1}' \                          # 提取 IP(第1列)
  | sort \                                      # 排序(uniq 需要相邻重复行)
  | uniq -c \                                   # 统计每个 IP 的出现次数
  | sort -rn \                                  # 按次数降序
  | head -10                                    # Top 10 活跃 IP
```

### 模式二: 批量替换配置文件中的版本号

```bash
# 用 grep 定位哪些文件包含旧版本号
grep -rl "version: 1.8.3" ./configs/ \
  | xargs sed -i.bak 's/version: 1.8.3/version: 2.0.0/g'
# xargs: 将 grep 输出的文件名作为参数传给 sed
# sed -i.bak: 原地编辑并备份
```

### 模式三: CSV 数据清洗与聚合

```bash
# 清洗 CSV: 删除空行和注释行 → 规范化字段 → 统计分类汇总
sed -e '/^$/d' -e '/^#/d' raw_data.csv \
  | sed 's/,\s*/,/g' \                         # 去除逗号后多余空格
  | awk -F',' '
      NR > 1 {                                  # 跳过表头
        category[$3] += $4                      # 按第3列分类, 累加第4列金额
      }
      END {
        print "Category,Total"
        for (cat in category)
          printf "%s,%.2f\n", cat, category[cat]
      }
    ' \
  | sort -t',' -k2 -rn                          # 按金额降序排列
```

---

## 4.3 性能建议: 超大文件时如何选择工具

在处理 GB 级甚至 TB 级文件时, 工具选择对性能影响显著。以下是基于实际基准的建议: 

| 场景 | 推荐工具 | 原因 |
|------|---------|------|
| 简单关键词过滤 | **grep** | 最快, 使用高度优化的 Boyer-Moore 或 Aho-Corasick 算法, 直接操作字节流 |
| 固定格式替换 | **sed** | 逐行处理, 内存占用恒定(O(1) 空间复杂度), 不会因文件大小而内存溢出 |
| 多列计算/聚合 | **awk** | 比 Python/Perl 快, 适合字段级操作；但复杂聚合(大关联数组)内存消耗随数据增长 |
| 超大文件列提取 | **awk** 或 **cut** | `cut` 对固定分隔符更快；`awk` 更灵活但稍慢 |
| 正则复杂度高 | 警惕 **grep -E** | 复杂正则可能触发回溯灾难, 考虑 `grep -F`(固定字符串, 无正则)提速 |

**核心性能原则**: 

```bash
# 原则 1: 让 grep 先过滤, 减少后续工具的数据量
# ❌ 慢: 对全量 10GB 日志执行 awk
awk '/ERROR/{...}' huge.log

# ✅ 快: 先用 grep 过滤, 再用 awk 处理小数据集
grep "ERROR" huge.log | awk '{...}'

# 原则 2: 能用 grep -F 就不用 grep -E(固定字符串匹配更快)
grep -F "Connection refused" app.log    # 比正则快 3~5 倍

# 原则 3: 对超大单列操作, 用 cut 替代 awk(更轻量)
cut -d',' -f1,3 huge.csv               # 比 awk -F',' '{print $1,$3}' 略快

# 原则 4: parallel 并行化(GNU parallel)
# 将 10GB 日志分段并行处理
cat huge.log | parallel --pipe grep "ERROR" | awk '{...}'
```

**工具速度粗略排名**(同等任务下): 

```
grep -F  >  grep -E  >  sed  >  awk  >  perl  >  python
 最快                                              最慢
(对于文本过滤场景；python 在复杂逻辑上可能反超 awk)
```

---

## 4.4 Cheat Sheet — 三剑客联动速查表

```
┌───────────────────────────────────────────────────────────────────────┐
│                     三剑客联动模式速查表                               │
├───────────────────────────┬───────────────────────────────────────────┤
│ 场景                       │ 命令模式                                  │
├───────────────────────────┼───────────────────────────────────────────┤
│ 过滤 → 提取列              │ grep "pat" f | awk '{print $N}'           │
│ 过滤 → 替换               │ grep -rl "old" . | xargs sed -i 's/a/b/'  │
│ 清洗 → 统计               │ sed '/^$/d' f | awk '{count[$1]++}...'    │
│ 提取 → 去重 → 排序         │ awk '{print $1}' f | sort | uniq -c      │
│ 多文件批量处理              │ find . -name "*.log" | xargs grep "ERROR"│
│ 实时日志监控               │ tail -f app.log | grep --line-buff "ERROR"│
│ 提取 → 数值计算             │ grep "pat" f | awk '{s+=$2}END{print s}' │
└───────────────────────────┴───────────────────────────────────────────┘
```

---

# 附录: 工具选择决策树

```
拿到文本处理需求
      │
      ▼
是否只需要"过滤行"？
  │         │
 是         否
  │         │
  ▼         ▼
 grep    是否需要"替换/删除内容"？
            │         │
           是         否
            │         │
            ▼         ▼
           sed      是否需要"列处理/计算/统计"？
                       │         │
                      是         否
                       │         │
                       ▼         ▼
                      awk      考虑 Python/jq 等专用工具
```
