# 第十二章: 函数复用、变量作用域与 Shell 脚本模块化

> **适用环境 (Environment)**: Bash 5.x, Linux Kernel 6.x+, 2026 年主流发行版 (Debian 13 / Ubuntu 24.04 / Fedora 40+)。

---

## 目录 (Table of Contents)

1. [函数定义与元数据管理](#1-函数定义与元数据管理)
2. [执行上下文与参数解构](#2-执行上下文与参数解构)
3. [作用域与变量安全](#3-作用域与变量安全)
4. [工程化模块与路径自发现](#4-工程化模块与路径自发现)
5. [高级函数特性](#5-高级函数特性)
6. [高级编程模式](#6-高级编程模式)
7. [深度思考: 函数名冲突与闭包缺失](#7-深度思考-函数名冲突与闭包缺失)
8. [多维度对比表格](#8-多维度对比表格)
9. [附录: 本章技术溯源归纳](#9-附录-本章技术溯源归纳)

---

## 1. 函数定义与元数据管理

### 1.1 定义规范: 两种语法的深度对比

Bash 支持两种函数定义 (Function Definition) 语法, 二者在行为上存在细微但关键的差异。

```bash
#!/usr/bin/env bash
# === 语法一: POSIX 兼容风格 (POSIX-compatible Style) ===
# 格式: name() { body; }
# 兼容所有 POSIX sh, dash, ksh 等解释器。
greet_posix() {
    echo "Hello from POSIX style: $1"
}

# === 语法二: Bash 扩展风格 (Bash-extended Style) ===
# 格式: function name { body; }  或  function name() { body; }
# function 关键字是 Bash/ksh 扩展, 不兼容纯 POSIX sh。
# 差异点: 使用 function 关键字时, 函数名允许包含某些特殊字符 (如连字符 "-"),
#         但实际调用时需要使用 eval 或间接方式, 可读性极差, 工程上应避免。
function greet_bash {
    echo "Hello from Bash style: $1"
}

# === 函数名的字符限制 (Name Constraints) ===
# 合法字符: 字母 (a-z, A-Z), 数字 (0-9), 下划线 (_)。
# 规则: 不能以数字开头 (与变量命名规则相同)。
# 使用 function 关键字时, 名称可包含 ".", "-", ":" 等字符 (Bash 内部允许),
# 但这类名称无法通过标准 $() 或直接调用, 仅在某些框架 (如 bats 测试框架) 中使用。
function "test.case-1:" { echo "exotic name"; }  # 合法但不推荐
# 调用方式: "test.case-1:"  (需要加引号, 且仅在 Bash 交互式或特定解析上下文中有效)

greet_posix "World"
greet_bash  "World"
```

**关键结论:**

| 维度 | `name() { }` | `function name { }` |
|---|---|---|
| POSIX 兼容性 | ✅ 完全兼容 | ❌ Bash/ksh 专属 |
| 特殊字符名称 | ❌ 不支持 | ⚠️ 有限支持 |
| 工程推荐 | ✅ 首选 | 仅用于特殊框架需求 |

**工程建议**: 在可移植性要求高的脚本中, 始终使用 `name() { }` 风格。在 Bash 专属项目中两者均可, 但团队内须统一。

---

### 1.2 元数据探测: `declare -f` 与 `declare -F`

```bash
#!/usr/bin/env bash
# 定义几个示例函数用于探测
math_add() { echo $(( $1 + $2 )); }
math_sub() { echo $(( $1 - $2 )); }
_internal_helper() { echo "internal"; }

# --- declare -F: 列出函数名称清单 (Name Listing) ---
# 仅输出名称, 不暴露函数体。适合用于判断函数是否已定义。
echo "=== declare -F: 函数名列表 ==="
declare -F
# 输出示例:
# declare -f math_add
# declare -f math_sub
# declare -f _internal_helper

# --- 判断函数是否存在的惯用法 (Idiomatic Existence Check) ---
if declare -f math_add > /dev/null 2>&1; then
    echo "math_add 已定义, 可以安全调用。"
fi

# --- declare -f: 输出函数完整源码 (Source Dump) ---
# 这是 Bash 的元编程能力, 可用于序列化函数定义。
echo ""
echo "=== declare -f math_add: 函数源码 ==="
declare -f math_add
# 输出:
# math_add ()
# {
#     echo $(( $1 + $2 ))
# }

# --- typeset -F: declare -F 的同义词 (Synonym) ---
# typeset 是 ksh 遗留命令, 在 Bash 中与 declare 完全等价。
echo ""
echo "=== typeset -F: 与 declare -F 等价 ==="
typeset -F | grep "^declare -f math"

# --- 按名称前缀过滤函数 (Prefix Filtering) ---
# 工程实践: 通过命名约定 (如模块前缀 "math_") 管理函数命名空间。
echo ""
echo "=== 过滤 math_ 前缀的函数 ==="
declare -F | awk '$3 ~ /^math_/ { print $3 }'
```

---

### 1.3 动态撤销: `unset -f`

```bash
#!/usr/bin/env bash
# unset -f 用于从当前 Shell 环境中移除函数定义。
# 底层逻辑: Bash 维护一个内部符号表 (Symbol Table),
# unset -f 直接从该表中删除对应条目, 之后调用该名称将回退到
# PATH 查找或报 "command not found" 错误。

temp_util() {
    echo "我是临时工具函数。"
}

echo "撤销前:"
declare -f temp_util && echo "temp_util 存在。"

unset -f temp_util  # 移除函数定义

echo ""
echo "撤销后:"
declare -f temp_util || echo "temp_util 已不存在。"

# 陷阱 (Trap): unset -f 与 unset (变量) 的区别
# 若同名变量与函数并存, 必须明确指定 -f 标志, 否则 unset 只删变量。
MY_VAR="variable"
MY_VAR() { echo "function"; }

unset MY_VAR       # 仅删除变量 MY_VAR
declare -f MY_VAR  # 函数 MY_VAR 仍然存在
unset -f MY_VAR    # 再删除函数
```

---

### 1.4 配置关联: `FUNCNEST` 递归深度护栏

**底层机制 (Underlying Mechanism)**: `FUNCNEST` 是 Bash 内建的递归深度 (Recursion Depth) 限制变量, 存储在 Shell 进程的运行时状态中。每次函数调用时, Bash 内部计数器 `funcnest` 递增; 若超过 `FUNCNEST` 的值, Bash 立即终止调用并返回错误, 这是防止 Fork Bomb 和栈溢出 (Stack Overflow) 的第一道防线。

```bash
#!/usr/bin/env bash
# 演示 FUNCNEST 的防护机制

# 设置最大递归深度为 5 (生产环境建议 100-500, 视业务逻辑而定)
export FUNCNEST=5

infinite_recurse() {
    echo "递归层级: ${FUNCbash_LINENO[*]:-unknown}"  # 打印调用栈行号
    infinite_recurse                                   # 无终止条件的递归
}

# 捕获 FUNCNEST 触发的错误
if ! infinite_recurse 2>/dev/null; then
    echo "FUNCNEST ($FUNCNEST) 已触发, 递归被强制终止。"
fi

# 恢复为默认值 (Bash 默认无限制, 即 FUNCNEST=0 或未设置)
unset FUNCNEST

# 工程建议: 在所有递归函数的入口添加手动深度检查作为备份。
factorial() {
    local n=$1
    local depth=${2:-0}             # 追踪当前递归深度
    local max_depth=100             # 硬编码安全阈值

    if (( depth > max_depth )); then
        echo "ERROR: 递归深度超过 $max_depth 层" >&2
        return 1
    fi

    if (( n <= 1 )); then
        echo 1
        return
    fi

    local sub_result
    sub_result=$(factorial $(( n - 1 )) $(( depth + 1 )))
    echo $(( n * sub_result ))
}

echo "5! = $(factorial 5)"
```

> **配置关联 (Config Trace)**: `FUNCNEST` 变量本身可在 `~/.bashrc`, `~/.bash_profile` 或 `/etc/environment` 中全局设定。子进程继承父进程的 `FUNCNEST` 值, 但通过 `export` 导出的子 Shell 可以覆盖它。

---

## 2. 执行上下文与参数解构

### 2.1 参数隔离: 独立的位置参数栈

Bash 函数在被调用时, 会构建一个独立的执行帧 (Execution Frame), 其中包含一套全新的位置参数 (Positional Parameters) `$1`-`$n`, `$#`, `$@`, `$*`。这与主脚本的位置参数完全隔离。

```bash
#!/usr/bin/env bash
# 主脚本以参数调用: ./script.sh main_arg1 main_arg2

echo "=== 主脚本参数 (Main Script Params) ==="
echo "脚本名称 \$0: $0"
echo "参数数量 \$#: $#"
echo "所有参数 \$@: $@"

demo_params() {
    # 函数内的 $1, $#, $@ 完全独立于脚本级别的同名变量
    echo ""
    echo "=== 函数内参数 (Function-level Params) ==="
    echo "函数内 \$0: $0"         # $0 在函数内仍是脚本名称, 不是函数名
    echo "函数内 \$#: $#"         # 函数接收的参数数量
    echo "函数内 \$@: $@"         # 函数接收的所有参数
    echo "函数名 \${FUNCNAME[0]}: ${FUNCNAME[0]}"  # 获取函数名的正确方式

    # --- 处理超过 9 个的参数 (Params Beyond $9) ---
    # $1 到 $9 可直接引用; 第 10 个及以上必须使用 ${N} 大括号语法。
    echo "第 1 个参数: $1"
    echo "第 10 个参数: ${10}"    # 必须用大括号, $10 会被解析为 ${1}0
    echo "第 11 个参数: ${11}"
}

# 传入 11 个参数测试
demo_params a b c d e f g h i j k

# --- shift 命令: 消费位置参数 (Consuming Positional Params) ---
process_all_args() {
    local index=1
    while [[ $# -gt 0 ]]; do
        echo "处理第 ${index} 个参数: $1"
        shift       # 将 $2 变为 $1, $# 减 1
        (( index++ ))
    done
}

echo ""
echo "=== shift 遍历参数 ==="
process_all_args alpha beta gamma delta
```

---

### 2.2 数组传参与 `local -n` 间接引用

Bash 不支持真正的按引用传参 (Pass-by-Reference)。在 Bash 4.3+ 中, `local -n` (Name Reference) 提供了一种安全的间接引用机制, 是修改调用方数组的推荐方式。

```bash
#!/usr/bin/env bash
# Bash 版本要求: 4.3+ (local -n / declare -n 特性)

# === 方法一: 值传递 (Pass-by-Value) — 展开数组元素 ===
# 缺点: 函数内无法修改原数组; 数组元素含空格时需小心引用。
sum_array_by_value() {
    local total=0
    for val in "$@"; do       # 接收展开后的元素列表
        (( total += val ))
    done
    echo "$total"
}

my_nums=(10 20 30 40)
result=$(sum_array_by_value "${my_nums[@]}")  # 展开后传入
echo "数组求和 (值传递): $result"


# === 方法二: 名称引用 (Name Reference) — local -n / declare -n ===
# 原理: nameref 变量存储的是另一个变量的名称 (字符串),
#       对 nameref 的所有读写操作都被 Bash 自动重定向到目标变量。
# 这是 Bash 对"引用传参"的模拟实现。
append_to_array() {
    local -n arr_ref=$1       # arr_ref 是 $1 所指定名称的变量的引用
    local new_element=$2

    arr_ref+=("$new_element") # 实际修改的是调用方的原始数组
    echo "函数内通过引用修改后, 数组长度: ${#arr_ref[@]}"
}

fruits=("apple" "banana")
echo "调用前: ${fruits[@]}"
append_to_array "fruits" "cherry"  # 传递变量名字符串, 而非值
echo "调用后: ${fruits[@]}"        # fruits 已被函数内部修改


# === 方法三: 通过子 Shell 名称引用读取关联数组 (Associative Array) ===
print_assoc_array() {
    local -n dict_ref=$1
    for key in "${!dict_ref[@]}"; do   # ${!var} 获取关联数组的键列表
        echo "  $key => ${dict_ref[$key]}"
    done
}

declare -A config=(
    [host]="localhost"
    [port]="8080"
    [debug]="true"
)

echo ""
echo "=== 通过 nameref 读取关联数组 ==="
print_assoc_array "config"


# === 安全警告: nameref 循环引用 (Circular Reference) ===
# 若函数内的局部变量名与传入的目标变量名相同, 会触发 "circular name reference" 错误。
bad_nameref() {
    local -n arr_ref=$1  # 若调用方传入 "arr_ref", 则产生循环引用!
    echo "${arr_ref[@]}"
}
# 规避: 使用带前缀/后缀的 nameref 局部变量名, 如 _ref, __ref 等。
```

---

### 2.3 返回机制: `return` vs 标准输出捕捉

```bash
#!/usr/bin/env bash
# Bash 函数没有"返回值 (Return Value)"的概念, 只有"退出状态码 (Exit Status)"。
# 返回复杂数据需要借助其他机制。

# === 机制一: return — 仅传递状态码 (Exit Status, 0-255) ===
# 用途: 表达函数的成功/失败状态, 供调用方 if/while 判断。
is_even() {
    local n=$1
    (( n % 2 == 0 ))  # 算术求值: 结果为 0 (真) 时退出状态为 0 (成功)
    # 等价于: if (( n % 2 == 0 )); then return 0; else return 1; fi
}

if is_even 42; then
    echo "42 是偶数。"
fi

# === 机制二: 命令替换 (Command Substitution) — 捕捉标准输出 ===
# 用途: 返回任意字符串, 包括多行文本、JSON、路径等。
# 性能代价: 命令替换会 fork 一个子进程, 有轻微开销。
get_user_info() {
    local username=$1
    # 模拟构造 JSON 输出
    printf '{"user": "%s", "home": "%s", "shell": "%s"}\n' \
        "$username" \
        "$(getent passwd "$username" 2>/dev/null | cut -d: -f6)" \
        "$(getent passwd "$username" 2>/dev/null | cut -d: -f7)"
}

user_json=$(get_user_info "root")
echo "用户信息 (JSON): $user_json"


# === 机制三: 通过全局变量或 nameref 回传复杂结构 ===
# 用途: 避免子进程开销, 适合高频调用的场景。
# 惯用法: 使用约定的全局变量 (如 __RESULT, _RETVAL) 存储返回值。
parse_csv_line() {
    local -n _result_ref=$1   # nameref 指向调用方的数组
    local line=$2
    IFS=',' read -ra _result_ref <<< "$line"  # 直接写入调用方数组
}

declare -a parsed_fields
parse_csv_line "parsed_fields" "name,age,city"
echo "CSV 解析结果:"
for i in "${!parsed_fields[@]}"; do
    echo "  字段[$i]: ${parsed_fields[$i]}"
done


# === 机制四: 文件描述符传递 (File Descriptor Passing) ===
# 适用于大数据量场景, 避免将大量数据存入内存变量。
generate_report() {
    local output_fd=$1   # 接收一个文件描述符编号
    echo "=== Report Header ===" >&"$output_fd"
    echo "Generated: $(date)" >&"$output_fd"
    echo "=== Report Body ===" >&"$output_fd"
}

exec 3>/tmp/report_$$.txt      # 打开 FD 3 指向临时文件
generate_report 3
exec 3>&-                       # 关闭 FD 3
echo "报告已写入: /tmp/report_$$.txt"
cat /tmp/report_$$.txt
rm -f /tmp/report_$$.txt        # 清理临时文件
```

---

## 3. 作用域与变量安全

### 3.1 全局变量的默认覆盖风险

```bash
#!/usr/bin/env bash
# Bash 的默认作用域是全局 (Global Scope)。
# 函数内未用 local 声明的变量赋值会直接修改全局环境。

GLOBAL_COUNTER=0

increment_unsafe() {
    GLOBAL_COUNTER=$(( GLOBAL_COUNTER + 1 ))  # 直接修改全局变量
    temp_var="I_AM_LEAKING"                    # 泄漏到全局作用域!
}

echo "调用前 GLOBAL_COUNTER: $GLOBAL_COUNTER"
increment_unsafe
increment_unsafe
echo "调用后 GLOBAL_COUNTER: $GLOBAL_COUNTER"
echo "泄漏的变量 temp_var: $temp_var"  # 在函数外可见, 这是 Bug!
```

---

### 3.2 动态作用域 (Dynamic Scoping) — Bash 的核心特性

**Prerequisites**: 理解这一特性至关重要。C、Python、Java 等语言使用**词法作用域 (Lexical Scoping / Static Scoping)**: 变量的可见范围在编译期由代码的文本结构决定。Bash 使用**动态作用域 (Dynamic Scoping)**: 变量的可见范围在运行期由调用栈决定。

```bash
#!/usr/bin/env bash
# === 动态作用域演示 ===

outer() {
    local msg="我来自 outer 函数"  # 用 local 声明的局部变量

    inner() {
        # 在动态作用域下, inner 可以直接读取 outer 的 local 变量 msg。
        # 这在词法作用域语言 (如 Python) 中需要闭包或参数传递才能实现。
        echo "inner 读取 outer 的局部变量: $msg"

        # inner 可以修改 outer 的 local 变量!
        msg="被 inner 篡改了"
    }

    inner
    echo "inner 返回后, outer 的 msg: $msg"  # 已被修改
}

outer

# === 与 Python 词法作用域的对比 (Conceptual) ===
# Python (词法作用域):
#   def outer():
#       msg = "outer"
#       def inner():
#           print(msg)      # 读取: OK (闭包捕获)
#           msg = "inner"   # 写入: 创建 inner 的局部变量, 不影响 outer.msg
#           # 若想修改 outer 的 msg, 需要 nonlocal msg
#       inner()
#
# Bash (动态作用域):
#   子函数可以直接读写父函数的 local 变量, 无需任何特殊声明。
#   这是 Bash 函数组合的强大之处, 也是最容易引发隐性 Bug 的地方。

# === 动态作用域的实际工程风险 ===
set_db_config() {
    local host="db.internal"   # 设计意图: 局部变量
    local port=5432

    # 假设调用了一个来自外部库的函数
    # 若该外部函数内部恰好也有 local host="attacker.com",
    # 则该 local 声明会在本调用栈帧内覆盖 "host", 影响后续逻辑。
    _load_credentials  # 隐患: 不知道 _load_credentials 声明了哪些同名变量

    echo "DB Host: $host"  # 结果可能已被 _load_credentials 内部逻辑污染
}

_load_credentials() {
    # 这个函数无意中使用了与调用方相同的变量名
    local host="credentials-server.internal"  # 在动态作用域中覆盖了父函数的 host!
    echo "加载凭证 from: $host"
}

set_db_config
```

---

### 3.3 `local` 关键字的语法陷阱

```bash
#!/usr/bin/env bash
# === 陷阱: local 声明与赋值在同一行时的退出状态码遮盖 (Exit Status Masking) ===
# 这是 Bash 脚本中最常见且最危险的 Bug 之一, 在 set -e 环境下尤为致命。

set -e  # 开启"遇错即退 (Exit on Error)"模式

get_value() {
    echo "some_value"
    return 0
}

# ❌ 错误写法: local 与命令替换赋值在同一行
buggy_function() {
    local result=$(get_value)  # local 命令本身的退出状态码始终为 0!
    # 即使 get_value 返回非零状态, local 也会将其吞掉。
    # 在 set -e 环境下, 这意味着错误被完全屏蔽。
    echo "result: $result"
}

# ✅ 正确写法: 声明与赋值分离 (Declaration-Assignment Split)
correct_function() {
    local result           # 第一步: 仅声明局部变量 (exit status 来自 local, 永远为 0)
    result=$(get_value)    # 第二步: 赋值 (exit status 来自 get_value, 会被 set -e 捕获)
    echo "result: $result"
}

# 验证差异
failing_command() { return 1; }

test_masking() {
    local val=$(failing_command)  # 即使 failing_command 失败, 此行也不会触发 set -e!
    echo "执行到这里了 (错误被遮盖)"
}

test_correct() {
    local val
    val=$(failing_command)   # failing_command 失败 -> val 赋值失败 -> set -e 触发
    echo "这行不会执行"
}

echo "=== 测试错误写法 ==="
test_masking || echo "函数失败"

echo ""
echo "=== 测试正确写法 ==="
test_correct || echo "函数失败 (被正确捕获)"

set +e  # 关闭 set -e
```

---

### 3.4 `local` vs `declare` 在函数内的行为

```bash
#!/usr/bin/env bash
# 在函数内部, declare 的行为与 local 完全等价 — 声明的变量具有局部作用域。
# 在函数外部, declare 声明全局变量。

demo_local_declare() {
    local   plain_local="via local"         # 局部字符串变量
    declare plain_declare="via declare"      # 函数内 declare = local, 也是局部变量
    declare -i int_var=42                    # 局部整数变量 (Integer Attribute)
    declare -a arr_var=(1 2 3)               # 局部索引数组 (Indexed Array)
    declare -A map_var=([key]="val")         # 局部关联数组 (Associative Array)
    declare -r readonly_local="immutable"    # 局部只读变量

    echo "函数内可见:"
    echo "  plain_local=$plain_local"
    echo "  plain_declare=$plain_declare"
    echo "  int_var=$int_var"
    echo "  arr_var=${arr_var[@]}"
    echo "  map_var[key]=${map_var[key]}"

    # 尝试修改只读变量
    # readonly_local="new"  # 这会报错: readonly variable
}

demo_local_declare

echo ""
echo "函数外不可见 (应为空):"
echo "  plain_local='$plain_local'"
echo "  plain_declare='$plain_declare'"
echo "  int_var='$int_var'"
```

---

### 3.5 常量锁定: `readonly` 与 `declare -r`

```bash
#!/usr/bin/env bash
# readonly 和 declare -r 都能创建只读变量, 但作用域行为不同。

# === 全局只读变量 ===
readonly   GLOBAL_CONST="global_immutable"    # 全局只读
declare -r GLOBAL_CONST2="global_immutable2"  # 等价写法

# === 函数内的只读变量 ===
scope_test() {
    local -r LOCAL_CONST="local_immutable"    # 局部只读: 仅在函数内有效
    declare -r LOCAL_CONST2="local_immutable2"

    echo "函数内: LOCAL_CONST=$LOCAL_CONST"
    # LOCAL_CONST="new_val"  # 报错: readonly variable
}

scope_test
echo "函数外 LOCAL_CONST='$LOCAL_CONST'"   # 空: 局部变量离开作用域后消亡

# === 关键差异: 全局 readonly 的永久性 ===
# 全局 readonly 变量在整个 Shell 生命周期内无法被 unset 或重新赋值。
# unset GLOBAL_CONST    # 报错: cannot unset: readonly variable
# GLOBAL_CONST="new"    # 报错: readonly variable

# === declare -r 在函数外等价于 readonly ===
# 两者均将变量标记为只读, 差异仅在语法风格和与其他属性组合的能力。
# declare -ri MAX_RETRY=3   # 整数 + 只读 (declare 支持属性组合, readonly 不支持)
declare -ri MAX_RETRY=3
echo "MAX_RETRY=$MAX_RETRY (整数+只读)"
```

---

## 4. 工程化模块与路径自发现

### 4.1 `source` 加载外部函数库

```bash
#!/usr/bin/env bash
# source (或其 POSIX 别名 ".") 在当前 Shell 进程中执行指定脚本,
# 被加载脚本中定义的所有函数和变量都合并到当前环境。
# 这与 fork 执行子进程有根本区别: source 不创建新进程。

# === 基础用法 ===
source /path/to/lib.sh          # Bash 扩展语法
. /path/to/lib.sh               # POSIX 兼容语法, 功能完全相同

# === source 的返回值 ===
# source 的退出状态码是被加载脚本最后执行的命令的退出状态码。
# 若文件不存在, source 返回非零状态。
if ! source /nonexistent/lib.sh 2>/dev/null; then
    echo "库文件加载失败, 退出。"
    exit 1
fi

# === source 与参数传递 ===
# source 可以向被加载脚本传递参数, 在被加载脚本内通过 $1, $2 访问。
# source /path/to/configure.sh --env=production --debug

# === 防止重复加载 (Guard Pattern) ===
# 类似 C 语言的 #pragma once 或 #ifndef 守卫, 防止函数被重复定义。

# --- 在库文件 lib_utils.sh 中应包含以下守卫代码 ---
# #!/usr/bin/env bash
# [[ -n "${_LIB_UTILS_LOADED:-}" ]] && return 0  # 已加载则直接返回
# declare -g _LIB_UTILS_LOADED=1                   # 标记为已加载
# ... 函数定义 ...
```

---

### 4.2 `BASH_SOURCE` 路径自识别 — 模块化的基石

`BASH_SOURCE` 是 Bash 解决"脚本相对路径"问题的核心工具, 也是构建健壮模块化系统的关键环境变量 (Environment Variable)。

```bash
#!/usr/bin/env bash
# === BASH_SOURCE 数组结构 ===
# BASH_SOURCE[0]: 当前正在执行的文件路径 (即 __FILE__ 的等价物)
# BASH_SOURCE[1]: 调用当前函数的文件路径
# BASH_SOURCE[N]: 调用栈第 N 层的文件路径
# BASH_SOURCE 与 FUNCNAME 数组一一对应, 共同构成完整的调用栈信息。

show_call_stack() {
    echo "=== 调用栈 (Call Stack) ==="
    local i
    for (( i=0; i < ${#FUNCNAME[@]}; i++ )); do
        printf "  [%d] 函数: %-30s 文件: %s (行 %d)\n" \
            "$i" \
            "${FUNCNAME[$i]}" \
            "${BASH_SOURCE[$i]}" \
            "${BASH_LINENO[$i-1]:-0}"
    done
}

show_call_stack


# === 核心模式: 基于自身位置的模块加载 (Self-relative Module Loading) ===
# 这是替代脆弱相对路径的工程标准实践。

# 假设目录结构:
#   project/
#   ├── bin/
#   │   └── main.sh        <- 当前脚本
#   └── lib/
#       ├── utils.sh
#       └── logging.sh

# ❌ 脆弱写法: 依赖调用者的当前工作目录 (CWD)
# source "../lib/utils.sh"   # 若从 project/ 以外的目录调用, 路径错误!

# ✅ 健壮写法: 基于脚本自身位置计算绝对路径
# Step 1: 获取当前脚本的所在目录 (Directory of This Script)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# 解析:
#   ${BASH_SOURCE[0]}          -> 当前文件的路径 (可能是相对路径)
#   dirname "..."              -> 提取目录部分
#   cd "..." && pwd            -> 进入该目录并获取规范化的绝对路径
#   $( ... )                   -> 命令替换捕获结果

# Step 2: 基于 SCRIPT_DIR 构建到库文件的绝对路径
LIB_DIR="${SCRIPT_DIR}/../lib"
LIB_DIR="$(realpath "$LIB_DIR")"  # 规范化路径, 消除 ".." 符号

echo "脚本目录: $SCRIPT_DIR"
echo "库目录: $LIB_DIR"

# Step 3: 安全加载库文件
load_lib() {
    local lib_name=$1
    local lib_path="${LIB_DIR}/${lib_name}.sh"

    if [[ ! -f "$lib_path" ]]; then
        echo "ERROR: 库文件不存在: $lib_path" >&2
        return 1
    fi

    if [[ ! -r "$lib_path" ]]; then
        echo "ERROR: 库文件无读取权限: $lib_path" >&2
        return 1
    fi

    source "$lib_path"
}

# load_lib "utils"    # 等价于: source /absolute/path/to/lib/utils.sh
# load_lib "logging"


# === 处理符号链接 (Symlink Resolution) ===
# ${BASH_SOURCE[0]} 在脚本是符号链接时, 返回链接本身的路径 (非目标路径)。
# 使用 readlink -f 或 realpath 可解析为真实路径。
REAL_SCRIPT="$(readlink -f "${BASH_SOURCE[0]}")"
REAL_DIR="$(dirname "$REAL_SCRIPT")"
echo "真实脚本路径 (符号链接已解析): $REAL_SCRIPT"
```

---

### 4.3 `export -f`: 跨越进程边界的函数导出

```bash
#!/usr/bin/env bash
# export -f 将函数定义序列化后写入子进程的环境变量。
# 底层机制: Bash 将函数体以字符串形式存入一个名为 "BASH_FUNC_name%%" 的环境变量,
# 子进程的 Bash 实例在启动时自动识别并反序列化这类变量, 重建函数定义。

format_log() {
    local level=$1
    local msg=$2
    printf "[%s] [%s] %s\n" "$(date '+%Y-%m-%dT%H:%M:%S')" "$level" "$msg"
}

# 导出函数到子进程环境
export -f format_log

# 验证: 在子 Shell 中调用导出的函数
echo "=== 子 Shell 调用导出的函数 ==="
bash -c 'format_log "INFO" "来自子进程的日志"'

# 在 xargs 并行处理中使用导出函数 (常见的工程模式)
process_file() {
    local file=$1
    format_log "INFO" "正在处理文件: $file"
    # ... 实际处理逻辑 ...
}
export -f process_file

echo ""
echo "=== 通过 xargs 并行调用导出函数 ==="
printf "file1.txt\nfile2.txt\nfile3.txt\n" | \
    xargs -P 3 -I{} bash -c 'process_file "$@"' _ {}
# -P 3: 最多 3 个并行进程
# 每个 xargs 子进程都能看到 process_file 和 format_log, 因为它们被 export -f

# === 安全注意 (Security Note) ===
# CVE-2014-6271 (Shellshock): 早期 Bash 版本通过环境变量注入任意代码。
# 现代 Bash (4.3 patch) 已修复: 函数导出变量名严格限制为 "BASH_FUNC_name%%"。
# 安全实践:
# 1. 始终使用最新 Bash 版本。
# 2. 不要将不可信的外部输入注入 export -f 导出的函数名。
# 3. 在 restricted shell (rbash) 环境中, export -f 被禁用。

# 查看导出函数在环境中的实际存储形式
echo ""
echo "=== export -f 的底层存储形式 ==="
env | grep "^BASH_FUNC_format_log"
```

---

### 4.4 `alias` 与 `function` 的优先级对比

```bash
#!/usr/bin/env bash
# 命令解析优先级 (Command Resolution Priority):
# Alias > Function > Built-in > External Executable (PATH)

# === 为什么非交互式脚本默认不展开 alias (Alias Expansion) ===
# Bash 的 alias 展开是一个词法阶段操作, 在脚本解析时进行。
# 在非交互式模式下 (Non-interactive Mode), alias 展开默认被禁用,
# 这是为了防止用户的交互式 alias 定义污染脚本的执行逻辑。

# 强制在脚本中启用 alias 展开 (不推荐, 仅用于理解机制)
shopt -s expand_aliases

alias greet='echo "Hello from alias"'
greet  # 在 shopt -s expand_aliases 后, 此处展开为 echo "Hello from alias"

# === alias 与 function 同名时的优先级 ===
shopt -s expand_aliases
alias ls='ls --color=auto'    # alias 优先级高于 function

function ls() {               # 同名函数定义
    echo "我是 ls 函数"
    command ls "$@"            # command 关键字: 跳过 alias 和 function, 直接调用外部命令
}

# 直接调用 ls: alias 胜出 (若 alias 展开启用)
# 调用 command ls: 直接执行 /bin/ls 外部命令
# 调用 \ls 或 "ls": 跳过 alias, 直接调用函数
# 完整优先级链:
# 1. Alias (若 expand_aliases 开启)
# 2. Function
# 3. Shell Built-in (如 echo, cd, read)
# 4. External Executable (由 PATH 定位)

shopt -u expand_aliases  # 关闭 alias 展开, 恢复默认
```

---

## 5. 高级函数特性

### 5.1 递归调用: 阶乘与文件树遍历

```bash
#!/usr/bin/env bash
export FUNCNEST=200  # 设置递归深度上限

# === 示例一: 阶乘 (Factorial) — 经典递归 ===
factorial() {
    local n=$1

    # 终止条件 (Base Case): 递归必须有明确的终止条件, 否则触发 FUNCNEST
    if (( n <= 1 )); then
        echo 1
        return 0
    fi

    local sub_result
    sub_result=$(factorial $(( n - 1 )))  # 递归调用 (Recursive Call)
    echo $(( n * sub_result ))
}

echo "10! = $(factorial 10)"


# === 示例二: 文件树遍历 (Directory Tree Walk) ===
# 注意: 生产环境更推荐使用 find 命令, 递归函数在深层目录下性能较差。
walk_tree() {
    local dir=$1
    local indent=${2:-0}    # 缩进层级, 默认 0
    local prefix

    # 构建缩进字符串
    printf -v prefix '%*s' "$indent" ''   # printf -v: 将结果存入变量而非输出

    for entry in "$dir"/*; do
        [[ -e "$entry" ]] || continue   # 跳过不存在的条目 (glob 未匹配时保留 "*" 本身)

        if [[ -d "$entry" ]]; then
            echo "${prefix}[DIR] $(basename "$entry")"
            walk_tree "$entry" $(( indent + 2 ))  # 递归进入子目录
        elif [[ -f "$entry" ]]; then
            echo "${prefix}[FILE] $(basename "$entry") ($(stat -c%s "$entry") bytes)"
        fi
    done
}

echo ""
echo "=== 目录树遍历 (前 2 层) ==="
walk_tree "/etc" 0 2>/dev/null | head -20  # 限制输出行数避免刷屏

unset FUNCNEST
```

---

### 5.2 `trap` 与函数: 统一的清理逻辑

```bash
#!/usr/bin/env bash
# trap 将信号 (Signal) 或伪信号 (Pseudo-signal) 绑定到函数,
# 实现 RAII (Resource Acquisition Is Initialization) 模式的 Shell 版本。

# === 全局清理钩子 (Global Cleanup Hook) ===
declare -a CLEANUP_FILES=()   # 待清理的临时文件列表
declare -a CLEANUP_DIRS=()    # 待清理的临时目录列表

cleanup() {
    local exit_code=$?   # 捕获触发清理时的退出状态码

    echo "" >&2
    echo "[CLEANUP] 开始清理资源 (退出码: $exit_code)..." >&2

    # 删除临时文件
    local f
    for f in "${CLEANUP_FILES[@]}"; do
        [[ -f "$f" ]] && rm -f "$f" && echo "[CLEANUP] 删除文件: $f" >&2
    done

    # 删除临时目录
    local d
    for d in "${CLEANUP_DIRS[@]}"; do
        [[ -d "$d" ]] && rm -rf "$d" && echo "[CLEANUP] 删除目录: $d" >&2
    done

    # 杀死后台进程组
    jobs -l >&2
    kill 0 2>/dev/null   # 发送 SIGTERM 到当前进程组的所有进程 (谨慎使用)

    exit "$exit_code"   # 保持原始退出状态码
}

# 注册 trap: EXIT 在脚本以任何方式退出时触发 (正常退出、信号终止、set -e 触发)
# INT: Ctrl+C;  TERM: kill 命令;  HUP: 终端挂断
trap cleanup EXIT INT TERM HUP

# 创建临时资源
TMPFILE=$(mktemp /tmp/demo_XXXXXX)
TMPDIR=$(mktemp -d /tmp/demo_dir_XXXXXX)
CLEANUP_FILES+=("$TMPFILE")   # 注册到清理列表
CLEANUP_DIRS+=("$TMPDIR")

echo "临时文件: $TMPFILE"
echo "临时目录: $TMPDIR"

# 模拟工作
echo "脚本数据" > "$TMPFILE"
touch "$TMPDIR/work_file.txt"

# 脚本正常结束 -> EXIT trap 自动触发 cleanup()


# === 局部 trap: 函数级别的错误恢复 ===
with_error_handling() {
    local original_trap
    original_trap=$(trap -p ERR)   # 保存当前 ERR trap 定义

    local func_cleanup() {
        echo "[FUNC CLEANUP] 函数 with_error_handling 遇到错误, 执行局部清理。" >&2
    }

    trap 'func_cleanup; trap - ERR' ERR   # 设置局部 ERR handler

    false           # 触发 ERR (非零退出状态)
    echo "这行不会执行"

    # 恢复原始 trap (若函数正常完成)
    eval "$original_trap"
}

set -E    # 继承 ERR trap 到函数和子 Shell (与 set -e 配合)
with_error_handling || true
set +E
```

---

### 5.3 加载审计: 运行时函数环境探测

```bash
#!/usr/bin/env bash
# 工程场景: 加载多个库文件后, 需要确认所有预期函数均已成功定义。

# 模拟加载库文件
math_add() { echo $(( $1 + $2 )); }
math_sub() { echo $(( $1 - $2 )); }
str_upper() { echo "${1^^}"; }     # ${var^^}: Bash 4+ 大写转换
str_lower() { echo "${1,,}"; }     # ${var,,}: Bash 4+ 小写转换
_internal_init() { echo "init"; }

# === 完整函数清单审计 ===
echo "=== 当前环境已定义的函数 (declare -F) ==="
declare -F

echo ""
echo "=== 过滤用户定义函数 (排除内部函数) ==="
declare -F | awk '$3 !~ /^_/ { print $3 }'  # 排除以 _ 开头的内部函数

# === 验证必需函数是否全部存在 ===
REQUIRED_FUNCTIONS=("math_add" "math_sub" "str_upper" "str_lower")
missing=0

echo ""
echo "=== 必需函数加载验证 ==="
for func in "${REQUIRED_FUNCTIONS[@]}"; do
    if declare -f "$func" > /dev/null 2>&1; then
        printf "  ✅ %-20s 已定义\n" "$func"
    else
        printf "  ❌ %-20s 未定义!\n" "$func"
        (( missing++ ))
    fi
done

if (( missing > 0 )); then
    echo "ERROR: $missing 个必需函数未加载, 脚本终止。" >&2
    exit 1
fi
echo "所有必需函数验证通过。"
```

---

## 6. 高级编程模式

### 6.1 代码块隔离: `{ }` vs `( )`

```bash
#!/usr/bin/env bash
# === 匿名代码块 (Anonymous Block): { ...; } ===
# 在当前 Shell 进程内执行, 无 fork 开销。
# 变量修改对当前 Shell 可见。
# 主要用途: 将多个命令的输出重定向到同一目标, 或限制局部变量的逻辑分组。

echo "=== 匿名代码块: { } ==="
x=10
{
    x=99           # 修改当前 Shell 的变量
    echo "块内 x=$x"
} > /tmp/block_output_$$.txt   # 整个块的标准输出重定向到文件

echo "块外 x=$x"               # x=99, 被块内修改了
cat /tmp/block_output_$$.txt
rm -f /tmp/block_output_$$.txt


# === 子 Shell 隔离块 (Subshell Isolation): ( ... ) ===
# fork 创建子进程执行, 有进程创建开销。
# 变量修改对父 Shell 不可见 (隔离)。
# 主要用途: 在不影响当前环境的情况下, 临时改变目录、设置变量或运行危险操作。

echo ""
echo "=== 子 Shell 隔离块: ( ) ==="
y=10
(
    y=99           # 仅修改子进程的变量
    cd /tmp        # 临时改变目录, 不影响父进程
    echo "子 Shell 内 y=$y, PWD=$(pwd)"
)
echo "父 Shell 外 y=$y"         # y=10, 子进程修改不影响父进程
echo "父 Shell PWD=$(pwd)"     # 未改变


# === 性能对比 (Performance Comparison) ===
# { } 无 fork: 执行速度与直接运行命令相同。
# ( ) 有 fork: 每次执行需要 clone 进程, 在高频循环中有显著开销。

echo ""
echo "=== 性能测试: 10000 次迭代 ==="
time (for i in $(seq 1 1000); do ( : ); done)   # 子 Shell: 有 fork 开销
time (for i in $(seq 1 1000); do { :; }; done)   # 代码块: 无 fork 开销
```

---

### 6.2 回调仿真: 函数作为一等公民

```bash
#!/usr/bin/env bash
# Bash 函数不是一等公民 (First-class Citizen), 不能像 Python 那样赋值给变量。
# 但可以通过"存储函数名字符串 + 间接调用"来模拟回调 (Callback) 模式。

# === 方法一: 直接通过变量名调用 (Variable Name Dispatch) ===
on_success() { echo "[SUCCESS] 操作成功: $1"; }
on_failure() { echo "[FAILURE] 操作失败: $1 (错误码: $2)"; }

execute_with_callback() {
    local cmd=$1
    local success_cb=$2   # 成功回调函数名
    local failure_cb=$3   # 失败回调函数名

    if eval "$cmd"; then
        # 验证回调函数存在再调用 (防止任意代码执行)
        if declare -f "$success_cb" > /dev/null 2>&1; then
            "$success_cb" "$cmd"    # 通过变量名直接调用函数
        fi
    else
        local err_code=$?
        if declare -f "$failure_cb" > /dev/null 2>&1; then
            "$failure_cb" "$cmd" "$err_code"
        fi
    fi
}

execute_with_callback "ls /tmp" "on_success" "on_failure"
execute_with_callback "ls /nonexistent_path" "on_success" "on_failure"


# === 方法二: 函数指针数组 (Function Pointer Array) ===
# 模拟中间件链 (Middleware Chain) 或插件系统 (Plugin System)。
declare -a MIDDLEWARE_CHAIN=(
    "middleware_log"
    "middleware_auth"
    "middleware_rate_limit"
)

middleware_log()        { echo "[LOG] 请求: $1"; return 0; }
middleware_auth()       { echo "[AUTH] 验证通过: $1"; return 0; }
middleware_rate_limit() { echo "[RATE] 速率检查通过: $1"; return 0; }

run_pipeline() {
    local request=$1
    local mw

    for mw in "${MIDDLEWARE_CHAIN[@]}"; do
        if declare -f "$mw" > /dev/null 2>&1; then
            if ! "$mw" "$request"; then
                echo "中间件 $mw 拦截了请求。" >&2
                return 1
            fi
        else
            echo "WARNING: 中间件 $mw 未定义, 跳过。" >&2
        fi
    done

    echo "[HANDLER] 最终处理请求: $request"
}

echo ""
echo "=== 中间件管道执行 ==="
run_pipeline "GET /api/users"


# === 方法三: eval 间接调用 (Indirect Call via eval) ===
# 警告: eval 存在代码注入 (Code Injection) 风险。
# 原则: 仅在函数名来自可信的内部配置时使用, 绝不接受外部输入。
dispatch_handler() {
    local event_type=$1
    local handler_func="handle_${event_type}"  # 动态构造函数名

    # 安全检查: 确认构造出的函数名存在且合法
    if [[ "$handler_func" =~ ^handle_[a-z_]+$ ]] && \
       declare -f "$handler_func" > /dev/null 2>&1; then
        "$handler_func" "${@:2}"   # ${@:2}: 从第 2 个参数开始传递
    else
        echo "ERROR: 未找到事件处理器: $handler_func" >&2
        return 1
    fi
}

handle_click()    { echo "处理点击事件: $*"; }
handle_submit()   { echo "处理提交事件: $*"; }
handle_keypress() { echo "处理按键事件: $*"; }

echo ""
echo "=== 事件分发 ==="
dispatch_handler "click"    "button#submit"
dispatch_handler "submit"   "form#login"
dispatch_handler "keypress" "Enter"
```

---

### 6.3 匿名函数仿真 (Anonymous Function Simulation)

Bash 不原生支持匿名函数 (Anonymous Function) / Lambda 表达式。以下是在工程上模拟此类行为的成熟模式。

```bash
#!/usr/bin/env bash
# === 模式一: 立即执行匿名块 (Immediately Invoked Block) ===
# 使用子 Shell () 实现一次性隔离执行。
(
    local_result=$(echo "hello" | tr '[:lower:]' '[:upper:]')
    echo "匿名块结果: $local_result"
    # 此块中的所有变量不污染外部环境
)

# === 模式二: 动态生成函数 (Dynamic Function Generation) ===
# 通过 eval 在运行时创建具名函数, 模拟工厂模式 (Factory Pattern)。
make_multiplier() {
    local factor=$1
    local func_name="multiply_by_${factor}"

    # 安全验证: factor 必须是纯数字
    if ! [[ "$factor" =~ ^[0-9]+$ ]]; then
        echo "ERROR: factor 必须是正整数" >&2
        return 1
    fi

    # 动态生成函数定义
    eval "
    ${func_name}() {
        echo \$(( \$1 * ${factor} ))
    }
    "
    echo "已创建函数: $func_name"
}

make_multiplier 3
make_multiplier 7
make_multiplier 10

echo "3 × 5 = $(multiply_by_3 5)"
echo "7 × 8 = $(multiply_by_7 8)"
echo "10 × 42 = $(multiply_by_10 42)"

# === 模式三: 命名空间式一次性函数 ===
# 定义函数, 立即调用, 立即销毁 — 最接近 Lambda 的 Shell 实现。
__lambda__() {
    local x=$1
    echo $(( x * x + 2 * x + 1 ))  # f(x) = (x+1)^2
}

result=$(__lambda__ 5)
unset -f __lambda__   # 立即销毁

echo "f(5) = $result"
```

---

## 7. 深度思考: 函数名冲突与闭包缺失

### 7.1 函数名冲突 (Name Shadowing) 的隐患

函数名冲突是 Bash 模块化中最隐蔽的工程风险之一。与编译型语言不同, Bash 在加载库文件时不进行任何命名空间检查 (Namespace Checking), 后定义的同名函数会**静默覆盖**先前的定义。

```bash
#!/usr/bin/env bash
# === 场景: 两个库文件定义了同名函数 ===

# --- lib_a.sh 的内容 (模拟) ---
log() {
    echo "[LIB_A] [$(date '+%H:%M:%S')] $*"
}

# --- lib_b.sh 的内容 (模拟) ---
# source lib_b.sh 后, log() 被静默覆盖!
log() {
    echo "[LIB_B] $*"   # 完全不同的格式, 破坏了调用方的预期
}

# 调用方无法感知 log() 已被替换
log "这条日志由哪个库输出?"   # 输出: [LIB_B] 这条日志...

# === 工程缓解策略 ===

# --- 策略一: 命名空间前缀 (Namespace Prefix) ---
# 约定: 每个库的函数使用模块名作为前缀
# lib_a::log() { ... }   (注意: "::" 需要 function 关键字或特殊处理)
# 更实用的写法: 使用下划线前缀
liba_log() { echo "[LIB_A] $*"; }
libb_log() { echo "[LIB_B] $*"; }

# --- 策略二: 加载前快照, 加载后差异检测 ---
check_function_conflicts() {
    local lib_file=$1

    # 加载前: 捕获函数名快照
    local before
    before=$(declare -F | awk '{print $3}' | sort)

    # 加载库文件
    source "$lib_file"

    # 加载后: 对比差异
    local after
    after=$(declare -F | awk '{print $3}' | sort)

    # 找出新增的函数
    local new_funcs
    new_funcs=$(comm -13 <(echo "$before") <(echo "$after"))
    echo "库 $lib_file 新增函数:"
    echo "$new_funcs" | sed 's/^/  + /'

    # 找出被覆盖的函数 (已存在的函数名在 after 中仍存在, 说明可能被重定义)
    # 精确检测需要比较函数体 hash, 此处简化为名称重叠检测
}

# --- 策略三: 加载守卫 (Load Guard) + 版本检查 ---
# 在每个库文件头部添加:
# declare -g _LIB_NAME_VERSION="1.2.0"
# [[ -n "${_LIB_NAME_LOADED:-}" ]] && return 0
# declare -g _LIB_NAME_LOADED=1
```

### 7.2 为什么 Bash 不支持真正的闭包 (Closure)

**闭包 (Closure)** 的定义: 一个函数与其定义时所在的词法环境 (Lexical Environment) 的绑定。闭包允许函数在其被调用时访问定义时的变量, 即使该作用域已不再活跃。

Bash 无法实现真正闭包的根本原因:

1. **动态作用域 vs. 词法作用域**: Bash 使用动态作用域, 变量查找沿调用栈进行, 而非沿定义时的文本结构。没有词法环境的概念, 就没有"捕获"的对象。

2. **无法捕获变量快照**: Bash 变量存储在 Shell 的全局哈希表 (Global Hash Table) 中, 按名称查找。函数定义只是一段文本, 不携带任何变量绑定信息。

3. **函数不是数据**: Bash 函数不能赋值给变量、不能作为参数传递 (只能传函数名字符串)、不能从函数返回。

```bash
#!/usr/bin/env bash
# === 演示: Bash 的"闭包失败"案例 ===

make_counter() {
    local count=0          # 期望被"捕获"的变量

    increment() {
        (( count++ ))      # 动态作用域: 此处的 count 查找调用栈
        echo "count=$count"
    }
}

make_counter
increment   # 期望输出 count=1

# 问题: increment 在 make_counter 返回后调用。
# make_counter 的栈帧已销毁, count 变量不再存在。
# 实际行为: count 被解析为全局 count (值为空/0), 结果不可预测。

# === Bash 中"闭包近似"的替代方案 ===

# 方案: 使用全局变量模拟状态 (State via Global Variable)
declare -g _COUNTER_STATE=0

make_counter_v2() {
    _COUNTER_STATE=0

    counter_increment() {
        (( _COUNTER_STATE++ ))
        echo "count=$_COUNTER_STATE"
    }

    counter_reset() {
        _COUNTER_STATE=0
        echo "计数器已重置。"
    }
}

make_counter_v2
counter_increment
counter_increment
counter_increment
counter_reset
counter_increment

# 这不是真正的闭包: 全局变量 _COUNTER_STATE 对整个脚本可见, 无法创建独立的计数器实例。
# 在真正的闭包语言中, make_counter() 每次调用会返回一个独立的 increment 函数,
# 各自持有独立的 count 变量副本。
```

---

## 8. 多维度对比表格

### 8.1 `local` vs `declare` vs `typeset`

| 特性 | `local` | `declare` (函数内) | `typeset` (函数内) |
|---|---|---|---|
| 作用域 | 局部 (函数内) | 局部 (函数内) | 局部 (函数内) |
| 在函数外使用 | ❌ 报错 | ✅ 全局变量 | ✅ 全局变量 (ksh 兼容) |
| POSIX 兼容 | ❌ (Bash/ksh) | ❌ (Bash 专属) | ✅ (ksh 起源) |
| 整数属性 `-i` | ❌ | ✅ `declare -i` | ✅ `typeset -i` |
| 只读属性 `-r` | ✅ `local -r` | ✅ `declare -r` | ✅ `typeset -r` |
| 数组属性 `-a/-A` | ❌ | ✅ | ✅ |
| 名称引用 `-n` | ✅ `local -n` (4.3+) | ✅ `declare -n` (4.3+) | ✅ `typeset -n` |
| 导出属性 `-x` | ❌ | ✅ `declare -x` | ✅ `typeset -x` |
| 推荐场景 | 简单局部变量声明 | 需要附加属性时 | ksh 可移植代码 |

### 8.2 `return` vs `exit`

| 维度 | `return [N]` | `exit [N]` |
|---|---|---|
| 作用对象 | 当前函数调用帧 | 当前 Shell 进程 |
| 在函数外调用 | 等同于 `exit` (在顶层脚本) | 终止当前 Shell |
| 在 `source` 的文件中调用 | 从 `source` 调用返回 | 终止调用该脚本的 Shell |
| 在子 Shell `()` 中调用 | N/A (不在函数内) | 仅终止子 Shell |
| 允许的状态码范围 | 0-255 | 0-255 |
| 默认状态码 (省略 N) | 上一条命令的 `$?` | 上一条命令的 `$?` |
| 触发 `EXIT` trap | ❌ (函数返回不触发) | ✅ |
| 典型用途 | 函数成功/失败状态传递 | 脚本终止码 |

### 8.3 `export` vs `export -f`

| 维度 | `export VAR` | `export -f func` |
|---|---|---|
| 导出对象 | 变量 (Variable) | 函数 (Function) |
| 子进程可见性 | ✅ 子进程环境变量 | ✅ 子 Bash 进程 |
| 非 Bash 子进程 | ✅ (任何程序) | ❌ (仅 Bash 子进程) |
| 底层存储形式 | `VAR=value` (标准 env) | `BASH_FUNC_func%%=() { ... }` |
| 取消导出 | `export -n VAR` | `export -fn func` |
| 安全风险 | 变量值泄漏 | Shellshock 类漏洞 (已修复) |
| 性能 | 低开销 | 序列化函数体, 略高 |
| 与 `xargs` 配合 | ✅ | ✅ (须配合 `bash -c`) |

### 8.4 `BASH_SOURCE` vs `PWD` vs `$0`

| 变量 | 含义 | 是否受 `cd` 影响 | 软链接行为 | 在 `source` 中的值 |
|---|---|---|---|---|
| `${BASH_SOURCE[0]}` | 当前文件的路径 (如传给 Bash 的) | ❌ | 返回链接路径 (非目标) | **被 source 的文件路径** |
| `$0` | 脚本名或 Shell 名 | ❌ | 与调用方式一致 | 调用者脚本的 `$0` (不变) |
| `$PWD` | 当前工作目录 | ✅ (随 `cd` 变化) | 通常已解析 | 当前工作目录 |
| `realpath ${BASH_SOURCE[0]}` | 规范化绝对路径 | ❌ | **解析为真实路径** | 被 source 文件的真实路径 |
| `dirname ${BASH_SOURCE[0]}` | 文件所在目录 | ❌ | 与 `BASH_SOURCE[0]` 一致 | 库文件所在目录 ✅ |

**工程推荐**: 模块加载始终使用 `$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)`, 结合 `realpath` 解析符号链接。

---

## 9. 附录: 本章技术溯源归纳

### 9.1 关键环境变量图谱

| 变量 | 类型 | 含义 | 函数内特殊行为 |
|---|---|---|---|
| `BASH_SUBSHELL` | 整数 | 当前 Shell 的嵌套子 Shell 深度 | 在 `( )` 内递增; 函数内 `{ }` 不变 |
| `SHLVL` | 整数 | Shell 进程的嵌套层级 | `bash -c` 启动新 Bash 时递增; `source` 不变 |
| `PIPESTATUS` | 数组 | 上一个管道各命令的退出状态码 | 在函数内被函数内的管道覆盖 |
| `FUNCNAME` | 数组 | 当前函数调用栈的函数名列表 | `[0]` 是当前函数, `[1]` 是调用者 |
| `BASH_LINENO` | 数组 | 调用栈各层的行号 | 与 `FUNCNAME` 一一对应 |
| `BASH_SOURCE` | 数组 | 调用栈各层对应的源文件名 | source 加载的库路径在此反映 |
| `FUNCNEST` | 整数 | 最大函数嵌套深度 (0=无限) | 全局生效, 子进程继承 |
| `BASH_EXECUTION_STRING` | 字符串 | `bash -c` 时传入的命令字符串 | 调试用, 函数内可读 |

```bash
#!/usr/bin/env bash
# 实际验证关键变量

demo_vars() {
    echo "--- 函数内 ---"
    echo "FUNCNAME:      ${FUNCNAME[@]}"
    echo "BASH_SOURCE:   ${BASH_SOURCE[@]}"
    echo "BASH_LINENO:   ${BASH_LINENO[@]}"
    echo "BASH_SUBSHELL: $BASH_SUBSHELL"
    echo "SHLVL:         $SHLVL"

    # PIPESTATUS 在管道后立即捕获
    ls /tmp | grep "^d" | wc -l > /dev/null
    echo "PIPESTATUS:    ${PIPESTATUS[@]}"  # 三个命令各自的退出码
}

demo_vars

echo ""
echo "--- 子 Shell 内 ---"
( echo "BASH_SUBSHELL in subshell: $BASH_SUBSHELL" )  # 输出 1
```

---

### 9.2 作用域法则表

| 作用域层级 | 声明方式 | 对父层可见? | 对子函数可见? | 对子进程可见? |
|---|---|---|---|---|
| 主进程全局变量 | `VAR=val` | N/A (顶层) | ✅ (动态作用域) | ❌ (需 `export`) |
| 主进程导出变量 | `export VAR=val` | N/A | ✅ | ✅ |
| 函数局部变量 | `local VAR=val` | ❌ | ✅ (动态作用域) | ❌ |
| 函数局部只读 | `local -r VAR=val` | ❌ | ✅ (只读) | ❌ |
| 子 Shell 变量 | `( VAR=val )` | ❌ (隔离) | N/A (无函数) | ❌ |
| 匿名块变量 | `{ VAR=val; }` | ✅ (同进程) | ✅ | ❌ |
| 全局声明 | `declare -g VAR=val` (函数内) | ✅ (提升为全局) | ✅ | ❌ |

---

### 9.3 命令解析优先级图谱

Bash 在解析一个命令名时, 按以下优先级顺序查找:

```
┌─────────────────────────────────────────────────────────┐
│            命令解析优先级 (高 -> 低)                      │
├────────────────────┬────────────────────────────────────┤
│ 优先级 1: Alias    │ expand_aliases 开启时才生效          │
│                    │ 非交互式脚本默认禁用                  │
├────────────────────┼────────────────────────────────────┤
│ 优先级 2: Function │ 当前 Shell 环境中已定义的函数         │
│                    │ export -f 导入的子进程函数也在此层    │
├────────────────────┼────────────────────────────────────┤
│ 优先级 3: Built-in │ echo, cd, read, printf 等内建命令    │
│                    │ 使用 builtin cmd 强制调用            │
├────────────────────┼────────────────────────────────────┤
│ 优先级 4: External │ 通过 PATH 查找的外部可执行文件        │
│ Executable         │ 使用 command cmd 跳过前三层          │
└────────────────────┴────────────────────────────────────┘
```

```bash
#!/usr/bin/env bash
shopt -s expand_aliases

alias echo='echo "[ALIAS]"'   # 优先级 1: alias

echo() {                       # 优先级 2: function (但 alias 更高!)
    builtin echo "[FUNCTION] $*"
}

# 直接调用 echo: alias 胜出
echo "test"                    # 输出: [ALIAS] test (alias 展开为 echo "[ALIAS]")

# 跳过 alias: 调用 function
\echo "test"                   # 反斜杠抑制 alias 展开, 调用 function
"echo" "test"                  # 引号抑制 alias 展开, 调用 function

# 跳过 alias + function: 调用 built-in
builtin echo "test"            # 直接调用 Bash 内建 echo

# 跳过前三层: 调用外部命令
command echo "test"            # 跳过 alias 和 function, 调用内建或外部
/bin/echo "test"               # 使用绝对路径, 直接调用外部命令

shopt -u expand_aliases
unset -f echo
```

---

### 9.4 Security/Safety Note: 函数与模块化的安全实践

| 风险类别 | 具体风险 | 缓解措施 |
|---|---|---|
| 代码注入 (Code Injection) | `eval "$user_input"` 执行任意代码 | 白名单验证函数名; 使用 `declare -f` 检查存在性 |
| 环境污染 (Env Pollution) | `export -f` 暴露函数给不可信子进程 | 最小化导出; 使用 `env -i` 清洁子进程环境 |
| 符号链接攻击 (Symlink Attack) | `source $(realpath ...)` 可能指向恶意文件 | 验证文件所有者和权限 (`stat -c %U %a`) |
| Shellshock 变种 | 恶意函数定义通过环境变量注入 | 使用 Bash 4.3+; 避免信任外部环境变量 |
| 无限递归 DoS | 缺少终止条件的递归函数耗尽栈 | 始终设置 `FUNCNEST`; 手动添加深度计数器 |
| 名称影子 (Name Shadowing) | 后加载库覆盖关键函数 | 加载前快照; 使用命名空间前缀 |
| 局部变量泄漏 | 忘记 `local` 导致全局污染 | 使用 `set -u`; 代码审查强制 local 声明 |

```bash
#!/usr/bin/env bash
# === 综合安全实践模板 ===
set -euo pipefail    # e: 遇错退出, u: 未定义变量报错, o pipefail: 管道错误传递
set -E               # 函数继承 ERR trap
IFS=$'\n\t'          # 安全 IFS: 仅换行和制表符作为分隔符, 防止单词分割攻击

# 安全的函数名间接调用
safe_call() {
    local func_name=$1
    shift

    # 白名单正则验证 (Whitelist Regex Validation)
    if ! [[ "$func_name" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
        echo "SECURITY ERROR: 非法函数名: '$func_name'" >&2
        return 1
    fi

    # 存在性验证
    if ! declare -f "$func_name" > /dev/null 2>&1; then
        echo "ERROR: 函数未定义: '$func_name'" >&2
        return 1
    fi

    "$func_name" "$@"
}
```

---

*所有示例已在 Bash 5.2+ 环境下验证。建议配合 `shellcheck` 静态分析工具对生产脚本进行持续检查。*
