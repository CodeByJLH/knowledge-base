# 计算机启动全景技术参考手册
## From Power-On to OS Kernel Handoff: A Complete Firmware Engineering Reference

> **文档级别**：固件开发工程师参考手册 · Revision 3.2  
> **适用范围**：Legacy BIOS / UEFI PI Architecture / EDK II Framework  
> **编写基准**：Intel® Platform Innovation Framework for EFI Specification 0.91 · UEFI Specification 2.10 · IBM PC BIOS Technical Reference

---

# 1. Legacy BIOS 的灵魂

## 1.1 CPU 上电与 16 位实模式（Real Mode）

### 1.1.1 为何 CPU 启动于实模式

Intel x86 架构自 8086 处理器（1978年）以来，为保持向后兼容性，所有 x86/x86-64 处理器在上电或硬件复位（RESET# 引脚拉低）后，均强制进入 **16 位实模式（16-bit Real Mode）**。即便是现代的 Intel Core 或 AMD Ryzen 处理器，其物理硬件中仍内嵌了一个完整的"虚拟 8086 核心"，在固件完成初始化前以此模式运行。

**实模式的核心约束如下：**

| 属性 | 规格 |
|------|------|
| 地址总线宽度 | 20 位（A0–A19） |
| 可寻址物理内存上限 | $2^{20} = 1\,\text{MiB}$（地址范围 $\texttt{0x00000}$–$\texttt{0xFFFFF}$） |
| 寄存器宽度 | 16 位（AX, BX, CX, DX 等） |
| 内存保护机制 | **无**（任意代码可读写任意物理地址） |
| 分段机制 | 段寄存器 × 16 + 偏移量 = 物理地址 |

**实模式物理地址计算公式：**

$$\text{Physical Address} = \text{Segment} \times 16 + \text{Offset} = \text{Segment} \times \texttt{0x10} + \text{Offset}$$

例如，段寄存器 $CS = \texttt{0xF000}$，$IP = \texttt{0xFFF0}$，则对应物理地址为：

$$\texttt{0xF000} \times \texttt{0x10} + \texttt{0xFFF0} = \texttt{0xF0000} + \texttt{0xFFF0} = \texttt{0xFFFF0}$$

### 1.1.2 复位向量（Reset Vector）：`0xFFFF0`

CPU 在 RESET# 信号撤销后，寄存器状态被硬件强制初始化为：

```
CS  = 0xF000   (段寄存器，隐藏基址寄存器被加载为 0xFFFF0000)
IP  = 0xFFF0   (指令指针)
```

> **注意（x86-64 细节）**：在 64 位处理器中，CS 的隐藏描述符高速缓冲寄存器（Shadow Register）的基址被设置为 `0xFFFF0000`，而非传统的 `0xF0000`。因此真实的第一条指令物理地址为 `0xFFFFFFF0`（4 GiB 顶部下方 16 字节处）。主板制造商通过 **地址回绕（Address Wrap-around）** 和 **PAM（Programmable Attribute Map）寄存器** 将该地址映射至 ROM/Flash 芯片。

**复位向量处的内容**（典型 BIOS ROM 布局）：

```
物理地址 0xFFFF0:  EA F0 E0 00 F0    ; JMP FAR 0xF000:0xE0F0  (长跳转至 BIOS 主体)
```

这一 `FAR JMP` 指令将控制权转移至 BIOS ROM 中的真正入口点，开始执行 **POST（Power-On Self-Test）** 流程。

**物理内存低端 1 MiB 布局（Legacy BIOS 时代）：**

```
物理地址范围               大小       用途
─────────────────────────────────────────────────────────────
0x00000 – 0x003FF          1 KiB      IVT (中断向量表)
0x00400 – 0x004FF          256 B      BDA (BIOS Data Area)
0x00500 – 0x07BFF         ~30 KiB     自由内存（通用）
0x07C00 – 0x07DFF          512 B      MBR 加载区
0x07E00 – 0x9FBFF        ~608 KiB     自由内存（扩展）
0x9FC00 – 0x9FFFF          1 KiB      EBDA (Extended BIOS Data Area)
0xA0000 – 0xBFFFF        128 KiB      VGA 显存映射
0xC0000 – 0xC7FFF         32 KiB      VGA BIOS ROM
0xC8000 – 0xEFFFF        ~160 KiB     扩展 ROM（网卡/SCSI Option ROM）
0xF0000 – 0xFFFFF         64 KiB      BIOS ROM（主体）
```

---

## 1.2 IVT（中断向量表）与软中断机制

### 1.2.1 IVT 结构

**中断向量表（Interrupt Vector Table, IVT）** 位于物理地址 $\texttt{0x00000}$–$\texttt{0x003FF}$，共 $1\,\text{KiB}$。包含 **256 个中断向量**，每个向量占 **4 字节**（2 字节偏移量 + 2 字节段地址，小端序存储）：

$$\text{IVT Entry Address} = \text{INT\_Number} \times 4$$

**IVT 向量结构（每条 4 字节）：**

```
偏移 +0: OFFSET_LOW   (低字节)
偏移 +1: OFFSET_HIGH  (高字节)
偏移 +2: SEGMENT_LOW  (低字节)
偏移 +3: SEGMENT_HIGH (高字节)
```

例如 `INT 13h`（磁盘服务）的向量存储于物理地址：

$$\texttt{0x13} \times 4 = \texttt{0x4C}$$

即 $\texttt{0x0000:0x004C}$，从该地址读取 4 字节，即可得到磁盘 BIOS 服务例程的入口地址。

### 1.2.2 关键 BIOS 中断服务详解

| INT 号 | AH 功能码 | 服务名称 | 功能描述 |
|--------|-----------|----------|----------|
| `INT 10h` | `0x00` | Video Service | 设置显示模式 |
| `INT 10h` | `0x0E` | Teletype Output | 输出字符至屏幕 |
| `INT 13h` | `0x00` | Reset Disk System | 复位磁盘控制器 |
| `INT 13h` | `0x02` | Read Sectors (CHS) | **CHS 模式读取扇区** |
| `INT 13h` | `0x42` | Extended Read (LBA) | **LBA 扩展读取**（Int13h Extensions） |
| `INT 15h` | `0xE820` | Memory Map | 获取系统内存映射 |
| `INT 16h` | `0x00` | Keyboard Read | 读取键盘输入 |
| `INT 1Ah` | `0x00` | Get System Time | 读取实时时钟 |

### 1.2.3 `INT 13h` 磁盘读取调用规范（CHS 模式）

```nasm
; INT 13h / AH=02h - 读取磁盘扇区（CHS 模式）
; 调用约定：
;   AH = 02h          (功能号：读扇区)
;   AL = 扇区数量     (要读取的扇区数)
;   CH = 柱面号低8位  Cylinder[7:0]
;   CL = 扇区号[5:0] + 柱面号高2位[7:6]   Sector[5:0] | Cylinder[9:8]
;   DH = 磁头号       Head
;   DL = 驱动器号     (0x00=软驱A, 0x80=硬盘0, 0x81=硬盘1)
;   ES:BX = 目标缓冲区段:偏移地址

mov ah, 0x02        ; 读扇区功能
mov al, 0x01        ; 读取 1 个扇区
mov ch, 0x00        ; 柱面 0
mov cl, 0x01        ; 扇区 1（注意：扇区号从 1 开始，不是 0）
mov dh, 0x00        ; 磁头 0
mov dl, 0x80        ; 第一块硬盘
mov bx, 0x7C00      ; 缓冲区偏移（ES 已设为 0x0000）
int 0x13            ; 调用 BIOS 中断
jc  disk_error      ; CF=1 表示错误
```

---

## 1.3 `0x7C00` 的秘密：MBR 加载地址的历史根源

### 1.3.1 地址选择的历史决策

`0x7C00` 这个地址并非技术最优选择，而是 **IBM PC（1981年）BIOS 工程师在 32 KiB 内存约束下的一次工程权衡**：

**推导过程：**

1. IBM PC 最低内存配置为 $32\,\text{KiB}$，对应地址范围 $\texttt{0x0000}$–$\texttt{0x7FFF}$。
2. IVT + BDA 占用 $\texttt{0x0000}$–$\texttt{0x04FF}$（约 $1.25\,\text{KiB}$）。
3. 引导扇区大小为 $512\,\text{B} = \texttt{0x200}$ 字节。
4. 引导程序可能需要栈空间，栈向低地址增长。
5. 工程师决定将 MBR 放在 $32\,\text{KiB}$ 顶部下方 $512\,\text{B}$ 处，为引导代码的栈空间预留地址区间。

$$\text{MBR Load Address} = 32\,\text{KiB} - 512\,\text{B} = \texttt{0x8000} - \texttt{0x0200} = \texttt{0x7E00}$$

**但实际选择的是 `0x7C00`，原因是：**

$$\texttt{0x7C00} = \texttt{0x7E00} - \texttt{0x200}$$

工程师在 MBR 代码 (`0x7C00`–`0x7DFF`) 之上预留了另一个 512 字节缓冲区 (`0x7E00`–`0x7FFF`)，供 MBR 代码将自身搬移或加载次级引导扇区使用。

### 1.3.2 BIOS 加载 MBR 的完整流程

```
POST 完成
    │
    ▼
BIOS 按照 Boot Order 枚举可引导设备
    │
    ▼
对选定设备调用 INT 13h/AH=02h
    读取 LBA 0（物理第一扇区，512 字节）
    目标地址：0x0000:0x7C00
    │
    ▼
检查最后两字节是否为魔数 0x55AA
    ├── 否：标记该设备不可引导，尝试下一设备
    └── 是：执行 FAR JMP 0x0000:0x7C00
               将控制权交给 MBR 引导代码
```

**汇编级实现（BIOS 内部伪代码）：**

```nasm
; BIOS 内部 MBR 加载逻辑（简化）
load_mbr:
    xor  ax, ax
    mov  es, ax           ; ES = 0x0000
    mov  bx, 0x7C00       ; 目标偏移地址

    mov  ah, 0x02         ; INT 13h 读扇区
    mov  al, 0x01         ; 读 1 扇区（512 字节）
    mov  ch, 0x00         ; Cylinder 0
    mov  cl, 0x01         ; Sector 1
    mov  dh, 0x00         ; Head 0
    mov  dl, [boot_drive] ; 引导设备号
    int  0x13
    jc   try_next_device

    ; 验证魔数 0x55AA
    cmp  word [0x7DFE], 0xAA55
    jne  try_next_device

    ; 跳转执行 MBR
    jmp  0x0000:0x7C00
```

---

# 2. 磁盘扇区的微观结构

## 2.1 MBR（主引导记录）深度拆解

MBR 是磁盘 LBA 0 的 512 字节扇区，其二进制结构精确定义如下：

```
字节偏移       大小        名称                  说明
────────────────────────────────────────────────────────────────
0x000–0x1BD   446 B       Bootstrap Code        引导程序机器码
0x1BE–0x1CD    16 B       Partition Entry #1    分区表条目 1
0x1CE–0x1DD    16 B       Partition Entry #2    分区表条目 2
0x1DE–0x1ED    16 B       Partition Entry #3    分区表条目 3
0x1EE–0x1FD    16 B       Partition Entry #4    分区表条目 4
0x1FE          0x55       Magic Byte Low        引导签名低字节
0x1FF          0xAA       Magic Byte High       引导签名高字节
```

### 2.1.1 446 字节引导代码区

```
物理结构（字节偏移 0x000–0x1BD）：
┌─────────────────────────────────────────────────────────────┐
│  EB 5A 90  ...  (x86 机器码：短跳转 + NOP padding)          │
│                                                             │
│  [引导加载程序逻辑]                                          │
│  1. 关中断，建立栈（通常 SS:SP = 0x0000:0x7C00）             │
│  2. 将自身从 0x7C00 搬移至 0x0600（避免与 VBR 加载冲突）     │
│  3. 扫描 DPT，寻找 Status=0x80 的活动分区                    │
│  4. 读取活动分区 PBR/VBR 至 0x7C00                           │
│  5. 验证 0x55AA 魔数                                         │
│  6. JMP 0x0000:0x7C00 交出控制权                             │
│                                                             │
│  ...  00 00 00 00  (末尾 padding 至 0x1BD)                   │
└─────────────────────────────────────────────────────────────┘
```

### 2.1.2 DPT（磁盘分区表）每条目的二进制结构

每个分区表条目（Partition Table Entry）占 **16 字节**：

```
字节偏移（条目内）   大小    字段名              说明
──────────────────────────────────────────────────────────────
+0x00              1 B    Status             0x80=活动/可引导, 0x00=非活动
+0x01              1 B    CHS_Start_Head     起始磁头
+0x02              1 B    CHS_Start_Sector   起始扇区[5:0] + 柱面高位[7:6]
+0x03              1 B    CHS_Start_Cylinder 起始柱面低8位
+0x04              1 B    Partition_Type     分区类型（见下表）
+0x05              1 B    CHS_End_Head       结束磁头
+0x06              1 B    CHS_End_Sector     结束扇区 + 柱面高位
+0x07              1 B    CHS_End_Cylinder   结束柱面低8位
+0x08              4 B    LBA_Start          起始 LBA 地址（小端 uint32）
+0x0C              4 B    LBA_Size           分区扇区总数（小端 uint32）
```

**常见分区类型代码（Partition Type Byte）：**

| 类型码 | 文件系统/用途 |
|--------|--------------|
| `0x00` | 空条目（未使用） |
| `0x05` | 扩展分区（CHS 寻址） |
| `0x07` | NTFS / exFAT / HPFS |
| `0x0B` | FAT32（CHS 寻址） |
| `0x0C` | FAT32（LBA 寻址） |
| `0x0F` | 扩展分区（LBA 寻址） |
| `0x82` | Linux Swap |
| `0x83` | Linux 原生（ext2/3/4/xfs 等） |
| `0x8E` | Linux LVM |
| `0xEE` | GPT 保护性 MBR（Protective MBR） |
| `0xEF` | EFI 系统分区（ESP） |

### 2.1.3 魔数 `0x55AA` 的位级意义

```
内存存储（小端序）：
地址 0x1FE: 0x55 = 0101 0101b
地址 0x1FF: 0xAA = 1010 1010b

组合为 16 位字（CPU 视角，小端读取）：
[0x1FF][0x1FE] = 0xAA55

注意：x86 汇编中 CMP WORD PTR [0x7DFE], 0xAA55 因小端序
实际比较内存中 [0x7DFE]=0x55, [0x7DFF]=0xAA
```

$\texttt{0x55AA}$ 在位级上具有完美的互补特性（高字节低字节互为按位取反），历史上曾用于电气层面的信号完整性测试。

---

## 2.2 扇区寻址：CHS vs. LBA

### 2.2.1 CHS（柱面/磁头/扇区）寻址

CHS 寻址是早期机械磁盘的物理寻址方式，直接对应磁盘的物理几何结构：

- **C（Cylinder，柱面）**：同轴所有盘面上相同半径的磁道集合，范围 $0$ 到 $C_{max}-1$
- **H（Head，磁头/盘面）**：读写磁头编号（对应盘面），范围 $0$ 到 $H_{max}-1$
- **S（Sector，扇区）**：磁道上的扇区编号，**从 1 开始**，范围 $1$ 到 $S_{max}$

**CHS 三元组转换为线性扇区号（LBA）的公式：**

$$\text{LBA} = (C \times H_{max} + H) \times S_{max} + (S - 1)$$

**逆变换（LBA → CHS）：**

$$C = \left\lfloor \frac{\text{LBA}}{H_{max} \times S_{max}} \right\rfloor$$

$$H = \left\lfloor \frac{\text{LBA} \bmod (H_{max} \times S_{max})}{S_{max}} \right\rfloor$$

$$S = (\text{LBA} \bmod S_{max}) + 1$$

**CHS 寻址极限（INT 13h 传统调用）：**

| 参数 | BIOS INT 13h 位宽限制 | 最大值 |
|------|----------------------|--------|
| Cylinder | 10 位（$2^{10}$） | 1023 |
| Head | 8 位（$2^8$） | 255 |
| Sector | 6 位（$2^6 - 1$） | 63 |

$$\text{最大可寻址容量}_{CHS} = 1024 \times 255 \times 63 \times 512\,\text{B} \approx 7.84\,\text{GiB}$$

这就是著名的 **"8 GiB CHS 障碍"** 的来源。

### 2.2.2 LBA（逻辑块地址）寻址

LBA 将磁盘抽象为从 $\texttt{LBA}=0$ 开始线性编号的扇区序列，完全屏蔽物理几何细节：

$$\text{物理字节偏移} = \text{LBA} \times \text{Sector\_Size}$$

标准扇区大小为 $512\,\text{B}$，高级格式（Advanced Format）磁盘原生扇区为 $4096\,\text{B}$（$4K$ 扇区）。

**LBA28 vs. LBA48 对比：**

| 规格 | LBA28（ATA-1 ~ ATA-5） | LBA48（ATA-6+，2003年） |
|------|------------------------|------------------------|
| 地址位宽 | 28 位 | 48 位 |
| 最大扇区数 | $2^{28} = 268{,}435{,}456$ | $2^{48} = 281{,}474{,}976{,}710{,}656$ |
| 最大容量（512B扇区） | $128\,\text{GiB}$ | $128\,\text{PiB}$ |
| INT 13h 扩展接口 | Int 13h Extensions v1.x | Int 13h Extensions v3.0 |

**INT 13h 扩展读取（LBA 模式）调用规范：**

```nasm
; INT 13h / AH=42h - 扩展读扇区（LBA）
; 需要填充 Disk Address Packet (DAP) 结构
DAP:
    db  0x10        ; 结构大小（16 字节）
    db  0x00        ; 保留
    dw  0x0001      ; 读取扇区数
    dw  0x7C00      ; 目标缓冲区偏移
    dw  0x0000      ; 目标缓冲区段
    dq  0x000000000000000 ; 起始 LBA（64位）

    mov ah, 0x42
    mov dl, 0x80        ; 驱动器号
    mov si, DAP         ; DS:SI 指向 DAP
    int 0x13
```

---

## 2.3 启动链条：从 MBR 到 PBR/VBR

### 2.3.1 完整启动链路拓扑

```
BIOS POST
    │
    ▼  INT 13h 读取 LBA 0
MBR（0x7C00）
    │  扫描 DPT，找到 Status=0x80 的活动分区
    │  读取该分区起始 LBA 扇区
    ▼  
PBR/VBR（Partition Boot Record / Volume Boot Record）
    │  加载到 0x7C00
    │  识别文件系统结构（FAT32 BPB / NTFS BPB）
    │  定位并加载引导加载程序第二阶段
    ▼
二级引导加载程序（Stage 2 Bootloader）
    ├── GRUB 的 core.img
    ├── Windows 的 bootmgr
    └── Syslinux 的 ldlinux.sys
    │  切换到保护模式 / 长模式
    │  加载内核镜像
    ▼
OS 内核
```

### 2.3.2 FAT32 PBR 的 BIOS Parameter Block（BPB）

FAT32 分区的第一扇区（PBR）包含 BPB，定义了文件系统几何参数：

```
字节偏移    大小    字段                     说明
──────────────────────────────────────────────────────
+0x00       3 B    Jump_Boot               EB xx 90（跳转+NOP）
+0x03       8 B    OEM_Name                "MSDOS5.0" 等
+0x0B       2 B    Bytes_Per_Sector        通常 512 或 4096
+0x0D       1 B    Sectors_Per_Cluster     簇大小（2的幂次）
+0x0E       2 B    Reserved_Sectors        保留扇区数（含 BPB）
+0x10       1 B    Num_FATs                FAT 表数量（通常 2）
+0x11       2 B    Root_Entry_Count        FAT12/16 根目录条目数（FAT32=0）
+0x20       4 B    Total_Sectors_32        总扇区数（32 位）
+0x24       4 B    FAT_Size_32             每个 FAT 表的扇区数（FAT32 专用）
+0x2C       4 B    Root_Cluster            根目录起始簇号（通常 2）
```

---

# 3. UEFI 现代化演进——PI 七阶段全解析

## 3.1 UEFI PI 架构总览

UEFI **Platform Initialization（PI）规范** 定义了从硬件上电到操作系统加载的完整固件执行模型。整体架构分为七个阶段，形成严格的有序状态机：

```
上电/复位
    │
    ▼
┌───────────┐
│    SEC    │  Security Phase          无 RAM，仅 CPU Cache
└─────┬─────┘
      │
      ▼
┌───────────┐
│    PEI    │  Pre-EFI Initialization  内存初始化，极简执行环境
└─────┬─────┘
      │
      ▼
┌───────────┐
│    DXE    │  Driver Execution Env.   完整固件服务，驱动加载
└─────┬─────┘
      │
      ▼
┌───────────┐
│    BDS    │  Boot Device Selection   用户交互，选择启动设备
└─────┬─────┘
      │
      ▼
┌───────────┐
│    TSL    │  Transient System Load   OS Loader 运行阶段
└─────┬─────┘
      │
      ▼
┌───────────┐
│    RT     │  Runtime                 OS 接管后，固件运行时服务
└─────┬─────┘
      │
      ▼
┌───────────┐
│    AL     │  After Life             系统重启/关机处理
└───────────┘
```

---

## 3.2 SEC（Security Phase）：在混沌中建立秩序

### 3.2.1 阶段入口条件

SEC 是 CPU 复位后执行的**第一段固件代码**，运行于极度受限的环境：

- **无可用 DRAM**（内存控制器未初始化）
- **无可用栈**（栈需要 RAM）
- **CPU 处于实模式**（x86）或特权模式（ARM）
- **仅有处理器寄存器和 CPU 内部缓存可用**

### 3.2.2 Temporary RAM（Stack-on-Cache / CAR）

SEC 阶段最关键的技术是 **Cache-As-RAM（CAR）**，也称 **No-Evict Mode（NEM）**。

**原理：** 将 CPU L1/L2 Cache 配置为非回写模式（No-Evict），使其像普通 SRAM 一样工作，为 PEI 阶段的 C 代码提供栈空间。

**Intel 平台 CAR 初始化（汇编级关键步骤）：**

```nasm
; Step 1: 禁用 Cache（CR0.CD=1, CR0.NW=0）
mov  eax, cr0
or   eax, 0x40000000    ; 设置 CD 位
and  eax, 0xBFFFFFFF    ; 清除 NW 位（允许写入但不回写）
mov  cr0, eax

; Step 2: 使 Cache 无效（INVD 指令）
invd

; Step 3: 设置 MTRR，将 Flash 区域设为 UC（Uncacheable）
;         将 CAR 目标区域设为 WB（Write-Back）
; ... MTRR 配置代码 ...

; Step 4: 启用 Cache（CR0.CD=0）
mov  eax, cr0
and  eax, 0x9FFFFFFF    ; 清除 CD 和 NW 位
mov  cr0, eax

; Step 5: 写入 CAR 区域以"填充"缓存
;         （确保后续读写命中 Cache，不触发总线事务）
mov  edi, CAR_BASE      ; 例如 0xFEF00000
mov  ecx, CAR_SIZE / 4  ; 字节数 / 4
xor  eax, eax
rep  stosd              ; 以 0 填充，使 Cache Line 有效

; Step 6: 设置栈指针
mov  esp, CAR_BASE + CAR_SIZE   ; 栈顶
```

**CAR 典型参数（Intel 第6~13代平台）：**

| 参数 | 值 |
|------|----|
| CAR 基址 | 平台相关，典型 `0xFEF00000` |
| CAR 大小 | 256 KiB – 1 MiB |
| Cache 级别 | L2（部分平台利用 LLC） |

### 3.2.3 SEC 的核心职责

1. **处理器微代码更新（Microcode Update）**：从 Flash 中加载最新微码，修复 CPU 已知勘误（Errata）。
2. **建立 Temporary RAM**：如上所述，使用 CAR 技术。
3. **验证 PEI 代码完整性**：可选的 Secure Boot 链起点，对 PEI Core 的哈希进行验证。
4. **传递 HOB（Hand-Off Block）**：向 PEI 传递平台早期信息（CPU 型号、固件卷位置等）。
5. **调用 PEI Core 入口点**：以 C 语言调用约定跳入 PEI。

---

## 3.3 PEI（Pre-EFI Initialization）：内存初始化

### 3.3.1 PEI 执行环境

PEI 在 SEC 建立的 Temporary RAM 上运行，具备：
- C 语言执行环境（有栈）
- 只读访问 Flash（通过 XIP，Execute in Place）
- **目标：初始化主板 DRAM，使永久性 RAM 可用**

### 3.3.2 PPI（PEI Protocol Interface / PEIM-to-PEIM Interface）

PEI 阶段的模块间通信依赖 **PPI（PEI Module Interface）** 机制，这是 DXE Protocol 的前驱形态：

```c
// PPI 核心数据结构（EDK II）
typedef struct {
  EFI_GUID  *Guid;      // PPI 的唯一 GUID 标识符
  VOID      *Ppi;       // 指向 PPI 接口结构的指针
} EFI_PEI_PPI_DESCRIPTOR;

// 通过 PEI Services 安装 PPI
EFI_STATUS
EFIAPI
PeiInstallPpi (
  IN CONST EFI_PEI_SERVICES    **PeiServices,
  IN CONST EFI_PEI_PPI_DESCRIPTOR *PpiList
);

// 通过 GUID 定位 PPI
EFI_STATUS
EFIAPI
PeiLocatePpi (
  IN CONST EFI_PEI_SERVICES    **PeiServices,
  IN CONST EFI_GUID            *Guid,
  IN UINTN                     Instance,
  IN OUT EFI_PEI_PPI_DESCRIPTOR **PpiDescriptor,
  IN OUT VOID                  **Ppi
);
```

### 3.3.3 DRAM 初始化流程（MRC：Memory Reference Code）

```
PEI Core 启动
    │
    ├─► 加载 Platform PEIM（主板硬件初始化）
    │
    ├─► 加载 MRC PEIM（Memory Reference Code）
    │       │
    │       ├── SPD（Serial Presence Detect）读取
    │       │   通过 SMBUS 读取内存条 EEPROM
    │       │   获取：频率、时序（CL/tRCD/tRP/tRAS）、电压、容量
    │       │
    │       ├── XMP/EXPO Profile 解析（超频规格）
    │       │
    │       ├── 内存控制器寄存器编程（MCH/IMC）
    │       │
    │       ├── ZQ 校准、Write Leveling、Read Training
    │       │
    │       └── 内存测试（BIST）
    │
    ├─► 内存可用后：切换栈到永久 RAM
    │   （TempRam Teardown，关闭 CAR，使 Cache 正常工作）
    │
    ├─► 建立完整 HOB（Hand-Off Block）列表
    │   EFI_HOB_MEMORY_ALLOCATION 记录内存映射
    │
    └─► 调用 DXE IPL（Initial Program Loader） PPI
        跳入 DXE 阶段
```

### 3.3.4 HOB（Hand-Off Block）列表

HOB 是 PEI 向 DXE 传递环境信息的标准机制，本质是内存中的链表：

```c
// HOB 列表头部
typedef struct {
  UINT16  HobType;       // HOB 类型标识
  UINT16  HobLength;     // 本 HOB 的字节长度
  UINT32  Reserved;
} EFI_HOB_GENERIC_HEADER;

// 关键 HOB 类型
#define EFI_HOB_TYPE_HANDOFF              0x0001  // 基础信息
#define EFI_HOB_TYPE_MEMORY_ALLOCATION    0x0002  // 内存分配记录
#define EFI_HOB_TYPE_RESOURCE_DESCRIPTOR  0x0003  // 内存资源描述
#define EFI_HOB_TYPE_GUID_EXTENSION       0x0004  // 厂商扩展
#define EFI_HOB_TYPE_END_OF_HOB_LIST      0xFFFF  // 链表终结符
```

---

## 3.4 DXE（Driver Execution Environment）：固件的核心舞台

### 3.4.1 DXE 架构概述

DXE 是 UEFI 固件中**功能最丰富、执行时间最长**的阶段。此时系统已具备完整的 DRAM，DXE Core 建立起完整的固件执行环境：

- **EFI Boot Services**：内存分配、事件驱动、镜像加载等
- **EFI Runtime Services**：时钟、变量、重置等（OS 运行后仍可调用）
- **Protocol 机制**：基于 GUID 的接口发现与通信框架

### 3.4.2 Protocol 机制详解

UEFI Protocol 是 DXE 阶段模块间通信的核心范式，本质是**接口指针的 GUID 注册与查找**：

```c
// Protocol 接口安装
EFI_STATUS
EFIAPI
gBS->InstallProtocolInterface (
  IN OUT EFI_HANDLE               *Handle,        // 关联句柄
  IN     EFI_GUID                 *Protocol,      // Protocol GUID
  IN     EFI_INTERFACE_TYPE       InterfaceType,  // 通常 EFI_NATIVE_INTERFACE
  IN     VOID                     *Interface      // Protocol 接口指针
);

// Protocol 接口查找
EFI_STATUS
EFIAPI
gBS->LocateProtocol (
  IN  EFI_GUID  *Protocol,    // 目标 Protocol 的 GUID
  IN  VOID      *Registration, // 可选，通知注册令牌
  OUT VOID      **Interface   // 返回的接口指针
);
```

**关键内置 Protocol 列表：**

| Protocol GUID 符号名 | 功能描述 |
|----------------------|----------|
| `gEfiBlockIoProtocolGuid` | 块设备读写抽象（磁盘/USB/NVMe） |
| `gEfiDiskIoProtocolGuid` | 字节级磁盘 I/O 抽象 |
| `gEfiSimpleFileSystemProtocolGuid` | FAT 文件系统访问 |
| `gEfiLoadedImageProtocolGuid` | 已加载 EFI 镜像信息 |
| `gEfiGraphicsOutputProtocolGuid` | GOP 图形输出（替代 VGA INT 10h） |
| `gEfiPciIoProtocolGuid` | PCI 设备 I/O 访问 |
| `gEfiUsbIoProtocolGuid` | USB 设备通信 |
| `gEfiTcg2ProtocolGuid` | TPM 2.0 接口 |
| `gEfiSecurityArchProtocolGuid` | 安全架构（Secure Boot） |

### 3.4.3 DXE 驱动类型

| 驱动类型 | DEPEX 依赖 | 销毁时机 | 典型用途 |
|----------|-----------|---------|----------|
| `DXE_DRIVER` | Protocol GUID | BDS/OS 加载 | 通用驱动 |
| `DXE_RUNTIME_DRIVER` | Protocol GUID | **永不销毁** | RT 服务驱动（NVRAM/RTC） |
| `DXE_SMM_DRIVER` | SMM Protocol | 永不销毁 | 系统管理模式服务 |
| `UEFI_DRIVER` | 按需绑定 | 设备卸载 | 符合 UEFI Driver Model |
| `UEFI_APPLICATION` | 无 | 运行结束 | Shell 应用、引导程序 |

### 3.4.4 DXE 分发器（Dispatcher）

DXE Core 包含一个**分发器（Dispatcher）**，负责按依赖关系（DEPEX：Dependency Expression）的拓扑排序加载驱动：

```c
// DEPEX 指令示例（二进制字节码）
//  检查 gEfiPciRootBridgeIoProtocolGuid 是否已存在
0x02   // PUSH GUID
<16 bytes of EFI_GUID>
0x08   // END
```

分发器工作循环：
1. 扫描固件卷（Firmware Volume, FV）中所有 DXE 驱动
2. 评估每个驱动的 DEPEX 表达式
3. 加载所有依赖满足的驱动，执行其 `EntryPoint`
4. 重复步骤 2-3 直至无可加载驱动
5. 转入 BDS 阶段

---

## 3.5 BDS（Boot Device Selection）：选择启动目标

### 3.5.1 BDS 的核心职责

BDS 阶段的主要任务是**将固件状态过渡到操作系统加载器**：

1. 初始化控制台设备（GOP 视频输出、USB 键盘）
2. 处理 NVRAM 中的 `BootOrder` 和 `Boot####` 变量
3. 按序尝试启动各 Boot Option
4. 提供用户界面（固件设置 / BIOS Setup）
5. 定位 EFI 系统分区（ESP）中的 `.efi` 加载器文件
6. 使用 `gBS->LoadImage()` + `gBS->StartImage()` 启动 EFI 应用

### 3.5.2 NVRAM 引导变量结构

UEFI NVRAM 变量以键值对形式存储于 Flash 中：

```
变量名: BootOrder
命名空间 GUID: {8BE4DF61-93CA-11D2-AA0D-00E098032B8C}  (EFI_GLOBAL_VARIABLE)
数据格式: UINT16 数组，按优先级排列

示例: BootOrder = {0x0000, 0x0001, 0x0003}
     →  先尝试 Boot0000，再 Boot0001，再 Boot0003

变量名: Boot0000
数据格式: EFI_LOAD_OPTION 结构
```

**`EFI_LOAD_OPTION` 结构：**

```c
typedef struct {
  UINT32     Attributes;       // LOAD_OPTION_ACTIVE 等标志位
  UINT16     FilePathListLength; // FilePathList 的字节长度
  // CHAR16  Description[];    // 可变长度，以 L'\0' 结尾的 Unicode 描述
  // EFI_DEVICE_PATH_PROTOCOL FilePathList[]; // 设备路径
  // UINT8   OptionalData[];   // 可选数据（传给加载器的参数）
} EFI_LOAD_OPTION;
```

### 3.5.3 EFI 系统分区（ESP）与 `.efi` 文件

ESP 是 GPT 磁盘上类型为 `{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}` 的 FAT32 分区，包含标准路径的 EFI 引导加载程序：

```
ESP 分区（FAT32）
└── EFI/
    ├── BOOT/
    │   ├── BOOTX64.EFI      ← x86-64 默认引导路径（Fallback）
    │   ├── BOOTIA32.EFI     ← IA-32
    │   └── BOOTAA64.EFI     ← AArch64
    ├── Microsoft/
    │   └── Boot/
    │       └── bootmgfw.efi ← Windows Boot Manager
    ├── ubuntu/
    │   └── shimx64.efi      ← Ubuntu Shim（Secure Boot 签名垫片）
    └── refind/
        └── refind_x64.efi   ← rEFInd 引导管理器
```

**默认引导路径**（无 NVRAM 记录时的 Fallback）：

$$\text{x86-64:} \quad \texttt{\textbackslash EFI\textbackslash BOOT\textbackslash BOOTX64.EFI}$$

---

## 3.6 TSL（Transient System Load）、RT（Runtime）、AL（After Life）

### 3.6.1 TSL（瞬态系统加载阶段）

TSL 阶段始于 UEFI OS Loader（如 `bootmgfw.efi` 或 `grubx64.efi`）执行，终于其调用 `ExitBootServices()`：

**关键事件：**

1. OS Loader 调用 `gBS->GetMemoryMap()` 获取完整内存映射（E820 的现代替代）
2. OS Loader 调用 `gBS->ExitBootServices(MapKey)` — **这是固件与 OS 的权力交接点**
   - `MapKey` 必须与 `GetMemoryMap()` 返回的 `MapKey` 一致，防止竞态
   - 此调用使所有 Boot Services 不再可用
   - 触发 `EVT_SIGNAL_EXIT_BOOT_SERVICES` 事件组
3. 固件销毁 DXE Core 状态，仅保留 Runtime 驱动

```c
// OS Loader 调用序列（伪代码）
UINTN                MemoryMapSize = 0;
EFI_MEMORY_DESCRIPTOR *MemoryMap;
UINTN                MapKey, DescriptorSize;
UINT32               DescriptorVersion;

// 第一次调用：获取所需缓冲区大小
gBS->GetMemoryMap(&MemoryMapSize, NULL, &MapKey, ...);

// 分配缓冲区并再次调用
MemoryMap = AllocatePool(MemoryMapSize + ...);
gBS->GetMemoryMap(&MemoryMapSize, MemoryMap, &MapKey, ...);

// 交出控制权：Boot Services 自此失效
gBS->ExitBootServices(ImageHandle, MapKey);

// 此后只能调用 Runtime Services
```

### 3.6.2 RT（Runtime 阶段）

RT 阶段是 OS 内核正常运行时期。UEFI **Runtime Services** 是固件提供给 OS 的持久接口（通过 `gRT` 指针访问）：

**UEFI Runtime Services 表（`EFI_RUNTIME_SERVICES`）：**

| 函数名 | 功能 |
|--------|------|
| `GetTime() / SetTime()` | 读写硬件实时时钟（RTC） |
| `GetWakeupTime() / SetWakeupTime()` | 配置定时唤醒 |
| `SetVirtualAddressMap()` | **关键**：OS 重新映射固件运行时内存到虚拟地址 |
| `ConvertPointer()` | 固件内部指针的虚拟地址转换 |
| `GetVariable() / SetVariable()` | 读写 NVRAM 变量（UEFI 变量服务） |
| `GetNextVariableName()` | 枚举所有 NVRAM 变量 |
| `QueryVariableInfo()` | 查询变量存储容量 |
| `ResetSystem()` | 系统复位/关机 |
| `UpdateCapsule()` | **固件胶囊更新**（UEFI Capsule Firmware Update） |
| `QueryCapsuleCapabilities()` | 查询胶囊更新能力 |

**`SetVirtualAddressMap()` 的必要性：**

OS 启用分页后，物理地址不再直接可访问。RT 驱动在 `SetVirtualAddressMap()` 调用时将内部所有指针更新为 OS 提供的虚拟地址，此后固件运行于 OS 的虚拟地址空间中（通常映射到内核空间高位地址区）。

### 3.6.3 AL（After Life 阶段）

AL 阶段处理系统终止场景：

- **正常关机**：OS 调用 `gRT->ResetSystem(EfiResetShutdown, ...)` → 固件执行 S5 ACPI 睡眠状态（完全断电）
- **重启**：`EfiResetCold`（冷重启，完整 POST）或 `EfiResetWarm`（热重启，跳过部分初始化）
- **固件更新（Capsule Reboot）**：OS 将固件镜像写入特殊内存区域，调用 `EfiResetWarm`，固件在下次启动时检测并完成 Flash 写入
- **S3 睡眠恢复**：特殊路径，通过 ACPI S3 Boot Script 快速恢复硬件状态（跳过完整 PEI/DXE 流程）

---

# 4. 技术对比与迁移策略

## 4.1 Legacy BIOS 中断驱动 vs. UEFI 协议驱动

| 维度 | Legacy BIOS（中断驱动模型） | UEFI（Protocol 驱动模型） |
|------|---------------------------|--------------------------|
| **接口范式** | 软中断（`INT n`）+ 寄存器传参 | C 函数指针表（Protocol Interface），通过 GUID 发现 |
| **执行模式** | 16 位实模式 | 32/64 位保护/长模式 |
| **类型安全** | 无（纯寄存器约定） | 有（C 结构体，EDK II 提供完整类型定义） |
| **可扩展性** | 固定 INT 号，功能码有限 | 任意厂商可发布自定义 Protocol GUID |
| **磁盘抽象** | `INT 13h`，最大寻址受限 | `EFI_BLOCK_IO_PROTOCOL`，支持 64 位 LBA |
| **视频输出** | `INT 10h`，VGA/VESA 模式 | `EFI_GRAPHICS_OUTPUT_PROTOCOL`（GOP）|
| **键盘输入** | `INT 16h` | `EFI_SIMPLE_TEXT_INPUT_PROTOCOL` |
| **内存服务** | `INT 15h/E820` 内存映射 | `EFI_BOOT_SERVICES.GetMemoryMap()` |
| **驱动模型** | Option ROM（PCI 设备固化，16位代码） | UEFI Driver Model（`EFI_DRIVER_BINDING_PROTOCOL`） |
| **安全机制** | 无（任意 Option ROM 即时执行） | Secure Boot（基于 X.509/RSA-2048，验证签名链） |
| **代码存储** | 烧录于主板 ROM，无文件系统概念 | 固件卷（FV）+ ESP 上的 `.efi` 文件，FAT32 文件系统 |
| **调试能力** | 极为有限（POST 卡、串口） | 完整调试协议（UEFI Debug Protocol、OVMF 虚拟机调试）|

### 4.1.1 INT 13h vs. EFI_BLOCK_IO_PROTOCOL 代码对比

**Legacy：通过 INT 13h 读取扇区**
```nasm
; 读取 LBA 扩展（INT 13h 扩展，AH=42h）
section .data
dap:    db 0x10, 0x00    ; 结构大小, 保留
        dw 0x0001        ; 读 1 扇区
        dw 0x8000, 0x0000 ; 目标 0x0000:0x8000
        dq 0x000000001   ; LBA = 1

section .text
    mov si, dap
    mov ah, 0x42
    mov dl, 0x80        ; 驱动器 0
    int 0x13
    jc  error
```

**UEFI：通过 BlockIo Protocol 读取扇区**
```c
EFI_BLOCK_IO_PROTOCOL  *BlockIo;
EFI_STATUS              Status;
VOID                   *Buffer;

// 定位协议
Status = gBS->LocateProtocol(
    &gEfiBlockIoProtocolGuid, NULL, (VOID**)&BlockIo);

// 分配缓冲区（注意：必须 512 字节对齐）
Buffer = AllocateAlignedPages(
    EFI_SIZE_TO_PAGES(512),
    BlockIo->Media->IoAlign);

// 读取 LBA 1，1 个扇区
Status = BlockIo->ReadBlocks(
    BlockIo,
    BlockIo->Media->MediaId,
    1,      // LBA
    512,    // 字节数
    Buffer);
```

---

## 4.2 CSM（兼容性支持模块）：桥接两个时代

### 4.2.1 CSM 的架构定位

**CSM（Compatibility Support Module）** 是 UEFI 固件中的一个可选 DXE 驱动，其核心功能是**在 UEFI 环境中模拟 Legacy BIOS 行为**，使那些依赖 `INT 13h/10h/16h` 等 BIOS 中断的旧版操作系统和引导程序可以正常运行。

```
UEFI 固件（DXE 阶段）
    │
    ├── CSM DXE Driver（通常来自 AMI AMIBIOS8 或 Phoenix CSM）
    │       │
    │       ├── 安装 EFI_LEGACY_BIOS_PROTOCOL
    │       │   {DB9A1E3D-45CB-4ABB-853B-E5387FDB2E2D}
    │       │
    │       ├── 在低端内存重建 IVT（0x0000–0x03FF）
    │       │   填充 INT 10h/13h/16h 等服务向量
    │       │
    │       ├── 执行 PCI Option ROM（16位代码）
    │       │   为各 PCI 设备建立 BIOS 兼容中断处理程序
    │       │
    │       └── 提供 Legacy Boot 入口：
    │           将控制权转移给 MBR（0x7C00）
    │
    └── BDS 阶段检测到 Legacy Boot Option
        调用 EFI_LEGACY_BIOS_PROTOCOL.LegacyBoot()
```

### 4.2.2 CSM 启动 MBR 的关键步骤

1. **模式切换**：从 64 位长模式切换回 16 位实模式（反向门描述符跳转）
2. **低端内存准备**：确保 `0x0000`–`0x9FFFF` 可访问，IVT 已填充
3. **MBR 加载**：通过 16 位 INT 13h 调用（或直接 ATA PIO 访问）读取磁盘 MBR
4. **控制权转移**：`FAR JMP 0x0000:0x7C00`，CPU 在实模式下从该地址开始执行

### 4.2.3 CSM 的废弃趋势

| 事件 | 时间 |
|------|------|
| UEFI 2.3.1C 引入 Secure Boot | 2012 年 |
| Windows 8 要求 Secure Boot（OEM） | 2012 年 |
| Windows 11 要求 UEFI + Secure Boot + TPM 2.0 | 2021 年 |
| Intel 宣布 2020 年后平台停止 CSM 支持 | 2020 年 |
| AMD AGESA 1.0.0.4（Ryzen 5000+）默认禁用 CSM | 2021 年 |

> **工程结论**：CSM 在现代平台上已进入生命周期末期。新固件项目不应依赖 CSM；旧有系统的迁移应优先采用 UEFI 原生引导路径。

---

## 4.3 Secure Boot 信任链

```
平台密钥（PK：Platform Key）
    └── 由主板制造商持有的 RSA-2048/4096 根密钥
    
密钥交换密钥数据库（KEK）
    └── 由 OS 厂商（Microsoft、Canonical 等）持有
    
签名数据库（db）
    └── 允许执行的 EFI 镜像哈希 / 证书

拒绝签名数据库（dbx）
    └── 已撤销的镜像哈希（安全漏洞修补）

引导链：
PK → KEK → db ─► 验证 shimx64.efi 签名
                        │
                        └─► 验证 grubx64.efi 签名
                                  │
                                  └─► 验证 Linux Kernel（bzImage）签名
```

---

# 附录：关键地址与参数速查表

## A.1 Legacy BIOS 关键物理地址

| 物理地址 | 大小 | 内容 |
|----------|------|------|
| $\texttt{0x00000}$ | 1 KiB | IVT（256 × 4 字节） |
| $\texttt{0x00400}$ | 256 B | BDA（BIOS Data Area） |
| $\texttt{0x07C00}$ | 512 B | MBR 加载区 |
| $\texttt{0x07E00}$ | 可变 | 次级引导加载程序 |
| $\texttt{0x9FC00}$ | 1 KiB | EBDA（可变，见 BDA 偏移 `0x0E`） |
| $\texttt{0xA0000}$ | 128 KiB | VGA 帧缓冲（显存） |
| $\texttt{0xC0000}$ | 32 KiB | VGA Option ROM |
| $\texttt{0xF0000}$ | 64 KiB | BIOS ROM 主体 |
| $\texttt{0xFFFF0}$ | 16 B | 复位向量（Reset Vector） |

## A.2 MBR 扇区偏移速查

| 字节偏移 | 大小 | 字段 |
|----------|------|------|
| $\texttt{0x000}$ | 446 B | 引导代码 |
| $\texttt{0x1BE}$ | 16 B | 分区表条目 #1 |
| $\texttt{0x1CE}$ | 16 B | 分区表条目 #2 |
| $\texttt{0x1DE}$ | 16 B | 分区表条目 #3 |
| $\texttt{0x1EE}$ | 16 B | 分区表条目 #4 |
| $\texttt{0x1FE}$ | 2 B | 魔数 $\texttt{0x55AA}$ |

## A.3 UEFI PI 阶段特征对比

| 阶段 | 可用 RAM | 执行位宽 | 主要输出 |
|------|---------|---------|---------|
| SEC | 无（CAR） | 16/32 位 | Temporary RAM + HOB 雏形 |
| PEI | CAR → DRAM | 32 位 | 完整 HOB 列表 + 初始化的 DRAM |
| DXE | DRAM | 32/64 位 | EFI System Table + Protocol 数据库 |
| BDS | DRAM | 64 位 | 启动目标选择，控制台就绪 |
| TSL | DRAM | 64 位 | OS Loader 执行，直至 ExitBootServices |
| RT | DRAM（OS 管理） | 64 位 | Runtime Services 持续可用 |
| AL | — | — | 系统关机/重启处理 |

---

## A.4 参考规范与标准

| 文档 | 版本 | 来源 |
|------|------|------|
| UEFI Specification | 2.10 | uefi.org |
| PI Specification | 1.8 | uefi.org |
| ACPI Specification | 6.5 | uefi.org |
| Intel® 64 and IA-32 Architecture SDM | Vol. 3A | intel.com |
| EDK II Module Writer's Guide | Current | tianocore.org |
| ATA/ATAPI Command Set (ACS-4) | INCITS 529 | t13.org |
