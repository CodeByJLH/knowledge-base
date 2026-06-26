# 第十一章: 流程控制、循环构造与 Bash 脚本工程化

---

## 目录

1. [分支控制与模式匹配 (Branching & Pattern Matching)](#1-分支控制与模式匹配)
2. [循环构造与高效迭代 (Looping Mechanisms)](#2-循环构造与高效迭代)
3. [数据输入与文本嵌入 (Input & Text Embedding)](#3-数据输入与文本嵌入)
4. [位置参数与内置变量 (Internal Variables)](#4-位置参数与内置变量)
5. [脚本健壮性与调试 (Robustness & Debugging)](#5-脚本健壮性与调试)
6. [深度思考: 子 Shell (Subshell) 与变量作用域](#6-深度思考-subshell-与变量作用域)
7. [多维度对比表格](#7-多维度对比表格)
8. [附录: 本章技术溯源归纳](#8-附录-本章技术溯源归纳)

---

## 1. 分支控制与模式匹配

### 1.1 `if` 结构

Bash 的 `if` 语句本质上是对**命令退出码 (Exit Code)** 的判断。任何返回 `0` 的命令都视为 "真 (true)", 任何返回非 `0` 的命令都视为 "假 (false)"。`[[ ]]` 与 `[ ]` 本身也是命令。

**底层配置关联**:

| 环境变量 / 配置 | 作用 |
|---|---|
| `$?` | 上一条命令的退出码, 是 `if` 判断的直接数据来源 |
| `shopt -s extglob` | 开启扩展通配符, 影响 `[[ ]]` 内的模式匹配能力 |
| `GLOBIGNORE` | 定义通配符展开时忽略的文件名模式, 间接影响条件中的文件匹配 |

#### 1.1.1 完整语法结构

```bash
#!/usr/bin/env bash
# 演示 if...then...elif...else...fi 的完整结构

readonly THRESHOLD=80  # 使用 readonly 防止变量被意外修改 (防御性编程)
score=75

if (( score >= THRESHOLD )); then
    # (( )) 是算术求值上下文, 非零结果为真
    echo "通过 (Pass): 分数 ${score} >= 阈值 ${THRESHOLD}"
elif (( score >= 60 )); then
    echo "及格 (Pass marginally): 分数 ${score}"
else
    echo "不及格 (Fail): 分数 ${score}"
fi
# 退出码: fi 块整体的退出码等于最后执行的命令的退出码
echo "if 块退出码: $?"
```

#### 1.1.2 以命令执行结果作为条件

```bash
#!/usr/bin/env bash
# 演示以实际命令 (非测试表达式) 作为 if 条件

TARGET_USER="root"
LOG_FILE="/var/log/syslog"

# grep 命令: 找到匹配返回 0 (真), 未找到返回 1 (假)
# -q (quiet) 模式: 抑制输出, 只关心退出码
if grep -q "error" "${LOG_FILE}" 2>/dev/null; then
    echo "警告: 在 ${LOG_FILE} 中发现 'error' 关键字"
fi

# 复合条件: 使用 && (AND) 与 || (OR)
# id 命令: 用户存在返回 0, 不存在返回非 0
if id "${TARGET_USER}" &>/dev/null && [[ $(id -u) -eq 0 ]]; then
    echo "当前以 root 身份运行, 且目标用户 ${TARGET_USER} 存在"
fi

# 使用 ! 取反
if ! mountpoint -q /mnt/data; then
    echo "/mnt/data 未挂载, 正在挂载..."
    # mount /dev/sdb1 /mnt/data
fi
```

#### 1.1.3 `[[ ]]` 双括号的高级模式匹配

```bash
#!/usr/bin/env bash
# [[ ]] 是 Bash 内建关键字, 比 POSIX [ ] 更强大
# 关键优势: 支持正则匹配 (=~), 无需对变量加引号防止单词分割

filename="report_2026-05-12.tar.gz"

# 1. 通配符匹配 (Glob)
if [[ "${filename}" == *.tar.gz ]]; then
    echo "识别为 tar.gz 压缩包"
fi

# 2. 正则表达式匹配 (=~), BASH_REMATCH 保存捕获组
# 重要: 正则表达式右侧不加引号, 否则视为字面字符串
if [[ "${filename}" =~ ^report_([0-9]{4}-[0-9]{2}-[0-9]{2})\.tar\.gz$ ]]; then
    echo "匹配成功, 日期捕获组: ${BASH_REMATCH[1]}"
    # BASH_REMATCH[0] = 完整匹配, [1] = 第一个括号组
fi

# 3. extglob 扩展通配符 (需 shopt -s extglob 激活)
shopt -s extglob
input="aabbb"
if [[ "${input}" == @(a|b)* ]]; then  # @(pattern) = 匹配 pattern 恰好一次
    echo "extglob 匹配: 以 a 或 b 开头"
fi
# 其他 extglob 模式:
# ?(pattern)  = 匹配 0 次或 1 次
# *(pattern)  = 匹配 0 次或多次
# +(pattern)  = 匹配 1 次或多次
# !(pattern)  = 匹配任何不符合 pattern 的字符串
```

---

### 1.2 `case` 模式匹配

`case` 语句是多分支匹配的首选, 性能优于等价的 `if-elif` 链, 因为它由 Shell 解析器直接处理, 无需为每个分支 fork 子进程。

**底层配置关联**:

| 配置 | 作用 |
|---|---|
| `shopt -s nocasematch` | 开启后, `case` 模式匹配变为大小写不敏感 |
| `shopt -s extglob` | 开启后, `case` 模式支持扩展通配符 `+(...)`, `*(...)` 等 |

#### 1.2.1 完整语法及 `;;`, `;&`, `;;&` 对比

```bash
#!/usr/bin/env bash
# 演示 case 的三种分支终止符

http_status=301

case "${http_status}" in
    200)
        # ;; = 标准终止: 匹配后立即跳出 case 块 (最常用)
        echo "HTTP 200: OK"
        ;;
    301 | 302)
        # | 在 case 模式中表示 OR
        echo "HTTP ${http_status}: 重定向 (Redirect)"
        ;;&
        # ;;&  (Bash 4.0+): 继续检查后续所有模式 (fall-through with test)
        # 与 ;& 的区别: ;; 完全跳出; ;& 不测试直接执行下一分支; ;;& 继续测试后续分支
    30[0-9])
        # 仍会被 ;;& 触发检测, 301/302 均匹配此正则通配
        echo "HTTP ${http_status}: 属于 3xx 重定向类别"
        ;;&
    3*)
        echo "HTTP ${http_status}: 3xx 系列确认"
        ;;
    4??)
        echo "HTTP ${http_status}: 客户端错误 (Client Error)"
        ;&
        # ;& (Bash 4.0+): 无条件穿透执行下一分支的代码块 (不重新测试模式)
    5??)
        echo "服务端或客户端均可能出现此错误日志"
        ;;
    *)
        # * = 默认匹配 (default), 等价于其他语言的 default:
        echo "未知状态码: ${http_status}"
        ;;
esac
```

#### 1.2.2 `case` 在脚本参数解析中的工程应用

```bash
#!/usr/bin/env bash
# 使用 case 构建专业的命令行参数解析器

VERBOSE=0
OUTPUT_FILE=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
    # $# = 剩余参数数量; $1 = 当前待处理参数
    case "$1" in
        -v | --verbose)
            VERBOSE=1
            shift        # shift: 将参数列表左移一位, $2 变成 $1
            ;;
        -o | --output)
            # 需要附带参数值的选项
            if [[ -z "$2" || "$2" == -* ]]; then
                echo "错误: --output 需要一个文件路径参数" >&2
                exit 1
            fi
            OUTPUT_FILE="$2"
            shift 2      # 同时消费选项和其值, 移动两位
            ;;
        --output=*)
            # 支持 --output=filename 格式
            OUTPUT_FILE="${1#--output=}"  # 参数扩展: 去除前缀
            shift
            ;;
        -n | --dry-run)
            DRY_RUN=1
            shift
            ;;
        --)
            # -- 表示选项结束, 后续均为位置参数
            shift
            break
            ;;
        -*)
            echo "错误: 未知选项 '$1'" >&2
            exit 1
            ;;
        *)
            # 非选项参数, 停止解析
            break
            ;;
    esac
done

[[ ${VERBOSE} -eq 1 ]] && echo "[DEBUG] 输出文件: ${OUTPUT_FILE}, 演习模式: ${DRY_RUN}"
```

---

## 2. 循环构造与高效迭代

### 2.1 `for` 循环

#### 2.1.1 集合遍历: 列表、通配符、花括号扩展

**底层配置关联 — IFS (Internal Field Separator)**:

`IFS` 是控制 Bash 如何分割未加引号字符串的核心环境变量。默认值为 `空格 + Tab + 换行符`。修改 `IFS` 将直接影响 `for` 循环对列表的解析方式。

```bash
#!/usr/bin/env bash
# 演示 IFS 对 for 循环的影响

# --- 示例 1: 默认 IFS, 以空格分割 ---
fruits="apple banana cherry"
for fruit in ${fruits}; do  # 注意: 不加引号, IFS 生效
    echo "水果: ${fruit}"
done
# 输出: apple / banana / cherry (三次迭代)

echo "---"

# --- 示例 2: 修改 IFS 以逗号分割 CSV 行 ---
csv_line="field1,field2,field3"
IFS=',' read -ra fields <<< "${csv_line}"  # Here String + read -a 数组读取
for field in "${fields[@]}"; do
    echo "字段: ${field}"
done

echo "---"

# --- 示例 3: 文件通配符遍历 (Globbing) ---
# 最佳实践: 始终对变量加双引号; 对通配符不加引号
shopt -s nullglob  # 当无匹配时, 通配符展开为空列表而非字面字符串
for config_file in /etc/*.conf; do
    echo "配置文件: ${config_file}"
done

echo "---"

# --- 示例 4: 花括号展开 (Brace Expansion), 不受 IFS 影响 ---
for i in {1..5}; do       # 整数序列
    printf "计数: %d\n" "${i}"
done

for prefix in {a..e}; do  # 字母序列
    echo "前缀: ${prefix}"
done

for host in web{01..03}.example.com; do  # 主机名生成
    echo "主机: ${host}"
done
```

#### 2.1.2 C 风格 `for` 循环 — 高性能算术迭代

```bash
#!/usr/bin/env bash
# C 风格 for 循环: for (( init; condition; step ))
# (( )) 内为算术上下文, 直接使用变量名无需 $ 符号

# --- 基础用法 ---
for (( i = 0; i < 5; i++ )); do
    printf "i = %d\n" "${i}"
done
# 退出码: 最后一次循环体的退出码; 若 condition 初始为假, 退出码为 0

# --- 多变量控制 ---
for (( i = 0, j = 10; i < j; i++, j-- )); do
    printf "i=%d, j=%d, 差值=%d\n" "${i}" "${j}" "$(( j - i ))"
done

# --- 步长控制与反向迭代 ---
echo "偶数序列 (步长 2):"
for (( n = 0; n <= 10; n += 2 )); do
    printf "%d " "${n}"
done
echo

echo "倒计时:"
for (( count = 5; count >= 0; count-- )); do
    printf "%d " "${count}"
done
echo

# --- 性能对比说明 ---
# C 风格 for (( )) 的算术运算完全在 Shell 内部完成 (Bash 内建)
# 等价的 for i in $(seq 1 1000) 会 fork 一个 seq 子进程, 性能更低
# 大量数值迭代场景下, 优先使用 C 风格写法
```

---

### 2.2 `while` 与 `until` 循环

```bash
#!/usr/bin/env bash
# while: 条件为真 (退出码 0) 时循环
# until: 条件为假 (退出码非 0) 时循环 (语义上是 while NOT)

# --- while 基础: 倒计时 ---
counter=3
while (( counter > 0 )); do
    echo "倒计时: ${counter}"
    (( counter-- ))
done

echo "---"

# --- until: 等待服务就绪 ---
# 实际工程场景: 等待数据库端口开放
port=5432
until nc -z localhost "${port}" 2>/dev/null; do
    echo "等待端口 ${port} 开放..."
    sleep 2
done
echo "端口 ${port} 已就绪"

echo "---"

# --- 无限循环 (Infinite Loop) 与退出机制 ---
# 方法 1: while true
attempt=0
while true; do
    (( attempt++ ))
    echo "第 ${attempt} 次尝试连接..."

    if (( attempt >= 3 )); then
        echo "达到最大重试次数, 退出"
        break  # break: 跳出当前循环
    fi
    sleep 1
done

# 方法 2: while : (冒号是内建 no-op 命令, 始终返回 0)
# while :; do
#     ...
# done
```

#### 2.2.1 循环 I/O 重定向 — 高效文件处理

```bash
#!/usr/bin/env bash
# 核心模式: while read line; do ... done < file
# 这是处理大文件的最内存高效方式 (逐行流式处理, 无需全量加载)

# --- 基础: 逐行读取文件 ---
while IFS= read -r line; do
    # IFS=  : 临时清空 IFS, 防止行首/行尾空白被 read 剥离
    # -r    : 禁止反斜杠转义, 保持原始内容
    echo "行内容: ${line}"
done < /etc/hosts
# 退出码: 取决于最后一次 read 或循环体的退出码

echo "---"

# --- 进阶: 同时读取多列 (以 : 为分隔符解析 /etc/passwd) ---
while IFS=':' read -r username _ uid gid _ home shell; do
    # read 支持多变量: 按 IFS 分割, 最后一个变量接收剩余内容
    if (( uid >= 1000 )); then
        printf "普通用户: %-15s UID=%-5d Shell=%s\n" \
               "${username}" "${uid}" "${shell}"
    fi
done < /etc/passwd

echo "---"

# --- 使用 exec 修改文件描述符 (File Descriptor) ---
# exec 3< file 将文件关联到 FD 3, 不影响标准输入 (FD 0)
# 这样在循环内部仍可使用 read 读取用户输入 (来自 FD 0)
exec 3< /etc/hostname
while read -r -u 3 hostname_line; do
    # -u 3: 从文件描述符 3 读取
    echo "主机名文件内容: ${hostname_line}"
done
exec 3<&-  # 关闭 FD 3, 释放文件描述符资源

echo "---"

# --- 循环输出重定向: 将整个循环的输出写入文件 ---
{
    for i in {1..5}; do
        echo "记录 ${i}: $(date '+%Y-%m-%d %H:%M:%S')"
    done
} > /tmp/loop_output.log
# 整个 { } 块的标准输出重定向到文件, 比在循环内每次 >> 追加更高效
echo "输出已写入 /tmp/loop_output.log"
```

---

### 2.3 `break` 与 `continue` — 含多层嵌套跳转

```bash
#!/usr/bin/env bash
# break [n]    : 跳出第 n 层循环 (默认 n=1)
# continue [n] : 跳过第 n 层循环的本次迭代, 继续下一次 (默认 n=1)

echo "=== break 2: 直接跳出双层嵌套 ==="
for (( outer = 1; outer <= 3; outer++ )); do
    echo "外层 outer=${outer}"
    for (( inner = 1; inner <= 3; inner++ )); do
        if (( outer == 2 && inner == 2 )); then
            echo "  [break 2] 触发于 outer=${outer}, inner=${inner}"
            break 2   # 直接跳出两层 for 循环, 不只是内层
        fi
        echo "  内层 inner=${inner}"
    done
done
echo "循环结束 (break 2 之后)"

echo ""
echo "=== continue 2: 跳过外层当前迭代 ==="
for (( outer = 1; outer <= 3; outer++ )); do
    for (( inner = 1; inner <= 3; inner++ )); do
        if (( inner == 2 )); then
            continue 2   # 跳过外层 for 的当前迭代 (outer 直接递增)
        fi
        printf "outer=%d, inner=%d\n" "${outer}" "${inner}"
    done
done
```

---

### 2.4 深度解析 IFS 对循环的影响

```bash
#!/usr/bin/env bash
# IFS (Internal Field Separator) 的默认值: 空格 (\x20) + Tab (\x09) + 换行 (\x0A)
# 它控制三个核心行为:
#   1. 单词分割 (Word Splitting): 未加引号变量展开后的分割依据
#   2. read 内建命令的字段分割
#   3. $* 特殊变量展开时的连接符 (见第 4 章)

echo "--- 演示 1: IFS 影响 for 对字符串的分割 ---"
data="alpha:beta:gamma"

# 未修改 IFS: 以空格分割, 整个字符串作为一个元素
for item in ${data}; do
    echo "默认 IFS: [${item}]"  # 输出: [alpha:beta:gamma] (仅一次)
done

# 临时修改 IFS: 保存旧值, 修改, 使用, 还原 (最佳实践)
OLD_IFS="${IFS}"
IFS=':'
for item in ${data}; do
    echo "IFS=':': [${item}]"  # 输出: [alpha] / [beta] / [gamma]
done
IFS="${OLD_IFS}"  # 还原, 防止污染后续代码

echo ""
echo "--- 演示 2: IFS 影响 read 的字段分割 ---"
# 更优雅的方式: 在子 Shell 或局部修改
echo "root:x:0:0:root:/root:/bin/bash" | (
    IFS=':' read -r user pass uid gid desc home shell
    echo "用户: ${user}, UID: ${uid}, Shell: ${shell}"
)

echo ""
echo "--- 演示 3: IFS='' 的特殊意义 ---"
# IFS 设置为空字符串时, 完全禁用单词分割
line="  leading spaces and trailing  "
IFS='' read -r preserved_line <<< "${line}"
echo "IFS='': [${preserved_line}]"  # 保留所有空格, 原样输出
IFS="${OLD_IFS}"
```

---

## 3. 数据输入与文本嵌入

### 3.1 `read` — 完整参数详解

```bash
#!/usr/bin/env bash
# read 内建命令: 从标准输入 (或 FD) 读取数据到变量
# 语法: read [选项] [变量名...]

# --- -p: 提示符 (prompt) ---
# 直接在终端显示提示, 无需单独 echo (非交互脚本中慎用)
read -rp "请输入用户名: " username
echo "输入的用户名: ${username}"

# --- -t: 超时 (timeout), 单位秒, 支持小数 ---
# 超时后 read 返回非 0 退出码
if read -rt 5 -p "5 秒内输入密码 (超时自动跳过): " password; then
    echo "已接收密码"
else
    echo "超时, 使用默认值"
    password="default_pass"
fi

# --- -s: 静默模式 (silent), 输入不回显 ---
# 常用于密码输入
read -rsp "请输入密码 (不回显): " secret_pass
echo ""  # read -s 不输出换行, 手动补充
echo "密码长度: ${#secret_pass}"

# --- -n: 限制读取字符数 (不需要按回车) ---
read -rn1 -p "按 y/n 确认: " confirm
echo ""  # 补换行
case "${confirm}" in
    y|Y) echo "已确认" ;;
    n|N) echo "已取消" ;;
    *)   echo "无效输入" ;;
esac

# --- -d: 自定义行分隔符 (delimiter) ---
# 默认分隔符是换行符 \n, -d '' 读取到 NUL 字节为止 (用于 null-delimited 数据)
# 常与 find -print0 配合, 安全处理含空格的文件名
while IFS= read -r -d '' filepath; do
    echo "找到文件 (含空格安全): ${filepath}"
done < <(find /tmp -name "*.log" -print0 2>/dev/null)
# < <(...) 是进程替换 (Process Substitution), 避免管道子 Shell 问题

# --- -r: 禁止反斜杠转义 (raw mode) ---
# 不加 -r: 输入 "a\nb" 会将 \n 解释为换行
# 加 -r:  输入 "a\nb" 原样保存为字符串 "a\nb"
# 强烈建议: 几乎所有场景都应加 -r

# --- -a: 读取到数组 (array) ---
read -ra ip_parts <<< "192.168.1.100"  # Here String 分割 IP
IFS='.' read -ra ip_octets <<< "192.168.1.100"  # 以 . 为分隔符
echo "第三个八位组: ${ip_octets[2]}"  # 输出: 1

# --- -u: 从指定文件描述符读取 ---
# exec 4< /etc/os-release
# read -ru 4 os_line
# exec 4<&-
```

---

### 3.2 Here Document (`<<`) 与 Here String (`<<<`)

```bash
#!/usr/bin/env bash
# Here Document: 将多行文本块嵌入脚本, 作为命令的标准输入
# Here String:   将单个字符串直接送入命令的标准输入

# === Here Document (<<EOF) ===

# --- 基础用法: 多行文本传给命令 ---
cat << 'EOF'
这是一段 Here Document 文本。
变量 $HOME 不会被展开 (因为 EOF 加了单引号)。
反斜杠 \n 也不会被处理。
EOF
# 关键点: 引号包裹 delimiter (如 'EOF' 或 "EOF") 时, 内容不进行变量/命令替换

# --- 变量展开模式 (不加引号) ---
db_host="localhost"
db_port=5432
cat << EOF
数据库配置:
  Host: ${db_host}
  Port: ${db_port}
  Time: $(date '+%Y-%m-%d')
EOF
# 不加引号的 EOF: 内容中的 ${} 和 $() 均会被展开

# --- <<- : 忽略行首 TAB (用于保持脚本缩进美观) ---
# 注意: 只去除 TAB, 不去除空格
if true; then
    cat <<- EOF
		这行前面有 TAB, 输出时会被移除。
		保持脚本整洁缩进的利器。
		EOF
    # 结束符 EOF 前也可以有 TAB
fi

# --- Here Document 的工程应用: 自动生成配置文件 ---
CONFIG_PATH="/tmp/nginx_generated.conf"
SERVER_NAME="example.com"
ROOT_DIR="/var/www/html"

cat > "${CONFIG_PATH}" << EOF
server {
    listen 80;
    server_name ${SERVER_NAME};
    root ${ROOT_DIR};

    location / {
        index index.html;
    }
}
EOF
echo "配置文件已生成: ${CONFIG_PATH}"

# --- Here Document 传给 ssh: 在远端执行多条命令 ---
# ssh user@remote << 'REMOTE_EOF'
# echo "当前用户: $(whoami)"
# df -h /
# REMOTE_EOF

# === Here String (<<<) ===

# --- 基础: 等价于 echo "string" | command, 但无需创建子进程管道 ---
# 传统方式 (低效, 创建子 Shell): echo "hello world" | wc -w
# Here String (高效, 无额外进程):
word_count=$(wc -w <<< "hello world")
echo "单词数: ${word_count}"

# --- 实用场景 1: 字符串转大写 ---
input_str="Hello, World!"
upper_str=$(tr '[:lower:]' '[:upper:]' <<< "${input_str}")
echo "大写: ${upper_str}"

# --- 实用场景 2: 解析字符串而无需临时文件 ---
json_snippet='{"name":"claude","version":"3.5"}'
# 用 grep + Here String 提取字段 (简单场景)
version=$(grep -oP '"version":"\K[^"]+' <<< "${json_snippet}")
echo "版本: ${version}"

# --- 实用场景 3: read 解析 Here String ---
read -r first second rest <<< "one two three four"
echo "first=${first}, second=${second}, rest=${rest}"
# 输出: first=one, second=two, rest=three four
```

---

### 3.3 `select` — 终端菜单生成

**底层配置关联**:

| 变量 | 作用 |
|---|---|
| `PS3` | `select` 循环的提示符, 默认为 `#?` |
| `REPLY` | 保存用户输入的原始内容 (数字选项编号) |

```bash
#!/usr/bin/env bash
# select 语法: select var in list; do commands; done
# select 自动生成带编号的菜单, 等待用户输入编号
# 用户选择后, 对应的列表值赋给 var, 输入的原始数字存入 REPLY

PS3="请选择操作 [1-4]: "  # 自定义提示符, 覆盖默认的 "#? "

echo "=== 系统管理菜单 ==="
select action in "查看磁盘使用" "查看内存状态" "查看网络连接" "退出"; do
    case "${action}" in
        "查看磁盘使用")
            df -h
            ;;
        "查看内存状态")
            free -h
            ;;
        "查看网络连接")
            ss -tulnp 2>/dev/null || netstat -tulnp
            ;;
        "退出")
            echo "再见!"
            break  # 跳出 select 循环
            ;;
        *)
            # REPLY 包含用户的原始输入; action 为空表示无效选择
            echo "无效选项: '${REPLY}', 请输入 1-4 之间的数字"
            ;;
    esac
    echo ""
    echo "=== 返回主菜单 ==="  # select 会重新显示菜单
done

# --- 进阶: 动态生成菜单选项 ---
echo ""
echo "=== 动态菜单: 选择要查看的配置文件 ==="
PS3="选择配置文件: "
# 将通配符展开结果作为 select 的列表
shopt -s nullglob
config_files=(/etc/*.conf)
if (( ${#config_files[@]} == 0 )); then
    echo "未找到 .conf 文件"
else
    select cfg_file in "${config_files[@]}" "取消"; do
        if [[ "${cfg_file}" == "取消" ]]; then
            break
        elif [[ -n "${cfg_file}" ]]; then
            echo "--- 内容: ${cfg_file} ---"
            head -5 "${cfg_file}"
            break
        fi
    done
fi
```

---

## 4. 位置参数与内置变量

### 4.1 位置参数与 `shift`

```bash
#!/usr/bin/env bash
# $0      : 脚本名称 (包含路径)
# $1..$9  : 第 1 至第 9 个位置参数
# ${10}   : 第 10 个及以上参数必须使用花括号
# shift n : 将参数列表向左移动 n 位 (默认 1), $2 变为 $1

echo "脚本名称 (\$0): $0"
echo "第一个参数 (\$1): ${1:-<未提供>}"
echo "参数总数 (\$#): $#"

# --- 演示 shift 的工作原理 ---
echo ""
echo "原始参数列表:"
printf "  [%s]" "$@"
echo ""

shift 1  # 丢弃 $1, 原 $2 变为新的 $1
echo "shift 1 后 (\$1 已移除):"
printf "  [%s]" "$@"
echo ""

# --- 使用 shift 处理可变参数列表 ---
process_args() {
    local index=1
    while [[ $# -gt 0 ]]; do
        printf "  参数 #%d: %s\n" "${index}" "$1"
        (( index++ ))
        shift
    done
}
process_args "alpha" "beta" "gamma" "delta"
```

---

### 4.2 特殊变量深度对比: `$@` vs `$*`

**这是 Bash 中最常见的陷阱之一。** 差异仅在双引号环境下体现。

| 用法 | 行为 |
|---|---|
| `$*` (不加引号) | 与 `$@` 相同, 按 IFS 分割展开所有参数 |
| `$@` (不加引号) | 展开为所有位置参数, 按 IFS 分割 |
| `"$*"` (加双引号) | 将所有参数合并为**一个字符串**, 用 `IFS` 第一个字符连接 |
| `"$@"` (加双引号) | 将每个参数**独立保留**, 展开为多个独立单词 |

```bash
#!/usr/bin/env bash
# 运行方式: ./script.sh "hello world" "foo bar"
# 参数 1: "hello world" (含空格), 参数 2: "foo bar" (含空格)

demo_expansion() {
    echo "=== 使用 \"\$@\" (正确: 保留每个参数的完整性) ==="
    for arg in "$@"; do
        echo "  -> [${arg}]"
    done
    # 输出: [hello world] 和 [foo bar] — 各两个元素, 空格被保留

    echo ""
    echo "=== 使用 \"\$*\" (错误用法: 合并为单一字符串) ==="
    for arg in "$*"; do
        echo "  -> [${arg}]"
    done
    # 输出: [hello world foo bar] — 仅一个元素!

    echo ""
    echo "=== IFS 对 \"\$*\" 的影响 ==="
    local OLD_IFS="${IFS}"
    IFS=':'
    local merged="$*"
    echo "  IFS=':' 时 \"\$*\" = [${merged}]"
    # 输出: [hello world:foo bar] — 用 IFS[0] 即 ':' 连接
    IFS="${OLD_IFS}"
}

demo_expansion "hello world" "foo bar"

# --- 实际工程意义 ---
# 传递参数给其他命令时: 永远使用 "$@"
run_with_args() {
    # 正确: 保留每个参数, 含空格的参数不被分割
    some_command "$@"
    # 错误: some_command $@ 或 some_command $* — 含空格参数会被分割
}
```

---

### 4.3 其他重要特殊变量

```bash
#!/usr/bin/env bash
# 完整特殊变量速查

echo "当前脚本 PID (\$\$): $$"
# $$ = 当前 Shell 的进程 ID, 常用于生成唯一临时文件名
TMPFILE="/tmp/script_$$.tmp"
echo "临时文件路径: ${TMPFILE}"

echo "父进程 PID: $PPID"

# $! = 最近一个后台进程 (background job) 的 PID
sleep 10 &
BG_PID=$!
echo "后台 sleep 进程 PID (\$!): ${BG_PID}"
kill "${BG_PID}" 2>/dev/null  # 清理

# $_ = 上一个命令的最后一个参数
echo "hello world"
echo "上一命令的最后参数 (\$_): $_"  # 输出: world

# $? = 最近一条命令的退出码
ls /nonexistent_path 2>/dev/null
echo "ls 退出码 (\$?): $?"  # 输出: 2 (No such file or directory)

# $# = 当前位置参数数量
set -- alpha beta gamma  # 临时设置位置参数
echo "参数数量 (\$#): $#"
```

---

### 4.4 参数扩展 (Parameter Expansion)

```bash
#!/usr/bin/env bash
# Bash 参数扩展是内建功能, 无需 fork 子进程, 比 sed/awk 替代方案高效

var="Hello, World!"
unset_var  # 未定义变量

echo "=== 默认值 ==="
echo "${unset_var:-'默认值'}"      # 变量未设置或为空时, 使用默认值 (不赋值)
echo "${unset_var:='已赋值默认'}"  # 变量未设置或为空时, 赋值并返回
echo "${unset_var}"                # 现在已有值: "已赋值默认"
echo "${var:+'变量有值'}"          # 变量有值时返回指定字符串 (var 本身不变)

echo ""
echo "=== 字符串长度 ==="
echo "字符串长度: ${#var}"  # 输出: 13

echo ""
echo "=== 子字符串提取 ==="
echo "${var:7}"       # 从偏移量 7 到末尾: World!
echo "${var:7:5}"     # 从偏移量 7 取 5 个字符: World
echo "${var: -6}"     # 从末尾倒数 6 个字符: orld! (注意空格)

echo ""
echo "=== 前缀/后缀删除 ==="
filepath="/usr/local/lib/libfoo.so.1.2.3"
echo "${filepath#*/}"     # 删除最短匹配前缀 (贪心从左): usr/local/lib/libfoo.so.1.2.3
echo "${filepath##*/}"    # 删除最长匹配前缀 (贪心到底): libfoo.so.1.2.3 (获取文件名)
echo "${filepath%.*}"     # 删除最短匹配后缀: /usr/local/lib/libfoo.so.1.2
echo "${filepath%%.*}"    # 删除最长匹配后缀: /usr/local/lib/libfoo (去所有扩展名)

echo ""
echo "=== 字符串替换 ==="
text="foo bar foo baz foo"
echo "${text/foo/FOO}"   # 替换第一个匹配: FOO bar foo baz foo
echo "${text//foo/FOO}"  # 替换所有匹配: FOO bar FOO baz FOO
echo "${text/#foo/FOO}"  # 替换行首匹配: FOO bar foo baz foo
echo "${text/%foo/FOO}"  # 替换行尾匹配: foo bar foo baz FOO

echo ""
echo "=== 大小写转换 (Bash 4.0+) ==="
str="Hello World"
echo "${str^}"    # 首字母大写: Hello World
echo "${str^^}"   # 全部大写:   HELLO WORLD
echo "${str,}"    # 首字母小写: hello World
echo "${str,,}"   # 全部小写:   hello world

echo ""
echo "=== 间接引用 ==="
varname="HOME"
echo "${!varname}"  # 输出 $HOME 的值 (通过变量名引用另一个变量)

echo ""
echo "=== 数组相关扩展 ==="
declare -a arr=("a" "b" "c" "d" "e")
echo "数组长度: ${#arr[@]}"
echo "所有元素: ${arr[@]}"
echo "子数组 [1..3]: ${arr[@]:1:3}"  # 从索引 1 取 3 个元素: b c d
echo "所有键 (索引): ${!arr[@]}"
```

---

## 5. 脚本健壮性与调试

### 5.1 执行方式深度对比

| 执行方式 | 子进程? | 当前 Shell 环境 | 变量继承 | 常用场景 |
|---|---|---|---|---|
| `./script.sh` | 创建子进程 (fork) | 隔离, 子进程不影响父 | 仅继承 export 变量 | 独立任务 |
| `bash script.sh` | 创建子进程 | 隔离 | 仅继承 export 变量 | 同上 |
| `source script.sh` 或 `. script.sh` | **无**, 在当前 Shell 运行 | **完全共享** | 所有变量双向共享 | 加载库/配置 |
| `exec script.sh` | **替换**当前进程 | 父进程消失 | 继承 export 变量 | 进程替换/容器启动 |

```bash
#!/usr/bin/env bash
# 演示 exec 的进程替换行为

echo "当前 PID: $$"
echo "即将 exec 替换为 bash --version..."
# exec 执行后, 当前 Shell 进程被新进程替换
# exec 之后的代码永远不会执行!
exec bash --version
echo "这行永远不会输出"  # 不可达代码
```

**Shebang 溯源 (`#!/usr/bin/env bash`)**:

```bash
#!/usr/bin/env bash
# 优于 #!/bin/bash 的原因:
# 1. 可移植性: bash 可能安装在 /usr/local/bin/bash (macOS via Homebrew)
# 2. env 命令搜索 PATH 中第一个 bash, 适应不同发行版布局
# 3. 在 NixOS, Guix 等不可变系统中, bash 路径不固定, env 是唯一可靠方式
#
# /etc/shells 文件: 列出系统认可的合法登录 Shell
# chsh 命令在切换用户 Shell 时会验证目标 Shell 是否在 /etc/shells 中
# cat /etc/shells 查看当前系统合法 Shell 列表
```

---

### 5.2 `trap` — 信号捕获与清理

**底层配置关联**: 信号 (Signal) 是 POSIX 定义的进程间通信机制, 由内核通过 `kill()` 系统调用发送。Bash 的 `trap` 内建命令注册信号处理函数。

```bash
#!/usr/bin/env bash
# trap 语法: trap 'command_string' SIGNAL [SIGNAL...]
# trap 'command_string' EXIT  : 脚本退出时 (无论正常/错误) 执行
# trap '' SIGNAL              : 忽略信号
# trap - SIGNAL               : 恢复信号的默认处理行为

# --- 工程最佳实践: 注册清理函数 ---
TMPDIR_PATH=$(mktemp -d)           # 创建临时目录
LOCK_FILE="/var/run/myscript.lock"

cleanup() {
    local exit_code=$?             # 保存触发退出的退出码
    echo ""
    echo "[CLEANUP] 正在清理临时资源..."
    rm -rf "${TMPDIR_PATH}"        # 删除临时目录
    rm -f "${LOCK_FILE}"           # 删除锁文件
    echo "[CLEANUP] 清理完成, 退出码: ${exit_code}"
    exit "${exit_code}"            # 以原始退出码退出
}

# EXIT 伪信号: 在 shell 退出时触发, 是最可靠的清理时机
# 无论是 exit 命令、脚本末尾、还是 set -e 触发的错误退出, 均会触发
trap cleanup EXIT

# 捕获 SIGINT (Ctrl+C) 和 SIGTERM (kill 命令默认信号)
trap 'echo "[SIGNAL] 收到中断信号 (SIGINT)"; exit 1' SIGINT
trap 'echo "[SIGNAL] 收到终止信号 (SIGTERM)"; exit 143' SIGTERM
# 注意: exit 143 = 128 + 15 (SIGTERM 编号), 是信号终止的标准退出码约定

# ERR 伪信号: 任何命令返回非零退出码时触发 (需配合 set -E 在子函数中生效)
trap 'echo "[ERR] 命令失败于第 ${LINENO} 行, 退出码: $?"' ERR

echo "脚本 PID: $$"
echo "临时目录: ${TMPDIR_PATH}"
echo "执行主逻辑..."

# 模拟工作
touch "${TMPDIR_PATH}/work_file.txt"
sleep 1
echo "主逻辑完成"
# 脚本正常结束时, EXIT trap 自动触发 cleanup()
```

---

### 5.3 防御性编程: `set` 选项

```bash
#!/usr/bin/env bash
# 工程标准头部: 开启严格模式
set -euo pipefail
# -e (errexit)  : 任何命令失败 (退出码非 0) 时立即退出脚本
#                 例外: if/while/until 条件中的命令; 使用 || 的命令
# -u (nounset)  : 使用未定义变量时报错退出 (而非展开为空字符串)
#                 例外: "$@" 和 "$*" 在无参数时不触发
# -o pipefail   : 管道 (pipe) 中任意命令失败时, 管道整体返回非 0
#                 默认情况: 管道仅以最后一个命令的退出码为准
# -e + pipefail 联合: 管道失败也会触发脚本退出

# 演示 pipefail 的必要性:
# 无 pipefail: cat /nonexistent | grep "x" — cat 失败但 grep 成功, 整体 $? = 0
# 有 pipefail: cat /nonexistent | grep "x" — cat 失败, 整体 $? = cat 的退出码

# -x (xtrace): 打印每一条执行的命令及其展开结果, 调试利器
# 在生产代码中关闭, 调试时开启:
# set -x
# ... 需要调试的代码 ...
# set +x  # +x 关闭 trace

# PS4 变量: 控制 set -x 输出的前缀格式 (默认为 "+ ")
# 工程推荐格式: 显示文件名、行号、函数名
PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'

# -E (errtrace): 使 ERR trap 在函数和子 Shell 中也生效
set -E

# --- 示例: set -u 防止未定义变量静默失败 ---
# 以下代码在无 set -u 时会输出 "/tmp/" (潜在危险)
# 有 set -u 时会立即报错退出
safe_cleanup() {
    local target_dir="${1:?错误: 必须提供目标目录参数}"
    # :? 扩展: 变量为空或未设置时, 打印错误信息并退出
    echo "清理目录: ${target_dir}"
}

# --- 局部关闭 set -e: 处理预期中的命令失败 ---
if ! grep -q "pattern" /some/file 2>/dev/null; then
    echo "未找到模式, 这是预期情况"
fi
# 或者使用 || true 抑制失败退出:
grep -q "pattern" /some/file 2>/dev/null || true
```

**`set -x` 与 PS4 调试输出示例**:

```bash
#!/usr/bin/env bash
# PS4 工程调试格式
PS4='+(${BASH_SOURCE[0]##*/}:${LINENO}) ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'
set -x

my_func() {
    local x=10
    echo "函数内部: x=${x}"
}
my_func

set +x
# 典型输出:
# +(debug.sh:8) my_func():  local x=10
# +(debug.sh:9) my_func():  echo '函数内部: x=10'
# 函数内部: x=10
```

---

## 6. 深度思考: Subshell 与变量作用域

这是 Bash 脚本工程中导致最多隐蔽 Bug 的根因之一, 必须从底层机制理解。

### 6.1 Subshell 的产生场景

Bash 在以下情况下会 `fork()` 出一个子进程 (即子 Shell), 子 Shell 继承父 Shell 的环境副本, 但**对变量的修改不会反向传播到父 Shell**。

```bash
#!/usr/bin/env bash
# 子 Shell (Subshell) 产生的六种典型场景

# --- 场景 1: 管道 (Pipe) ---
# 管道中的每个命令段都在独立的子 Shell 中运行
counter=0
echo "a b c" | while read -r word; do
    (( counter++ ))  # 修改的是子 Shell 的 counter 副本!
    echo "处理: ${word}, 子 Shell counter=${counter}"
done
echo "管道后父 Shell counter=${counter}"  # 输出: 0 (父 Shell 未受影响!)

echo ""

# --- 场景 2: 命令替换 $() ---
result=$(
    inner_var="子 Shell 变量"
    echo "命令替换输出"
    # inner_var 在此子 Shell 中存在, 但父 Shell 无法访问
)
echo "命令替换结果: ${result}"
echo "inner_var 在父 Shell: ${inner_var:-<未定义>}"  # 未定义

echo ""

# --- 场景 3: 显式括号 () ---
parent_var="父级值"
(
    parent_var="子 Shell 修改"
    echo "子 Shell 内: parent_var=${parent_var}"
)
echo "子 Shell 外: parent_var=${parent_var}"  # 仍为"父级值"

# 对比: {} 花括号组合是当前 Shell 执行, 不创建子 Shell
{
    parent_var="当前 Shell 修改"
    echo "花括号内: parent_var=${parent_var}"
}
echo "花括号外: parent_var=${parent_var}"  # 已更改!

echo ""

# --- 场景 4: 进程替换 <() 和 >() ---
# <(command) 创建一个具名管道 (named pipe), command 在子 Shell 中运行

# --- 场景 5: 后台任务 & ---
bg_counter=0
increment_bg() { (( bg_counter++ )); echo "后台 bg_counter=${bg_counter}"; }
increment_bg &
wait  # 等待后台任务完成
echo "后台任务后 bg_counter=${bg_counter}"  # 仍为 0, 后台在子 Shell 中运行
```

### 6.2 管道中的变量丢失问题与解决方案

```bash
#!/usr/bin/env bash
# 问题: 管道会创建子 Shell, 导致循环内的变量修改在循环外不可见

# === 问题复现 ===
total=0
# cat 和 while 被 | 连接, while 运行在子 Shell 中
cat /etc/passwd | while IFS=':' read -r user _ uid _rest; do
    (( total++ ))
done
echo "错误结果: total=${total}"  # 输出: 0, 期望: /etc/passwd 行数

echo ""

# === 解决方案 1: 进程替换 < <() (推荐) ===
# while 循环在当前 Shell 中运行; 进程替换创建子 Shell 运行 cat
total=0
while IFS=':' read -r user _ uid _rest; do
    (( total++ ))
done < <(cat /etc/passwd)  # < <(cmd): 进程替换作为重定向源
echo "方案 1: total=${total}"  # 正确! 输出实际行数

echo ""

# === 解决方案 2: Here String 或文件重定向 ===
total=0
while IFS=':' read -r user _ uid _rest; do
    (( total++ ))
done < /etc/passwd  # 直接文件重定向, while 在当前 Shell
echo "方案 2: total=${total}"  # 正确!

echo ""

# === 解决方案 3: lastpipe (Bash 4.2+) ===
# shopt -s lastpipe: 让管道最后一段在当前 Shell 而非子 Shell 中运行
shopt -s lastpipe
total=0
cat /etc/passwd | while IFS=':' read -r user _ uid _rest; do
    (( total++ ))
done
echo "方案 3 (lastpipe): total=${total}"  # 正确! 但需注意 Job Control 的影响

echo ""

# === 解决方案 4: 利用临时文件传递子 Shell 结果 ===
TMPFILE=$(mktemp)
total=0
cat /etc/passwd | {
    local_total=0
    while IFS=':' read -r line; do
        (( local_total++ ))
    done
    echo "${local_total}" > "${TMPFILE}"
}
total=$(cat "${TMPFILE}")
rm -f "${TMPFILE}"
echo "方案 4 (tmpfile): total=${total}"
```

### 6.3 `BASH_ENV` 与非交互式 Shell 的启动配置

```bash
# BASH_ENV 环境配置溯源
#
# 当 bash 以非交互式 (non-interactive) 模式运行脚本时:
# - 不加载 ~/.bashrc 或 ~/.bash_profile
# - 仅当 BASH_ENV 变量已导出且指向一个文件时, 才加载该文件
#
# 这是脚本"全局初始化"的注入点, 也是潜在的安全风险点
#
# 查看当前 Shell 是否交互式:
# [[ $- == *i* ]] && echo "交互式" || echo "非交互式"
#
# 典型 BASH_ENV 用途:
# export BASH_ENV="${HOME}/.bash_script_env"
# 文件内容: 定义公共函数库、设置 set -euo pipefail 等
#
# 安全警告: 若 BASH_ENV 指向的文件可被其他用户写入,
# 则可能导致权限提升 (Privilege Escalation) 攻击
```

---

## 7. 多维度对比表格

### 7.1 `if` vs `case` 适用场景对比

| 维度 | `if / elif / else` | `case ... in ... esac` |
|---|---|---|
| **核心判断基础** | 命令退出码 (`$?`) | 字符串模式匹配 |
| **最适用场景** | 数值比较、文件测试、命令成功判断 | 固定值枚举、字符串模式分发、菜单处理 |
| **正则/通配符** | `[[ =~ ]]` 支持正则; `[[ == ]]` 支持 glob | 原生支持 glob; `extglob` 开启后支持高级通配 |
| **穿透匹配** | 不支持, 需显式 `if` 嵌套 | 支持 `;&` (直穿) 和 `;;&` (继续测试) |
| **多值 OR 匹配** | `[[ A == B \|\| A == C ]]` (繁琐) | `B\|C)` (简洁) |
| **性能** | 每个 `elif` 都需计算条件 | 模式匹配由解析器优化, 通常更快 |
| **可读性** | 复杂逻辑清晰 | 枚举分发清晰 |
| **典型代码行数** | 多 (每个条件一行) | 少 (值与操作紧凑) |

---

### 7.2 `$*` vs `$@` 展开结果对比 (双引号环境)

| 用法 | 示例参数: `"a b"` `"c"` | 展开结果 | 迭代次数 |
|---|---|---|---|
| `$*` (无引号) | `$*` | `a` `b` `c` (按 IFS 分割) | 3 次 |
| `$@` (无引号) | `$@` | `a` `b` `c` (按 IFS 分割) | 3 次 |
| `"$*"` (有引号) | `"$*"` | `"a b c"` (IFS[0] 连接为单字符串) | **1 次** |
| `"$@"` (有引号) | `"$@"` | `"a b"` `"c"` (每个参数独立保留) | **2 次** |

**结论**: 传递参数时**永远使用 `"$@"`**, 以保留每个参数的完整性。

---

### 7.3 Here Doc (`<<`) vs Here String (`<<<`) 对比

| 维度 | Here Document (`<<EOF`) | Here String (`<<<`) |
|---|---|---|
| **适用内容规模** | 多行文本块 | 单行字符串 |
| **变量展开** | 默认展开; `'EOF'` 引号可禁止 | 始终展开 |
| **子进程** | 无 (直接 stdin 重定向) | 无 (直接 stdin 重定向) |
| **vs 管道** | 无 fork, 比 `echo \| cmd` 更高效 | 无 fork, 比 `echo \| cmd` 更高效 |
| **制表符处理** | `<<-EOF` 自动去除行首 TAB | 不适用 |
| **典型用途** | 生成配置文件、多行 SQL、SSH 批量命令 | 字符串处理、`read` 解析、`grep` 快速测试 |
| **语法噪声** | 较高 (需 delimiter 开闭) | 极低 (`<<< "string"`) |

---

### 7.4 `source` vs `fork` vs `exec` 执行模型对照

| 维度 | `source` (`. script`) | `fork` (`./script` / `bash script`) | `exec` (`exec script`) |
|---|---|---|---|
| **进程模型** | 无新进程, 当前 Shell 直接执行 | `fork()` 创建子进程 | `execve()` 替换当前进程 |
| **父进程保留?** | 是 | 是 | **否** (父进程消失) |
| **变量影响** | 双向共享: 脚本可修改调用者的变量 | 单向隔离: 子进程修改不影响父 | 继承 `export` 变量 |
| **`exit` 行为** | 退出整个当前 Shell (!) | 仅退出子进程 | 退出替换后的进程 (即自身) |
| **环境变量** | 完全继承且双向 | 继承 `export` 的变量 | 继承 `export` 的变量 |
| **典型用途** | 加载函数库、`.bashrc`、激活虚拟环境 | 运行独立任务 | 容器 entrypoint、进程链最后一节 |
| **`$SHLVL`** | 不变 | +1 | 不变 (进程替换非嵌套) |

---

## 8. 附录: 本章技术溯源归纳

### 8.1 关键路径图谱: 影响脚本执行的核心环境变量

| 变量 | 默认值 | 作用层次 | 对脚本的影响 |
|---|---|---|---|
| `PATH` | `/usr/local/sbin:...` | 命令解析 | 决定 `if grep ...`、`command -v` 等命令的查找路径 |
| `IFS` | `' \t\n'` | 单词分割 | 控制 `for`, `read`, `$*` 对字符串的切割方式 |
| `PS3` | `#?` | 交互界面 | `select` 循环的提示符文本 |
| `PS4` | `+` | 调试输出 | `set -x` 模式下每行命令前的前缀格式 |
| `BASH_ENV` | (未设置) | Shell 启动 | 非交互式 bash 启动时加载的初始化脚本路径 |
| `GLOBIGNORE` | (未设置) | 通配符展开 | 通配符匹配时忽略的文件名模式 (冒号分隔) |
| `REPLY` | (动态) | 用户输入 | `read` 无目标变量时的默认存储; `select` 的原始输入 |
| `BASH_REMATCH` | (动态) | 正则匹配 | `[[ =~ ]]` 匹配后的捕获组数组 |
| `PIPESTATUS` | (动态) | 管道状态 | 数组, 保存最近管道中每个命令的退出码 |
| `LINENO` | (动态) | 调试 | 当前执行的脚本行号, 配合 `trap ERR` 使用 |
| `BASH_SOURCE` | (动态) | 调试 | 数组, 调用栈中每层脚本的文件名 |
| `FUNCNAME` | (动态) | 调试 | 数组, 当前调用栈的函数名列表 |

---

### 8.2 信号定义表 — `trap` 常用信号速查

| 信号名 | 编号 | 触发条件 | `trap` 典型用途 | 标准退出码约定 |
|---|---|---|---|---|
| `SIGHUP` | 1 | 终端断开; 某些守护进程重载配置 | 优雅重启或重载配置 | 128+1=129 |
| `SIGINT` | 2 | 用户按 `Ctrl+C` | 中断时的清理操作 | 128+2=130 |
| `SIGQUIT` | 3 | 用户按 `Ctrl+\` (产生 core dump) | 紧急退出前保存状态 | 128+3=131 |
| `SIGKILL` | 9 | 无条件杀死, **不可捕获** | 无法被 `trap` 拦截 | 128+9=137 |
| `SIGTERM` | 15 | `kill PID` 的默认信号 | 优雅停止 (最常用) | 128+15=143 |
| `SIGUSR1` | 10 | 用户自定义信号 1 | 脚本间通信、状态切换 | 128+10=138 |
| `SIGUSR2` | 12 | 用户自定义信号 2 | 脚本间通信 | 128+12=140 |
| `SIGPIPE` | 13 | 写入已关闭的管道 | 管道破裂处理 | 128+13=141 |
| `SIGALRM` | 14 | `alarm()` 定时器超时 | 超时控制 | 128+14=142 |
| `EXIT` | — | **Bash 伪信号**: Shell 任意方式退出时 | 资源清理 (最可靠) | 取决于触发退出的命令 |
| `ERR` | — | **Bash 伪信号**: 命令返回非零退出码时 | 错误追踪、堆栈打印 | 取决于失败命令 |
| `DEBUG` | — | **Bash 伪信号**: 每条命令执行前 | 细粒度调试跟踪 | — |
| `RETURN` | — | **Bash 伪信号**: 函数或 `source` 返回时 | 函数级别的清理 | — |

---

### 8.3 本章综合模板: 生产级脚本骨架

```bash
#!/usr/bin/env bash
# ==============================================================================
# 脚本名称: production_template.sh
# 描述:     生产级 Bash 脚本骨架, 集成本章所有工程化实践
# 版本:     1.0.0
# 依赖:     bash >= 5.0
# ==============================================================================

# --- 严格模式 (Strict Mode) ---
set -euo pipefail
set -E  # ERR trap 在函数中生效

# --- 调试模式 (按需开启) ---
# PS4='+(${BASH_SOURCE[0]##*/}:${LINENO}) ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'
# set -x

# --- 常量定义 ---
readonly SCRIPT_NAME="${BASH_SOURCE[0]##*/}"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_PID=$$
readonly LOG_FILE="/tmp/${SCRIPT_NAME%.sh}_${SCRIPT_PID}.log"
readonly REQUIRED_BASH_VERSION=5

# --- 版本检查 ---
if (( BASH_VERSINFO[0] < REQUIRED_BASH_VERSION )); then
    printf "[ERROR] 需要 Bash %d+, 当前版本: %s\n" \
           "${REQUIRED_BASH_VERSION}" "${BASH_VERSION}" >&2
    exit 1
fi

# --- 日志函数 ---
log() {
    local level="${1}"
    local message="${2}"
    printf "[%s] [%s] [%s:%d] %s\n" \
           "$(date '+%Y-%m-%dT%H:%M:%S')" \
           "${level}" \
           "${BASH_SOURCE[1]##*/}" \
           "${BASH_LINENO[0]}" \
           "${message}" | tee -a "${LOG_FILE}"
}

log_info()  { log "INFO " "$*"; }
log_warn()  { log "WARN " "$*" >&2; }
log_error() { log "ERROR" "$*" >&2; }

# --- 清理与信号处理 ---
cleanup() {
    local exit_code=$?
    log_info "开始清理流程 (退出码: ${exit_code})"
    # 在此添加资源释放逻辑: 删除临时文件、释放锁、关闭 FD 等
    [[ -d "${TMPDIR:-}" ]] && rm -rf "${TMPDIR}"
    log_info "清理完成"
    exit "${exit_code}"
}

trap cleanup EXIT
trap 'log_warn "收到 SIGINT, 正在退出..."; exit 130' SIGINT
trap 'log_warn "收到 SIGTERM, 正在退出..."; exit 143' SIGTERM
trap 'log_error "命令失败: 第 ${LINENO} 行, 退出码: $?"' ERR

# --- 参数解析 ---
usage() {
    cat << EOF
用法: ${SCRIPT_NAME} [选项] <参数>

选项:
  -h, --help        显示帮助信息
  -v, --verbose     开启详细输出
  -o, --output DIR  指定输出目录 (默认: /tmp)

示例:
  ${SCRIPT_NAME} --verbose --output /data input.txt
EOF
}

VERBOSE=0
OUTPUT_DIR="/tmp"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)    usage; exit 0 ;;
        -v|--verbose) VERBOSE=1; shift ;;
        -o|--output)
            OUTPUT_DIR="${2:?'--output 需要目录参数'}"
            shift 2
            ;;
        --output=*)
            OUTPUT_DIR="${1#--output=}"
            shift
            ;;
        --)           shift; break ;;
        -*)           log_error "未知选项: $1"; usage >&2; exit 1 ;;
        *)            break ;;
    esac
done

# --- 主逻辑 ---
main() {
    log_info "脚本启动: ${SCRIPT_NAME} (PID=${SCRIPT_PID})"
    (( VERBOSE )) && log_info "详细模式已开启"

    # 创建临时工作目录 (EXIT trap 会自动清理)
    export TMPDIR
    TMPDIR=$(mktemp -d)
    log_info "临时目录: ${TMPDIR}"

    # 在此编写实际业务逻辑
    log_info "主逻辑执行完毕"
}

main "$@"
```

---

> **Security/Safety Note**
>
> 1. **注入防御**: 永远对来自外部的变量加双引号 (`"${var}"`); 使用 `printf '%s' "${var}"` 而非 `echo ${var}` 处理不可信输入, 防止参数注入。
> 2. **临时文件安全**: 使用 `mktemp` 创建临时文件/目录, 而非手动拼接 `/tmp/name`, 避免符号链接攻击 (TOCTOU)。
> 3. **最小权限**: 避免脚本以 root 运行; 必须时使用 `sudo -u` 降权执行敏感操作。
> 4. **BASH_ENV 风险**: 确保 `BASH_ENV` 指向的文件权限为 `600` 或 `644` 且属主正确, 防止提权攻击。
> 5. **`eval` 禁令**: 在处理用户输入时, 严禁使用 `eval`, 以防代码注入; 使用数组和 `"$@"` 替代。
> 6. **`set -u` 保护**: 在脚本头部始终开启 `set -u`, 防止因变量名拼写错误导致静默的逻辑错误或危险的路径展开 (如 `rm -rf "${prefix}/"` 中 `prefix` 未定义)。
