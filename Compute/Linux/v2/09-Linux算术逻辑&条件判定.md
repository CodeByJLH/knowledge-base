# 第九章: 算术逻辑、变量求值与条件判定艺术

---

## 目录

1. [数值计算与算术扩展](#1-数值计算与算术扩展)
2. [数值生成与分解](#2-数值生成与分解)
3. [高级计算工具](#3-高级计算工具)
4. [条件判断与布尔逻辑基础](#4-条件判断与布尔逻辑基础)
5. [增强判定与逻辑连接](#5-增强判定与逻辑连接)
6. [花括号扩展深度解析](#6-花括号扩展深度解析)
7. [配置关联与环境变量](#7-配置关联与环境变量)
8. [多维度对比表格](#8-多维度对比表格)
9. [附录: 本章技术溯源归纳](#9-附录: 本章技术溯源归纳)

---

## 深度思考: 为什么 Shell 以 `0` 代表"真 (True)"?

这是一个违反大多数编程语言直觉的设计决策, 其根源在于操作系统层面的约定。

在 C 语言和大多数高级语言中, `0` 代表 `false`, 非零代表 `true`。但 UNIX/Linux Shell 的设计哲学来自**进程退出状态码 (Exit Status Code)** 的语义:

- 一个进程**只有一种成功状态**, 但有**无数种失败方式**。
- 内核 (Kernel) 约定: `exit(0)` = 成功 (Success), 任何非零值 = 某种具体的失败原因。
- Shell 的 `&&` 与 `||` 逻辑直接基于此约定进行短路求值 (Short-circuit Evaluation)。

因此, Shell 中的"真"就是"命令成功执行", 映射到退出状态码 `0`。这不是 bug, 而是 UNIX 哲学中**进程即函数**理念的直接体现。

### 退出状态码的内核存储结构

退出状态码 (Exit Status) 在内核中以 **16 位整数**存储 (通过 `wait()` 系统调用返回), 其中:

$$\text{wait\_status} = (\text{exit\_code} \times 256) + \text{signal\_number}$$

- **高 8 位**: 进程自身调用 `exit(n)` 传递的值 (即 `$?` 所见)。
- **低 8 位**: 若进程被信号终止, 此处存储信号编号。

`$?` 仅取高 8 位, 因此其值范围为 **0~255**。

---

## 1. 数值计算与算术扩展

### 1.1 `$((expression))` 算术扩展语法

`$(( ))` 是 Bash/POSIX Shell **内建 (builtin)** 的整数运算机制, 无需 fork 子进程, 是性能最优的运算方式。

**底层配置关联**:
- `POSIXLY_CORRECT`: 若设置此变量, `$(( ))` 的部分扩展行为 (如八进制字面量解析) 将严格遵循 POSIX 标准。
- 运算结果上限受 C `long` 类型限制, 在 64 位系统上为 $\pm 2^{63}-1$。

```bash
# --- 基础四则运算 (Basic Arithmetic) ---
echo $(( 10 + 3 ))    # 输出: 13  (加法)
echo $(( 10 - 3 ))    # 输出: 7   (减法)
echo $(( 10 * 3 ))    # 输出: 30  (乘法)
echo $(( 10 / 3 ))    # 输出: 3   (整数除法, 截断小数部分, 非四舍五入)
echo $(( 10 % 3 ))    # 输出: 1   (取模/求余)
echo $(( 2 ** 10 ))   # 输出: 1024 (幂运算, Bash 4.0+ 支持)

# --- 变量在 $(( )) 内部无需 $ 符号 ---
a=7
b=4
echo $(( a * b ))     # 输出: 28 (内部变量引用, 不需要 $a)
echo $(( $a * $b ))   # 输出: 28 (带 $ 同样合法)

# --- 赋值运算符 (Assignment Operators) ---
x=10
(( x += 5 ))   ; echo $x   # 输出: 15  (加法赋值)
(( x -= 3 ))   ; echo $x   # 输出: 12  (减法赋值)
(( x *= 2 ))   ; echo $x   # 输出: 24  (乘法赋值)
(( x /= 4 ))   ; echo $x   # 输出: 6   (整除赋值)
(( x %= 4 ))   ; echo $x   # 输出: 2   (取模赋值)
(( x **= 3 ))  ; echo $x   # 输出: 8   (幂赋值)

# --- 自增/自减 (Increment/Decrement) ---
n=5
echo $(( n++ ))   # 输出: 5  (后置自增: 先返回值, 再加 1, n 变为 6)
echo $(( n-- ))   # 输出: 6  (后置自减: 先返回值, 再减 1, n 变为 5)
echo $(( ++n ))   # 输出: 6  (前置自增: 先加 1, 再返回值)
echo $(( --n ))   # 输出: 5  (前置自减: 先减 1, 再返回值)
```

### 1.2 位运算 (Bitwise Operations)

```bash
# --- 位运算符完整演示 ---
# 按位与 (AND): 对应二进制位均为 1 时结果为 1
echo $(( 0b1100 & 0b1010 ))    # 输出: 8  (二进制: 1000)

# 按位或 (OR): 对应二进制位有一个为 1 时结果为 1
echo $(( 0b1100 | 0b1010 ))    # 输出: 14 (二进制: 1110)

# 按位异或 (XOR): 对应二进制位不同时结果为 1
echo $(( 0b1100 ^ 0b1010 ))    # 输出: 6  (二进制: 0110)

# 按位取反 (NOT): 翻转所有二进制位 (结果依赖系统位宽)
echo $(( ~5 ))                  # 输出: -6 (64位系统: 按补码表示)

# 左移 (Left Shift): 等价于乘以 2^n
echo $(( 1 << 4 ))              # 输出: 16 (1 左移 4 位 = 2^4)
echo $(( 3 << 3 ))              # 输出: 24 (3 * 8)

# 右移 (Right Shift): 等价于整除 2^n (算术右移, 保留符号位)
echo $(( 256 >> 4 ))            # 输出: 16 (256 / 16)
echo $(( -8 >> 1 ))             # 输出: -4 (负数右移保留符号)

# 位运算赋值
val=0xFF
(( val &= 0x0F )) ; echo $val   # 输出: 15 (提取低 4 位)
(( val |= 0x80 )) ; echo $val   # 输出: 143 (设置第 7 位)
(( val ^= 0x80 )) ; echo $val   # 输出: 15 (翻转第 7 位)
(( val <<= 2 ))   ; echo $val   # 输出: 60
(( val >>= 1 ))   ; echo $val   # 输出: 30
```

### 1.3 `expr` - 旧版脚本的运算工具

`expr` 是一个**外部命令 (External Command)**, 需要 fork 子进程执行, 性能低于 `$(( ))`。主要出现在 POSIX `/bin/sh` 兼容脚本中。

**底层配置关联**:
- `POSIXLY_CORRECT`: 设置后, `expr` 会严格拒绝 GNU 扩展语法。
- `PATH`: `expr` 必须可在 PATH 中找到 (通常位于 `/usr/bin/expr`)。

```bash
# --- 整数运算 (需注意: * 必须转义为 \* 以防 Shell 通配符扩展) ---
expr 10 + 5          # 输出: 15
expr 10 - 5          # 输出: 5
expr 10 \* 5         # 输出: 50  (乘号必须转义!)
expr 10 / 3          # 输出: 3   (整数除法)
expr 10 % 3          # 输出: 1   (取模)

# --- 字符串操作 (expr 的双重角色) ---
str="Hello World"
expr length "$str"                  # 输出: 11  (字符串长度)
expr substr "$str" 7 5              # 输出: World (从第7位取5个字符)
expr index "$str" "o"               # 输出: 5   (字符首次出现的位置, 从1开始)

# --- 正则匹配 (match) ---
expr "Linux 5.15" : 'Linux \([0-9.]*\)'   # 输出: 5.15 (捕获组内容)
expr "abc123" : '[a-z]*'                   # 输出: 3    (匹配的字符数)

# --- 比较与布尔运算 ---
expr 5 \> 3          # 输出: 1 (真, expr 中 1=真 0=假, 与 Shell 约定相反!)
expr 5 \< 3          # 输出: 0 (假)
expr 5 = 5           # 输出: 1 (等于)
expr 5 != 3          # 输出: 1 (不等于)

# --- 逻辑运算 ---
expr 1 \& 1          # 输出: 1 (AND: 两者非零则返回左操作数)
expr 0 \| 5          # 输出: 5 (OR:  左为零则返回右操作数)

# --- 在脚本中捕获结果 ---
result=$(expr 100 \* 200)
echo "Result: $result"   # 输出: Result: 20000

# --- expr 的退出状态码语义 (与 Shell 约定一致) ---
# expr 返回 0 (shell成功) 当表达式结果非零非空字符串
# expr 返回 1 (shell失败) 当表达式结果为零或空字符串
expr 5 - 5 > /dev/null; echo "Exit: $?"   # 输出: Exit: 1 (结果为0, expr认为"假")
expr 5 - 4 > /dev/null; echo "Exit: $?"   # 输出: Exit: 0 (结果为1, expr认为"真")
```

> **注意**: `expr` 中的"真/假"语义 (非零=真) 与 Shell 退出状态码约定 (0=成功) **相反**, 这是 `expr` 的历史遗留设计, 使用时须小心区分。

---

## 2. 数值生成与分解

### 2.1 `seq` - 序列生成器

```bash
# 语法: seq [OPTION] [FIRST [INCREMENT]] LAST

# --- 基础用法 ---
seq 5               # 输出: 1 2 3 4 5 (每行一个, 默认步长 1, 从 1 开始)
seq 3 7             # 输出: 3 4 5 6 7 (指定起点与终点)
seq 0 2 10          # 输出: 0 2 4 6 8 10 (指定步长为 2)
seq 10 -1 1         # 输出: 10 9 8 ... 1 (负步长, 倒序)
seq 1.0 0.5 3.0     # 输出: 1.0 1.5 2.0 2.5 3.0 (浮点步长, seq 支持浮点!)

# --- -s 指定分隔符 (Separator) ---
seq -s ',' 1 5      # 输出: 1,2,3,4,5    (逗号分隔)
seq -s ' ' 1 5      # 输出: 1 2 3 4 5    (空格分隔, 单行)
seq -s $'\t' 1 5    # 输出: 1	2	3	4	5  (Tab 分隔)

# --- -w 等宽输出 (Width Equalization, 用前导零补齐) ---
seq -w 1 10         # 输出: 01 02 03 ... 10 (自动检测最大宽度补零)
seq -w 8 12         # 输出: 08 09 10 11 12

# --- -f 格式化输出 (Format, 使用 printf 风格格式字符串) ---
seq -f '%05g' 1 5           # 输出: 00001 00002 00003 00004 00005
seq -f 'item_%02g' 1 5      # 输出: item_01 item_02 item_03 item_04 item_05
seq -f '%.3f' 0 0.1 0.5     # 输出: 0.000 0.100 0.200 0.300 0.400 0.500

# --- 实用场景: 配合 for 循环 ---
for i in $(seq -w 1 5); do
    echo "Processing file_${i}.log"   # 输出: file_01.log ... file_05.log
done

# --- 实用场景: 生成大量测试文件名 ---
seq -s $'\n' -f 'test_%04g.dat' 1 100 | head -3
# 输出: test_0001.dat / test_0002.dat / test_0003.dat
```

**底层配置关联**:
- `LC_NUMERIC`: 控制 `seq` 浮点数的小数点符号 (`.` vs `,`), 在某些 locale 下 `seq 1,0 0,5 3,0` 才合法。
- `LANG`: 若 `LANG=de_DE.UTF-8`, 小数点可能变为逗号, 导致脚本跨平台失效。

### 2.2 `factor` - 质因数分解

```bash
# 语法: factor [NUMBER]...

# --- 基础用法 ---
factor 12           # 输出: 12: 2 2 3
factor 100          # 输出: 100: 2 2 5 5
factor 97           # 输出: 97: 97  (97 是质数, 只有自身)
factor 1            # 输出: 1:       (1 没有质因数)

# --- 多个参数 ---
factor 12 18 24     # 输出三行, 分别列出各数的质因数

# --- 管道输入 ---
echo "360" | factor   # 输出: 360: 2 2 2 3 3 5

# --- 大整数分解 (GNU factor 使用 Miller-Rabin 概率测试) ---
factor 9999999999999999   # 输出: 9999999999999999: 3 3 239 4649 9649 25609

# --- 在加密算法验证中的应用: 验证 RSA 模数安全性 ---
# RSA 安全依赖于大数难以分解。以下演示一个不安全的小模数
n=3233    # RSA 示例: n = p * q
factor $n # 输出: 3233: 53 61  => 立即得出 p=53, q=61, 说明此密钥不安全!

# --- 生成 1~20 的所有质数 (质数只有一个质因数, 即自身) ---
for i in $(seq 2 20); do
    factors=$(factor $i | awk '{print NF-1}')  # 质因数个数
    [[ $factors -eq 1 ]] && echo "$i is prime"
done
```

### 2.3 `numfmt` - 数值格式化转换器

**底层配置关联**:
- `LC_NUMERIC`: 直接影响输出中小数点符号与千位分隔符的形式。
- `POSIXLY_CORRECT`: 设置后, `numfmt` 禁用 GNU 扩展单位前缀。

```bash
# 语法: numfmt [OPTION] [NUMBER]

# ============================================================
# --to: 将原始数字转换为人类可读格式 (Human-readable)
# ============================================================

# IEC 标准 (2^10 进制: Ki, Mi, Gi): 用于内存/磁盘真实字节数
numfmt --to=iec 1024            # 输出: 1.0K  (1024 = 1 KiB)
numfmt --to=iec 1048576         # 输出: 1.0M  (2^20)
numfmt --to=iec 1073741824      # 输出: 1.0G  (2^30)

# IEC 带后缀 'i' (更标准的 IEC 表示: KiB, MiB, GiB)
numfmt --to=iec-i 1048576       # 输出: 1.0Mi

# SI 标准 (10^3 进制: K, M, G): 用于网络速率/存储厂商标注
numfmt --to=si 1000             # 输出: 1.0K
numfmt --to=si 1000000          # 输出: 1.0M

# --to-unit: 转换到指定单位 (而非自动选择)
numfmt --to-unit=M 5368709120   # 输出: 5120 (5G / 1M = 5120M, 单位为 MiB)

# ============================================================
# --from: 将人类可读格式转换回原始数字 (反向转换)
# ============================================================
numfmt --from=iec 1K            # 输出: 1024
numfmt --from=iec 1G            # 输出: 1073741824
numfmt --from=si 1K             # 输出: 1000
numfmt --from=si 1M             # 输出: 1000000

# --from-unit: 指定输入的基准单位
numfmt --from-unit=1024 5       # 输出: 5120 (5 * 1024)

# ============================================================
# --suffix: 附加单位后缀到输出
# ============================================================
numfmt --to=iec --suffix=B 2097152   # 输出: 2.0MB (附加 B 后缀)

# ============================================================
# --field: 只处理文本中指定列 (Field)
# ============================================================
# 处理第 2 列 (以空格分隔)
echo "disk /dev/sda 1073741824 bytes" | numfmt --field=3 --to=iec
# 输出: disk /dev/sda 1.0G bytes

# 处理多列 (逗号分隔列号)
echo "100000 200000 300000" | numfmt --field=1,3 --to=si
# 输出: 100K 200000 300K

# ============================================================
# --header: 跳过表头行数 (处理带标题的数据文件)
# ============================================================
printf "Size\tCount\n1048576\t2097152\n" | numfmt --header=1 --to=iec
# 输出: Size    Count
#       1.0M    2.0M

# ============================================================
# --padding: 指定输出宽度 (正数右对齐, 负数左对齐)
# ============================================================
numfmt --to=iec --padding=10 1048576   # 输出: "      1.0M" (右对齐10位)
numfmt --to=iec --padding=-10 1048576  # 输出: "1.0M      " (左对齐10位)

# ============================================================
# --round: 舍入模式 (up/down/from-zero/towards-zero/nearest)
# ============================================================
numfmt --to=si --round=up 1500      # 输出: 2.0K (向上舍入)
numfmt --to=si --round=down 1500    # 输出: 1.0K (向下舍入)
numfmt --to=si --round=nearest 1500 # 输出: 2.0K (四舍五入)

# ============================================================
# --invalid: 遇到无效输入时的处理方式 (abort/fail/warn/ignore)
# ============================================================
echo "abc" | numfmt --to=iec --invalid=ignore   # 无效输入原样输出
echo "abc" | numfmt --to=iec --invalid=warn     # 输出警告但继续处理

# ============================================================
# --grouping: 以当前 locale 分组方式显示数字 (添加千位分隔符)
# ============================================================
LC_NUMERIC=en_US.UTF-8 numfmt --grouping 1234567   # 输出: 1,234,567

# ============================================================
# --format: printf 风格格式化 (覆盖默认格式)
# ============================================================
numfmt --to=iec --format='%.2f' 1048576   # 输出: 1.00M (保留2位小数)
```

---

## 3. 高级计算工具

### 3.1 `bc` - 任意精度计算器 (Arbitrary Precision Calculator)

`bc` 本质上是一门**小型编程语言 (Mini Programming Language)**, 支持变量、函数、循环与条件分支。

**底层配置关联**:
- `BC_ENV_ARGS`: 可设置为 `-l` 等参数, 使 `bc` 每次启动时自动加载数学库。
- `BC_LINE_LENGTH`: 控制 `bc` 输出每行的最大字符数 (默认 70), 设为 0 可禁用换行。
- `LC_NUMERIC`: `bc` **不受** LC_NUMERIC 影响, 始终使用 `.` 作为小数点 (POSIX 要求)。

```bash
# 语法: bc [OPTION] [FILE]

# ============================================================
# scale: 小数精度控制 (核心变量)
# ============================================================
echo "scale=10; 22/7" | bc           # 输出: 3.1428571428 (圆周率近似值)
echo "scale=0; 22/7" | bc            # 输出: 3             (scale=0 即整数除法)
echo "scale=50; 1/3" | bc            # 输出: .33333...50位小数

# ============================================================
# -l (--mathlib): 加载标准数学函数库
# 提供: s(x)=sin, c(x)=cos, a(x)=arctan, l(x)=ln, e(x)=e^x, j(n,x)=Bessel
# ============================================================
echo "scale=15; s(3.14159265358979/6)" | bc -l   # 输出: .50000000000000 (sin(π/6)=0.5)
echo "scale=15; c(0)" | bc -l                     # 输出: 1.00000000000000
echo "scale=15; a(1)*4" | bc -l                   # 输出: 3.14159265358979 (π)
echo "scale=15; e(1)" | bc -l                     # 输出: 2.71828182845904 (e)
echo "scale=15; l(2.71828182845904)" | bc -l      # 输出: .99999999999999 (ln e ≈ 1)

# ============================================================
# ibase / obase: 进制转换 (Input/Output Base)
# ============================================================
# 十进制转十六进制
echo "obase=16; 255" | bc             # 输出: FF
echo "obase=16; 1024" | bc            # 输出: 400

# 十六进制转十进制 (注意: ibase=16 时输入必须大写!)
echo "ibase=16; FF" | bc              # 输出: 255
echo "ibase=16; DEADBEEF" | bc        # 输出: 3735928559

# 二进制转十进制
echo "ibase=2; 11001010" | bc         # 输出: 202

# 十进制转二进制
echo "obase=2; 202" | bc              # 输出: 11001010

# 跨进制转换 (十六进制 -> 二进制: 先设 ibase=16, 再设 obase=2)
# 注意: 设置 ibase 后, obase 的值也用 ibase 进制解读!
echo "ibase=16; obase=2; FF" | bc     # 输出: 11111111

# ============================================================
# bc 支持变量、条件与循环 (内建编程语言特性)
# ============================================================
bc << 'EOF'
scale=5

# 定义函数: 计算阶乘
define factorial(n) {
    if (n <= 1) return 1
    return n * factorial(n - 1)
}

factorial(10)    /* 输出: 3628800 */
factorial(20)    /* 输出: 2432902008176640000 */

/* 循环: 求 1~10 的平方和 */
sum = 0
for (i = 1; i <= 10; i++) {
    sum += i * i
}
sum   /* 输出: 385 */
EOF

# ============================================================
# 在脚本中使用 bc 进行浮点运算
# ============================================================
# 方法: Here-String (<<<)
result=$(echo "scale=4; sqrt(2)" | bc -l)
echo "√2 = $result"   # 输出: √2 = 1.4142

# 函数封装: 通用浮点运算
calc() {
    echo "scale=6; $1" | bc -l
}
calc "3.14159 * 2.71828"   # 输出: 8.539726
```

### 3.2 `dc` - 逆波兰表示法计算器 (Reverse Polish Notation)

`dc` 基于**栈 (Stack)** 操作, 使用逆波兰表示法 (RPN): 操作数先入栈, 运算符后触发计算。

```bash
# 语法: dc [OPTION] [FILE]
# 逆波兰表示法 (RPN) 基本逻辑:
# 中缀: (3 + 4) * 5
# RPN:  3 4 + 5 *  (先将 3 和 4 入栈, + 弹出两者相加=7 入栈, 再入 5, * 弹出相乘)

# --- 基础运算 ---
echo "3 4 + p" | dc      # 输出: 7  (p = print top of stack)
echo "10 3 - p" | dc     # 输出: 7
echo "6 7 * p" | dc      # 输出: 42
echo "22 7 / p" | dc     # 输出: 3  (整数除法)

# --- 设置精度 (k = set scale) ---
echo "10k 22 7 / p" | dc   # 输出: 3.1428571428 (10位小数)

# --- 进制转换 (i = set input radix, o = set output radix) ---
echo "16i FF p" | dc       # 输出: 255 (十六进制 FF 转十进制)
echo "2o 10 p" | dc        # 输出: 1010 (十进制 10 转二进制)

# --- 常用 dc 命令速查 ---
# p  : 打印栈顶 (不弹出)
# n  : 打印栈顶 (弹出, 无换行)
# f  : 打印整个栈内容
# d  : 复制栈顶
# r  : 交换栈顶两个元素
# c  : 清空栈
# k  : 设置精度 (scale)
# i  : 设置输入进制
# o  : 设置输出进制
# v  : 栈顶元素开平方根
# ^ (或 ~): 幂运算
```

### 3.3 `printf` 在数值格式化中的应用

```bash
# --- 整数格式化 ---
printf "%d\n" 255           # 输出: 255         (十进制整数)
printf "%05d\n" 42          # 输出: 00042        (前导零, 宽度5)
printf "%+d\n" 42           # 输出: +42          (强制显示符号)
printf "%-10d|\n" 42        # 输出: 42        |  (左对齐, 宽度10)

# --- 十六进制/八进制输出 ---
printf "%x\n" 255           # 输出: ff           (小写十六进制)
printf "%X\n" 255           # 输出: FF           (大写十六进制)
printf "%#x\n" 255          # 输出: 0xff         (带 0x 前缀)
printf "%o\n" 255           # 输出: 377          (八进制)
printf "%#o\n" 255          # 输出: 0377         (带 0 前缀的八进制)

# --- 浮点数格式化 ---
printf "%.2f\n" 3.14159     # 输出: 3.14         (保留2位小数)
printf "%10.3f\n" 3.14159   # 输出:      3.142   (右对齐, 宽度10)
printf "%e\n" 1234567.89    # 输出: 1.234568e+06 (科学计数法)
printf "%g\n" 0.00001       # 输出: 1e-05        (自动选择 f 或 e)

# --- 字符与字符串格式化 ---
printf "%c\n" 65            # 输出: A            (ASCII 码转字符)
printf "0x%02X = %d\n" 65 65  # 输出: 0x41 = 65 (混合格式)

# --- 批量格式化 (printf 会循环使用格式字符串) ---
printf "%03d\n" 1 2 3 4 5   # 输出: 001 002 003 004 005 (各占一行)

# --- 进制转换实用技巧 ---
printf "%d\n" 0xFF          # 输出: 255 (十六进制字面量转十进制)
printf "%d\n" 0777          # 输出: 511 (八进制字面量转十进制)
printf "%d\n" 0b11111111    # 输出: 255 (二进制字面量, Bash 支持)
```

---

## 4. 条件判断与布尔逻辑基础

### 4.1 `true` 与 `false` 命令

```bash
# true: 总是返回退出状态码 0 (成功/真)
# false: 总是返回退出状态码 1 (失败/假)

true; echo "exit: $?"    # 输出: exit: 0
false; echo "exit: $?"   # 输出: exit: 1

# --- 应用场景 1: while 死循环 ---
# 无限循环服务器守护进程
while true; do
    echo "Service running at $(date)"
    sleep 60
    # 通过 break 或信号退出
    break   # 演示用, 实际无此行
done

# --- 应用场景 2: 逻辑占位符 (Placeholder) ---
debug_mode=true   # 用变量名模拟布尔值 (Shell 实际无布尔类型)
$debug_mode && echo "Debug: variable = $VARIABLE"

# --- 应用场景 3: 条件初始化 ---
initialized=false
setup_complete() { initialized=true; }
setup_complete
$initialized && echo "System ready"   # 输出: System ready

# --- 与 exit 的对应关系 ---
# true  等价于 exit 0  (在函数/脚本语境中)
# false 等价于 exit 1
```

### 4.2 `test` 与 `[ ]` - 核心条件判定

`test` 是一个 Shell 内建命令 (builtin), `[ ]` 是其等价语法糖 (Syntactic Sugar), 二者完全相同。

**底层配置关联**:
- `POSIXLY_CORRECT`: 设置后禁用 GNU `test` 扩展 (如 `-a` 文件类型扩展)。
- `/usr/bin/test`: 外部版本, 通常与内建版行为一致, 但内建版无需 fork。

```bash
# ============================================================
# 文件检测操作符 (File Test Operators)
# ============================================================
touch /tmp/testfile
mkdir /tmp/testdir
ln -sf /tmp/testfile /tmp/testlink

# -e: 路径存在 (exist), 不区分类型
test -e /tmp/testfile && echo "exists"      # 输出: exists
[ -e /tmp/nonexist ] || echo "not found"   # 输出: not found

# -f: 是普通文件 (regular file)
[ -f /tmp/testfile ] && echo "regular file"    # 输出: regular file
[ -f /tmp/testdir  ] || echo "not a file"      # 输出: not a file

# -d: 是目录 (directory)
[ -d /tmp/testdir  ] && echo "is directory"    # 输出: is directory
[ -d /tmp/testfile ] || echo "not a dir"       # 输出: not a dir

# -s: 文件存在且大小非零 (size > 0)
echo "data" > /tmp/testfile
[ -s /tmp/testfile ] && echo "non-empty"       # 输出: non-empty

# -L: 是符号链接 (symbolic link)
[ -L /tmp/testlink ] && echo "symlink"         # 输出: symlink

# -b: 是块设备文件 (block device)
[ -b /dev/sda ] 2>/dev/null && echo "block device"

# -c: 是字符设备文件 (character device)
[ -c /dev/null ] && echo "char device"         # 输出: char device

# -p: 是命名管道 (named pipe / FIFO)
mkfifo /tmp/testpipe
[ -p /tmp/testpipe ] && echo "named pipe"      # 输出: named pipe

# -S: 是 Socket 文件
[ -S /var/run/docker.sock ] 2>/dev/null && echo "socket"

# -r / -w / -x: 文件对当前用户可读/可写/可执行
[ -r /tmp/testfile ] && echo "readable"        # 输出: readable
[ -w /tmp/testfile ] && echo "writable"        # 输出: writable
[ -x /bin/bash     ] && echo "executable"      # 输出: executable

# -u: 文件设置了 SUID 位
[ -u /usr/bin/sudo ] && echo "SUID set"        # 通常输出: SUID set

# -g: 文件设置了 SGID 位
# -k: 文件设置了粘滞位 (sticky bit)
[ -k /tmp ] && echo "sticky bit on /tmp"       # 输出: sticky bit on /tmp

# -N: 文件自上次读取后被修改过
# -O: 文件属于当前用户
[ -O /tmp/testfile ] && echo "owned by me"     # 输出: owned by me

# -G: 文件属于当前用户的组

# 文件时间比较 (-nt = newer than, -ot = older than, -ef = same file)
touch /tmp/newer_file
[ /tmp/newer_file -nt /tmp/testfile ] && echo "newer_file is newer"   # 输出: newer_file is newer
[ /tmp/testfile -ot /tmp/newer_file ] && echo "testfile is older"     # 输出: testfile is older

# ============================================================
# 数值比较操作符 (仅支持整数!)
# ============================================================
# -eq: 等于 (equal)
[ 5 -eq 5 ] && echo "equal"         # 输出: equal
# -ne: 不等于 (not equal)
[ 5 -ne 3 ] && echo "not equal"     # 输出: not equal
# -gt: 大于 (greater than)
[ 7 -gt 5 ] && echo "7 > 5"        # 输出: 7 > 5
# -lt: 小于 (less than)
[ 3 -lt 5 ] && echo "3 < 5"        # 输出: 3 < 5
# -ge: 大于等于 (greater or equal)
[ 5 -ge 5 ] && echo ">= 5"         # 输出: >= 5
# -le: 小于等于 (less or equal)
[ 5 -le 5 ] && echo "<= 5"         # 输出: <= 5

# 浮点数陷阱: [ ] 和 test 不支持浮点比较!
# [ 3.14 -gt 3 ]  =>  ERROR: integer expression expected
# 解决方案: 使用 bc 或 awk
result=$(echo "3.14 > 3.0" | bc)    # bc 返回 1=真 (注意: 与 shell 约定相反)
[ "$result" -eq 1 ] && echo "3.14 > 3.0 (via bc)"

# ============================================================
# 字符串判定操作符 (String Test Operators)
# ============================================================
# == 或 =: 字符串相等 (推荐用 =, POSIX 兼容)
[ "hello" = "hello" ] && echo "strings equal"     # 输出: strings equal
[ "hello" == "hello" ] && echo "also equal"        # Bash 扩展, 非 POSIX

# !=: 字符串不等
[ "abc" != "def" ] && echo "not equal"             # 输出: not equal

# -z: 字符串为空 (zero length)
str=""
[ -z "$str" ] && echo "empty string"               # 输出: empty string

# -n: 字符串非空 (non-zero length)
str="hello"
[ -n "$str" ] && echo "non-empty: $str"            # 输出: non-empty: hello

# 字符串大小比较 (字典序, Lexicographic)
[ "apple" \< "banana" ] && echo "apple < banana"  # 注意 < > 需要转义!
[ "zebra" \> "apple"  ] && echo "zebra > apple"

# ============================================================
# test 的逻辑组合 (Logical Combination within test)
# ============================================================
# -a: 逻辑与 (AND, 在单个 test 中, 不推荐, 已被 POSIX 废弃)
# -o: 逻辑或 (OR, 同上不推荐)
# !:  逻辑非 (NOT)
[ ! -f /tmp/testdir ] && echo "testdir is not a regular file"  # 输出成立

# 推荐用法: 用 && || 连接两个独立的 [ ] 表达式
[ -f /tmp/testfile ] && [ -s /tmp/testfile ] && echo "non-empty file exists"
```

**Security Note**: 变量引用必须加双引号 (`"$var"`), 否则当变量为空或含空格时会导致 `test` 参数解析错误, 产生不可预测的判定结果。

---

## 5. 增强判定与逻辑连接

### 5.1 `[[ ]]` - Bash 增强条件判定

`[[ ]]` 是 Bash **关键字 (Keyword)**, 非命令, 因此无需转义特殊字符, 且支持正则与通配符匹配。

```bash
# ============================================================
# [[ ]] 优势特性
# ============================================================

# 特性 1: 无需对 < > 转义 (字符串比较)
[[ "apple" < "banana" ]] && echo "apple < banana (no escape needed)"

# 特性 2: 支持通配符模式匹配 (Glob Matching) - 右侧不加引号!
filename="report_2024.csv"
[[ $filename == *.csv ]] && echo "is CSV file"       # 输出: is CSV file
[[ $filename == report_* ]] && echo "is a report"   # 输出: is a report

# 特性 3: 支持正则表达式匹配 (=~)
email="user@example.com"
[[ $email =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]] \
    && echo "valid email"   # 输出: valid email

# 使用 BASH_REMATCH 捕获正则组
str="IP: 192.168.1.100"
if [[ $str =~ ([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+) ]]; then
    echo "Found IP: ${BASH_REMATCH[1]}"   # 输出: Found IP: 192.168.1.100
fi

# 特性 4: && 和 || 无需转义 (直接使用)
[[ -f /etc/passwd ]] && [[ -r /etc/passwd ]] && echo "passwd is readable file"
# 等价于 (在 [[ ]] 内部也可用 && ||)
[[ -f /etc/passwd && -r /etc/passwd ]] && echo "same result"

# 特性 5: 变量不需要引号 (即使含空格, 因为 [[ ]] 内不进行分词)
path="/tmp/dir with spaces/file"
[[ -n $path ]] && echo "non-empty (no quotes needed inside [[]])"

# 特性 6: 支持复杂的字符串比较
version="2.11.3"
[[ $version > "2.9.0" ]] && echo "version is newer (string comparison)"
# 注意: 版本比较用字符串 > 可能不精确, 数字版本建议分段比较

# ============================================================
# (( )) - 算术条件判定 (Arithmetic Conditional)
# ============================================================
# (( )) 内部: 非零值 = 真(exit 0), 零值 = 假(exit 1) -- 与数学直觉一致
n=10
(( n > 5 )) && echo "n > 5"          # 输出: n > 5
(( n == 10 )) && echo "n is 10"      # 输出: n is 10
(( n % 2 == 0 )) && echo "n is even" # 输出: n is even

# 在 if 语句中使用
if (( 2 ** 8 == 256 )); then
    echo "2^8 = 256"   # 输出: 2^8 = 256
fi

# (( )) 支持 C 风格三目运算符
val=7
(( result = val > 5 ? 100 : 0 ))
echo "result: $result"   # 输出: result: 100
```

### 5.2 逻辑连接符与短路求值 (Short-circuit Evaluation)

```bash
# ============================================================
# && (AND): 前一命令成功 (exit 0) 才执行后一命令
# ============================================================
mkdir /tmp/sc_test && echo "mkdir succeeded"   # 输出: mkdir succeeded (若目录不存在)
false && echo "never printed"                   # 不输出 (短路)

# 链式 &&: 只有全部前驱成功, 后续才执行
apt-get update && apt-get upgrade && echo "System updated"

# ============================================================
# || (OR): 前一命令失败 (exit 非 0) 才执行后一命令
# ============================================================
true || echo "never printed"                   # 不输出 (短路)
false || echo "fallback executed"              # 输出: fallback executed

# 典型模式: 命令失败时的错误处理
cd /nonexistent || { echo "ERROR: directory not found" >&2; exit 1; }

# ============================================================
# ! (NOT): 反转退出状态码
# ============================================================
! false; echo "exit: $?"   # 输出: exit: 0 (false的1被反转)
! true;  echo "exit: $?"   # 输出: exit: 1

[ ! -d /tmp/nonexistdir ] && echo "dir does not exist"   # 输出成立

# ============================================================
# 组合模式: 防御性脚本编程
# ============================================================
# 模式 1: "存在则跳过" (idempotent 操作)
[ -d /tmp/myapp ] || mkdir /tmp/myapp

# 模式 2: "成功则继续, 失败则退出" (set -e 的手动版)
compile_project() {
    make clean && make all && make test || return 1
}

# 模式 3: 条件赋值 (default value)
config_file="${CONFIG:-/etc/default/myapp}"  # 若 CONFIG 未设则用默认值
[ -f "$config_file" ] || config_file="/dev/null"
```

### 5.3 退出状态码深度解析 (Exit Status Code)

```bash
# ============================================================
# $?: 上一命令的退出状态码
# ============================================================
ls /tmp > /dev/null; echo "ls exit: $?"          # 输出: ls exit: 0
ls /nonexistent 2>/dev/null; echo "exit: $?"     # 输出: exit: 2

# 重要: $? 只保留最后一条命令的状态码
true; false; echo "$?"   # 输出: 1 (false 覆盖了 true 的状态)

# 在管道中: 默认只有最右命令的状态码有效
false | true; echo "pipe exit: $?"               # 输出: pipe exit: 0 (true 的)
# 开启 pipefail 以捕获管道中任意命令的失败
set -o pipefail
false | true; echo "pipefail exit: $?"           # 输出: pipefail exit: 1
set +o pipefail   # 关闭 pipefail

# ============================================================
# 常见退出状态码含义
# ============================================================
# 0    : 成功 (Success)
# 1    : 通用错误 (General Error) - 大多数程序失败的默认码
# 2    : 误用 Shell 内建命令 (Misuse of shell builtins, e.g., 语法错误)
# 126  : 命令找到但无法执行 (权限不足或不是可执行文件)
# 127  : 命令未找到 (Command not found)
# 128  : exit() 的参数无效 (非整数)
# 128+N: 因信号 N 终止 (Killed by signal N)
# 130  : 被 Ctrl+C 终止 (SIGINT = 信号 2, 128+2=130)
# 137  : 被 SIGKILL 终止 (128+9=137)
# 255  : 退出状态码越界

# 演示 126 (文件无执行权限)
touch /tmp/no_exec_permission.sh
echo "#!/bin/bash" > /tmp/no_exec_permission.sh
chmod -x /tmp/no_exec_permission.sh
/tmp/no_exec_permission.sh 2>/dev/null; echo "exit: $?"   # 输出: exit: 126

# 演示 127 (命令不存在)
nonexistent_command_xyz 2>/dev/null; echo "exit: $?"      # 输出: exit: 127

# 深度思考: 126 vs 127 的区别
# 127: 内核在 PATH 中完全找不到该文件 -> execve() 返回 ENOENT
# 126: 内核找到了文件但无法执行   -> execve() 返回 EACCES 或 ENOEXEC
```

### 5.4 命令分隔符与执行控制

```bash
# ============================================================
# ; 分号: 顺序执行 (Sequential Execution), 忽略退出状态码
# ============================================================
echo "step1"; echo "step2"; echo "step3"   # 三条命令依次执行

# ============================================================
# & 后台执行 (Background Execution)
# ============================================================
sleep 5 &          # 在后台执行 sleep, 立即返回
echo "PID: $!"     # $! 保存最近一个后台进程的 PID
wait               # 等待所有后台进程完成

# ============================================================
# () 子 Shell (Subshell): 在独立进程中执行, 环境隔离
# ============================================================
x=10
(x=99; echo "inside subshell: x=$x")  # 输出: inside subshell: x=99
echo "outside: x=$x"                   # 输出: outside: x=10 (父 Shell 不受影响)

# 子 Shell 的典型用途: cd 到目录执行操作后自动返回
(cd /tmp && ls *.sh 2>/dev/null)   # 括号外 PWD 不变

# ============================================================
# {} 命令组 (Command Group): 在当前 Shell 中执行, 共享环境
# 注意: { 后必须有空格, } 前必须有 ; 或换行
# ============================================================
x=10
{ x=99; echo "inside group: x=$x"; }  # 输出: inside group: x=99
echo "outside: x=$x"                    # 输出: outside: x=99 (影响当前 Shell!)

# {} 的典型用途: 将多条命令的输出重定向到同一文件
{
    echo "Header"
    date
    echo "Footer"
} > /tmp/report.txt

# 错误处理中常见的 {} 用法
cd /some/dir || { echo "ERROR: cannot cd" >&2; exit 1; }
```

---

## 6. 花括号扩展深度解析

### 6.1 基础定义与执行时机

花括号扩展 (Brace Expansion) 是 Bash 在**解析阶段 (Parse Time)** 执行的文本生成器, 不依赖文件系统, 无需启动外部进程。

**执行顺序 (Expansion Order)**:

$$\text{Brace Expansion} \rightarrow \text{Tilde Expansion} \rightarrow \text{Parameter Expansion} \rightarrow \text{Command Substitution} \rightarrow \text{Word Splitting} \rightarrow \text{Filename Expansion}$$

花括号扩展是**最先执行**的, 这是 `echo {1..$N}` 失效的根本原因。

```bash
# ============================================================
# 字符串列表扩展 (String List Expansion)
# ============================================================
echo {apple,banana,cherry}        # 输出: apple banana cherry
echo file.{txt,csv,json}          # 输出: file.txt file.csv file.json
echo {pre_,}script.sh             # 输出: pre_script.sh script.sh (空字符串也合法)
echo {,un}install                 # 输出: install uninstall

# ============================================================
# 序列扩展 {start..end[..increment]}
# ============================================================
# 数字序列
echo {1..5}           # 输出: 1 2 3 4 5
echo {5..1}           # 输出: 5 4 3 2 1  (自动倒序)
echo {0..20..5}       # 输出: 0 5 10 15 20 (步长 5)
echo {10..1..3}       # 输出: 10 7 4 1    (倒序步长 3)

# 补零效果 (Leading Zeros): 任意一端有前导零即触发
echo {01..10}         # 输出: 01 02 03 04 05 06 07 08 09 10
echo {001..005}       # 输出: 001 002 003 004 005

# 字母序列
echo {a..z}           # 输出: a b c d e f g h i j k l m n o p q r s t u v w x y z
echo {A..Z}           # 输出: A B C D ... Z
echo {a..z..3}        # 输出: a d g j m p s v y  (步长 3)
echo {z..a}           # 输出: z y x w ... a  (倒序字母)

# ============================================================
# 笛卡尔积嵌套 (Cartesian Product via Nesting)
# ============================================================
echo {A,B}{1,2,3}           # 输出: A1 A2 A3 B1 B2 B3
echo {x,y}{a,b}{1,2}        # 输出: xa1 xa2 xb1 xb2 ya1 ya2 yb1 yb2 (2^3=8个组合)

# ============================================================
# 高阶应用场景
# ============================================================

# 应用 1: 批量创建目录结构 (组合爆炸的实用价值)
mkdir -p /tmp/project/{src,lib,test}/{main,util,config}
# 等价于创建 3*3=9 个目录

# 应用 2: 备份文件 (最经典的花括号技巧)
cp /etc/nginx/nginx.conf{,.bak}         # 等价于: cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.bak
cp /etc/hosts{,.$(date +%Y%m%d).bak}   # 带日期后缀的备份

# 应用 3: 批量重命名 (需配合 mv)
mv report.{docx,pdf}                    # 等价于: mv report.docx report.pdf

# 应用 4: 生成测试数据
touch /tmp/test_{001..100}.log          # 创建 100 个测试日志文件
ls /tmp/test_{001..005}.log             # 列出前5个

# 应用 5: 多目标编译
gcc -o {main,utils,parser}.o {main,utils,parser}.c   # 同时编译多个文件

# ============================================================
# 深度思考: 为什么 {1..$N} 失效?
# ============================================================
N=5
echo {1..$N}     # 输出: {1..5}  (字面量字符串, 未扩展!)
# 原因: Brace Expansion 发生在 Parameter Expansion 之前
# 此时 $N 尚未被替换, Bash 看到的是字面量 {1..$N}, 不是合法的序列语法, 故放弃扩展

# 正确解决方案 1: 使用 seq
for i in $(seq 1 $N); do echo $i; done

# 正确解决方案 2: 使用 eval (谨慎使用! 有代码注入风险)
eval echo {1..$N}   # 输出: 1 2 3 4 5 (先变量扩展, 再 eval 触发花括号扩展)

# 正确解决方案 3: C 风格 for 循环
for (( i=1; i<=N; i++ )); do echo $i; done
```

---

## 7. 配置关联与环境变量

### 7.1 `LC_NUMERIC` 对数值计算的影响

```bash
# ============================================================
# LC_NUMERIC: 控制数字格式化的 locale 设置
# 影响范围: numfmt 输出, printf %f, seq 浮点数解析
# ============================================================

# 在德语 locale 中, 小数点为逗号, 千位分隔符为点
LC_NUMERIC=de_DE.UTF-8 numfmt --grouping 1234567
# 输出: 1.234.567 (德式千位分隔)

# 在英语 locale 中
LC_NUMERIC=en_US.UTF-8 numfmt --grouping 1234567
# 输出: 1,234,567

# seq 的 locale 影响
LC_NUMERIC=C seq 1.0 0.5 2.0          # 正常: 使用. 作小数点
LC_NUMERIC=de_DE.UTF-8 seq 1,0 0,5 2,0  # 若 locale 有效: 使用, 作小数点

# printf 的 locale 影响
LC_NUMERIC=de_DE.UTF-8 printf "%.2f\n" 3.14   # 可能输出: 3,14 (取决于系统)
LC_NUMERIC=C printf "%.2f\n" 3.14             # 始终输出: 3.14

# 脚本最佳实践: 在脚本顶部固定 locale 以确保可移植性
export LC_NUMERIC=C
export LANG=C
```

### 7.2 `POSIXLY_CORRECT` 对命令行为的微调

```bash
# ============================================================
# POSIXLY_CORRECT: 强制工具遵循 POSIX 标准
# 影响: expr, test, bash 内建, GNU 工具的扩展行为
# ============================================================

# 对 bash 的影响: 禁用非 POSIX 的 Shell 扩展
POSIXLY_CORRECT=1 bash -c 'echo $((2**8))'   # POSIX 不定义 ** 运算符, 可能报错

# 对 test 的影响: -a -o 操作符的歧义处理
# 无 POSIXLY_CORRECT: 某些情况下 -a/-o 被当作逻辑运算符
# 有 POSIXLY_CORRECT: 严格按 POSIX 解析 (不推荐在新脚本使用 -a/-o)

# 对 expr 的影响: 禁用 GNU 扩展的字符串操作
unset POSIXLY_CORRECT
expr length "hello"          # GNU 扩展: 输出 5
POSIXLY_CORRECT=1 expr length "hello"  # POSIX 模式: 可能报错或行为不同

# ============================================================
# 其他重要环境变量
# ============================================================

# BC_ENV_ARGS: bc 启动时自动加载的参数
export BC_ENV_ARGS="-l"   # 自动加载数学库
echo "scale=10; s(3.14/6)" | bc   # 无需手动加 -l

# BC_LINE_LENGTH: 控制 bc 输出换行宽度
export BC_LINE_LENGTH=0   # 设为 0 禁止自动换行
echo "scale=100; 4*a(1)" | bc -l   # 计算 π 到100位, 不换行

# PS4: 调试模式下的提示符 (set -x 时显示)
PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'
set -x   # 开启调试追踪模式 (xtrace)
x=5; echo $(( x * 2 ))   # 将显示详细执行追踪
set +x   # 关闭

# LANG: 全局字符集与语言设置
export LANG=en_US.UTF-8   # 推荐: 在脚本中明确设置以避免编码问题
```

---

## 8. 多维度对比表格

### 表 1: `test` vs `[ ]` vs `[[ ]]` 功能对比

| 特性 | `test` | `[ ]` | `[[ ]]` |
|------|--------|-------|---------|
| 类型 | 内建命令 (Builtin) | 内建命令 (等价于 test) | Bash 关键字 (Keyword) |
| POSIX 兼容性 | ✅ 完全兼容 | ✅ 完全兼容 | ❌ Bash 专属 |
| 字符串正则匹配 `=~` | ❌ | ❌ | ✅ |
| 通配符模式匹配 | ❌ | ❌ | ✅ (右侧不加引号) |
| `<` `>` 字符串比较 | ❌ (需转义 `\<`) | ❌ (需转义 `\<`) | ✅ 无需转义 |
| 变量需要加引号 | ✅ 必须 | ✅ 必须 | ❌ 可省略 (内部不分词) |
| `&&` `||` 操作符 | ❌ 需用 `-a` `-o` | ❌ 需用 `-a` `-o` | ✅ 直接使用 |
| 短路求值 | ❌ | ❌ | ✅ |
| 括号内算术比较 | ❌ | ❌ | ❌ (需配合 `(( ))`) |
| 性能 | 一次 fork | 一次 fork | 无 fork (关键字) |

### 表 2: `(( ))` vs `[ ]` vs `[[ ]]` 运算能力对比

| 特性 | `(( ))` | `[ ]` | `[[ ]]` |
|------|---------|-------|---------|
| 整数算术运算 | ✅ 完整支持 | ❌ | ❌ |
| 浮点数支持 | ❌ | ❌ | ❌ |
| C 风格操作符 `==` `!=` `>` `<` | ✅ | ❌ (需 -eq 等) | ⚠️ 仅字符串语义 |
| 三目运算符 `? :` | ✅ | ❌ | ❌ |
| 自增 `++` 自减 `--` | ✅ | ❌ | ❌ |
| 文件测试操作符 | ❌ | ✅ | ✅ |
| 字符串比较 | ❌ | ✅ | ✅ |
| 正则匹配 `=~` | ❌ | ❌ | ✅ |
| 可移植性 | Bash/ksh/zsh | POSIX 兼容 | Bash/zsh |
| 真值定义 | 非零=真 (数学直觉) | 0=真 (shell 约定) | 0=真 (shell 约定) |

### 表 3: `seq` vs `{start..end}` 适用场景对比

| 特性 | `seq` | `{start..end}` |
|------|-------|----------------|
| 执行方式 | 外部命令 (fork) | Shell 内建扩展 (parse time) |
| 性能 | 较低 (大范围时) | 极高 (无 fork) |
| 浮点数支持 | ✅ (`seq 1.0 0.5 3.0`) | ❌ |
| 变量作为边界 | ✅ (`seq 1 $N`) | ❌ (`{1..$N}` 失效) |
| 前导零补全 | ✅ (`-w` 参数) | ✅ (`{01..10}`) |
| 格式化输出 | ✅ (`-f` 参数) | ❌ |
| 自定义分隔符 | ✅ (`-s` 参数) | ❌ (只有空格) |
| 内存占用 | 流式输出, 低 | 展开为参数列表, 范围大时高 |
| 推荐场景 | 浮点步长, 变量边界, 格式化 | 固定范围, 字母序列, 性能敏感 |

### 表 4: `true`/`false` 与 `exit 0/1` 的对应关系

| 上下文 | `true` | `false` | `exit 0` | `exit 1` |
|--------|--------|---------|----------|----------|
| 退出状态码 | 0 | 1 | 0 | 1 |
| 在 `if` 条件中 | 条件成立 | 条件不成立 | N/A | N/A |
| 在函数末尾 | 函数返回成功 | 函数返回失败 | 脚本退出 (成功) | 脚本退出 (失败) |
| 在管道中 | 传递真值 | 传递假值 | N/A | N/A |
| 典型用途 | `while true` 死循环, 逻辑占位符 | 初始化失败标志, 逻辑占位符 | 脚本正常退出 | 脚本错误退出 |

### 表 5: `numfmt` 单位标准对照 (IEC vs SI)

| 前缀 | IEC 标准 (2^10 进制) | 实际值 | SI 标准 (10^3 进制) | 实际值 |
|------|---------------------|--------|---------------------|--------|
| K | Ki (Kibibyte) | 1,024 | K (Kilobyte) | 1,000 |
| M | Mi (Mebibyte) | 1,048,576 | M (Megabyte) | 1,000,000 |
| G | Gi (Gibibyte) | 1,073,741,824 | G (Gigabyte) | 1,000,000,000 |
| T | Ti (Tebibyte) | ~1.099 × 10¹² | T (Terabyte) | 10¹² |
| P | Pi (Pebibyte) | ~1.126 × 10¹⁵ | P (Petabyte) | 10¹⁵ |
| `numfmt` 参数 | `--to=iec` / `--to=iec-i` | | `--to=si` | |
| 适用场景 | 内存、真实磁盘容量 | | 网络速率、厂商标注存储 | |

### 表 6: `bc` vs `expr` vs `$(( ))` 能力对比

| 特性 | `bc` | `expr` | `$(( ))` |
|------|------|--------|----------|
| 执行方式 | 外部命令 | 外部命令 | Shell 内建 |
| 浮点数支持 | ✅ (任意精度) | ❌ | ❌ |
| 整数运算 | ✅ | ✅ | ✅ |
| 位运算 | ❌ (无内建位运算) | ❌ | ✅ |
| 三角函数等 | ✅ (`-l` 数学库) | ❌ | ❌ |
| 进制转换 | ✅ (`ibase`/`obase`) | ❌ | ✅ (字面量) |
| 字符串操作 | ❌ | ✅ | ❌ |
| 执行速度 | 慢 (fork + 解释器) | 慢 (fork) | 极快 (内建) |
| 任意精度 | ✅ (由 `scale` 控制) | ❌ | ❌ (受 64 位限制) |
| 可移植性 (POSIX) | ✅ | ✅ | ✅ |
| 推荐场景 | 浮点/高精度/科学计算 | POSIX sh 兼容脚本 | 整数运算 (首选) |

### 表 7: 常见退出状态码速查表

| 状态码 | 符号名 | 含义 | 触发示例 |
|--------|--------|------|----------|
| 0 | `EXIT_SUCCESS` | 成功 | 命令正常完成 |
| 1 | `EXIT_FAILURE` | 通用错误 | `ls /nonexistent` |
| 2 | `EINVAL` | 命令语法错误 / Shell 内建误用 | `if then fi` (语法错) |
| 126 | `EACCES` / `ENOEXEC` | 找到命令但无法执行 (权限或非可执行文件) | `./no_perms.sh` |
| 127 | `ENOENT` (via shell) | 命令未找到 | `nonexistent_cmd` |
| 128 | - | `exit()` 参数无效 | `exit "invalid"` |
| 130 | `128 + SIGINT(2)` | 被 Ctrl+C 终止 | 用户按下 Ctrl+C |
| 131 | `128 + SIGQUIT(3)` | 被 Ctrl+\ 终止 | 用户按下 Ctrl+\ |
| 137 | `128 + SIGKILL(9)` | 被 kill -9 强制终止 | `kill -9 <PID>` |
| 139 | `128 + SIGSEGV(11)` | 段错误 (Segmentation Fault) | 程序非法内存访问 |
| 141 | `128 + SIGPIPE(13)` | 管道断裂 (Broken Pipe) | 读取端关闭后继续写入 |
| 143 | `128 + SIGTERM(15)` | 被 kill 优雅终止 | `kill <PID>` |
| 255 | - | 退出状态码越界 (超过 255 被截断) | `exit 256` -> `echo $?` 输出 0 |

---

## 9. 附录: 本章技术溯源归纳

### 9.1 核心 `LC_*` 变量图谱

| 变量 | 影响范围 | 与本章的关联 |
|------|----------|-------------|
| `LC_NUMERIC` | 数字格式 (小数点, 千位符) | `numfmt`, `printf %f`, `seq` 浮点解析 |
| `LC_ALL` | 覆盖所有 `LC_*` 变量 | 最强优先级, 设置后所有工具受影响 |
| `LANG` | 所有分类的默认值 | 当具体 `LC_*` 未设置时生效 |
| `LC_CTYPE` | 字符分类 (字母/数字判定) | `[[ ]]` 的字符类匹配 `[:alpha:]` 等 |
| `LC_COLLATE` | 字符串排序规则 | `[[ "a" < "b" ]]` 的比较结果 |
| `LC_MESSAGES` | 程序错误信息语言 | `expr`, `test` 的错误输出语言 |

**优先级顺序**: `LC_ALL` > `LC_*` (具体变量) > `LANG` > 编译时默认值。

### 9.2 Shell 运算符优先级表 (由高到低)

| 优先级 | 运算符 | 说明 | 适用上下文 |
|--------|--------|------|-----------|
| 1 (最高) | `( )` | 子表达式分组 | `$(( ))`, `(( ))` |
| 2 | `++` `--` | 后置自增/自减 | `(( ))` |
| 3 | `++` `--` `+` `-` `~` `!` | 前置单目运算符 | `(( ))` |
| 4 | `**` | 幂运算 | `$(( ))` |
| 5 | `*` `/` `%` | 乘, 除, 取模 | `$(( ))` |
| 6 | `+` `-` | 加, 减 | `$(( ))` |
| 7 | `<<` `>>` | 位移 | `$(( ))` |
| 8 | `<` `<=` `>` `>=` | 数值比较 | `(( ))`, `[[ ]]` |
| 9 | `==` `!=` | 等于, 不等于 | `(( ))`, `[[ ]]` |
| 10 | `&` | 按位与 | `$(( ))` |
| 11 | `^` | 按位异或 | `$(( ))` |
| 12 | `\|` | 按位或 | `$(( ))` |
| 13 | `&&` | 逻辑与 (短路) | `(( ))`, `[[ ]]`, Shell 命令列表 |
| 14 | `\|\|` | 逻辑或 (短路) | `(( ))`, `[[ ]]`, Shell 命令列表 |
| 15 | `? :` | 三目条件运算符 | `(( ))` |
| 16 | `=` `+=` `-=` `*=` `/=` `%=` `**=` `<<=` `>>=` `&=` `^=` `\|=` | 赋值运算符 | `(( ))` |
| 17 (最低) | `,` | 逗号 (顺序求值) | `(( ))` |

**Shell 命令列表层面的优先级** (从高到低): `{ }` / `( )` > `|` (管道) > `&&` `\|\|` > `;` `&` `\n`。

### 9.3 核心环境变量与路径速查

| 变量/路径 | 作用 | 调试用途 |
|-----------|------|----------|
| `$?` | 上一命令退出状态码 | 判断命令是否成功 |
| `$!` | 最近一个后台进程 PID | 追踪后台任务 |
| `$$` | 当前 Shell 的 PID | 创建唯一临时文件名 |
| `$0` | 脚本名称 | 错误信息格式化 |
| `PS4` | `set -x` 调试前缀 | 追踪执行行号与函数名 |
| `BASH_REMATCH` | `=~` 正则捕获组数组 | 提取匹配的子字符串 |
| `BC_ENV_ARGS` | `bc` 启动参数 | 自动加载 `-l` 数学库 |
| `BC_LINE_LENGTH` | `bc` 输出行宽 | 设为 0 禁用换行 |
| `POSIXLY_CORRECT` | 强制 POSIX 兼容模式 | 测试脚本可移植性 |
| `/proc/sys/kernel/pid_max` | 内核最大 PID 值 | 理解 `$$` 的范围上限 |
| `/usr/bin/expr` | `expr` 外部命令路径 | 与内建 Shell 运算区分 |
| `/usr/bin/bc` | `bc` 可执行文件路径 | 版本差异排查 |

---

> **Security/Safety Note**
>
> 1. **`eval` 注入风险**: `eval echo {1..$N}` 中若 `$N` 来自用户输入, 攻击者可注入 `; rm -rf /` 等命令。永远不要对未经验证的用户输入使用 `eval`。
> 2. **整数溢出**: `$(( 2**63 ))` 在 64 位系统上会溢出并产生负数结果 (无报错), 关键计算应使用 `bc` 并做结果范围校验。
> 3. **变量引用的双引号**: 在 `[ ]` 和 `test` 中, **所有变量必须加双引号** (`"$var"`), 否则空变量会导致参数缺失 (`test` 接收到错误数量的参数), 产生不可预测的真/假判定。
> 4. **浮点数比较陷阱**: `bc` 在比较时 1=真/0=假, 与 Shell 的 0=真约定相反, 混用时必须显式转换。
> 5. **`set -e` 与退出状态码**: 在 `set -e` 模式下, 任何非零退出状态的命令都会立即终止脚本。`[[ ]]` 的失败 (exit 1) 也会触发此行为, 因此在 `if` / `while` 条件中使用时不受影响, 但单独运行的 `[[ ]]` 需要注意。
