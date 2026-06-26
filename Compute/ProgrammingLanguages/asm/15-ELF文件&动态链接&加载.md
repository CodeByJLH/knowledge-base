# 第十五章: 生命的蓝图 —— ELF 文件格式、动态链接与加载

**架构**: x86-64 (AMD64) | **平台**: Linux | **工具链**: `readelf`, `objdump`, `ld`, `nm`, `gdb`

---

## 前言: 你以为的程序与真实的程序

许多人认为"编译就是把源代码翻译成机器码"。这个描述在技术上没错，但它遗漏了 90% 的工程现实。

一个 C 源文件经过编译器生成 `.o` 目标文件，此时它是一段**没有灵魂的二进制碎片** —— 函数调用的目标地址是空洞，全局变量的引用是占位符，它甚至不知道自己最终会被加载到内存的哪个位置。链接器、动态加载器、内核三者接力，才把这些碎片拼接成一个活着的进程。

本章的目标是让你从字节层面看清这整条流水线。

---

## 15.1 认知前提: 三个必须先打碎的错觉

在深入之前，有三个常见的认知断层必须先被修正。

### 错觉一: "磁盘地址 = 运行时地址"

`.o` 文件或 `.so` 文件里的地址标注，是**相对于文件起始字节的偏移量 (File Offset)**，不是运行时的虚拟地址。内核在 `execve()` 加载程序时，会按 Program Header Table 的指令，把文件的某个区间 **mmap 到进程的虚拟地址空间**。这个映射目标地址，才是 CPU 真正执行时用的地址。这两者是完全独立的两个坐标系。

### 错觉二: "调用外部函数为什么不直接跳过去"

假设 `libc.so` 的 `printf` 编译时固定在 `0x7f3a00012345`。甲进程加载时 `libc.so` 被映射到 `0x7f3a00000000`，乙进程加载时同一个 `libc.so` 的物理页被映射到 `0x7f5c00000000`。如果你在编译时把目标地址硬编码，甲进程一运行乙进程就崩溃。**共享库的核心价值在于: 同一份物理内存页，被不同进程映射到不同的虚拟地址**。PLT/GOT 机制正是为了在这种"地址不确定"的前提下实现函数调用的解耦。

### 错觉三: "内核看 Section Header Table 来加载程序"

内核加载 ELF 时，**完全忽略 Section Header Table**。Section 是给链接器和调试器看的逻辑划分；内核只看 **Program Header Table (段头表)** 里的 `LOAD` 段，按权限把它们映射进 MMU 页表。这就是为什么 `strip` 掉 Section 信息后程序照样运行 —— 内核根本不需要它。

---

## 15.2 ELF 文件的物理骨架

### 15.2.1 ELF Header: 宇宙的起点

ELF 文件的最开头 64 字节 (ELF64) 是文件头，记录了整个文件的"宇宙常数"。

```bash
$ readelf -h /bin/ls
ELF Header:
  Magic:   7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00
  Class:                             ELF64
  Data:                              2's complement, little endian
  OS/ABI:                            UNIX - System V
  Type:                              DYN (Position-Independent Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Entry point address:               0x6aa0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          140224 (bytes into file)
  Size of this header:               64 (bytes)
  Size of program headers:           56 (bytes)
  Number of program headers:         13
  Number of section headers:         30
```

逐字节拆解 Magic Number `7f 45 4c 46`:

| 字节偏移 | 十六进制值 | 含义 |
|----------|-----------|------|
| 0x00 | `7f` | DEL 控制字符, ELF 魔数前缀 |
| 0x01 | `45` | ASCII `E` |
| 0x02 | `4c` | ASCII `L` |
| 0x03 | `46` | ASCII `F` |
| 0x04 | `02` | ELF64 (01 = ELF32) |
| 0x05 | `01` | 小端字节序 (02 = 大端) |
| 0x10-0x11 | `0002` | `ET_EXEC` (可执行文件) / `0003` = `ET_DYN` (共享对象/PIE) |

**Entry Point Address (`e_entry`)**: 内核完成加载、跳转用户态后，RIP 寄存器被设置为这个虚拟地址。这里是 `_start`，而不是 `main`。

**`e_phoff` (Program Header Offset)**: Program Header Table 在文件中的字节偏移。标准 ELF64 中，这个值通常是 64，紧接在文件头之后。

### 15.2.2 磁盘视图: Section 的世界

Section 是链接器的工作单元，每个 Section 对应一种用途明确的数据类型。

| Section 名 | 权限 | 磁盘占用 | 内存占用 | 内容 |
|------------|------|----------|----------|------|
| `.text` | R-X | 有 | 有 | 机器指令 |
| `.rodata` | R-- | 有 | 有 | 字符串字面量, 常量表 |
| `.data` | RW- | 有 | 有 | 已初始化全局/静态变量 |
| `.bss` | RW- | **无** | **有** | 未初始化全局/静态变量 |
| `.plt` | R-X | 有 | 有 | 过程链接表跳板 |
| `.got.plt` | RW- | 有 | 有 | 全局偏移表 (函数指针槽) |
| `.rel.text` / `.rela.text` | --- | 有 | 无 | 重定位条目 (链接后丢弃) |
| `.symtab` | --- | 有 (可 strip) | 无 | 符号表 |
| `.strtab` | --- | 有 (可 strip) | 无 | 符号名字符串池 |

**`.bss` 的物理真相**:

`.bss` 全称 **Block Started by Symbol**。未初始化的全局变量按 C 语言规范必须被零初始化，但在磁盘上存储一片纯零字节是浪费空间的。因此 ELF 规范规定: `.bss` 在磁盘上的 `sh_size` 记录其需要的内存大小，但 `sh_offset` 不指向任何实际字节 —— 它在磁盘上不占空间。内核加载时，依据 LOAD Segment 的 `p_memsz - p_filesz` 差值，用 `memset` 将多出的内存区域清零，从而在内存中"无中生有"地填充出 `.bss` 的空间。

```bash
$ readelf -S ./hello | grep -E '\.bss|\.data'
  [22] .data             PROGBITS        0000000000404020 003020 000010 00  WA  0   0  8
  [23] .bss              NOBITS          0000000000404030 003030 000008 00  WA  0   0  8
#                                                                  ^^^
# NOBITS 类型: 磁盘文件中不占任何字节, 但内存中必须有 8 字节 (已清零).
```

### 15.2.3 执行视图: Segment 与 Program Header Table

内核不关心 Section 的逻辑划分，它只关心两个问题: **把文件的哪段字节搬到内存哪里，赋予什么权限**。这两个问题的答案全部在 Program Header Table 里。

```bash
$ readelf -l /bin/ls

Elf file type is DYN (Position-Independent Executable file)
Entry point 0x6aa0
There are 13 program headers, starting at offset 64

Program Headers:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  PHDR           0x000040 0x0000000000000040 0x0000000000000040 0x0002d8 0x0002d8 R   0x8
  INTERP         0x000318 0x0000000000000318 0x0000000000000318 0x00001c 0x00001c R   0x1
  LOAD           0x000000 0x0000000000000000 0x0000000000000000 0x003510 0x003510 R   0x1000
  LOAD           0x004000 0x0000000000004000 0x0000000000004000 0x014985 0x014985 R E 0x1000
  LOAD           0x019000 0x0000000000019000 0x0000000000019000 0x007938 0x007938 R   0x1000
  LOAD           0x020ed0 0x0000000000021ed0 0x0000000000021ed0 0x001490 0x001778 RW  0x1000
  DYNAMIC        0x021a58 0x0000000000022a58 0x0000000000022a58 0x0001f0 0x0001f0 RW  0x8
  ...
```

**关键字段语义**:

- `Offset`: 数据在 ELF 文件中的起始字节偏移。
- `VirtAddr`: 映射到进程虚拟地址空间的目标地址。
- `FileSiz`: 从文件中读取的字节数。
- `MemSiz`: 在虚拟内存中实际占用的字节数。**当 `MemSiz > FileSiz` 时，差值部分填充为零 —— 这正是 `.bss` 的实现机制**。
- `Flg`: MMU 页表权限位。`R E` = 可读可执行 (代码段)，`RW` = 可读可写 (数据段)。
- `Align`: **段的对齐值**，通常为 `0x1000`，即 **4096 字节 (4 KB)**。

**4 KB 对齐的决定性作用**:

MMU 以**页 (Page)** 为最小管理单位，x86-64 的标准页大小为 4 KB = 4096 字节。ELF Segment 的 `VirtAddr` 和 `Offset` 都必须满足: `VirtAddr mod Align == Offset mod Align`。这使得内核可以用 `mmap()` 直接将文件的某段字节映射到虚拟地址，**无需任何数据拷贝**，只是在页表里建立一条"文件偏移 -> 物理页"的映射关系，效率极高。如果段起始地址不是 4 KB 对齐的，操作系统将无法为该段单独设置 MMU 权限，代码段和数据段就会混在同一个页里，无法区分可执行权限，这是严重的安全漏洞。

**权限映射的安全意义**:

| Segment | 权限 (`Flg`) | MMU 实现 | 保护目标 |
|---------|-------------|---------|---------|
| 代码段 (.text) | R-E | 只读 + 可执行 | 防止代码被篡改 |
| 只读数据段 (.rodata) | R-- | 只读 + 不可执行 | 防止常量被修改 |
| 数据段 (.data, .bss) | RW- | 可读写 + **不可执行** | **NX 位**: 防止 shellcode 注入执行 |

---

## 15.3 符号解析与重定位: 填补二进制的空洞

### 15.3.1 目标文件中的空洞

考虑以下汇编片段:

```asm
; file: caller.asm
; 意图: 调用外部函数 extern_func
; 此时 extern_func 的地址未知, 链接器尚未介入
section .text
global _start

extern extern_func          ; 声明外部符号

_start:
    call extern_func        ; 编译器不知道目标地址, 填入 0x00000000
    ; 物理地址变迁: 此处 E8 后面的 4 字节在 .o 文件中是占位符 00 00 00 00
    ; 符号逻辑: 重定位条目记录 "这里需要 extern_func 的地址"
    mov eax, 60
    xor edi, edi
    syscall
```

用 `objdump` 查看未链接的 `.o` 文件:

```bash
$ nasm -f elf64 caller.asm -o caller.o
$ objdump -d caller.o

caller.o:     file format elf64-x86-64

Disassembly of section .text:
0000000000000000 <_start>:
   0:   e8 00 00 00 00          call   5 <_start+0x5>
#       ^^ ^^^^^^^^^^^^^^
#       E8 = CALL rel32 指令操作码
#       00 00 00 00 = 空洞! 链接器需要在这里填入 extern_func 的相对偏移
   5:   b8 3c 00 00 00          mov    eax,0x3c
   a:   31 ff                   xor    edi,edi
   c:   0f 05                   syscall
```

### 15.3.2 重定位表: 空洞的地图

`.rela.text` 节记录了所有需要链接器回填的位置:

```bash
$ readelf -r caller.o

Relocation section '.rela.text' at offset 0x58 contains 1 entry:
  Offset          Info           Type           Sym. Value    Sym. Name + Addend
000000000001  000200000002 R_X86_64_PC32  0000000000000000 extern_func - 4
# ^^^^^^^^^^^^^ ^^^^^^^^^^^ ^^^^^^^^^^^^^
# 偏移 0x1: 文件内需要被回填的字节位置 (即 E8 后面的 4 字节)
# R_X86_64_PC32: 这是一个 PC 相对 32 位重定位类型
# extern_func - 4: 符号名和加数 (Addend)
```

### 15.3.3 链接器的补丁操作

链接器知道了两个地址后，执行以下计算:

$$\text{Patch Value} = \text{Target\_Addr} - (\text{PC\_Addr} + 5)$$

其中:
- $\text{Target\_Addr}$: `extern_func` 被分配的最终虚拟地址，例如 `0x401020`。
- $\text{PC\_Addr}$: `call` 指令本身的虚拟地址，例如 `0x401000`。
- `+5`: `call rel32` 指令长度为 5 字节，CPU 执行 `call` 时 PC 已经指向下一条指令 (`PC_Addr + 5`)。

代入计算:

$$\text{Patch Value} = 0x401020 - (0x401000 + 5) = 0x1B$$

链接器将 `0x0000001B` (小端序: `1b 00 00 00`) 回填到 `call` 指令后面的 4 字节空洞，磁盘上 `E8 00 00 00 00` 变为 `E8 1b 00 00 00`，空洞被填平。

```bash
$ ld caller.o extern_func.o -o caller
$ objdump -d caller | grep -A1 "call"
  401000:   e8 1b 00 00 00          call   40101b <extern_func>
#                ^^^^^^^^^^^
#               空洞已被链接器填入正确的相对偏移值
```

---

## 15.4 动态链接与位置无关代码

### 15.4.1 PIC 的物理本质

共享库 (`.so`) 必须满足一个严苛的约束: **无论被加载到进程虚拟地址空间的任何位置，都能正确运行**。

这个约束的工程动因在于内存共享: `libc.so` 在所有进程中**共享同一份物理内存页**，但不同进程中的虚拟地址映射不同。如果 `.so` 内部有任何硬编码的绝对地址，那么第一个进程加载后该地址正确，第二个进程加载到不同位置后该地址就错了，要么崩溃，要么必须为每个进程保存一份独立的物理副本，内存共享的意义荡然无存。

PIC (Position-Independent Code, 位置无关代码) 的实现核心是: **所有需要绝对地址的地方，都通过一个在编译时已知相对偏移的表来间接获取**。这张表就是 GOT。

编译共享库时使用 `-fPIC`:

```bash
$ gcc -fPIC -shared -o libfoo.so foo.c
```

### 15.4.2 GOT 与 PLT 的架构

GOT (Global Offset Table) 和 PLT (Procedure Linkage Table) 是协同工作的两个 Section，共同实现运行时的符号解析。

**GOT** 是一张存放于 `.got.plt` Section 的**指针数组**，每个槽位对应一个外部符号，运行时由动态链接器填入真实地址。初始时，每个 GOT 槽位存储的不是目标函数的地址，而是对应 PLT 条目中第二条指令的地址 (一个回调触发器)。

**PLT** 是一张存放于 `.plt` Section 的**跳板代码数组**，每个外部函数对应一个固定大小 (16 字节) 的跳板 (stub)。

**PLT[0] —— 解析器入口 (特殊条目)**:

```asm
; PLT 第 0 号条目: 所有延迟绑定的公共入口
; 意图: 调用动态链接器的运行时解析函数
; 物理地址: .plt section 起始地址
PLT0:
    push   QWORD PTR [rip + GOT[1]]   ; 将 link_map 对象压栈 (动态链接器需要)
    jmp    QWORD PTR [rip + GOT[2]]   ; 跳转到 _dl_runtime_resolve
    ; 符号逻辑: GOT[2] 在程序启动时由 ld.so 填入 _dl_runtime_resolve 的地址
```

**PLT[n] —— 函数跳板 (每个外部函数一份)**:

```asm
; PLT 条目 n: printf 的跳板 (示例)
; 意图: 通过 GOT 间接跳转到 printf 的真实地址
; 首次调用: GOT[n] 指向 PLT[n]+6 (即下面的 push 指令), 触发解析
; 后续调用: GOT[n] 已被填入 printf 的真实地址, 直达
PLT_printf:
    jmp    QWORD PTR [rip + GOT_printf]  ; 第一条: 间接跳转到 GOT 槽位存储的地址
    push   0x3                           ; 压入 printf 在 .rela.plt 中的索引号 (reloc index)
    jmp    PLT0                          ; 跳转到公共解析入口
    ; 符号逻辑: 索引号告诉 _dl_runtime_resolve 要解析哪个符号
```

### 15.4.3 延迟绑定 (Lazy Binding) 全流程模拟

**第一次调用 `printf`**:

```
调用方代码: call PLT_printf
     |
     v
PLT_printf 第一条: jmp [GOT_printf]
     |
     | GOT_printf 初始值 = PLT_printf + 6 (push 指令地址)
     v
PLT_printf 第二条: push <printf 的 reloc index>  ; 告知解析器目标符号
     |
     v
PLT_printf 第三条: jmp PLT0
     |
     v
PLT0: push GOT[1]  ; link_map
      jmp  GOT[2]  ; GOT[2] = _dl_runtime_resolve (ld.so 启动时填入)
     |
     v
_dl_runtime_resolve (动态链接器):
  1. 从栈上取出 reloc index 和 link_map
  2. 查找 printf 在 libc.so 中的真实虚拟地址, 例如 0x7f3a00012345
  3. 将 0x7f3a00012345 写入 GOT_printf   <-- 核心操作: 永久修改 GOT 槽位
  4. 跳转到 printf 真实地址执行
```

**第二次及后续调用 `printf`**:

```
调用方代码: call PLT_printf
     |
     v
PLT_printf 第一条: jmp [GOT_printf]
     |
     | GOT_printf 现在已是 0x7f3a00012345 (printf 真实地址)
     v
直接执行 printf   <-- 只有这一次跳转, 延迟绑定开销消失
```

整个过程可以用下图表示:

```
首次调用路径 (慢路径):
call -> PLT stub -> GOT (fallback) -> PLT0 -> _dl_runtime_resolve -> 目标函数
                        |
                        | 解析完成后永久写入 GOT
                        v
后续调用路径 (快路径):
call -> PLT stub -> GOT (已填入真实地址) -> 目标函数
```

**延迟绑定的工程意义**: 进程启动时不需要解析所有外部符号，只在第一次实际调用时才触发解析。对于一个链接了大量库函数但实际只调用少数几个的程序，延迟绑定能显著减少启动时间。

### 15.4.4 R_X86_64_JUMP_SLOT 重定位类型

动态链接器在解析符号时，依据 `.rela.plt` 中的重定位条目来定位需要回填的 GOT 槽位。

```bash
$ readelf -r ./hello | grep JUMP_SLOT
  Offset          Info           Type            Sym. Value  Sym. Name + Addend
000000404018  000300000007 R_X86_64_JUMP_SLOT 0000000000000000 printf@GLIBC_2.2.5 + 0
#             ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
#             类型 7 = R_X86_64_JUMP_SLOT
```

`R_X86_64_JUMP_SLOT` 的语义: "在 `Offset` 指向的内存地址 (即某个 GOT 槽位) 处，填入符号 `printf` 的运行时虚拟地址"。这是延迟绑定机制中，动态链接器 `_dl_runtime_resolve` 执行 GOT 写入操作时遵循的指令。

**安全提示 —— RELRO (Read-Only Relocations)**:

GOT 是可写的 RW 段，这使它成为攻击目标: 若攻击者能任意写内存，就可以篡改 GOT 槽位，劫持函数调用流。现代 Linux 开启 Full RELRO (`-Wl,-z,relro,-z,now`) 后，程序启动时**强制提前解析所有符号 (禁用延迟绑定)**，解析完成后将 GOT 标记为只读，彻底封堵 GOT 劫持攻击面。

```bash
# 检查 RELRO 状态
$ checksec --file=./hello
    Arch:     amd64-64-little
    RELRO:    Full RELRO       <-- GOT 在运行时不可写
    Stack:    Canary found
    NX:       NX enabled
    PIE:      PIE enabled
```

---

## 15.5 加载过程: 从 execve 到 \_start

### 15.5.1 内核行为: VMA 的构建

当 shell 执行 `./program` 时，内核的工作流程如下:

**1. `execve()` 系统调用**:
内核接管，摧毁当前进程的地址空间，准备构建新进程。

**2. 读取 ELF Header，定位 INTERP Segment**:
内核解析 Program Header Table，找到 `PT_INTERP` 段，读取其中指定的动态链接器路径 (通常是 `/lib64/ld-linux-x86-64.so.2`)。

**3. 映射 LOAD Segments，创建 VMA**:
对每个 `PT_LOAD` 段，内核调用 `do_mmap()` 在进程虚拟地址空间中创建一个 **VMA (Virtual Memory Area)** 记录:
- 虚拟地址范围: `[VirtAddr, VirtAddr + MemSiz)` (4 KB 页对齐后取整)
- 映射后端: ELF 文件的 `[Offset, Offset + FileSiz)` 区间
- 权限: 依据 `Flg` 字段设置 MMU 页表项的 `R/W/X/NX` 位
- 若 `MemSiz > FileSiz`: 差值部分映射到匿名零页 (对应 `.bss`)

此时**物理内存页尚未实际分配**，VMA 仅是页表的规划蓝图。CPU 首次访问这些虚拟地址时触发缺页中断 (Page Fault)，内核才真正分配物理页并从文件读入数据 (demand paging)。

**4. 设置栈 (Stack) VMA**:
内核在高地址区创建匿名 RW VMA 作为用户栈，将 `argc`, `argv`, `envp`, `auxv` (辅助向量) 按 ABI 规范依次压栈。`auxv` 包含 `AT_ENTRY` (程序入口地址), `AT_PHDR` (Program Header 虚拟地址), `AT_RANDOM` (随机字节) 等关键信息，供动态链接器和 `libc` 使用。

**5. 跳转到动态链接器入口**:
内核将 RIP 设置为 `ld.so` 的入口地址 (不是程序的 `e_entry`)。`ld.so` 在用户态完成所有共享库的加载和符号解析后，最终跳转到程序真正的 `e_entry` 地址，即 `_start`。

### 15.5.2 纠正"main 是程序入口"的错觉

**这是一个流传极广的错误。** `main` 是 C 程序员的入口，不是进程的入口。进程的真正入口是 `_start`，由 `libc` (或 `crt1.o`) 提供。

```bash
$ readelf -h ./hello | grep Entry
  Entry point address:               0x401060   # 这是 _start 的地址, 不是 main
$ nm ./hello | grep -E "_start|main"
0000000000401060 T _start
0000000000401136 T main
```

`_start` 的汇编实现 (精简版):

```asm
; file: crt1.asm (概念性展示, 实际由 libc 提供)
; 意图: 构建 C 运行环境, 提取 argc/argv, 调用 __libc_start_main
; 物理地址变迁: 内核跳入此地址时, RSP 指向栈顶, [RSP] = argc
; 符号逻辑: _start 是 ELF Entry Point, 不是 C 的 main

_start:
    xor    ebp, ebp              ; 标记栈帧链表终结 (ABI 要求)
    pop    rdi                   ; rdi = argc  (从栈顶弹出, 内核已压入)
    mov    rsi, rsp              ; rsi = argv  (pop 后 rsp 指向 argv[0])
    and    rsp, -16              ; 对齐栈到 16 字节边界 (x86-64 ABI 要求)
    push   rax                   ; 补偿对齐, 保持 16 字节对齐 (dummy push)
    push   rsp                   ; 压入 stack_end 参数
    mov    rdx, [rip + _fini@GOTPCREL]  ; rdx = _fini (析构函数指针)
    lea    rcx, [rip + _libc_csu_init]  ; rcx = init 函数数组
    lea    r8,  [rip + _libc_csu_fini]  ; r8  = fini 函数数组
    mov    r9,  rdx              ; r9  = _fini
    lea    rsi, [rip + main@GOTPCREL]   ; 实际上直接传 main 地址
    ; 符号逻辑: main 的地址作为参数传给 __libc_start_main
    call   __libc_start_main     ; 移交控制权给 libc

    ; __libc_start_main 做了什么:
    ; 1. 调用 init 函数 (.init_array 中的构造函数)
    ; 2. 设置 atexit 处理器
    ; 3. 调用 main(argc, argv, envp)
    ; 4. main 返回后调用 exit(return_value)
    ; 注意: __libc_start_main 正常情况下永不返回

    hlt                          ; 保险措施: 若意外到达此处, 停机
```

**内核压栈布局** (程序刚进入 `_start` 时 RSP 指向的位置):

```
高地址
+------------------+
|  环境变量字符串    |  (envp 字符串数据)
+------------------+
|  参数字符串       |  (argv 字符串数据)
+------------------+
|  auxv 数组       |  (辅助向量, AT_NULL 结尾)
+------------------+
|  NULL            |  envp 数组终止符
+------------------+
|  envp[n-1]       |  指向环境变量字符串的指针
|  ...             |
|  envp[0]         |
+------------------+
|  NULL            |  argv 数组终止符
+------------------+
|  argv[argc-1]    |  指向参数字符串的指针
|  ...             |
|  argv[0]         |  (argv[0] = 程序路径)
+------------------+
|  argc            |  <--- RSP 指向此处 (进入 _start 时)
+------------------+
低地址
```

---

## 15.6 综合实战: 二进制手术刀

### 案例 1: 修改 Entry Point，观察崩溃

```bash
# 步骤 1: 编译一个简单程序
$ cat hello.c
#include <stdio.h>
int main() { printf("Hello, ELF!\n"); return 0; }
$ gcc -o hello hello.c

# 步骤 2: 记录原始 Entry Point
$ readelf -h hello | grep Entry
  Entry point address:               0x401060   # _start 的地址

# 步骤 3: 查看 Entry Point 在文件中的偏移 (ELF64 Header 中 e_entry 字段偏移 = 0x18)
$ hexdump -C hello | head -5
00000000  7f 45 4c 46 02 01 01 00  00 00 00 00 00 00 00 00  |.ELF............|
00000010  03 00 3e 00 01 00 00 00  60 10 40 00 00 00 00 00  |..>.....`.@.....|
#                                  ^^^^^^^^^^^^^^^^^^^^^^^
#                                  e_entry = 0x401060 (小端序)

# 步骤 4: 用 hexedit 修改 Entry Point 为 main 的地址 (跳过 _start 初始化)
# main 地址假设为 0x401136
$ printf '\x36\x11\x40\x00\x00\x00\x00\x00' | dd of=hello bs=1 seek=24 count=8 conv=notrunc
# 偏移 24 (0x18) = e_entry 字段位置

# 步骤 5: 运行并观察
$ ./hello
Segmentation fault (core dumped)
# 崩溃原因分析:
# main 被直接调用时, RSP 没有经过 _start 的 16 字节对齐处理
# __libc_start_main 没有被调用, C 运行环境 (stdio 缓冲区等) 未初始化
# printf 内部的 SSE/AVX 指令要求 16 字节栈对齐, 触发 #GP 或 #SS 异常
```

### 案例 2: GDB 单步跟踪 PLT/GOT 跳转瞬间

```asm
; file: plt_trace.asm
; 意图: 调用 printf, 在 PLT jmp 指令处打断点, 观察 GOT 内容变化
; 物理地址变迁: 首次调用时 GOT 槽位指向 PLT stub 内部, 解析后指向 printf 真实地址
; 符号逻辑: 演示延迟绑定从"间接回调"到"直达"的转变

section .data
    fmt     db "counter = %d", 10, 0

section .text
    global main
    extern printf

main:
    push    rbp
    mov     rbp, rsp

    ; 第一次调用 printf
    lea     rdi, [rel fmt]
    mov     esi, 1
    call    printf          ; 此次调用将触发 _dl_runtime_resolve

    ; 第二次调用 printf
    lea     rdi, [rel fmt]
    mov     esi, 2
    call    printf          ; 此次调用直达 printf, GOT 已填入真实地址

    xor     eax, eax
    pop     rbp
    ret
```

```bash
$ nasm -f elf64 plt_trace.asm -o plt_trace.o
$ gcc plt_trace.o -no-pie -o plt_trace   # -no-pie 使地址固定, 便于调试

$ gdb -q ./plt_trace
(gdb) break main
(gdb) run
(gdb) disas 'printf@plt'                 # 查看 printf 的 PLT 跳板
Dump of assembler code for function printf@plt:
   0x401030 <printf@plt+0>:  jmp    QWORD PTR [rip+0x2fca]  # 0x404000 = GOT 槽位地址
   0x401036 <printf@plt+6>:  push   0x0
   0x40103b <printf@plt+11>: jmp    0x401020                 # PLT0 (解析器入口)

(gdb) x/gx 0x404000                      # 查看 GOT 槽位初始值
0x404000 <printf@got.plt>: 0x0000000000401036
# GOT 初始值 = PLT stub 内 push 指令的地址 (0x401036), 即延迟绑定回调

(gdb) break *0x401030                    # 在 PLT jmp 指令设断点
(gdb) continue
(gdb) stepi                              # 单步进入 jmp, 观察跳转目标
# 首次调用: 跳转到 0x401036 -> push -> PLT0 -> _dl_runtime_resolve

(gdb) finish                             # 让 printf 执行完毕
(gdb) x/gx 0x404000                      # 再次查看 GOT 槽位
0x404000 <printf@got.plt>: 0x00007ffff7c5f5e0
# GOT 已被 _dl_runtime_resolve 更新为 printf 在 libc.so 中的真实地址!

(gdb) continue                           # 执行到第二次 printf 调用
(gdb) stepi                              # 此次 jmp 直接跳转到 0x00007ffff7c5f5e0
# 第二次调用: 无需经过解析器, 直达 printf
```

### 案例 3: strip 前后的符号消失与调试困境

```bash
# 步骤 1: 编译并保留调试信息
$ gcc -g -O0 -o hello_debug hello.c

# 步骤 2: 查看文件大小和符号
$ ls -lh hello_debug
-rwxr-xr-x 1 user user 20K hello_debug

$ nm hello_debug | head -20
0000000000404010 B __bss_start
0000000000404010 b completed.0
0000000000404000 D __data_start
0000000000404008 D __dso_handle
0000000000403df8 d _DYNAMIC
0000000000401136 T main          # main 函数地址清晰可见
0000000000401060 T _start

# 步骤 3: strip 掉符号表和 Section 信息
$ cp hello_debug hello_stripped
$ strip hello_stripped
$ ls -lh hello_stripped
-rwxr-xr-x 1 user user 14K hello_stripped   # 文件缩小 (移除了 .symtab, .strtab 等)

# 步骤 4: nm 尝试读取符号
$ nm hello_stripped
nm: hello_stripped: no symbols
# 符号表已消失, nm 无法工作

# 步骤 5: 验证程序仍可运行 (内核只看 Segment, 不需要 Section)
$ ./hello_stripped
Hello, ELF!           # 正常运行

# 步骤 6: 尝试用 GDB 调试 stripped 二进制
$ gdb -q ./hello_stripped
(gdb) break main
Function "main" not defined.
# GDB 无法找到 main 的符号, 只能用地址断点

(gdb) info files     # 查看 entry point
Entry point: 0x401060
(gdb) break *0x401136   # 必须知道 main 的确切地址才能设断点
(gdb) run
Breakpoint 1, 0x0000000000401136 in ?? ()
# 调试器只显示 "??", 无法显示函数名、源码行号、局部变量名
# 这就是 strip 带来的调试困境: 二进制能跑, 但对调试器而言是一片黑暗
```

---

## 15.7 安全/安全注意事项

| 攻击向量 | 根因 | 防御机制 | 工具验证 |
|----------|------|---------|---------|
| GOT 劫持 | GOT 默认可写 (RW Segment) | Full RELRO: 解析完成后 GOT 变只读 | `checksec --file=./prog` |
| Return-to-PLT | PLT 代码可预测 | ASLR + PIE: 每次运行加载基址随机化 | `readelf -h prog \| grep DYN` |
| `.bss`/`.data` shellcode 执行 | 数据段意外被标为可执行 | NX 位 (No-Execute): 数据段 MMU 页不可执行 | `readelf -l prog \| grep GNU_STACK` |
| 符号信息泄露 | `strip` 未被执行 | 发布二进制前执行 `strip --strip-all` | `nm prog` 返回 "no symbols" |
| 延迟绑定竞争 | 多线程首次调用时 `_dl_runtime_resolve` 非原子 | glibc 内部使用锁保护, 但 `LD_BIND_NOW=1` 可强制提前绑定 | `LD_BIND_NOW=1 ./prog` |

```bash
# 检查二进制的完整安全属性
$ checksec --file=./hello
[*] '/path/to/hello'
    Arch:     amd64-64-little
    RELRO:    Full RELRO
    Stack:    Canary found
    NX:       NX enabled
    PIE:      PIE enabled
    Stripped: No
```

---

## 15.8 本章知识图谱

```
ELF 文件
├── 磁盘视图 (Section)
│   ├── .text        (R-X, 机器指令)
│   ├── .rodata      (R--, 常量)
│   ├── .data        (RW-, 已初始化变量)
│   ├── .bss         (RW-, NOBITS: 磁盘无字节, 内存零填充)
│   ├── .plt         (R-X, 跳板代码)
│   ├── .got.plt     (RW-, 运行时指针数组)
│   └── .rela.text   (链接期重定位地图, 链接后丢弃)
│
├── 执行视图 (Segment / Program Header)
│   ├── LOAD R-E     (代码段, 4KB 对齐)
│   ├── LOAD RW-     (数据段, p_memsz > p_filesz -> 零填充 .bss)
│   ├── INTERP       (动态链接器路径: /lib64/ld-linux-x86-64.so.2)
│   └── DYNAMIC      (动态链接元信息)
│
└── 加载流程
    ├── execve() -> 内核解析 ELF Header
    ├── mmap LOAD Segments -> 创建 VMA (Demand Paging)
    ├── 跳转到 ld.so -> 加载共享库, 填充 GOT (或 Full RELRO)
    └── 跳转到 _start -> __libc_start_main -> main()
                          |
                          └── 延迟绑定: 首次 PLT -> GOT (fallback) -> _dl_runtime_resolve
                                        后续: PLT -> GOT (直达)
```

---

## 本章小结

ELF 不是一种简单的"可执行文件格式"，它是一套精密设计的**二进制合约**，协调了编译器、汇编器、链接器、动态加载器和内核五个层次的工程决策。

理解 ELF 后，你具备了:

1. **诊断链接错误的底层视角**: 看到 `undefined reference` 就能定位到重定位表的空洞问题。
2. **理解共享库加载的本质**: PLT/GOT 不是"魔法"，是工程上对"运行时地址不确定"问题的系统性解决方案。
3. **掌握安全分析的基础工具链**: `readelf`, `objdump`, `nm`, `checksec` 是逆向工程和安全审计的一阶工具。
4. **建立内核视角**: 内核只关心 Segment，不关心 Section；物理内存按需分配 (Page Fault 驱动)，而非一次性加载。
