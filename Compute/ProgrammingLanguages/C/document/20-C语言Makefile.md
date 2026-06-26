# Makefile 完整教程 (GNU Make 4.4.x)

> 基线参考: GNU Make Manual, Edition 0.77, GNU Make 4.4.1
> 环境假设: GNU/Linux, bash, GNU Make >= 4.0

---

## 目录

1. [Make 与 Makefile 的本质](#1-make-与-makefile-的本质)
2. [最小可用 Makefile](#2-最小可用-makefile)
3. [Make 的执行模型](#3-make-的执行模型)
4. [Rule 深入](#4-rule-深入)
5. [Recipe 执行机制](#5-recipe-执行机制)
6. [变量系统](#6-变量系统)
7. [自动变量](#7-自动变量)
8. [函数系统](#8-函数系统)
9. [条件判断](#9-条件判断)
10. [文件发现与目录搜索](#10-文件发现与目录搜索)
11. [隐式规则系统](#11-隐式规则系统)
12. [自动依赖生成](#12-自动依赖生成)
13. [并行构建](#13-并行构建)
14. [递归 Make](#14-递归-make)
15. [调试与诊断](#15-调试与诊断)
16. [特殊目标](#16-特殊目标)
17. [工程实践与规范](#17-工程实践与规范)
18. [常见陷阱](#18-常见陷阱)
19. [GNU Make 高级能力](#19-gnu-make-高级能力)
20. [GNU Make 与现代构建系统](#20-gnu-make-与现代构建系统)
21. [完整实战案例](#21-完整实战案例)
22. [总结](#22-总结)

---

## 1. Make 与 Makefile 的本质

### 1.1 Make 解决的根本问题

软件项目的核心构建挑战是: **如何在源文件发生变化时, 以最小代价重新产出正确的构建产物。**

朴素方案是全量重编译——每次改动都重新编译整个项目。对于规模稍大的 C/C++ 项目, 这意味着数分钟乃至数十分钟的等待。Make 的答案是: **只重新构建那些"过时 (out-of-date)"的目标 (target)。**

Make 通过以下机制实现增量构建:

1. 开发者声明每个构建产物 (target) 依赖哪些文件 (prerequisites)。
2. Make 读取这些声明, 构建一个有向无环图 (DAG)。
3. Make 比较 target 与 prerequisites 的文件修改时间戳 (mtime)。
4. 只有当 prerequisite 比 target 更新时, Make 才执行对应的构建命令 (recipe)。

这不是脚本, 这是对构建依赖关系的**声明式描述**。

### 1.2 声明式构建 vs 命令式脚本

| 维度 | 声明式构建 (Make) | 命令式脚本 (Shell Script) |
|------|------------------|--------------------------|
| 描述对象 | "什么依赖什么" | "按顺序执行什么" |
| 增量能力 | 内建, 基于依赖图 | 需手动实现 |
| 并行能力 | 内建 (`-j`), 由 DAG 决定 | 需手动管理 |
| 出错处理 | 构建图感知 | 需手动 `set -e` |
| 可重现性 | 依赖图保证幂等 | 取决于脚本实现 |

**关键认知:** Makefile 中的 recipe (配方) 行确实是 shell 命令, 但 Make 的核心价值不在于执行 shell, 而在于**决定是否需要执行, 以及以何种顺序执行**。把 Makefile 当 shell 脚本用是对 Make 的严重误用。

### 1.3 依赖图 (DAG) 模型

Make 将构建关系建模为有向无环图 (Directed Acyclic Graph, DAG):

- **节点 (Node):** 每一个 target (构建目标)
- **有向边 (Edge):** target → prerequisite 的依赖关系
- **叶节点 (Leaf):** 没有 prerequisites 的节点 (通常是源文件)

```
         main         <- 最终目标
        /     \
    main.o   util.o   <- 中间目标
      |         |
   main.c    util.c   <- 源文件 (叶节点)
                \
               util.h <- 头文件 (被多个目标依赖)
```

Make 对 DAG 执行**后序遍历 (post-order traversal)**: 先确保所有 prerequisites 是最新的, 再处理 target 本身。循环依赖会导致 Make 报错退出。

### 1.4 时间戳驱动的增量构建机制

Make 的"过时"判定算法 (针对每个 non-phony target):

```
对于 target T 与其 prerequisites P1, P2, ..., Pn:

1. 若 T 不存在  -> 执行 recipe (无条件重建)
2. 若任意 Pi 的 mtime > T 的 mtime  -> 执行 recipe
3. 否则  -> 跳过 (T 已是最新)
```

**重要细节:**
- Make 使用的是文件系统的 `mtime`, 不是内容哈希。
- `touch foo.c` 会使所有依赖 `foo.c` 的 target 重建, 即使内容未变。
- 部分现代构建系统 (如 Ninja) 改为内容哈希, 但 Make 坚持 mtime 语义。

### 1.5 Make 的核心工作流

```
开发者修改 main.c
        |
        v
   make (无参数)
        |
        v
   读取 Makefile
        |
        v
   构建依赖 DAG
        |
        v
   遍历 DAG, 检查时间戳
        |
   main.o 过时? -> 是 -> cc -c main.c -o main.o
        |
   main 过时?   -> 是 -> cc main.o util.o -o main
        |
        v
   构建完成
```

### 1.6 Makefile 在构建系统中的定位

Make 是**底层构建执行器 (build executor)**。在现代工程中, 它的定位是:

```
高层工具 (CMake / Meson / Autoconf)
         |
         | 生成
         v
      Makefile       <- Make 在这里
         |
         | 驱动
         v
    编译器/链接器/工具链
```

即便项目使用 CMake, 其后端之一仍然是 GNU Make。理解 Make 是理解整个 C/C++ 构建体系的基础。

### 1.7 GNU Make vs POSIX make 简述

POSIX (IEEE Std 1003.1) 定义了 `make` 的最小行为集。GNU Make 是 POSIX 的超集, 添加了大量扩展:

| 特性 | POSIX make | GNU Make |
|------|-----------|---------|
| 模式规则 (pattern rules) `%` | 无 | 有 (GNU 扩展) |
| 函数 `$(subst ...)` 等 | 无 | 有 (GNU 扩展) |
| `.PHONY` | 无 | 有 (GNU 扩展) |
| `ifeq / ifneq` | 无 | 有 (GNU 扩展) |
| `-j` 并行构建 | 可选 | 有 |
| 后缀规则 `.c.o:` | 有 | 有 (兼容, 已过时) |
| 自动变量 `$@, $<` 等 | 部分 | 完整支持 |
| `include` | POSIX 2017 起 | 有 |

> **约定:** 本教程中凡未特别说明的特性均为 GNU Make 语义。标注 "[GNU 扩展]" 的特性在 POSIX make 中不可用。

---

## 2. 最小可用 Makefile

### 2.1 Rule 的基本结构

Makefile 的基本构造块是**规则 (rule)**:

```makefile
target ... : prerequisites ...
	recipe
	recipe
	...
```

三个组成部分:

- **目标 (target):** 通常是要生成的文件名, 也可以是一个操作名称 (phony target)。
- **先决条件 (prerequisites):** target 依赖的文件列表。Make 在执行 recipe 前确保这些文件是最新的。
- **配方 (recipe):** 生成 target 所需的 shell 命令序列。**每一行 recipe 必须以 TAB 字符开头**, 这是 Make 语法的硬性要求。

### 2.2 TAB 语义——为什么必须是 TAB

这是 Make 最著名的历史遗留问题。原因是设计者 Stuart Feldman 在 1976 年写初版时选择了 TAB 作为 recipe 行的标识符, 而当时已有用户依赖这个行为, 因此无法更改。

TAB 不是"缩进风格", 而是**语法 token**。Make 的 lexer 用它区分"这是 recipe"与"这是规则/变量定义"。任何 recipe 行第一个字符必须是 `\t` (0x09)。空格 (0x20) 会导致语法错误:

```
Makefile:3: *** missing separator.  Stop.
```

**实践建议:** 配置编辑器对 `.mk` 和 `Makefile` 文件不进行 tab-to-spaces 转换。在 Vim 中: `:set noexpandtab`。

### 2.3 默认目标 (first target)

Make 在没有命令行参数时, 构建 Makefile 中**第一个出现的非特殊目标**。惯例是将 `all` 作为第一个目标:

```makefile
.PHONY: all
all: main
```

特殊目标 (以 `.` 开头且全大写, 如 `.PHONY`) 不参与"第一个目标"的选取。

也可通过特殊变量 `.DEFAULT_GOAL` 显式指定:

```makefile
.DEFAULT_GOAL := all
```

### 2.4 最小可运行示例

以下是一个编译单文件 C 程序的最小 Makefile:

```makefile
# 最小 Makefile 示例
CC      := gcc
CFLAGS  := -Wall -O2

main: main.c
	$(CC) $(CFLAGS) -o main main.c

.PHONY: clean
clean:
	rm -f main
```

对应的 `main.c`:

```c
#include <stdio.h>

int main(void) {
    printf("Hello, Make!\n");
    return 0;
}
```

执行:

```bash
$ make          # 首次构建: 执行 gcc -Wall -O2 -o main main.c
$ make          # 再次执行: main is up to date. (跳过)
$ touch main.c  # 模拟修改
$ make          # 重新构建
$ make clean    # 清理
```

### 2.5 Make 如何决定"是否需要执行"

Make 针对每个 target 执行以下判定 (伪代码):

```
function needs_rebuild(target T):
    if T is phony:
        return True                      // phony target 永远重建
    if T does not exist as file:
        return True                      // 文件不存在, 必须构建
    for each prerequisite P of T:
        ensure P is up-to-date           // 递归处理 prerequisites
        if mtime(P) > mtime(T):
            return True                  // 有 prerequisite 比 target 新
    return False                         // target 已是最新
```

**关键推论:**
1. 若 target 文件存在且所有 prerequisites 都比它旧, recipe 不会执行。
2. 若 target 没有任何 prerequisites, Make 只在 target 文件不存在时执行 recipe。
3. Phony target 绕过时间戳检查, 每次都执行。

---

## 3. Make 的执行模型

这是理解 Make 所有"反直觉"行为的根基。**必须掌握。**

### 3.1 两阶段执行模型

GNU Make 的执行分为严格的两个阶段:

```
┌─────────────────────────────────────────────────────────┐
│                    Phase 1: Read-in                      │
│                                                          │
│  读取 Makefile  →  解析规则/变量  →  立即展开 (:=)       │
│  处理 include  →  执行条件判断  →  构建内部数据结构      │
└─────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────┐
│                   Phase 2: Target-update                 │
│                                                          │
│  确定目标  →  遍历 DAG  →  延迟展开 (=)  →  时间戳检查  │
│  执行 recipe  →  更新时间戳                              │
└─────────────────────────────────────────────────────────┘
```

#### Phase 1: Read-in 阶段详解

1. **读取 Makefile:** 按顺序读取 Makefile 及所有 `include` 的文件。
2. **解析规则:** 识别 target, prerequisites, recipe。此时 recipe 中的变量**不展开**。
3. **立即展开变量:** `:=` / `::=` 定义的变量在此阶段立即求值。
4. **处理 `ifeq` / `ifdef`:** 条件判断在此阶段解析, 决定哪些行被纳入 Makefile。
5. **处理 `define`:** 多行变量定义被记录。

#### Phase 2: Target-update 阶段详解

1. **确定构建目标:** 根据命令行参数或 `.DEFAULT_GOAL`。
2. **遍历 DAG:** 从目标出发, 递归检查所有 prerequisites。
3. **延迟展开变量:** `=` 定义的递归变量在此时展开 (在 recipe 中使用时)。
4. **时间戳比较:** 判断是否需要重建。
5. **执行 recipe:** 逐行启动 shell 执行命令。

### 3.2 为什么"Make 不是顺序解释执行"

以下 Makefile 展示了一个常见的错误预期:

```makefile
# 错误理解: 认为 OBJECTS 在定义时就被"计算"
OBJECTS = main.o util.o

# 这里 OBJECTS 还没有被"使用", 只是被记录
main: $(OBJECTS)
	$(CC) -o $@ $^

# 此时才添加一个对象文件
OBJECTS += extra.o
```

由于 `OBJECTS` 使用 `=` (递归展开), 它在 Phase 2 执行 `main` 的 recipe 时才被展开。此时 `OBJECTS` 的值已经包含 `extra.o`。这是**符合预期的行为**, 但与"顺序脚本"思维相悖。

### 3.3 完整执行流程

```
┌──────────────┐
│  命令行调用   │
│  make [args] │
└──────┬───────┘
       │
       ▼
┌──────────────────────────────────────────────┐
│  Parse Phase                                 │
│  - 读取 Makefile (含 include)                │
│  - 解析变量定义 (记录 = / 立即求值 :=)        │
│  - 解析 ifeq/ifdef (立即求值)                │
│  - 解析规则 (记录 target/prereqs/recipe)     │
└──────────────────────┬───────────────────────┘
                       │
                       ▼
┌──────────────────────────────────────────────┐
│  Dependency Graph Construction               │
│  - 从命令行目标 (或默认目标) 出发             │
│  - 递归展开所有 prerequisites                │
│  - 检测循环依赖 (报错)                       │
│  - 建立完整的 DAG                            │
└──────────────────────┬───────────────────────┘
                       │
                       ▼
┌──────────────────────────────────────────────┐
│  Timestamp Check & Remake Decision           │
│  - 后序遍历 DAG                              │
│  - 对每个 target: 比较 mtime(target) vs      │
│    max(mtime(prerequisites))                 │
│  - 确定需要重建的 target 集合                │
└──────────────────────┬───────────────────────┘
                       │
                       ▼
┌──────────────────────────────────────────────┐
│  Shell Execution Phase                       │
│  - 按拓扑顺序执行需要重建的 targets           │
│  - 每行 recipe -> fork/exec shell            │
│  - 检查退出码 (非 0 -> 报错, 除非有 -)       │
│  - 更新 target 文件的 mtime                  │
└──────────────────────────────────────────────┘
```

### 3.4 这一模型导致的"反直觉"行为举例

**案例 1: 变量在 recipe 中的后期展开**

```makefile
VAR = initial

all:
	@echo $(VAR)   # 输出 "modified", 而非 "initial"

VAR = modified
```

原因: `all` 的 recipe 在 Phase 2 执行时才展开 `$(VAR)`, 此时 `VAR` 的最终值是 `modified`。

**案例 2: `include` 触发重建**

```makefile
-include config.mk

config.mk:
	./generate-config.sh
```

Make 在 Phase 1 遇到 `include config.mk` 时, 若文件不存在, 会**记录此需求**。Phase 1 完成后, Make 尝试**重建 `config.mk`** (若有对应规则), 然后**重新启动整个 Phase 1**。这是 Make 的 self-remaking makefile 机制, 详见第 19 章。

---

## 4. Rule 深入

### 4.1 显式规则 (Explicit Rules)

最基本的规则形式。完整语法:

```makefile
targets : prerequisites
	recipe
```

一条规则可以有多个 targets:

```makefile
foo.o bar.o : common.h
	# 此 recipe 对 foo.o 和 bar.o 分别执行一次
	# 注意: $@ 在各次执行中分别是 foo.o 和 bar.o
```

等价于:

```makefile
foo.o : common.h
bar.o : common.h
```

### 4.2 隐式规则 (Implicit Rules)

隐式规则是 Make 内建的"通用构建模板"。当 Make 需要构建某个 target, 而 Makefile 中没有显式 recipe 时, Make 会搜索隐式规则数据库。

最常用的内建隐式规则:

```makefile
# 内建: 从 .c 文件编译 .o 文件
%.o : %.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c -o $@ $<

# 内建: 从 .cc 或 .cpp 编译 .o
%.o : %.cc
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c -o $@ $<

# 内建: 从 .o 文件链接可执行文件
% : %.o
	$(CC) $(LDFLAGS) $^ $(LOADLIBES) $(LDLIBS) -o $@
```

**工程建议:** 内建隐式规则依赖特定变量名 (`CC`, `CFLAGS` 等), 覆盖这些变量即可定制行为。对性能敏感的大型项目, 建议用 `-r` 禁用内建规则, 显式声明所有规则。

### 4.3 模式规则 (Pattern Rules) [GNU 扩展]

模式规则是 GNU Make 对隐式规则的通用化, 使用 `%` 作为通配符:

```makefile
# % 匹配非空字符串, 称为"stem (词干)"
%.o : %.c
	$(CC) $(CFLAGS) -c -o $@ $<

# 多 target 模式规则
%.tab.c %.tab.h : %.y
	bison -d $<
```

`%` 在 target 中匹配的部分, 在 prerequisites 中自动替换。`$*` 自动变量表示匹配到的 stem。

```makefile
# 示例: 将所有 .txt 转换为 .html
%.html : %.txt
	pandoc -o $@ $<

# 使用
docs: intro.html guide.html api.html
```

### 4.4 静态模式规则 (Static Pattern Rules) [GNU 扩展]

静态模式规则将模式规则限制在指定的 target 列表, 避免误匹配:

```makefile
# 语法:
# targets : target-pattern : prereq-patterns
#     recipe

OBJECTS := main.o util.o parser.o

$(OBJECTS) : %.o : %.c
	$(CC) $(CFLAGS) -c -o $@ $<
```

对比普通模式规则:

| 特性 | 模式规则 `%.o : %.c` | 静态模式规则 |
|------|---------------------|-------------|
| 适用范围 | 所有符合模式的 target | 仅限指定列表 |
| 误匹配风险 | 存在 | 极低 |
| 错误诊断 | 较难 | 若 target 不符合模式则报错 |
| 推荐场景 | 通用规则定义 | 明确的文件列表 |

### 4.5 双冒号规则 (Double-colon Rules)

普通规则 (单冒号) 要求一个 target 只有一套 recipe。双冒号规则允许同一 target 有多个独立的规则块, 各自独立判断是否执行:

```makefile
# 每个 :: 块独立检查 prerequisites
config :: site.yml
	update-from-site

config :: user.yml
	update-from-user
```

当某个 `config` 对应的 prerequisite 更新时, 只执行对应的 `::` 块。双冒号规则在实践中较少使用, 主要用于需要"多个独立更新触发"的场景。

**限制:** 同一 target 不能混用单冒号和双冒号规则。

### 4.6 Order-only Prerequisites [GNU 扩展]

语法: 在 `|` 符号之后列出的 prerequisites 是 order-only 的:

```makefile
output/main.o : src/main.c | output/
	$(CC) -c $< -o $@

output/ :
	mkdir -p $@
```

Order-only prerequisites 的语义:
- Make 确保 `output/` 目录**存在** (若不存在则创建)。
- 但 Make **不会**因为 `output/` 的 mtime 变化而重建 `output/main.o`。

这解决了一个经典问题: 目录的 mtime 在其内容变化时会改变, 如果将目录作为普通 prerequisite, 每次有文件加入该目录都会触发不必要的重建。

### 4.7 空目标 (Empty Target)

空目标是一种惯用技巧, 用文件的存在与否记录操作是否执行过:

```makefile
# .formatted 文件不实际存在, 用作"格式化操作已执行"的记录
.formatted : $(SOURCES)
	clang-format -i $(SOURCES)
	@touch $@
```

每次 `$(SOURCES)` 中有文件更新, 格式化就会重新执行, 并更新 `.formatted` 的时间戳。

### 4.8 无 Recipe 规则与无 Prerequisite 规则

**无 recipe 规则:** 仅声明依赖关系, 不提供构建命令:

```makefile
# 告知 Make: main.o 依赖 config.h
# 构建命令由隐式规则提供
main.o : config.h
```

**无 prerequisite 规则:** target 没有依赖:

```makefile
# 若 TAGS 文件存在则永不重建 (无 prerequisites 时 target 存在即跳过)
TAGS :
	ctags -R .
```

注意: 若将此 target 声明为 `.PHONY`, 则每次都执行:

```makefile
.PHONY: TAGS
TAGS :
	ctags -R .
```

### 4.9 Phony Targets (必须重点掌握)

Phony target 是不对应任何实际文件的 target, 用于表示"操作"而非"文件":

```makefile
.PHONY: all clean install test

all: main

clean:
	rm -f $(OBJECTS) main

install: main
	install -D main $(DESTDIR)$(PREFIX)/bin/main

test: main
	./run_tests.sh
```

**为什么必须声明 `.PHONY`:**

若当前目录存在名为 `clean` 的文件, 且 `clean:` 没有 prerequisites, Make 会认为 target `clean` 已是最新 (文件存在, 无 prerequisites 变化), 从而**跳过执行**。声明 `.PHONY: clean` 告知 Make: 此 target 永远需要执行, 不做时间戳检查。

```makefile
# 危险: 若目录下有 clean 文件, 此 recipe 永远不执行
clean:
	rm -f *.o

# 正确
.PHONY: clean
clean:
	rm -f *.o
```

**性能提示:** `.PHONY` 还有另一个作用——Make 不会为 phony target 搜索隐式规则, 避免不必要的规则查找开销。

---

## 5. Recipe 执行机制

### 5.1 每行 Recipe 独立 Shell

**这是最重要的 recipe 语义**: Make 为 recipe 中的**每一行**启动一个独立的 shell 进程。前一行的环境变化不会传递到下一行:

```makefile
# 错误: cd 在第二行失效
wrong:
	cd /tmp
	pwd          # 输出仍是原始目录, 不是 /tmp

# 正确: 用 && 或 ; 在同一行内连接命令
correct:
	cd /tmp && pwd

# 或使用反斜杠续行 (仍是同一 shell)
correct2:
	cd /tmp; \
	pwd; \
	ls -la
```

**原理:** Make 通过 `$(SHELL) -c "command"` 执行每行 recipe。`cd` 只改变子 shell 的工作目录, 对 Make 进程本身无影响。

### 5.2 `.ONESHELL` [GNU 扩展]

`.ONESHELL` 是特殊目标, 使同一 target 的所有 recipe 行在**同一个 shell 进程**中执行:

```makefile
.ONESHELL:

deploy:
	cd /opt/app
	git pull
	systemctl restart app    # 此时 cd 有效
```

**注意:** `.ONESHELL` 影响整个 Makefile 中所有规则的 recipe 执行方式。`@`, `-`, `+` 前缀在 `.ONESHELL` 下只对 recipe 第一行有效。

### 5.3 Recipe 前缀修饰符

每行 recipe 可以有以下修饰符, 置于行首 (TAB 之后):

#### `@` —— 禁止回显

Make 默认在执行命令前打印命令本身 (称为"回显/echoing")。`@` 抑制此行为:

```makefile
build:
	@echo "Building..."    # 只输出 "Building...", 不打印命令本身
	$(CC) -o main main.c   # 打印命令 + 执行
```

`make -s` (`--silent`) 全局抑制所有回显, 等效于每行都有 `@`。

#### `-` —— 忽略错误

Make 默认在 recipe 返回非零退出码时终止构建。`-` 使 Make 忽略此行的错误:

```makefile
clean:
	-rm -f *.o      # 即使没有 .o 文件 (rm 报错), 也继续执行
	-rm -f main
```

**安全提示:** 过度使用 `-` 会掩盖真实错误。仅在"命令失败是预期行为"时使用 (如清理操作)。

#### `+` —— 强制执行 (忽略 `-n`)

即使 Make 以 `--just-print` (`-n`) 运行, 带 `+` 的 recipe 行仍会实际执行:

```makefile
recurse:
	+$(MAKE) -C subdir    # make -n 时仍执行子 make
```

`+` 主要用于递归 Make 场景, 确保 jobserver 协议正确传递。

### 5.4 错误处理与 Shell 退出码传播

Make 检查每行 recipe 的退出码。若退出码非零且无 `-` 修饰符, Make 打印错误并终止:

```
make: *** [Makefile:5: main.o] Error 1
```

`make -k` (`--keep-going`) 使 Make 在出错后继续构建其他不依赖错误 target 的 targets。

### 5.5 SHELL 变量与 `.SHELLFLAGS`

Make 通过 `$(SHELL)` 变量指定执行 recipe 的 shell, 默认为 `/bin/sh`:

```makefile
# 切换到 bash (使用 bash 特性时必要)
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
```

`.SHELLFLAGS` [GNU 扩展] 控制传递给 shell 的标志, 默认为 `-c`。推荐的安全设置:

| 标志 | 作用 |
|------|------|
| `-e` | 命令失败立即退出 |
| `-u` | 使用未定义变量时报错 |
| `-o pipefail` | pipeline 中任意命令失败则失败 |
| `-c` | 必须保留, Make 用它传递命令字符串 |

### 5.6 Shell 变量与 Make 变量的边界

Make 在执行 recipe 前会展开其中的 Make 变量 (`$(VAR)`), 然后将结果字符串传给 shell。这意味着:

```makefile
FILES := a.c b.c c.c

show:
	# $(FILES) 被 Make 展开为 "a.c b.c c.c"
	# 然后 shell 执行: for f in a.c b.c c.c; do echo $f; done
	for f in $(FILES); do \
		echo $$f; \
	done
```

**关键:** Shell 变量使用 `$$` 转义 (`$$f` -> shell 看到 `$f`)。使用 `$f` 会被 Make 尝试展开为 Make 变量 `$(f)`, 通常为空。

```makefile
# 错误: Make 展开 $f 为空
wrong:
	for f in a b c; do echo $f; done

# 正确: $$ 传递给 shell 后变为 $f
correct:
	for f in a b c; do echo $$f; done
```

---

## 6. 变量系统

变量系统是 Make 中最复杂、最容易出错的部分。必须理解"展开时机"。

### 6.1 变量定义与引用

基本引用语法: `$(VAR)` 或 `${VAR}`。单字符变量可用 `$V` (不推荐, 易混淆)。

引用未定义变量不报错, 返回空字符串 (除非使用 `--warn-undefined-variables`)。

### 6.2 赋值运算符完整对比

| 运算符 | 名称 | 展开时机 | 语义 |
|--------|------|---------|------|
| `=` | Recursive (递归赋值) | 使用时展开 | 值可以引用后续定义的变量 |
| `:=` | Simple (简单赋值) | 定义时展开 | 值在定义时立即求值 |
| `::=` | POSIX Simple | 定义时展开 | 与 `:=` 等价 (POSIX 2012) |
| `?=` | Conditional (条件赋值) | 使用时展开 | 仅当变量未定义时赋值 |
| `+=` | Append (追加赋值) | 继承原变量展开方式 | 追加到现有值 |
| `!=` | Shell (shell 赋值) | 定义时执行 | 执行 shell 命令, 将输出赋给变量 |

#### `=` vs `:=` 的核心区别

```makefile
# 递归展开 (=): 每次使用 FOO 时都重新展开
X = hello
FOO = $(X) world
X = goodbye
all:
	@echo $(FOO)   # 输出: goodbye world

# 简单展开 (:=): 定义时立即求值
X = hello
BAR := $(X) world
X = goodbye
all:
	@echo $(BAR)   # 输出: hello world
```

**性能考量:** 递归展开变量在每次使用时都完整展开, 若变量包含 `$(shell ...)` 等调用, 每次使用都会重复执行。**优先使用 `:=`**, 除非确实需要"延迟求值"语义。

#### `?=` 条件赋值

```makefile
# 允许命令行覆盖默认值的惯用模式
PREFIX ?= /usr/local
CC     ?= gcc

# 等价于:
# ifeq ($(origin PREFIX), undefined)
#   PREFIX = /usr/local
# endif
```

#### `+=` 追加赋值

```makefile
CFLAGS := -Wall
CFLAGS += -O2     # CFLAGS 变为 "-Wall -O2"

# 若原变量是递归展开类型, += 追加后仍是递归展开
SOURCES  = main.c
SOURCES += util.c  # 递归展开, 保持原语义
```

#### `!=` Shell 赋值 [GNU 扩展]

```makefile
# 等价于 $(shell ...) 赋值, 但语法不同
GIT_HASH != git rev-parse --short HEAD
DATE     != date +%Y%m%d

# 等价写法:
# GIT_HASH := $(shell git rev-parse --short HEAD)
```

### 6.3 Target-Specific Variables [GNU 扩展]

为特定 target 定义局部变量, 覆盖全局定义:

```makefile
CFLAGS := -O2

# debug target 及其所有 prerequisites 的构建使用 -g
debug: CFLAGS := -g -DDEBUG
debug: main

main: main.o util.o
	$(CC) $(CFLAGS) -o $@ $^

main.o util.o: %.o: %.c
	$(CC) $(CFLAGS) -c -o $@ $<
```

**重要:** target-specific 变量**传递给依赖链**: `debug` target 的 `CFLAGS := -g` 在构建 `main.o`, `util.o` 时同样生效。

### 6.4 Pattern-Specific Variables [GNU 扩展]

类似 target-specific, 但作用于匹配模式的所有 target:

```makefile
# 所有 .o 文件的编译都启用 -fPIC
%.o: CFLAGS += -fPIC

# test_ 开头的二进制启用调试符号
test_%: CFLAGS += -g
test_%: LDFLAGS += -fsanitize=address
```

### 6.5 `override` —— 强制覆盖命令行变量

命令行传入的变量默认优先级高于 Makefile 中的赋值。`override` 关键字使 Makefile 内的赋值强制生效:

```makefile
# make CC=clang 无法覆盖此定义
override CC := gcc

# 追加模式: 在命令行值基础上追加
override CFLAGS += -DPROJECT_INTERNAL
```

**使用场景:** 强制使用特定工具链, 或追加不允许用户删除的编译标志。

### 6.6 `define` / `endef` —— 多行变量

```makefile
define USAGE_TEXT
Usage: make [TARGET]

Targets:
  all     Build everything
  clean   Remove build artifacts
  test    Run test suite
endef

help:
	@echo '$(USAGE_TEXT)'
```

多行变量中的换行符被保留。在 recipe 中使用时, 换行符处理与 `$(shell)` 调用类似。

`define` 默认使用递归展开语义。可配合 `::=` 或 `:=` 使用简单展开:

```makefile
define SIMPLE_MULTI :=
line one
line two
endef
```

### 6.7 环境变量与 `export` / `unexport`

Make 启动时自动将所有环境变量导入为 Make 变量。子 Make 进程 (递归 Make) 通过环境变量获得父 Make 的变量:

```makefile
# 导出指定变量到子 make 的环境
export CC CFLAGS LDFLAGS

# 导出所有变量 (慎用, 可能污染子进程环境)
export

# 阻止某变量导出
unexport INTERNAL_VAR

# 或使用特殊目标
.EXPORT_ALL_VARIABLES:
```

**规则优先级 (从高到低):**

```
1. override 变量 (make override CC=clang)
2. 命令行变量 (make CC=clang)
3. Makefile 内 override 定义
4. Makefile 内普通定义
5. 环境变量 (make -e 时优先于 Makefile 内定义)
6. 内建默认值
```

注意: 默认情况下 Makefile 内定义优先于环境变量。`make -e` 反转此优先级。

### 6.8 `$(flavor ...)` 与 `$(origin ...)` [GNU 扩展]

```makefile
# flavor: 返回变量的展开类型
# 可能的值: undefined, recursive, simple
$(flavor VAR)

# origin: 返回变量的来源
# 可能的值: undefined, default, environment, environment override,
#           file, command line, override, automatic
$(origin VAR)
```

实践用途:

```makefile
# 仅当变量来自 Makefile 或未定义时才赋值
ifeq ($(origin CC), undefined)
  CC := gcc
endif
ifeq ($(origin CC), default)
  CC := gcc
endif
```

---

## 7. 自动变量

自动变量在每条规则的 recipe 执行时动态设定, 反映当前规则的 target 和 prerequisites。

### 7.1 核心自动变量完整说明

| 变量 | 展开为 | 说明 |
|------|--------|------|
| `$@` | 当前 target 的文件名 | 最常用 |
| `$<` | 第一个 prerequisite 的文件名 | 编译规则常用 |
| `$^` | 所有 prerequisites (去重, 空格分隔) | 链接规则常用 |
| `$+` | 所有 prerequisites (不去重, 保留顺序) | 需要重复项时用 |
| `$?` | 比 target 新的所有 prerequisites | 增量更新场景 |
| `$*` | 模式规则中匹配的 stem (词干) | 仅模式规则有效 |
| `$(@D)` | `$@` 的目录部分 | 等价于 `$(dir $@)` |
| `$(@F)` | `$@` 的文件名部分 | 等价于 `$(notdir $@)` |
| `$(*D)` | `$*` 的目录部分 | |
| `$(*F)` | `$*` 的文件名部分 | |
| `$(<D)` | `$<` 的目录部分 | |
| `$(<F)` | `$<` 的文件名部分 | |

### 7.2 用法示例

```makefile
# $@ 和 $^: 链接规则
main: main.o util.o parser.o
	$(CC) $(LDFLAGS) -o $@ $^
#   $@ = main
#   $^ = main.o util.o parser.o

# $< : 编译规则 (只需要第一个 prerequisite)
%.o : %.c
	$(CC) $(CFLAGS) -c -o $@ $<
#   $@ = foo.o (以 foo.c 为例)
#   $< = foo.c

# $* : 模式规则的 stem
%.tab.c %.tab.h : %.y
	bison -d -o $*.tab.c $<
#   $* = 匹配 % 的部分 (如 parser)

# $? : 仅重新处理更新的文件
lib.a : foo.o bar.o baz.o
	ar ru $@ $?    # 只更新比 lib.a 新的 .o 文件
	ranlib $@
```

### 7.3 `$^` vs `$+` 的区别

```makefile
test: a.o b.o a.o c.o
	@echo '$^: $^'   # a.o b.o c.o  (去重)
	@echo '$+: $+'   # a.o b.o a.o c.o  (不去重)
```

`$+` 主要用于链接器需要重复指定库的场景:

```makefile
# 解决循环依赖: libA 依赖 libB, libB 又依赖 libA
prog: main.o -lA -lB -lA
	$(CC) -o $@ $+
```

### 7.4 常见误用

**误用 1: 在非模式规则中使用 `$*`**

`$*` 在显式规则中行为未定义 (通常为空)。仅在模式规则中使用。

**误用 2: 混淆 `$<` 与 `$^`**

```makefile
# 错误: $< 只取第一个 prerequisite
prog: main.o util.o
	$(CC) -o $@ $<    # 只链接 main.o!

# 正确:
prog: main.o util.o
	$(CC) -o $@ $^
```

**误用 3: 在变量定义中使用自动变量**

自动变量仅在 recipe 中有效。在 prerequisites 或变量定义中使用会得到空值。

```makefile
# 错误: $@ 在 prerequisites 中无意义
%.o: $(basename $@).c   # 错误!
	$(CC) -c -o $@ $<

# 正确:
%.o: %.c
	$(CC) -c -o $@ $<
```

---

## 8. 函数系统

GNU Make 提供了丰富的内建函数, 用于文本处理、文件操作、条件逻辑等。函数调用语法:

```makefile
$(function arg1,arg2,arg3)
# 或
${function arg1,arg2,arg3}
```

**重要:** Make 函数是**文本处理函数**, 不是 shell 函数。它们在 Make 的变量展开阶段执行, 不产生子进程 (除 `$(shell ...)` 外)。

### 8.1 文本处理函数

#### `$(subst from,to,text)` —— 字符串替换

```makefile
# 将 text 中所有 from 替换为 to (精确匹配)
$(subst .c,.o,main.c util.c)   # -> main.o util.o
$(subst ee,EE,feet on the street)   # -> fEEt on the strEEt
```

#### `$(patsubst pattern,replacement,text)` —— 模式替换

```makefile
# % 是通配符
$(patsubst %.c,%.o,main.c util.c foo.h)   # -> main.o util.o foo.h
# (foo.h 不匹配 %.c, 保持不变)

# 简写语法: $(var:pattern=replacement)
SOURCES := main.c util.c
OBJECTS := $(SOURCES:.c=.o)        # -> main.o util.o
OBJECTS := $(SOURCES:%.c=%.o)      # 等价
```

#### `$(strip text)` —— 去除首尾空白及压缩内部空白

```makefile
$(strip   hello   world  )   # -> hello world
```

#### `$(findstring find,text)` —— 查找子串

```makefile
# 找到返回 find, 否则返回空
$(findstring gcc,$(CC))   # 若 CC 含 "gcc" 则返回 "gcc"
```

#### `$(filter pattern...,text)` —— 过滤保留

```makefile
SOURCES := main.c util.c test.h config.mk
C_FILES := $(filter %.c,$(SOURCES))   # -> main.c util.c
```

#### `$(filter-out pattern...,text)` —— 过滤排除

```makefile
ALL_OBJS := main.o test.o util.o mock.o
PROD_OBJS := $(filter-out test.% mock.%,$(ALL_OBJS))   # -> main.o util.o
```

#### `$(sort list)` —— 排序并去重

```makefile
$(sort foo bar foo baz bar)   # -> bar baz foo
```

### 8.2 字符串操作函数

```makefile
$(word n,text)          # 取第 n 个单词 (1-based)
$(wordlist s,e,text)    # 取第 s 到 e 个单词
$(words text)           # 单词总数
$(firstword text)       # 第一个单词, 等价于 $(word 1,...)
$(lastword text)        # 最后一个单词 [GNU 扩展]
```

```makefile
LIST := alpha beta gamma delta
$(word 2,$(LIST))        # -> beta
$(wordlist 2,3,$(LIST))  # -> beta gamma
$(words $(LIST))         # -> 4
$(lastword $(LIST))      # -> delta
```

### 8.3 文件名处理函数

```makefile
$(dir names...)      # 提取目录部分 (包含尾部 /)
$(notdir names...)   # 提取文件名部分
$(suffix names...)   # 提取后缀 (含 .)
$(basename names...) # 去除后缀
$(addsuffix suf,names...)  # 添加后缀
$(addprefix pre,names...)  # 添加前缀
$(join list1,list2)        # 逐词连接两个列表
```

```makefile
PATHS := src/main.c include/util.h

$(dir $(PATHS))      # -> src/ include/
$(notdir $(PATHS))   # -> main.c util.h
$(suffix $(PATHS))   # -> .c .h
$(basename $(PATHS)) # -> src/main include/util

$(addsuffix .o,main util)     # -> main.o util.o
$(addprefix src/,main.c)      # -> src/main.c

$(join a b c,1 2 3)           # -> a1 b2 c3
```

### 8.4 文件发现函数

#### `$(wildcard pattern)` —— 文件通配符展开

```makefile
# 与 shell glob 等价, 但在 Make 变量展开阶段执行
SOURCES := $(wildcard src/*.c)
ALL_C   := $(wildcard **/*.c)   # 注意: 不支持递归通配, 需 shell 支持

# 检测文件是否存在
ifneq ($(wildcard config.local.mk),)
  include config.local.mk
endif
```

**重要:** `$(wildcard *.c)` 若无匹配文件, 返回**空字符串**, 而非字面量 `*.c`。这与 shell glob 行为不同 (shell 在无匹配时默认保留字面量)。

#### `$(realpath names...)` 与 `$(abspath names...)` [GNU 扩展]

```makefile
$(realpath src/../lib)   # 解析符号链接, 返回规范绝对路径
$(abspath src/../lib)    # 不解析符号链接, 返回规范绝对路径
```

### 8.5 条件与逻辑函数

```makefile
$(if condition,then-part[,else-part])
$(or condition1[,condition2...])
$(and condition1[,condition2...])
```

```makefile
# $(if): 条件非空则取 then-part
BUILD_TYPE ?= release
FLAGS := $(if $(filter debug,$(BUILD_TYPE)),-g,-O2)

# $(or): 返回第一个非空参数
CC := $(or $(CC),gcc,cc)

# $(and): 所有参数非空则返回最后一个, 否则返回空
ALL_SET := $(and $(CC),$(CXX),$(AR))
```

### 8.6 `$(foreach var,list,text)` —— 循环展开 [GNU 扩展]

```makefile
# 对 list 中每个 word 赋给 var, 展开 text, 结果空格连接
DIRS := src lib test
INCLUDES := $(foreach d,$(DIRS),-I$(d))
# -> -Isrc -Ilib -Itest

# 更复杂的用法
define make_target
$(1)/%.o: $(1)/%.c
	$(CC) -c -o $$@ $$<
endef

$(foreach d,$(DIRS),$(eval $(call make_target,$(d))))
```

### 8.7 `$(call var,param1,param2,...)` —— 用户自定义函数 [GNU 扩展]

```makefile
# 定义"函数" (本质是含参数占位符的变量)
# $1, $2, ... 是参数
reverse = $(2) $(1)
swap    = $(call reverse,$(1),$(2))

result := $(call swap,hello,world)   # -> world hello

# 实用示例: 生成编译规则
define compile_rule
$(1)/%.o: $(1)/%.c $(1)/%.h
	$(CC) $(CFLAGS) -I$(1) -c -o $$@ $$<
endef

$(eval $(call compile_rule,src))
$(eval $(call compile_rule,lib))
```

### 8.8 `$(eval text)` —— 动态规则生成 [GNU 扩展]

`$(eval ...)` 是 GNU Make 中最强大也最危险的函数。它将参数作为 Makefile 语法**二次求值 (re-parse)**, 允许动态生成规则和变量定义:

```
$(eval text)
     │
     │ 展开 text (变量替换等)
     │
     ▼
  展开后的文本
     │
     │ 重新解析为 Makefile 语法
     │
     ▼
  新的规则/变量被加入 Make 内部数据库
```

```makefile
# 动态生成规则
define GEN_RULE
$(1).o : $(1).c
	$(CC) -c -o $$@ $$<

.PHONY: build-$(1)
build-$(1): $(1).o
endef

MODULES := main util parser

$(foreach m,$(MODULES),$(eval $(call GEN_RULE,$(m))))
```

**注意 `$$` 的使用:** 在 `define` 块内部, `$` 在被 `$(eval)` 处理时会经历两次展开。第一次展开 `$(call ...)` 时, `$$@` 变为 `$@`; 第二次 Make 解析生成的规则时, `$@` 才被解释为自动变量。

**安全注意:** `$(eval)` 可以执行任意 Make 代码, 包括修改关键变量。谨防构建输入注入。

### 8.9 `$(shell command)` [GNU 扩展]

```makefile
# 执行 shell 命令, 返回标准输出 (换行符替换为空格)
GIT_HASH := $(shell git rev-parse --short HEAD 2>/dev/null || echo unknown)
PLATFORM := $(shell uname -m)
```

**性能警告:** `$(shell ...)` 在每次变量展开时都会 fork/exec。若在递归变量 (`=`) 中使用且该变量被频繁引用, 性能代价极大。**始终用 `:=` 定义包含 `$(shell ...)` 的变量**:

```makefile
# 错误: 每次使用 VERSION 都会执行 git 命令
VERSION = $(shell git describe --tags)

# 正确: 只在 Phase 1 执行一次
VERSION := $(shell git describe --tags)
```

### 8.10 `$(file op filename[,text])` [GNU 扩展, Make 4.0+]

```makefile
# 写文件 (> 覆盖, >> 追加)
$(file > build.log,Build started at $(shell date))
$(file >> build.log,Targets: $(MAKECMDGOALS))

# 读文件
CONTENT := $(file < version.txt)
```

主要用于生成超长命令行 (通过响应文件 response file 避免 ARG_MAX 限制):

```makefile
$(file > $@.rsp, $(OBJECTS))
$(CC) @$@.rsp -o $@
```

### 8.11 诊断函数

```makefile
$(info text)     # 打印到 stdout, 不终止
$(warning text)  # 打印到 stderr (含位置信息), 不终止
$(error text)    # 打印到 stderr, 立即终止

# 实用调试模式
$(info CC = $(CC))
$(info CFLAGS = $(CFLAGS))

# 条件报错
ifeq ($(CC),)
  $(error CC is not set)
endif
```

---

## 9. 条件判断

### 9.1 条件块语法

GNU Make 提供四种条件指令:

```makefile
ifeq (arg1,arg2)     # 相等时为真
ifneq (arg1,arg2)    # 不等时为真
ifdef variable       # 变量已定义且非空时为真
ifndef variable      # 变量未定义或为空时为真
```

完整语法:

```makefile
ifeq ($(CC),gcc)
  CFLAGS += -march=native
else ifeq ($(CC),clang)
  CFLAGS += -fsanitize=address
else
  $(warning Unknown compiler: $(CC))
endif
```

`ifeq` 的参数可以使用以下三种语法:

```makefile
ifeq (arg1,arg2)
ifeq "arg1" "arg2"
ifeq 'arg1' 'arg2'
```

### 9.2 条件块解析时机

**关键:** 条件块在 **Phase 1 (read-in)** 时解析, 不是在执行时判断。

```makefile
# 这里的 $(MODE) 在 Phase 1 就被求值
ifeq ($(MODE),debug)
  CFLAGS := -g
endif
```

这意味着:
1. 条件体中可以包含规则定义、变量赋值——它们在条件为真时被纳入 Makefile。
2. 条件不能依赖 recipe 执行结果 (recipe 在 Phase 2 才执行)。
3. `ifdef` 检查的是变量是否在 Phase 1 时已定义。

```makefile
# 错误认知: 认为条件在每次 make 时动态判断
# 实际: PLATFORM 在读取 Makefile 时就被求值
PLATFORM := $(shell uname -s)
ifeq ($(PLATFORM),Linux)
  LDFLAGS += -lpthread
endif
```

### 9.3 `ifeq` 的空白陷阱

```makefile
# 危险: 参数中有多余空格
ifeq ($(CC), gcc)    # 比较的是 $(CC) 与 " gcc" (有前导空格)!

# 正确:
ifeq ($(CC),gcc)
ifeq ($(strip $(CC)),gcc)   # 更健壮
```

### 9.4 `ifeq` vs `$(if ...)` 的区别

| 特性 | `ifeq / ifneq / ifdef / ifndef` | `$(if condition,then,else)` |
|------|---------------------------------|-----------------------------|
| 性质 | 指令 (directive), 影响 Makefile 结构 | 函数, 文本展开 |
| 适用位置 | Makefile 顶层结构 | 变量定义、prerequisites、recipe |
| 条件类型 | 字符串比较或变量定义检查 | 非空/空判断 |
| 可嵌套在变量值中 | 不可 | 可以 |

```makefile
# ifeq 用于 Makefile 结构控制
ifeq ($(BUILD),debug)
  CFLAGS := -g
endif

# $(if) 用于变量值的条件选择
OPT := $(if $(filter debug,$(BUILD)),-g,-O2)

# $(if) 可以在 prerequisite 列表中
%.o: %.c $(if $(USE_PCH),stdafx.h.gch,)
	$(CC) -c -o $@ $<
```

---

## 10. 文件发现与目录搜索

### 10.1 `wildcard` 函数回顾

```makefile
# 在变量展开阶段展开 glob
SOURCES := $(wildcard src/*.c src/**/*.c)
```

**注意:** Makefile 规则的 prerequisites 中直接使用的 `*` 通配符会在规则解析阶段展开。但变量赋值中的 `*` **不自动展开**, 需要 `$(wildcard ...)`:

```makefile
# 正确: prerequisites 位置的通配符自动展开
all: *.c
	...

# 错误: 变量赋值中 * 不展开
SOURCES := *.c            # SOURCES 的值就是字面量 "*.c"

# 正确:
SOURCES := $(wildcard *.c)
```

### 10.2 VPATH —— 全局目录搜索

`VPATH` 变量指定 Make 搜索 prerequisites 的额外目录 (冒号分隔):

```makefile
VPATH := src:include:lib

# Make 在找不到 main.c 时会依次搜索 src/, include/, lib/
main.o: main.c
	$(CC) -c -o $@ $<
```

### 10.3 `vpath` 指令 [GNU 扩展]

比 `VPATH` 更精细, 可以为不同模式指定不同搜索路径:

```makefile
vpath %.c src
vpath %.h include
vpath %.a lib

# 清除特定模式的搜索路径
vpath %.c

# 清除所有 vpath 设置
vpath
```

### 10.4 目录搜索机制与路径污染陷阱

VPATH 找到文件后, `$<` 等自动变量会包含**完整路径** (含 VPATH 前缀)。但 `$@` 仍是原始 target 名, 不含路径前缀。

**路径污染陷阱:**

```makefile
VPATH := src

# Make 找到 src/main.c
# $< = src/main.c  (正确)
# $@ = main.o      (不含路径, 正确)

%.o: %.c
	$(CC) -c -o $@ $<    # 正确: cc -c -o main.o src/main.c

# 但以下情况有问题:
# 若 target 本身不在搜索路径中的位置, 可能导致构建结果放错位置
```

**工程建议:** 对于需要分离源文件和构建产物目录的场景, 优先使用 `mkdir -p` + `$(@D)` + order-only prerequisites 的方案, 而非 VPATH。VPATH 适合源文件分布在多个目录但构建产物集中的场景。

---

## 11. 隐式规则系统

### 11.1 隐式规则数据库

GNU Make 内建了一套规则数据库, 定义了常见文件类型的构建方式。可用 `make -p` 查看完整列表。常用内建规则:

```makefile
# C 编译
%.o : %.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c

# C++ 编译
%.o : %.cc
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c
%.o : %.cpp
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c

# 从 .o 链接可执行文件
%: %.o
	$(CC) $(LDFLAGS) $^ $(LOADLIBES) $(LDLIBS)

# Yacc/Bison
%.c : %.y
	$(YACC) $(YFLAGS)

# Lex/Flex
%.c : %.l
	$(LEX) $(LFLAGS)
```

内建规则使用的变量 (可在 Makefile 或命令行中覆盖):

| 变量 | 默认值 | 用途 |
|------|--------|------|
| `CC` | `cc` | C 编译器 |
| `CXX` | `g++` | C++ 编译器 |
| `CFLAGS` | 空 | C 编译选项 |
| `CXXFLAGS` | 空 | C++ 编译选项 |
| `CPPFLAGS` | 空 | 预处理器选项 |
| `LDFLAGS` | 空 | 链接器选项 |
| `LDLIBS` | 空 | 链接库 |
| `AR` | `ar` | 归档工具 |
| `ARFLAGS` | `rv` | ar 选项 |

### 11.2 后缀规则 (Suffix Rules) —— 历史机制

后缀规则是 POSIX make 的隐式规则机制, 在 GNU Make 中已被模式规则取代, 但仍兼容:

```makefile
# 声明有效后缀
.SUFFIXES: .c .o .h

# 从 .c 构建 .o
.c.o:
	$(CC) $(CFLAGS) -c $<
```

**不推荐使用后缀规则。** 模式规则 (`%.o : %.c`) 更清晰、更强大。

### 11.3 规则链 (Rule Chain) 与中间文件 (Intermediate Files)

Make 支持通过多个隐式规则的链式应用来构建 target。例如, 从 `.y` 构建 `.o`:

```
parser.y -> (Yacc rule) -> parser.c -> (C compile rule) -> parser.o
```

Make 会自动发现并执行这条链。链中产生的中间文件 (如 `parser.c`) 在构建完成后**默认被删除**。

### 11.4 `.INTERMEDIATE`, `.SECONDARY`, `.PRECIOUS`

```makefile
# .INTERMEDIATE: 声明为中间文件 (构建后删除)
.INTERMEDIATE: parser.c

# .SECONDARY: 保留中间文件 (不删除), 且不触发重建
.SECONDARY: parser.c

# .PRECIOUS: 保留文件, 即使 make 被中断也不删除
.PRECIOUS: %.o %.a

# .DELETE_ON_ERROR: 若 recipe 失败, 删除 target 文件 (强烈推荐)
.DELETE_ON_ERROR:
```

### 11.5 `.DELETE_ON_ERROR` 的重要性

默认情况下, 若 recipe 执行失败, Make 保留已部分构建的 target 文件。下次运行时, Make 可能认为该文件是最新的并跳过重建, 导致构建产物损坏。

`.DELETE_ON_ERROR:` 修复此问题: 任何 target 的 recipe 失败时, 自动删除该 target 文件。

```makefile
# 建议在所有 Makefile 中加入此行
.DELETE_ON_ERROR:
```

### 11.6 禁用内建规则提升性能

内建规则会在每次需要构建 target 时被搜索。对大型项目, 这带来显著开销:

```bash
# -r: 禁用内建规则
# -R: 禁用内建变量 (如 CC = cc)
make -rR
```

在 Makefile 中:

```makefile
MAKEFLAGS += -rR   # 对所有递归 make 也生效

# 或仅禁用后缀规则 (保留 GNU 扩展模式规则)
.SUFFIXES:
```

---

## 12. 自动依赖生成

### 12.1 C/C++ 头文件依赖问题

考虑以下场景:

```makefile
main.o: main.c
	$(CC) -c -o $@ $<
```

若 `main.c` 包含 `#include "config.h"`, 而 `config.h` 发生了变化, Make 不知道 `main.o` 需要重建——因为规则中没有声明 `config.h` 为 prerequisite。

手动维护头文件依赖是不可行的。解决方案是让编译器自动生成依赖信息。

### 12.2 `-MMD -MP` 方案

GCC/Clang 提供了自动生成依赖文件的选项:

| 选项 | 作用 |
|------|------|
| `-M` | 只生成依赖信息, 不编译 |
| `-MM` | 生成依赖信息, 忽略系统头文件 |
| `-MMD` | 编译同时生成 `.d` 依赖文件 (写入磁盘) |
| `-MP` | 为每个头文件生成空规则 (防止头文件被删除时报错) |
| `-MF file` | 指定依赖文件路径 |

`-MMD` 生成的 `.d` 文件示例 (`main.d`):

```makefile
main.o: main.c config.h util.h
config.h:
util.h:
```

`-MP` 生成的空规则 (`config.h:`, `util.h:`) 确保当头文件被删除后, Make 不会因找不到此 prerequisite 而报错, 而是静默跳过。

### 12.3 完整工程示例

```makefile
# 项目结构:
# src/main.c  src/util.c  include/util.h
# Build 目录: build/

CC      := gcc
CFLAGS  := -Wall -O2
CPPFLAGS:= -Iinclude
DEPFLAGS = -MMD -MP -MF $(@:.o=.d)

SRC_DIR   := src
BUILD_DIR := build

SOURCES := $(wildcard $(SRC_DIR)/*.c)
OBJECTS := $(SOURCES:$(SRC_DIR)/%.c=$(BUILD_DIR)/%.o)
DEPS    := $(OBJECTS:.o=.d)

TARGET  := $(BUILD_DIR)/app

.PHONY: all clean

all: $(TARGET)

$(TARGET): $(OBJECTS)
	$(CC) $(LDFLAGS) -o $@ $^

$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c | $(BUILD_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(DEPFLAGS) -c -o $@ $<

$(BUILD_DIR):
	mkdir -p $@

# 包含自动生成的依赖文件
# 首次构建时 .d 文件不存在, -include 静默忽略
-include $(DEPS)

clean:
	rm -rf $(BUILD_DIR)
```

### 12.4 `include` 与 `-include`

```makefile
include file.mk        # 若文件不存在则报错
-include file.mk       # 若文件不存在则静默忽略
sinclude file.mk       # -include 的别名 (GNU 扩展)
```

`include` 触发 Make 的 self-remaking 机制: 若被 include 的文件不存在但有对应规则, Make 会先构建它再重新读取 Makefile。这正是自动依赖机制能工作的原理:

```
首次构建:
1. -include $(DEPS) -> .d 文件不存在 -> 静默忽略
2. 编译时 -MMD 生成 .d 文件
3. 下次 make 时 -include $(DEPS) 成功 -> 头文件依赖生效
```

---

## 13. 并行构建

### 13.1 `-j` 选项

```bash
make -j4        # 最多 4 个并行任务
make -j         # 无限制并行 (不推荐)
make -j$(nproc) # 使用所有 CPU 核心
```

Make 基于 DAG 中的独立 targets 并行执行 recipes。没有依赖关系的 targets 可以并行构建。

### 13.2 Jobserver 机制

当使用递归 Make 时, `-j4` 的并行数应在整个构建树中共享, 而非每个 Make 实例独立使用 4 个 job。Make 通过 **jobserver** 机制实现:

- 父 Make 创建一个 pipe, 写入 N 个 token。
- 每个 job 启动前消耗一个 token, 完成后归还。
- 子 Make 通过继承的 pipe 参与 token 管理。
- `$(MAKE)` 和带 `+` 前缀的命令自动参与 jobserver 协议。

**这就是为什么子 Make 必须用 `$(MAKE)` 而非 `make`**:

```makefile
# 错误: 直接调用 make 不参与 jobserver
recurse:
	make -C subdir    # 子进程不知道 jobserver, 可能超出 -j 限制

# 正确:
recurse:
	$(MAKE) -C subdir
```

### 13.3 并行安全与竞态条件

**竞态条件场景:**

```makefile
# 危险: 两个 target 同时写入同一文件
GENERATED := gen/all.h

foo.o bar.o: $(GENERATED)

$(GENERATED):
	cat *.h > $@    # 若 foo.o 和 bar.o 并行构建, 此规则可能被执行两次!
```

**修复: 确保共享 prerequisite 只构建一次**

```makefile
# 正确: foo.o 和 bar.o 对 $(GENERATED) 的依赖是单一链
$(GENERATED):
	cat *.h > $@

foo.o: foo.c $(GENERATED)
	...
bar.o: bar.c $(GENERATED)
	...
```

Make 会确保 `$(GENERATED)` 只构建一次。

**其他竞态场景:**
- 多个 target 写入同一输出目录且目录创建有竞态 (用 `| dir` order-only 解决)。
- 使用临时文件名不唯一。

### 13.4 `.NOTPARALLEL`

```makefile
# 整个 Makefile 串行执行
.NOTPARALLEL:

# 仅特定 target 的 prerequisites 串行构建 (GNU Make 4.4+)
.NOTPARALLEL: critical_target
```

### 13.5 正确编写可并行 Makefile 的原则

1. **完整声明依赖:** 所有隐式依赖必须显式声明。并行时被隐藏的依赖缺失问题会暴露。
2. **避免共享可写状态:** 多个 target 不要写入同一文件。
3. **使用 order-only prerequisites 保护目录创建。**
4. **`$(MAKE)` 替代 `make` 确保 jobserver 传播。**
5. **`.DELETE_ON_ERROR:` 确保失败后清理。**

---

## 14. 递归 Make

### 14.1 递归 Make 问题概述

递归 Make (Recursive Make) 是指 Makefile 中调用子 Make 进程处理子目录:

```makefile
# 经典递归结构
SUBDIRS := lib src test

.PHONY: all $(SUBDIRS)
all: $(SUBDIRS)

$(SUBDIRS):
	$(MAKE) -C $@
```

### 14.2 "Recursive Make Considered Harmful" 的核心思想

Peter Miller 在 1997 年的论文《Recursive Make Considered Harmful》中指出递归 Make 的核心缺陷:

**跨目录依赖信息丢失:** 每个子 Make 实例只看到自己目录的 Makefile, 无法建立跨目录的完整依赖图。

```
lib/Makefile      -> 构建 lib/libutil.a
src/Makefile      -> 构建 src/main.o, 链接 lib/libutil.a
```

若 `lib/util.c` 被修改:
- 父 Make 先执行 `make -C lib` (更新 `libutil.a`)。
- 再执行 `make -C src`。
- `src/Makefile` 看到 `libutil.a` 更新, 重新链接。

表面上工作, 实则有问题:
- 若 `lib` 和 `src` 的 `all` target 之间没有显式依赖 (在父 Makefile 层面), **并行 `-j` 时两者可能同时执行**。
- `src/main` 可能在 `libutil.a` 还没完成构建时就开始链接旧版本。

### 14.3 `$(MAKE)` 的正确用法

```makefile
SUBDIRS := lib src test

.PHONY: all clean $(SUBDIRS)

all: $(SUBDIRS)

# 显式声明子目录间的依赖 (关键!)
src: lib
test: src

$(SUBDIRS):
	$(MAKE) -C $@ $(MAKECMDGOALS)

clean:
	$(MAKE) -C lib clean
	$(MAKE) -C src clean
	$(MAKE) -C test clean
# 或简写:
# $(MAKE) -C $@ clean    # 配合 $(SUBDIRS) target 使用
```

### 14.4 变量传播

```makefile
# 方法 1: export 导出到环境
export CC CFLAGS LDFLAGS

# 方法 2: 命令行传递 (优先级更高)
$(SUBDIRS):
	$(MAKE) -C $@ CC=$(CC) CFLAGS='$(CFLAGS)'

# 方法 3: .EXPORT_ALL_VARIABLES
.EXPORT_ALL_VARIABLES:
```

### 14.5 何时递归 Make 合理

递归 Make 并非一无是处, 以下场景合理:

1. **真正独立的子项目:** 子目录是独立的库/工具, 有自己的安装和发布流程。
2. **不同构建配置:** 子目录需要不同的编译标志 (如 32-bit vs 64-bit)。
3. **外部依赖:** 子目录是第三方代码, 有自己的构建系统。

### 14.6 非递归 Make 架构建议

非递归 Make (Non-recursive Make) 的核心思想: **一个 Make 实例管理整个项目的完整 DAG**。

```makefile
# 顶层 Makefile 包含所有子模块的规则
# 约定: 每个子目录有 module.mk 而非独立 Makefile

include lib/module.mk
include src/module.mk
include test/module.mk
```

`lib/module.mk`:

```makefile
LIB_SRCS := $(wildcard lib/*.c)
LIB_OBJS := $(LIB_SRCS:.c=.o)
LIB_TARGET := lib/libutil.a

$(LIB_TARGET): $(LIB_OBJS)
	$(AR) rcs $@ $^

# 清理规则
CLEAN_TARGETS += $(LIB_TARGET) $(LIB_OBJS)
```

优点: 完整 DAG, 正确的增量构建, 并行安全, 无跨目录依赖问题。
缺点: 变量命名需要加模块前缀避免冲突, 初始结构设计要求更高。

---

## 15. 调试与诊断

### 15.1 核心调试选项

| 选项 | 作用 |
|------|------|
| `make -n` | Dry run: 打印将要执行的命令, 不实际执行 |
| `make -d` | 打印详细的调试信息 (依赖检查过程) |
| `make --trace` | 打印每条规则被执行的原因 (GNU Make 4.0+) |
| `make -p` | 打印完整的内部数据库 (所有变量、规则) |
| `make -rR` | 禁用内建规则和变量 (诊断隐式规则干扰) |
| `make --warn-undefined-variables` | 使用未定义变量时发出警告 |
| `make -s` | 静默模式, 不打印 recipe |
| `make -k` | 出错继续构建其他 targets |

### 15.2 调试变量展开

```makefile
# 在任意位置插入 $(info) 打印变量值
$(info === DEBUG ===)
$(info CC       = $(CC))
$(info CFLAGS   = $(CFLAGS))
$(info SOURCES  = $(SOURCES))
$(info OBJECTS  = $(OBJECTS))
$(info ===========)

# 在 recipe 中打印
%.o: %.c
	@echo "Compiling: $< -> $@"
	$(CC) $(CFLAGS) -c -o $@ $<
```

### 15.3 调试隐式规则

```bash
# 查看 Make 如何找到 foo.o 的构建规则
make -d foo.o 2>&1 | grep -i "trying\|found\|implicit"

# 查看完整内建规则数据库
make -p -f /dev/null 2>/dev/null | head -100
```

### 15.4 调试依赖图

```bash
# --trace 输出每个 target 的重建原因
make --trace 2>&1 | head -50

# 典型输出:
# Makefile:15: target 'main.o' does not exist
# Makefile:15: update target 'main.o' due to: main.c
```

### 15.5 `--warn-undefined-variables` 的使用

```bash
make --warn-undefined-variables

# 输出示例:
# Makefile:8: warning: undefined variable 'INCLUDE_DIR'
```

**建议:** 在 CI 构建中启用此选项, 捕获变量名拼写错误。

### 15.6 诊断流程

```
构建失败
    │
    ├─ 是语法错误?
    │   └─ make -n  -> 检查命令是否正确展开
    │
    ├─ 是依赖错误?
    │   └─ make --trace  -> 查看重建原因
    │   └─ make -d  -> 查看详细依赖检查
    │
    ├─ 是变量值错误?
    │   └─ 添加 $(info VAR = $(VAR))
    │   └─ make -p | grep "^VAR"
    │
    ├─ 是隐式规则干扰?
    │   └─ make -rR target  -> 禁用内建规则后测试
    │   └─ make -p | grep -A5 "^target"
    │
    └─ 是并行竞态?
        └─ make -j1  -> 串行构建排除竞态
```

---

## 16. 特殊目标

特殊目标 (special targets) 是以 `.` 开头的预定义目标, 控制 Make 的行为而非构建文件。

### 16.1 完整特殊目标说明

#### `.PHONY`

```makefile
.PHONY: all clean install test distclean
```

声明 phony targets, 使其绕过时间戳检查, 每次都执行。详见第 4.9 节。

#### `.SUFFIXES`

```makefile
.SUFFIXES:            # 清空所有后缀规则 (禁用内建后缀规则)
.SUFFIXES: .c .o .h   # 设置有效后缀列表
```

用于管理后缀规则 (历史机制)。现代 Makefile 建议清空后缀, 全用模式规则。

#### `.DEFAULT`

```makefile
.DEFAULT:
	@echo "Unknown target: $@"
	@exit 1
```

当请求的 target 没有规则时执行的默认 recipe。

#### `.PRECIOUS`

```makefile
.PRECIOUS: %.o %.d
```

声明的文件在以下情况下不被删除:
- Make 被中断 (Ctrl+C)。
- 作为链中间文件时不自动删除。

#### `.INTERMEDIATE`

```makefile
.INTERMEDIATE: generated_parser.c
```

明确声明中间文件, 构建完成后自动删除。

#### `.SECONDARY`

```makefile
.SECONDARY:          # 所有中间文件都保留
.SECONDARY: %.o      # 指定文件保留
```

保留中间文件 (不删除), 且不自动触发重建 (与 `.PRECIOUS` 的区别)。

#### `.SECONDEXPANSION` [GNU 扩展]

```makefile
.SECONDEXPANSION:

# prerequisites 中的变量会被二次展开
foo: $$(EXTRA_DEPS_$$@)
```

详见第 19.1 节。

#### `.DELETE_ON_ERROR`

```makefile
.DELETE_ON_ERROR:
```

任何 recipe 失败时删除对应 target 文件。**强烈推荐在所有 Makefile 中包含此行。**

#### `.ONESHELL` [GNU 扩展]

```makefile
.ONESHELL:
```

使同一 target 的所有 recipe 行在同一 shell 进程中执行。详见第 5.2 节。

#### `.POSIX`

```makefile
.POSIX:
```

启用 POSIX 兼容模式。Make 会更严格地遵循 POSIX 语义, 某些 GNU 扩展行为被禁用。

#### `.SILENT`

```makefile
.SILENT:          # 全局禁止 recipe 回显 (等价于 make -s)
.SILENT: target   # 仅对指定 target 禁止回显
```

#### `.EXPORT_ALL_VARIABLES`

```makefile
.EXPORT_ALL_VARIABLES:
```

自动将所有 Make 变量导出为环境变量 (供子 Make 和 recipe 中的命令使用)。谨慎使用, 避免污染子进程环境。

#### `.NOTPARALLEL`

```makefile
.NOTPARALLEL:          # 整个 Makefile 串行
.NOTPARALLEL: target   # 特定 target 的 prerequisites 串行 (GNU 4.4+)
```

---

## 17. 工程实践与规范

### 17.1 标准目标约定

遵循 GNU 编码标准 (GNU Coding Standards) 定义的标准目标名称:

| 目标 | 功能 |
|------|------|
| `all` | 构建所有默认产物 (应为第一个目标) |
| `clean` | 删除构建过程产生的文件 (不删除 `configure` 生成的文件) |
| `distclean` | 删除所有不在发布包中的文件 (含 configure 产物) |
| `install` | 安装到 `$(DESTDIR)$(prefix)` |
| `uninstall` | 反安装 |
| `check` / `test` | 运行测试套件 |
| `dist` | 创建发布包 (tarball) |
| `TAGS` | 生成 tags 文件 |

### 17.2 `DESTDIR` 与 `PREFIX` 规范

```makefile
# 安装路径变量 (遵循 GNU Coding Standards)
PREFIX      ?= /usr/local
EXEC_PREFIX ?= $(PREFIX)

bindir      := $(EXEC_PREFIX)/bin
sbindir     := $(EXEC_PREFIX)/sbin
libdir      := $(EXEC_PREFIX)/lib
includedir  := $(PREFIX)/include
datarootdir := $(PREFIX)/share
datadir     := $(datarootdir)
mandir      := $(datarootdir)/man
docdir      := $(datarootdir)/doc/$(PACKAGE)

install: all
	install -D -m 755 $(TARGET) $(DESTDIR)$(bindir)/$(TARGET_NAME)
	install -D -m 644 man/app.1 $(DESTDIR)$(mandir)/man1/app.1
```

**`DESTDIR` 的作用:** 支持"staged install"——将所有文件安装到一个临时根目录, 便于打包 (RPM/DEB):

```bash
make install DESTDIR=/tmp/staging
# 文件被安装到 /tmp/staging/usr/local/bin/app
# 而非 /usr/local/bin/app
```

### 17.3 可维护 Makefile 结构

推荐的 Makefile 文件组织:

```makefile
# =============================================================================
# config.mk (或 Makefile 顶部): 用户可配置变量
# =============================================================================
CC       ?= gcc
CXX      ?= g++
PREFIX   ?= /usr/local
BUILD    ?= release

# =============================================================================
# 根据配置设置内部变量
# =============================================================================
ifeq ($(BUILD),debug)
  CFLAGS  := -g -O0 -DDEBUG
else
  CFLAGS  := -O2 -DNDEBUG
endif

CFLAGS  += -Wall -Wextra -std=c11
CPPFLAGS:= -Iinclude

# =============================================================================
# 文件发现
# =============================================================================
SOURCES := $(wildcard src/*.c)
OBJECTS := $(SOURCES:src/%.c=build/%.o)
DEPS    := $(OBJECTS:.o=.d)

# =============================================================================
# 规则
# =============================================================================
.PHONY: all clean install test
.DELETE_ON_ERROR:

all: build/app

# ... 规则定义 ...

# =============================================================================
# 自动依赖
# =============================================================================
-include $(DEPS)
```

### 17.4 模块化 include 拆分

```makefile
# 顶层 Makefile
include build/config.mk
include build/rules.mk
include lib/module.mk
include src/module.mk
include test/module.mk
```

```makefile
# build/config.mk: 只包含变量定义
CC      := gcc
CFLAGS  := -Wall -O2
```

```makefile
# build/rules.mk: 通用规则
build/%.o: src/%.c | build/
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -c -o $@ $<

build/:
	mkdir -p $@
```

---

## 18. 常见陷阱

### 18.1 TAB vs 空格

```makefile
target:
    recipe     # 错误: 4 个空格
	recipe     # 正确: TAB
```

诊断: `cat -A Makefile | grep "^I"` (TAB 显示为 `^I`)。

### 18.2 每行 Shell 独立 (重复强调)

```makefile
# 错误
deploy:
	export TOKEN=secret
	curl -H "Auth: $TOKEN" api.example.com   # TOKEN 未定义!

# 正确
deploy:
	export TOKEN=secret; \
	curl -H "Auth: $$TOKEN" api.example.com
```

### 18.3 Phony 与文件名冲突

```makefile
# 危险: 若当前目录有名为 test 的文件或目录
test:
	./run_tests.sh   # 若 test 文件存在且比 recipe 旧, 永远不执行!

# 正确
.PHONY: test
test:
	./run_tests.sh
```

### 18.4 Wildcard 空匹配

```makefile
# 若 src/ 为空, $(wildcard src/*.c) 返回空字符串
SOURCES := $(wildcard src/*.c)
OBJECTS := $(SOURCES:.c=.o)     # 也为空, 正确

# 但直接在规则中使用 * 时行为不同:
# 若无匹配文件, *.c 在某些情况下保留字面量
```

### 18.5 `=` 惰性展开陷阱

```makefile
# 陷阱: 无限递归
A = $(B)
B = $(A)   # make 会检测到并报错

# 微妙陷阱: 每次使用都重新求值
FILES = $(shell find . -name "*.c")   # 每次引用都执行 find!

# 正确:
FILES := $(shell find . -name "*.c")  # 只求值一次
```

### 18.6 `$` 转义

```makefile
# 在 recipe 中: $$ 传递单个 $ 给 shell
print_pid:
	echo $$$$   # shell 收到 $$, 展开为当前 PID

# 在变量值中: $$ 表示字面量 $
DOLLAR := $$   # 值为 "$"
```

### 18.7 自动变量上下文错误

```makefile
# 错误: $@ 在 prerequisites 中无效
%.o: $(basename $@).c    # $@ 在此处为空!
	$(CC) -c $<

# 正确:
%.o: %.c
	$(CC) -c -o $@ $<
```

### 18.8 隐式规则误命中

```makefile
# 危险: Make 可能用内建规则构建名为 test 的 target
test: test.c
	# 没有 recipe -> Make 搜索隐式规则
	# 内建规则: % : %.c -> cc test.c -o test
	# 结果可能与预期不同

# 正确: 提供明确 recipe 或使用 .PHONY
```

### 18.9 并行竞态

```makefile
# 危险: output.log 可能被两个 recipe 并发写入
foo.o bar.o: common.h
	$(CC) -c $< -o $@ >> output.log   # 竞态!

# 修复: 避免并发写入共享资源
```

### 18.10 `include` 与 self-remaking 死循环

```makefile
# 危险: config.mk 的构建规则本身又 include 了 config.mk
include config.mk

config.mk: template.mk
	include config.mk  # 不要在 recipe 中 include!
	./gen.sh > config.mk
```

Make 的 self-remaking 机制若不谨慎可能导致无限循环。确保被 include 文件的构建规则不依赖该文件本身。

### 18.11 递归 Make 状态丢失

```makefile
# 陷阱: 父 Make 中的 target-specific 变量不传递给子 Make
debug: CFLAGS := -g
debug:
	$(MAKE) -C subdir   # subdir 的 Makefile 不知道 CFLAGS=-g!

# 修复: 显式传递
debug:
	$(MAKE) -C subdir CFLAGS='-g'
```

---

## 19. GNU Make 高级能力

### 19.1 二次展开 (Secondary Expansion) [GNU 扩展]

正常情况下, prerequisites 在 Phase 1 (read-in) 时展开。`.SECONDEXPANSION:` 使 prerequisites 在 Phase 2 (remake) 时**再次展开**, 此时自动变量 `$@` 等已有值:

```makefile
.SECONDEXPANSION:

# 第一次展开: $$(EXTRA_$$@) 变为 $(EXTRA_$@)  (保留 $@)
# 第二次展开: 在 target 确定后, $(EXTRA_main) 被展开
EXTRA_main := debug.o
EXTRA_util := trace.o

main util: $$(EXTRA_$$@)
	$(CC) -o $@ $^
```

**应用场景:** 根据 target 名动态计算 prerequisites, 实现更灵活的依赖声明。

### 19.2 `eval` 元编程

`$(eval ...)` 与 `$(call ...)` 组合是 GNU Make 的元编程核心:

```makefile
# 通用模块构建模板
define MODULE_template
# 注意 $$ 的双重展开
$(1)_SRCS    := $$(wildcard $(1)/*.c)
$(1)_OBJS    := $$($(1)_SRCS:.c=.o)
$(1)_TARGET  := $(1)/lib$(1).a

$$($(1)_TARGET): $$($(1)_OBJS)
	$$(AR) rcs $$@ $$^

$$($(1)_OBJS): $$($(1)_SRCS)
	$$(CC) $$(CFLAGS) -c -o $$@ $$<

.PHONY: $(1)-clean
$(1)-clean:
	rm -f $$($(1)_OBJS) $$($(1)_TARGET)

ALL_TARGETS += $$($(1)_TARGET)
ALL_CLEAN   += $(1)-clean
endef

MODULES := core net io

$(foreach mod,$(MODULES),$(eval $(call MODULE_template,$(mod))))

.PHONY: all clean
all: $(ALL_TARGETS)
clean: $(ALL_CLEAN)
```

### 19.3 Self-Remaking Makefiles (自重载 Makefile)

Make 有内建机制: 若 Makefile 本身 (或其 include 的文件) 有构建规则, 且规则显示 Makefile 已过时, Make 会**重新构建 Makefile 并重新启动自身**:

```makefile
# config.mk 由 configure.sh 生成
# 若 configure.sh 比 config.mk 新, Make 自动重新生成 config.mk 并重启
config.mk: configure.sh
	./configure.sh > config.mk

include config.mk
```

执行流程:

```
make 启动
  -> 读取 Makefile
  -> 处理 include config.mk
     -> 若 config.mk 不存在或过时:
        -> 执行 ./configure.sh > config.mk
        -> 重新启动 make (从头读取 Makefile)
  -> 继续正常构建
```

### 19.4 Guile 扩展 (点到为止)

GNU Make 4.0+ 支持嵌入 GNU Guile Scheme 脚本:

```makefile
$(guile (+ 1 2))   # -> 3
$(guile (string-append "hello" " " "world"))   # -> hello world
```

Guile 提供完整的 Scheme 运行时, 可以执行复杂计算、文件 I/O、系统调用。实际工程中使用较少, 主要用于需要复杂计算逻辑的构建系统。需要 Make 编译时启用 Guile 支持 (`--with-guile`)。

### 19.5 Loadable Objects (点到为止)

GNU Make 4.0+ 支持通过 `load` 指令加载动态链接库扩展:

```makefile
load ./my_extension.so
```

允许用 C 编写 Make 函数和规则扩展。用于极特殊的构建需求。

---

## 20. GNU Make 与现代构建系统

### 20.1 横向对比

| 维度 | GNU Make | CMake | Ninja | Meson |
|------|---------|-------|-------|-------|
| 性质 | 构建执行器 | 元构建系统 | 构建执行器 | 元构建系统 |
| 输入 | Makefile (手写) | CMakeLists.txt | build.ninja (生成) | meson.build |
| 增量构建 | 时间戳 | 依赖 Make/Ninja | 时间戳+内容 | 依赖 Ninja |
| 并行构建 | `-j` | 依赖后端 | 内建, 高效 | 依赖 Ninja |
| 跨平台 | Linux 为主 | 强 | 有限 | 强 |
| 学习曲线 | 中等 | 较高 | 低 (不需手写) | 低-中 |
| 可读性 | 中 (手写时好) | 低-中 | 低 (机器生成) | 高 |
| 依赖追踪 | 手动+自动生成 | 自动 | 依赖生成器 | 自动 |
| IDE 集成 | 弱 | 强 | 通过 CMake | 强 |

### 20.2 Make 的优势

1. **无依赖:** 几乎所有 Unix/Linux 系统预装, 无需安装额外工具。
2. **通用任务编排:** 不限于代码编译, 适合任何"文件依赖+命令"的自动化任务。
3. **透明性:** Makefile 可读, 构建过程可审计。
4. **稳定性:** 40+ 年的生产验证, 行为有充分文档。
5. **嵌入式/基础设施:** Linux 内核、GNU 工具链等核心项目仍使用 Make。

### 20.3 Make 的边界

1. **跨平台:** Windows 支持差 (需 MinGW/WSL)。
2. **依赖追踪:** 需手动或通过 `-MMD` 机制建立, 不如 CMake 自动。
3. **复杂项目管理:** 大型多平台项目的条件编译、feature flags 等管理能力弱于 CMake/Meson。
4. **IDE 集成:** 原生支持弱, 多数 IDE 更好地支持 CMake。

### 20.4 现代项目中 Make 的合理定位

```
场景 1: 纯 Linux C/C++ 中小型项目
  -> 直接使用 Make, 配合 -MMD 自动依赖, 完全足够

场景 2: 跨平台 C/C++ 项目
  -> CMake 生成 Makefile (或 Ninja)
  -> 了解 Make 有助于调试 CMake 生成的 Makefile

场景 3: 工具链/DevOps 任务编排 (格式检查/测试/部署)
  -> Make 是轻量高效的选择 (相比 shell 脚本有增量构建能力)

场景 4: 嵌入式/内核开发
  -> Make 几乎是唯一选择

场景 5: 大型现代 C++ 项目, 需要强 IDE 支持
  -> CMake + Ninja (Make 作为备选后端)
```

---

## 21. 完整实战案例

### 案例 1: 小型 C 项目 Makefile

#### 目录结构

```
myapp/
├── Makefile
├── include/
│   └── util.h
└── src/
    ├── main.c
    └── util.c
```

#### 源代码

`include/util.h`:

```c
#ifndef UTIL_H
#define UTIL_H

int add(int a, int b);
void greet(const char *name);

#endif
```

`src/util.c`:

```c
#include <stdio.h>
#include "util.h"

int add(int a, int b) { return a + b; }

void greet(const char *name) {
    printf("Hello, %s!\n", name);
}
```

`src/main.c`:

```c
#include <stdio.h>
#include "util.h"

int main(void) {
    greet("World");
    printf("1 + 2 = %d\n", add(1, 2));
    return 0;
}
```

#### Makefile

```makefile
# =============================================================================
# 小型 C 项目 Makefile
# 特性: 自动依赖生成, 分离构建目录, 标准目标
# =============================================================================

# --- 工具链配置 ---
CC       := gcc
CFLAGS   := -Wall -Wextra -std=c11 -O2
CPPFLAGS := -Iinclude
LDFLAGS  :=
LDLIBS   :=

# --- 目录配置 ---
SRC_DIR   := src
BUILD_DIR := build
TARGET    := $(BUILD_DIR)/myapp

# --- 文件发现 ---
SOURCES := $(wildcard $(SRC_DIR)/*.c)
OBJECTS := $(SOURCES:$(SRC_DIR)/%.c=$(BUILD_DIR)/%.o)
DEPS    := $(OBJECTS:.o=.d)

# --- 调试构建支持 ---
ifeq ($(BUILD),debug)
  CFLAGS  := -g -O0 -Wall -Wextra -std=c11 -DDEBUG
endif

# --- GNU Make 安全设置 ---
.DELETE_ON_ERROR:
MAKEFLAGS += --warn-undefined-variables
SHELL     := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

# =============================================================================
# 规则
# =============================================================================

.PHONY: all clean install help

## all: 构建可执行文件
all: $(TARGET)

## 链接
$(TARGET): $(OBJECTS) | $(BUILD_DIR)
	$(CC) $(LDFLAGS) -o $@ $^ $(LDLIBS)
	@echo "Built: $@"

## 编译 (含自动依赖生成)
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c | $(BUILD_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -MF $(@:.o=.d) -c -o $@ $<

## 创建构建目录
$(BUILD_DIR):
	mkdir -p $@

## clean: 删除构建产物
clean:
	rm -rf $(BUILD_DIR)

## install: 安装到 PREFIX
PREFIX    ?= /usr/local
DESTDIR   ?=

install: all
	install -D -m 755 $(TARGET) $(DESTDIR)$(PREFIX)/bin/myapp

## help: 显示此帮助
help:
	@grep -E '^## ' Makefile | sed 's/## //'

# --- 自动依赖 ---
-include $(DEPS)
```

#### 运行说明

```bash
make                    # 普通构建
make BUILD=debug        # 调试构建
make clean              # 清理
make install            # 安装到 /usr/local/bin
make install PREFIX=~/.local  # 安装到用户目录
make DESTDIR=/tmp/pkg install # 打包安装
```

---

### 案例 2: 中型多目录 C/C++ 项目 (自动依赖)

#### 目录结构

```
project/
├── Makefile
├── build/          (构建目录, 自动创建)
├── include/
│   ├── core/
│   │   └── engine.h
│   └── net/
│       └── socket.h
├── src/
│   ├── core/
│   │   └── engine.c
│   ├── net/
│   │   └── socket.c
│   └── main.c
└── test/
    ├── test_engine.c
    └── test_socket.c
```

#### Makefile

```makefile
# =============================================================================
# 中型多目录 C 项目 Makefile
# 特性: 多模块, 单 Make 实例 (非递归), 自动依赖, 测试支持
# =============================================================================

# --- 工具链 ---
CC        := gcc
AR        := ar
CFLAGS    := -Wall -Wextra -std=c11 -O2
CPPFLAGS  := -Iinclude
LDFLAGS   :=
LDLIBS    :=
ARFLAGS   := rcs

# --- 路径 ---
SRC_DIR   := src
TEST_DIR  := test
BUILD_DIR := build
BIN_DIR   := $(BUILD_DIR)/bin
OBJ_DIR   := $(BUILD_DIR)/obj

# --- 主程序 ---
MAIN_SRC    := $(SRC_DIR)/main.c
LIB_SRCS    := $(shell find $(SRC_DIR) -name '*.c' ! -name 'main.c')
LIB_OBJS    := $(LIB_SRCS:$(SRC_DIR)/%.c=$(OBJ_DIR)/%.o)
MAIN_OBJ    := $(MAIN_SRC:$(SRC_DIR)/%.c=$(OBJ_DIR)/%.o)
LIB_TARGET  := $(BUILD_DIR)/libproject.a
APP_TARGET  := $(BIN_DIR)/app

# --- 测试程序 ---
TEST_SRCS   := $(wildcard $(TEST_DIR)/*.c)
TEST_BINS   := $(TEST_SRCS:$(TEST_DIR)/%.c=$(BIN_DIR)/%)

# --- 依赖文件 ---
ALL_OBJS  := $(LIB_OBJS) $(MAIN_OBJ) \
             $(TEST_SRCS:$(TEST_DIR)/%.c=$(OBJ_DIR)/test_%.o)
DEPS      := $(ALL_OBJS:.o=.d)

# --- Make 安全设置 ---
.DELETE_ON_ERROR:
MAKEFLAGS += --warn-undefined-variables --no-print-directory
SHELL     := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

# =============================================================================
# 主规则
# =============================================================================

.PHONY: all lib app test clean distclean help

all: app

## app: 构建主程序
app: $(APP_TARGET)

## lib: 构建静态库
lib: $(LIB_TARGET)

## test: 构建并运行测试
test: $(TEST_BINS)
	@echo "=== Running tests ==="
	@failed=0; \
	for t in $^; do \
		printf "  %-40s" "$$t"; \
		if $$t > /dev/null 2>&1; then \
			echo "PASS"; \
		else \
			echo "FAIL"; \
			failed=$$((failed+1)); \
		fi; \
	done; \
	echo "=== $$failed test(s) failed ===";\
	exit $$failed

# --- 链接主程序 ---
$(APP_TARGET): $(MAIN_OBJ) $(LIB_TARGET) | $(BIN_DIR)
	$(CC) $(LDFLAGS) -o $@ $^ $(LDLIBS)

# --- 构建静态库 ---
$(LIB_TARGET): $(LIB_OBJS) | $(BUILD_DIR)
	$(AR) $(ARFLAGS) $@ $^

# --- 链接测试程序 ---
$(BIN_DIR)/%: $(OBJ_DIR)/test_%.o $(LIB_TARGET) | $(BIN_DIR)
	$(CC) $(LDFLAGS) -o $@ $^ $(LDLIBS)

# --- 编译库源文件 ---
$(OBJ_DIR)/%.o: $(SRC_DIR)/%.c | $(OBJ_DIR)
	@mkdir -p $(@D)
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -MF $(@:.o=.d) -c -o $@ $<

# --- 编译测试源文件 ---
$(OBJ_DIR)/test_%.o: $(TEST_DIR)/%.c | $(OBJ_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -MF $(@:.o=.d) -c -o $@ $<

# --- 创建构建目录 ---
$(BUILD_DIR) $(BIN_DIR) $(OBJ_DIR):
	mkdir -p $@

# --- 清理 ---
clean:
	rm -rf $(BUILD_DIR)

distclean: clean
	find . -name "*.d" -delete
	find . -name "*.o" -delete

# --- 帮助 ---
help:
	@echo "Targets: all app lib test clean distclean"

# --- 自动依赖 ---
-include $(DEPS)
```

---

### 案例 3: 通用任务编排 Makefile (lint/test/docker)

此 Makefile 展示 Make 作为通用任务编排器的能力, 不限于代码编译。

```makefile
# =============================================================================
# 通用任务编排 Makefile
# 适用于: Python/Go 项目, CI 脚本, DevOps 工具链
# =============================================================================

# --- 项目配置 ---
PROJECT     := myservice
VERSION     := $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
IMAGE       := $(PROJECT):$(VERSION)
IMAGE_LATEST:= $(PROJECT):latest

# --- 工具检测 ---
PYTHON      := $(shell command -v python3 2>/dev/null || echo python)
DOCKER      := $(shell command -v docker 2>/dev/null)
GO          := $(shell command -v go 2>/dev/null)

# --- 目录 ---
SRC_DIR     := src
TEST_DIR    := tests
DIST_DIR    := dist
VENV_DIR    := .venv

# --- Python 虚拟环境 ---
VENV_PYTHON := $(VENV_DIR)/bin/python
VENV_PIP    := $(VENV_DIR)/bin/pip

# --- Make 安全设置 ---
SHELL       := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DELETE_ON_ERROR:
.PHONY: all help setup lint fmt test coverage build docker push clean ci

# =============================================================================
# 默认目标
# =============================================================================

all: lint test build

## help: 显示帮助信息
help:
	@echo "$(PROJECT) v$(VERSION)"
	@echo ""
	@echo "Available targets:"
	@grep -E '^## ' $(MAKEFILE_LIST) | \
		sed 's/## /  /' | column -t -s ':'

# =============================================================================
# 环境配置
# =============================================================================

## setup: 初始化开发环境
setup: $(VENV_DIR)/bin/activate

$(VENV_DIR)/bin/activate: requirements.txt requirements-dev.txt
	$(PYTHON) -m venv $(VENV_DIR)
	$(VENV_PIP) install --upgrade pip
	$(VENV_PIP) install -r requirements.txt
	$(VENV_PIP) install -r requirements-dev.txt
	@touch $@

# =============================================================================
# 代码质量
# =============================================================================

## lint: 运行所有 linter
lint: lint-python lint-shell

.PHONY: lint-python lint-shell

lint-python: $(VENV_DIR)/bin/activate
	$(VENV_DIR)/bin/ruff check $(SRC_DIR) $(TEST_DIR)
	$(VENV_DIR)/bin/mypy $(SRC_DIR)

lint-shell:
	@if command -v shellcheck &>/dev/null; then \
		find . -name "*.sh" -not -path "./.git/*" | \
		xargs shellcheck --severity=warning; \
	else \
		echo "Warning: shellcheck not found, skipping shell lint"; \
	fi

## fmt: 格式化代码
fmt: $(VENV_DIR)/bin/activate
	$(VENV_DIR)/bin/ruff format $(SRC_DIR) $(TEST_DIR)

# =============================================================================
# 测试
# =============================================================================

## test: 运行单元测试
test: $(VENV_DIR)/bin/activate
	$(VENV_DIR)/bin/pytest $(TEST_DIR) -v --tb=short

## coverage: 生成覆盖率报告
coverage: $(VENV_DIR)/bin/activate
	$(VENV_DIR)/bin/pytest $(TEST_DIR) \
		--cov=$(SRC_DIR) \
		--cov-report=term-missing \
		--cov-report=html:$(DIST_DIR)/coverage
	@echo "Coverage report: $(DIST_DIR)/coverage/index.html"

# =============================================================================
# 构建
# =============================================================================

## build: 构建发布产物
build: $(DIST_DIR)/$(PROJECT)-$(VERSION).tar.gz

$(DIST_DIR)/$(PROJECT)-$(VERSION).tar.gz: \
		$(shell find $(SRC_DIR) -type f) \
		requirements.txt | $(DIST_DIR)
	$(VENV_PYTHON) setup.py sdist --dist-dir $(DIST_DIR)
	@echo "Built: $@"

$(DIST_DIR):
	mkdir -p $@

# =============================================================================
# Docker
# =============================================================================

## docker: 构建 Docker 镜像
docker: Dockerfile
ifndef DOCKER
	$(error docker not found in PATH)
endif
	docker build \
		--build-arg VERSION=$(VERSION) \
		-t $(IMAGE) \
		-t $(IMAGE_LATEST) \
		.
	@echo "Built image: $(IMAGE)"

## push: 推送镜像到 registry
push: docker
	docker push $(IMAGE)
	docker push $(IMAGE_LATEST)

# =============================================================================
# CI 入口
# =============================================================================

## ci: 完整 CI 流程
ci: setup lint test coverage build
	@echo "=== CI passed: $(PROJECT) $(VERSION) ==="

# =============================================================================
# 清理
# =============================================================================

## clean: 删除构建产物
clean:
	rm -rf $(DIST_DIR)
	rm -rf .pytest_cache
	rm -rf .mypy_cache
	rm -rf .ruff_cache
	find . -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true

## distclean: 删除所有生成文件 (含虚拟环境)
distclean: clean
	rm -rf $(VENV_DIR)
```

#### 运行说明

```bash
make help           # 查看所有可用目标
make setup          # 初始化开发环境
make lint           # 运行 linter
make test           # 运行测试
make coverage       # 生成覆盖率报告
make build          # 构建发布包
make docker         # 构建 Docker 镜像
make ci             # 完整 CI 流程
make clean          # 清理构建产物
make VERSION=1.2.3 docker  # 指定版本构建镜像
```

#### 设计解释

1. **`setup` target 的空目标技巧:** `$(VENV_DIR)/bin/activate` 作为 target, 利用 Make 的时间戳机制——只有当 `requirements.txt` 比虚拟环境更新时才重新创建。避免每次 `make test` 都重装依赖。

2. **工具可用性检测:** `$(shell command -v docker)` 在 Phase 1 检测工具是否存在, 在 `docker` target 中通过 `ifndef DOCKER` 给出清晰的错误信息。

3. **VERSION 计算:** `:=` 确保 `git describe` 只执行一次, `VERSION` 在整个 Make 会话中保持一致。

4. **`find` + `$(shell)` 依赖:** `build` target 的 prerequisites 通过 `$(shell find ...)` 动态计算, 确保源文件变化时触发重建。

---

## 22. 总结

### 22.1 Make 的核心心智模型

```
Make = 依赖图 (DAG) + 时间戳比较 + Shell 执行器

不是:
  - shell 脚本收纳器
  - 任务运行器 (task runner)
  - 配置管理工具

是:
  - 声明式增量构建系统
  - 通用"文件依赖 + 命令"自动化引擎
```

三个核心问题:
1. **什么需要构建?** (目标)
2. **依赖什么?** (prerequisites)
3. **如何构建?** (recipe)

Make 的职责是: 给定目标, 计算最小重建集合, 按正确顺序执行。

### 22.2 什么时候应该用 Make

- Linux/Unix 环境的 C/C++ 中小型项目。
- 需要轻量增量构建能力的任务编排 (CI、格式化、测试)。
- 嵌入式开发和内核模块。
- 构建工具链本身 (Bootstrap 场景)。
- 文档生成、静态网站构建等文件变换流程。

### 22.3 什么时候不该用 Make

- 需要跨平台 (Windows + Linux + macOS) 的大型 C++ 项目 -> CMake。
- 需要强 IDE 集成和依赖管理 -> CMake/Meson。
- 极大型项目 (数万文件) 的高速增量构建 -> Ninja (通常由 CMake/Meson 生成)。
- 需要声明式包依赖管理 -> Conan/vcpkg + CMake。
- 非 Unix 环境 -> MSBuild, Gradle 等。

### 22.4 学习路径建议

1. **官方手册:** [GNU Make Manual](https://www.gnu.org/software/make/manual/make.html) — 权威参考, 读完本教程后应通读。
2. **"Recursive Make Considered Harmful"** — Peter Miller, 1997 — 理解非递归架构的必读论文。
3. **Linux 内核 Makefile** (`linux/Makefile`, `linux/scripts/Makefile.*`) — 真实大规模 Make 工程的最佳参考。
4. **GNU Autotools** — 理解 Make 在 `./configure && make && make install` 体系中的角色。
5. **实践:** 从案例 1 开始, 逐步扩展到多模块项目, 亲自触碰每一个陷阱。

---

*本教程基于 GNU Make Manual, Edition 0.77, GNU Make 4.4.1。所有 [GNU 扩展] 标注的特性不属于 POSIX make 标准, 在 BSD make / POSIX make 中不可用。*
