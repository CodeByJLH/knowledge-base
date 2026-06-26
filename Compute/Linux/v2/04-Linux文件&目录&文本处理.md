# 第四章: 文件, 目录与文本处理艺术

> **覆盖范围**: VFS 底层架构 → Inode 元数据 → Coreutils 全系工具链 → 文本处理实战。
> **目标环境**: GNU/Linux (kernel 6.x), GNU Coreutils 9.x, glibc 2.38+。

---

## 目录

1. [文件系统底层架构 — VFS 层](#1-文件系统底层架构--vfs-层)
2. [目录与基本操作](#2-目录与基本操作)
3. [文件属性与权限管理](#3-文件属性与权限管理)
4. [文本处理工具全集](#4-文本处理工具全集)
5. [Coreutils & Glibc 源码结构溯源](#5-coreutils--glibc-源码结构溯源)
6. [多维度对比表格](#6-多维度对比表格)
7. [附录: 技术溯源归纳](#7-附录-技术溯源归纳)

---

## 1. 文件系统底层架构 — VFS 层

### 1.1 虚拟文件系统 (Virtual File System) 架构解析

**虚拟文件系统 (VFS, Virtual File System)** 是 Linux 内核中的一个软件抽象层,
它在用户空间程序与具体文件系统实现 (ext4, XFS, Btrfs, tmpfs 等) 之间充当统一接口。
其核心设计哲学来自 Unix 的 **"万物皆文件 (Everything is a File)"** 理念。

```
用户空间 (User Space)
    │   open() / read() / write() / close()  ← POSIX 系统调用 (syscall)
    ▼
─────────────────────────────────────────────────────
内核空间 (Kernel Space)
    │
    ▼
┌─────────────────────────────────────┐
│       VFS 抽象层 (VFS Layer)         │  ← 统一接口: inode_ops, file_ops, super_ops
│  struct file / inode / dentry / sb  │
└──────────────┬──────────────────────┘
               │ 调用具体 FS 驱动
       ┌───────┼───────┬──────────┐
       ▼       ▼       ▼          ▼
    ext4     XFS    Btrfs      tmpfs    ← 具体文件系统驱动
       │
       ▼
  块设备层 (Block Layer) → 磁盘 / SSD / NVMe
─────────────────────────────────────────────────────
```

VFS 的 4 个核心对象:

| 对象 | 内核结构体 | 职责 |
|------|-----------|------|
| 超级块 (Superblock) | `struct super_block` | 描述整个文件系统实例的元数据 (块大小, 挂载标志等) |
| 索引节点 (Inode) | `struct inode` | 描述单个文件的元数据 (权限, 大小, 时间戳, 数据块指针) |
| 目录项 (Dentry) | `struct dentry` | 将文件名映射到 inode 的缓存对象 (路径解析加速) |
| 文件对象 (File) | `struct file` | 进程打开文件后的运行时状态 (当前偏移量 `f_pos`, 标志位) |

> **深度思考 — Fork/Exec 与文件描述符继承**
>
> 当 shell 执行 `ls` 时, 内核执行以下序列:
> 1. `fork(2)`: 复制父进程 PCB (进程控制块), 子进程**继承**父进程的文件描述符表 (fd table)。
>    每个 fd 指向内核 `struct file` 对象, 引用计数 `f_count` +1。
> 2. `execve(2)`: 用 `/bin/ls` 的 ELF 镜像替换子进程地址空间。
>    标记了 `FD_CLOEXEC` 的 fd 在此时被关闭 (防止 fd 泄漏到子进程)。
> 3. `ls` 通过 `getdents64(2)` 读取目录项, 再用 `stat(2)` / `lstat(2)` 查询每个文件的 inode。
> 4. 子进程退出, 内核释放 `struct file`, 引用计数归零后关闭底层文件描述。

---

### 1.2 索引节点 (Inode) 与数据块 (Block) 的关系

**Inode** 是 Linux 文件系统中文件的"身份证"。
每个文件 (普通文件, 目录, 符号链接, 设备文件等) 在文件系统中对应**唯一**一个 inode 编号。

#### Inode 包含的核心字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `i_mode` | `umode_t` | 文件类型 + 权限位 (12 bits: suid/sgid/sticky + rwxrwxrwx) |
| `i_uid` / `i_gid` | `kuid_t` / `kgid_t` | 所有者 UID / GID |
| `i_size` | `loff_t` | 文件字节大小 (逻辑大小, 稀疏文件可能大于实际占用) |
| `i_atime` | `struct timespec64` | 最后访问时间 (Access Time) |
| `i_mtime` | `struct timespec64` | 最后内容修改时间 (Modification Time) |
| `i_ctime` | `struct timespec64` | 最后元数据变更时间 (Change Time) |
| `i_nlink` | `unsigned int` | 硬链接计数 |
| `i_blocks` | `blkcnt_t` | 占用的 512-byte 块数量 (磁盘实际占用) |
| Block Pointers | 直接/间接指针 | 指向实际数据块的地址 (ext4 使用 Extent Tree 替代传统三级间接块) |

> **Inode 不存储文件名。** 文件名存储在其**父目录的数据块**中
> (目录本质是一个特殊文件, 内容为 `{文件名 → inode号}` 的映射表)。

```bash
# 查看文件的 inode 编号与磁盘占用
stat /etc/passwd
# 输出示例:
#   File: /etc/passwd
#   Size: 2847            Blocks: 8          IO Block: 4096   regular file
# Device: 259,2   Inode: 1835016     Links: 1
# Access: (0644/-rw-r--r--)  Uid: (    0/    root)   Gid: (    0/    root)
# Access: 2026-05-10 08:00:00.000000000 +0800   ← atime
# Modify: 2026-04-01 12:00:00.000000000 +0800   ← mtime (内容变更)
# Change: 2026-04-01 12:00:00.000000000 +0800   ← ctime (元数据变更)

# 用 ls -i 显示 inode 编号
ls -i /etc/passwd
# 1835016 /etc/passwd

# 查看文件系统的 inode 使用情况
df -i /
# Filesystem      Inodes  IUsed   IFree IUse% Mounted on
# /dev/nvme0n1p2 6553600 215341 6338259    4% /
```

#### 数据块 (Block) 寻址 — ext4 Extent Tree

```
Inode
 └─ i_data[15]
      ├─ [0..2]: Extent Header (魔数 0xF30A, 深度, 有效项数)
      ├─ Extent 0: {逻辑块起始, 长度, 物理块起始}  ← 连续块范围, 替代传统三级间接块
      └─ Extent 1: {逻辑块起始, 长度, 物理块起始}
```

---

### 1.3 稀疏文件 (Sparse File) 与 CoW 机制

#### 稀疏文件 (Sparse File)

稀疏文件允许文件的"逻辑大小"远大于其"物理占用",
内核对全零数据块不分配实际磁盘空间。

```bash
# 创建一个逻辑大小 10GB, 但实际只占用极少空间的稀疏文件
dd if=/dev/zero of=sparse.img bs=1 count=0 seek=10G
# 0+0 records in / 0+0 records out → seek 直接定位到 10G 偏移写入 0 字节

ls -lh sparse.img      # 显示逻辑大小: 10G
du -sh sparse.img      # 显示实际磁盘占用: 4.0K  ← 只有 inode + 少量元数据

# 使用 --sparse=always 复制稀疏文件, 保留空洞 (hole)
cp --sparse=always sparse.img sparse_copy.img
```

#### 写时复制 (CoW, Copy-on-Write) — Btrfs / XFS reflink

```bash
# CoW reflink: 两个文件共享相同的数据块, 直到其中一个被修改
# 仅支持支持 reflink 的文件系统 (Btrfs, XFS with -m reflink=1)
cp --reflink=always source.img dest.img
# 创建瞬间完成, 两者共享数据块。修改时内核才复制相应块 (真正的 CoW)。

cp --reflink=auto source.img dest.img
# 自动检测: 文件系统支持则 reflink, 否则回退到普通复制

# 在 Btrfs 上验证:
stat --file-system source.img | grep Type
# Type: btrfs
```

---

### 1.4 ELF (Executable and Linkable Format) 文件结构概述

**ELF** 是 Linux 上可执行文件, 共享库, 目标文件的标准格式。
理解 ELF 有助于区分文本文件与二进制文件的处理边界。

```bash
# 查看 ELF 文件头
readelf -h /bin/ls
# ELF Header:
#   Magic:   7f 45 4c 46 02 01 01 00 ...  ← 魔数 \x7fELF
#   Class:   ELF64                         ← 64-bit
#   Type:    DYN (Position-Independent Executable)
#   Entry point address: 0x6aa0            ← 程序入口点

# 查看 ELF Section 表 (代码段, 数据段, 符号表等)
readelf -S /bin/ls | head -30
# .text   ← 可执行机器码
# .rodata ← 只读数据 (字符串字面量)
# .data   ← 已初始化全局变量
# .bss    ← 未初始化全局变量 (仅占位, 不占文件空间)

# 用 file 命令识别文件类型 (通过魔数, 非扩展名)
file /bin/ls /etc/passwd /dev/null
# /bin/ls:      ELF 64-bit LSB pie executable, x86-64, dynamically linked
# /etc/passwd:  ASCII text
# /dev/null:    character special (1/3)   ← 字符设备文件
```

> **文本 vs. 二进制的内核视角**: 内核本身不区分两者 (均为字节流)。
> `file(1)` 通过读取文件头部魔数 (`/usr/share/misc/magic.mgc`) 进行识别。
> 本章的文本处理工具 (cat, grep, sed 等) 对二进制文件的行为取决于 `\0` 字节的处理方式。

---

## 2. 目录与基本操作

### 2.1 路径切换 — `cd` & `pwd`

```bash
# ── cd: change directory ──────────────────────────────────────────────────

cd /etc/systemd              # 切换到绝对路径

cd systemd                   # 切换到相对路径 (相对于 $PWD)

cd ~                         # 切换到当前用户的 HOME 目录 ($HOME)
cd                           # 等价于 cd ~ (无参数默认 HOME)

cd ~root                     # 切换到 root 用户的 HOME 目录

cd -                         # 切换到上一个工作目录 ($OLDPWD), 并打印路径
                             # 等同于: cd "$OLDPWD"; echo "$PWD"

cd ..                        # 切换到父目录
cd ../..                     # 切换到祖父目录

cd /                         # 切换到根目录

# CDPATH: 搜索路径, 类似 PATH 但用于 cd
export CDPATH=/etc:/usr/share
cd systemd                   # 若当前目录无 systemd/, 则搜索 /etc/systemd, /usr/share/systemd

# ── pwd: print working directory ─────────────────────────────────────────

pwd                          # 打印当前目录 (默认 -L: 逻辑路径, 保留符号链接名称)
# /etc/systemd

pwd -L                       # 逻辑路径 (Logical): 显示含符号链接的路径
pwd -P                       # 物理路径 (Physical): 解析所有符号链接后的真实路径
# 例: 若 /usr/local -> /opt/local, 则:
#   pwd -L: /usr/local/bin
#   pwd -P: /opt/local/bin
```

> **底层逻辑**: `cd` 是 shell **内建命令 (builtin)**, 不 fork 子进程。
> 它直接调用 `chdir(2)` 系统调用修改当前进程的工作目录 (存储在 `task_struct->fs->pwd`)。
> 若 `cd` 是外部程序, 子进程的目录变更对父 shell 不可见。

---

### 2.2 目录列表

#### `ls` — 核心参数全览

```bash
# ── 基础显示 ──────────────────────────────────────────────────────────────

ls                           # 列出当前目录非隐藏文件
ls /etc                      # 列出指定目录
ls file1 file2               # 列出多个文件/目录

ls -a                        # 显示所有文件, 含隐藏文件 (. 开头)
ls -A                        # 显示所有文件, 但不显示 . 和 .. 两个特殊条目

ls -1                        # 每行一个文件名 (适合管道处理)
ls -l                        # 长格式: 权限 硬链接数 owner group 大小 时间 名称
ls -ll                       # 等价于 ls -l (某些系统)

# 长格式输出字段解析:
# -rw-r--r-- 1 root root 2847 Apr  1 12:00 /etc/passwd
#  ^^^^^^^^^                                ← 权限位 (见第3章)
#            ^                              ← 硬链接计数
#              ^^^^ ^^^^                    ← owner:group
#                        ^^^^               ← 文件大小 (字节)
#                             ^^^^^^^^^^^^  ← mtime

# ── 大小显示 ──────────────────────────────────────────────────────────────

ls -lh                       # human-readable: 自动选择 K/M/G 单位
ls -lh --si                  # 使用 SI 单位 (1000 进制, 非 1024)
ls -ls                       # 显示文件占用的文件系统块数 (512-byte 块)
ls -l --block-size=MB        # 以 MB 为单位显示大小

# ── 排序 ──────────────────────────────────────────────────────────────────

ls -lt                       # 按 mtime 排序 (最新在前)
ls -ltu                      # 按 atime 排序
ls -ltc                      # 按 ctime 排序
ls -lS                       # 按文件大小排序 (最大在前)
ls -lX                       # 按扩展名字母顺序排序
ls -lv                       # 按版本号自然排序 (1, 2, 10 而非 1, 10, 2)
ls -r                        # 反转排序顺序 (可与 -t, -S 等组合)
ls -U                        # 不排序 (以目录原始顺序输出, 最快)

# ── 递归与目录处理 ─────────────────────────────────────────────────────────

ls -R                        # 递归列出所有子目录
ls -d */                     # 只列出目录本身 (不进入子目录)
ls -d .*/                    # 只列出隐藏目录
ls -ld /etc                  # -d: 显示目录条目本身, 而非其内容

# ── 显示增强 ──────────────────────────────────────────────────────────────

ls -F                        # 附加类型指示符: / 目录, * 可执行, @ 符号链接,
                             # | 管道, = socket, > 门 (door)
ls -p                        # 仅对目录附加 /
ls --color=auto              # 按文件类型着色 (终端支持时自动启用)
ls --color=always            # 强制着色 (管道时也输出 ANSI 转义码)
ls --color=never             # 禁用着色

ls -i                        # 显示 inode 编号
ls -n                        # 以数字 UID/GID 代替用户名/组名显示
ls -o                        # 长格式但省略 group 列
ls -g                        # 长格式但省略 owner 列

ls --hyperlink=auto          # 文件名输出为可点击超链接 (OSC 8 终端协议)
ls --hyperlink=always        # 强制超链接 (即使管道)

ls -Q                        # 文件名加双引号
ls --quoting-style=shell     # shell 风格引号 (含特殊字符时加引号)
ls --quoting-style=escape    # 用 \x 转义特殊字符
ls --quoting-style=c         # C 语言风格字符串

# ── 链接与特殊文件 ────────────────────────────────────────────────────────

ls -l                        # 符号链接显示为: link -> target
ls -H                        # 跟随命令行参数中的符号链接 (进入其指向的目录)
ls -L                        # 跟随所有符号链接 (显示链接目标的属性)

# ── 时间格式 ──────────────────────────────────────────────────────────────

ls -l --time-style=long-iso   # 2026-05-10 08:00
ls -l --time-style=full-iso   # 2026-05-10 08:00:00.000000000 +0800
ls -l --time-style=+"%Y/%m/%d %H:%M"  # 自定义 strftime 格式

# ── 过滤 ──────────────────────────────────────────────────────────────────

ls --ignore="*.pyc"          # 忽略匹配 glob 的文件
ls --hide="*.pyc"            # 隐藏匹配的文件 (与 -a 同用时 -a 优先)

# ── 上下文与扩展属性 ──────────────────────────────────────────────────────

ls -Z                        # 显示 SELinux 安全上下文
ls --lcontext                # 同 -Z
ls -l --xattr                # 显示扩展属性 (extended attributes, 需文件系统支持)

# ── 输出宽度与格式 ────────────────────────────────────────────────────────

ls --width=80                # 强制输出宽度为 80 列
ls -x                        # 横向排列 (跨列而非跨行)
ls -C                        # 多列竖向排列 (默认终端输出格式)
ls -m                        # 逗号分隔输出
ls -1                        # 每行单个条目
```

#### `dir` 与 `vdir`

```bash
# dir: 等价于 ls -C --color=never (默认多列, 无颜色)
# 源码中 dir.c 与 ls.c 共享同一个 list-files 实现, 仅默认参数不同
dir /etc
dir -l /etc                  # 长格式

# vdir: 等价于 ls -l --color=never (默认长格式, 无颜色)
# "vdir" = verbose dir
vdir /etc
```

#### `dircolors` — 配置 ls 颜色

```bash
# dircolors 读取数据库并输出设置 LS_COLORS 的 shell 代码
dircolors                    # 输出 bash 风格的 export LS_COLORS=...
dircolors -b                 # 强制 bash 语法
dircolors -c                 # 强制 csh 语法
dircolors -p                 # 打印默认配置到标准输出 (可重定向为 ~/.dircolors)

# 初始化流程:
eval "$(dircolors -b ~/.dircolors)"  # 加载自定义颜色配置
# 之后 ls --color=auto 即使用 $LS_COLORS 渲染颜色

# 查看当前 LS_COLORS 值
echo "$LS_COLORS"
# di=01;34:ln=01;36:pi=40;33:so=01;35:do=01;35:bd=40;33;01:...
# di = directory (粗体蓝色), ln = link (粗体青色), ...
```

---

### 2.3 文件复制 — `cp`

```bash
# ── 基础 ──────────────────────────────────────────────────────────────────

cp src.txt dst.txt           # 复制单个文件
cp src.txt /tmp/             # 复制到目录 (保留文件名)
cp file1 file2 /tmp/         # 复制多个文件到目录
cp -r dir/ /tmp/             # 递归复制目录 (-r / -R 等价)

# ── 覆盖控制 ──────────────────────────────────────────────────────────────

cp -i src dst                # 交互式: 覆盖前询问
cp -n src dst                # 不覆盖: 目标存在则跳过
cp -u src dst                # 仅当 src 比 dst 新 (或 dst 不存在) 时才复制
cp -f src dst                # 强制: 无法打开目标时先删除再创建
cp --remove-destination src dst  # 先 unlink 目标再创建 (处理硬链接文件时有用)

# ── 属性保留 ──────────────────────────────────────────────────────────────

cp -p src dst                # 保留: mode, ownership, timestamps
cp -a src/ dst/              # archive 模式: 等价于 -dR --preserve=all
                             # 递归 + 保留所有属性 + 不跟随符号链接
cp --preserve=mode           # 仅保留权限
cp --preserve=timestamps     # 仅保留时间戳
cp --preserve=ownership      # 仅保留 uid/gid
cp --preserve=links          # 保留硬链接关系
cp --preserve=xattr          # 保留扩展属性
cp --preserve=context        # 保留 SELinux 上下文
cp --preserve=all            # 保留所有可保留属性

cp --no-preserve=mode        # 显式不保留权限

# ── 链接处理 ──────────────────────────────────────────────────────────────

cp -d src dst                # 不跟随符号链接: 将符号链接本身复制 (等价于 --no-dereference)
cp -P src dst                # 同 -d
cp -L src dst                # 跟随所有符号链接 (复制链接指向的文件)
cp -H src dst                # 仅跟随命令行参数中的符号链接

# ── CoW 与稀疏文件 ────────────────────────────────────────────────────────

cp --reflink=always src dst  # 强制 CoW reflink (Btrfs/XFS), 失败则报错
cp --reflink=auto src dst    # 自动: 支持则 reflink, 否则普通复制
cp --reflink=never src dst   # 禁用 reflink

cp --sparse=always src dst   # 目标文件创建为稀疏文件 (跳过全零块)
cp --sparse=never  src dst   # 展开稀疏文件 (写入实际零字节)
cp --sparse=auto   src dst   # 默认: src 为稀疏文件时自动处理

# ── 备份 ──────────────────────────────────────────────────────────────────

cp -b src dst                # 覆盖前自动备份 (追加 ~ 后缀)
cp --backup=numbered src dst # 备份使用数字后缀: dst.~1~, dst.~2~
cp --backup=simple src dst   # 备份使用简单后缀 (默认 ~)
cp --suffix=.bak src dst     # 自定义备份后缀

# ── 进度与调试 ────────────────────────────────────────────────────────────

cp -v src dst                # verbose: 打印每个被复制的文件
cp --no-clobber src dst      # 同 -n
cp -t /target/ src1 src2     # -t: 指定目标目录 (适合 xargs: find . | xargs cp -t /dst/)

# ── 原子性说明 ────────────────────────────────────────────────────────────
# cp 不是原子操作: 它先创建目标文件, 再写入数据。
# 如需原子替换, 应: cp src tmp && mv tmp dst
# mv 在同一文件系统上调用 rename(2), 是原子操作。
```

#### `dd` — 低级块复制

```bash
# dd: 直接操作块设备, 绕过文件系统缓冲 (用于磁盘克隆, 创建镜像等)
dd if=/dev/sda of=/dev/sdb bs=64K conv=noerror,sync status=progress
# if = input file, of = output file, bs = block size
# conv=noerror: 读取错误时继续
# conv=sync:    错误块用零填充以对齐偏移
# status=progress: 实时显示传输速度与进度

dd if=/dev/zero of=zero.img bs=1M count=100
# 创建 100MB 全零文件 (用于测试磁盘写入速度)

dd if=/dev/urandom of=random.bin bs=1M count=10
# 生成 10MB 随机数据 (用于密钥材料, 测试数据)

dd if=/dev/sda bs=512 count=1 | hexdump -C
# 读取磁盘 MBR (前 512 字节) 并以十六进制显示
```

#### `install` — 带权限控制的文件安装

```bash
# install: 常用于 Makefile 中部署文件, 一步完成复制 + 设置权限
install -m 755 mybinary /usr/local/bin/        # 复制并设置权限 755
install -m 644 config.conf /etc/myapp/         # 复制配置文件

install -d /etc/myapp/conf.d                   # 创建目录 (等价于 mkdir -p)
install -d -m 700 /var/lib/myapp               # 创建目录并设置权限

install -o www-data -g www-data -m 640 app.conf /etc/app/  # 指定 owner/group
install -b -S .bak app.conf /etc/app/          # 覆盖前备份

install -t /usr/bin/ tool1 tool2 tool3         # 安装多个文件到目标目录
install -v -m 755 script.sh /usr/local/bin/    # verbose 模式
```

---

### 2.4 文件移动与重命名 — `mv`

```bash
mv old.txt new.txt           # 重命名 (同一文件系统: rename(2) 原子操作)
mv file.txt /tmp/            # 移动到目录
mv dir1/ /tmp/               # 移动目录 (跨文件系统时递归复制后删除)

mv -i src dst                # 交互式: 覆盖前询问
mv -n src dst                # 不覆盖已存在的目标
mv -f src dst                # 强制: 不询问直接覆盖
mv -u src dst                # 仅当 src 比 dst 新时移动

mv -v src dst                # verbose: 打印移动操作
mv -t /target/ f1 f2 f3      # 指定目标目录

mv --backup=numbered f1 /dst/ # 目标存在时创建带编号备份
mv -b f1 /dst/               # 简单备份 (追加 ~ 后缀)

# ── 原子性 ────────────────────────────────────────────────────────────────
# 同一文件系统内的 mv 调用 rename(2), 内核层面是原子操作:
#   rename("old.txt", "new.txt")
# 跨文件系统时: mv 退化为 cp + rm 序列, 不再原子。
# 安全写入模式: write_to_tmp -> fsync -> rename (保证数据落盘后再替换)
```

---

### 2.5 删除操作 — `rm` & `shred`

```bash
# ── rm ────────────────────────────────────────────────────────────────────

rm file.txt                  # 删除文件 (调用 unlinkat(2), 减少 inode 的 nlink 计数)
                             # nlink 归零 + 无进程打开时, 内核释放数据块

rm -r dir/                   # 递归删除目录及其内容
rm -f file.txt               # 强制删除: 忽略不存在的文件, 不提示
rm -rf dir/                  # 强制递归删除 (危险操作!)

rm -i file.txt               # 交互式: 逐文件确认
rm -I dir/                   # 删除 3 个以上文件时统一提示一次 (比 -i 宽松)

rm -v file.txt               # verbose: 打印被删除的文件名
rm -d emptydir/              # 删除空目录 (等价于 rmdir)

rm --one-file-system -rf /mnt/data/  # 禁止跨越挂载点删除 (防止意外删除挂载目录下的内容)

# ── rm 的本质 ─────────────────────────────────────────────────────────────
# rm 调用 unlinkat(dirfd, name, flags) 移除目录项 (dentry) 与 inode 的关联。
# 若文件还有其他硬链接或仍被进程打开 (file descriptor 持有), 数据块不会立即释放。
# 因此: rm 删除的是目录中的"名字", 不一定立即删除"数据"。

# ── shred — 安全覆写擦除 ──────────────────────────────────────────────────

shred file.txt               # 默认 3 次随机数据覆写 (防止磁盘取证恢复)
shred -n 7 file.txt          # 自定义覆写次数 (7 次)
shred -z file.txt            # 覆写后最后一次用零填充 (掩盖 shred 痕迹)
shred -u file.txt            # 覆写完成后 unlink (删除) 文件
shred -v file.txt            # verbose: 显示每次覆写进度
shred -v --random-source=/dev/urandom -n 3 -z -u secret.key

# 擦除整个块设备:
shred -v -n 1 /dev/sdX       # 对磁盘进行 1 次全盘随机写 (注意: 耗时极长)

# ── 安全警告 ──────────────────────────────────────────────────────────────
# SSD / Flash 存储: shred 可靠性受限, 因为:
#   1. 写入均衡 (Wear Leveling) 可能将覆写数据写入不同物理块
#   2. 文件系统日志 (ext4 journal) 可能保存原始数据副本
# SSD 安全擦除应使用: hdparm --security-erase 或 nvme-cli sanitize
```

---

### 2.6 目录与特殊文件操作

#### `mkdir` / `rmdir`

```bash
# mkdir
mkdir newdir                 # 创建单个目录
mkdir -p a/b/c/d             # 递归创建: 不论中间目录是否存在
mkdir -p dir/{sub1,sub2,sub3}  # Brace Expansion: 一次创建多个子目录
mkdir -m 750 securedir       # 创建时指定权限 (umask 不影响)
mkdir -v newdir              # verbose

# rmdir
rmdir emptydir               # 删除空目录 (非空则失败)
rmdir -p a/b/c               # 递归删除空目录链 (从最深层逐级向上删除)
rmdir --ignore-fail-on-non-empty dir/  # 非空目录不报错
```

#### `ln` — 硬链接 (Hard Link) 与软链接 (Symbolic Link)

```bash
# ── 硬链接 (Hard Link) ────────────────────────────────────────────────────

ln target.txt hardlink.txt   # 创建硬链接: 两个目录项指向同一 inode
                             # 底层: link(2) 或 linkat(2)
ln -v file.txt hlink.txt     # verbose
ln -b file.txt hlink.txt     # 目标存在时备份

# 硬链接特性:
#   - 与原文件共享同一 inode, nlink 计数 +1
#   - 删除任一链接不影响数据 (nlink > 0 时数据不释放)
#   - 不能跨文件系统 (inode 编号在同一 FS 内唯一)
#   - 不能链接目录 (防止目录环, 除 . 和 .. 外)

# ── 软链接 (Symbolic Link) ────────────────────────────────────────────────

ln -s /etc/nginx/nginx.conf nginx.conf  # 创建符号链接
ln -sf /new/target existing_link        # 强制: 覆盖已存在的链接
ln -sr relative/path link_name         # -r: 自动计算相对路径 (relative symbolic link)
ln -s -v target link                   # verbose

# 符号链接特性:
#   - 链接文件本身是一个独立的 inode (type = S_IFLNK)
#   - 其数据块内容为目标路径字符串 (短路径存储在 inode 快速符号链接区)
#   - 可跨文件系统, 可链接目录
#   - 目标不存在时为"悬空链接 (dangling link)"

# ── link / unlink ─────────────────────────────────────────────────────────

link src.txt hlink.txt       # 底层封装: 直接调用 link(2), 无额外逻辑
unlink file.txt              # 移除目录项: 调用 unlink(2), 等价于 rm (但不支持 -r)

# ── readlink ──────────────────────────────────────────────────────────────

readlink nginx.conf          # 打印符号链接的目标路径
# /etc/nginx/nginx.conf

readlink -f /etc/alternatives/java   # -f: 递归解析所有链接, 输出最终真实路径
readlink -e /some/path               # -e: 同 -f, 但路径必须存在
readlink -m /path/to/file            # -m: 同 -f, 但路径不必存在 (规范化路径)
readlink -n nginx.conf               # 不输出末尾换行符
readlink -v nginx.conf               # verbose: 非链接文件时打印错误
```

#### `mkfifo` & `mknod` — 特殊文件

```bash
# mkfifo: 创建命名管道 (FIFO, First In First Out)
mkfifo /tmp/mypipe           # 创建命名管道
mkfifo -m 600 /tmp/secure_pipe   # 指定权限

# 用法示例: 进程间通信
mkfifo /tmp/pipe
gzip -c < bigfile > /tmp/pipe &   # 后台压缩, 写入管道
split -b 100M /tmp/pipe part_     # 从管道读取并分割
# 管道内核缓冲区默认 64KB (可通过 fcntl F_SETPIPE_SZ 调整)

# mknod: 创建特殊文件 (字符设备, 块设备, FIFO)
mknod /dev/mydev c 240 0     # 创建字符设备文件 (major=240, minor=0)
mknod /dev/myblk b 8 16      # 创建块设备文件 (major=8 = sda, minor=16 = sdb)
mknod -m 660 /dev/mydev c 240 0   # 指定权限
mknod /tmp/fifo p            # 创建 FIFO (等价于 mkfifo)
```

---

### 2.7 文件名与路径操作

#### `dirname` — 去除文件名中的非目录部分

```bash
# 基础用法
dirname /home/user/file.txt     # 输出: /home/user
dirname file.txt                # 输出: .  (当前目录)
dirname /usr/local/bin/         # 输出: /usr/local/bin (保留尾部斜杠前的部分)

# 多参数
dirname /etc/passwd /var/log/syslog   # 每行输出一个目录部分

# 实用示例
fullpath=/home/user/data.tar.gz
dir=$(dirname "$fullpath")       # 获取目录部分
name=$(basename "$fullpath")     # 获取文件名部分

# 处理路径末尾斜杠
dirname "dir/"                   # 输出: dir  (移除末尾斜杠后处理)
dirname "dir//"                  # 输出: dir

# 底层: 字符串操作, 不访问文件系统
```

#### `basename` — 去除路径中的目录前缀

```bash
# 基础用法
basename /home/user/file.txt      # 输出: file.txt
basename /home/user/              # 输出: user  (保留最后一段)
basename file.txt                 # 输出: file.txt

# 去除后缀
basename /home/user/archive.tar.gz .tar.gz  # 输出: archive
basename /usr/local/bin/python3 .py?        # 支持 glob 匹配后缀

# 多参数
basename -a /etc/passwd /etc/group   # 输出两行: passwd group
basename -s .txt file1.txt file2.txt # -s: 同时去除后缀 (GNU)

# 实用示例
for file in *.txt; do
    name=$(basename "$file" .txt)
    echo "Processing $name"
done

# 与 dirname 配合拆分路径
path=/var/log/nginx/access.log
dir=$(dirname "$path")     # /var/log/nginx
base=$(basename "$path")   # access.log
```

#### `pathchk` — 检查路径名是否有效或可移植

```bash
# 检查路径有效性 (基于 POSIX 标准)
pathchk /home/user/file.txt        # 无输出表示通过
pathchk /home/user/very\?long      # 若包含非法字符则报错

# 选项
pathchk -p file.txt                # 检查可移植性: 文件名仅限 [-_.a-zA-Z0-9]
pathchk -P file.txt                # 检查空文件名或 "." ".." 组件
pathchk --portability myfile       # 同 -p

# 检查多个路径
pathchk dir1 dir2 file             # 所有必须有效, 否则返回非零退出码

# 典型用途: 脚本中验证用户输入的路径名
if pathchk -- "$user_path"; then
    mkdir -p "$user_path"
else
    echo "Invalid path: $user_path" >&2
fi
```

#### `mktemp` — 创建临时文件或目录 (安全)

```bash
# ── 基础用法 ──────────────────────────────────────────────────────────────

tempfile=$(mktemp)               # 创建临时文件, 路径存入变量
tempdir=$(mktemp -d)             # 创建临时目录

# ── 自定义模板 ────────────────────────────────────────────────────────────

mktemp /tmp/myapp.XXXXXX         # 自定义路径和模板 (至少 6 个 X)
mktemp -p /var/tmp myapp.XXXX    # -p: 指定目录
mktemp -t myapp.XXXX             # -t: 使用 $TMPDIR 或 /tmp

# 模板中的 X 会被随机字符 (字母/数字) 替换, 避免冲突

# ── 选项 ──────────────────────────────────────────────────────────────────

mktemp -u                        # 仅生成名字, 不实际创建文件 (不安全, 不推荐)
mktemp --dry-run                 # 同 -u
mktemp -q                        # 出错时不输出错误信息
mktemp --suffix=.txt             # 添加后缀 (如 file.XXXXXX.txt)

# ── 安全特性 ──────────────────────────────────────────────────────────────

# mktemp 内部调用 mkstemp(3) / mkdtemp(3):
#   - 创建文件时使用 O_EXCL | O_CREAT 确保原子性
#   - 权限 0600 (文件) / 0700 (目录)
# 避免传统的 /tmp/pid.$$ 竞争条件 (symlink attack)

# ── 典型脚本模式 ──────────────────────────────────────────────────────────

#!/bin/bash
tempfile=$(mktemp) || exit 1
trap 'rm -f "$tempfile"' EXIT    # 脚本退出时自动删除
command > "$tempfile"
cat "$tempfile"
```

#### `realpath` — 解析路径的真实绝对路径

```bash
# 基础用法
realpath file.txt                # 输出绝对路径: /home/user/file.txt
realpath .                       # 当前目录的绝对路径
realpath ../file.txt             # 解析相对路径

# 处理符号链接
realpath symlink.txt             # 解析链接指向的真实路径
realpath -L symlink.txt          # 跟随链接 (默认)
realpath -P symlink.txt          # 不跟随链接, 但清除路径中的 . / ..

# 选项
realpath -m relative/./path      # -m: 不要求路径存在 (仅规范化)
realpath -e missing.txt          # -e: 路径必须存在 (否则报错)
realpath -q missing.txt          # -q: 安静模式 (不报错, 返回非零)

realpath --relative-to=/home /home/user/file.txt  # 输出: user/file.txt
realpath --relative-base=/home /home/user/file.txt /etc/passwd
# 输出: user/file.txt (相对) /etc/passwd (绝对, 不在基准目录下)

# 多路径处理
realpath file1 file2 link       # 每行输出一个绝对路径

# 实用场景: 获取脚本所在目录
script_dir=$(dirname "$(realpath "$0")")
```

---

## 3. 文件属性与权限管理

### 3.1 权限位在 Inode 中的存储原理

Linux 文件权限存储在 inode 的 `i_mode` 字段 (16-bit 无符号整数) 中:

```
Bit 15-12: 文件类型 (4 bits)
  1000 = 普通文件 (regular file)
  0100 = 目录 (directory)
  1010 = 符号链接 (symlink)
  0110 = 块设备 (block device)
  0010 = 字符设备 (char device)
  0001 = 命名管道 (FIFO)
  1100 = socket

Bit 11: Set-UID (SUID)     ← 执行时以文件所有者身份运行
Bit 10: Set-GID (SGID)     ← 执行时以文件所属组身份运行; 目录上: 新文件继承目录的 GID
Bit  9: Sticky bit         ← 目录上: 只有文件所有者才能删除自己的文件 (如 /tmp)

Bit 8-6: Owner  rwx        ← 文件所有者权限
Bit 5-3: Group  rwx        ← 所属组权限
Bit 2-0: Others rwx        ← 其他用户权限
```

```bash
# 用八进制查看 inode 中的 mode 值
stat -c "%f" /etc/passwd     # 以十六进制输出 mode: 81a4
python3 -c "print(oct(0x81a4))"  # 0o100644 = 普通文件 + rw-r--r--

# 可视化: ls -l 中的权限字符串与 mode 的对应
# -rw-r--r-- = 100 (普通文件) 110 100 100 = 0644
# drwxr-xr-x = 040 (目录)     111 101 101 = 0755
```

### 3.2 `chmod` — 权限修改

```bash
# ── 符号模式 (Symbolic Mode) ──────────────────────────────────────────────

chmod u+x script.sh          # 给所有者添加执行权限
chmod g-w file.txt           # 移除组写权限
chmod o=r file.txt           # 设置其他用户只有读权限 (精确赋值)
chmod a+x script.sh          # 所有人添加执行权限 (a = u+g+o)
chmod u+x,g-w,o-rwx file.sh  # 组合操作

chmod +x script.sh           # 等价于 a+x (默认受 umask 影响)
chmod +s /usr/bin/mytool      # 设置 SUID 位
chmod g+s /shared/dir/        # 设置 SGID 位 (目录: 新文件继承组)
chmod +t /tmp/shared/         # 设置 sticky bit

# ── 八进制模式 (Octal Mode) ───────────────────────────────────────────────

chmod 755 script.sh           # rwxr-xr-x
chmod 644 config.txt          # rw-r--r--
chmod 600 private_key         # rw------- (私钥标准权限)
chmod 700 secure_dir/         # rwx------ (私有目录)
chmod 4755 /usr/bin/mytool    # SUID + 755
chmod 2755 /shared/dir/       # SGID + 755
chmod 1777 /tmp/              # sticky + 777

# ── 递归 ──────────────────────────────────────────────────────────────────

chmod -R 755 project/         # 递归修改
chmod -R u=rwX,go=rX project/ # X: 仅对已有执行权限的文件或目录添加执行位
                              # (防止将普通文件设为可执行)

# ── 参考文件 ──────────────────────────────────────────────────────────────

chmod --reference=ref.txt target.txt  # 将 target 的权限设置为与 ref 相同

# ── verbose ───────────────────────────────────────────────────────────────

chmod -v 644 file.txt         # verbose: 打印每次权限变更
chmod -c 644 file.txt         # 仅打印实际发生变更的文件
```

### 3.3 `chown` & `chgrp`

```bash
# chown: 修改文件所有者 (需 root 或 CAP_CHOWN)
chown user file.txt           # 修改所有者
chown user:group file.txt     # 同时修改所有者和组
chown :group file.txt         # 只修改组 (等价于 chgrp)
chown user: file.txt          # 修改所有者, 组设为该用户的登录组

chown -R www-data:www-data /var/www/  # 递归修改
chown -h user symlink.txt     # 修改符号链接本身的属主 (而非其目标)
chown --no-dereference user symlink   # 同 -h
chown --from=olduser newuser file.txt # 仅当当前所有者为 olduser 时才修改
chown --from=olduser:oldgroup newuser:newgroup file.txt
chown --reference=ref.txt target.txt  # 使用参考文件的 owner:group
chown -v user file.txt        # verbose
chown -c user file.txt        # 仅报告实际发生变更的文件

# chgrp: 修改文件所属组
chgrp group file.txt
chgrp -R developers project/
chgrp --reference=ref.txt target.txt
chgrp -h group symlink.txt    # 修改链接本身的组
```

### 3.4 `touch` — 时间戳管理与文件创建

```bash
# ── 创建空文件 ────────────────────────────────────────────────────────────

touch newfile.txt             # 文件不存在则创建; 存在则更新 atime + mtime

# ── 时间戳更新 ────────────────────────────────────────────────────────────

touch -a file.txt             # 仅更新 atime (access time)
touch -m file.txt             # 仅更新 mtime (modification time)
touch -c file.txt             # 不创建文件: 文件不存在时静默跳过

# ── 指定时间 ──────────────────────────────────────────────────────────────

touch -t 202601010800 file.txt      # 设置为 2026-01-01 08:00 (格式: [[CC]YY]MMDDhhmm[.ss])
touch -d "2026-01-01 08:00:00" file.txt  # -d: 解析日期字符串
touch -d "last week" file.txt       # 相对时间 (GNU date 格式)
touch -d "yesterday" file.txt

touch -r ref.txt target.txt   # 将 target 的时间戳设置为与 ref 相同

# ── 不跟随符号链接 ────────────────────────────────────────────────────────

touch -h symlink.txt          # 修改链接本身的时间戳 (调用 utimensat 带 AT_SYMLINK_NOFOLLOW)

# ── 底层系统调用 ──────────────────────────────────────────────────────────
# touch 调用 utimensat(2) 更新时间戳
# 创建文件时调用 openat(2) with O_CREAT | O_WRONLY | O_NOCTTY | O_NONBLOCK
```

---

## 4. 文本处理工具全集

### 4.1 全量输出

#### `cat` — 连接并输出文件

```bash
# ── 基础输出 ──────────────────────────────────────────────────────────────

cat file.txt                  # 输出文件内容到标准输出
cat file1.txt file2.txt       # 连接多个文件顺序输出
cat file1.txt file2.txt > merged.txt  # 合并文件

cat -                         # 从标准输入读取 (- 代表 stdin)
cat file1 - file2             # 混合: file1 内容 + stdin + file2 内容

# ── 显示控制 ──────────────────────────────────────────────────────────────

cat -n file.txt               # 对所有行编号 (包括空行)
cat -b file.txt               # 仅对非空行编号
cat -s file.txt               # 压缩连续空行为单个空行 (squeeze-blank)
cat -A file.txt               # 等价于 -vET: 显示所有不可见字符
cat -E file.txt               # 在每行末尾显示 $ (显示换行位置)
cat -T file.txt               # 将制表符 \t 显示为 ^I
cat -v file.txt               # 显示非打印字符 (控制字符用 ^X 表示, 高位字节用 M-x)
cat -e file.txt               # 等价于 -vE
cat -t file.txt               # 等价于 -vT

# ── 创建文件 (Here Document) ──────────────────────────────────────────────

cat > newfile.txt << 'EOF'
line 1
line 2
EOF
# 从终端读取多行内容写入文件, 遇到 EOF 停止

cat >> existing.txt << EOF
appended line
EOF
# 追加模式

# ── 底层说明 ──────────────────────────────────────────────────────────────
# cat 本质: open() -> read() -> write() 循环
# 使用 sendfile(2) 或 splice(2) 进行零拷贝优化 (内核缓冲区直接传输)
```

#### `tac` — 反向输出

```bash
tac file.txt                  # 逐行反向输出 (最后一行先输出)
tac -s "---" file.txt         # -s: 自定义行分隔符 (按 "---" 分割并反向)
tac -r -s "---" file.txt      # -r: 分隔符作为正则表达式解释
tac -b file.txt               # -b: 分隔符放在每个记录的前面而非后面

# 用途: 查看日志最新记录 (比 tail 更灵活用于管道处理)
tac /var/log/syslog | head -20   # 等效于最新 20 条日志, 但保持时间顺序
```

#### `nl` — 带行号输出

```bash
nl file.txt                   # 对非空行编号 (默认: -ba 的变体)
nl -b a file.txt              # 对所有行编号 (all)
nl -b t file.txt              # 仅对非空行编号 (text, 默认)
nl -b n file.txt              # 不编号
nl -b p"^#" file.txt          # 仅对匹配正则 ^# 的行编号

nl -n ln file.txt             # 编号左对齐 (left aligned)
nl -n rn file.txt             # 编号右对齐无前导零
nl -n rz file.txt             # 编号右对齐有前导零: 000001

nl -w 3 file.txt              # 编号字段宽度为 3
nl -v 10 file.txt             # 起始行号为 10
nl -i 2 file.txt              # 步长为 2 (每次递增 2)

nl -s ": " file.txt           # 编号与内容之间的分隔符 (默认 \t)
nl -l 2 file.txt              # 连续 2 个以上空行才计为一个逻辑空行

nl -d "\\" file.txt           # 自定义逻辑页分隔符 (默认 \:)
```

#### `od` — 八进制/十六进制转储

```bash
od file.bin                   # 默认八进制输出 (字节序列)
od -c file.bin                # 以字符形式显示 (不可打印字符用转义或八进制)
od -x file.bin                # 十六进制 (每2字节为单位, 小端序)
od -t x1 file.bin             # 逐字节十六进制 (最常用, 等同于 hexdump -C 去掉 ASCII 列)
od -t x1z file.bin            # -z: 同时显示 ASCII 可打印字符
od -A x file.bin              # 地址列使用十六进制
od -A d file.bin              # 地址列使用十进制

od -t d1 file.bin             # 有符号十进制 (逐字节)
od -t u1 file.bin             # 无符号十进制 (逐字节)
od -t f4 file.bin             # 4-byte 浮点数
od -t c -j 16 -N 32 file.bin  # -j: 跳过前 16 字节; -N: 只输出 32 字节

# 查看文件的 BOM (Byte Order Mark)
od -t x1 -N 4 file.txt
# 0000000 ef bb bf 0a  ← UTF-8 BOM: EF BB BF

# 与 hexdump 对比:
hexdump -C file.bin           # hexdump -C: 十六进制 + ASCII 边栏 (更直观)
xxd file.bin                  # xxd: 类似 hexdump -C, 且支持逆向 (xxd -r)
```

#### `base32` / `base64` / `basenc`

```bash
# base64
echo -n "Hello, Linux!" | base64          # 编码: SGVsbG8sIExpbnV4IQ==
echo "SGVsbG8sIExpbnV4IQ==" | base64 -d  # 解码: Hello, Linux!
base64 -w 0 file.bin                       # -w 0: 输出单行 (不折行, 默认 76 列折行)
base64 -w 60 file.bin                      # 每 60 字符折一行
base64 -i file.bin -o encoded.txt          # 指定输入/输出文件
base64 --ignore-garbage encoded.txt | base64 -d  # 解码时忽略非 base64 字符

# base32
echo -n "Hello" | base32          # 编码: JBSWY3DP
echo "JBSWY3DP" | base32 -d       # 解码

# basenc: 统一多种编码格式
echo "Hello" | basenc --base64     # 等同 base64
echo "Hello" | basenc --base64url  # URL-safe base64 (+ → -, / → _)
echo "Hello" | basenc --base32     # base32
echo "Hello" | basenc --base16     # 十六进制编码
echo "Hello" | basenc --base2lsbf  # 二进制 (LSB first)
echo "Hello" | basenc --z85        # ZeroMQ Z85 编码

echo "SGVsbG8=" | basenc --base64 -d  # 解码
```

---

### 4.2 格式化

#### `fmt` — 段落重排

```bash
fmt file.txt                  # 默认宽度 75 列重排段落
fmt -w 80 file.txt            # 指定宽度 80 列
fmt -w 60 -u file.txt         # -u: 统一间距 (单词间单空格, 句子后双空格)
fmt -s file.txt               # -s: 仅分割过长行, 不合并短行
fmt -p "# " file.txt          # -p: 仅处理以 "# " 开头的行 (注释块重排)
fmt -c file.txt               # -c: 保持前两行的缩进不变 (crown margin)
fmt -t file.txt               # -t: 保持第一行的缩进 (tagged paragraph)
```

#### `pr` — 打印格式化

```bash
pr file.txt                   # 分页格式化: 每页 66 行, 含页眉 (日期, 文件名, 页码)
pr -h "My Report" file.txt    # 自定义页眉标题
pr -l 50 file.txt             # 每页 50 行
pr -o 5 file.txt              # 左缩进 5 个空格
pr -w 100 file.txt            # 页宽 100 列
pr +3 file.txt                # 从第 3 页开始输出

pr -2 file.txt                # 双列输出
pr -3 file.txt                # 三列输出
pr -m file1 file2             # 并排比较: 多列并排输出多个文件

pr -n file.txt                # 添加行号
pr -d file.txt                # 双倍行距
pr -t file.txt                # 不输出页眉/页脚
pr -F file.txt                # 使用换页符 (\f) 而非空行分页
```

#### `fold` — 行折叠

```bash
fold -w 80 file.txt           # 强制在 80 字符处折行 (硬折行)
fold -s -w 80 file.txt        # -s: 优先在空格处折行 (soft wrap, 避免断词)
fold -b -w 80 file.txt        # -b: 按字节计数 (而非字符, 处理多字节 UTF-8)
fold file.txt                 # 默认宽度 80 列

# 实用场景: 为不支持自动换行的工具准备长文本
cat long_url_list.txt | fold -s -w 72 | mail -s "URLs" user@example.com
```

---

### 4.3 局部提取

#### `head` / `tail`

```bash
# ── head ──────────────────────────────────────────────────────────────────

head file.txt                 # 输出前 10 行 (默认)
head -n 20 file.txt           # 输出前 20 行
head -n -5 file.txt           # 输出除最后 5 行外的所有行
head -c 1024 file.bin         # 输出前 1024 字节
head -c -512 file.bin         # 输出除最后 512 字节外的所有内容
head -q file1 file2           # 多文件: 不打印文件名分隔头
head -v file.txt              # 总是打印文件名头部

# ── tail ──────────────────────────────────────────────────────────────────

tail file.txt                 # 输出最后 10 行
tail -n 20 file.txt           # 输出最后 20 行
tail -n +5 file.txt           # 从第 5 行开始输出到末尾
tail -c 512 file.bin          # 输出最后 512 字节
tail -c +1024 file.bin        # 从字节偏移 1024 开始输出

tail -f /var/log/syslog       # -f: follow 模式 — inotify/poll 检测新写入并实时输出
tail -F /var/log/syslog       # -F: 文件被轮转 (rename+create) 后自动重新打开新文件
tail -f --pid=1234 /var/log/app.log  # 进程 1234 退出时自动停止 follow
tail --retry -f /tmp/newlog   # 文件不存在时持续重试

tail -s 0.5 -f logfile        # -s: 检测间隔 0.5 秒 (默认 1 秒)
```

#### `split` — 文件分割

```bash
split -l 1000 bigfile.txt part_        # 按行数分割: 每 1000 行一个文件
split -b 100M archive.tar.gz chunk_   # 按字节数分割: 每 100MB 一个文件
split -n 5 bigfile.txt part_           # 分成 5 个大小相近的文件
split -C 1M bigfile.txt part_          # -C: 按行分割但每块不超过 1MB

split -a 3 bigfile.txt part_          # 后缀字母数量 (默认 2: aa,ab,...zz; 3: aaa,aab,...)
split -d bigfile.txt part_             # 使用数字后缀: 00, 01, 02...
split --numeric-suffixes=10 file part_ # 数字后缀从 10 开始

split -e bigfile.txt part_             # -e: 不创建空的末尾分割文件
split -t $'\n' file part_              # 指定行分隔符 (默认 \n)

# 重新合并分割文件:
cat part_* > restored_file
```

#### `csplit` — 按内容分割

```bash
# csplit: 按正则表达式或行号分割文件
csplit file.txt 50 100       # 在第 50 行和第 100 行处分割 (生成 3 个文件)
csplit file.txt /CHAPTER/    # 在匹配 CHAPTER 的行处分割
csplit file.txt /CHAPTER/ {*} # 在所有匹配 CHAPTER 的行处重复分割

csplit -z file.txt /^---$/   # -z: 不创建空文件
csplit -k file.txt /error/   # -k: 出错时保留已创建文件
csplit -f section_ file.txt /^#/ {*}  # 指定输出文件前缀
csplit -n 3 file.txt /^#/ {*}  # 后缀数字宽度为 3
csplit -b "%03d.txt" file.txt /^#/ {*}  # 自定义后缀格式

csplit -q file.txt 10 20 30  # -q: 静默模式 (不打印文件大小)
```

---

### 4.4 统计与校验

#### `wc` — 字数统计

```bash
wc file.txt                   # 输出: 行数 单词数 字节数 文件名
wc -l file.txt                # 仅统计行数
wc -w file.txt                # 仅统计单词数 (空白字符分隔的序列)
wc -c file.txt                # 仅统计字节数
wc -m file.txt                # 统计字符数 (考虑多字节 UTF-8 编码)
wc -L file.txt                # 输出最长行的字节数

wc -l file1 file2             # 统计多文件 (末尾附 total 行)
cat file.txt | wc -l          # 从 stdin 统计 (无文件名输出)
find . -name "*.py" | wc -l   # 统计 Python 文件数量
```

#### 校验和工具

```bash
# ── cksum / sum ────────────────────────────────────────────────────────────

cksum file.txt                # CRC-32 校验 + 字节数: 3994228993 2847 file.txt
cksum -a crc32 file.txt       # 显式指定算法 (GNU coreutils 9.x+)
cksum -a md5 file.txt         # 使用 MD5
cksum -a sha256 file.txt      # 使用 SHA-256

sum file.txt                  # BSD 16-bit 校验和 (旧式, 不推荐)
sum -s file.txt               # System V 风格校验和

# ── md5sum ──────────────────────────────────────────────────────────────────

md5sum file.txt               # 计算 MD5: d8e8fca2dc0f896fd7cb4cb0031ba249  file.txt
md5sum file1 file2            # 多文件
md5sum -c checksums.md5       # 验证校验和文件 (每行: hash  filename)
md5sum -b file.bin            # 二进制模式 (Windows 兼容, 非 text 模式)
md5sum --quiet -c checksums.md5  # 只输出验证失败的文件
md5sum -z file.txt            # 以 NUL 替代换行符分隔输出 (处理含换行的文件名)

# ── sha*sum ──────────────────────────────────────────────────────────────────

sha1sum file.txt              # SHA-1 (160-bit, 已不推荐用于安全场景)
sha224sum file.txt            # SHA-2 224-bit
sha256sum file.txt            # SHA-2 256-bit (最常用)
sha384sum file.txt            # SHA-2 384-bit
sha512sum file.txt            # SHA-2 512-bit
sha512sum -c checksums.sha512 # 批量验证

# ── b2sum ──────────────────────────────────────────────────────────────────

b2sum file.txt                # BLAKE2b (512-bit, 速度快于 SHA-2, 安全性相当)
b2sum -l 256 file.txt         # 输出 256-bit BLAKE2b

# ── 安全说明 ──────────────────────────────────────────────────────────────
# MD5/SHA-1: 存在碰撞漏洞, 禁止用于密码学安全场景 (数字签名, 证书)。
# SHA-256/SHA-512: 当前安全标准。
# BLAKE2: 推荐替代 SHA-2, 在非加速硬件上性能更好。
# 文件完整性验证: 优先使用 sha256sum 或 b2sum。
```

---

### 4.5 排序与去重

#### `sort`

```bash
sort file.txt                 # 字典序排序 (按字节值)
sort -r file.txt              # 逆序
sort -u file.txt              # 排序并去重 (unique)

sort -n numbers.txt           # 数值排序 (正确处理: 2 < 10, 而非字典序 10 < 2)
sort -h sizes.txt             # human-numeric: 正确排序 1K, 1M, 1G
sort -V versions.txt          # 版本号自然排序: 1.2 < 1.10 < 2.0

sort -k 2 data.txt            # 按第 2 字段排序 (默认空白分隔)
sort -k 2,2 data.txt          # 仅用第 2 字段排序 (精确指定字段范围)
sort -k 2,2n data.txt         # 第 2 字段数值排序
sort -k 3,3r data.txt         # 第 3 字段逆序
sort -k 1,1 -k 2,2n data.txt  # 主键第 1 字段字典序, 次键第 2 字段数值序

sort -t: -k 3,3n /etc/passwd  # -t: 指定字段分隔符 (按 UID 排序 /etc/passwd)
sort -t, -k 2 data.csv        # CSV 按第 2 列排序

sort -b data.txt              # -b: 忽略前导空格 (比较键值前忽略空白)
sort -f data.txt              # -f: 大小写不敏感排序 (fold)
sort -i data.txt              # -i: 忽略非打印字符

sort -c file.txt              # 检查文件是否已排序 (不排序, 仅报告)
sort -C file.txt              # 同 -c 但不输出错误信息 (静默, 用返回值判断)

sort -m sorted1.txt sorted2.txt  # 合并已排序文件 (不重新排序)

sort --parallel=4 bigfile.txt  # 使用 4 个线程并行排序
sort -S 500M bigfile.txt       # 指定内存使用上限 (大文件排序)
sort -T /tmp bigfile.txt       # 指定临时文件目录

sort -z file.txt               # NUL 分隔输入记录 (处理含换行的文件名)
sort -z file.txt | xargs -0 process  # 与 xargs -0 配合
```

#### `shuf` — 随机打乱

```bash
shuf file.txt                 # 随机打乱文件行顺序
shuf -n 5 file.txt            # 随机抽取 5 行
shuf -i 1-100                 # 生成 1~100 的随机排列
shuf -i 1-100 -n 10           # 从 1~100 中随机抽取 10 个不重复的数
shuf -r -n 100 -e a b c d     # -r: 允许重复; -e: 从参数列表中选取
shuf --random-source=/dev/urandom file.txt  # 指定随机源
```

#### `uniq` — 去重 (处理相邻重复行)

```bash
# 注意: uniq 只处理相邻的重复行, 使用前通常需先 sort
sort file.txt | uniq          # 排序后去重

uniq file.txt                 # 去除相邻重复行
uniq -c file.txt              # 在每行前显示重复次数
uniq -d file.txt              # 只输出重复的行 (duplicate)
uniq -u file.txt              # 只输出不重复的行 (unique)
uniq -D file.txt              # 输出所有重复行 (每个都输出, 非仅一次)

uniq -i file.txt              # 大小写不敏感比较
uniq -f 2 file.txt            # -f: 忽略前 2 个字段后比较
uniq -s 4 file.txt            # -s: 跳过前 4 个字符后比较
uniq -w 10 file.txt           # -w: 只比较每行的前 10 个字符

uniq -z file.txt              # NUL 分隔输入/输出

# 实用统计: 统计日志中各 IP 的出现次数
awk '{print $1}' access.log | sort | uniq -c | sort -rn | head -20
```

#### `comm` — 逐行比较两个有序文件

```bash
# comm 输出三列: 仅在 file1 中 | 仅在 file2 中 | 两者共有
comm sorted1.txt sorted2.txt

comm -1 sorted1.txt sorted2.txt   # 隐藏第 1 列 (只显示 file2 独有 + 共有)
comm -2 sorted1.txt sorted2.txt   # 隐藏第 2 列
comm -3 sorted1.txt sorted2.txt   # 隐藏第 3 列 (只显示差异行)
comm -12 sorted1.txt sorted2.txt  # 只显示共有行 (交集)
comm -23 sorted1.txt sorted2.txt  # 只显示 file1 独有行 (file1 - file2)
comm -13 sorted1.txt sorted2.txt  # 只显示 file2 独有行 (file2 - file1)

comm --check-order f1 f2          # 检查输入是否已排序
comm --nocheck-order f1 f2        # 不检查排序 (性能更高但可能误判)
comm -z f1 f2                     # NUL 分隔
```

#### `tsort` — 拓扑排序

```bash
# tsort: 从有向图的边列表中计算拓扑顺序
# 输入格式: 每行两个节点 "A B" 表示 A 必须在 B 之前

cat dependencies.txt
# compile link
# parse compile
# lex parse

tsort dependencies.txt
# lex
# parse
# compile
# link

# 检测循环依赖:
echo -e "A B\nB A" | tsort
# tsort: -: input contains a loop:  ← 检测到循环
```

#### `ptx` — 置换索引 (Permuted Index)

```bash
ptx words.txt                 # 生成 KWIC (Key Word In Context) 索引
ptx -f words.txt              # 大小写折叠
ptx -w 100 words.txt          # 输出宽度 100 列
ptx -g 3 words.txt            # 上下文间隙 3 列
ptx -b break.txt words.txt    # 指定单词分隔符文件
ptx -i ignore.txt words.txt   # 指定忽略词表
ptx -o only.txt words.txt     # 只索引指定词表中的词
ptx -r words.txt              # 只读模式: 不对单词做处理
ptx -T words.txt              # 输出 TeX 格式
```

---

### 4.6 字段与字符操作

#### `cut` — 提取列/字段

```bash
cut -c 1-10 file.txt          # 提取每行第 1-10 个字符
cut -c 5 file.txt             # 提取第 5 个字符
cut -c 1,5,10 file.txt        # 提取第 1, 5, 10 个字符
cut -c -5 file.txt            # 提取前 5 个字符
cut -c 5- file.txt            # 从第 5 个字符到行尾

cut -b 1-10 file.txt          # 按字节提取 (多字节字符时与 -c 不同)

cut -d: -f1 /etc/passwd       # -d: 分隔符; -f1: 第 1 字段 → 提取用户名
cut -d: -f1,7 /etc/passwd     # 提取第 1 和第 7 字段 (用户名和 shell)
cut -d, -f2-4 data.csv        # 提取 CSV 第 2-4 列
cut -d: -f3- /etc/passwd      # 从第 3 字段到末尾
cut -d: --complement -f1 /etc/passwd  # 提取除第 1 字段外的所有字段

cut --output-delimiter=" | " -d: -f1,3 /etc/passwd
# 自定义输出分隔符: root | 0

cut -z -d: -f1 /etc/passwd    # NUL 分隔记录 (处理含换行的字段)
```

#### `paste` — 列合并

```bash
paste file1.txt file2.txt     # 横向合并两个文件 (tab 分隔)
paste -d, file1.txt file2.txt # 指定分隔符为逗号
paste -d'|,:' f1 f2 f3        # 循环使用多个分隔符: col1|col2,col3:col4...
paste -s file.txt             # -s: 将单个文件的所有行合并为一行 (tab 分隔)
paste -s -d, file.txt         # 合并为一行, 逗号分隔
paste - - < file.txt          # 将 stdin 的相邻两行并为一行 (两列)
paste - - - < file.txt        # 每三行合并为一行 (三列)
paste -z f1 f2                # NUL 分隔
```

#### `join` — 关系型连接

```bash
# join: 基于共同字段合并两个有序文件 (类似 SQL JOIN)
# 两个文件必须按 join 字段排序

join file1.txt file2.txt      # 默认: 按第 1 字段内连接 (INNER JOIN)

join -1 2 -2 1 f1.txt f2.txt  # -1 2: f1 的第 2 字段; -2 1: f2 的第 1 字段
join -t: -1 1 -2 1 f1 f2      # -t: 指定字段分隔符

join -a 1 f1.txt f2.txt       # LEFT OUTER JOIN: 输出 f1 中无匹配的行
join -a 2 f1.txt f2.txt       # RIGHT OUTER JOIN
join -a 1 -a 2 f1.txt f2.txt  # FULL OUTER JOIN

join -v 1 f1.txt f2.txt       # 只输出 f1 中不匹配的行 (相当于 f1 - f2)
join -v 2 f1.txt f2.txt       # 只输出 f2 中不匹配的行

join -e "N/A" -o 1.1,2.2 f1 f2  # -e: 缺失字段用 "N/A" 填充; -o: 指定输出字段
join --check-order f1 f2       # 检查输入是否已排序
join -i f1.txt f2.txt          # 大小写不敏感
join -z f1 f2                  # NUL 分隔
```

#### `tr` — 字符转换/删除

```bash
# ── 字符转换 ──────────────────────────────────────────────────────────────

echo "Hello World" | tr 'a-z' 'A-Z'   # 转换为大写
echo "Hello World" | tr 'A-Z' 'a-z'   # 转换为小写
echo "Hello World" | tr ' ' '_'        # 空格替换为下划线
echo "abc123" | tr '0-9' 'X'           # 数字替换为 X

# POSIX 字符类
echo "Hello123" | tr '[:lower:]' '[:upper:]'  # 转大写
echo "Hello 123!" | tr -d '[:digit:]'          # 删除所有数字
echo "Hello\t\nWorld" | tr '[:space:]' ' '     # 所有空白替换为空格

# ── 删除与压缩 ─────────────────────────────────────────────────────────────

echo "hello" | tr -d 'aeiou'           # -d: 删除指定字符集中的字符
echo "  hello   world  " | tr -s ' '   # -s: 压缩连续重复字符为单个
echo "111222333" | tr -s '123'         # 压缩: 123
echo "a\n\n\nb" | tr -s '\n'           # 压缩连续空行

tr -cd '[:print:]' < file.bin          # 删除所有非打印字符 (-c: complement 补集)
tr -d '\r' < dos.txt > unix.txt        # 转换 DOS 换行符 (\r\n → \n)

# ── 常用组合 ──────────────────────────────────────────────────────────────

tr -s '[:space:]' '\n' < file.txt      # 将所有空白转为换行 (每词一行)
tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c 32  # 生成 32 字符随机密码
```

#### `expand` / `unexpand` — 制表符与空格互转

```bash
expand file.txt               # 将制表符 \t 转换为空格 (默认 tab-stop 每 8 列)
expand -t 4 file.txt          # tab-stop 设为 4 列
expand -t 4,8,12 file.txt     # 自定义多个 tab-stop 位置
expand -i file.txt            # -i: 只转换行首的制表符

unexpand file.txt             # 将前导空格转换回制表符
unexpand -a file.txt          # -a: 转换所有可能的空格 (不仅行首)
unexpand -t 4 file.txt        # tab-stop 设为 4
unexpand --first-only file.txt # 只处理行首空白
```

---

### 4.7 文件空间、打印、重定向

#### `df` — 报告文件系统磁盘空间使用情况

```bash
# ── 基础用法 ──────────────────────────────────────────────────────────────

df                           # 显示所有已挂载文件系统的磁盘使用情况
df /home                     # 显示指定路径所在文件系统的使用情况
df -h                        # human-readable: 自动选择 K/M/G/T 单位
df -H                        # 使用 SI 单位 (1000 进制)
df -m                        # 以 MB 为单位显示 (1 MiB = 1024 KiB)
df -k                        # 以 KB 为单位显示 (默认块大小 1024 字节)
df -B 1M                     # 以 1 MiB 为单位显示块大小

# ── 包含与排除 ────────────────────────────────────────────────────────────

df -a                        # 包含伪文件系统 (如 proc, tmpfs)
df -l                        # 仅显示本地文件系统 (不包含 nfs, fuse)
df -t ext4                   # 仅显示指定类型的文件系统
df -t tmpfs -t ext4          # 多种类型
df -x tmpfs                  # 排除指定类型的文件系统
df -x squashfs -x devtmpfs   # 排除多种类型

# ── 输出格式控制 ──────────────────────────────────────────────────────────

df --total                   # 末尾输出总计行
df -i                        # 显示 inode 使用情况而非块使用
df -P                        # 使用 POSIX 可移植输出格式 (每行一个设备)
df --output=source,size,used,avail,pcent,target  # 自定义输出列
df --output=source,pcent -h  # 仅显示设备名和使用百分比
df --no-sync                 # 默认: 不调用 sync(2) 直接读取缓存
df --sync                    # 显示前先调用 sync(2) 同步内存与磁盘

# ── 底层说明 ──────────────────────────────────────────────────────────────
# df 读取 /proc/self/mountinfo 和 /proc/partitions 获取挂载点与块设备信息
# 实际空间数据来自 statfs(2) / statvfs(2) 系统调用
```

#### `du` — 估算文件/目录磁盘使用空间

```bash
# ── 基础用法 ──────────────────────────────────────────────────────────────

du                           # 当前目录下每个子目录的大小 (默认块大小 1024 字节)
du /home                     # 指定目录
du file.txt                  # 单个文件的大小

du -h                        # human-readable: 自动选择单位
du -k                        # 以 KB 为单位 (1024 字节)
du -m                        # 以 MB 为单位
du -b                        # 以字节为单位 (等价于 --apparent-size --block-size=1)
du -B 1M                     # 以 1 MiB 为单位

# ── 汇总与递归控制 ────────────────────────────────────────────────────────

du -s                        # 仅显示总计 (summary)
du -s -h                     # 汇总并人类可读
du -c                        # 显示总计行 (可与 -s 组合)
du -a                        # 显示文件的大小 (不只目录)
du -d 1                      # 递归深度为 1 (仅直接子项)
du --max-depth=1             # 同上
du -d 0                      # 同 -s

# ── 空间计算方式 ──────────────────────────────────────────────────────────

du --apparent-size           # 显示文件逻辑大小 (而非磁盘占用)
du --apparent-size -h        # 类似 ls -lh 的大小
du                           # 默认显示磁盘实际占用 (包含间接块、稀疏文件空洞不计)

# ── 排除与过滤 ────────────────────────────────────────────────────────────

du --exclude="*.o"           # 排除匹配 glob 的文件/目录
du --exclude-from=exclude.txt # 从文件中读取排除模式
du --exclude-caches          # 排除包含 CACHEDIR.TAG 的目录
du -S                        # 不包含子目录大小 (separate dirs)

# ── 排序与时间 ────────────────────────────────────────────────────────────

du -h | sort -h              # 按大小排序 (需要 sort -h)
du -t 1G                     # 只显示大小超过 1GB 的项
du --time                    # 显示目录的 mtime
du --time=atime              # 显示 atime
du --time=ctime              # 显示 ctime

# ── 跨文件系统与链接 ──────────────────────────────────────────────────────

du -x                        # 仅在同一文件系统内计算 (不跨越挂载点)
du -L                        # 跟随符号链接 (计算链接目标的大小)
du -P                        # 不跟随符号链接 (默认)

# ── 底层说明 ──────────────────────────────────────────────────────────────
# du 通过 fts(3) 或 nftw(3) 遍历目录树，对每个文件调用 stat(2) / lstat(2)
# 累计 st_blocks * 512 字节 (实际占用) 或 st_size (表观大小)
```

#### `stat` — 显示文件或文件系统状态

```bash
# ── 基础用法 ──────────────────────────────────────────────────────────────

stat file.txt                # 显示文件的 inode 信息 (大小、块数、权限、时间戳)
stat -f /                    # 显示文件系统状态 (块大小、总块数、可用数等)
stat -L symlink.txt          # 跟随符号链接: 显示链接目标的信息
stat -c "%s %n" file.txt     # 自定义输出格式

# ── 常用格式符 ────────────────────────────────────────────────────────────

# 文件信息格式符
stat -c "%n" file.txt        # %n: 文件名
stat -c "%s" file.txt        # %s: 文件大小 (字节)
stat -c "%b" file.txt        # %b: 占用的 512-byte 块数
stat -c "%a" file.txt        # %a: 权限 (八进制)
stat -c "%A" file.txt        # %A: 权限字符串 (rw-r--r--)
stat -c "%u %U" file.txt     # %u: UID, %U: 用户名
stat -c "%g %G" file.txt     # %g: GID, %G: 组名
stat -c "%h" file.txt        # %h: 硬链接数
stat -c "%i" file.txt        # %i: inode 编号
stat -c "%x" file.txt        # %x: atime (最后访问)
stat -c "%y" file.txt        # %y: mtime (内容修改)
stat -c "%z" file.txt        # %z: ctime (元数据变更)
stat -c "%w" file.txt        # %w: birth time (创建时间, 若支持)

# 文件系统格式符 ( -f 模式)
stat -f -c "%T" /            # %T: 文件系统类型 (ext4/xfs/btrfs)
stat -f -c "%s" /            # %s: 最佳传输块大小
stat -f -c "%S" /            # %S: 基本块大小 (用于 inode 和空间统计)
stat -f -c "%b" /            # %b: 总数据块数
stat -f -c "%f" /            # %f: 空闲块数
stat -f -c "%a" /            # %a: 非特权用户可用块数
stat -f -c "%c" /            # %c: 总 inode 数
stat -f -c "%d" /            # %d: 空闲 inode 数

# ── 时间戳格式控制 ────────────────────────────────────────────────────────

stat --printf='%y\n' file.txt  # 类似 -c, 但反斜杠转义生效
stat -c "%y" file.txt | cut -d'.' -f1  # 去掉纳秒部分

# ── 底层系统调用 ──────────────────────────────────────────────────────────
# stat 调用 newfstatat(2) (或 fstatat(2)), statfs(2) 用于文件系统信息
```

#### `sync` — 刷新文件系统缓冲区

```bash
# sync: 将所有未写入磁盘的缓存数据 (dirty buffers) 写回磁盘
sync                         # 刷新所有文件系统

sync /dev/sda                # 仅刷新指定设备 (GNU 扩展)
sync -f /home                # 刷新包含该文件的文件系统
sync -d                      # 只刷新文件数据, 不刷新元数据 (GNU 扩展)

# ── 内核工作原理 ──────────────────────────────────────────────────────────
# sync 调用 sync(2) 或 syncfs(2) 系统调用
# sync(2): 调度所有脏块写回 (不等待完成)
# syncfs(2): 同步指定文件系统
# 安全移除 USB 设备前应执行 sync 避免数据丢失

# 更彻底的同步: fsync(2) / fdatasync(2) 针对特定 fd
dd if=/dev/zero of=test bs=1M count=100 conv=fsync  # dd 完成前调用 fsync
```

#### `truncate` — 缩小或扩展文件大小

```bash
# 基础用法
truncate -s 10M file.bin     # 将文件大小设置为 10 MiB
truncate -s 0 file.txt       # 清空文件内容 (保留权限、时间戳)
truncate -s -5M bigfile      # 从文件末尾减少 5 MiB
truncate -s +2M sparse       # 在末尾增加 2 MiB (空洞 Zero-fill)

truncate -s 1G --no-create  # 如果文件不存在, 不创建新文件
truncate -s 1G -c           # 同 --no-create

# 稀疏文件支持:
# 当扩大文件时, 新空间被当作"空洞", 不占用实际磁盘块 (除非指定 --io-blocks)
truncate -s 100G large_sparse  # 瞬间完成, 实际占用很少

# 对比 fallocate:
fallocate -l 10G file        # 预分配实际磁盘空间 (不支持缩小)
truncate -s 10G file         # 创建稀疏文件或打洞

# 底层系统调用:
# truncate(2) / ftruncate(2) — 直接修改 inode 中的 i_size 字段
# 扩大时, 文件系统在 inode 中标记新范围为未分配 (空洞)
```

#### `echo` — 输出一行字符串

```bash
# ── 基础语法 ──────────────────────────────────────────────────────────────

printf "Hello, %s\n" "World"       # 输出 "Hello, World" + 换行
printf "Number: %d\n" 42           # %d: 十进制整数
printf "Hex: %x\n" 255             # %x: 十六进制 (ff)
printf "Float: %.2f\n" 3.14159     # %.2f: 保留两位小数

# ── 格式说明符 ────────────────────────────────────────────────────────────

# %s    字符串
# %d / %i  有符号十进制整数
# %u    无符号十进制整数
# %o    八进制
# %x / %X  十六进制 (小写/大写)
# %f / %F  浮点数 (默认 6 位小数)
# %e / %E  科学计数法
# %g / %G  自动选择 %f 或 %e
# %b    扩展反斜杠转义 (类似 echo -e)
# %q    以 shell 可重用格式输出 (转义特殊字符)
# %%    输出百分号本身

printf "|%10s|\n" "right"          # 右对齐宽度 10: "|     right|"
printf "|%-10s|\n" "left"          # 左对齐宽度 10: "|left      |"
printf "%04d\n" 7                  # 补零: "0007"

# ── 转义序列 (格式字符串中) ─────────────────────────────────────────────────

printf "Line1\nLine2"              # \n: 换行
printf "Tab\tSeparated\n"          # \t: 制表符
printf "Octal\101\102\103\n"       # \ooo: 八进制字节 → "ABC"
printf "Hex\x48\x69\n"             # \xHH: 十六进制 → "Hi"

# ── 多参数处理 ────────────────────────────────────────────────────────────

printf "%s %d\n" "Item" 10 "Item" 20   # 格式串重复使用: 输出两行
printf "%s\n" a b c                # 每行一个: a<换行>b<换行>c

# ── 实际应用 ──────────────────────────────────────────────────────────────

printf "%-20s %10s\n" "File" "Size"   # 生成表格头部
printf "%-20s %10d\n" "data.bin" 1024

# 生成 `/dev/zero` 类似效果 (输出 NUL 字节)
printf "\0\0\0\0" > null.bin

# 输出不带换行的二进制数据
printf "\x48\x65\x6c\x6c\x6f" > hello.bin
```

#### `yes` — 重复输出字符串

```bash
# 基础用法
yes                         # 无限输出 "y" (每行一个, 持续到进程被杀死)
yes n                       # 无限输出 "n"
yes "I agree"               # 输出自定义字符串

# 典型用途: 自动确认交互式命令
yes | rm -rf some_dir/      # 自动回答 y (但 rm -f 不需要)
yes | make oldconfig        # 在 kernel 配置时回答默认 y
yes n | ./interactive_script  # 自动回答 n

# 限制输出数量
yes | head -n 100           # 只输出 100 行
yes "text" | head -c 1M     # 输出 1MB 重复文本

# 速度优化: yes 使用 putchar 循环, 极快
time yes | head -n 10000000 > /dev/null   # 测试输出速度

# 底层: 简单循环调用 write(2), 利用管道缓冲
```

#### `tee` — 重定向输出到多个目标

```bash
# ── 基础用法 ──────────────────────────────────────────────────────────────

command | tee file.txt       # 将 stdout 同时输出到终端和 file.txt
command | tee -a file.txt    # 追加到文件 (而非覆盖)

# ── 多文件输出 ────────────────────────────────────────────────────────────

ls -l | tee out1.txt out2.txt out3.txt   # 同时写入三个文件

# ── 与其他命令组合 ────────────────────────────────────────────────────────

# 既保存日志又在管道中进一步处理
make 2>&1 | tee build.log | grep -i error

# 交互式输入同时记录
tee script.log <<'EOF' | sh
echo "Doing something"
ls -la
EOF

# 使用 tee 写入需要提权的文件 (配合 sudo)
echo "nameserver 8.8.8.8" | sudo tee /etc/resolv.conf

# ── 选项 ──────────────────────────────────────────────────────────────────

tee -i file.txt              # 忽略中断信号 (INT)
tee --output-error=warn      # 写入错误时显示警告但继续
tee --output-error=exit      # 写入错误时退出

# ── 底层说明 ──────────────────────────────────────────────────────────────
# tee 通过 splice(2) / sendfile(2) 零拷贝优化 (Linux 内核支持)
# 将 stdin 数据循环复制到所有输出 fd (包括 stdout 和文件)
```

---

## 5. Coreutils & Glibc 源码结构溯源

### 5.1 GNU Coreutils 源码组织

```
gnu-coreutils/
├── src/               ← 核心: 每个命令对应一个 .c 文件
│   ├── ls.c           ← ls, dir, vdir (通过 #define LS_PROG 区分行为)
│   ├── cp.c           ← cp (调用 copy.c 中的核心逻辑)
│   ├── copy.c         ← cp/mv/install 共享的文件复制引擎
│   ├── mv.c           ← mv
│   ├── cat.c          ← cat (含 sendfile/splice 零拷贝路径)
│   ├── rm.c           ← rm
│   ├── ln.c           ← ln
│   ├── chmod.c        ← chmod
│   ├── sort.c         ← sort (含并行排序, 外部排序逻辑)
│   ├── cut.c          ← cut
│   ├── tr.c           ← tr
│   └── ...            ← 每个 Coreutils 工具均为独立 .c 文件
│
├── lib/               ← 共享库: 错误处理, 引用计数, hash 表, 文件操作封装
│   ├── filemode.c     ← 权限位 → 字符串转换 (ls -l 第一列)
│   ├── copy-file.c    ← 底层文件复制 (reflink, sparse, CoW 逻辑)
│   ├── stat-time.h    ← 纳秒精度时间戳处理
│   └── xmalloc.c      ← 带错误检查的 malloc 封装
│
├── tests/             ← Autotest 测试套件
└── configure.ac       ← Autoconf 构建配置
```

```bash
# 查看 Coreutils 版本与来源
ls --version
# ls (GNU coreutils) 9.4
# Copyright (C) 2023 Free Software Foundation, Inc.

# 查看某个命令的实际路径
which cat
type -a ls   # 显示所有匹配 (内建/外部/别名)

# 反汇编查看 cat 的零拷贝路径 (需 binutils)
objdump -d /bin/cat | grep -A5 sendfile
```

### 5.2 Glibc 文件操作系统调用接口

Glibc 作为 C 标准库, 在用户空间封装了内核系统调用:

```c
// Glibc 提供的文件操作 POSIX 接口 (封装对应的 syscall)

#include <fcntl.h>
int open(const char *pathname, int flags, mode_t mode);
// → syscall: openat(AT_FDCWD, pathname, flags, mode)

#include <unistd.h>
ssize_t read(int fd, void *buf, size_t count);   // → syscall: read(2)
ssize_t write(int fd, const void *buf, size_t count); // → syscall: write(2)
int close(int fd);                               // → syscall: close(2)
int unlink(const char *pathname);               // → syscall: unlinkat(2)
int rename(const char *old, const char *new);   // → syscall: renameat2(2)

#include <sys/stat.h>
int stat(const char *path, struct stat *buf);   // → syscall: newfstatat(2)
int lstat(const char *path, struct stat *buf);  // 不跟随符号链接
int fstat(int fd, struct stat *buf);            // 通过 fd 查询

#include <dirent.h>
DIR *opendir(const char *name);                 // → syscall: openat(2)
struct dirent *readdir(DIR *dirp);              // → syscall: getdents64(2)
int closedir(DIR *dirp);

#include <sys/sendfile.h>
ssize_t sendfile(int out_fd, int in_fd, off_t *offset, size_t count);
// 零拷贝文件传输 (数据在内核缓冲区直接传输, 不经过用户空间)
```

```bash
# 用 strace 追踪 ls 的实际系统调用序列
strace -e trace=openat,getdents64,newfstatat,write ls /etc 2>&1 | head -40
# openat(AT_FDCWD, "/etc", O_RDONLY|O_NONBLOCK|O_CLOEXEC|O_DIRECTORY) = 3
# getdents64(3, ..., 32768) = 1368      ← 读取目录项
# newfstatat(3, "passwd", {st_mode=S_IFREG|0644, st_size=2847, ...}) = 0
# write(1, "passwd\n", 7)              ← 输出到 stdout

# 用 strace 追踪 cp 的调用
strace -e trace=openat,read,write,sendfile cp /etc/passwd /tmp/test 2>&1
```

---

## 6. 多维度对比表格

### 6.1 `ls` vs `dir` vs `vdir`

| 特性 | `ls` | `dir` | `vdir` |
|------|------|-------|--------|
| 默认格式 | 多列 (终端) / 单列 (管道) | 多列 (`-C`) | 长格式 (`-l`) |
| 默认颜色 | `--color=auto` | `--color=never` | `--color=never` |
| 源码实现 | `src/ls.c` | `src/dir.c` (共享 ls.c 逻辑) | `src/vdir.c` (共享 ls.c 逻辑) |
| 主要用途 | 交互式终端浏览 | 脚本/无颜色输出 | 脚本/长格式输出 |
| POSIX 标准 | Yes | No (GNU 扩展) | No (GNU 扩展) |

### 6.2 `ln` (硬链接) vs `ln -s` (软链接)

| 特性 | 硬链接 (Hard Link) | 软链接 (Symbolic Link) |
|------|-------------------|----------------------|
| inode | 共享同一 inode | 独立 inode (type=`S_IFLNK`) |
| 跨文件系统 | ❌ 不支持 | ✅ 支持 |
| 链接目录 | ❌ 不支持 (根目录除外) | ✅ 支持 |
| 原始文件删除后 | 数据仍可访问 (nlink > 0) | 链接悬空 (dangling link) |
| `ls -l` 显示 | 普通文件样式 | `link -> target` |
| `stat` 显示 | Links: 2 (nlink 增加) | Links: 1 (独立 inode) |
| 相对路径 | 不适用 | 相对于链接文件所在目录解析 |
| 系统调用 | `link(2)` / `linkat(2)` | `symlink(2)` / `symlinkat(2)` |
| 磁盘空间 | 不额外占用块 | 短路径存 inode 内; 长路径占 1 块 |
| 用途 | 文件备份, 防意外删除 | 版本管理, 跨 FS 引用, 配置管理 |

### 6.3 GNU 原生工具 vs Modern Unix 替代工具

| 传统工具 | 现代替代 | 主要优势 | 语言 | 安装 |
|----------|---------|---------|------|------|
| `ls` | `eza` (原 exa) | Git 状态集成, 树形视图, 图标, 更好的颜色方案 | Rust | `apt install eza` |
| `cat` | `bat` | 语法高亮, Git 差异显示, 行号, 分页器集成 | Rust | `apt install bat` |
| `find` | `fd` | 更快, 默认忽略 `.gitignore`, 语法更简洁 | Rust | `apt install fd-find` |
| `grep` | `ripgrep (rg)` | 多线程, 自动忽略 `.gitignore`, PCRE2 支持 | Rust | `apt install ripgrep` |
| `du` | `dust` | 直观的树形大小可视化 | Rust | cargo |
| `df` | `duf` | 彩色分组显示, 更直观 | Go | `apt install duf` |
| `top` | `btop` | TUI 图形化, 进程树, 网络/磁盘监控 | C++ | `apt install btop` |
| `sed` | `sd` | 更直观的语法 (无需反斜杠地狱) | Rust | cargo |
| `wc -l` | `tokei` | 按语言统计代码行数/注释/空行 | Rust | cargo |
| `hexdump` | `hexyl` | 彩色字节分类显示 | Rust | cargo |

---

## 7. 附录: 技术溯源归纳

### 7.1 核心系统调用表

| 系统调用 | 原型 | 功能 | 相关命令 |
|---------|------|------|---------|
| `openat(2)` | `openat(dirfd, path, flags, mode)` | 打开/创建文件 | `cat`, `cp`, `touch`, `install` |
| `read(2)` | `read(fd, buf, count)` | 从 fd 读取字节 | `cat`, `wc`, `head`, `tail` |
| `write(2)` | `write(fd, buf, count)` | 向 fd 写入字节 | `cat`, `cp`, `tee` |
| `close(2)` | `close(fd)` | 关闭文件描述符 | 所有文件操作命令 |
| `newfstatat(2)` | `fstatat(dirfd, path, statbuf, flags)` | 查询文件元数据 (inode) | `ls`, `stat`, `cp`, `find` |
| `lstat(2)` | `lstat(path, statbuf)` | 查询链接本身的元数据 | `ls -l`, `stat` |
| `getdents64(2)` | `getdents64(fd, dirp, count)` | 读取目录项 | `ls`, `find`, `du` |
| `unlinkat(2)` | `unlinkat(dirfd, path, flags)` | 删除文件/目录 | `rm`, `unlink` |
| `renameat2(2)` | `renameat2(od, op, nd, np, flags)` | 原子重命名 | `mv`, `cp` (temp→final) |
| `linkat(2)` | `linkat(olddirfd, oldpath, ...)` | 创建硬链接 | `ln` |
| `symlinkat(2)` | `symlinkat(target, newdirfd, linkpath)` | 创建软链接 | `ln -s` |
| `readlinkat(2)` | `readlinkat(dirfd, path, buf, bufsiz)` | 读取链接目标 | `readlink` |
| `chdir(2)` | `chdir(path)` | 切换工作目录 | `cd` (shell builtin) |
| `chmod(2)` | `fchmodat(dirfd, path, mode, flags)` | 修改权限位 | `chmod` |
| `chown(2)` | `fchownat(dirfd, path, uid, gid, flags)` | 修改所有者/组 | `chown`, `chgrp` |
| `utimensat(2)` | `utimensat(dirfd, path, times, flags)` | 修改时间戳 | `touch` |
| `sendfile(2)` | `sendfile(out_fd, in_fd, offset, count)` | 零拷贝传输 | `cat` (优化路径), `cp` |
| `splice(2)` | `splice(fd_in, off_in, fd_out, off_out, len, flags)` | 管道零拷贝 | `cat` (管道优化) |
| `mkdirat(2)` | `mkdirat(dirfd, path, mode)` | 创建目录 | `mkdir` |
| `mknodat(2)` | `mknodat(dirfd, path, mode, dev)` | 创建特殊文件 | `mknod`, `mkfifo` |
| `fallocate(2)` | `fallocate(fd, mode, offset, len)` | 预分配/打洞 | `fallocate`, 稀疏文件 |
| `ioctl(2)` | `ioctl(fd, request, ...)` | 设备控制/reflink | `cp --reflink` (Btrfs/XFS) |

### 7.2 Inode 结构快照 (ext4 / Linux VFS)

```c
// include/linux/fs.h (简化)
struct inode {
    umode_t         i_mode;      // 文件类型 + 权限位 (16-bit)
    unsigned short  i_opflags;   // 操作标志
    kuid_t          i_uid;       // 所有者 UID
    kgid_t          i_gid;       // 所属组 GID
    unsigned int    i_flags;     // 文件系统挂载标志
    loff_t          i_size;      // 文件字节大小 (逻辑大小)
    struct timespec64 i_atime;   // 最后访问时间 (Access Time)
    struct timespec64 i_mtime;   // 最后修改时间 (Modification Time)
    struct timespec64 i_ctime;   // 最后状态变更时间 (Change Time)
    unsigned int    i_nlink;     // 硬链接计数
    dev_t           i_rdev;      // 设备号 (字符/块设备文件专用)
    blkcnt_t        i_blocks;    // 512-byte 块数量 (磁盘占用)
    unsigned long   i_ino;       // inode 编号 (FS 内唯一)
    // ext4 特定: Extent Tree 根节点 (在 i_data[15] 中)
    // struct ext4_inode_info 包含 ext4 专有字段
};
```

### 7.3 常用转义字符表

| 转义序列 | ASCII 值 | 名称 | 在文本工具中的行为 |
|---------|---------|------|-----------------|
| `\n` | 0x0A | 换行 (LF) | 文本行分隔符; `echo -e "\n"` 输出新行 |
| `\r` | 0x0D | 回车 (CR) | Windows 行尾 `\r\n`; `tr -d '\r'` 去除 |
| `\t` | 0x09 | 水平制表符 | `cut`, `paste`, `join` 默认分隔符; `expand` 转空格 |
| `\0` | 0x00 | 空字符 (NUL) | `sort -z`, `find -print0`, `xargs -0` 的记录分隔符 |
| `\a` | 0x07 | 响铃 (BEL) | `echo -e "\a"` 触发终端蜂鸣 |
| `\b` | 0x08 | 退格 (BS) | `cat -v` 显示为 `^H` |
| `\f` | 0x0C | 换页 (FF) | `pr -F` 使用换页符分页 |
| `\v` | 0x0B | 垂直制表符 | 少见; `cat -v` 显示为 `^K` |
| `\\` | 0x5C | 反斜杠 | 在 `tr`, `sed` 等中需转义 |
| `\xHH` | 任意 | 十六进制字节 | `echo -e "\x41"` → `A`; `printf "\x00"` 输出 NUL |
| `\uHHHH` | Unicode | Unicode 码点 | `printf "\u4e2d\u6587"` → `中文` |
| `^I` | 0x09 | 制表符 (cat -A) | `cat -A` 将 \t 显示为 `^I` |
| `^M` | 0x0D | 回车 (cat -A) | `cat -A` 将 \r 显示为 `^M` |
| `$` (行尾) | — | 行尾标记 | `cat -E` / `cat -A` 在每行末显示 `$` |

### 7.4 文件类型字符对照表

| `ls -l` 首字符 | 文件类型 | `stat` 中的类型 | 创建命令 |
|---------------|---------|----------------|---------|
| `-` | 普通文件 | `S_IFREG` | `touch`, `cp`, 重定向 |
| `d` | 目录 | `S_IFDIR` | `mkdir` |
| `l` | 符号链接 | `S_IFLNK` | `ln -s` |
| `b` | 块设备 | `S_IFBLK` | `mknod b` |
| `c` | 字符设备 | `S_IFCHR` | `mknod c` |
| `p` | 命名管道 (FIFO) | `S_IFIFO` | `mkfifo` |
| `s` | Unix 域 Socket | `S_IFSOCK` | `socket(2)` |

---

> **Security/Safety Note**
>
> 1. `rm -rf`: 无法撤销。生产环境应使用 `trash-cli` (可恢复的删除) 或至少 `rm -ri` 交互确认。
> 2. `shred` 在 SSD/NVMe 上不可靠: 使用 `nvme sanitize` 或 ATA `hdparm --security-erase`。
> 3. `chmod 777`: 避免在多用户系统上使用。最小权限原则: 给予完成任务所需的最低权限。
> 4. `chmod +s` (SUID/SGID): 存在提权风险。定期用 `find / -perm /6000 -type f` 审计 SUID 文件。
> 5. `cat` 与二进制: 将二进制文件 cat 到终端可能注入 ANSI 转义序列 (终端注入攻击)。使用 `cat -v` 或 `strings` 安全预览。
> 6. 符号链接攻击 (Symlink Attack): 竞争条件下, 临时文件创建可被利用。使用 `mktemp` + `O_EXCL` 标志安全创建临时文件。
> 7. `sort` 与 `uniq` 处理敏感数据时注意 `/tmp` 临时文件路径 (通过 `-T` 指定私有目录)。
