# 第十二章：时空的裂缝 —— 信号处理机制与 ucontext 核心实战

**适用环境**: Native Linux, x86-64 (AMD64), Intel Syntax Assembly, glibc 2.17+

---

## 目录

1. [信号 (Signal) 的物理本质：内核驱动的强制跳转](#121)
2. [信号处理函数的汇编规约与重入危机](#122)
3. [ucontext 核心：用户态的瞬移引擎与数据结构](#123)
4. [协作式多任务：协程的底层实现原理](#124)
5. [综合实战：构建工业级汇编协程调度器](#125)

---

## 前置知识检查 (Prerequisite Knowledge Check)

在进入正文之前，本章假设读者已掌握以下知识点。如有欠缺，请先补齐。

| 知识点 | 核心要求 |
|--------|----------|
| x86-64 调用约定 (Calling Convention) | RDI/RSI/RDX/RCX/R8/R9 为参数寄存器, RAX 为返回值寄存器, RSP 16 字节对齐 |
| 栈帧结构 (Stack Frame) | PUSH/POP 的物理含义, RBP 与 RSP 的关系, 返回地址在栈中的位置 |
| 系统调用 (System Call) | SYSCALL 指令的执行流, Ring 3 -> Ring 0 -> Ring 3 的模式切换 |
| 内存布局 (Memory Layout) | 代码段/数据段/堆/栈的虚拟地址空间排布 |
| 寄存器文件 (Register File) | 16 个通用寄存器, RFLAGS, RIP 的物理含义 |

**关键认知断层补齐**: 多数教程描述信号时使用"程序被暂停然后恢复"这一模糊表述。实际情况是: 内核在用户栈的 RSP 下方写入一块精确的二进制数据结构, 强行修改两个硬件寄存器 RSP 和 RIP 的值, 使 CPU 从 Ring 0 返回 Ring 3 时落入完全不同的地址。原始执行流的所有 CPU 状态 (16 个通用寄存器 + RFLAGS + RIP + 浮点单元状态) 被封存在那块二进制数据结构中。本章将以字节偏移量为单位还原这一过程。

---

<a name="121"></a>
## 12.1 信号 (Signal) 的物理本质：内核驱动的强制跳转

### 12.1.1 信号的异步性劫持机制

信号 (Signal) 是 POSIX 标准定义的进程间异步通知机制。"异步 (Asynchronous)" 意味着: 信号可以在目标进程执行任意一条用户态指令的间隙抵达, 且目标进程无法预测这一时刻。

**信号的物理传递路径**如下:

```
[硬件中断 / 另一进程发送 / 内核检测到异常]
        |
        v
内核将信号记录到目标进程的 task_struct.pending 位图 (sigpending)
        |
        v
当目标进程从 Ring 0 (内核态) 返回 Ring 3 (用户态) 时,
do_signal() 被调用, 检查 pending 位图
        |
        v
若存在待处理信号且未被屏蔽, 内核执行 handle_signal()
        |
        v
内核在用户栈上构造 rt_sigframe, 修改 RSP 和 RIP
        |
        v
iret / sysretq 将 CPU 控制权交回 Ring 3, 但此时落点已变为信号处理函数
```

**为什么跳转是"不可预测的"**: 内核只能在 Ring 3 -> Ring 0 -> Ring 3 的边界上注入信号 (例如系统调用返回时, 或时钟中断处理完毕时)。这意味着信号的实际生效点可能滞后于信号的产生时刻, 但对用户态程序而言, 跳转在任意两条指令之间都可能发生。

### 12.1.2 信号栈帧篡改 (Signal Frame Hijacking) 的物理过程

这是本章最核心的概念。当内核决定将信号投递给用户态进程时, 它不是简单地"通知"程序, 而是直接手术级别地修改用户态的栈和寄存器。

#### 12.1.2.1 rt_sigframe 结构体的内存布局

内核在用户栈上压入的结构体名为 `rt_sigframe` (定义于 `arch/x86/include/asm/sigframe.h`)。其布局如下:

```c
// 内核源码中的 rt_sigframe (x86-64)
// 此结构体由内核写入用户栈, 用户态程序通过 ucontext_t 访问其中字段
struct rt_sigframe {
    char __user *pretcode;    // 偏移 0:  返回地址, 指向 vDSO 中的跳板代码 (8 字节)
    struct ucontext uc;       // 偏移 8:  完整的用户态上下文快照 (见下节详述)
    struct siginfo info;      // 偏移 8+sizeof(ucontext): 信号附加信息
    // 尾部可能有 FPU 扩展状态区域 (_fpstate)
};
```

`pretcode` 字段存储的是信号处理函数的"返回地址"。当信号处理函数执行完毕, 执行 `ret` 指令时, CPU 弹出栈顶的 `pretcode` 并跳转到该地址。该地址不是用户代码, 而是 vDSO 映射区域中的一段特殊代码 (`__kernel_rt_sigreturn`)。

#### 12.1.2.2 内核篡改 RSP 和 RIP 的精确步骤

以下是 `setup_rt_frame()` (内核函数) 的逻辑步骤, 以伪代码和注释呈现:

```c
// 内核伪代码 (handle_signal -> setup_rt_frame 的逻辑)
void setup_rt_frame(int sig, struct ksignal *ksig, sigset_t *set,
                    struct pt_regs *regs)
{
    // 第 1 步: 确定信号栈的位置
    // 如果用户注册了 sigaltstack, 使用独立栈; 否则在当前用户栈 RSP 下方预留空间
    unsigned long sp = regs->sp;  // 当前用户态 RSP 的值

    // 第 2 步: 在用户栈上分配 rt_sigframe 空间 (栈向低地址增长)
    sp -= sizeof(struct rt_sigframe);
    sp = (sp & ~0xFUL) - 8;   // 对齐到 16 字节边界, 再减 8 (模拟 call 指令的效果)

    struct rt_sigframe __user *frame = (struct rt_sigframe __user *)sp;

    // 第 3 步: 将所有寄存器快照写入 frame->uc.uc_mcontext
    // regs 是指向被中断时 CPU 寄存器状态的内核结构体
    copy_to_user(&frame->uc.uc_mcontext.gregs[REG_RIP], &regs->ip, 8);
    copy_to_user(&frame->uc.uc_mcontext.gregs[REG_RSP], &regs->sp, 8);
    copy_to_user(&frame->uc.uc_mcontext.gregs[REG_RAX], &regs->ax, 8);
    // ... (所有 16 个通用寄存器 + RFLAGS 均被保存)

    // 第 4 步: 将 vDSO 跳板地址写入 frame->pretcode
    // __kernel_rt_sigreturn 是 vDSO 中的函数地址
    put_user(VDSO_SYMBOL(current->mm->context.vdso, "__kernel_rt_sigreturn"),
             &frame->pretcode);

    // 第 5 步: 【关键篡改】修改内核保存的用户态寄存器快照
    // 当 sysretq/iret 执行时, CPU 从内核的 pt_regs 恢复寄存器
    regs->sp = (unsigned long)frame;  // RSP 指向 rt_sigframe 的起始地址
    regs->ip = (unsigned long)ksig->ka.sa.sa_handler;  // RIP 指向信号处理函数

    // 第 6 步: 设置信号处理函数的参数 (x86-64 调用约定)
    regs->di = sig;                        // RDI = 信号编号 (第 1 参数)
    regs->si = (unsigned long)&frame->info; // RSI = siginfo_t* (第 2 参数)
    regs->dx = (unsigned long)&frame->uc;  // RDX = ucontext_t* (第 3 参数)
}
```

**篡改的物理效果**: `sysretq` 执行后, CPU 从内核保存的 `pt_regs` 结构中恢复寄存器。由于内核已将 `pt_regs.sp` 和 `pt_regs.ip` 分别改为 `frame` 和 `sa_handler`, CPU 在回到 Ring 3 的瞬间, RSP 和 RIP 已经指向全新的位置。原始执行流的所有上下文被封存在 `frame->uc` 中。

下图展示了篡改前后用户栈的状态变化:

```
篡改前 (信号到达时的用户栈):
高地址
+---------------------------+
|  用户程序的局部变量        |
+---------------------------+
|  函数返回地址              |
+---------------------------+  <-- RSP (被中断时的值, 设为 0x7ffc_1234_5678)
|  (栈增长方向: 向低地址)    |
低地址

篡改后 (内核压入 rt_sigframe 并修改 RSP):
高地址
+---------------------------+
|  用户程序的局部变量        |
+---------------------------+
|  函数返回地址              |
+---------------------------+  <-- 原始 RSP = 0x7ffc_1234_5678
|  rt_sigframe.info         |  (siginfo_t, ~128 字节)
+---------------------------+
|  rt_sigframe.uc           |  (ucontext_t, ~936 字节)
|    uc_mcontext.gregs[]    |  <-- 原始 RIP/RSP/RAX... 保存于此
|    uc_sigmask             |
|    _fpstate               |
+---------------------------+
|  rt_sigframe.pretcode     |  <-- 内容 = vDSO 跳板地址
+---------------------------+  <-- 新 RSP (frame 指针, 被写入 pt_regs.sp)
低地址

新 RIP = sa_handler (信号处理函数地址)
新 RDI = 信号编号, 新 RSI = &frame->info, 新 RDX = &frame->uc
```

### 12.1.3 vDSO 信号跳板 (Signal Trampoline) 的物理来源

**认知断层补齐**: 很多资料提到"信号处理完毕后调用 `rt_sigreturn`", 但从未解释这条系统调用是如何被触发的。用户编写的信号处理函数并没有在末尾调用 `rt_sigreturn`, 那么这条调用从何而来?

答案是: `pretcode` 字段。

当信号处理函数执行 `ret` 指令时, CPU 从栈顶弹出 8 字节并跳转到该地址。`rt_sigframe.pretcode` 中存储的是 vDSO (Virtual Dynamic Shared Object, 虚拟动态共享对象) 区域中 `__kernel_rt_sigreturn` 符号的地址。

**vDSO 中的跳板代码** (反汇编结果):

```asm
; vDSO 内存映射区域 (通常位于 0x7fff...xxxx)
; 函数名: __kernel_rt_sigreturn
__kernel_rt_sigreturn:
    ; 操作意图: 触发 rt_sigreturn 系统调用
    ; 上下文切换的物理影响: 内核读取栈上的 rt_sigframe, 恢复原始 CPU 状态
    ; 寄存器状态: EAX 被设为系统调用号 15
    mov     eax, 15          ; __NR_rt_sigreturn = 15 (x86-64 系统调用号)
    syscall                  ; 进入 Ring 0, 调用 sys_rt_sigreturn()
    ; 此处永远不会执行到 (内核直接恢复原始 RIP, 不会返回这里)
```

**`sys_rt_sigreturn` 的物理恢复过程**:

```c
// 内核 sys_rt_sigreturn 逻辑
long sys_rt_sigreturn(void)
{
    struct pt_regs *regs = current_pt_regs();
    // 第 1 步: 从用户栈读取 rt_sigframe 地址
    // 此时 RSP 仍然指向 rt_sigframe (pretcode 被弹出后, RSP += 8)
    struct rt_sigframe __user *frame =
        (struct rt_sigframe __user *)(regs->sp - 8);

    // 第 2 步: 从 frame->uc.uc_mcontext 读取原始寄存器值
    // 并写回 pt_regs (CPU 从 Ring 0 返回时将从 pt_regs 恢复)
    restore_sigcontext(regs, &frame->uc.uc_mcontext, &ax);

    // 第 3 步: 恢复信号掩码 (Signal Mask)
    set_current_blocked(&frame->uc.uc_sigmask);

    // 第 4 步: sysretq 执行, CPU 恢复原始 RIP/RSP/RAX...
    // 程序回到被中断的指令继续执行
}
```

**为什么使用 vDSO 而不是在栈上直接写入指令?**

早期 Linux (2.6 以前) 确实在栈上直接写入了 `mov eax, 15; syscall` 这两条指令, 然后将 `pretcode` 指向栈上的这段代码。但现代操作系统启用了 `NX (No-Execute)` 位, 用户栈被标记为不可执行 (Non-Executable)。内核因此改为将跳板代码放在 vDSO 中 —— 这是一段内核提供的, 映射到每个进程地址空间的, 可执行的共享内存区域。

查看 vDSO 映射位置:
```
$ cat /proc/self/maps | grep vdso
7ffcd8bfd000-7ffcd8bff000 r-xp 00000000 00:00 0    [vdso]
```

---

<a name="122"></a>
## 12.2 信号处理函数的汇编规约与重入危机

### 12.2.1 信号处理函数内部的寄存器脆弱性

**认知断层补齐**: 初学者经常认为"信号处理函数执行完毕后, 寄存器会自动恢复"。这是错误的。

当信号处理函数开始执行时, CPU 寄存器中持有的值是:
- **RDI, RSI, RDX**: 由内核设置的参数 (信号编号, siginfo 指针, ucontext 指针)
- **RAX, RCX, R8-R11**: 未定义 (内核不保证这些寄存器的值)
- **RBX, RBP, R12-R15**: 由 C 编译器的调用约定保护 (如果处理函数是 C 函数)
- **RFLAGS**: 未定义 (被中断时的瞬时标志位, 不受保护)

原始执行流被中断时的寄存器状态**全部保存在** `rt_sigframe.uc.uc_mcontext.gregs[]` 数组中, 不在当前 CPU 寄存器中。

```c
// 演示: 在信号处理函数中访问"被中断时"的原始寄存器值
#include <signal.h>
#include <ucontext.h>
#include <stdio.h>

// sigaction 注册的信号处理函数必须具备此签名 (SA_SIGINFO 标志)
// 操作意图: 读取被中断时的原始 RIP 和 RAX 值
void handler(int sig, siginfo_t *info, void *ucontext_ptr)
{
    ucontext_t *uc = (ucontext_t *)ucontext_ptr;

    // uc_mcontext.gregs 是 gregset_t (long long [23] 数组)
    // 通过宏索引访问特定寄存器快照
    printf("被中断时的 RIP = 0x%llx\n",
           (unsigned long long)uc->uc_mcontext.gregs[REG_RIP]);
    printf("被中断时的 RAX = 0x%llx\n",
           (unsigned long long)uc->uc_mcontext.gregs[REG_RAX]);
    printf("被中断时的 RSP = 0x%llx\n",
           (unsigned long long)uc->uc_mcontext.gregs[REG_RSP]);
    printf("被中断时的 RFLAGS = 0x%llx\n",
           (unsigned long long)uc->uc_mcontext.gregs[REG_EFL]);
}
```

**直接修改被中断时的 RIP**: 通过修改 `uc->uc_mcontext.gregs[REG_RIP]`, 可以改变信号处理完毕后程序恢复执行的位置。这是实现用户态断点、错误恢复、以及某些 JIT 编译器的核心机制。

```c
// 操作意图: 修改 RIP 使程序跳过导致 SIGFPE 的除零指令
// 上下文切换的物理影响: rt_sigreturn 恢复时将使用被篡改的 RIP 值
void sigfpe_handler(int sig, siginfo_t *info, void *uctx)
{
    ucontext_t *uc = (ucontext_t *)uctx;
    // 跳过当前导致故障的指令 (向前跳 2 字节, 跳过 idiv 指令)
    uc->uc_mcontext.gregs[REG_RIP] += 2;
}
```

### 12.2.2 不可重入函数的物理内存破坏机制

**不可重入 (Non-Reentrant)** 指: 一个函数在被某个执行流调用期间, 如果被另一个执行流 (信号处理函数) 再次调用, 会导致数据损坏。

以 `malloc` 为例, 分析物理损坏过程:

```
时间线 (单 CPU, 以指令为最小粒度):

主程序执行流:
  指令 A: malloc(64) 被调用
  指令 B: ptmalloc 锁定内部链表, 修改 chunk->fd 指针
  指令 C: [信号 SIGINT 在此刻被内核注入] <-- 关键断点
           内核将 RSP 移到 rt_sigframe, RIP 移到 handler
           此时 ptmalloc 的内部链表处于"半修改"状态

  [信号处理函数开始执行]
  指令 D: handler 内部调用 printf
           printf 内部调用 malloc
           malloc 再次进入 ptmalloc
           ptmalloc 尝试读取 chunk->fd, 但该指针已被指令 B 部分修改
           -> 读取到无效地址 -> SIGSEGV (段错误) 或 堆数据静默损坏
```

**结论**: 信号处理函数只能调用 **异步信号安全 (Async-Signal-Safe)** 函数。POSIX 规定的 async-signal-safe 函数列表包括: `write()`, `read()`, `_exit()`, `signal()`, `kill()`, `sigprocmask()` 等。`malloc`, `printf`, `fprintf` 均不在列表中。

**汇编层面的安全写法** —— 使用 `write` 系统调用直接输出而非 `printf`:

```asm
; Intel Syntax, x86-64
; 操作意图: 在信号处理函数中安全输出字符串, 不使用 stdio 缓冲区
; 上下文切换的物理影响: 直接系统调用不经过 glibc 的非 async-signal-safe 路径
; 寄存器状态: 遵循 x86-64 系统调用约定 (RAX=syscall号, RDI/RSI/RDX=参数)

section .data
    msg     db "Signal received!", 10   ; 10 = newline
    msg_len equ $ - msg

section .text
signal_handler_asm:
    ; 保存被调用者保存寄存器 (callee-saved)
    push    rbx
    push    rbp

    ; sys_write(fd=1, buf=msg, count=msg_len)
    mov     rax, 1              ; __NR_write = 1
    mov     rdi, 1              ; fd = STDOUT_FILENO
    lea     rsi, [rel msg]      ; buf = &msg (RIP-relative addressing)
    mov     rdx, msg_len        ; count
    syscall

    pop     rbp
    pop     rbx
    ret                         ; 返回到 pretcode (vDSO 跳板)
```

### 12.2.3 sigaltstack 与双重故障 (Double Fault) 防御

**场景**: 程序因栈溢出 (Stack Overflow) 触发 `SIGSEGV`。

**问题**: 栈溢出时, 用户栈已满, RSP 指向无效内存。内核试图在用户栈上压入 `rt_sigframe` (约 936 字节), 但该内存区域不可写 -> 内核自身触发页错误 -> 无法恢复 -> 进程被强制终止, 甚至不执行信号处理函数。

**解决方案**: 使用 `sigaltstack` 注册独立的信号处理栈。

```c
// 操作意图: 为 SIGSEGV 信号注册独立的处理栈
// 上下文切换的物理影响: 内核将 rt_sigframe 压入 altstack 而非主栈
// 寄存器状态: altstack 激活后, RSP 将指向 altstack 区域内

#include <signal.h>
#include <stdlib.h>

#define ALT_STACK_SIZE (64 * 1024)  // 64 KB 独立信号栈

void setup_signal_stack(void)
{
    // 第 1 步: 分配独立栈空间
    // 注意: 此处必须使用 mmap 或 malloc, 不能使用局部变量 (会和主栈冲突)
    void *alt_stack_mem = malloc(ALT_STACK_SIZE);

    // 第 2 步: 注册独立信号栈
    stack_t ss = {
        .ss_sp    = alt_stack_mem,  // 栈空间起始地址
        .ss_size  = ALT_STACK_SIZE, // 栈空间大小
        .ss_flags = 0               // 0 = 激活; SS_DISABLE = 禁用
    };
    sigaltstack(&ss, NULL);

    // 第 3 步: 注册信号处理函数, 必须设置 SA_ONSTACK 标志
    struct sigaction sa = {
        .sa_sigaction = my_segv_handler,
        .sa_flags     = SA_SIGINFO | SA_ONSTACK  // SA_ONSTACK: 使用 altstack
    };
    sigemptyset(&sa.sa_mask);
    sigaction(SIGSEGV, &sa, NULL);
}
```

**`SA_ONSTACK` 标志的物理影响**: 当内核的 `setup_rt_frame()` 检测到 `SA_ONSTACK` 标志时, 它不从 `pt_regs->sp` (主栈 RSP) 计算信号帧位置, 而是从 `current->sas_ss_sp + sas_ss_size` (altstack 的顶端) 开始分配 `rt_sigframe`。这样即使主栈 RSP 无效, 信号处理也能正常执行。

**MINSIGSTKSZ 与 SIGSTKSZ 常量**:

| 常量 | 典型值 | 含义 |
|------|--------|------|
| `MINSIGSTKSZ` | 2048 字节 | 内核要求的最小 altstack 大小 (仅容纳 rt_sigframe) |
| `SIGSTKSZ` | 8192 字节 | glibc 建议的默认 altstack 大小 |
| 推荐值 | 64 KB+ | 如果处理函数内有函数调用, 需要更大空间 |

### 12.2.4 信号屏蔽位的原子操作机制

**信号掩码 (Signal Mask)** 是每个线程维护的一个 64 位位图 (`sigset_t` 在内核中为 `unsigned long`)。当某位为 1 时, 对应信号被**阻塞 (Blocked)**: 信号可以被发送到进程, 但内核不会投递 (即不修改 RSP/RIP) 直到该位被清零。

**`sigprocmask` 的物理层操作**:

```c
// sigprocmask 通过 rt_sigprocmask 系统调用修改内核中的 task_struct.blocked
// 操作意图: 在临界区期间屏蔽 SIGINT 和 SIGTERM
sigset_t mask, old_mask;
sigemptyset(&mask);
sigaddset(&mask, SIGINT);   // 在 mask 中设置第 2 位 (SIGINT = 2)
sigaddset(&mask, SIGTERM);  // 在 mask 中设置第 15 位 (SIGTERM = 15)

// SIG_BLOCK: new_blocked = old_blocked | mask
sigprocmask(SIG_BLOCK, &mask, &old_mask);  // 原子操作, 内核直接修改 task_struct.blocked

// --- 临界区: 此处 SIGINT/SIGTERM 不会被投递 ---
critical_section();

// 恢复原始掩码
sigprocmask(SIG_SETMASK, &old_mask, NULL);
```

**内核在执行信号处理函数时自动设置掩码**: `setup_rt_frame()` 在压入 `rt_sigframe` 时, 还会将 `sigaction.sa_mask | {当前信号}` 写入 `task_struct.blocked`。这意味着:

1. 信号处理函数执行期间, 同一信号不会再次被投递 (防止递归式栈塌陷)。
2. `sa_mask` 中指定的其他信号也会被临时屏蔽。
3. `sys_rt_sigreturn` 执行时, 内核从 `rt_sigframe.uc.uc_sigmask` 恢复原始掩码。

---

<a name="123"></a>
## 12.3 ucontext 核心：用户态的"瞬移"引擎与数据结构

### 12.3.1 ucontext_t 二进制解剖 (精确到字节偏移)

`ucontext_t` 是整个协程和信号恢复机制的核心数据结构。以下是在 x86-64 Linux (glibc) 上的精确内存布局:

```c
// /usr/include/sys/ucontext.h (x86-64 Linux)
typedef struct ucontext_t {
    unsigned long    uc_flags;      // 偏移 0,   大小 8 字节
    struct ucontext_t *uc_link;     // 偏移 8,   大小 8 字节 (执行链指针)
    stack_t          uc_stack;      // 偏移 16,  大小 24 字节
    mcontext_t       uc_mcontext;   // 偏移 40,  大小 256 字节 (CPU 状态核心)
    sigset_t         uc_sigmask;    // 偏移 296, 大小 128 字节
    struct _libc_fpstate __fpregs_mem; // 偏移 424, 大小 512 字节 (FPU 状态存储区)
    unsigned long long __ssp[4];    // 偏移 936, 大小 32 字节 (Shadow Stack Pointer)
} ucontext_t;
// sizeof(ucontext_t) = 968 字节
```

**`stack_t` 子结构布局** (偏移 16):

| 字段 | 相对 uc_stack 偏移 | 绝对偏移 | 大小 | 含义 |
|------|-------------------|---------|------|------|
| `ss_sp` | 0 | 16 | 8 字节 | 信号栈/协程栈的起始地址 |
| `ss_flags` | 8 | 24 | 4 字节 | SS_ONSTACK (1) / SS_DISABLE (2) |
| (padding) | 12 | 28 | 4 字节 | 对齐填充 |
| `ss_size` | 16 | 32 | 8 字节 | 栈大小 (字节) |

#### 12.3.1.1 mcontext_t 二进制解剖 (偏移 40)

`mcontext_t` 是存储 CPU 寄存器快照的核心结构体:

```c
typedef struct {
    gregset_t       gregs;      // 偏移 40,  大小 184 字节: 通用寄存器 + 控制寄存器
    fpregset_t      fpregs;     // 偏移 224, 大小 8 字节:  指向 FPU 状态的指针
    unsigned long   __reserved1[8]; // 偏移 232, 大小 64 字节: 保留区域
} mcontext_t;
// sizeof(mcontext_t) = 256 字节 (偏移 40 ~ 295)
```

**`gregset_t` 寄存器数组 (偏移 40, 共 23 个 `long long` 元素)**:

`gregset_t` 定义为 `typedef long long greg_t; typedef greg_t gregset_t[NGREG];`, 其中 `NGREG = 23`。

| 宏名称 | 数组下标 | 绝对偏移 (from ucontext_t 起始) | 存储的寄存器 |
|--------|---------|--------------------------------|-------------|
| `REG_R8` | 0 | 40 | R8 |
| `REG_R9` | 1 | 48 | R9 |
| `REG_R10` | 2 | 56 | R10 |
| `REG_R11` | 3 | 64 | R11 |
| `REG_R12` | 4 | 72 | R12 |
| `REG_R13` | 5 | 80 | R13 |
| `REG_R14` | 6 | 88 | R14 |
| `REG_R15` | 7 | 96 | R15 |
| `REG_RDI` | 8 | 104 | RDI |
| `REG_RSI` | 9 | 112 | RSI |
| `REG_RBP` | 10 | 120 | RBP |
| `REG_RBX` | 11 | 128 | RBX |
| `REG_RDX` | 12 | 136 | RDX |
| `REG_RAX` | 13 | 144 | RAX |
| `REG_RCX` | 14 | 152 | RCX |
| `REG_RSP` | 15 | 160 | RSP |
| `REG_RIP` | 16 | 168 | RIP (程序计数器) |
| `REG_EFL` | 17 | 176 | RFLAGS (标志寄存器) |
| `REG_CSGSFS` | 18 | 184 | CS/GS/FS 段选择子 |
| `REG_ERR` | 19 | 192 | 错误码 (硬件异常时有效) |
| `REG_TRAPNO` | 20 | 200 | 陷阱号 (Trap Number) |
| `REG_OLDMASK` | 21 | 208 | 旧信号掩码 |
| `REG_CR2` | 22 | 216 | CR2 (发生页错误时的线性地址) |

**用汇编直接读取 `uc_mcontext.gregs[REG_RIP]`**:

```asm
; Intel Syntax
; 假设 RDI 持有 ucontext_t* 指针
; 操作意图: 从 ucontext_t 结构体中读取被中断时的 RIP 值
; 上下文切换的物理影响: 读取内存偏移 168 处的 8 字节
; 寄存器状态: RAX 接收结果

; REG_RIP 在 ucontext_t 中的绝对偏移 = 40 (mcontext 偏移) + 16*8 (数组偏移) = 168
mov     rax, [rdi + 168]     ; rax = uc->uc_mcontext.gregs[REG_RIP]

; REG_RSP 偏移 = 40 + 15*8 = 160
mov     rbx, [rdi + 160]     ; rbx = uc->uc_mcontext.gregs[REG_RSP]

; REG_RAX 偏移 = 40 + 13*8 = 144
mov     rcx, [rdi + 144]     ; rcx = uc->uc_mcontext.gregs[REG_RAX]
```

### 12.3.2 getcontext 的物理快照逻辑

`getcontext(ucontext_t *ucp)` 将当前 CPU 状态保存到 `ucp` 所指向的结构体中。glibc 中该函数用汇编实现 (`sysdeps/unix/sysv/linux/x86_64/getcontext.S`), 其核心逻辑如下:

```asm
; glibc getcontext 的简化版本 (Intel Syntax)
; 函数签名: int getcontext(ucontext_t *ucp)
; 参数: RDI = ucontext_t *ucp
; 操作意图: 将当前 CPU 完整状态快照到 *ucp
; 返回值: RAX = 0 (成功)

getcontext_impl:
    ; -------------------------------------------------------
    ; 第 1 步: 保存通用寄存器到 ucp->uc_mcontext.gregs
    ; mcontext_t 从 ucp+40 开始, gregs[0] 从 ucp+40 开始
    ; -------------------------------------------------------
    mov     [rdi + 40],  r8    ; gregs[REG_R8]  = R8  (偏移 40)
    mov     [rdi + 48],  r9    ; gregs[REG_R9]  = R9  (偏移 48)
    mov     [rdi + 56],  r10   ; gregs[REG_R10] = R10 (偏移 56)
    mov     [rdi + 64],  r11   ; gregs[REG_R11] = R11 (偏移 64)
    mov     [rdi + 72],  r12   ; gregs[REG_R12] = R12 (偏移 72)
    mov     [rdi + 80],  r13   ; gregs[REG_R13] = R13 (偏移 80)
    mov     [rdi + 88],  r14   ; gregs[REG_R14] = R14 (偏移 88)
    mov     [rdi + 96],  r15   ; gregs[REG_R15] = R15 (偏移 96)
    mov     [rdi + 104], rdi   ; gregs[REG_RDI] = RDI (偏移 104) [注: 保存的是参数本身]
    mov     [rdi + 112], rsi   ; gregs[REG_RSI] = RSI (偏移 112)
    mov     [rdi + 120], rbp   ; gregs[REG_RBP] = RBP (偏移 120)
    mov     [rdi + 128], rbx   ; gregs[REG_RBX] = RBX (偏移 128)
    mov     [rdi + 136], rdx   ; gregs[REG_RDX] = RDX (偏移 136)
    xor     eax, eax
    mov     [rdi + 144], rax   ; gregs[REG_RAX] = 0  (getcontext 返回 0)
    mov     [rdi + 152], rcx   ; gregs[REG_RCX] = RCX (偏移 152)

    ; -------------------------------------------------------
    ; 第 2 步: 保存 RSP
    ; 注意: 此时 RSP 指向 getcontext 的返回地址 (call 压栈后)
    ; 我们希望恢复时 RSP 处于调用者的状态, 即 RSP+8 (弹出返回地址后)
    ; -------------------------------------------------------
    lea     rax, [rsp + 8]     ; rax = 调用 getcontext 前的 RSP 值
    mov     [rdi + 160], rax   ; gregs[REG_RSP] = 调用前的 RSP (偏移 160)

    ; -------------------------------------------------------
    ; 第 3 步: 保存 RIP
    ; RIP 应该指向 getcontext 的返回地址 (即调用者的下一条指令)
    ; 栈顶 [RSP] 即为 call getcontext 压入的返回地址
    ; -------------------------------------------------------
    mov     rax, [rsp]         ; rax = 返回地址 = 调用者的下一条指令地址
    mov     [rdi + 168], rax   ; gregs[REG_RIP] = 返回地址 (偏移 168)

    ; -------------------------------------------------------
    ; 第 4 步: 保存 RFLAGS
    ; -------------------------------------------------------
    pushfq                     ; 将 RFLAGS 压栈
    pop     rax
    mov     [rdi + 176], rax   ; gregs[REG_EFL] = RFLAGS (偏移 176)

    ; -------------------------------------------------------
    ; 第 5 步: 保存 FPU 状态 (见 12.3.4 节)
    ; -------------------------------------------------------
    ; fxsave [rdi + 424]       ; 保存 FPU/SSE 状态 (512 字节, 从 __fpregs_mem 开始)
    ; 注: 实际 glibc 实现会将 fpregs 指针设置到 __fpregs_mem

    ; -------------------------------------------------------
    ; 第 6 步: 保存信号掩码
    ; -------------------------------------------------------
    ; 调用 rt_sigprocmask(SIG_BLOCK, NULL, &ucp->uc_sigmask, sizeof(sigset_t))
    ; 省略实现, 实际为系统调用

    xor     eax, eax           ; 返回值 = 0
    ret
```

**关键理解**: `getcontext` 保存的 RIP 是调用者的**返回地址** (即 `call getcontext` 的下一条指令)。因此, 当 `setcontext` 恢复此上下文时, 执行流将从 `call getcontext` 之后的那条指令继续 —— 这看起来像是 `getcontext` 被"第二次返回"了, 且返回值为 1 (由 `setcontext` 在恢复时将 `gregs[REG_RAX]` 设为 1 实现)。

### 12.3.3 setcontext 的执行流瞬间切换

`setcontext(const ucontext_t *ucp)` 将 `ucp` 中保存的 CPU 状态全部加载到物理寄存器, 从而实现执行流的"瞬间切换"。这个操作**不会返回到调用者** (除非 `ucp->uc_mcontext.gregs[REG_RIP]` 指向调用者的下一条指令)。

```asm
; glibc setcontext 的简化版本 (Intel Syntax)
; 函数签名: int setcontext(const ucontext_t *ucp)
; 参数: RDI = const ucontext_t *ucp
; 操作意图: 从 *ucp 恢复完整 CPU 状态, 跳转到保存的 RIP
; 上下文切换的物理影响: RSP 被替换, 执行流被"瞬间平移"到另一个栈上

setcontext_impl:
    ; -------------------------------------------------------
    ; 第 1 步: 先加载新 RSP (在切换栈之前完成所有准备工作)
    ; -------------------------------------------------------
    mov     rax, [rdi + 160]   ; rax = 保存的 RSP 值 (gregs[REG_RSP])

    ; -------------------------------------------------------
    ; 第 2 步: 将目标 RIP 压入新栈 (利用 ret 指令跳转)
    ; 技巧: 先调整 RSP, 在新栈上写入 RIP, 然后用 ret 加载 RIP
    ; -------------------------------------------------------
    mov     rdx, [rdi + 168]   ; rdx = 保存的 RIP 值 (gregs[REG_RIP])
    sub     rax, 8             ; 在新栈上预留 8 字节
    mov     [rax], rdx         ; 将 RIP 写入新栈顶

    ; -------------------------------------------------------
    ; 第 3 步: 恢复通用寄存器 (RDI 必须最后恢复, 因为它是参数)
    ; -------------------------------------------------------
    mov     r8,  [rdi + 40]    ; 恢复 R8
    mov     r9,  [rdi + 48]    ; 恢复 R9
    mov     r10, [rdi + 56]    ; 恢复 R10
    mov     r11, [rdi + 64]    ; 恢复 R11
    mov     r12, [rdi + 72]    ; 恢复 R12
    mov     r13, [rdi + 80]    ; 恢复 R13
    mov     r14, [rdi + 88]    ; 恢复 R14
    mov     r15, [rdi + 96]    ; 恢复 R15
    mov     rsi, [rdi + 112]   ; 恢复 RSI
    mov     rbp, [rdi + 120]   ; 恢复 RBP
    mov     rbx, [rdi + 128]   ; 恢复 RBX
    mov     rdx, [rdi + 136]   ; 恢复 RDX
    mov     rcx, [rdi + 152]   ; 恢复 RCX
    ; 注意: RAX 最后恢复, 因为我们需要它持有 setcontext 的"返回值"
    ; 当从 getcontext 的第二次"返回"时, RAX 应为 1

    ; -------------------------------------------------------
    ; 第 4 步: 切换 RSP (此后局部变量全部失效, 不可再访问旧栈)
    ; -------------------------------------------------------
    mov     rsp, rax           ; RSP = 新 RSP - 8 (指向压入的 RIP 值)

    ; -------------------------------------------------------
    ; 第 5 步: 恢复 RAX (setcontext 的"虚假返回值")
    ; -------------------------------------------------------
    mov     rax, [rdi + 144]   ; 恢复 RAX (通常 getcontext 在此处存储了 0, setcontext 会改写为 1)

    ; -------------------------------------------------------
    ; 第 6 步: 最后恢复 RDI (之后 RDI = ucp 指针失效)
    ; -------------------------------------------------------
    mov     rdi, [rdi + 104]   ; 恢复 RDI

    ; -------------------------------------------------------
    ; 第 7 步: 通过 ret 跳转到目标 RIP (无 call, 无返回地址污染)
    ; -------------------------------------------------------
    ret                        ; pop RIP from [RSP], jump to saved RIP
                               ; 此时 RSP = 新 RSP (已完成平移)
```

**物理效果图示**:

```
setcontext 执行前:
  物理 RSP = 0x7ffc_AAAA (旧栈)
  物理 RIP = setcontext 内部指令地址

setcontext 的 "mov rsp, rax" 执行后:
  物理 RSP = 0x7f00_BBBB - 8 (新栈, 顶部存有目标 RIP)
  物理 RIP = 仍在 setcontext 内部

setcontext 的 "ret" 执行后:
  物理 RSP = 0x7f00_BBBB (新 RSP, 弹出了目标 RIP)
  物理 RIP = 保存的目标地址 (例如协程函数入口, 或 getcontext 的返回点)

旧栈 (0x7ffc_AAAA 附近) 现在被完全遗弃, 直到下一次 setcontext 切换回来
```

### 12.3.4 FPU/AVX 扩展状态的沉重代价

**认知断层补齐**: 通用寄存器 (16 个, 共 128 字节) 只是 CPU 状态的一小部分。完整的浮点/向量状态包括:

| 状态区域 | 寄存器/字段 | 大小 |
|---------|------------|------|
| x87 FPU | ST0-ST7, FPU 控制字, 状态字 | ~108 字节 |
| SSE | XMM0-XMM15 (16 个 128 位寄存器) | 256 字节 |
| AVX | YMM0-YMM15 的高 128 位 | 256 字节 |
| AVX-512 | ZMM0-ZMM31 的额外位 | 2048 字节 |
| MXCSR | SSE 控制/状态寄存器 | 4 字节 |

如果在协程切换时不保存/恢复这些状态, 任何使用浮点运算的协程都将得到错误的计算结果。

**`fxsave` / `fxrstor` 指令** (保存/恢复 512 字节的 FPU+SSE 状态):

```asm
; Intel Syntax
; 操作意图: 保存 FPU/SSE 状态到 ucontext_t 的 __fpregs_mem 区域
; 上下文切换的物理影响: 512 字节状态被原子性写入内存
; 寄存器状态: 内存写入 (不修改通用寄存器)
; 注意: 目标地址必须 16 字节对齐

; ucp->__fpregs_mem 在 ucontext_t 中的偏移 = 424
; 此处假设 RDI = ucontext_t*
fxsave  [rdi + 424]         ; 保存 512 字节 FPU/SSE 状态
                             ; 同时更新 ucp->uc_mcontext.fpregs 指针

; 恢复时:
fxrstor [rdi + 424]         ; 从内存恢复 512 字节 FPU/SSE 状态
```

**`xsave` / `xrstor` 指令** (支持 AVX/AVX-512 的扩展版本, glibc 在现代 CPU 上使用):

```asm
; Intel Syntax
; 操作意图: 保存扩展 CPU 状态 (包括 AVX YMM 寄存器高 128 位)
; xsave 需要一个 64 位"请求位图" (RFBM) 指定要保存哪些组件
; EDX:EAX = RFBM (请求保存的状态位图)

mov     eax, 0xFFFFFFFF     ; 请求保存所有状态 (低 32 位)
mov     edx, 0xFFFFFFFF     ; 请求保存所有状态 (高 32 位)
xsave   [rdi + 424]         ; 保存所有可用的扩展 CPU 状态

; 恢复时:
mov     eax, 0xFFFFFFFF
mov     edx, 0xFFFFFFFF
xrstor  [rdi + 424]         ; 恢复扩展 CPU 状态
```

**性能影响**: 在高频协程切换场景 (如每秒数百万次切换) 中, `xsave` 的 512~2048 字节内存写入是主要性能瓶颈。生产级协程库 (如 libco, Boost.Context) 通常通过以下方式优化:
1. 仅在确实使用了浮点运算的协程中保存 FPU 状态。
2. 使用 `XSAVEOPT` 指令 (仅保存脏寄存器)。
3. 在协程调度约定中禁止在 yield 点跨越浮点运算 (编译器辅助)。

### 12.3.5 uc_link 执行链机制

`ucontext_t.uc_link` 是一个指向另一个 `ucontext_t` 的指针。当当前上下文的函数**正常返回** (执行 `ret`) 时, 运行时会自动调用 `setcontext(uc_link)`, 切换到链接的上下文继续执行。

```
uc_link = NULL: 上下文函数返回后, 进程退出 (调用 exit)
uc_link = &主上下文: 上下文函数返回后, 切换回主程序
uc_link = &下一个协程: 形成协程链
```

**`uc_link` 的工作原理** (通过 `makecontext` 设置):

`makecontext` 会在新上下文的栈顶预先放置一个特殊的"退出蹦床 (exit trampoline)"函数地址。当协程函数执行 `ret` 时, 跳转到这个蹦床函数, 它再调用 `setcontext(uc->uc_link)` 或 `exit()`。

---

<a name="124"></a>
## 12.4 协作式多任务：协程的底层实现原理

### 12.4.1 swapcontext 的原子性操作

`swapcontext(ucontext_t *oucp, const ucontext_t *ucp)` 是协程实现的核心原语。它在一次函数调用中完成两个动作:
1. 将当前 CPU 状态保存到 `*oucp` (等同于 `getcontext(oucp)`)
2. 从 `*ucp` 恢复 CPU 状态 (等同于 `setcontext(ucp)`)

```asm
; glibc swapcontext 简化实现 (Intel Syntax)
; 函数签名: int swapcontext(ucontext_t *oucp, const ucontext_t *ucp)
; 参数: RDI = oucp (保存当前状态的目标), RSI = ucp (要切换到的新状态)
; 操作意图: 原子性地完成 "保存当前上下文 + 加载新上下文"
; 上下文切换的物理影响: RSP 从当前协程栈切换到目标协程栈

swapcontext_impl:
    ; -------------------------------------------------------
    ; 第 1 步: 保存当前上下文到 *oucp (等同于 getcontext(oucp))
    ;          注意: RDI = oucp, RSI = ucp (必须在修改任何寄存器前保存 RSI)
    ; -------------------------------------------------------
    mov     [rdi + 40],  r8    ; 保存 R8  到 oucp->gregs[REG_R8]
    mov     [rdi + 48],  r9    ; 保存 R9
    mov     [rdi + 56],  r10   ; 保存 R10
    mov     [rdi + 64],  r11   ; 保存 R11
    mov     [rdi + 72],  r12   ; 保存 R12
    mov     [rdi + 80],  r13   ; 保存 R13
    mov     [rdi + 88],  r14   ; 保存 R14
    mov     [rdi + 96],  r15   ; 保存 R15
    mov     [rdi + 104], rdi   ; 保存 RDI (oucp 本身)
    mov     [rdi + 112], rsi   ; 保存 RSI (ucp 指针)
    mov     [rdi + 120], rbp   ; 保存 RBP
    mov     [rdi + 128], rbx   ; 保存 RBX
    mov     [rdi + 136], rdx   ; 保存 RDX
    xor     eax, eax
    mov     [rdi + 144], rax   ; 保存 RAX = 0 (swapcontext 返回值)
    mov     [rdi + 152], rcx   ; 保存 RCX

    lea     rax, [rsp + 8]     ; 调用 swapcontext 前的 RSP (弹出返回地址后)
    mov     [rdi + 160], rax   ; 保存 RSP 到 oucp->gregs[REG_RSP]

    mov     rax, [rsp]         ; 读取返回地址 (swapcontext 的调用点之后)
    mov     [rdi + 168], rax   ; 保存 RIP 到 oucp->gregs[REG_RIP]

    pushfq
    pop     rax
    mov     [rdi + 176], rax   ; 保存 RFLAGS 到 oucp->gregs[REG_EFL]

    ; -------------------------------------------------------
    ; 第 2 步: 从 *ucp 加载新上下文 (等同于 setcontext(ucp))
    ;          注意: 此时 RSI = ucp 指针, 将其移入 RDI 后调用 setcontext
    ; -------------------------------------------------------
    mov     rdi, rsi           ; RDI = ucp (setcontext 的参数)
    jmp     setcontext_impl    ; 不是 call! 直接跳转, 栈上没有额外的返回地址
```

**"原子性"的物理含义**: `swapcontext` 的保存和加载操作之间没有任何信号投递的机会 (内核只能在系统调用边界或中断处理后投递信号)。因此, 从应用程序的角度看, 这个操作是不可分割的 —— 要么切换成功, 要么尚未开始切换。

### 12.4.2 手动栈分配与协程初始化

使用 `makecontext` + `getcontext` 初始化一个新协程的步骤:

```c
// 操作意图: 创建一个新的协程上下文, 使其从 coroutine_func 函数开始执行
// 上下文切换的物理影响: 为新协程分配独立的栈空间, 设置 RSP 和 RIP
// 寄存器状态: makecontext 修改 ucp->uc_mcontext 中的 RSP 和 RIP

#include <ucontext.h>
#include <stdlib.h>

#define STACK_SIZE (256 * 1024)  // 256 KB 协程栈

ucontext_t coroutine_ctx;
ucontext_t main_ctx;

void coroutine_func(void)
{
    printf("协程开始执行\n");
    swapcontext(&coroutine_ctx, &main_ctx);  // Yield: 让出 CPU
    printf("协程恢复执行\n");
    // 函数正常返回 -> 因为 uc_link = &main_ctx, 自动切回主程序
}

void create_coroutine(void)
{
    // 第 1 步: 分配协程栈 (使用堆内存)
    void *stack = malloc(STACK_SIZE);

    // 第 2 步: 获取当前 CPU 状态作为新上下文的"模板"
    // (主要是为了继承信号掩码等字段)
    getcontext(&coroutine_ctx);

    // 第 3 步: 设置栈信息
    // ss_sp 指向栈空间的起始地址 (低地址), 内核会自动计算栈顶
    coroutine_ctx.uc_stack.ss_sp    = stack;
    coroutine_ctx.uc_stack.ss_size  = STACK_SIZE;
    coroutine_ctx.uc_stack.ss_flags = 0;

    // 第 4 步: 设置返回链接 (协程函数 return 后切回的上下文)
    coroutine_ctx.uc_link = &main_ctx;

    // 第 5 步: makecontext 设置协程的入口函数
    // 内部操作: 计算栈顶 (ss_sp + ss_size), 16 字节对齐,
    //           将 coroutine_func 地址写入 uc_mcontext.gregs[REG_RIP],
    //           将栈顶地址写入 uc_mcontext.gregs[REG_RSP],
    //           在新栈上放置"退出蹦床"地址作为返回地址
    makecontext(&coroutine_ctx, coroutine_func, 0);
}
```

**`makecontext` 内部对栈的物理修改**:

```
新协程栈 (分配于堆, 地址从低到高):
低地址                                              高地址
+----------+----------+----------+----------+------+
| 未使用空间 |          |          |  退出蹦床 |      |
+----------+----------+----------+----------+------+
^                                ^          ^
ss_sp                        新 RSP     ss_sp + ss_size

退出蹦床地址: 指向 __start_context 函数 (glibc 内部)
             该函数调用 setcontext(uc_link) 或 exit()

新 RSP = (ss_sp + ss_size) & ~0xF  (16 字节对齐, 再减 8 模拟 call)
新 RIP = coroutine_func 地址
```

---

<a name="125"></a>
## 12.5 综合实战：构建工业级汇编协程调度器

本节构建一个完整的工业级协程调度器, 包含:
1. 两个互相独立的汇编协程任务 (Task A 和 Task B)。
2. 一个主调度器 (Scheduler), 实现 Round-Robin 调度。
3. 直接操作 `mcontext` 的 RIP 字段, 演示执行流的精确操控。
4. 完整的执行轨迹追踪。

### 12.5.1 完整实现代码

```c
// 文件: coroutine_scheduler.c
// 编译: gcc -O0 -g -o sched coroutine_scheduler.c
// 运行环境: x86-64 Linux, glibc
//
// 操作意图: 演示不使用内核线程的协作式多任务调度
// 上下文切换的物理影响: 每次 yield 时 RSP 切换到不同的堆内存地址
// 寄存器状态: 每个协程拥有独立的寄存器快照保存在各自的 ucontext_t 中

#define _GNU_SOURCE
#include <ucontext.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <signal.h>

// ============================================================
// 调度器数据结构
// ============================================================

#define MAX_COROUTINES  4
#define STACK_SIZE      (128 * 1024)  // 每个协程 128 KB 栈

typedef enum {
    CORO_READY,    // 就绪: 可以被调度
    CORO_RUNNING,  // 运行中
    CORO_DONE      // 已完成
} CoroutineState;

typedef struct {
    ucontext_t  ctx;          // 协程上下文 (968 字节)
    void       *stack;        // 协程栈 (堆分配)
    CoroutineState state;
    int         id;
    uint64_t    yield_count;  // Yield 次数统计
} Coroutine;

// 全局调度器状态
static Coroutine  coroutines[MAX_COROUTINES];
static ucontext_t scheduler_ctx;  // 调度器上下文
static int        current_coro = -1;
static int        num_coros    = 0;

// ============================================================
// 调度器核心 API
// ============================================================

// yield: 当前协程主动让出 CPU
// 物理操作: swapcontext 保存当前寄存器到 coroutines[current_coro].ctx,
//           然后切换到 scheduler_ctx
void yield(void)
{
    int id = current_coro;
    coroutines[id].yield_count++;
    coroutines[id].state = CORO_READY;

    printf("[协程 %d] Yield #%llu -> 切回调度器\n",
           id, (unsigned long long)coroutines[id].yield_count);

    // 关键系统调用: 保存当前协程状态, 恢复调度器状态
    // 物理效果: RSP 从协程栈切换到调度器栈
    swapcontext(&coroutines[id].ctx, &scheduler_ctx);
}

// 调度器主循环
void scheduler_run(void)
{
    while (1) {
        int found = 0;
        for (int i = 0; i < num_coros; i++) {
            if (coroutines[i].state == CORO_READY) {
                found = 1;
                coroutines[i].state = CORO_RUNNING;
                current_coro = i;

                printf("[调度器] -> 切换到协程 %d (RSP 将跳转至 0x%lx)\n",
                       i, coroutines[i].ctx.uc_mcontext.gregs[REG_RSP]);

                // 物理操作: 保存调度器寄存器, 恢复协程 i 的寄存器
                // RSP 物理地从调度器栈跳到 coroutines[i] 的堆栈上
                swapcontext(&scheduler_ctx, &coroutines[i].ctx);

                // 当任何协程 yield 或完成时, 回到这里
                printf("[调度器] <- 协程 %d 已让出 CPU\n", i);
            }
        }
        if (!found) {
            printf("[调度器] 所有协程已完成, 退出调度器\n");
            break;
        }
    }
}

// ============================================================
// 协程初始化
// ============================================================

int coroutine_create(void (*func)(void))
{
    if (num_coros >= MAX_COROUTINES) return -1;

    int id = num_coros++;
    Coroutine *c = &coroutines[id];

    c->id          = id;
    c->state       = CORO_READY;
    c->yield_count = 0;
    c->stack       = malloc(STACK_SIZE);
    if (!c->stack) { perror("malloc"); exit(1); }

    // 初始化 ucontext_t
    // getcontext 获取当前信号掩码等元数据作为模板
    if (getcontext(&c->ctx) != 0) { perror("getcontext"); exit(1); }

    c->ctx.uc_stack.ss_sp    = c->stack;
    c->ctx.uc_stack.ss_size  = STACK_SIZE;
    c->ctx.uc_stack.ss_flags = 0;
    c->ctx.uc_link           = &scheduler_ctx;  // 协程完成后自动切回调度器

    makecontext(&c->ctx, func, 0);

    printf("[初始化] 协程 %d 创建完成\n", id);
    printf("         栈空间: [0x%lx ~ 0x%lx]\n",
           (unsigned long)c->stack,
           (unsigned long)c->stack + STACK_SIZE);
    printf("         初始 RIP: 0x%lx\n",
           (unsigned long)c->ctx.uc_mcontext.gregs[REG_RIP]);
    printf("         初始 RSP: 0x%lx\n",
           (unsigned long)c->ctx.uc_mcontext.gregs[REG_RSP]);

    return id;
}

// ============================================================
// 协程任务定义 (纯 C, 逻辑等同于汇编任务)
// ============================================================

void task_a(void)
{
    printf("\n[任务 A] 第 1 阶段开始\n");
    printf("[任务 A] 当前 RSP (近似): 0x%lx\n",
           coroutines[current_coro].ctx.uc_mcontext.gregs[REG_RSP]);
    yield();

    printf("[任务 A] 第 2 阶段恢复\n");
    yield();

    printf("[任务 A] 第 3 阶段 (最终), 即将正常返回\n");
    coroutines[current_coro].state = CORO_DONE;
    // 正常 return -> uc_link = &scheduler_ctx -> 自动切回调度器
}

void task_b(void)
{
    printf("\n[任务 B] 第 1 阶段开始\n");
    yield();

    printf("[任务 B] 第 2 阶段 (最终), 即将正常返回\n");
    coroutines[current_coro].state = CORO_DONE;
}

// ============================================================
// 演示: 直接修改 mcontext 中的 RIP 实现精确执行流操控
// ============================================================

void rip_manipulation_demo(void)
{
    // 操作意图: 演示通过修改 ucontext 中的 REG_RIP 字段
    //           精确控制信号处理完毕后的程序恢复位置
    // 这是实现用户态异常处理、"软断点"和 JIT patch 的核心机制

    ucontext_t ctx;
    getcontext(&ctx);

    // 读取当前保存的 RIP
    uint64_t saved_rip = (uint64_t)ctx.uc_mcontext.gregs[REG_RIP];
    printf("\n[RIP 操控演示]\n");
    printf("  当前保存的 RIP = 0x%lx\n", saved_rip);
    printf("  gregs[REG_RIP] 在 ucontext_t 中的地址 = %p\n",
           &ctx.uc_mcontext.gregs[REG_RIP]);
    printf("  从 ucontext_t 起始的字节偏移 = %zu\n",
           (char*)&ctx.uc_mcontext.gregs[REG_RIP] - (char*)&ctx);
    // 预期输出: 168 (= 40 + 16*8)

    printf("  gregs[REG_RSP] 在 ucontext_t 中的字节偏移 = %zu\n",
           (char*)&ctx.uc_mcontext.gregs[REG_RSP] - (char*)&ctx);
    // 预期输出: 160 (= 40 + 15*8)
}

// ============================================================
// main: 调度器入口
// ============================================================

int main(void)
{
    printf("============================================\n");
    printf("  x86-64 汇编协程调度器演示\n");
    printf("============================================\n\n");

    // 验证 ucontext_t 字段偏移
    ucontext_t probe;
    printf("[结构体验证] sizeof(ucontext_t) = %zu 字节\n", sizeof(ucontext_t));
    printf("[结构体验证] &uc_mcontext       = 偏移 %zu (预期 40)\n",
           (char*)&probe.uc_mcontext - (char*)&probe);
    printf("[结构体验证] &gregs[REG_RIP]    = 偏移 %zu (预期 168)\n",
           (char*)&probe.uc_mcontext.gregs[REG_RIP] - (char*)&probe);
    printf("[结构体验证] &gregs[REG_RSP]    = 偏移 %zu (预期 160)\n",
           (char*)&probe.uc_mcontext.gregs[REG_RSP] - (char*)&probe);
    printf("[结构体验证] &uc_sigmask        = 偏移 %zu (预期 296)\n",
           (char*)&probe.uc_sigmask - (char*)&probe);
    printf("\n");

    // 创建协程
    coroutine_create(task_a);
    coroutine_create(task_b);
    printf("\n");

    // 启动调度器
    scheduler_run();

    // RIP 操控演示
    rip_manipulation_demo();

    // 清理资源
    for (int i = 0; i < num_coros; i++) {
        free(coroutines[i].stack);
    }

    printf("\n[主程序] 正常退出\n");
    return 0;
}
```

### 12.5.2 纯汇编协程切换实现 (不依赖 glibc)

下面是一个完全用汇编实现的轻量级上下文切换函数, 不依赖 glibc 的 `swapcontext`, 性能更高:

```asm
; 文件: switch_context.asm
; 语法: Intel Syntax (NASM)
; 编译: nasm -f elf64 switch_context.asm -o switch_context.o
;
; 这是一个极简协程切换实现, 只保存被调用者保存寄存器 (Callee-Saved Registers)
; 符合 System V AMD64 ABI: 被调用者必须保存 RBX, RBP, R12-R15
; 其余寄存器 (RAX, RCX, RDX, RSI, RDI, R8-R11) 由调用者负责保存

section .text
global switch_context_asm

; 极简上下文结构 (比 ucontext_t 小得多):
; struct MiniContext {
;     uint64_t rsp;   // 偏移 0: 保存的 RSP
;     uint64_t r15;   // 偏移 8
;     uint64_t r14;   // 偏移 16
;     uint64_t r13;   // 偏移 24
;     uint64_t r12;   // 偏移 32
;     uint64_t rbp;   // 偏移 40
;     uint64_t rbx;   // 偏移 48
; };                  // 总大小: 56 字节

; 函数签名: void switch_context_asm(MiniContext *from, MiniContext *to)
; 参数: RDI = from (保存当前状态), RSI = to (要切换到的状态)
; 操作意图: 保存 6 个 callee-saved 寄存器 + RSP, 然后切换到 to 的状态
; 上下文切换的物理影响:
;   1. RSP 从当前协程栈切换到 to 协程的栈 (物理跳跃到堆内存的另一区域)
;   2. RBP/RBX/R12-R15 被替换为 to 中保存的值
; 寄存器状态: 切换后所有 callee-saved 寄存器持有 to 上下文的值

switch_context_asm:
    ; -------------------------------------------------------
    ; 第 1 步: 保存当前协程的 Callee-Saved 寄存器到 *from
    ; 技巧: 将目标 RIP (返回地址) 也保存到新栈上, 利用 ret 跳转
    ; -------------------------------------------------------

    ; 将当前函数的返回地址 [RSP] 保存到 from->rsp 所对应的栈位置
    ; 实际上我们把 from 协程的 "恢复点" 设置为调用 switch_context_asm 之后的指令
    mov     [rdi + 8],  r15     ; from->r15 = R15
    mov     [rdi + 16], r14     ; from->r14 = R14
    mov     [rdi + 24], r13     ; from->r13 = R13
    mov     [rdi + 32], r12     ; from->r12 = R12
    mov     [rdi + 40], rbp     ; from->rbp = RBP
    mov     [rdi + 48], rbx     ; from->rbx = RBX
    mov     [rdi + 0],  rsp     ; from->rsp = RSP
    ; 注意: 此时 [RSP] 中存有 switch_context_asm 的返回地址
    ;       这就是 from 协程的"下一条指令"地址, 它已经在栈上了

    ; -------------------------------------------------------
    ; 第 2 步: 切换到 to 协程 (从 *to 恢复寄存器)
    ; -------------------------------------------------------

    ; 先切换 RSP (此后局部变量/[RSP] 全部变为 to 协程栈上的内容)
    mov     rsp, [rsi + 0]      ; RSP = to->rsp (物理跳跃到 to 协程的栈)

    ; 恢复 to 协程的 Callee-Saved 寄存器
    mov     r15, [rsi + 8]      ; R15 = to->r15
    mov     r14, [rsi + 16]     ; R14 = to->r14
    mov     r13, [rsi + 24]     ; R13 = to->r13
    mov     r12, [rsi + 32]     ; R12 = to->r12
    mov     rbp, [rsi + 40]     ; RBP = to->rbp
    mov     rbx, [rsi + 48]     ; RBX = to->rbx

    ; -------------------------------------------------------
    ; 第 3 步: 跳转到 to 协程的执行点
    ; 此时 [RSP] = to 协程的返回地址 (上次 switch_context_asm 保存的返回地址)
    ; ret 指令: pop RIP from [RSP], then jump
    ; -------------------------------------------------------
    ret                         ; 弹出 to 协程的 RIP, 跳转过去
                                ; RSP += 8 (弹出返回地址后)
```

**首次启动协程时的栈初始化** (对应上面的极简切换函数):

```c
// 操作意图: 初始化 MiniContext 使其可以被 switch_context_asm 正确启动
// 关键: 首次切换到新协程时, ret 指令会从新栈顶弹出函数入口地址

typedef struct {
    uint64_t rsp;  // 偏移 0
    uint64_t r15;  // 偏移 8
    uint64_t r14;  // 偏移 16
    uint64_t r13;  // 偏移 24
    uint64_t r12;  // 偏移 32
    uint64_t rbp;  // 偏移 40
    uint64_t rbx;  // 偏移 48
} MiniContext;

void mini_context_init(MiniContext *ctx, void *stack, size_t stack_size,
                       void (*func)(void))
{
    // 计算栈顶 (栈向低地址增长, 起始于高地址)
    uint64_t *stack_top = (uint64_t *)((char *)stack + stack_size);

    // 16 字节对齐 (System V AMD64 ABI 要求)
    stack_top = (uint64_t *)((uintptr_t)stack_top & ~0xFULL);

    // 在栈顶压入两个地址:
    // 1. 协程函数完成后的"退出函数"地址 (防止 ret 跳到垃圾地址)
    // 2. 协程入口函数地址 (switch_context_asm 的 ret 将弹出此地址)
    *(--stack_top) = (uint64_t)exit;  // 协程完成后调用 exit
    *(--stack_top) = (uint64_t)func;  // 协程入口: switch_context_asm ret 跳到这里

    // 设置 MiniContext
    ctx->rsp = (uint64_t)stack_top;   // RSP 指向栈顶 (存有 func 地址)
    ctx->r15 = ctx->r14 = ctx->r13 = 0;
    ctx->r12 = ctx->rbp = ctx->rbx = 0;

    printf("[极简协程初始化]\n");
    printf("  栈范围: [0x%lx ~ 0x%lx]\n",
           (unsigned long)stack, (unsigned long)stack + stack_size);
    printf("  初始 RSP: 0x%lx -> [RSP] = 0x%lx (= func 地址)\n",
           ctx->rsp, *(uint64_t *)ctx->rsp);
}
```

### 12.5.3 执行轨迹追踪图表

以下是运行 `coroutine_scheduler.c` 时完整的物理执行轨迹, 标注了每次上下文切换时寄存器的精确变化:

```
时间  事件                     物理 RSP (近似)    物理 RIP              ucontext 变化
-----|------------------------|-----------------|---------------------|----------------
T0   main() 开始              0x7ffc_XXXX_0000  main+0               无
T1   getcontext(&probe)       0x7ffc_XXXX_FFE0  getcontext 内部      probe.gregs 被填充
T2   coroutine_create(task_a) 0x7ffc_XXXX_FFD0  makecontext 内部     coro[0].ctx 初始化:
     栈分配于堆 0x5600_0000                                           REG_RIP = task_a
                                                                      REG_RSP = 0x5600_1FF8
T3   coroutine_create(task_b) 0x7ffc_XXXX_FFD0  makecontext 内部     coro[1].ctx 初始化:
     栈分配于堆 0x5600_2000                                           REG_RIP = task_b
                                                                      REG_RSP = 0x5600_3FF8
T4   scheduler_run() 开始     0x7ffc_XXXX_FFC0  scheduler_run        无
T5   swapcontext(             0x7ffc_XXXX_FFC0  swapcontext 内部     scheduler_ctx.REG_RSP = 0x7ffc_..FFC0
       &scheduler_ctx,                                                scheduler_ctx.REG_RIP = T6 地址
       &coro[0].ctx)
T6   --- CPU RSP 跳跃 ---     0x5600_1FF8       task_a+0             coro[0].ctx 已从内存加载到 CPU
     (task_a 协程栈, 堆上)
T7   task_a: yield() 调用     0x5600_1F50       swapcontext 内部     coro[0].ctx.REG_RSP = 0x5600_1F50
                                                                      coro[0].ctx.REG_RIP = T8 地址
T8   --- CPU RSP 跳回 ---     0x7ffc_XXXX_FFC0  scheduler_run+X      scheduler_ctx 已恢复到 CPU
     (调度器栈, 主栈)
T9   调度器选择 coro[1]       0x7ffc_XXXX_FFC0  scheduler_run        无
T10  swapcontext -> coro[1]  0x5600_3FF8       task_b+0             CPU RSP 跳到 task_b 的堆栈
T11  task_b: yield()          0x5600_3F50       swapcontext 内部     coro[1].ctx 保存
T12  调度器 -> coro[0]        0x5600_1F50       task_a+yield_after   coro[0] 从 T7 恢复
T13  task_a: 第 2 次 yield   0x5600_1F40       swapcontext          coro[0].ctx 更新
T14  调度器 -> coro[1]        0x5600_3F50       task_b+yield_after   coro[1] 从 T11 恢复
T15  task_b: 正常 return      0x5600_3FF8       __start_context      uc_link=&scheduler_ctx 触发
T16  setcontext(scheduler)   0x7ffc_XXXX_FFC0  scheduler_run+Y      CPU RSP 跳回主栈
T17  调度器 -> coro[0]        0x5600_1F40       task_a+yield_after2  coro[0] 从 T13 恢复
T18  task_a: 正常 return      0x5600_1FF8       __start_context      uc_link 触发
T19  所有协程完成, 退出        0x7ffc_XXXX_FFB0  main+返回            正常退出
```

**关键观察**:

1. **T5 -> T6**: RSP 从主栈 (`0x7ffc_...`) 物理跳跃到堆上的协程栈 (`0x5600_...`)。这是"瞬间平移"的物理含义。
2. **T7 -> T8**: RSP 从协程栈跳回主栈。此时协程的局部变量全部静止在堆栈上, 等待下次恢复。
3. **T15/T18**: `uc_link` 机制触发, 通过 `__start_context` 自动调用 `setcontext(uc_link)`, 无需用户代码显式处理。

### 12.5.4 信号 + ucontext 综合实战：SIGSEGV 精确恢复

最后演示将信号机制和 ucontext 结合: 通过修改信号处理函数中的 `mcontext.REG_RIP`, 实现从段错误中精确恢复。

```c
// 文件: segfault_recovery.c
// 编译: gcc -O0 -g -o recovery segfault_recovery.c
// 操作意图: 捕获 SIGSEGV, 分析故障原因, 修改 RIP 跳过故障指令

#include <signal.h>
#include <ucontext.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fault_count = 0;

// 信号处理函数 (必须以 SA_SIGINFO 方式注册)
// 参数:
//   sig: 信号编号 (SIGSEGV = 11)
//   info: 包含故障详情 (故障地址等)
//   uctx: 指向 ucontext_t, 包含被中断时的完整寄存器快照
void sigsegv_handler(int sig, siginfo_t *info, void *uctx)
{
    ucontext_t *uc = (ucontext_t *)uctx;
    fault_count++;

    // 从 siginfo_t 获取故障地址 (内核写入 rt_sigframe.info 中)
    void *fault_addr = info->si_addr;  // 导致故障的内存地址 = CR2 寄存器的值

    // 从 mcontext 获取被中断时的精确 RIP (导致故障的指令地址)
    uint64_t fault_rip = (uint64_t)uc->uc_mcontext.gregs[REG_RIP];
    uint64_t fault_rsp = (uint64_t)uc->uc_mcontext.gregs[REG_RSP];

    // 注意: 此处只能使用 async-signal-safe 函数
    // 使用系统调用级的 write 代替 printf
    char buf[256];
    int len = snprintf(buf, sizeof(buf),
        "[SIGSEGV #%d] RIP=0x%lx RSP=0x%lx 故障地址=0x%lx\n",
        fault_count, fault_rip, fault_rsp, (unsigned long)fault_addr);
    write(2, buf, len);  // 写到 stderr (fd=2), async-signal-safe

    if (fault_count > 3) {
        write(2, "故障次数超限, 中止\n", 27);
        _exit(1);  // _exit 是 async-signal-safe 的, exit() 不是
    }

    // 关键操作: 修改 mcontext 中的 RIP, 跳过故障指令
    // 假设故障指令是一条 mov [rax], rbx (3 字节: 48 89 18)
    // 实际应读取 [RIP] 处的指令字节并计算正确的指令长度
    // 此处简化为固定跳过 3 字节 (仅作演示)
    uc->uc_mcontext.gregs[REG_RIP] += 3;

    // 函数返回后, 内核通过 rt_sigreturn 恢复 mcontext:
    // CPU 将从修改后的 RIP 继续执行, 跳过了故障指令
}

int main(void)
{
    // 设置独立信号栈 (防止主栈溢出时无法处理)
    static char altstack_mem[65536];
    stack_t ss = {
        .ss_sp    = altstack_mem,
        .ss_size  = sizeof(altstack_mem),
        .ss_flags = 0
    };
    sigaltstack(&ss, NULL);

    // 注册 SIGSEGV 处理函数
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = sigsegv_handler;
    sa.sa_flags     = SA_SIGINFO     // 使用 3 参数版本 (接收 ucontext)
                    | SA_ONSTACK;    // 使用 altstack
    sigemptyset(&sa.sa_mask);
    sigaction(SIGSEGV, &sa, NULL);

    printf("准备触发段错误...\n");

    // 故意触发段错误: 向地址 0x1 写入 (无效地址)
    volatile long *bad_ptr = (volatile long *)0x1;
    *bad_ptr = 42;  // 故障指令: mov [0x1], rax (内核将记录 RIP = 此行对应地址)

    // 如果 sigsegv_handler 成功修改了 RIP, 执行流将从此处继续
    printf("从段错误中成功恢复! 故障计数 = %d\n", fault_count);
    return 0;
}
```

---

## 安全注意事项 (Security/Safety Note)

### 信号处理中的安全风险

| 风险类型 | 描述 | 缓解方案 |
|----------|------|----------|
| 竞态条件 (TOCTOU) | 全局变量在信号处理函数中被非原子性修改 | 使用 `volatile sig_atomic_t`, 或 `sigprocmask` 保护临界区 |
| 堆破坏 | 在信号处理中调用非 async-signal-safe 函数 (如 malloc/free) | 严格遵守 POSIX async-signal-safe 函数列表 |
| 栈溢出二次故障 | 未设置 altstack 处理 SIGSEGV | 始终为 SIGSEGV/SIGBUS 注册 `SA_ONSTACK` |
| 信号跳板攻击 | 攻击者构造恶意 rt_sigframe 欺骗 rt_sigreturn | 内核通过 `KPTI` 和 `SMAP` 限制内核页表隔离 |
| 上下文注入 (ROP) | 通过修改 mcontext.gregs[REG_RIP] 实现任意代码执行 | 限制信号处理函数的写权限, 启用 `PR_SET_SECCOMP` |

### 协程调度的安全风险

| 风险类型 | 描述 | 缓解方案 |
|----------|------|----------|
| 栈越界写入 | 协程栈太小, 局部变量覆盖相邻内存 | 使用 `mprotect` 设置栈末尾为 `PROT_NONE` 作为保护页 |
| Use-After-Free | 协程完成后 stack 内存被释放但 ucontext 仍被使用 | 在 `CORO_DONE` 状态后立即清空 `ctx.uc_stack.ss_sp` |
| FPU 状态泄漏 | 未保存/恢复 FPU 状态导致浮点结果被相邻协程污染 | 使用 `xsave`/`xrstor` 保存完整扩展状态 |

### 栈保护页实现

```c
// 操作意图: 为协程栈末尾设置保护页, 触发 SIGSEGV 而非静默内存损坏
// 上下文切换的物理影响: 越界访问会立即产生页错误, 便于调试

#include <sys/mman.h>
#include <unistd.h>

void *create_guarded_stack(size_t size)
{
    long page_size = sysconf(_SC_PAGESIZE);  // 通常 = 4096 字节
    size_t total   = size + page_size;       // 额外一页作为保护页

    // 使用 mmap 分配 (不使用 malloc, 因为需要按页对齐)
    void *mem = mmap(NULL, total, PROT_READ | PROT_WRITE,
                     MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mem == MAP_FAILED) return NULL;

    // 将第一页设为不可读写 (保护页: 栈向低地址增长, 溢出时会触碰这一页)
    mprotect(mem, page_size, PROT_NONE);

    // 返回可用栈空间的起始地址 (保护页之后)
    return (char *)mem + page_size;
}
```

---

## 本章小结

本章从内核源码级别还原了信号机制的完整物理过程:

1. **信号投递**: 内核在用户栈上写入 `rt_sigframe` 结构体, 强行修改 `pt_regs.sp` (RSP) 和 `pt_regs.ip` (RIP), 使 CPU 在返回用户态时直接进入信号处理函数。

2. **vDSO 跳板**: 信号处理完毕后, `ret` 指令跳转到 `rt_sigframe.pretcode` 中存储的 vDSO 地址 (`__kernel_rt_sigreturn`), 触发 `sys_rt_sigreturn` 系统调用, 由内核从 `mcontext` 中恢复原始寄存器状态。

3. **ucontext_t 布局**: `mcontext_t` 从 `ucontext_t` 偏移 40 处开始, `gregset_t` 数组按照 `REG_R8(0)` 到 `REG_CR2(22)` 的顺序排列, `REG_RIP` 位于下标 16 (绝对偏移 168), `REG_RSP` 位于下标 15 (绝对偏移 160)。

4. **协程切换**: `swapcontext` 在单次函数调用中完成"保存当前状态 + 加载新状态", RSP 从一个栈地址物理跳跃到另一个栈地址, 整个过程不涉及内核调度器。

5. **安全边界**: 信号处理函数只能调用 async-signal-safe 函数, 必须为 `SIGSEGV` 注册独立的 altstack, 协程栈应使用 `mprotect` 保护页防止静默越界损坏。
