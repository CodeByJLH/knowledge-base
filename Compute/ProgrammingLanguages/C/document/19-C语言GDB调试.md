# C 语言程序设计: GDB 调试艺术与二进制审计深度全解

> **工具链 (Toolchain)**: GCC 13+ | GDB 14+ | Linux (Ubuntu/Debian) **标准 (Standard)**: ISO C23 **核心概念 (Key Concepts)**: 符号表 (Symbol Table), 栈帧 (Stack Frame), 事后检查 (Post-mortem Analysis)

------

## 目录

1. [为什么要学习 GDB?](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#1-为什么要学习-gdb)
2. [调试前的"物理准备"](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#2-调试前的物理准备)
3. [从"黑盒"到"透明": GDB 入门基石](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#3-从黑盒到透明-gdb-入门基石)
4. [GDB 核心操纵指南](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#4-gdb-核心操纵指南)
5. [内存与堆栈的"解剖艺术"](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#5-内存与堆栈的解剖艺术)
6. [高级调试场景与黑科技](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#6-高级调试场景与黑科技)
7. [二进制审计初步](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#7-二进制审计初步)
8. [GDB 的现代外壳与增强](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#8-gdb-的现代外壳与增强)
9. [实战练习题 (6 题渐进式)](https://claude.ai/chat/c616e03d-bbe2-49e5-9bea-98ee252cb33e#9-实战练习题)

------

## 1. 为什么要学习 GDB?

### 1.1 效率革命: `printf` 调试法的致命缺陷

许多初学者的调试方式是插入 `printf` 语句——这在小程序中尚可接受, 但在真实工程中代价极高。

**`printf` 调试法的问题链:**

```
发现 Bug
  → 插入 printf
    → 重新编译 (gcc ... -o prog)
      → 重新运行
        → 看输出
          → 输出不够? 再插 printf
            → 再编译 → 再运行 → ...
              → 修复后删除所有 printf (可能遗漏)
                → 提交含调试输出的代码 (事故!)
```

**量化对比:**

| 调试方式        | 定位一个 Bug 的平均步骤 | 是否修改源码 | 是否影响程序逻辑  | 能否检查内存      |
| --------------- | ----------------------- | ------------ | ----------------- | ----------------- |
| `printf` 法     | 5-20 次编译-运行循环    | 是           | 可能 (影响缓冲区) | 否                |
| GDB 交互式调试  | 1 次编译, 实时交互      | 否           | 否                | 是                |
| GDB + Core Dump | 0 次重新运行            | 否           | 否                | 是 (还原崩溃瞬间) |

> **关键洞察**: `printf` 是"侵入式"的——它会改变程序的时序行为 (Timing), 可能导致某些竞态条件 (Race Condition) 在调试时消失, 在生产中复现。这被称为 **Heisenbug**。

------

### 1.2 物理透视: 变量在 RAM 中是什么?

学习 GDB 的本质价值不仅是"找 Bug", 而是建立对计算机底层的物理直觉。

**程序运行时的物理现实:**

```
源代码中的 "int x = 42;"
         ↓
编译后成为: 在栈帧 (Stack Frame) 地址 0x7ffd3a2c1b4c 处存放 4 字节值 0x0000002A
         ↓
GDB 让你实时看到这 4 字节的原始内容
```

**GDB 能回答的物理级问题:**

- `int arr[3]` 和 `struct` 的字段在内存中的真实地址是什么?
- 对齐空洞 (Padding) 占了多少字节?
- 函数调用时, 返回地址 (Return Address) 被压入栈的哪个位置?
- 指针变量本身存储的值 (地址) 是什么? 它指向的内容是什么?

------

### 1.3 事故复盘: Core Dump 尸检

生产环境中的程序崩溃不可复现怎么办? **核心转储 (Core Dump)** 是答案。

```
程序在凌晨 3:00 崩溃
  → 内核将崩溃瞬间的完整内存快照写入 core 文件
    → 早上 9:00, 工程师用 GDB 加载 core 文件
      → 完整还原: 崩溃时的调用栈, 所有变量值, 寄存器状态
        → 精确定位崩溃行
```

Core Dump 是生产级工程师的必备技能, 后文第 6.3 节将深入讲解配置方法。

------

## 2. 调试前的"物理准备"

### 2.1 编译选项的秘密

#### 调试信息级别对比

| 编译选项    | 包含信息                       | 文件大小影响  | 适用场景        |
| ----------- | ------------------------------ | ------------- | --------------- |
| (不加 `-g`) | 无调试信息                     | 最小          | 发行版本        |
| `-g`        | DWARF 基础信息 (行号, 变量名)  | +30-50%       | 日常调试        |
| `-g3`       | `-g` + 宏定义 (`#define`) 展开 | +50-80%       | 宏密集代码调试  |
| `-ggdb`     | GDB 专属扩展格式 (最佳兼容性)  | 同 `-g3` 接近 | 只用 GDB 时推荐 |
| `-ggdb3`    | GDB 扩展 + 宏定义              | 最大          | **本教程推荐**  |

**为什么 `-Og` 比 `-O0` 更适合现代调试?**

- `-O0`: 完全关闭优化。变量一定存在于栈上, 但编译器生成的代码与"真实性能代码"差异极大, 可能掩盖只在优化后出现的 Bug。
- `-Og`: 专为调试设计的优化级别 (GCC 4.8+ 引入)。保留大部分调试信息 (变量不被优化掉), 同时做最小限度的优化, 使调试体验接近真实运行状态。

```bash
# 本教程推荐的编译命令
gcc -std=c2x -ggdb3 -Og -Wall -Wextra -o prog prog.c
#   └── C23 标准  └── GDB 格式调试信息+宏  └── 调试优化  └── 警告全开
```

> **Security Note**: 永远不要将带 `-g` 的二进制文件部署到生产环境——调试信息会暴露函数名, 变量名, 源码路径, 为逆向工程提供巨大便利。发布前必须使用 `strip` 或以不带 `-g` 的选项重新编译。

------

### 2.2 符号表 (Symbol Table): ELF 文件的"地图"

**ELF (Executable and Linkable Format)** 是 Linux 下可执行文件的格式。调试信息以 **DWARF** 格式嵌入其中。

```bash
# 查看 ELF 文件中的节 (Section)
readelf -S prog | grep -E "debug|symtab"

# 输出示例:
#  [28] .debug_info       PROGBITS  0000000000000000  00003210
#  [29] .debug_abbrev     PROGBITS  0000000000000000  00008f12
#  [30] .debug_line       PROGBITS  0000000000000000  00009201
#  [32] .symtab           SYMTAB    0000000000000000  0000a800
```

**`strip` 命令的破坏性演示:**

```bash
# 编译带调试信息的程序
gcc -ggdb3 -Og -o prog_debug prog.c

# 查看文件大小
ls -lh prog_debug
# -rwxr-xr-x 1 user user 24K prog_debug

# 剥离符号表
strip -s prog_debug -o prog_stripped

ls -lh prog_stripped
# -rwxr-xr-x 1 user user 6.2K prog_stripped   ← 体积大幅缩小

# 尝试用 GDB 调试剥离后的程序
gdb prog_stripped
# (gdb) b main
# Breakpoint 1 at 0x1149     ← 只有地址, 没有行号!
# (gdb) run
# (gdb) bt
# #0  0x0000555555555149 in ??()   ← 函数名变成了 "??"
```

**`strip` 的影响总结:**

| 能力                    | 有符号表 | 无符号表 (strip 后)  |
| ----------------------- | -------- | -------------------- |
| 按函数名设断点 `b main` | ✅        | ❌ (只能 `b *0x地址`) |
| 显示变量名 `p x`        | ✅        | ❌                    |
| 堆栈回溯显示函数名      | ✅        | ❌ (显示 `??`)        |
| 源码级单步调试          | ✅        | ❌ (只能汇编级)       |

------

## 3. 从"黑盒"到"透明": GDB 入门基石

### 3.1 第一个调试会话

**示例程序 `intro.c`:**

```c
// intro.c  —  一个有 Bug 的求和函数
#include <stdio.h>

// 计算 1 到 n 的累加和
int sum_to_n(int n) {
    int total = 0;
    for (int i = 1; i <= n; i++) {  // Line 7
        total += i;
    }
    return total;
}

int main(void) {
    int result = sum_to_n(10);
    printf("Sum = %d\n", result);   // 预期: 55
    return 0;
}
# 编译
gcc -std=c2x -ggdb3 -Og -o intro intro.c

# 启动 GDB
gdb ./intro
```

**完整的入门级 GDB 交互会话:**

```
(gdb) l                          # list: 显示源码 (默认显示 10 行)
1       #include <stdio.h>
2
3       int sum_to_n(int n) {
4           int total = 0;
5           for (int i = 1; i <= n; i++) {
6               total += i;
7           }
8           return total;
9       }
10
(gdb) l 12,16                    # 查看第 12-16 行
12      int main(void) {
13          int result = sum_to_n(10);
14          printf("Sum = %d\n", result);
15          return 0;
16      }

(gdb) b sum_to_n                 # break: 在函数入口设断点
Breakpoint 1 at 0x1155: file intro.c, line 4.

(gdb) b intro.c:6                # break: 在第 6 行设断点
Breakpoint 2 at 0x1168: file intro.c, line 6.

(gdb) info breakpoints           # 查看所有断点
Num  Type           Disp Enb Address            What
1    breakpoint     keep y   0x0000000000001155  in sum_to_n at intro.c:4
2    breakpoint     keep y   0x0000000000001168  in sum_to_n at intro.c:6

(gdb) r                          # run: 启动程序
Starting program: /home/user/intro

Breakpoint 1, sum_to_n (n=10) at intro.c:4
4           int total = 0;

(gdb) p n                        # print: 查看参数 n 的值
$1 = 10                          # $1 是 GDB 历史变量, 可复用

(gdb) p &n                       # 查看 n 的内存地址
$2 = (int *) 0x7ffd3a2c1b4c

(gdb) n                          # next: 执行下一行 (不进入函数)
5           for (int i = 1; i <= n; i++) {

(gdb) n
6               total += i;

(gdb) p total                    # 查看 total 当前值
$3 = 0

(gdb) p i
$4 = 1

(gdb) s                          # step: 步入 (若当前行有函数调用则进入)
7           }                    # 本例中 total += i 无子函数, 效果同 next

(gdb) p total
$5 = 1                           # total = 0 + 1 = 1, 正确

(gdb) p total = 999              # 修改变量值! 调试时可强制注入值
$6 = 999

(gdb) c                          # continue: 继续运行到下一个断点
Breakpoint 2, sum_to_n (n=10) at intro.c:6   # 下一次循环触发断点 2
6               total += i;

(gdb) p total
$7 = 999                         # 确认修改生效

(gdb) finish                     # 执行到当前函数返回
Run till exit from #0  sum_to_n (n=10) at intro.c:6
0x0000555555555196 in main () at intro.c:13
Value returned is $8 = 1053      # 999 + (2+3+...+10) = 999 + 54 = 1053

(gdb) q                          # quit: 退出 GDB
```

------

### 3.2 基础命令速查表

| 命令        | 缩写  | 功能              | 示例                     |
| ----------- | ----- | ----------------- | ------------------------ |
| `list`      | `l`   | 显示源码          | `l main`, `l 10,20`      |
| `break`     | `b`   | 设置断点          | `b main`, `b file.c:15`  |
| `run`       | `r`   | 启动程序          | `r arg1 arg2`            |
| `print`     | `p`   | 打印/修改变量     | `p x`, `p x = 0`         |
| `next`      | `n`   | 执行下一行 (步过) | `n`, `n 5` (执行 5 行)   |
| `step`      | `s`   | 步入函数          | `s`                      |
| `finish`    | `fin` | 执行到函数返回    | `fin`                    |
| `continue`  | `c`   | 继续到下一断点    | `c`                      |
| `quit`      | `q`   | 退出 GDB          | `q`                      |
| `backtrace` | `bt`  | 显示调用栈        | `bt`, `bt full`          |
| `info`      | `i`   | 查看各类信息      | `i b` (断点), `i locals` |

------

## 4. GDB 核心操纵指南

### 4.1 断点技巧进阶

#### 软件断点 (Software Breakpoint) vs 硬件断点 (Hardware Breakpoint)

| 特性         | 软件断点 `break`                   | 硬件断点 `hbreak`             |
| ------------ | ---------------------------------- | ----------------------------- |
| 实现原理     | 将指令替换为 `INT 3` (x86: `0xCC`) | 使用 CPU 调试寄存器 (DR0-DR3) |
| 数量限制     | 无限制                             | x86 最多 4 个                 |
| 适用场景     | 普通代码调试                       | ROM/Flash 调试, 自修改代码    |
| 对内存的影响 | 修改代码段                         | 不修改内存                    |

#### 条件断点 (Conditional Breakpoint)

```
# 语法: break 位置 if 条件表达式
(gdb) b intro.c:6 if i == 5      # 只在 i == 5 时停下
Breakpoint 3 at 0x1168: file intro.c, line 6.

(gdb) r
Breakpoint 3, sum_to_n (n=10) at intro.c:6   # 跳过了 i=1,2,3,4
6               total += i;

(gdb) p i
$1 = 5                           # 确认条件生效

# 修改已有断点的条件
(gdb) condition 3 i > 8          # 修改断点 3 的条件为 i > 8
(gdb) condition 3                # 清除断点 3 的条件 (无条件触发)
```

#### 数据观察点 (Watchpoint)

观察点是 GDB 最强大的功能之一——它能在变量被读写的**瞬间**自动暂停, 无需知道"谁修改了它"。

```
# 先用 break 进入函数, 然后设置 watchpoint
(gdb) b sum_to_n
(gdb) r

# 监控 total 变量何时被写入
(gdb) watch total
Hardware watchpoint 4: total

(gdb) c
Hardware watchpoint 4: total      # total 被修改, 自动暂停!
Old value = 0
New value = 1                     # 显示修改前后的值
sum_to_n (n=10) at intro.c:7
7           }

# 监控内存地址 (适用于指针指向的内存)
(gdb) watch *((int *)0x7ffd3a2c1b50)   # 监控特定地址

# 只读监察点: 变量被读取时停下
(gdb) rwatch total

# 读写均停: 变量被读或写时停下
(gdb) awatch total
```

------

### 4.2 运行控制的物理差异

**示例代码 `control.c`:**

```c
// control.c
#include <stdio.h>

int add(int a, int b) {
    int result = a + b;   // Line 5
    return result;
}

int multiply(int a, int b) {
    int result = a * b;   // Line 10
    return result;
}

int main(void) {
    int x = add(3, 4);        // Line 15
    int y = multiply(x, 2);   // Line 16
    printf("%d\n", y);
    return 0;
}
(gdb) b 15
(gdb) r
Breakpoint 1, main () at control.c:15
15          int x = add(3, 4);

# next (步过): 执行整行, 不进入 add 函数
(gdb) n
16          int y = multiply(x, 2);   # 直接到下一行, add() 已执行完毕

# 重新运行, 在同一断点用 step (步入)
(gdb) r
Breakpoint 1, main () at control.c:15
15          int x = add(3, 4);

(gdb) s
add (a=3, b=4) at control.c:5    # 进入了 add 函数内部!
5           int result = a + b;

(gdb) finish                      # 执行到 add 返回
Run till exit from #0  add (a=3, b=4) at control.c:5
main () at control.c:16
16          int y = multiply(x, 2);
Value returned is $1 = 7          # add 的返回值
```

**运行控制命令的物理模型:**

```
main() 调用栈帧
│
├── 当前在 Line 15: int x = add(3, 4);
│
│   [next]  → 在 main 层面跨过这一行, add() 在"黑盒"中完整执行
│   [step]  → 跟随控制流跳入 add() 的栈帧
│             └── add() 栈帧
│                 ├── [next/step] 在 add 内部单步
│                 └── [finish] 执行到 add ret 指令, 弹出栈帧, 回到 main
│
└── until [行号]: 执行到指定行 (跨越循环的利器)
```

------

## 5. 内存与堆栈的"解剖艺术"

### 5.1 `x` 命令: 直接读取 RAM 原始字节

`x` (examine) 命令是 GDB 中查看内存的核心工具。

**语法**: `x/[count][format][size]  address`

| 参数     | 可选值                                                       | 含义           |
| -------- | ------------------------------------------------------------ | -------------- |
| `count`  | 任意正整数                                                   | 显示多少个单元 |
| `format` | `x` (十六进制), `d` (十进制), `u` (无符号), `o` (八进制), `t` (二进制), `c` (字符), `s` (字符串), `i` (汇编指令) | 显示格式       |
| `size`   | `b` (1 字节), `h` (2 字节), `w` (4 字节), `g` (8 字节)       | 每个单元的大小 |

**结构体内存布局实战 (`memory.c`):**

```c
// memory.c  —  观察结构体的内存布局与 Padding
#include <stdio.h>
#include <stddef.h>

struct Padded {
    char   a;      // 1 字节
    // [3 字节 Padding]
    int    b;      // 4 字节, 需 4 字节对齐
    char   c;      // 1 字节
    // [7 字节 Padding]
    double d;      // 8 字节, 需 8 字节对齐
};

int main(void) {
    struct Padded s = { .a = 'X', .b = 42, .c = 'Y', .d = 3.14 };
    printf("sizeof(struct Padded) = %zu\n", sizeof(struct Padded));  // 24
    printf("&s = %p\n", (void *)&s);
    return 0;
}
(gdb) b main
(gdb) r
(gdb) n
(gdb) n     # 执行完 s 的初始化

# 查看结构体起始地址
(gdb) p &s
$1 = (struct Padded *) 0x7ffd1234abc0

# 以十六进制字节格式查看 24 字节 (sizeof = 24)
(gdb) x/24xb &s
0x7ffd1234abc0: 0x58 0xYY 0xYY 0xYY  0x2a 0x00 0x00 0x00
#               ^^^^                  ^^^^ b=42 (小端序)
#               a='X'(0x58)           ↑ 3 字节 Padding (值未定义, 用 YY 表示)

0x7ffd1234abc8: 0x59 0xYY 0xYY 0xYY  0xYY 0xYY 0xYY 0xYY
#               ^^^^                  ↑ 7 字节 Padding
#               c='Y'(0x59)

0x7ffd1234abd0: 0x1f 0x85 0xeb 0x51  0xb8 0x1e 0x09 0x40
#               ←───── double 3.14 的 IEEE 754 小端序表示 ─────→

# 用字段偏移量验证 Padding
(gdb) p/d (int)offsetof(struct Padded, b)    # b 的偏移量
$2 = 4         ← 证明 a 后有 3 字节 Padding

(gdb) p/d (int)offsetof(struct Padded, d)    # d 的偏移量
$3 = 16        ← 证明 c 后有 7 字节 Padding
```

**内存布局可视化:**

```
地址偏移:  +0   +1   +2   +3   +4   +5   +6   +7
          ┌────┬────┬────┬────┬────┬────┬────┬────┐
字节内容:  │ a  │ PAD│ PAD│ PAD│    b (int, 4B)   │
          └────┴────┴────┴────┴────┴────┴────┴────┘

地址偏移:  +8   +9   +10  +11  +12  +13  +14  +15
          ┌────┬────┬────┬────┬────┬────┬────┬────┐
字节内容:  │ c  │ PAD│ PAD│ PAD│ PAD│ PAD│ PAD│ PAD│
          └────┴────┴────┴────┴────┴────┴────┴────┘

地址偏移:  +16  +17  +18  +19  +20  +21  +22  +23
          ┌────┬────┬────┬────┬────┬────┬────┬────┐
字节内容:  │         d (double, 8B, IEEE 754)      │
          └────┴────┴────┴────┴────┴────┴────┴────┘
  总大小: 24 字节 (其中 10 字节是 Padding!)
```

------

### 5.2 堆栈回溯 (Backtrace): 崩溃现场还原

**崩溃程序 `segfault.c`:**

```c
// segfault.c  —  故意制造 NULL 指针解引用
#include <stdio.h>

void level3(int *ptr) {
    *ptr = 42;   // Line 4: 若 ptr == NULL, 此处崩溃
}

void level2(int *ptr) {
    level3(ptr);   // Line 8
}

void level1(void) {
    int *p = NULL;
    level2(p);     // Line 13: 将 NULL 传入调用链
}

int main(void) {
    level1();      // Line 17
    return 0;
}
(gdb) r
Program received signal SIGSEGV, Segmentation fault.
0x0000555555555149 in level3 (ptr=0x0) at segfault.c:4
4           *ptr = 42;    ← GDB 直接指向崩溃行!

# 查看完整调用链
(gdb) bt
#0  0x0000555555555149 in level3 (ptr=0x0) at segfault.c:4
#1  0x0000555555555163 in level2 (ptr=0x0) at segfault.c:8
#2  0x0000555555555181 in level1 () at segfault.c:13
#3  0x0000555555555197 in main () at segfault.c:17

# 查看每帧的完整局部变量
(gdb) bt full
#0  level3 (ptr=0x0) at segfault.c:4
        (无局部变量)
#1  level2 (ptr=0x0) at segfault.c:8
        (无局部变量)
#2  level1 () at segfault.c:13
        p = 0x0            ← 找到了! p 在 level1 中被赋值为 NULL
#3  main () at segfault.c:17
        (无局部变量)

# 切换到帧 #2 检查 level1 的状态
(gdb) frame 2
#2  0x0000555555555181 in level1 () at segfault.c:13
13          level2(p);

(gdb) p p
$1 = (int *) 0x0    ← 确认 p 是 NULL, 这就是 Bug 的根源
```

**堆栈帧 (Stack Frame) 的物理结构:**

```
高地址
┌─────────────────────────────┐
│      main() 栈帧             │
│  - 保存的寄存器              │
│  - 返回地址 → 调用者         │
├─────────────────────────────┤
│      level1() 栈帧           │
│  - 局部变量: int *p = NULL   │ ← frame 2
│  - 返回地址 → main+偏移      │
├─────────────────────────────┤
│      level2() 栈帧           │
│  - 参数: ptr = 0x0           │ ← frame 1
│  - 返回地址 → level1+偏移    │
├─────────────────────────────┤
│      level3() 栈帧 (崩溃点)  │
│  - 参数: ptr = 0x0           │ ← frame 0 (当前帧)
│  - *ptr = 42 → SIGSEGV!      │
└─────────────────────────────┘
低地址  ← 栈向低地址生长
```

------

### 5.3 寄存器状态: 理解函数调用的物理机制

```
(gdb) info registers              # 查看所有通用寄存器
rax            0x0                0       # 函数返回值
rbx            0x0                0
rcx            0x0                0
rdx            0x0                0
rsi            0x0                0       # 第 2 个参数 (System V ABI)
rdi            0x0                0       # 第 1 个参数 (System V ABI)
rbp            0x7ffd3a2c1b30     0x7ffd3a2c1b30  # 基址指针 (帧指针)
rsp            0x7ffd3a2c1b10     0x7ffd3a2c1b10  # 栈指针
rip            0x555555555149     0x555555555149 <level3+8>  # 指令指针 (PC)
...

# 只查看程序计数器 (PC) 和栈指针 (SP)
(gdb) p/x $rip       # 当前执行地址
$1 = 0x555555555149

(gdb) p/x $rsp       # 栈顶地址
$2 = 0x7ffd3a2c1b10

(gdb) p/x $rbp       # 当前帧的基址
$3 = 0x7ffd3a2c1b30

# 查看栈顶附近的 64 字节 (观察返回地址等)
(gdb) x/8gx $rsp
0x7ffd3a2c1b10: 0x0000000000000000  0x0000555555555163   # 返回地址 → level2
0x7ffd3a2c1b20: 0x00007ffd3a2c1b40  0x0000555555555181   # 返回地址 → level1
...
```

**x86-64 函数调用约定 (System V AMD64 ABI):**

```
参数传递 (前 6 个整数/指针参数):
  第 1 参数 → rdi
  第 2 参数 → rsi
  第 3 参数 → rdx
  第 4 参数 → rcx
  第 5 参数 → r8
  第 6 参数 → r9
  第 7+ 参数 → 压栈

返回值 → rax (64 位) 或 rax:rdx (128 位)
```

------

## 6. 高级调试场景与黑科技

### 6.1 可视化 TUI 模式 (Text User Interface)

TUI 模式将 GDB 变成一个多窗格的终端 IDE。

```bash
# 启动时直接进入 TUI 模式
gdb -tui ./prog

# 或在 GDB 会话中切换
(gdb) layout src        # 源码 + 命令窗格
(gdb) layout asm        # 汇编 + 命令窗格
(gdb) layout regs       # 寄存器 + 汇编窗格
(gdb) layout split      # 源码 + 汇编 + 命令 (三分屏)

# 快捷键
# Ctrl+X A    → 切换 TUI 模式开/关
# Ctrl+X 1    → 单窗格布局
# Ctrl+X 2    → 双窗格布局
# Ctrl+L      → 刷新屏幕 (TUI 有时会花屏)
# 方向键       → 在源码窗格中滚动
```

**TUI `layout split` 效果示意:**

```
┌─ src ─────────────────────────────────────────────────────────┐
│  12│ int main(void) {                                          │
│  13│     int x = add(3, 4);                                    │
│ >14│     int y = multiply(x, 2);  ← 当前执行行 (高亮)          │
│  15│     printf("%d\n", y);                                    │
└───────────────────────────────────────────────────────────────┘
┌─ asm ─────────────────────────────────────────────────────────┐
│  0x5555555551a0 <main+16>   call   0x555555555155 <add>       │
│ >0x5555555551a5 <main+21>   lea    rdi,[rip+0xe58]  ← PC      │
│  0x5555555551ac <main+28>   mov    esi,eax                     │
└───────────────────────────────────────────────────────────────┘
(gdb) n                     ← 命令输入区
```

------

### 6.2 多线程调试 (Multi-thread Debugging)

**死锁示例程序 `deadlock.c`:**

```c
// deadlock.c  —  经典死锁: 两线程以相反顺序获取锁
#include <stdio.h>
#include <pthread.h>
#include <unistd.h>

pthread_mutex_t lock_A = PTHREAD_MUTEX_INITIALIZER;
pthread_mutex_t lock_B = PTHREAD_MUTEX_INITIALIZER;

void *thread1_func(void *arg) {
    (void)arg;
    pthread_mutex_lock(&lock_A);      // 先锁 A
    sleep(1);                         // 让 thread2 有时间锁 B
    pthread_mutex_lock(&lock_B);      // 等待 B (但 B 被 thread2 持有) → 死锁!
    pthread_mutex_unlock(&lock_B);
    pthread_mutex_unlock(&lock_A);
    return NULL;
}

void *thread2_func(void *arg) {
    (void)arg;
    pthread_mutex_lock(&lock_B);      // 先锁 B
    sleep(1);
    pthread_mutex_lock(&lock_A);      // 等待 A (但 A 被 thread1 持有) → 死锁!
    pthread_mutex_unlock(&lock_A);
    pthread_mutex_unlock(&lock_B);
    return NULL;
}

int main(void) {
    pthread_t t1, t2;
    pthread_create(&t1, NULL, thread1_func, NULL);
    pthread_create(&t2, NULL, thread2_func, NULL);
    pthread_join(t1, NULL);           // 永远等待 (死锁)
    pthread_join(t2, NULL);
    return 0;
}
gcc -std=c2x -ggdb3 -Og -pthread -o deadlock deadlock.c
gdb ./deadlock
(gdb) r                               # 程序运行后卡住 (死锁)
# Ctrl+C 中断

(gdb) info threads                    # 列出所有线程
  Id   Target Id         Frame
* 1    Thread 0x... (LWP 12345) "deadlock"
       __pthread_mutex_lock_full (mutex=0x...) at pthread_mutex_lock.c:80
  2    Thread 0x... (LWP 12346) "deadlock"
       __pthread_mutex_lock_full (mutex=0x...) at pthread_mutex_lock.c:80
  3    Thread 0x... (LWP 12347) "deadlock"
       pthread_join (threadid=...) at pthread_join.c:83

(gdb) thread 2                        # 切换到线程 2
[Switching to thread 2 ...]
#0  __pthread_mutex_lock_full ...

(gdb) bt                              # 查看线程 2 的调用栈
#0  __pthread_mutex_lock_full (mutex=0x5555555570e0 <lock_A>) at ...
#1  0x0000555555555220 in thread2_func (arg=0x0) at deadlock.c:22
#2  start_thread (arg=...) at ...
# → 线程 2 正在等待 lock_A!

(gdb) thread 1
(gdb) bt
#0  __pthread_mutex_lock_full (mutex=0x5555555570a0 <lock_B>) at ...
#1  0x0000555555555200 in thread1_func (arg=0x0) at deadlock.c:11
# → 线程 1 正在等待 lock_B!

# 结论: thread1 持有 lock_A 等 lock_B,
#        thread2 持有 lock_B 等 lock_A → 经典死锁!

# 一键打印所有线程的调用栈
(gdb) thread apply all bt
```

**挂载到运行中的进程 (Attach):**

```bash
# 程序已运行时, 用 PID 挂载
ps aux | grep deadlock          # 找到 PID, 例如 12345
gdb -p 12345                    # 挂载, 程序暂停

# 或在 GDB 内部
(gdb) attach 12345

# 调试完毕后, 让程序继续运行
(gdb) detach
```

------

### 6.3 Core Dump 尸检: 配置与分析

**Step 1: 配置系统允许生成 Core Dump**

```bash
# 查看当前 core 文件大小限制 (0 = 禁止生成)
ulimit -c
# 0

# 设置为无限大 (当前 Shell 会话有效)
ulimit -c unlimited

# 永久生效: 编辑 /etc/security/limits.conf
echo "* soft core unlimited" | sudo tee -a /etc/security/limits.conf

# 配置 core 文件的命名和存放路径
echo "/tmp/core-%e-%p-%t" | sudo tee /proc/sys/kernel/core_pattern
# %e = 可执行文件名, %p = PID, %t = 时间戳
```

**Step 2: 触发 Core Dump**

```bash
# 运行会崩溃的程序
./segfault
# Segmentation fault (core dumped)   ← 确认生成了 core 文件

ls /tmp/core-segfault-*
# /tmp/core-segfault-12345-1700000000
```

**Step 3: 用 GDB 进行事后分析 (Post-mortem)**

```bash
# 加载程序和 core 文件
gdb ./segfault /tmp/core-segfault-12345-1700000000
Core was generated by './segfault'.
Program terminated with signal SIGSEGV, Segmentation fault.
#0  0x0000555555555149 in level3 (ptr=0x0) at segfault.c:4
4           *ptr = 42;

(gdb) bt full                         # 完整还原崩溃瞬间的调用栈
#0  level3 (ptr=0x0) at segfault.c:4
#1  level2 (ptr=0x0) at segfault.c:8
#2  level1 () at segfault.c:13
        p = 0x0                       # 崩溃时的变量状态
#3  main () at segfault.c:17

(gdb) info registers                  # 崩溃时的寄存器快照
rip  0x555555555149  # 崩溃指令地址
rdi  0x0             # 传入 level3 的参数 ptr = NULL
```

> **Security Note**: Core Dump 文件包含程序运行时的完整内存内容——包括密码, 密钥, 用户数据等敏感信息。在生产环境中, 应将 core 文件的权限设置为仅 root 可读, 并在分析完成后立即删除。考虑使用 `systemd-coredump` 进行集中式且加密的管理。

------

### 6.4 多进程调试 (Multi-process Debugging)

```c
// fork_demo.c
#include <stdio.h>
#include <unistd.h>

int main(void) {
    pid_t pid = fork();
    if (pid == 0) {
        // 子进程
        printf("Child PID: %d\n", getpid());
    } else {
        // 父进程
        printf("Parent PID: %d, Child: %d\n", getpid(), pid);
    }
    return 0;
}
# 默认跟踪父进程, fork 后子进程独立运行
(gdb) set follow-fork-mode parent    # 跟踪父进程 (默认)
(gdb) set follow-fork-mode child     # 跟踪子进程

# 同时调试父子进程 (GDB 7.0+)
(gdb) set detach-on-fork off         # fork 后不分离任何一方
(gdb) info inferiors                 # 列出所有进程
(gdb) inferior 2                     # 切换到进程 2
```

------

## 7. 二进制审计初步

### 7.1 `disassemble` 命令: 在无源码环境中调试

当面对一个**剥离了符号表的二进制文件**时, 反汇编是唯一的入口。

```bash
# 对已 strip 的程序启动 GDB
gdb ./prog_stripped
(gdb) info functions              # 列出已知函数 (strip 后几乎为空)
Non-debugging symbols:
0x0000000000001050  _start        # 只剩 ELF 入口点
0x0000000000001080  __libc_start_main@plt

# 通过入口点找到 main
(gdb) info symbol 0x1149          # 查询地址对应的符号
No symbol matches 0x1149.         # strip 后无法查到

# 反汇编已知地址范围
(gdb) disassemble 0x1149, +64     # 反汇编从 0x1149 开始的 64 字节
Dump of assembler code from 0x1149 to 0x1189:
   0x0000000000001149:  push   rbp
   0x000000000000114a:  mov    rbp,rsp
   0x000000000000114d:  sub    rsp,0x10
   0x0000000000001151:  mov    DWORD PTR [rbp-0x4],0x0   # int total = 0
   0x0000000000001158:  mov    DWORD PTR [rbp-0x8],0x1   # int i = 1
   0x000000000000115f:  cmp    DWORD PTR [rbp-0x8],0xa   # i <= 10?
   0x0000000000001163:  jg     0x1175                     # 若 i > 10, 跳出循环

# 在汇编级别设置断点
(gdb) b *0x1149                   # 在地址处设断点
(gdb) r
(gdb) si                          # stepi: 汇编级单步 (逐条指令)
(gdb) ni                          # nexti: 汇编级步过
```

### 7.2 源码 → 汇编 → 机器码的全局观

```c
// simple.c
int add(int a, int b) {
    return a + b;
}
# 查看编译后的汇编
gcc -std=c2x -Og -S -o simple.s simple.c
cat simple.s
add:
    lea    eax, [rdi+rsi]   # eax = 参数1(rdi) + 参数2(rsi)
    ret                      # 返回 eax 中的值
# 查看机器码 (objdump)
objdump -d simple.o
0000000000000000 <add>:
   0: 8d 04 37   lea  eax,[rdi+rsi]    # 机器码: 8D 04 37
   3: c3         ret                   # 机器码: C3
```

**完整映射关系:**

```
C 源码:          return a + b;
     ↓ gcc 编译
汇编指令:        lea eax, [rdi+rsi]   ;  ret
     ↓ 汇编器
机器码 (十六进制): 8D 04 37               C3
     ↓ 加载到内存
RAM 中的字节:    0x8D 0x04 0x37 0xC3  (在地址 0x555555555149 处)
     ↓ GDB x 命令
(gdb) x/4xb add:  0x8d  0x04  0x37  0xc3
```

------

## 8. GDB 的现代外壳与增强

### 8.1 `.gdbinit`: 持久化配置文件

在用户主目录创建 `~/.gdbinit` 文件, 每次启动 GDB 自动加载:

```bash
# ~/.gdbinit

# 设置汇编格式为 Intel (更易读)
set disassembly-flavor intel

# 开启历史记录
set history save on
set history size 10000

# 打印数组/结构体时展开内容
set print pretty on
set print array on

# 自动显示 TUI 模式
# layout src   ← 取消注释以默认开启 TUI
```

### 8.2 GDB Dashboard / pwndbg / peda

对于需要更强大可视化的场景, 可以安装第三方增强工具:

```bash
# 安装 pwndbg (二进制安全/PWN 领域标配)
git clone https://github.com/pwndbg/pwndbg
cd pwndbg && ./setup.sh

# 安装后, gdb 自动加载 pwndbg
# 提供: 堆分析, ROP 链识别, 内存着色显示
```

### 8.3 常用 GDB 命令速查手册

```
# 信息查询
info locals          查看当前帧局部变量
info args            查看当前帧函数参数
info registers       查看所有寄存器
info breakpoints     查看所有断点 (缩写: i b)
info threads         查看所有线程
info inferiors       查看所有进程
info frame           查看当前栈帧详情

# 内存与表达式
x/Nxb addr           以十六进制字节查看内存
x/Nwx addr           以十六进制字 (4B) 查看内存
x/Ngi addr           反汇编 N 条指令
p *ptr               解引用指针查看内容
p arr[0]@10          查看数组前 10 个元素
display expr         每次暂停时自动显示表达式

# 断点控制
enable 1             启用断点 1
disable 1            禁用断点 1 (不删除)
delete 1             删除断点 1
delete               删除所有断点
ignore 1 5           断点 1 被忽略 5 次后再触发

# 执行控制
until 20             执行到第 20 行 (跨越循环利器)
advance func         执行到进入 func 函数
return 0             强制从当前函数返回, 返回值为 0
jump *0x1234         强制跳转到地址执行 (危险!)

# 多线程
thread apply 1 2 bt              对线程 1, 2 执行 bt
thread apply all bt              对所有线程执行 bt
set scheduler-locking on         锁定只运行当前线程 (调试时防止其他线程干扰)
```

------

## 9. 实战练习题

------

### 练习 1: 变量追踪赛——条件断点终止死循环

**题目**: 下面的程序是一个"死循环", 变量 `counter` 不断累加。要求:

1. 设置条件断点, 在 `counter == 50` 时停下。
2. 手动将 `counter` 修改为 `99`, 使循环在下一轮自然退出 (`counter` 达到 100 的条件)。
3. 用 `c` 继续运行, 观察程序是否正常退出。

```c
// ex1_loop.c
#include <stdio.h>

int main(void) {
    int counter = 0;
    while (1) {              // 死循环
        counter++;
        if (counter >= 100) // 唯一出口
            break;
    }
    printf("Final counter = %d\n", counter);
    return 0;
}
```

**解题步骤与答案:**

```bash
gcc -std=c2x -ggdb3 -Og -o ex1 ex1_loop.c
gdb ./ex1
(gdb) b ex1_loop.c:7 if counter == 50
# 解析: 在第 7 行 (counter++) 设置条件断点
# 只有当 counter 等于 50 时触发

Breakpoint 1 at 0x...: file ex1_loop.c, line 7.

(gdb) r
Breakpoint 1, main () at ex1_loop.c:7
7               counter++;

(gdb) p counter
$1 = 49             # 注意: 断点在 counter++ 执行前触发, 所以是 49
                    # (第 7 行是 counter++, 执行该行后 counter 才变 50)
                    # 若想确认, 用 n 执行一步后再 p counter

(gdb) n             # 执行 counter++ , counter 变为 50
(gdb) p counter
$2 = 50             # 确认

# 关键操作: 强制修改 counter 为 99
(gdb) set variable counter = 99
# 等价写法: p counter = 99

(gdb) p counter
$3 = 99             # 修改成功

(gdb) c             # 继续运行
# 下一轮循环: counter++ → 100, 满足 counter >= 100, break 退出

Final counter = 100
[Inferior 1 exited normally]    # 程序正常退出!
```

**解题要点:**

- 条件断点的触发时机是**执行该行之前**, 故看到的是 `counter` 自增前的值 (49)。
- `set variable` 和 `p var = value` 均可修改变量, 前者更明确。
- 修改 `counter` 为 `99` 后, 下一次循环执行 `counter++` 得 `100`, 满足 `>= 100` 条件而 `break`。

------

### 练习 2: 段错误救援——用 `bt` 定位 NULL 指针

**题目**: 下面的程序会崩溃。要求:

1. 不修改代码, 用 GDB 运行并捕获崩溃。
2. 用 `bt` 找出崩溃发生的函数调用链。
3. 用 `p` 查看导致崩溃的指针的值, 并切换到根因帧。

```c
// ex2_segfault.c
#include <stdio.h>
#include <stdlib.h>

typedef struct Node {
    int value;
    struct Node *next;
} Node;

// 遍历链表求和
int sum_list(Node *head) {
    int sum = 0;
    while (head != NULL) {
        sum += head->value;
        head = head->next;
    }
    return sum;
}

Node *create_node(int val) {
    Node *n = malloc(sizeof(Node));
    n->value = val;
    n->next = NULL;
    return n;
}

int main(void) {
    Node *head = create_node(10);
    head->next = create_node(20);
    head->next->next = create_node(30);

    // Bug: 故意将中间节点的 next 设为野指针
    head->next->next = (Node *)0xDEADBEEF;  // Line 33: 野指针!

    int result = sum_list(head);             // Line 35: 在 sum_list 中崩溃
    printf("Sum = %d\n", result);

    free(head->next->next);
    free(head->next);
    free(head);
    return 0;
}
```

**解题步骤与答案:**

```
(gdb) r
Program received signal SIGSEGV, Segmentation fault.
0x00005555555551a8 in sum_list (head=0xdeadbeef) at ex2_segfault.c:13
13              sum += head->value;    # 崩溃在解引用 head->value

(gdb) bt
#0  sum_list (head=0xdeadbeef) at ex2_segfault.c:13
#1  0x0000555555555230 in main () at ex2_segfault.c:35

# sum_list 内部看到的 head 是 0xDEADBEEF (野指针)
(gdb) p head
$1 = (Node *) 0xdeadbeef     # 确认: head 是非法地址

# 切换到 main 帧查看根因
(gdb) frame 1
#1  0x0000555555555230 in main () at ex2_segfault.c:35

(gdb) p *head                # 查看链表头节点 (合法)
$2 = {value = 10, next = 0x555555559290}

(gdb) p head->next->next     # 查看第 3 个节点的指针
$3 = (struct Node *) 0xdeadbeef   # 找到了! 就是 Line 33 赋值的野指针
```

**解题要点:**

- `bt` 揭示崩溃发生在 `sum_list`, 根源在 `main` 的 Line 33。
- `frame N` 命令可以在不同调用帧之间跳转, 查看各自的局部变量状态。
- 野指针 (Wild Pointer) 和 NULL 指针都会触发 SIGSEGV, 区别在于: NULL 解引用地址是 `0x0`, 野指针地址是随机非法值。

------

### 练习 3: 内存布局窥探——找出 Padding 的精确位置

**题目**: 对下面的结构体:

1. 预测 `sizeof(struct Data)` 的值。
2. 编译并用 GDB 的 `x` 命令验证每个字段的实际内存地址。
3. 用 `x/Nxb` 找出 Padding 字节的精确偏移范围。

```c
// ex3_padding.c
#include <stdio.h>
#include <stddef.h>

struct Data {
    char    flag;    // 1 字节, 偏移 0
    short   code;    // 2 字节, 需 2 字节对齐
    int     value;   // 4 字节, 需 4 字节对齐
    char    tag;     // 1 字节
    double  score;   // 8 字节, 需 8 字节对齐
};

int main(void) {
    struct Data d = {
        .flag  = 'A',
        .code  = 0x1234,
        .value = 0xDEAD,
        .tag   = 'Z',
        .score = 1.5
    };

    printf("sizeof = %zu\n", sizeof(struct Data));
    printf("&d     = %p\n",  (void *)&d);
    printf("offsets: flag=%zu, code=%zu, value=%zu, tag=%zu, score=%zu\n",
           offsetof(struct Data, flag),
           offsetof(struct Data, code),
           offsetof(struct Data, value),
           offsetof(struct Data, tag),
           offsetof(struct Data, score));
    return 0;
}
```

**解题步骤与答案:**

**理论预测:**

```
偏移 +0:  flag  (1B)
偏移 +1:  [1B Padding]   ← code 需要 2 字节对齐
偏移 +2:  code  (2B)
偏移 +4:  value (4B)
偏移 +8:  tag   (1B)
偏移 +9:  [7B Padding]   ← score 需要 8 字节对齐
偏移 +16: score (8B)
总大小: 24 字节 (末尾无需 Padding, 因为 score 已对齐到 8B)
```

**GDB 验证:**

```
(gdb) b 22    # 在 printf 前设断点
(gdb) r
(gdb) n       # 执行完 d 的初始化

(gdb) p &d
$1 = (struct Data *) 0x7ffd1234abc0

# 查看 24 字节内容
(gdb) x/24xb &d
0x7ffd1234abc0:
  +0: 0x41       ← flag = 'A' (0x41)
  +1: 0xXX       ← Padding (值不定)
  +2: 0x34 0x12  ← code = 0x1234 (小端序: 低字节在低地址)
  +4: 0xad 0xde 0x00 0x00  ← value = 0xDEAD
  +8: 0x5a       ← tag = 'Z' (0x5A)
  +9: 0xXX 0xXX 0xXX 0xXX 0xXX 0xXX 0xXX  ← 7B Padding
 +16: 0x00 0x00 0x00 0x00 0x00 0x00 0xf8 0x3f  ← score=1.5 (IEEE 754)

# 用 offsetof 精确确认
(gdb) p (int)offsetof(struct Data, code)
$2 = 2      ← 1 字节 Padding 在偏移 +1

(gdb) p (int)offsetof(struct Data, score)
$3 = 16     ← 7 字节 Padding 在偏移 +9 到 +15
```

**解题要点:**

- 对齐规则: 每个字段的起始地址必须是其**自身大小**的整数倍。
- `double` (8B) 导致最多的 Padding——将 `double` 字段提前或使用 `__attribute__((packed))` (有性能代价) 可减少浪费。
- 小端序 (Little-Endian): 低字节存储在低地址——`0x1234` 在内存中是 `34 12`。

------

### 练习 4: 段错误尸检——Core Dump 的完整流程

**题目**: 使用练习 2 的程序 `ex2_segfault.c`, 完成完整的 Core Dump 工作流:

1. 配置系统生成 Core Dump 文件。
2. 在**不用 GDB 直接运行**的情况下触发崩溃, 生成 core 文件。
3. 用 GDB 加载 core 文件, 还原崩溃现场, 精确定位出错行。

**解题步骤与答案:**

```bash
# Step 1: 配置 Core Dump
ulimit -c unlimited
echo "/tmp/core-%e-%p" | sudo tee /proc/sys/kernel/core_pattern

# Step 2: 直接运行 (不用 GDB), 触发崩溃
./ex2_segfault
# Segmentation fault (core dumped)

ls /tmp/core-ex2_segfault-*
# /tmp/core-ex2_segfault-45678

# Step 3: 事后分析
gdb ./ex2_segfault /tmp/core-ex2_segfault-45678
Core was generated by './ex2_segfault'.
Program terminated with signal SIGSEGV, Segmentation fault.
#0  sum_list (head=0xdeadbeef) at ex2_segfault.c:13
13              sum += head->value;

(gdb) bt full
#0  sum_list (head=0xdeadbeef) at ex2_segfault.c:13
        sum = 30          ← 崩溃时 sum 已累加了 10+20=30
        (head 是 0xDEADBEEF, 非法)
#1  main () at ex2_segfault.c:35
        head = 0x...      ← 链表头指针 (合法)
        result = 0        ← result 尚未被赋值 (崩溃在 sum_list 内部)

(gdb) p head->next->next    # 在 main 帧中查看野指针的来源
$1 = (struct Node *) 0xdeadbeef   ← 确认 Line 33 的赋值是根因
```

**解题要点:**

- Core Dump 的核心价值: **零重现次数**——无需重新运行程序, 崩溃瞬间的完整状态已被保存。
- `bt full` 在 core 分析中尤为重要——它能显示崩溃瞬间**每个帧的局部变量值**。
- 生产环境的 Core Dump 必须与**完全相同版本**的可执行文件配对使用, 符号才能正确匹配。

------

### 练习 5: 数据篡改追踪——`watch` 断点抓住幕后黑手

**题目**: 下面的程序中, 变量 `target` 在某处被意外修改。要求不阅读代码逻辑, 纯粹通过 `watch` 断点找出**是哪条指令**修改了 `target`。

```c
// ex5_tamper.c
#include <stdio.h>

int target = 100;        // 全局变量

void innocent_func(void) {
    // 这个函数看起来无害
    for (int i = 0; i < 5; i++) {
        // 故意通过指针运算篡改 target (模拟内存越界)
        int arr[3] = {1, 2, 3};
        int *ptr = arr;
        // 注意: 这只是演示, 真实代码中越界行为是未定义的
        // 此处假设编译器将 target 放在 arr 相邻位置
    }
}

void suspect_func(void) {
    target = 999;        // Line 18: 显式篡改
}

int main(void) {
    printf("Before: target = %d\n", target);
    innocent_func();
    suspect_func();       // Line 23
    printf("After: target = %d\n", target);
    return 0;
}
```

**解题步骤与答案:**

```bash
gcc -std=c2x -ggdb3 -Og -o ex5 ex5_tamper.c
gdb ./ex5
(gdb) b main
(gdb) r
Breakpoint 1, main () at ex5_tamper.c:21

# 对全局变量 target 设置写监察点
(gdb) watch target
Hardware watchpoint 2: target

(gdb) c
Hardware watchpoint 2: target    # 自动停下!
Old value = 100
New value = 999
suspect_func () at ex5_tamper.c:18
18          target = 999;        # 精确定位: 是 suspect_func 的第 18 行!

# 查看完整调用链
(gdb) bt
#0  suspect_func () at ex5_tamper.c:18
#1  0x0000555555555230 in main () at ex5_tamper.c:23
```

**解题要点:**

- `watch` 命令本质上使用 CPU 的**硬件调试寄存器** (DRx) 实现, 对性能几乎无影响 (最多 4 个)。
- 对于**全局变量**, 可以在任何时候设置 `watch`。对于**局部变量**, 必须先 `break` 进入函数后才能设置 (变量存在于栈上时)。
- 配合 `bt` 可以立刻看到"是谁"(哪个函数的哪一行)执行了篡改。

------

### 练习 6: 多线程死锁排查——Attach 到运行中的进程

**题目**: 使用第 6.2 节的 `deadlock.c` 程序, 完成以下任务:

1. 在后台运行 `./deadlock` (程序会卡住)。
2. 使用 `gdb -p PID` 挂载到该进程。
3. 使用 `info threads`, `thread N`, `bt` 组合, 找出哪两个线程互相等待哪两个锁。

**解题步骤与答案:**

```bash
# 编译
gcc -std=c2x -ggdb3 -Og -pthread -o deadlock deadlock.c

# 在后台运行 (程序卡住, 不会退出)
./deadlock &
# [1] 56789   ← PID 是 56789

# 挂载 GDB
gdb -p 56789
Attaching to process 56789
...
(gdb) info threads
  Id   Target Id                Frame
* 1    Thread 0x... (LWP 56789) "deadlock"
       __pthread_mutex_lock_full (mutex=0x555555558060 <lock_B>)
  2    Thread 0x... (LWP 56790) "deadlock"
       __pthread_mutex_lock_full (mutex=0x555555558020 <lock_A>)
  3    Thread 0x... (LWP 56791) "deadlock"
       pthread_join () ...    # main 线程在等待 t1, t2

# 分析线程 1 (主线程 = thread1_func)
(gdb) thread 1
(gdb) bt
#0  __pthread_mutex_lock_full (mutex=0x...  <lock_B>)
#1  thread1_func () at deadlock.c:11
    # → thread1 在第 11 行等待 lock_B!

# 分析线程 2 (= thread2_func)
(gdb) thread 2
(gdb) bt
#0  __pthread_mutex_lock_full (mutex=0x... <lock_A>)
#1  thread2_func () at deadlock.c:22
    # → thread2 在第 22 行等待 lock_A!

# 结论报告:
# thread1 (LWP 56790): 持有 lock_A, 等待 lock_B
# thread2 (LWP 56791): 持有 lock_B, 等待 lock_A
# → 经典循环等待死锁 (Circular Wait Deadlock)

# 一行输出所有线程调用栈
(gdb) thread apply all bt

# 完成后恢复程序运行并分离
(gdb) detach
```

**解题要点:**

- `gdb -p PID` 挂载时程序会**暂停**, 不影响内存状态, 调试完可以 `detach` 让它继续。
- 死锁的特征: 所有工作线程都阻塞在 `pthread_mutex_lock` (或类似的同步原语) 上, 且形成循环等待。
- 在 `info threads` 的输出中, 每个线程当前所在的帧已经给出了关键线索——直接看它在等待哪个锁的地址, 再用 `info symbol 0x地址` 查出锁的名字。

> **Security Note**: `gdb -p` 挂载需要 `ptrace` 权限。在 Linux 4.0+ 的默认配置下, 普通用户只能 attach 到自己的进程。生产服务器应通过 `/proc/sys/kernel/yama/ptrace_scope` 严格限制 ptrace 权限 (建议设为 1 或 2), 防止恶意进程注入。

------

## 附录: 关键命令速查卡

```
┌─────────────────────────────────────────────────────────────────┐
│                    GDB 核心命令速查卡                             │
├────────────────┬────────────────────────────────────────────────┤
│ 断点管理        │ b func | b file:line | b *addr | b ... if cond │
│                │ watch var | rwatch var | awatch var             │
│                │ i b | disable N | enable N | delete N          │
├────────────────┼────────────────────────────────────────────────┤
│ 运行控制        │ r [args] | c | n [N] | s | si | ni | finish    │
│                │ until LINE | advance FUNC | return [val]        │
├────────────────┼────────────────────────────────────────────────┤
│ 数据检查        │ p expr | p/x expr | p var=val | display expr   │
│                │ x/Nfz addr | i locals | i args | i registers   │
├────────────────┼────────────────────────────────────────────────┤
│ 栈帧导航        │ bt | bt full | frame N | up | down             │
├────────────────┼────────────────────────────────────────────────┤
│ 多线程/进程     │ i threads | thread N | thread apply all bt     │
│                │ set scheduler-locking on/off                   │
│                │ attach PID | detach | i inferiors | inferior N │
├────────────────┼────────────────────────────────────────────────┤
│ 二进制审计      │ disas func | disas addr,+N | si | ni | x/Ngi  │
│                │ info symbol addr | info functions              │
├────────────────┼────────────────────────────────────────────────┤
│ TUI 模式        │ layout src | layout asm | layout regs          │
│                │ layout split | Ctrl+X A (切换) | Ctrl+L (刷新) │
└────────────────┴────────────────────────────────────────────────┘
```

------

*文档版本: v1.0 | 适用环境: GDB 14+, GCC 13+, Linux (Ubuntu 22.04+) | 标准: ISO C23*