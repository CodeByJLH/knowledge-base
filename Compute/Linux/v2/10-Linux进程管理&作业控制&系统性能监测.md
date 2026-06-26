# 第十章: 进程管理与系统性能监测

---

## 目录

1. [进程底层原理](#1-进程底层原理)
2. [深度思考: 上下文切换与平均负载](#2-深度思考-上下文切换与平均负载)
3. [静态与动态监测工具](#3-静态与动态监测工具)
4. [信号机制与通信](#4-信号机制与通信)
5. [作业控制与后台运行](#5-作业控制与后台运行)
6. [系统资源与性能分析](#6-系统资源与性能分析)
7. [多维度对比表格](#7-多维度对比表格)
8. [附录: 本章技术溯源归纳](#8-附录-本章技术溯源归纳)

---

## 1. 进程底层原理

### 1.1 Fork/Exec 机制

在 Linux 内核视角下, 进程 (Process) 的创建遵循 **"先复制, 再替换"** 的两阶段模型。

#### fork() - 进程复制

`fork()` 系统调用由父进程 (Parent Process) 调用, 内核执行以下步骤:

1. 为子进程 (Child Process) 分配新的 `task_struct` 内核结构体。
2. 复制父进程的页表 (Page Table), 但实际物理内存页通过 **写时复制 (Copy-on-Write, CoW)** 机制延迟复制 - 只有当任一方尝试写入时, 内核才真正复制物理页。
3. 子进程继承父进程的: 文件描述符表、信号处理表、环境变量、工作目录。
4. `fork()` 返回两次: 在父进程中返回子进程 PID (>0), 在子进程中返回 0。

```bash
# 用 C 代码演示 fork() 的双返回值语义 (概念演示, 不直接执行)
# gcc fork_demo.c -o fork_demo
cat << 'EOF' > /tmp/fork_demo.c
#include <stdio.h>
#include <unistd.h>
#include <sys/wait.h>

int main() {
    pid_t pid = fork();          // 调用 fork(), 此后代码在两个进程中各执行一次

    if (pid < 0) {
        perror("fork failed");   // fork() 返回 -1 表示失败 (资源不足等)
        return 1;
    } else if (pid == 0) {
        // 子进程分支: fork() 返回 0
        printf("Child:  PID=%d, PPID=%d\n", getpid(), getppid());
    } else {
        // 父进程分支: fork() 返回子进程的 PID
        printf("Parent: PID=%d, Child PID=%d\n", getpid(), pid);
        waitpid(pid, NULL, 0);   // 父进程等待子进程退出, 防止僵尸进程
    }
    return 0;
}
EOF
echo "fork_demo.c 已生成于 /tmp/"
```

#### vfork() - 轻量级 fork

`vfork()` 是 `fork()` 的变体, 专为紧跟 `exec*()` 调用的场景优化:

- **不复制页表**: 子进程直接在父进程的地址空间内运行。
- **父进程阻塞**: 直到子进程调用 `exec*()` 或 `_exit()` 才恢复执行。
- 现代系统中已被 `posix_spawn()` 或带 `CLONE_VFORK` 标志的 `clone()` 替代, 但仍存在于 glibc 中。

#### exec() 家族 - 进程替换

`exec*()` 系列函数将当前进程的地址空间**完全替换**为新的程序镜像, 但保留: PID、PPID、打开的文件描述符 (除非设置了 `FD_CLOEXEC`)、信号掩码。

```bash
# 演示 execve 的效果: shell 调用外部命令本质上就是 fork() + execve()
# 用 strace 追踪 ls 命令的系统调用链
strace -e trace=fork,clone,execve ls /tmp 2>&1 | head -20
# 输出示例:
# execve("/usr/bin/ls", ["ls", "/tmp"], 0x... /* N vars */) = 0
# 说明: bash 通过 fork() 创建子进程后, 子进程调用 execve() 加载 /usr/bin/ls 的 ELF 镜像
```

```bash
# 查看 exec 家族函数的差异 (man 手册速览)
man 3 exec | grep -A2 "^SYNOPSIS" | head -20
# execl, execlp, execle  - 通过参数列表传递
# execv, execvp, execvpe - 通过参数数组传递
# execve                 - 最底层的系统调用, 其他都是它的封装
```

---

### 1.2 进程状态迁移

Linux 内核中, 进程在生命周期内在以下状态间迁移:

```
         fork()                  调度器选中
  [创建] ──────► [就绪 TASK_RUNNING] ──────────► [运行 TASK_RUNNING (on CPU)]
                      ▲                                    │
                      │ 时间片耗尽/被抢占                    │ 等待 I/O / 资源
                      │                                    ▼
                      │                         [可中断睡眠 TASK_INTERRUPTIBLE]
                      │                         [不可中断睡眠 TASK_UNINTERRUPTIBLE]
                      │                                    │
                      └────────────────────────────────────┘
                                  事件就绪 (wake_up)

  运行中 ──► exit() ──► [僵尸 EXIT_ZOMBIE] ──► 父进程 wait() ──► [消亡]
         ──► SIGSTOP   ──► [停止 TASK_STOPPED]
         ──► ptrace()  ──► [跟踪停止 TASK_TRACED]
```

| 状态标志 | 内核宏名称 | `ps` 输出 | 描述 |
|---------|-----------|----------|------|
| 运行/就绪 | `TASK_RUNNING` | `R` | 正在 CPU 上执行, 或在运行队列中等待调度 |
| 可中断睡眠 | `TASK_INTERRUPTIBLE` | `S` | 等待事件, 可被信号唤醒 |
| 不可中断睡眠 | `TASK_UNINTERRUPTIBLE` | `D` | 等待 I/O 完成, **不可被任何信号中断** (包括 SIGKILL) |
| 停止 | `TASK_STOPPED` | `T` | 被 SIGSTOP 或 SIGTSTP 暂停 |
| 僵尸 | `EXIT_ZOMBIE` | `Z` | 已退出但父进程未调用 `wait()` 回收 |
| 跟踪停止 | `TASK_TRACED` | `t` | 被调试器 (ptrace) 暂停 |

---

### 1.3 进程标识: PID / PPID / PGID

```bash
# --- PID (Process ID): 进程的唯一数字标识符 ---
echo "当前 shell 的 PID: $$"             # $$ 是 shell 内置变量, 存储当前进程 PID

# --- PPID (Parent Process ID): 父进程 ID ---
echo "当前 shell 的 PPID: $PPID"         # $PPID 是 bash 内置变量

# --- PGID (Process Group ID): 进程组 ID ---
# 进程组是一组相关进程的集合, 用于作业控制 (Job Control)
# 通常, 一条管道命令中的所有进程属于同一个进程组
ps -o pid,ppid,pgid,sid,comm -p $$       # 查看当前 shell 的完整标识信息

# 示例: 创建一个进程组并观察 PGID
bash -c 'echo "子 shell PID: $$, PGID: $(ps -o pgid= -p $$)"'
```

```bash
# 查看进程层次关系的标准方法
ps -eo pid,ppid,pgid,sid,stat,comm --sort=ppid | head -30
# 输出字段说明:
# PID   - 进程 ID
# PPID  - 父进程 ID
# PGID  - 进程组 ID (= 进程组领导者的 PID)
# SID   - 会话 ID (Session ID, = 会话领导者的 PID)
# STAT  - 进程状态
# COMM  - 命令名
```

**关键层次结构**:

```
会话 (Session, SID)
 └─ 进程组 (Process Group, PGID)
      └─ 进程 (Process, PID)

示例:
  bash (SID=1234, PGID=1234, PID=1234)  ← 会话领导者 & 进程组领导者
   ├─ sleep 100 (SID=1234, PGID=5678, PID=5678)  ← 前台作业进程组领导者
   └─ cat /dev/null (SID=1234, PGID=5678, PID=5679)  ← 同一进程组
```

---

### 1.4 特殊进程: 孤儿、僵尸与守护进程

#### 孤儿进程 (Orphan Process)

**成因**: 父进程在子进程之前终止, 子进程因此失去父进程。

**内核处理机制**: Linux 内核通过 `find_new_reaper()` 函数将孤儿进程重新挂载 (reparent) 到:
1. 同一线程组中的其他进程 (如存在)。
2. `subreaper` (通过 `prctl(PR_SET_CHILD_SUBREAPER, ...)` 设置的祖先进程, 如 systemd 中的服务管理器)。
3. 最终回退到 `init` 进程 (PID=1, 通常是 systemd)。

```bash
# 演示孤儿进程的产生: 父进程提前退出后, 子进程被 init 收养
bash -c '
    bash -c "sleep 30 &"   # 在子 shell 中启动后台进程
    sleep_pid=$!
    echo "sleep PID: $sleep_pid, PPID 当前为: $(ps -o ppid= -p $sleep_pid)"
    # 子 shell 退出后, sleep 进程变为孤儿, 被 init/systemd 收养
' &
sleep 1
# 观察 sleep 进程的 PPID 是否变为 1 (init)
pgrep -a sleep | head -5
```

#### 僵尸进程 (Zombie Process)

**成因**: 子进程已通过 `exit()` 终止, 但父进程尚未调用 `wait()` / `waitpid()` 读取其退出状态 (Exit Status)。

**内核状态**: 进程的 `task_struct` 保留在内核中, 但进程的地址空间、文件描述符等资源已被释放。此时进程在 `ps` 中显示为 `Z` (Zombie) 状态, 俗称 "defunct"。

**危害**: 僵尸进程本身不占用 CPU 或内存, 但占用一个 PID 槽位。若父进程不断产生僵尸而不回收, 最终会耗尽 PID 空间 (默认上限 `cat /proc/sys/kernel/pid_max`)。

```bash
# 演示僵尸进程的产生与观察
cat << 'EOF' > /tmp/zombie_demo.sh
#!/bin/bash
# 启动一个子进程并立即让其退出, 但父进程不调用 wait
bash -c 'exit 0' &          # 子进程退出后, 父进程 (当前 bash) 未调用 wait
ZOMBIE_PID=$!
sleep 1                     # 给子进程时间退出
echo "观察僵尸进程 (STAT=Z):"
ps -o pid,ppid,stat,comm -p $ZOMBIE_PID 2>/dev/null || echo "进程已被回收"
wait $ZOMBIE_PID            # 调用 wait() 回收僵尸进程
echo "wait 后, 僵尸进程已消除"
EOF
bash /tmp/zombie_demo.sh
```

```bash
# 生产环境中查找僵尸进程
ps aux | awk '$8 == "Z" {print "Zombie PID:", $2, "Parent:", $3, "CMD:", $11}'

# 查找僵尸进程的父进程 (真正需要处理的是父进程)
ps -eo stat,ppid,pid,comm | grep -e '^Z' | awk '{print "Zombie PID:", $3, "父进程 PID:", $2}' | \
    while read _ _ zpid _ _ ppid; do
        echo "父进程信息: $(ps -o pid,comm -p $ppid 2>/dev/null)"
    done
```

**消除僵尸进程的方法**:

```bash
# 方法 1: 向父进程发送 SIGCHLD, 触发其调用 wait()
kill -SIGCHLD <父进程 PID>

# 方法 2: 终止父进程 (孤儿化的僵尸进程会被 init 回收)
kill -SIGTERM <父进程 PID>

# 方法 3: 如果父进程是守护进程且无法终止, 需要修复其源码以正确调用 wait()
```

#### 守护进程 (Daemon Process)

守护进程是在后台运行、脱离终端控制的长期服务进程, 其底层特征:

1. **脱离控制终端**: 调用 `setsid()` 创建新会话, 使自身成为会话领导者, 且无控制终端。
2. **双重 fork**: 为防止守护进程重新获取控制终端, 执行两次 `fork()`, 使最终的守护进程不是会话领导者。
3. **关闭标准 I/O**: 将 `stdin/stdout/stderr` 重定向到 `/dev/null`。
4. **更改工作目录**: 通常切换到 `/` 以避免占用可卸载的文件系统。

```bash
# 查看系统守护进程的特征: PPID=1 (或 2), TTY=?
ps -eo pid,ppid,tty,stat,comm | awk '$3 == "?" {print}' | head -20
# TTY 为 "?" 表示无控制终端, 这是守护进程的典型标志

# 查看 systemd 管理的守护进程
systemctl list-units --type=service --state=running | head -20
```

---

### 1.5 /proc 伪文件系统

`/proc` 是一个 **虚拟文件系统 (Virtual Filesystem)**, 由内核在内存中动态生成, 不对应任何磁盘存储。它是用户空间访问内核数据结构的主要接口。

```bash
# /proc 顶层结构概览
ls /proc/ | head -30
# 数字目录 (如 /proc/1234/) 对应 PID 为 1234 的进程
# 非数字文件/目录是全局系统信息

# 查看 /proc/[PID]/ 的内部结构 (以当前 shell 为例)
ls /proc/$$/
```

```bash
# --- 内存映射 (Memory Map) ---
# /proc/[PID]/maps: 进程的虚拟内存区域 (VMA) 列表
cat /proc/$$/maps
# 输出格式: 地址范围  权限  偏移  设备  inode  路径
# 权限位: r=读, w=写, x=执行, p=私有(CoW), s=共享

# /proc/[PID]/smaps: 更详细的内存统计 (每个 VMA 的 RSS、PSS 等)
cat /proc/$$/smaps | head -40

# /proc/[PID]/status: 进程状态摘要 (内存使用、UID、信号掩码等)
cat /proc/$$/status
```

```bash
# --- 文件描述符 (File Descriptors) ---
# /proc/[PID]/fd/: 进程打开的所有文件描述符的符号链接
ls -la /proc/$$/fd
# 输出示例:
# lrwxrwxrwx 1 user user 64 ... 0 -> /dev/pts/0   (stdin)
# lrwxrwxrwx 1 user user 64 ... 1 -> /dev/pts/0   (stdout)
# lrwxrwxrwx 1 user user 64 ... 2 -> /dev/pts/0   (stderr)

# /proc/[PID]/fdinfo/[fd]: 文件描述符的详细信息 (偏移量、标志)
cat /proc/$$/fdinfo/0

# 统计进程打开的文件数量
ls /proc/$$/fd | wc -l
```

```bash
# --- 环境变量 (Environment Variables) ---
# /proc/[PID]/environ: 进程启动时的环境变量 (NUL 分隔)
cat /proc/$$/environ | tr '\0' '\n' | head -20

# --- 命令行参数 ---
# /proc/[PID]/cmdline: 进程的完整命令行 (NUL 分隔)
cat /proc/$$/cmdline | tr '\0' ' ' && echo

# --- CPU 亲和性 (CPU Affinity) ---
# /proc/[PID]/status 中的 Cpus_allowed 字段
grep "Cpus_allowed" /proc/$$/status
# 或使用 taskset 命令查看/设置
taskset -p $$           # 查看当前 shell 的 CPU 亲和性掩码
taskset -pc $$          # 以 CPU 列表格式显示

# --- 限制信息 (Resource Limits) ---
# /proc/[PID]/limits: 进程的资源限制 (对应 ulimit)
cat /proc/$$/limits
```

```bash
# --- 系统级 /proc 文件 ---
# /proc/cpuinfo: CPU 硬件信息
grep -E "^(processor|model name|cpu MHz|cache size|cpu cores)" /proc/cpuinfo | head -20

# /proc/meminfo: 内存详细信息
cat /proc/meminfo | head -30

# /proc/loadavg: 系统平均负载 (1/5/15 分钟) + 运行中/总进程数 + 最近 PID
cat /proc/loadavg

# /proc/net/tcp: TCP 连接状态 (十六进制格式)
cat /proc/net/tcp | head -10

# /proc/sys/kernel/: 内核参数 (可通过 sysctl 修改)
sysctl -a 2>/dev/null | grep "kernel\." | head -20
```

---

## 2. 深度思考: 上下文切换与平均负载

### 上下文切换 (Context Switch)

上下文切换是操作系统将 CPU 从一个进程切换到另一个进程的过程, 分为两类:

**自愿上下文切换 (Voluntary Context Switch, vcsw)**: 进程因等待资源 (I/O、锁等) 主动放弃 CPU。

**非自愿上下文切换 (Involuntary Context Switch, ivcsw)**: 进程时间片耗尽, 被调度器强制剥夺 CPU。

**切换开销来源**:

| 开销类型 | 描述 | 典型代价 |
|---------|------|---------|
| 保存/恢复寄存器 | 保存通用寄存器、PC、SP 等 CPU 状态 | ~100-200 ns |
| TLB 刷新 | 切换进程导致 TLB (Translation Lookaside Buffer) 失效 | ~数百 ns |
| Cache 污染 | 新进程的数据替换旧进程的 CPU Cache, 导致 Cache Miss | 最严重, 可达 μs 级 |
| 内核调度开销 | 调度算法 (CFS) 计算、run queue 操作 | ~1-5 μs |

```bash
# 查看进程的上下文切换统计
cat /proc/$$/status | grep -E "^(voluntary|nonvoluntary)"
# voluntary_ctxt_switches:   N  (自愿切换次数)
# nonvoluntary_ctxt_switches: N (非自愿切换次数)

# 使用 vmstat 监控系统级切换频率
vmstat 1 5
# cs 列 (context switch) = 每秒上下文切换次数
# 健康系统: 数千~数万/秒; 若超过 100K/秒且 CPU 使用率高, 需排查

# 使用 pidstat 查看每个进程的切换详情 (sysstat 包)
pidstat -w -p $$ 1 3
# -w: 显示上下文切换统计
# cswch/s  - 自愿切换/秒
# nvcswch/s - 非自愿切换/秒
```

### 平均负载 (Load Average) 的数学定义

Linux 的平均负载 (Load Average) **不同于** CPU 使用率。其定义为:

**在给定时间段内, 处于以下状态的进程数量的指数加权移动平均 (EWMA)**:
- 状态 `R`: 正在运行 (TASK_RUNNING)
- 状态 `D`: 不可中断睡眠 (TASK_UNINTERRUPTIBLE, 主要是 I/O 等待)

数学公式 (Linux 内核实现, 位于 `kernel/sched/loadavg.c`):

$$\text{load}_{\text{new}} = \text{load}_{\text{old}} \times e^{-\frac{\Delta t}{\tau}} + n \times \left(1 - e^{-\frac{\Delta t}{\tau}}\right)$$

其中:
- $\Delta t = 5$ 秒 (内核每 5 秒更新一次 load average)
- $\tau = 60, 300, 900$ 秒 (对应 1 分钟、5 分钟、15 分钟的时间常数)
- $n$ = 当前采样时刻处于 R 或 D 状态的进程数
- 衰减因子: $e^{-5/60} \approx 0.920$, $e^{-5/300} \approx 0.983$, $e^{-5/900} \approx 0.994$

**解读规则**:

```
Load Average = 1.0 在单核 CPU 上: CPU 恰好满负载
Load Average = 1.0 在 4 核 CPU 上: CPU 使用率约 25%
Load Average > CPU 核心数: 系统存在排队, 响应延迟增加
```

```bash
# 查看逻辑 CPU 核心数
nproc                                   # 简洁输出逻辑核心数
lscpu | grep "^CPU(s):"                 # 详细 CPU 拓扑

# 查看平均负载
uptime
# 输出: ..., load average: 0.15, 0.10, 0.08
#                           ^ 1分钟  ^ 5分钟  ^ 15分钟

# 实时追踪负载变化
cat /proc/loadavg
# 输出: 0.15 0.10 0.08 1/387 12345
#       ^1m   ^5m   ^15m ^运行中/总线程数 ^最近创建的 PID
```

---

## 3. 静态与动态监测工具

### 3.1 ps - 静态进程快照

`ps` (Process Status) 通过读取 `/proc` 文件系统生成进程快照, 支持三种参数风格: **BSD 风格** (无连字符)、**标准 Unix 风格** (带 `-`)、**GNU 长选项风格** (带 `--`)。

#### BSD 风格参数

```bash
# ps aux - 最常用的 BSD 风格, 显示所有进程
ps aux
# 输出字段说明:
# USER    - 进程所有者用户名
# PID     - 进程 ID
# %CPU    - CPU 使用率 (自进程启动以来的平均值)
# %MEM    - 物理内存占用百分比 (RSS / 总内存)
# VSZ     - 虚拟内存大小 (KB), 包含所有映射内存
# RSS     - 驻留内存大小 (KB), 实际在物理内存中的部分
# TTY     - 控制终端 (? 表示无终端, 即守护进程)
# STAT    - 进程状态 (详见附录)
# START   - 进程启动时间
# TIME    - 累计 CPU 时间 (不是运行时长)
# COMMAND - 完整命令行 (带方括号的是内核线程)

ps aux --sort=-%cpu | head -10       # 按 CPU 使用率降序排列
ps aux --sort=-%mem | head -10       # 按内存使用率降序排列
ps auxf                              # 以 ASCII 树形格式显示进程层次 (forest)
ps auxww                             # ww: 不截断 COMMAND 列, 显示完整命令行
```

#### 标准 Unix 风格参数

```bash
# ps -ef - 标准 Unix 风格, 与 aux 类似但字段略有不同
ps -ef
# 与 aux 的主要差异: 多出 UID (数字) 和 C (CPU 使用率整数) 字段

ps -ef | grep nginx | grep -v grep   # 经典用法: 过滤特定进程

# ps -ejH - 以进程层次 (Hierarchy) 格式显示, 包含 PGID 和 SID
ps -ejH
# -e: 显示所有进程
# -j: 显示 PGID 和 SID
# -H: 以树形缩进显示进程层次

# ps -eLf - 显示线程 (Light-weight Process) 级别的信息
ps -eLf | head -20
# 额外字段:
# LWP  - 轻量级进程 (线程) ID
# NLWP - 进程包含的线程总数

# ps -eo - 自定义输出格式
ps -eo pid,ppid,pgid,sid,tty,stat,pri,ni,%cpu,%mem,rss,vsz,comm,args
# 可选字段完整列表:
man ps | grep -A5 "STANDARD FORMAT SPECIFIERS"
```

#### 高级用法

```bash
# 按进程状态过滤
ps -eo pid,stat,comm | awk '$2 ~ /^D/ {print "D状态(不可中断IO):", $0}'  # 查找 D 状态进程
ps -eo pid,stat,comm | awk '$2 ~ /^Z/ {print "僵尸进程:", $0}'           # 查找僵尸进程

# 查看特定用户的进程
ps -u www-data -o pid,stat,%cpu,%mem,comm   # 查看 www-data 用户的进程

# 查看特定进程组的所有成员
ps -g <PGID>                        # -g 指定进程组 ID

# 查看会话内所有进程
ps -s <SID>                         # -s 指定会话 ID

# 实时监控特定进程 (结合 watch)
watch -n 1 'ps -o pid,stat,%cpu,%mem,rss,comm -p $(pgrep nginx | tr "\n" ",")'

# 输出到 tty-friendly 格式 (无标题行, 便于脚本处理)
ps -eo pid,comm --no-headers | head -10
```

---

### 3.2 top - 动态交互监控

`top` 提供实时进程监控, 每 3 秒 (默认) 刷新一次, 通过 `/proc` 文件系统获取数据。

#### 启动参数

```bash
top                          # 默认启动
top -d 1                     # -d: 设置刷新间隔为 1 秒
top -n 5                     # -n: 运行 5 次后退出 (适合脚本采集)
top -b -n 3 > /tmp/top.log   # -b: batch 模式 (非交互), 适合重定向输出
top -p 1234,5678             # -p: 只监控指定 PID (最多 20 个)
top -u www-data              # -u: 只显示指定用户的进程
top -H                       # -H: 显示线程 (Thread) 而非进程
top -c                       # -c: 显示完整命令行 (默认只显示程序名)
top -i                       # -i: 隐藏 idle (空闲) 进程, 只显示活跃进程
top -s                       # -s: 安全模式 (禁止交互命令)
```

#### 输出字段解析

```
top - 14:32:01 up 5 days,  3:12,  2 users,  load average: 0.52, 0.48, 0.45
Tasks: 387 total,   1 running, 385 sleeping,   0 stopped,   1 zombie
%Cpu(s):  5.2 us,  1.3 sy,  0.0 ni, 92.8 id,  0.4 wa,  0.0 hi,  0.3 si,  0.0 st
MiB Mem :  15888.4 total,   2341.2 free,   8765.4 used,   4781.8 buff/cache
MiB Swap:   4096.0 total,   3890.2 free,    205.8 used.   6543.2 avail Mem
```

| 字段 | 说明 |
|------|------|
| `us` | user space 用户态 CPU 时间 (不含 nice 进程) |
| `sy` | system/kernel 内核态 CPU 时间 |
| `ni` | nice 进程的用户态 CPU 时间 |
| `id` | idle 空闲 CPU 时间 |
| `wa` | I/O wait - CPU 等待 I/O 完成的时间 (**高值表明 I/O 瓶颈**) |
| `hi` | hardware interrupt - 硬件中断处理时间 |
| `si` | software interrupt - 软中断处理时间 |
| `st` | steal time - 被虚拟机监控器 (Hypervisor) 偷走的 CPU 时间 |

#### 交互式快捷键

```bash
# 在 top 运行时使用以下快捷键:

# --- 排序 ---
# M       按内存使用率 (%MEM) 降序排列
# P       按 CPU 使用率 (%CPU) 降序排列 (默认)
# T       按累计 CPU 时间 (TIME+) 降序排列
# N       按 PID 升序排列
# R       反转当前排序顺序
# F / o   进入字段管理/排序选择界面

# --- 显示控制 ---
# 1       切换: 显示每个 CPU 核心的详情 vs 汇总
# t       切换 CPU 使用率显示格式 (数字/条形图/隐藏)
# m       切换内存显示格式 (数字/条形图/隐藏)
# H       切换进程/线程视图
# V       切换树形 (Forest) 视图
# c       切换 COMMAND 列显示完整路径/程序名
# x       高亮当前排序列
# y       高亮运行中 (Running) 的任务
# z       切换彩色/黑白显示
# b       切换粗体/反色高亮 (配合 x/y 使用)
# E       切换内存单位 (KiB/MiB/GiB/TiB)
# e       切换进程内存单位

# --- 过滤 ---
# u       只显示指定用户名的进程
# o / O   添加过滤条件 (如: COMMAND=nginx, %CPU>5.0)
# =       清除所有过滤条件

# --- 进程操作 ---
# k       向指定 PID 发送信号 (默认 SIGTERM)
# r       对指定 PID 执行 renice (修改 nice 值)
# d / s   修改刷新间隔
# i       切换: 隐藏/显示 idle 进程

# --- 帮助与退出 ---
# h / ?   显示帮助
# q       退出 top
# W       将当前配置写入 ~/.toprc (持久化设置)
```

```bash
# 批处理模式: 获取当前 CPU 最高的 5 个进程 (适用于监控脚本)
top -b -n 1 | head -17 | tail -5
# 等价的 ps 命令:
ps aux --sort=-%cpu | head -6 | tail -5
```

---

### 3.3 htop - 增强型交互监控

`htop` 是 `top` 的现代替代品, 提供彩色 UI、鼠标支持和更直观的交互。

```bash
# 安装 htop (如未安装)
sudo apt install htop    # Debian/Ubuntu
sudo dnf install htop    # RHEL/Fedora

htop                     # 直接启动, 进入全屏交互界面
htop -d 10               # -d: 刷新间隔 (单位: 0.1 秒, 此处为 1 秒)
htop -u nginx            # -u: 只显示指定用户的进程
htop -p 1234,5678        # -p: 监控指定 PID 列表
htop -t                  # -t: 以树形视图启动
htop -s PERCENT_CPU      # -s: 按指定列排序启动
htop --no-color          # 禁用彩色输出 (适用于不支持颜色的终端)
```

```bash
# htop 交互式快捷键 (在运行时使用):

# --- 视图切换 ---
# F2 / S   进入设置界面 (可自定义显示列、颜色方案、CPU 计量表样式)
# F5 / t   切换树形视图 (Tree View), 显示父子进程关系
# F6 / >   更改排序列
# F4 / \   过滤: 按名称过滤进程 (实时搜索)
# /        搜索进程名称
# u        过滤: 只显示指定用户的进程
# H        切换: 显示/隐藏用户线程
# K        切换: 显示/隐藏内核线程
# p        切换: 显示完整路径/程序名

# --- 排序 ---
# M        按内存使用率排序
# P        按 CPU 使用率排序
# T        按累计 CPU 时间排序

# --- 进程操作 ---
# 空格      标记/取消标记进程 (可批量操作)
# c         标记进程及其所有子进程
# F9 / k    发送信号 (弹出信号选择菜单)
# F7 / ]    提高优先级 (降低 nice 值, 需 root)
# F8 / [    降低优先级 (提高 nice 值)
# l         显示进程打开的文件列表 (lsof 集成)
# s         追踪进程的系统调用 (strace 集成)
# a         设置进程的 CPU 亲和性 (CPU Affinity)
# e         显示进程的环境变量

# --- 导航 ---
# 上/下方向键  选择进程
# PgUp/PgDn   翻页
# Home/End    跳转到首/尾
# F1 / h      显示帮助
# F10 / q     退出
```

---

### 3.4 atop - 历史数据记录

`atop` 的核心特性是**每隔 10 分钟将系统快照持久化到 `/var/log/atop/`**, 支持历史回放 - 这是 `top`/`htop` 不具备的能力。

```bash
# 安装 atop
sudo apt install atop    # Debian/Ubuntu
sudo systemctl enable --now atop   # 启用后台数据收集服务

atop                     # 交互模式启动 (默认 10 秒刷新)
atop -d 5                # -d: 设置刷新间隔为 5 秒
atop -r /var/log/atop/atop_20260510   # -r: 回放指定日期的历史数据
atop -b 14:00            # -b: 从 14:00 开始回放 (配合 -r 使用)
atop -e 15:00            # -e: 回放到 15:00 结束
atop -P CPU              # -P: 原始数据输出模式, 只输出 CPU 资源行 (适合脚本)

# atop 交互快捷键:
# t     下一个时间片 (回放模式)
# T     上一个时间片 (回放模式)
# b     跳转到指定时间点
# c     按 CPU 消耗排序
# m     按内存消耗排序
# d     按磁盘 I/O 排序
# n     按网络流量排序
# g     通用视图 (默认)
# D     磁盘详情视图
# N     网络详情视图
# q     退出
```

---

### 3.5 pstree / pgrep / pkill

#### pstree - 进程树可视化

```bash
pstree                   # 显示整个进程树 (以 init/systemd 为根)
pstree -p                # -p: 同时显示每个进程的 PID
pstree -u                # -u: 显示进程所有者的用户名
pstree -a                # -a: 显示命令行参数
pstree -n                # -n: 按 PID 数字排序 (默认按名称排序)
pstree -h                # -h: 高亮显示当前进程及其祖先链
pstree -H <PID>          # -H: 高亮显示指定 PID 及其祖先链
pstree -l                # -l: 不折叠相同名称的进程 (显示完整树)
pstree -c                # -c: 不压缩相同的子树
pstree -s <PID>          # -s: 只显示指定 PID 的父进程链 (祖先路径)
pstree -T                # -T: 隐藏线程, 只显示进程

# 查看 nginx 的进程树
pstree -p -a $(pgrep nginx | head -1)

# 以 ASCII 字符输出 (适合无 Unicode 支持的终端)
pstree -A
```

#### pgrep - 基于属性的进程查找

```bash
# 基本用法: 按名称查找 PID
pgrep nginx              # 输出所有名为 nginx 的进程 PID

pgrep -l nginx           # -l: 同时显示进程名称
pgrep -a nginx           # -a: 显示完整命令行
pgrep -x nginx           # -x: 精确匹配进程名 (不允许部分匹配)
pgrep -f "python.*app"   # -f: 匹配完整命令行 (而非仅程序名), 支持正则表达式
pgrep -u www-data        # -u: 只查找属于指定有效用户 (euid) 的进程
pgrep -U root            # -U: 只查找属于指定真实用户 (ruid) 的进程
pgrep -g 1234            # -g: 按进程组 ID 过滤
pgrep -s 5678            # -s: 按会话 ID 过滤
pgrep -t pts/0           # -t: 只查找在指定终端上运行的进程
pgrep -P 1234            # -P: 只查找指定 PID 的直接子进程
pgrep -c nginx           # -c: 只输出匹配进程的数量 (count)
pgrep -n nginx           # -n: 只输出最新 (最近启动) 的匹配进程 PID
pgrep -o nginx           # -o: 只输出最旧 (最早启动) 的匹配进程 PID
pgrep -d ',' nginx       # -d: 自定义输出分隔符 (默认换行)
pgrep --ns $$            # --ns: 只查找与指定 PID 在同一命名空间的进程

# 组合示例: 查找属于 www-data 用户、命令行包含 "worker" 的进程
pgrep -u www-data -f "worker" -a
```

#### pkill - 基于属性的批量信号发送

```bash
# pkill 与 pgrep 共享相同的匹配选项, 但执行发送信号操作
pkill nginx              # 向所有名为 nginx 的进程发送 SIGTERM (默认)
pkill -9 nginx           # 发送 SIGKILL (强制终止)
pkill -SIGTERM nginx      # 发送 SIGTERM (等同于 pkill nginx)
pkill -HUP nginx         # 发送 SIGHUP (重载配置, 常用于守护进程)

pkill -f "python.*test"  # -f: 匹配完整命令行
pkill -u www-data        # 终止 www-data 用户的所有进程 (需谨慎!)
pkill -P 1234            # 终止指定父进程的所有子进程
pkill -t pts/0           # 终止指定终端上的所有进程
pkill -x bash            # -x: 精确匹配, 只终止名称恰好为 "bash" 的进程
pkill -e nginx           # -e: 打印每个被终止的进程名称 (verbose)
pkill -c nginx           # -c: 输出被终止的进程数量
pkill --signal SIGWINCH nginx   # 长选项格式指定信号

# 安全测试: 先用 pgrep 确认匹配范围, 再用 pkill 执行
pgrep -l -f "my_script"         # 先确认
pkill -f "my_script"            # 再执行
```

---

## 4. 信号机制与通信

### 4.1 信号的本质

信号 (Signal) 是 Linux 进程间通信 (IPC) 的最古老机制之一, 本质是一种**异步通知**: 内核将信号递送 (deliver) 给目标进程, 进程可以:

1. **默认处理 (Default Action)**: 执行内核预定义的动作 (终止、忽略、停止、继续、Core Dump)。
2. **捕获 (Catch)**: 注册自定义信号处理函数 (Signal Handler)。
3. **忽略 (Ignore)**: 通过 `SIG_IGN` 丢弃信号 (SIGKILL 和 SIGSTOP **不能**被忽略或捕获)。

```bash
# 查看系统支持的所有信号
kill -l
# 输出示例:
#  1) SIGHUP       2) SIGINT       3) SIGQUIT      4) SIGILL
#  5) SIGTRAP      6) SIGABRT      7) SIGBUS       8) SIGFPE
#  9) SIGKILL     10) SIGUSR1     11) SIGSEGV     12) SIGUSR2
# 13) SIGPIPE     14) SIGALRM     15) SIGTERM     ...
# 34) SIGRTMIN    35) SIGRTMIN+1  ...             64) SIGRTMAX

# 信号按来源分类:
# 实时信号 (Real-time Signals): SIGRTMIN(34) ~ SIGRTMAX(64), 可排队、有优先级
# 标准信号 (Standard Signals):  1~31, 不排队 (多次发送等同一次)
```

**核心信号深度解析**:

| 信号 | 编号 | 默认动作 | 可捕获/忽略 | 语义与使用场景 |
|------|------|---------|-----------|-------------|
| SIGHUP | 1 | 终止 | 是 | 终端挂断 (HangUp); 守护进程约定俗成: 收到 SIGHUP 表示**重载配置** |
| SIGINT | 2 | 终止 | 是 | 键盘中断 (Ctrl+C); 请求程序优雅退出 |
| SIGQUIT | 3 | Core Dump | 是 | 键盘退出 (Ctrl+\\); 请求退出并生成 Core Dump |
| SIGKILL | 9 | 终止 | **否** | 无条件强制终止; 内核直接处理, 进程无法干预 |
| SIGUSR1 | 10 | 终止 | 是 | 用户自定义信号 1 (应用程序按需定义语义) |
| SIGSEGV | 11 | Core Dump | 是* | 段错误 (非法内存访问), 通常来自 CPU 硬件异常 |
| SIGUSR2 | 12 | 终止 | 是 | 用户自定义信号 2 |
| SIGPIPE | 13 | 终止 | 是 | 向无读取端的管道写入; 常见于网络编程 |
| SIGTERM | 15 | 终止 | 是 | 标准终止请求; 进程应捕获并做清理后退出 |
| SIGCHLD | 17 | 忽略 | 是 | 子进程状态变更 (退出/停止); 父进程需调用 wait() |
| SIGSTOP | 19 | 停止 | **否** | 强制暂停进程 (无法被捕获/忽略) |
| SIGTSTP | 20 | 停止 | 是 | 键盘停止 (Ctrl+Z); 可捕获 (SIGSTOP 不可捕获) |
| SIGCONT | 18 | 继续 | 是 | 恢复被 SIGSTOP/SIGTSTP 暂停的进程 |

---

### 4.2 kill / killall

#### kill

```bash
# kill 发送信号给指定 PID 或进程组
kill <PID>               # 默认发送 SIGTERM (15)
kill -9 <PID>            # 发送 SIGKILL
kill -SIGTERM <PID>      # 使用信号名称 (等同于 -15)
kill -TERM <PID>         # 省略 SIG 前缀
kill -l                  # 列出所有信号
kill -l 9                # 查询信号编号对应的名称

# 向进程组发送信号 (负 PID 表示进程组 ID)
kill -SIGTERM -<PGID>    # 向整个进程组发送 SIGTERM

# 信号发送权限规则:
# root: 可向任何进程发送信号
# 普通用户: 只能向自己拥有的进程发送信号 (ruid 或 euid 匹配)

# 实用场景: 优雅重启 nginx (触发配置重载)
kill -HUP $(cat /var/run/nginx.pid)   # 向 nginx 主进程发送 SIGHUP

# 批量终止同名进程 (谨慎使用)
kill -9 $(pgrep -x python3)          # 终止所有 python3 进程
```

#### killall

```bash
# killall 按进程名称发送信号 (精确匹配)
killall nginx                # 向所有名为 nginx 的进程发送 SIGTERM
killall -9 nginx             # 发送 SIGKILL
killall -HUP nginx           # 发送 SIGHUP

killall -e nginx             # -e: 精确匹配进程名 (区分大小写)
killall -I nginx             # -I: 大小写不敏感匹配
killall -u www-data nginx    # -u: 只终止属于 www-data 用户的 nginx 进程
killall -o 1h nginx          # -o: 只终止运行时间超过 1 小时的进程
killall -y 5m nginx          # -y: 只终止运行时间不足 5 分钟的进程
killall -g nginx             # -g: 向整个进程组发送信号
killall -v nginx             # -v: 详细输出每次信号发送的结果
killall -w nginx             # -w: 等待所有被终止的进程实际退出后才返回
killall -r 'worker.*'        # -r: 使用扩展正则表达式匹配进程名
killall -q nginx             # -q: 静默模式 (不输出错误信息)
```

---

### 4.3 trap - 脚本中的信号捕获

`trap` 是 bash 内置命令, 用于在 shell 脚本中注册信号处理程序, 实现优雅退出 (Graceful Exit)。

```bash
#!/bin/bash
# 演示 trap 的完整用法

# --- 基本语法: trap '命令' 信号列表 ---

# 1. 捕获 SIGINT (Ctrl+C) 和 SIGTERM, 执行清理
TMPFILE=$(mktemp)         # 创建临时文件

cleanup() {
    echo ""
    echo "[trap] 收到终止信号, 正在清理..."
    rm -f "$TMPFILE"       # 删除临时文件
    echo "[trap] 清理完成, 退出。"
    exit 0                 # 明确退出, 防止继续执行
}

trap cleanup SIGINT SIGTERM    # 注册 cleanup 函数处理 SIGINT 和 SIGTERM

echo "脚本运行中 (PID: $$), 临时文件: $TMPFILE"
echo "按 Ctrl+C 触发清理..."

# 模拟长时间运行的任务
for i in $(seq 1 30); do
    echo "处理中... $i/30"
    sleep 1
done
```

```bash
#!/bin/bash
# 2. 使用 EXIT 伪信号: 无论脚本如何退出都执行清理
trap 'echo "脚本退出, 执行最终清理"' EXIT

# 3. 捕获 ERR: 任何命令返回非零退出码时触发
trap 'echo "错误发生在第 $LINENO 行, 命令: $BASH_COMMAND"' ERR

# 4. 捕获 DEBUG: 每条命令执行前触发 (用于调试)
# trap 'echo "执行: $BASH_COMMAND"' DEBUG   # 谨慎: 输出极多

# 5. 忽略信号: trap '' SIGHUP 表示忽略 SIGHUP
trap '' SIGHUP             # 忽略 SIGHUP (常用于使脚本在终端关闭后继续运行)

# 6. 恢复默认处理: trap - 信号名
trap - SIGINT              # 恢复 SIGINT 的默认行为

# 7. 查看当前 trap 设置
trap -p                    # 列出所有已注册的 trap

# 8. SIGCHLD 处理: 捕获子进程退出事件
trap 'wait $child_pid; echo "子进程退出, 返回码: $?"' SIGCHLD
```

```bash
#!/bin/bash
# 实用模式: 带超时的临时锁文件机制
LOCKFILE="/tmp/my_script.lock"

acquire_lock() {
    if ! mkdir "$LOCKFILE" 2>/dev/null; then
        echo "另一个实例正在运行 (锁: $LOCKFILE), 退出。"
        exit 1
    fi
}

release_lock() {
    rmdir "$LOCKFILE" 2>/dev/null
}

# 确保任何退出路径都释放锁
trap 'release_lock; echo "锁已释放"' EXIT INT TERM

acquire_lock
echo "锁已获取, 执行关键任务..."
sleep 10    # 模拟任务
echo "任务完成。"
# EXIT trap 会自动触发 release_lock
```

---

## 5. 作业控制与后台运行

### 5.1 前后台切换: &, jobs, fg, bg

**作业 (Job)** 是 shell 层面的概念, 代表一条命令 (或管道) 的执行实例, 由 shell 分配作业号 ([N])。

```bash
# --- & : 在后台启动作业 ---
sleep 100 &              # 在后台启动 sleep 100
# 输出: [1] 12345        # [作业号] PID
# 作业号从 1 开始, 每个 shell 会话独立编号

# 启动多个后台作业
find / -name "*.log" > /tmp/logs.txt 2>/dev/null &   # 后台文件搜索
ping -c 100 8.8.8.8 > /tmp/ping.txt &               # 后台 ping
```

```bash
# --- jobs: 列出当前 shell 的所有作业 ---
jobs                     # 显示所有作业的状态
jobs -l                  # -l: 同时显示 PID
jobs -p                  # -p: 只显示 PID
jobs -r                  # -r: 只显示 running (后台运行中) 的作业
jobs -s                  # -s: 只显示 stopped (已停止) 的作业
jobs -n                  # -n: 只显示状态自上次通知后有变化的作业

# 输出示例:
# [1]-  Running    sleep 100 &
# [2]+  Stopped    vim /tmp/file
# [3]   Done       find / -name "*.log"
#
# + 表示当前作业 (fg/bg 默认操作的对象)
# - 表示当前作业退出后将变为当前作业的候选
```

```bash
# --- fg: 将作业调至前台 ---
fg                       # 将"当前作业" (+) 调至前台
fg %1                    # 将作业号 1 调至前台
fg %sleep                # 按命令名模糊匹配调至前台
fg %-                    # 将"-"标记的作业调至前台

# --- bg: 将停止的作业恢复为后台运行 ---
# 先用 Ctrl+Z 暂停前台作业
# ^Z
# [1]+  Stopped    sleep 100

bg                       # 将当前停止的作业在后台继续运行
bg %1                    # 将作业号 1 在后台继续运行
bg %sleep                # 按名称恢复

# 完整工作流示例:
sleep 200                # 启动前台进程
# (按 Ctrl+Z 暂停)
# [1]+  Stopped    sleep 200
jobs -l                  # 确认作业状态
bg %1                    # 在后台继续
jobs -l                  # 确认变为 Running
fg %1                    # 重新拉回前台
# (按 Ctrl+C 终止)
```

---

### 5.2 nohup 与 disown

#### nohup - 免挂断运行

`nohup` (No Hang Up) 使命令对 `SIGHUP` 信号免疫, 确保在终端关闭后进程继续运行。

```bash
nohup <命令> &                        # 标准用法: 后台运行并忽略 SIGHUP
# 默认将 stdout/stderr 重定向到 ./nohup.out

nohup python3 server.py &            # 启动 Python 服务器
# 输出: nohup: ignoring input and appending output to 'nohup.out'
# [1] 12345

nohup python3 server.py > /var/log/server.log 2>&1 &   # 自定义日志文件
nohup bash long_task.sh > output.log 2> error.log &    # 分离 stdout 和 stderr
nohup ./my_script.sh < /dev/null &   # 同时关闭 stdin (防止脚本等待输入)

# 查看 nohup 进程
jobs                # 注意: nohup 进程在终端关闭后, jobs 将不再显示
ps aux | grep "python3 server.py"    # 需要用 ps 查找
```

#### disown - 从作业表中移除

`disown` 将已运行的后台作业从 shell 的作业表中移除, 防止 shell 退出时向其发送 SIGHUP。

```bash
# disown 用于处理: 忘记用 nohup 启动的后台进程

./long_script.sh &        # 忘记了 nohup
# [1] 12345
disown                    # 将当前作业 (+) 从作业表移除
disown %1                 # 按作业号移除
disown -h %1              # -h: 只移除 SIGHUP 关联 (进程仍在作业表中, 但不会收到 SIGHUP)
disown -a                 # -a: 移除所有作业
disown -r                 # -r: 只移除运行中 (running) 的作业

# 验证: disown 后 jobs 不再显示该作业
jobs                      # 空输出
ps aux | grep long_script  # 但进程仍在运行
```

**nohup vs disown 选择指南**:

| 特性 | `nohup cmd &` | `cmd & ; disown` |
|------|--------------|-----------------|
| 需要预先规划 | 是 | 否 (可事后处理) |
| 自动重定向 stdout | 是 (到 nohup.out) | 否 |
| SIGHUP 免疫 | 是 | 是 (`-h` 选项) |
| 在 jobs 中可见 | 否 | 否 (完全移除) |
| 推荐场景 | 提前规划的长任务 | 忘记 nohup 的补救 |

---

### 5.3 终端复用: tmux / screen

**终端复用器 (Terminal Multiplexer)** 提供了比 `nohup` 更强大的持久化会话能力, 允许断线重连 (Detach/Reattach)。

#### tmux (推荐)

```bash
# 安装
sudo apt install tmux

# --- 会话管理 (Session) ---
tmux                              # 创建并进入新的匿名会话
tmux new -s mysession             # 创建名为 mysession 的会话
tmux new -s deploy -d             # -d: 后台创建会话 (不附加到终端)
tmux ls                           # 列出所有会话
tmux attach -t mysession          # 重新连接到 mysession (断线重连!)
tmux attach -t mysession -d       # -d: 强制夺取其他客户端的连接
tmux kill-session -t mysession    # 终止指定会话
tmux kill-server                  # 终止所有会话和 tmux 服务器

# --- 在 tmux 内部的快捷键 (前缀键: Ctrl+B) ---
# Ctrl+B d         Detach (分离): 退出 tmux 但保持会话在后台运行
# Ctrl+B $         重命名当前会话
# Ctrl+B s         会话列表 (交互式切换)

# 窗口 (Window) 管理:
# Ctrl+B c         创建新窗口
# Ctrl+B ,         重命名当前窗口
# Ctrl+B n / p     切换到下一个/上一个窗口
# Ctrl+B 数字      切换到指定编号的窗口
# Ctrl+B &         关闭当前窗口 (需确认)
# Ctrl+B w         窗口列表 (交互式切换)

# 面板 (Pane) 管理:
# Ctrl+B %         垂直分割面板
# Ctrl+B "         水平分割面板
# Ctrl+B 方向键    在面板间切换焦点
# Ctrl+B Ctrl+方向键  调整面板大小
# Ctrl+B z         最大化/恢复当前面板 (zoom)
# Ctrl+B x         关闭当前面板 (需确认)
# Ctrl+B q         显示面板编号 (短暂)
# Ctrl+B {/}       交换面板位置

# 复制模式:
# Ctrl+B [         进入复制模式 (用方向键/PgUp 滚动)
# 空格             (复制模式中) 开始选择
# Enter            (复制模式中) 复制选中内容
# Ctrl+B ]         粘贴缓冲区内容
```

```bash
# tmux 脚本化: 自动化部署场景示例
tmux new-session -d -s deploy -x 220 -y 50          # 后台创建宽屏会话
tmux send-keys -t deploy "cd /var/www/app" C-m       # 发送命令到会话 (C-m = Enter)
tmux send-keys -t deploy "git pull origin main" C-m
tmux split-window -h -t deploy                       # 垂直分割
tmux send-keys -t deploy "tail -f /var/log/app.log" C-m
tmux attach -t deploy                                # 最后附加到会话
```

#### screen (经典工具)

```bash
# screen 是 tmux 的前辈, 在老系统中更常见
screen                   # 创建新会话
screen -S mysession      # -S: 创建命名会话
screen -ls               # 列出所有会话
screen -r mysession      # 重新连接 (reattach)
screen -d -r mysession   # -d: 先强制分离其他连接, 再重连
screen -x mysession      # 多人共享同一会话 (协作调试)

# screen 内部快捷键 (前缀键: Ctrl+A):
# Ctrl+A d        Detach (分离)
# Ctrl+A c        创建新窗口
# Ctrl+A n / p    下一个/上一个窗口
# Ctrl+A "        窗口列表
# Ctrl+A k        终止当前窗口 (kill)
# Ctrl+A S        水平分割 (split)
# Ctrl+A |        垂直分割
# Ctrl+A Tab      切换分割区域
# Ctrl+A [        进入复制/回滚模式
```

---

## 6. 系统资源与性能分析

### 6.1 uptime / tload - 负载概览

```bash
# uptime: 显示系统运行时间和平均负载
uptime
# 输出: 14:32:01 up 5 days, 3:12, 2 users, load average: 0.52, 0.48, 0.45

uptime -p                # -p: 只显示运行时长 (human-readable)
uptime -s                # -s: 显示系统启动时间 (since)
uptime -V                # -V: 显示版本信息

# tload: 在终端中以 ASCII 图形实时显示负载趋势
tload                    # 默认: 在当前终端实时绘图
tload -d 2               # -d: 刷新间隔 2 秒
tload -s 5               # -s: 图形纵轴缩放因子
tload /dev/pts/1         # 输出到指定终端
```

---

### 6.2 vmstat - 内存与 CPU 综合分析

`vmstat` (Virtual Memory Statistics) 提供系统级的内存、进程、CPU、I/O 综合统计。

```bash
vmstat                   # 显示从系统启动至今的平均值 (单次快照)
vmstat 1                 # 每 1 秒刷新一次 (持续运行)
vmstat 1 10              # 每 1 秒刷新, 共输出 10 行

vmstat -a                # -a: 显示活跃/非活跃内存 (active/inactive)
vmstat -f                # -f: 显示系统启动以来的总 fork() 次数
vmstat -m                # -m: 显示 slab 分配器 (Slab Allocator) 统计
vmstat -s                # -s: 以表格形式显示详细的内存统计
vmstat -d                # -d: 显示磁盘 I/O 统计
vmstat -D                # -D: 磁盘统计摘要
vmstat -p /dev/sda1      # -p: 显示指定磁盘分区的详细统计
vmstat -t                # -t: 每行输出加上时间戳
vmstat -n 1 5            # -n: 只打印一次表头 (not repeated)
vmstat -S M              # -S: 以 MB 为单位显示内存
vmstat -w                # -w: 宽输出格式 (wide)
```

```
# vmstat 输出字段详解:
#
# procs -----------memory---------- ---swap-- -----io---- -system-- ------cpu-----
#  r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa st
#  1  0      0 2341200 234564 4547236    0    0     0     1  123  456  5  1 93  0  0
#
# procs:
#   r  - run queue 中等待 CPU 的进程数 (持续 > CPU 核数 = CPU 饱和)
#   b  - 处于不可中断睡眠 (D 状态) 的进程数 (持续 > 0 = I/O 瓶颈)
#
# memory (KB):
#   swpd  - 已使用的 swap 空间
#   free  - 空闲物理内存
#   buff  - 用于块设备缓冲 (buffer) 的内存
#   cache - 用于文件系统页缓存 (page cache) 的内存
#   inact - 非活跃内存 (-a 选项显示)
#   active- 活跃内存 (-a 选项显示)
#
# swap:
#   si  - swap-in:  每秒从 swap 读入内存的大小 (持续 > 0 = 内存压力)
#   so  - swap-out: 每秒从内存写入 swap 的大小 (持续 > 0 = 内存严重不足)
#
# io (块/秒):
#   bi  - blocks in:  每秒从块设备读取的块数
#   bo  - blocks out: 每秒向块设备写入的块数
#
# system:
#   in  - interrupts: 每秒中断次数 (含时钟中断)
#   cs  - context switches: 每秒上下文切换次数
#
# cpu (%):
#   us  - 用户态 CPU 时间
#   sy  - 内核态 CPU 时间
#   id  - 空闲 CPU 时间
#   wa  - I/O 等待时间 (持续 > 20% = I/O 瓶颈)
#   st  - steal time (虚拟化环境)
```

---

### 6.3 iostat - 磁盘 I/O 分析

```bash
# 安装 (sysstat 包)
sudo apt install sysstat

iostat                   # 显示所有设备的 CPU 和磁盘 I/O 统计 (自启动以来的均值)
iostat 1                 # 每 1 秒刷新
iostat 1 5               # 每 1 秒刷新, 共 5 次

iostat -c                # -c: 只显示 CPU 统计
iostat -d                # -d: 只显示磁盘统计
iostat -x                # -x: 扩展统计 (含 util, await, svctm 等关键字段)
iostat -x 1 5            # 扩展统计, 每秒刷新 5 次 (最常用的诊断命令)
iostat -k                # -k: 以 KB/s 为单位 (默认)
iostat -m                # -m: 以 MB/s 为单位
iostat -h                # -h: 人类可读格式 (自动选择单位)
iostat -t                # -t: 显示时间戳
iostat -p sda            # -p: 显示指定设备及其分区的统计
iostat -p ALL            # -p ALL: 显示所有设备及分区
iostat -N                # -N: 显示 LVM 逻辑卷名称 (而非设备名)
iostat -z                # -z: 隐藏活动为零的设备
iostat -j ID             # -j ID: 按设备 ID 显示
```

```
# iostat -x 关键字段解析:
#
# Device    r/s    w/s  rMB/s  wMB/s  rrqm/s  wrqm/s  %rrqm  %wrqm  r_await  w_await  aqu-sz  rareq-sz  wareq-sz   svctm  %util
# sda      10.5   45.2    0.5    2.1     0.3    12.5    2.8   21.7      2.1      3.8     0.21     50.0     48.0       1.2   6.7
#
# r/s, w/s         - 每秒读/写请求数 (IOPS)
# rMB/s, wMB/s     - 每秒读/写吞吐量
# rrqm/s, wrqm/s   - 每秒合并 (merge) 的读/写请求数 (调度器优化)
# r_await, w_await - 读/写请求的平均等待时间 (ms) [= 队列时间 + 服务时间]
# aqu-sz           - 平均 I/O 队列长度 (持续 > 1 表示磁盘饱和)
# rareq-sz         - 平均读请求大小 (KiB)
# wareq-sz         - 平均写请求大小 (KiB)
# svctm            - 已废弃, 不可信
# %util            - 设备繁忙百分比 (> 70% 可能成为瓶颈, > 90% 为严重饱和)
```

---

### 6.4 free - 内存明细

```bash
free                     # 显示内存使用情况 (默认以 KB 为单位)
free -h                  # -h: 人类可读格式 (自动 KiB/MiB/GiB)
free -m                  # -m: 以 MiB 为单位
free -g                  # -g: 以 GiB 为单位 (会截断小数, 不推荐)
free -k                  # -k: 以 KiB 为单位 (默认)
free -b                  # -b: 以字节 (Bytes) 为单位
free --si                # --si: 以 1000 为基数 (而非 1024)
free -t                  # -t: 在末行显示 total (物理内存 + swap 的总计)
free -s 2                # -s: 每 2 秒刷新一次
free -c 5                # -c: 刷新 5 次后退出
free -w                  # -w: 宽输出格式 (分离显示 buffers 和 cache)
free -l                  # -l: 显示高低内存统计 (32 位系统有意义)
```

```
# free -h -w 输出解析:
#               total        used        free      shared     buffers       cache   available
# Mem:           15Gi        8.6Gi       2.3Gi       356Mi       229Mi       4.7Gi       6.5Gi
# Swap:         4.0Gi       201Mi       3.8Gi
#
# total     - 物理内存总量
# used      - 已使用 (= total - free - buffers - cache)
# free      - 完全空闲的内存
# shared    - tmpfs 等共享内存使用量
# buffers   - 块设备 I/O 缓冲 (buffer cache)
# cache     - 文件系统页缓存 (page cache) + slab 缓存
# available - 应用程序实际可用内存 (= free + 可被回收的 buffers/cache)
#             这是判断内存是否不足的关键指标, 而非 free 列
```

---

### 6.5 sar - 系统活动报告

`sar` (System Activity Reporter) 是 `sysstat` 套件中功能最强大的工具, 支持实时采集和历史数据查询。

```bash
# sar 需要先启用数据收集服务
sudo systemctl enable --now sysstat     # 启用 sysstat 定时采集

# --- CPU 统计 ---
sar -u 1 5               # 每秒采集 CPU 使用率, 共 5 次
sar -u ALL 1 5           # ALL: 显示每个 CPU 核心的详情
sar -q 1 5               # -q: 显示运行队列长度和负载 (r, runq-sz, plist-sz, ldavg)

# --- 内存统计 ---
sar -r 1 5               # -r: 内存使用率统计
sar -R 1 5               # -R: 内存页统计 (页分配/释放/缓存)
sar -B 1 5               # -B: 页面换入换出统计 (paging)
sar -W 1 5               # -W: swap 换入换出统计

# --- I/O 统计 ---
sar -b 1 5               # -b: 块 I/O 统计 (tps, rtps, wtps)
sar -d 1 5               # -d: 每个磁盘设备的详细 I/O 统计
sar -d -p 1 5            # -p: 使用设备名 (而非设备号)

# --- 网络统计 ---
sar -n DEV 1 5           # -n DEV: 网络接口流量统计
sar -n EDEV 1 5          # -n EDEV: 网络接口错误统计
sar -n TCP 1 5           # -n TCP: TCP 连接统计
sar -n UDP 1 5           # -n UDP: UDP 统计
sar -n SOCK 1 5          # -n SOCK: 套接字统计

# --- 进程统计 ---
sar -v 1 5               # -v: inode/文件/其他内核表使用情况
sar -w 1 5               # -w: 进程创建和上下文切换统计

# --- 历史数据查询 ---
sar -u -f /var/log/sysstat/sa10        # 读取 10 号的历史数据
sar -u -f /var/log/sysstat/sa10 -s 09:00:00 -e 10:00:00   # 指定时间范围
sar -u 1 -o /tmp/cpu_data.bin 60       # -o: 将采集数据保存为二进制文件

# --- 综合输出 ---
sar -A 1 5               # -A: 输出所有统计类型 (极详细)
```

---

### 6.6 nice / renice - 优先级调度

#### Nice 值与优先级的数学关系

Linux 调度器使用两个优先级概念:

**Nice 值 (Niceness)**: 用户可控的调度提示值, 范围 $[-20, 19]$, **越小优先级越高**。

**优先级 PR (Priority)**: 调度器实际使用的优先级, 计算公式:

$$PR = 20 + NI$$

其中 $NI$ 为 Nice 值。因此:

$$PR_{\min} = 20 + (-20) = 0 \quad \text{(最高优先级)}$$
$$PR_{\text{default}} = 20 + 0 = 20 \quad \text{(默认优先级)}$$
$$PR_{\max} = 20 + 19 = 39 \quad \text{(最低优先级)}$$

对于实时进程 (Real-time), `top` 中显示 `rt`, 对应内核实时优先级范围 $[0, 99]$ (内核内部使用负值)。

```bash
# --- nice: 以指定 nice 值启动进程 ---
nice                     # 不带参数: 显示当前 shell 的 nice 值 (通常为 0)
nice -n 10 ./my_script.sh        # -n: 以 nice 值 10 启动 (降低优先级)
nice -n -10 ./critical_task      # nice 值 -10 (提高优先级, 需 root 或 CAP_SYS_NICE)
nice -n 19 find / -name "*.bak"  # 以最低优先级运行磁盘扫描 (避免影响系统)

# 等效写法 (旧语法, 不推荐):
nice --19 ./critical_task        # 双连字符形式

# nice 权限规则:
# 普通用户: 只能设置 nice 值为 0~19 (只能降低优先级)
# root 或具有 CAP_SYS_NICE 权限: 可设置任意 nice 值 (-20~19)

# 查看进程的 nice 值
ps -eo pid,ni,pri,comm -p $$     # NI=nice值, PRI=内核优先级 (= 39 - PR, 注意 ps 使用不同计算)
```

```bash
# --- renice: 修改运行中进程的 nice 值 ---
renice -n 5 -p 1234              # 将 PID 1234 的 nice 值设为 5
renice -n -5 -p 1234             # 将 nice 值设为 -5 (需 root)
renice +10 1234                  # 旧语法: 直接指定 nice 值 (等同于 -n 10)

renice -n 10 -g 5678             # -g: 对整个进程组设置 nice 值
renice -n 15 -u www-data         # -u: 对指定用户的所有进程设置 nice 值

# 在 top 中动态 renice:
# 按 r 键, 输入 PID, 再输入新 nice 值

# 使用 taskset 设置 CPU 亲和性 (CPU Affinity), 与 nice 互补的调度控制
taskset -c 0,1 ./cpu_bound_task  # 将任务限制在 CPU 0 和 1 上运行
taskset -c 0 -p 1234             # 修改运行中进程 (PID 1234) 的 CPU 亲和性
taskset -p 1234                  # 查看 PID 1234 的 CPU 亲和性 (十六进制掩码)

# 使用 cgroups 进行更精细的资源控制 (现代方式)
# 设置进程组的 CPU 权重 (通过 systemd slice):
systemd-run --scope -p CPUWeight=50 ./my_task   # 设置 CPU 权重为 50 (默认 100)
```

---

## 7. 多维度对比表格

### ps aux vs ps -ef (BSD 风格 vs 标准 Unix 风格)

| 对比项 | `ps aux` (BSD 风格) | `ps -ef` (标准 Unix 风格) |
|-------|-------------------|------------------------|
| 语法风格 | BSD, 无连字符 | POSIX/Unix, 带连字符 |
| 显示范围 | 所有用户的所有进程 | 所有用户的所有进程 |
| 用户字段 | `USER` (用户名) | `UID` (用户名或数字) |
| CPU 字段 | `%CPU` (浮点) | `C` (整数, CPU 占用近似值) |
| 内存字段 | `%MEM`, `VSZ`, `RSS` | `VSZ`, `RSS` (无 %MEM) |
| 进程层次 | `auxf` 可显示树形 | `-ejH` 显示层次 |
| PGID/SID | 需配合 `-o` 自定义 | `-j` 选项包含 |
| 线程显示 | `auxH` 或 `-L` | `-eLf` |
| 典型用途 | 快速全局概览 | 脚本解析、标准移植性 |
| 可移植性 | Linux/macOS/BSD | POSIX 标准, 跨平台 |

### SIGTERM vs SIGKILL (优雅终止 vs 强制终止)

| 对比项 | `SIGTERM (15)` | `SIGKILL (9)` |
|-------|---------------|--------------|
| 信号编号 | 15 | 9 |
| 可捕获/忽略 | **是** | **否** |
| 处理者 | 进程自身的信号处理函数 | 内核直接处理 |
| 进程响应 | 可执行清理: 关闭文件、提交事务、通知子进程 | 立即强制终止, 无任何清理 |
| 数据安全 | **高** (进程可保证数据一致性) | **低** (可能导致数据损坏、文件不完整) |
| 适用场景 | 标准停止服务 (`systemctl stop`) | 进程无响应时的最后手段 |
| 等待 D 状态进程 | 无效 (D 状态进程不处理信号) | **同样无效** (D 状态不可中断) |
| 推荐使用顺序 | 先发送, 等待 5~10 秒 | SIGTERM 无效后再使用 |

### Foreground vs Background vs Daemon

| 对比项 | 前台进程 (Foreground) | 后台进程 (Background) | 守护进程 (Daemon) |
|-------|---------------------|---------------------|-----------------|
| 控制终端 | 有 (`tty` 显示终端名) | 有 (继承自 shell) | **无** (`tty` 显示 `?`) |
| 终端关闭后 | 收到 SIGHUP 终止 | 收到 SIGHUP 终止 | **不受影响** |
| shell 交互 | 阻塞 shell (占用前台) | 不阻塞 shell | 完全独立 |
| 标准输出 | 直接输出到终端 | 输出到终端 (除非重定向) | 通常写入日志文件 |
| stdin | 接收终端输入 | 无 stdin (后台不能读取) | `/dev/null` |
| 创建方式 | 直接运行命令 | 命令末尾加 `&` | `fork()+setsid()+fork()` |
| 持久性 | 最低 | 中等 (需 nohup/disown) | **最高** (系统服务) |
| Ctrl+C 影响 | **直接终止** | 无影响 | 无影响 |
| 典型示例 | `vim`, `top` | `./script.sh &` | `sshd`, `nginx`, `cron` |

### Nice 值范围与权限约束

| Nice 值 | PR (= 20 + NI) | 权限要求 | 调度效果 |
|---------|---------------|---------|---------|
| -20 | 0 | root / CAP_SYS_NICE | 最高用户态优先级 |
| -10 | 10 | root / CAP_SYS_NICE | 高优先级 |
| 0 | 20 | 所有用户 (默认) | 标准优先级 |
| 10 | 30 | 所有用户 (只能增大) | 低优先级 |
| 19 | 39 | 所有用户 | 最低优先级 (批处理任务) |
| rt (实时) | rt | root / CAP_SYS_NICE + SCHED_FIFO/RR | 绕过 CFS, 内核实时调度 |

**关键权限规则**: 普通用户可将 nice 值从低提高 (如从 0 到 10), 但**不能**降低 (如从 10 到 0) - 这防止了普通用户通过自我提权抢占 CPU 资源。

---

## 8. 附录: 本章技术溯源归纳

### 8.1 进程相关系统调用

| 系统调用 | 函数签名 (简化) | 功能描述 | 关键行为 |
|---------|--------------|---------|---------|
| `fork` | `pid_t fork(void)` | 创建子进程 (写时复制) | 父进程返回子 PID, 子进程返回 0 |
| `vfork` | `pid_t vfork(void)` | 轻量 fork (共享地址空间) | 父进程阻塞, 直到子进程 exec/exit |
| `clone` | `int clone(fn, stack, flags, arg, ...)` | 通用进程/线程创建原语 | `fork`/`pthread_create` 的底层实现 |
| `execve` | `int execve(path, argv[], envp[])` | 替换当前进程镜像 | 不返回 (成功时), 替换代码段/数据段 |
| `execvp` | `int execvp(file, argv[])` | execve 的封装 (PATH 搜索) | 自动在 PATH 中搜索可执行文件 |
| `waitpid` | `pid_t waitpid(pid, status, opts)` | 等待子进程状态变化 | 回收僵尸进程, 获取退出状态 |
| `wait4` | `pid_t wait4(pid, status, opts, rusage)` | waitpid 的扩展 | 额外返回资源使用统计 |
| `getpid` | `pid_t getpid(void)` | 获取当前进程 PID | 系统调用开销极低 (有 vDSO 优化) |
| `getppid` | `pid_t getppid(void)` | 获取父进程 PID | - |
| `getpgid` | `pid_t getpgid(pid)` | 获取进程组 ID | `getpgrp()` 是 getpgid(0) 的别名 |
| `setpgid` | `int setpgid(pid, pgid)` | 设置进程组 ID | 用于实现作业控制 |
| `setsid` | `pid_t setsid(void)` | 创建新会话 | 调用进程成为会话领导者, 脱离控制终端 |
| `kill` | `int kill(pid, sig)` | 向进程/进程组发送信号 | pid=0 发给进程组, pid=-1 发给所有进程 |
| `signal` | `sighandler_t signal(sig, handler)` | 注册简单信号处理函数 | 历史遗留, 推荐使用 sigaction |
| `sigaction` | `int sigaction(sig, act, oldact)` | 注册信号处理 (POSIX) | 提供更多控制: 信号掩码、标志等 |
| `prctl` | `int prctl(op, arg2, ...)` | 进程控制操作 | 设置进程名称、dumpable、subreaper 等 |
| `exit` | `void exit(status)` | 进程退出 (用户态清理) | 调用 atexit 回调, 关闭 stdio 流 |
| `_exit` | `void _exit(status)` | 进程退出 (直接系统调用) | 不调用 atexit, 不刷新 stdio |

```bash
# 用 strace 查看一个进程的系统调用实例
strace -e trace=process ls /tmp 2>&1 | grep -E "^(execve|clone|fork|wait)"
# 输出展示了 shell 如何通过系统调用链创建子进程
```

---

### 8.2 进程状态缩写表

```bash
# 查看当前系统中各状态进程的数量分布
ps -eo stat | grep -oP '^.' | sort | uniq -c | sort -rn
```

| 状态码 | 完整名称 | 内核宏 | 描述 | 典型原因 |
|-------|---------|--------|------|---------|
| `R` | Running | `TASK_RUNNING` | 正在运行或在就绪队列 (runqueue) 中等待 CPU | CPU 密集型任务 |
| `S` | Sleeping (interruptible) | `TASK_INTERRUPTIBLE` | 可中断睡眠, 等待事件 (可被信号唤醒) | 等待 I/O、timer、锁 (最常见) |
| `D` | Disk sleep (uninterruptible) | `TASK_UNINTERRUPTIBLE` | 不可中断睡眠, 通常等待磁盘 I/O | NFS、块设备等待; **高 D 状态 = I/O 瓶颈** |
| `Z` | Zombie | `EXIT_ZOMBIE` | 已退出但未被父进程回收 | 父进程未调用 wait() |
| `T` | Stopped | `TASK_STOPPED` | 被信号暂停 (SIGSTOP/SIGTSTP) | Ctrl+Z, 调试断点, 作业控制 |
| `t` | Tracing stop | `TASK_TRACED` | 被调试器 (ptrace) 暂停 | gdb 断点 |
| `I` | Idle | `TASK_IDLE` | 空闲内核线程 (不计入负载) | 内核线程无任务时 |
| `X` | Dead | `EXIT_DEAD` | 进程正在被销毁 (极短暂, 几乎不可见) | 调用 do_exit() 过程中 |
| `W` | Waking / Paging | (历史) | 早期内核使用; 现代内核中已弃用 | 旧版内核换页 |

**附加状态修饰符** (跟随在主状态码后):

| 修饰符 | 含义 |
|-------|------|
| `<` | 高优先级 (nice 值为负) |
| `N` | 低优先级 (nice 值为正) |
| `L` | 有锁定 (locked) 的内存页 (实时进程、I/O 驱动) |
| `s` | 会话领导者 (Session Leader) |
| `l` | 多线程进程 (含多个 LWP) |
| `+` | 在前台进程组中 (前台作业) |

```bash
# 示例: 解读 ps aux 中的 STAT 列
ps aux | awk 'NR==1 || $8 ~ /[^Ss]/ {print $0}' | head -20
# STAT = Ssl+ 解读:
#   S  = 可中断睡眠
#   s  = 会话领导者
#   l  = 多线程
#   +  = 前台进程组
```

---

### 8.3 OOM Killer 机制与分数查看器

OOM Killer 触发逻辑

当内核内存分配器 (Memory Allocator) 无法满足内存请求, 且:

1. 所有可回收的缓存 (page cache, slab cache) 已被回收。
2. swap 空间已满或未配置。
3. 内存超量提交 (overcommit) 已达上限。

内核的 **OOM Killer (Out-of-Memory Killer)** 会选择一个"分数最高"的进程杀死, 以释放内存。

**OOM 分数计算** (`/proc/[pid]/oom_score`):

基础分数主要基于进程的物理内存占用比例, 经过以下调整:

$$\text{oom\_score} = \text{基础分} \times \text{调整因子}(\text{oom\_score\_adj})$$

`/proc/[pid]/oom_score_adj`: 范围 $[-1000, 1000]$:
- `-1000`: 完全豁免 OOM 杀死 (系统关键进程使用)
- `0`: 默认, 不调整
- `1000`: 永远优先被杀死

```bash
#!/bin/bash
# OOM 分数查看器: 列出所有进程的 OOM 分数, 按风险排序

echo "========================================"
echo " OOM Killer 风险评估报告"
printf "%-8s %-8s %-8s %-30s\n" "PID" "OOM分数" "OOM调整" "进程名"
echo "========================================"

# 遍历 /proc 下所有数字目录 (即所有进程)
for pid_dir in /proc/[0-9]*; do
    pid=$(basename "$pid_dir")

    # 读取 oom_score (被杀死的概率分数, 越高越危险)
    oom_score_file="$pid_dir/oom_score"
    oom_adj_file="$pid_dir/oom_score_adj"
    comm_file="$pid_dir/comm"

    # 检查文件是否存在 (进程可能已退出)
    [[ -r "$oom_score_file" ]] || continue
    [[ -r "$oom_adj_file" ]] || continue
    [[ -r "$comm_file" ]] || continue

    oom_score=$(cat "$oom_score_file" 2>/dev/null)
    oom_adj=$(cat "$oom_adj_file" 2>/dev/null)
    comm=$(cat "$comm_file" 2>/dev/null)

    # 只显示 oom_score > 0 的进程
    [[ "$oom_score" -gt 0 ]] 2>/dev/null || continue

    printf "%-8s %-8s %-8s %-30s\n" "$pid" "$oom_score" "$oom_adj" "$comm"

done | sort -k2 -rn | head -20   # 按 OOM 分数降序排列, 显示 TOP 20

echo ""
echo "提示: OOM 分数越高, 在内存耗尽时越优先被内核杀死。"
echo "      oom_score_adj = -1000 表示该进程被系统保护, 永不被 OOM Killer 选中。"
```

```bash
# 运行 OOM 分数查看器
bash /tmp/oom_viewer.sh    # (需将上述脚本保存到 /tmp/oom_viewer.sh)

# 手动查看单个进程的 OOM 信息
PID=1                                           # 以 systemd(PID=1) 为例
echo "进程: $(cat /proc/$PID/comm)"
echo "OOM Score: $(cat /proc/$PID/oom_score)"
echo "OOM Adj:   $(cat /proc/$PID/oom_score_adj)"
# systemd 的 oom_score_adj 通常为 -1000 (完全保护)

# 修改进程的 OOM 优先级 (需 root)
echo -500 | sudo tee /proc/<PID>/oom_score_adj   # 降低被杀概率
echo 500  | sudo tee /proc/<PID>/oom_score_adj   # 提高被杀概率 (用于低优先级后台任务)

# 查看 OOM Killer 历史日志
dmesg | grep -i "oom\|killed process" | tail -20
journalctl -k | grep -i "oom\|out of memory" | tail -20

# 查看内核 OOM 相关参数
cat /proc/sys/vm/overcommit_memory       # 0=启发式, 1=总是允许, 2=拒绝超量
cat /proc/sys/vm/overcommit_ratio        # overcommit_memory=2 时的超量比例 (%)
cat /proc/sys/vm/oom_kill_allocating_task  # 1=优先杀死触发 OOM 的进程本身
cat /proc/sys/vm/panic_on_oom            # 1=OOM 时直接触发内核 panic (生产环境慎用)
```

**> Security/Safety Note**:
- 不要轻易对生产环境进程设置 `oom_score_adj = -1000`, 这会在 OOM 时保护该进程, 但可能导致其他关键服务被杀死。仅对真正不可或缺的进程 (如数据库主进程) 使用轻度保护 (如 -200~-500)。
- `SIGKILL` 无法终止处于 `D` 状态 (不可中断睡眠) 的进程, 在这种情况下, 通常需要等待 I/O 完成或重启系统。
- 在脚本中使用 `kill -9` 之前, 务必先尝试 `SIGTERM` 并等待几秒, 给进程清理的机会。强制终止可能导致数据库损坏、临时文件残留、套接字资源泄漏等问题。
- `trap` 注册的信号处理函数需避免调用非异步信号安全 (async-signal-safe) 的函数, 以防止死锁和竞态条件。在 C 程序中, 只有 POSIX 定义的异步信号安全函数可以在信号处理函数中安全调用。
