# 第六章: 数据流转、打包压缩与归档艺术

---

## 目录

1. [底层逻辑: 打包与压缩的本质区别](#1-底层逻辑-打包与压缩的本质区别)
2. [流式处理与管道架构](#2-流式处理与管道架构)
3. [归档工具全集](#3-归档工具全集)
4. [压缩算法与工具全集](#4-压缩算法与工具全集)
5. [数据同步与块克隆](#5-数据同步与块克隆)
6. [文件查找与联动](#6-文件查找与联动)
7. [校验与数据完整性](#7-校验与数据完整性)
8. [多维度对比表格](#8-多维度对比表格)
9. [附录: 技术溯源归纳](#9-附录-技术溯源归纳)

---

## 1. 底层逻辑: 打包与压缩的本质区别

### 1.1 核心概念解析

**打包 (Archiving)** 与 **压缩 (Compression)** 是两个在概念层面完全正交的操作, 却经常被混为一谈。

| 维度 | 打包 (Archiving) | 压缩 (Compression) |
|---|---|---|
| 本质 | 将多个文件/目录的元数据与数据流**串联拼接**为单一字节流 | 通过算法对**熵 (Entropy)** 进行编码, 减少信息冗余 |
| 输入 | N 个文件 + N 套元数据 (权限, 时间戳, 所有权) | 单一字节流 |
| 输出 | 单一字节流 (体积 ≥ 原始总和) | 单一字节流 (体积 ≤ 输入) |
| 代表工具 | `tar`, `cpio`, `ar` | `gzip`, `xz`, `zstd` |
| 是否缩减体积 | 否 | 是 |
| 是否保留文件系统元数据 | 是 | 否 (仅处理数据流) |

**深度思考: 为什么 `tar.gz` 需要两步?**

`tar` 的历史设计目标是磁带设备 (Tape ARchive)。磁带是顺序访问设备, 天然契合流式处理模型。`tar` 本身不做压缩, 它只负责将文件系统树序列化为一个连续的字节流, 压缩由后续管道阶段完成。这种**关注点分离 (Separation of Concerns)** 的设计使两个工具可以独立演进, 任意压缩算法均可插入管道。

```
[文件树] → tar (序列化/打包) → [.tar 字节流] → gzip/xz/zstd (压缩) → [.tar.gz/.tar.xz 字节流]
```

### 1.2 稀疏文件 (Sparse Files) 的存储原理

**深度思考模块**

稀疏文件是 Linux 文件系统 (ext4, XFS, Btrfs) 提供的一种存储优化机制。其核心思想是: **不为值为零的数据块 (Zero Block) 分配物理磁盘空间**, 而是在文件系统的 **inode** 元数据中记录"空洞 (Hole)"的范围。

```
逻辑视图 (ls -lh 看到的大小):
[DATA_BLOCK_1][HOLE: 0x0000...0000 (1GB)][DATA_BLOCK_2]
  ↑ 已分配物理块                           ↑ 已分配物理块
          ↑ 无物理块, 仅 inode 中有范围记录

物理存储 (du -sh 看到的大小):
[DATA_BLOCK_1][DATA_BLOCK_2]   ← 实际只占少量磁盘空间
```

当 `tar` 不加 `--sparse` 参数打包虚拟机磁盘镜像 (如 `qcow2` 裸格式) 时, 会将所有逻辑零块**展开写入归档**, 导致 100GB 的稀疏镜像生成 100GB 的 `.tar` 文件。加上 `--sparse` 后, `tar` 通过 `lseek(SEEK_HOLE)` 系统调用检测空洞范围并跳过, 归档体积与实际占用空间接近。

```bash
# 演示稀疏文件的创建与大小差异
truncate -s 10G sparse_demo.img        # 创建逻辑大小 10GB 的稀疏文件, 物理占用接近 0
ls -lh sparse_demo.img                  # 显示逻辑大小: 10G
du -sh sparse_demo.img                  # 显示物理大小: 可能仅 4K (只有 inode 元数据)

# 不保留稀疏特性归档: 会将 10GB 零块全部写入 .tar
tar -cf no_sparse.tar sparse_demo.img

# 保留稀疏特性归档: tar 通过 SEEK_HOLE 跳过零块, 归档体积极小
tar --sparse -cf sparse.tar sparse_demo.img

# 对比两个归档的物理大小
du -sh no_sparse.tar sparse.tar
```

---

## 2. 流式处理与管道架构

### 2.1 stdin/stdout 数据流模型

Linux 将所有 I/O 抽象为文件描述符 (File Descriptor)。进程默认继承三个文件描述符:

| 文件描述符 (FD) | 符号常量 | 默认设备 | 用途 |
|---|---|---|---|
| 0 | `STDIN_FILENO` | 键盘 | 程序输入源 |
| 1 | `STDOUT_FILENO` | 终端 | 程序输出目标 |
| 2 | `STDERR_FILENO` | 终端 | 错误/诊断输出 |

**管道 (Pipe)** 通过 `pipe(2)` 系统调用创建一对匿名文件描述符: 写端 (write end) 与读端 (read end)。Shell 的 `|` 操作符自动完成 `fork` + `dup2` 的 FD 重定向, 将左侧进程的 `stdout` 接到右侧进程的 `stdin`。

### 2.2 "不落地" (In-Memory Pipeline) 压缩演示

"不落地"压缩的本质是**避免中间临时文件写入磁盘**, 数据仅在内核的管道缓冲区 (Pipe Buffer, 默认 64KB) 中流转, 显著节省 I/O 开销。

```bash
# 示例 1: 将 find 结果直接打包压缩, 全程无临时文件
# tar 的 -f - 表示将归档写入 stdout, 再通过管道交给 gzip
find /etc -type f -name "*.conf" | tar -cf - -T - | gzip -9 > /backup/etc_conf.tar.gz
# -T -: 从 stdin 读取文件列表 (每行一个路径)
# -f -: 将 .tar 数据流写入 stdout 而非磁盘文件

# 示例 2: 跨网络传输目录, 无需在源端生成临时归档文件
# 管道链: tar 打包 → ssh 加密隧道 → tar 解包, 数据流从未落地
tar -cf - /var/www/html | ssh user@remote "tar -xf - -C /var/www/"
# 源端 tar 将 /var/www/html 序列化为字节流写入 stdout
# ssh 建立加密通道并将该字节流转发到远端
# 远端 tar 从 stdin 读取字节流并解包到 /var/www/

# 示例 3: 使用 zstd 多线程压缩, 实时进度显示
tar -cf - /large_dataset | zstd -T0 -9 --progress -o dataset.tar.zst
# -T0: 使用所有可用 CPU 核心
# --progress: 在 stderr 显示实时压缩进度

# 示例 4: 将命令输出直接压缩, 典型用于数据库热备份
mysqldump --single-transaction mydb | gzip -c > /backup/mydb_$(date +%F).sql.gz
# --single-transaction: 对 InnoDB 使用一致性快照, 无需锁表
# gzip -c: 将压缩结果写到 stdout (--stdout), 由重定向写入文件

# 示例 5: 从管道解压并提取特定文件 (完全不解压整个归档)
curl -sL https://example.com/archive.tar.gz | tar -xzf - specific_file.txt
```

---

## 3. 归档工具全集

### 3.1 `tar` — 万能归档工具

`tar` 是 Linux 生态中最通用的归档工具, 支持流式 I/O, 是大多数 `.tar.*` 工作流的核心。

**语法:**
```
tar [操作模式] [可选参数] <归档文件> [文件/目录列表]
```

#### 3.1.1 核心操作模式参数

```bash
# -c (--create): 创建新归档
tar -cf archive.tar /path/to/dir
# -c: 进入"创建"模式, 将文件序列化为 .tar 格式字节流
# -f: 指定归档文件名 (必须紧跟文件名, 或写成 -f archive.tar)

# -x (--extract): 解包归档
tar -xf archive.tar
# -x: 进入"解包"模式, 读取 .tar 字节流并还原文件树

# -t (--list): 列出归档内容, 不解包
tar -tf archive.tar
# 适用于在解包前检查归档结构, 避免"tarball bomb"覆盖根目录

# -u (--update): 将比归档中更新的文件追加进归档 (不删除旧版本)
tar -uf archive.tar updated_file.txt
# 注意: -u 不能用于压缩归档 (.tar.gz), 因为压缩格式不支持随机写

# -r (--append): 向已有归档追加文件 (同样不能用于压缩格式)
tar -rf archive.tar new_file.txt
```

#### 3.1.2 通用修饰参数

```bash
# -v (--verbose): 打印正在处理的文件名到 stderr
tar -cvf archive.tar /etc
# 可通过 2>/dev/null 静默, 或用 2>&1 | grep ERROR 过滤

# -f <文件> (--file=<文件>): 指定归档文件名或设备
tar -cf /dev/nst0 /data           # 写入磁带设备
tar -cf - /data | ssh host "cat > remote.tar"  # -f - 表示 stdout

# -C <目录> (--directory=<目录>): 在执行操作前切换工作目录
tar -xf archive.tar -C /tmp/extract_here
# 等价于 cd /tmp/extract_here && tar -xf /path/to/archive.tar
# 避免解包时产生相对路径问题

# -p (--preserve-permissions): 解包时还原原始文件权限 (包括 setuid/setgid)
tar -xpf archive.tar
# 普通用户会受 umask 影响; root 用户默认保留权限, -p 在 root 下为默认行为

# --numeric-owner: 使用数字 UID/GID 而非用户名, 避免跨系统用户名不匹配
tar -cf --numeric-owner archive.tar /home/user
# 在容器镜像制作或跨主机迁移时尤为重要

# -h (--dereference): 将符号链接 (Symlink) 视为其指向的真实文件归档
tar -chf archive.tar /path/with/symlinks
# 默认行为是归档符号链接本身 (仅存链接路径); -h 则追随链接归档目标文件

# --strip-components=<N>: 解包时去除路径前 N 个目录层级
tar -xf archive.tar --strip-components=2
# 若归档内路径为 ./a/b/c/file.txt, 去除 2 层后解包到 ./c/file.txt
```

#### 3.1.3 压缩集成参数

```bash
# -z (--gzip): 通过 gzip 过滤数据流, 生成/读取 .tar.gz 或 .tgz
tar -czf archive.tar.gz /data        # 创建 gzip 压缩归档
tar -xzf archive.tar.gz              # 解包 gzip 压缩归档

# -j (--bzip2): 通过 bzip2 过滤数据流, 生成/读取 .tar.bz2
tar -cjf archive.tar.bz2 /data       # 压缩率高于 gzip, 速度较慢

# -J (--xz): 通过 xz 过滤数据流, 生成/读取 .tar.xz
tar -cJf archive.tar.xz /data        # 压缩率最高 (常见格式中), 速度最慢

# --zstd: 通过 zstd 过滤数据流, 生成/读取 .tar.zst (需 tar >= 1.31)
tar --zstd -cf archive.tar.zst /data  # 现代推荐: 高压缩率 + 多线程支持

# -a (--auto-compress): 根据归档文件后缀自动选择压缩算法
tar -caf archive.tar.xz /data        # 自动识别 .xz 后缀并使用 xz 压缩
tar -caf archive.tar.zst /data       # 自动识别 .zst 后缀并使用 zstd 压缩

# -I <程序> (--use-compress-program=<程序>): 使用自定义程序作为压缩过滤器
tar -I "zstd -T0 -19" -cf archive.tar.zst /data
# 允许传递自定义参数给压缩程序, 如启用多线程 (-T0) 或最高压缩级别 (-19)
tar -I "pigz -9 -p 8" -cf archive.tar.gz /data  # 使用 pigz 并行 gzip
```

#### 3.1.4 过滤与选择参数

```bash
# --exclude=<模式>: 排除匹配模式的文件/目录
tar -czf backup.tar.gz /home \
    --exclude="*.log" \           # 排除所有 .log 文件
    --exclude=".cache" \          # 排除 .cache 目录
    --exclude="node_modules"      # 排除 node_modules 目录

# --exclude-from=<文件>: 从文件中读取排除规则列表 (每行一条规则)
cat > /tmp/exclude_list.txt << 'EOF'
*.pyc
__pycache__
.git
*.swp
EOF
tar -czf project.tar.gz /project --exclude-from=/tmp/exclude_list.txt

# --exclude-vcs: 自动排除版本控制系统目录 (.git, .svn, .hg, CVS 等)
tar -czf project.tar.gz /project --exclude-vcs

# -N <日期> (--newer=<日期>): 只归档比指定日期更新的文件 (用于增量备份)
tar -czf incremental.tar.gz /data -N "2026-01-01"
# 归档所有 mtime > 2026-01-01 的文件
tar -czf incremental.tar.gz /data -N yesterday  # 相对日期

# --newer-mtime=<日期>: 只比较 mtime (修改时间), 而非 ctime (元数据变更时间)
tar -czf mtime_backup.tar.gz /data --newer-mtime="2026-01-01 00:00:00"

# -T <文件> (--files-from=<文件>): 从文件中读取要归档的路径列表
find /data -name "*.csv" > /tmp/csv_files.txt
tar -czf csv_archive.tar.gz -T /tmp/csv_files.txt
# -T - 表示从 stdin 读取路径列表, 常与 find 通过管道配合

# --one-file-system: 不跨越文件系统边界 (不进入挂载点)
tar -czf rootfs.tar.gz / --one-file-system --exclude=/proc --exclude=/sys
# 备份根文件系统时防止归档 /proc, /dev 等虚拟文件系统的内容
```

#### 3.1.5 高级参数

```bash
# --sparse (-S): 稀疏文件处理, 检测并跳过 "空洞 (Hole)" 数据块
tar --sparse -cf vm_disk.tar /var/lib/libvirt/images/vm.img
# 通过 lseek(SEEK_HOLE) 探测零块范围, 避免将逻辑大小展开写入归档
# 对于虚拟机磁盘镜像, 可将 100GB 稀疏文件归档为接近实际占用的体积

# --index-file=<文件>: 将 -v 的详细输出写入独立文件而非 stderr
tar -czf backup.tar.gz /data --index-file=/var/log/backup_index.txt

# --totals: 在操作完成后打印统计数据 (总字节数等)
tar -czf archive.tar.gz /data --totals

# --checkpoint=<N>: 每处理 N 个 block (默认 10) 打印一个检查点记录
# --checkpoint-action=<动作>: 定义检查点时执行的动作
tar -czf archive.tar.gz /data \
    --checkpoint=1000 \
    --checkpoint-action=dot    # 每 1000 blocks 打印一个 "."
tar -czf archive.tar.gz /data \
    --checkpoint=100 \
    --checkpoint-action='exec=echo "Progress: %{read}T bytes processed"'

# --no-overwrite-dir: 解包时不覆盖已存在目录的权限
tar -xf archive.tar --no-overwrite-dir

# --keep-old-files: 解包时不覆盖已存在的文件
tar -xf archive.tar --keep-old-files

# --overwrite: 强制覆盖已存在的文件 (默认行为)
tar -xf archive.tar --overwrite

# --same-owner: 解包时尝试还原原始 UID/GID (需 root 权限)
tar -xpf archive.tar --same-owner

# -b <N> (--blocking-factor=<N>): 设置 I/O block 大小为 N×512 字节 (默认 20)
tar -cf /dev/nst0 -b 128 /data   # 磁带操作时加大 block 提升吞吐量

# --listed-incremental=<快照文件>: GNU 增量备份模式 (生成/使用快照文件)
# 首次全量备份
tar -czf full_backup.tar.gz --listed-incremental=/var/backup/snapshot.snar /data
# 后续增量备份 (只归档自上次快照以来变更的文件)
tar -czf incremental_1.tar.gz --listed-incremental=/var/backup/snapshot.snar /data

# --multi-volume (-M): 创建多卷归档 (当目标设备/文件有大小限制时)
tar -cMf archive.tar.part{1,2,3} --tape-length=700M /large_data
```

#### 3.1.6 典型工作流示例

```bash
# 场景 1: 创建完整系统备份 (排除虚拟文件系统)
tar -czpf /backup/system_$(date +%Y%m%d).tar.gz \
    --numeric-owner \               # 用数字 UID/GID 避免跨系统不匹配
    --one-file-system \             # 不跨挂载点
    --exclude=/proc \
    --exclude=/sys \
    --exclude=/dev \
    --exclude=/run \
    --exclude=/tmp \
    --exclude=/backup \             # 排除备份目录本身防止递归
    /

# 场景 2: 通过 SSH 迁移目录树, 保留所有元数据
tar -cpf - /var/www/html | ssh -C user@10.0.0.2 "tar -xpf - -C /var/www/"
# -C (--compress): ssh 的 -C 参数开启 SSH 层的压缩 (lz4/zlib)
# -p: 保留权限; 在两侧 tar 都使用 -p 确保权限被保留

# 场景 3: 验证归档完整性 (不解包, 只读取并校验)
tar -tzf archive.tar.gz > /dev/null && echo "Archive OK" || echo "Archive CORRUPTED"
# -t 模式会读取所有数据块, gzip 会验证 CRC-32 校验和

# 场景 4: 对比归档内容与磁盘文件 (差异检查)
tar -df archive.tar.gz
# -d (--diff/--compare): 逐文件比对归档内容与当前文件系统
# 输出包含: 大小差异, 权限变化, 时间戳差异等
```

---

### 3.2 `cpio` — 流式归档与 initramfs

`cpio` (Copy In/Out) 是另一种 POSIX 标准归档格式, 其**流式设计**使其成为 Linux 内核 **initramfs (Initial RAM Filesystem)** 的标准格式。

**语法:**
```
cpio -o [可选参数] < <文件列表>   # 创建归档 (copy-out 模式)
cpio -i [可选参数] < <归档文件>   # 解包归档 (copy-in 模式)
cpio -p <目标目录> < <文件列表>   # 直接复制 (pass-through 模式)
```

**initramfs 的 cpio 应用场景:** 内核启动时, bootloader 将 initramfs (本质是一个 gzip 压缩的 cpio 归档) 加载到内存并由内核直接解包, 无需任何文件系统驱动即可访问早期用户空间工具。`cpio` 的零依赖特性和简单的 header 格式使其成为理想选择。

```bash
# -o (--create): 创建归档 (copy-out), 从 stdin 读取文件名列表
find /etc -type f | cpio -ov > /backup/etc.cpio
# -o: 进入 copy-out (创建) 模式
# -v: verbose, 打印每个被归档的文件名

# -i (--extract): 解包归档 (copy-in), 从 stdin 读取 cpio 数据流
cpio -idv < /backup/etc.cpio
# -i: 进入 copy-in (解包) 模式
# -d: 自动创建解包所需的目录层级 (--make-directories)

# -p (--pass-through): 直接从 stdin 读取文件名列表并复制到目标目录
find /source -type f | cpio -pd /destination
# 相当于高效的目录树复制, 比 cp -r 能更好地保留元数据

# -H <格式> (--format=<格式>): 指定归档格式
cpio -oHnewc < filelist | gzip -9 > initramfs.cpio.gz
# newc: Linux 内核使用的现代 cpio 格式 (SVR4, 无校验和)
# odc: POSIX.1 标准格式
# crc: 带 CRC32 校验和的 newc 格式

# 解包并检查 initramfs 内容 (不实际提取文件)
zcat /boot/initramfs-$(uname -r).img | cpio -t
# -t: list 模式, 只打印文件名不解包

# -A (--append): 向现有归档追加文件
find /new_files -type f | cpio -oA -F /backup/etc.cpio

# --no-absolute-filenames: 解包时将绝对路径转换为相对路径 (安全选项)
cpio -id --no-absolute-filenames < archive.cpio

# 演示: 创建最小化 initramfs (busybox 静态二进制)
mkdir -p /tmp/initramfs/{bin,dev,proc,sys,etc}
cp /usr/bin/busybox /tmp/initramfs/bin/
ln -s busybox /tmp/initramfs/bin/sh

find /tmp/initramfs | cpio -oHnewc | gzip -9 > /boot/custom_initramfs.img
# 此 .img 文件可由 GRUB/systemd-boot 作为 initramfs 加载
```

---

### 3.3 `pax` — POSIX 标准归档工具

`pax` (Portable Archive eXchange) 是 POSIX.1-2001 定义的标准归档工具, 设计目标是统一 `tar` 与 `cpio` 的功能集, 并改进了对长路径名和特殊字符的处理。

```bash
# 基本创建归档 (默认 ustar 格式)
pax -wf archive.pax /data

# -x <格式>: 指定归档格式
pax -x cpio -wf archive.cpio /data    # 使用 cpio 格式
pax -x ustar -wf archive.tar /data   # 使用 ustar (POSIX tar) 格式
pax -x pax -wf archive.pax /data     # 使用扩展 pax 格式 (支持任意长路径)

# 解包归档
pax -rf archive.pax

# -v: verbose
pax -rvf archive.pax

# -s <替换表达式>: 在归档/解包时对文件名进行正则替换
pax -rf archive.pax -s '/^old_prefix/new_prefix/'  # 解包时替换路径前缀
pax -wf archive.pax /data -s '/.log$//'            # 归档时移除 .log 后缀

# -l: 硬链接处理, 在 pass-through 模式下创建硬链接而非复制文件
pax -rwl /source /destination

# -p <权限标志>: 控制权限保留行为
pax -rf archive.pax -p a   # 保留所有属性 (a: all)
pax -rf archive.pax -p e   # 保留所有属性 + ACL (e: everything)
pax -rf archive.pax -p p   # 只保留权限位 (p: permissions)
```

---

### 3.4 `ar` — 静态库归档

`ar` 是链接器使用的静态库 (`.a` 文件) 的底层归档格式工具, 不做压缩, 专为编译工具链设计。

```bash
# 语法: ar [操作] [修饰] <归档文件> [成员文件...]

# r (replace/insert): 创建归档或替换其中的成员
ar rcs libmylib.a obj1.o obj2.o obj3.o
# r: 若成员已存在则替换, 不存在则插入
# c: 静默创建归档 (不打印"creating archive"警告)
# s: 写入符号索引 (Symbol Index, 等价于运行 ranlib), 使链接器可快速查找符号

# t (table): 列出归档成员
ar t libmylib.a
# 输出: obj1.o  obj2.o  obj3.o

# x (extract): 解压成员文件
ar x libmylib.a obj1.o          # 只提取 obj1.o
ar x libmylib.a                  # 提取所有成员

# d (delete): 删除归档成员
ar d libmylib.a obj2.o

# v (verbose): 详细输出
ar tv libmylib.a                 # 列出成员及详细信息 (权限, UID, 时间戳, 大小)

# 查看符号索引 (调试链接问题)
nm libmylib.a                    # 列出所有成员中定义的符号
ranlib libmylib.a                # 重建符号索引 (等价于 ar s)

# .deb 包本质上是 ar 归档 (包含 control.tar.xz 和 data.tar.xz)
ar t /var/cache/apt/archives/bash_*.deb
# 输出: debian-binary  control.tar.xz  data.tar.xz
```

---

### 3.5 `shar` — Shell 归档

`shar` 将文件编码为可自执行的 Shell 脚本, 历史上用于 Usenet 文章传输。

```bash
# 创建 shar 归档 (纯 Shell 脚本, 无需解包工具)
shar file1.txt file2.txt > archive.shar

# 执行 shar 脚本以解包 (本质上是运行一个 Shell 脚本)
sh archive.shar

# -b: 使用 base64 编码处理二进制文件
shar -b binary_file.bin text_file.txt > mixed.shar
```

**安全注意:** `shar` 文件是可执行 Shell 脚本, 执行前务必用文本编辑器检查内容, 防止恶意代码注入。现代环境中 `tar` 或 `zip` 是更安全的替代方案。

---

## 4. 压缩算法与工具全集

### 4.1 `gzip` / `gunzip` — 经典 DEFLATE 压缩

`gzip` 基于 **LZ77 + Huffman Coding** 算法 (统称 DEFLATE), 是 HTTP `Content-Encoding: gzip` 的底层实现, 也是 Linux 中历史最悠久的标准压缩工具。

```bash
# 语法: gzip [可选参数] [文件...]

# 基本压缩 (原地压缩, 删除原文件, 生成 .gz 文件)
gzip file.txt                    # 生成 file.txt.gz, 删除 file.txt

# -k (--keep): 保留原始文件
gzip -k file.txt                 # 生成 file.txt.gz, 保留 file.txt

# -1 ~ -9 (压缩级别): -1 最快/压缩率最低, -9 最慢/压缩率最高 (默认 -6)
gzip -1 file.txt                 # 快速压缩, 适合日志轮转
gzip -9 file.txt                 # 最大压缩率, 适合长期归档

# --fast (等价 -1), --best (等价 -9)
gzip --best large_data.bin

# -c (--stdout): 将压缩结果输出到 stdout, 保留原文件
gzip -c file.txt > file.txt.gz   # 等价于 gzip -k file.txt

# -d (--decompress): 解压 (等价于 gunzip)
gzip -d file.txt.gz              # 解压, 删除 .gz 文件, 还原 file.txt

# -t (--test): 验证 .gz 文件完整性 (校验 CRC-32)
gzip -t archive.tar.gz && echo "CRC OK"
# gzip 在文件尾部存储 CRC-32 校验和与原始文件大小, -t 读取并验证

# -l (--list): 列出压缩文件的统计信息
gzip -l archive.tar.gz
# 输出: 压缩大小, 原始大小, 压缩率, 文件名

# -v (--verbose): 显示压缩率
gzip -v file.txt

# -r (--recursive): 递归压缩目录内所有文件 (每个文件单独压缩)
gzip -r /var/log/old_logs/
# 注意: -r 不等于 tar -z; 每个文件被单独压缩为 .gz, 不合并为单一归档

# -f (--force): 强制压缩 (即使目标文件已存在, 或文件有多个硬链接)
gzip -f file.txt

# -S <后缀> (--suffix=<后缀>): 使用自定义后缀替代 .gz
gzip -S .gzip file.txt           # 生成 file.txt.gzip

# -n (--no-name): 不在压缩文件中存储原始文件名和时间戳 (减小 header)
gzip -n file.txt

# -N (--name): 还原时使用压缩文件内存储的原始文件名 (与 -n 相反)
gunzip -N file.txt.gz
```

---

### 4.2 `bzip2` / `bunzip2` — Burrows-Wheeler 变换

`bzip2` 基于 **BWT (Burrows-Wheeler Transform) + MTF (Move-To-Front) + Huffman Coding**, 压缩率通常高于 `gzip` 约 10~15%, 但 CPU 开销更大, 且不支持随机访问。

```bash
# 基本压缩 (原地压缩, 生成 .bz2)
bzip2 file.txt

# -k (--keep): 保留原文件
bzip2 -k file.txt

# -1 ~ -9: 压缩级别 (控制 Block Size: 100k ~ 900k, 默认 -9 即 900k)
bzip2 -1 file.txt               # Block Size = 100KB, 速度较快
bzip2 -9 file.txt               # Block Size = 900KB, 压缩率最高 (默认)
# bzip2 的级别主要影响内存用量, 对压缩率影响有限

# -d (--decompress): 解压
bzip2 -d file.txt.bz2

# -t (--test): 验证完整性
bzip2 -t archive.tar.bz2

# -v (--verbose): 显示每个文件的压缩率
bzip2 -v file.txt

# -c (--stdout): 输出到 stdout
bzip2 -c file.txt > file.txt.bz2

# -z (--compress): 强制进入压缩模式 (当以 bunzip2 名字调用时使用)
bunzip2 -z file.txt              # 等价于 bzip2 file.txt

# 多文件并行压缩 (使用 pbzip2, 详见 §9.3)
pbzip2 -p8 -9 large_file.bin    # -p8: 使用 8 个线程
```

---

### 4.3 `xz` / `unxz` — LZMA2 高压缩率工具

`xz` 基于 **LZMA2 (Lempel-Ziv-Markov chain Algorithm 2)** 算法, 以接近 gzip 6~7 倍的压缩率著称, 广泛用于 Linux 内核源码发布和软件包分发 (如 `.tar.xz`)。

```bash
# 基本压缩
xz file.txt                      # 生成 file.txt.xz

# -k (--keep): 保留原文件
xz -k file.txt

# -0 ~ -9 及 --extreme: 压缩级别
xz -0 file.txt                   # 最快, 内存使用最少 (约 3MB)
xz -6 file.txt                   # 默认级别
xz -9 file.txt                   # 高压缩, 内存约 674MB
xz -9e file.txt                  # -e (--extreme): 极限模式, 在同级别下进一步调优
# xz 的内存需求随级别指数上升, 压缩 -9 需要约 674MB RAM

# -T <N> (--threads=<N>): 多线程压缩 (xz >= 5.2.0)
xz -T4 -6 large_file.tar        # 使用 4 个线程
xz -T0 -6 large_file.tar        # -T0: 自动使用所有 CPU 核心
# 注意: 多线程模式会略微降低压缩率 (输入被分块)

# -d (--decompress): 解压
xz -d file.txt.xz

# -t (--test): 验证完整性 (SHA-256 校验)
xz -t archive.tar.xz

# -l (--list): 查看 .xz 文件的元数据 (大小, 校验类型, 内存需求)
xz -l archive.tar.xz
# 输出包含: 压缩大小, 原始大小, Block 数量, 使用的内存量

# -v (--verbose): 显示压缩过程与压缩率
xz -v -6 large_file.tar

# --check=<类型>: 指定完整性校验类型
xz --check=sha256 -cf archive.tar.xz   # 使用 SHA-256 (默认 CRC-64)
xz --check=none   -cf archive.tar.xz   # 不添加校验 (极少数嵌入式场景)

# -c (--stdout): 输出到 stdout
xz -c file.txt > file.txt.xz

# --robot: 以机器可读格式输出 (-l 的结构化输出)
xz --robot -l archive.tar.xz
```

---

### 4.4 `zstd` — 现代高性能压缩 (推荐)

`zstd` (Zstandard) 由 Facebook 开发, 通过 **ANS (Asymmetric Numeral Systems) + LZ77** 实现了在**压缩率接近 xz 的同时, 解压速度接近 lz4** 的设计目标。Linux 内核 5.16+ 已内置 zstd 模块。

```bash
# 基本压缩
zstd file.txt                    # 生成 file.txt.zst

# -k (--keep): 保留原文件 (不加 -k 则删除原文件)
zstd -k file.txt

# -1 ~ -19 及 --ultra: 压缩级别 (默认 -3)
zstd -1 file.txt                 # 极速压缩, 接近 lz4 速度
zstd -3 file.txt                 # 默认: 良好的速度/压缩率平衡
zstd -19 file.txt                # 最高标准压缩
zstd --ultra -22 file.txt        # Ultra 模式: 超出 -19 的极限压缩 (需大内存)

# -T <N> (--threads=<N>): 多线程压缩
zstd -T4 -9 large_file.tar      # 使用 4 线程
zstd -T0 -9 large_file.tar      # 使用所有核心
# zstd 多线程时将输入分帧 (Frame), 解压时可并行; 与 xz 不同, 压缩率损失极小

# --adapt: 自适应压缩级别 (根据 I/O 速度动态调整, 避免 CPU/IO 瓶颈)
tar -cf - /data | zstd --adapt -T0 -o backup.tar.zst
# 当磁盘写入成为瓶颈时自动降低压缩级别以匹配写入速度
# 当 CPU 成为瓶颈时自动降低级别以匹配读取速度

# -d (--decompress): 解压
zstd -d file.txt.zst

# -t (--test): 验证完整性
zstd -t archive.tar.zst

# --progress: 显示实时进度条
zstd -T0 -9 --progress large_file.tar -o large_file.tar.zst

# -c (--stdout): 输出到 stdout
zstd -c file.txt > file.txt.zst

# --long[=<窗口大小>]: 启用长距离匹配模式 (提升重复数据的压缩率)
zstd --long=31 -T0 -3 backup.tar -o backup.tar.zst
# --long=31: 窗口大小 2^31 = 2GB; 适合有大量重复数据的文件 (虚拟机镜像, 数据库)

# -f (--force): 强制覆盖已存在的目标文件
zstd -f file.txt

# --rm: 压缩成功后删除原文件 (默认保留)
zstd --rm large_file.tar

# -r (--recursive): 递归压缩目录内所有文件
zstd -r /var/log/old_logs/

# -v (--verbose): 详细输出 (压缩率, 速度等)
zstd -v -9 file.txt

# 字典训练与使用 (对大量小文件极为有效)
# 用样本数据训练字典
zstd --train /path/to/samples/*.json -o json_dict.zst
# 使用字典压缩 (对相似结构的 JSON 文件压缩率可提升 3-10x)
zstd -D json_dict.zst small_config.json -o small_config.json.zst
# 解压时也需指定相同字典
zstd -D json_dict.zst -d small_config.json.zst
```

---

### 4.5 `lz4` — 极速压缩

`lz4` 基于 **LZ4 算法**, 设计目标是极限解压速度 (可达内存带宽上限), 而非最高压缩率。适用于实时压缩、数据库 WAL 日志、容器层快照等 I/O 密集型场景。

```bash
# 基本压缩
lz4 file.txt                     # 生成 file.txt.lz4

# -k (--keep): 保留原文件 (默认删除)
lz4 -k file.txt

# 压缩级别 (lz4 的级别范围特殊)
lz4 -1 file.txt                  # 最快 (默认)
lz4 -9 file.txt                  # 较慢但压缩率更高 (仍快于 gzip -1)
lz4 --best file.txt              # 使用 HC (High Compression) 模式: 压缩率接近 gzip

# -d (--decompress): 解压
lz4 -d file.txt.lz4

# -t (--test): 验证完整性
lz4 -t file.txt.lz4

# -c (--stdout): 输出到 stdout
lz4 -c file.txt > file.txt.lz4

# -B<N>: 设置块大小 (N: 4=64KB, 5=256KB, 6=1MB, 7=4MB, 默认 7)
lz4 -B4 file.txt                 # 小块: 低延迟, 适合流式处理
lz4 -B7 file.txt                 # 大块: 高压缩率 (默认)

# --content-size: 在帧头中存储原始内容大小 (解压时可预分配内存)
lz4 --content-size large_file.bin -o large_file.bin.lz4

# -z (--compress): 强制压缩模式 (当命令名为 unlz4 时使用)
unlz4 -z file.bin                # 用 unlz4 进行压缩 (罕见用法)

# 实时日志压缩 (接近无损吞吐)
tail -f /var/log/syslog | lz4 -c > /tmp/syslog_live.lz4
```

---

### 4.6 `zip` / `unzip` — 跨平台通用格式

`zip` 格式内置了压缩 (DEFLATE) + 打包功能, 且支持**随机访问** (Central Directory 目录结构), 是 Windows/macOS/Linux 跨平台归档的标准格式。

```bash
# 基本用法
zip archive.zip file1.txt file2.txt    # 压缩多个文件
zip -r archive.zip /path/to/dir/       # -r (--recurse-paths): 递归压缩目录

# -<N>: 压缩级别 (0~9, 默认 6)
zip -9 -r best_compression.zip /data  # 最高压缩率
zip -0 -r no_compression.zip /data    # 只打包不压缩 (store 模式)

# -e (--encrypt): AES 加密 (zip 2.0 格式, 注意: 传统 zip 加密已被破解)
zip -e -r encrypted.zip /sensitive_data
# 更安全的替代: 使用 zip -9 后再用 gpg 加密, 或改用 7z -p 的 AES-256

# -P <密码>: 直接在命令行指定密码 (密码会出现在进程列表和 Shell 历史中, 不推荐)
zip -P "secret" -r archive.zip /data

# -u (--update): 更新归档 (仅添加比归档中版本更新的文件)
zip -u archive.zip updated_file.txt

# -d: 从归档中删除指定文件
zip -d archive.zip old_file.txt

# -m (--move): 压缩后删除原文件 (move to archive)
zip -rm archive.zip temp_files/

# -v (--verbose): 详细输出
zip -rv archive.zip /data

# -q (--quiet): 静默模式
zip -qr archive.zip /data

# -j (--junk-paths): 不保留目录路径, 所有文件存储在归档根目录
zip -j flat_archive.zip /deep/nested/path/file.txt
# 归档内只有 file.txt, 不包含 deep/nested/path/ 层级

# -x <模式>: 排除匹配的文件
zip -r archive.zip /project -x "*.git*" -x "*.pyc" -x "node_modules/*"

# -@ (stdin 文件列表): 从 stdin 读取文件列表
find /data -name "*.csv" | zip archive.zip -@

# -T (--test): 验证 zip 文件完整性
zip -T archive.zip

# -sf (--show-files): 列出将被压缩的文件 (dry run)
zip -rsf archive.zip /data

# unzip: 解压 zip 文件
unzip archive.zip                      # 解压到当前目录
unzip archive.zip -d /target/dir       # 解压到指定目录
unzip -l archive.zip                   # 列出归档内容 (不解压)
unzip -t archive.zip                   # 测试完整性
unzip -p archive.zip file.txt          # 提取指定文件到 stdout
unzip -n archive.zip                   # 不覆盖已存在的文件 (--never-overwrite)
unzip -o archive.zip                   # 强制覆盖 (--overwrite)
unzip -v archive.zip                   # 详细模式 (显示压缩方法, CRC 等)

# 处理 Windows 编码兼容性 (-O 参数, 解决中文乱码)
# 由 Windows 创建的 zip 文件文件名使用 GBK/CP936 编码
unzip -O GBK -d /output windows_archive.zip
# -O <编码>: 指定归档内文件名的字符编码 (需 unzip-iconv 版本支持)
# 常用编码: GBK (简体中文), BIG5 (繁体中文), CP932 (日语 Shift-JIS)

# 处理密码保护的 zip
unzip -P "password" encrypted.zip

# 仅解压特定文件或目录
unzip archive.zip "src/*" -d /extracted   # 仅解压 src/ 目录下的内容
```

---

### 4.7 透明访问工具: `zcat`, `zless`, `bzcat`, `xzcat`, `zstdcat`

这些工具实现了对压缩文件的**透明读取**: 将解压输出管道到查看工具, 无需创建临时解压文件。

```bash
# zcat: 输出 .gz 文件的解压内容到 stdout (等价于 gzip -dc)
zcat access.log.gz | grep "ERROR"        # 直接搜索压缩日志
zcat *.gz | wc -l                         # 统计所有压缩日志的总行数
zcat file.gz > file                       # 解压到文件 (等价于 gunzip -c)

# zless: 用 less 分页浏览 .gz 文件 (等价于 zcat file.gz | less)
zless /var/log/dpkg.log.gz
# 支持搜索 (/) 和翻页, 完全透明

# zgrep: 在 .gz 文件中搜索模式 (等价于 zcat file.gz | grep)
zgrep -n "CRITICAL" /var/log/syslog.*.gz
# -n: 显示行号
zgrep -r "ERROR" /var/log/                # 递归搜索所有 .gz 文件

# zdiff: 对比两个 .gz 文件的内容差异
zdiff file1.txt.gz file2.txt.gz

# bzcat: 输出 .bz2 文件的解压内容 (等价于 bzip2 -dc)
bzcat archive.tar.bz2 | tar -tf -        # 列出 .tar.bz2 内容无需完全解压

# bzgrep: 在 .bz2 文件中搜索
bzgrep "pattern" file.log.bz2

# bzless: 用 less 浏览 .bz2 文件
bzless /var/log/old_syslog.bz2

# xzcat: 输出 .xz 文件的解压内容 (等价于 xz -dc)
xzcat linux-6.x.tar.xz | tar -tf -       # 列出 Linux 内核源码包目录结构

# xzgrep, xzless: 类似功能, 作用于 .xz 文件
xzgrep "TODO" codebase.tar.xz

# zstdcat: 输出 .zst 文件的解压内容 (等价于 zstd -dc)
zstdcat backup.tar.zst | tar -tf -

# 底层优势: 为何"透明访问"比先解压再读取更优?
# 1. 零磁盘 I/O: 解压数据只在内核管道缓冲区中短暂存在, 不写磁盘
# 2. 内存占用恒定: grep 消费数据的速度与解压速度匹配, 缓冲区不会膨胀
# 3. 速度: 省去写入 + 读取 + 删除临时文件的 3 次磁盘操作
```

---

## 5. 数据同步与块克隆

### 5.1 `rsync` — 智能增量同步

`rsync` 的核心是 **Rolling Checksum (滚动校验) 算法**, 由 Andrew Tridgell 在其博士论文中提出。

**深度思考: rsync 滚动校验算法原理**

rsync 的增量传输分为两阶段:

1. **接收端 (目标端)**: 将目标文件切分为固定大小的块 (chunk), 对每块计算两种校验和:
   - **弱校验和 (Weak Checksum)**: Adler-32 变体, 支持 O(1) 滚动更新: $S(i,k) = S(i+1,k+1) - b_i + b_{k+1}$
   - **强校验和 (Strong Checksum)**: MD4/MD5, 用于消除弱校验和的碰撞

2. **发送端 (源端)**: 用滚动窗口在源文件上滑动, 对每个字节位置计算弱校验和并在哈希表中查找匹配。匹配后再验证强校验和。未匹配的字节作为"文字数据"传输, 已匹配的块只传输引用偏移量。

这使得 rsync 只传输**两端文件的差异部分**, 极大减少网络传输量。

```bash
# 语法: rsync [可选参数] <源> <目标>

# -a (--archive): 归档模式 (等价于 -rlptgoD)
# -r: 递归; -l: 保留符号链接; -p: 保留权限
# -t: 保留时间戳; -g: 保留 GID; -o: 保留 UID; -D: 保留设备文件和特殊文件
rsync -a /source/ /destination/
# 注意: 源路径末尾的 "/" 含义不同:
# /source/  → 同步 source 目录的【内容】到 destination
# /source   → 将 source 目录【本身】同步到 destination (在 destination 下创建 source/)

# -v (--verbose): 打印传输的文件列表
rsync -av /source/ /dest/

# -z (--compress): 传输时启用压缩 (减少网络带宽, 但增加 CPU 开销)
rsync -avz /source/ user@remote:/dest/
# 注意: 对已经压缩的文件 (.gz, .zip) 使用 -z 会浪费 CPU

# --compress-choice=<算法>: 指定压缩算法 (rsync >= 3.1.0)
rsync -av --compress-choice=zstd /source/ user@remote:/dest/  # 使用 zstd

# --delete: 删除目标端有而源端没有的文件 (实现严格的镜像同步)
rsync -av --delete /source/ /backup/
# 危险操作: 若源端误删文件, --delete 会同步删除目标端的备份
# 配合 --backup 使用可降低风险

# --backup (-b): 在覆盖/删除目标文件前先备份
rsync -av --delete --backup --backup-dir=/backup/$(date +%F) /source/ /dest/
# 被覆盖或删除的文件移入 /backup/2026-05-11/ 等日期目录

# --exclude=<模式>: 排除文件/目录
rsync -av --exclude="*.log" --exclude=".cache/" /source/ /dest/

# --exclude-from=<文件>: 从文件读取排除规则
rsync -av --exclude-from=/etc/rsync_exclude.txt /source/ /dest/

# --include / --exclude 组合使用 (顺序敏感! 先匹配的规则优先)
rsync -av \
    --include="*.php" \          # 包含 .php 文件
    --exclude="*" \              # 排除其他所有文件
    /source/ /dest/              # 只同步 .php 文件

# --link-dest=<目录>: 硬链接增量备份 (Time Machine 风格)
# 核心思想: 未变更的文件在新备份目录中以硬链接形式指向上次备份, 节省磁盘空间
PREV_BACKUP=/backup/2026-05-10
THIS_BACKUP=/backup/$(date +%F)
rsync -a --delete \
    --link-dest="$PREV_BACKUP" \  # 将未变更的文件硬链接到上次备份
    /source/ "$THIS_BACKUP/"      # 只有变更的文件占用新的磁盘空间
# 结果: 每天的备份目录看起来是完整备份, 实际磁盘只增加变更部分

# -e <命令> (--rsh=<命令>): 指定远程 Shell
rsync -av -e ssh /source/ user@remote:/dest/
rsync -av -e "ssh -p 2222 -i ~/.ssh/backup_key" /source/ user@remote:/dest/
# -p: SSH 端口; -i: 私钥文件
rsync -av -e "ssh -o StrictHostKeyChecking=no" /source/ user@remote:/dest/

# --progress: 显示每个文件的传输进度
rsync -av --progress /source/ /dest/

# --info=progress2: 显示整体传输进度 (推荐替代 --progress)
rsync -a --info=progress2 /source/ /dest/
# 输出: 已传输 / 总大小, 速度, 预计时间

# -n (--dry-run): 模拟运行, 显示将要执行的操作但不实际传输
rsync -avn --delete /source/ /dest/    # 先预览, 确认无误后去掉 -n 执行

# --checksum (-c): 用文件内容校验和 (MD5) 而非时间戳+大小判断是否变更
rsync -ac /source/ /dest/
# 比默认模式慢 (需读取所有文件), 但适用于时间戳不可靠的场景 (如 FAT32)

# --partial (--partial-dir): 保留中断的部分传输文件
rsync -av --partial-dir=/tmp/rsync_partial /source/ user@remote:/dest/
# 下次运行时从断点续传

# --bwlimit=<KB/s>: 限速, 避免占满带宽
rsync -av --bwlimit=1024 /source/ user@remote:/dest/  # 限速 1MB/s

# --timeout=<秒>: I/O 超时时间
rsync -av --timeout=60 /source/ user@remote:/dest/

# --stats: 输出详细的传输统计信息
rsync -a --stats /source/ /dest/

# --log-file=<文件>: 将操作日志写入文件
rsync -av --log-file=/var/log/rsync_backup.log /source/ /dest/

# 守护进程模式: rsync --daemon (可配置 /etc/rsyncd.conf 实现模块化服务)
rsync rsync://rsync.example.com/module /local_path   # 从 rsync 守护进程同步
```

---

### 5.2 `dd` — 块级物理复制

`dd` (Data Duplicator) 在块级别操作 I/O, 不理解文件系统结构, 直接读写底层字节流。适用于磁盘克隆、MBR/EFI 备份、设备擦除等场景。

**安全注意:** `dd` 的 `if`/`of` 参数一旦写错, 可能永久覆盖关键数据。执行前务必用 `lsblk` 确认设备名称, 并在 `of=` 执行前加 `-n` (--dry-run, GNU coreutils 8.24+) 或先 `echo` 检查命令。

```bash
# 语法: dd [if=<输入>] [of=<输出>] [bs=<块大小>] [count=<块数>] [选项...]

# if=<文件/设备>: 输入文件 (Input File), 默认 stdin
# of=<文件/设备>: 输出文件 (Output File), 默认 stdout

# bs=<大小>: 块大小 (Block Size), 同时设置 ibs 和 obs
# 可用单位: c=1, w=2, b=512, kB=1000, K=1024, MB=1000^2, M=1024^2, GB/G 等

# count=<N>: 只复制 N 个输入块 (ibs 大小)

# ============================================================
# 场景 1: MBR (Master Boot Record) 备份与恢复
# ============================================================
# 备份前 512 字节 (MBR: 446 字节 bootloader + 64 字节分区表 + 2 字节签名)
dd if=/dev/sda of=/backup/mbr.bin bs=512 count=1
# if=/dev/sda: 从磁盘设备读取原始字节
# count=1: 只读 1 个 512 字节块, 即整个 MBR

# 只备份 bootloader (前 446 字节, 不含分区表)
dd if=/dev/sda of=/backup/bootloader.bin bs=446 count=1

# 恢复 MBR
dd if=/backup/mbr.bin of=/dev/sda bs=512 count=1
# 危险操作: 确保 if= 和 of= 正确! 写错目标设备会覆盖数据

# ============================================================
# 场景 2: 整盘克隆 / 磁盘镜像
# ============================================================
# 创建整盘镜像
dd if=/dev/sda of=/backup/disk_image.img bs=4M status=progress
# bs=4M: 以 4MB 为块大小提升 I/O 效率 (默认 512B 效率极低)
# status=progress: 实时显示已复制字节数, 传输速度, 预计时间 (GNU coreutils 8.24+)

# 克隆并同时压缩 (不落地)
dd if=/dev/sda bs=4M status=progress | gzip -c > /backup/disk_image.img.gz
# 或用 zstd 多线程压缩
dd if=/dev/sda bs=4M status=progress | zstd -T0 -9 > /backup/disk_image.img.zst

# 网络实时克隆 (源机执行, 目标机通过 nc 接收)
# 目标机先运行: nc -l 9999 | dd of=/dev/sdb bs=4M
dd if=/dev/sda bs=4M | nc 10.0.0.2 9999
# 注意: nc 明文传输; 生产环境用 ssh 替代: dd if=/dev/sda | ssh user@10.0.0.2 "dd of=/dev/sdb"

# ============================================================
# 场景 3: conv 参数控制转换行为
# ============================================================
# conv=notrunc: 不截断输出文件 (只覆盖写入的字节, 保留后续内容)
dd if=new_mbr.bin of=/dev/sda bs=512 count=1 conv=notrunc
# 无 conv=notrunc 时, dd 会先将 of= 文件截断为 0 再写入
# 对整块设备操作时 conv=notrunc 是安全惯例

# conv=sync: 将不足 ibs 的最后一块用 NULL 字节补齐
dd if=/dev/sda of=image.bin bs=512 count=100 conv=sync

# conv=fsync: 完成后对 of= 调用 fsync(), 确保数据刷入物理介质
dd if=/dev/zero of=/dev/sdb bs=4M conv=fsync
# 适用于写入 USB 等可移动介质, 确保拔出前数据已落盘

# conv=fdatasync: 类似 fsync, 但不更新文件元数据时间戳
dd if=firmware.bin of=/dev/mmcblk0 bs=4M conv=fdatasync status=progress

# conv=noerror: 遇到读取错误时继续 (跳过坏块), 用于从损坏磁盘抢救数据
dd if=/dev/sda of=/rescue/damaged_disk.img bs=512 conv=noerror,sync
# conv=sync 与 conv=noerror 配合: 坏块用 0 填充, 保持镜像偏移量正确

# conv=ucase / conv=lcase: 字节流大小写转换 (罕见)
dd if=file.txt of=upper.txt conv=ucase

# ============================================================
# 场景 4: 安全擦除 / 零填充
# ============================================================
# 用零字节填充设备 (覆盖旧数据)
dd if=/dev/zero of=/dev/sdb bs=4M status=progress

# 用随机数填充 (比零填充更安全, 防止部分数据恢复技术)
dd if=/dev/urandom of=/dev/sdb bs=4M status=progress
# 注意: /dev/urandom 读取速度受 CPU 熵池限制, 比 /dev/zero 慢很多
# 更快的随机擦除: openssl rand -out /dev/sdb -writerand /dev/null $(blockdev --getsize64 /dev/sdb)

# ============================================================
# 场景 5: 测试磁盘/内存读写速度
# ============================================================
# 测试磁盘顺序写速度 (不使用缓存)
dd if=/dev/zero of=/tmp/speedtest bs=1G count=1 oflag=dsync
# oflag=dsync: 每次写后调用 fdatasync, 绕过 Page Cache 测实际落盘速度

# 测试磁盘顺序读速度
dd if=/dev/sda of=/dev/null bs=4M status=progress
# 读取到 /dev/null 避免写入成为瓶颈

# 高级选项
# iflag=direct: 使用 O_DIRECT 绕过 Page Cache 读取 (DMA 直接传输)
# oflag=direct: 使用 O_DIRECT 绕过 Page Cache 写入
dd if=/dev/sda of=image.bin bs=4M iflag=direct oflag=direct status=progress

# skip=<N>: 跳过输入的前 N 个 ibs 大小的块 (从指定偏移开始读)
dd if=/dev/sda of=partition.bin bs=512 skip=2048 count=2048000
# 从 LBA 2048 (1MB 偏移, GPT 磁盘的第一分区起始位置) 读取约 1GB

# seek=<N>: 在输出文件中跳过 N 个 obs 大小的块 (从指定偏移开始写)
dd if=patch.bin of=firmware.bin bs=512 seek=100 conv=notrunc
# 从 firmware.bin 的第 100 个 512 字节块处开始写入, 不截断文件
```

---

## 6. 文件查找与联动

### 6.1 `find` + `xargs` — 批量处理管道

```bash
# find 基础回顾
find /path -name "*.log"           # 按名称查找
find /path -type f                 # 只查找普通文件
find /path -mtime -7               # 最近 7 天内修改的文件
find /path -size +100M             # 大于 100MB 的文件
find /path -perm 0644              # 权限为 0644 的文件
find /path -newer reference.txt    # 比 reference.txt 更新的文件

# xargs: 将 stdin 转换为命令参数
# 核心优势: find -exec 对每个文件启动一个子进程, xargs 批量传递参数减少进程开销

# 批量压缩搜索到的文件
find /var/log -name "*.log" -mtime +30 | xargs -P4 gzip -9
# -P4: xargs 并行启动 4 个 gzip 进程 (充分利用多核)
# -mtime +30: 30 天前修改的文件 (归档旧日志)

# 处理包含空格或特殊字符的文件名 (使用 NULL 分隔符)
find /data -name "*.txt" -print0 | xargs -0 -P4 gzip -9
# -print0: find 用 NULL (\0) 而非换行分隔文件名
# -0: xargs 以 NULL 为分隔符 (与 find -print0 配合使用)

# 批量将文件打包进单一 tar 归档
find /project -name "*.c" -o -name "*.h" | tar -czf source_code.tar.gz -T -
# -T -: tar 从 stdin 读取文件路径列表

# 批量校验文件完整性
find /backup -name "*.tar.gz" | xargs -I{} sh -c 'gzip -t "{}" && echo "OK: {}" || echo "FAIL: {}"'
# -I{}: 用 {} 作为输入的占位符

# xargs -n <N>: 每次传递最多 N 个参数
find . -name "*.tmp" | xargs -n 100 rm -f
# 一次删除 100 个文件, 避免参数列表过长 (ARG_MAX 限制)

# xargs -L <N>: 每次传递最多 N 行
find . -maxdepth 1 -type d | xargs -L 1 du -sh

# 结合 find -exec 与分号/加号的区别
find /tmp -name "*.log" -exec gzip {} \;     # 每个文件一个进程 (低效)
find /tmp -name "*.log" -exec gzip {} +      # 尽可能多地批量传参 (等价 xargs, 高效)

# 查找并按大小排序后压缩最大的 10 个文件
find /var -type f -printf '%s %p\n' | sort -rn | head -10 | awk '{print $2}' | xargs gzip -9
```

---

### 6.2 透明查看压缩文件 (综合演示)

```bash
# 在多个压缩格式的日志中实时搜索错误
for log in /var/log/syslog*.gz; do
    zcat "$log" | grep -H --label="$log" "kernel panic"
done

# 统计所有压缩日志的行数
find /var/log -name "*.gz" | xargs -I{} sh -c 'zcat "{}" | wc -l | xargs -I# echo "# {}"'

# 从 .tar.xz 中直接提取特定文件 (无需完整解压)
xzcat archive.tar.xz | tar -xf - --wildcards "*/config.yaml"

# 比对两个版本的压缩配置文件
zdiff old_config.tar.gz new_config.tar.gz

# zstd 归档中快速查找
zstdcat backup.tar.zst | tar -tf - | grep "\.conf$"
```

---

## 7. 校验与数据完整性

### 7.1 `wc` — 文件统计

```bash
# 语法: wc [可选参数] [文件...]

# -l (--lines): 统计行数
wc -l /etc/passwd                   # 输出: 42 /etc/passwd

# -w (--words): 统计单词数
wc -w document.txt

# -c (--bytes): 统计字节数
wc -c binary_file.bin               # 输出精确字节数

# -m (--chars): 统计字符数 (多字节编码如 UTF-8 下与 -c 不同)
wc -m utf8_text.txt                 # 统计 Unicode 字符数 (而非字节数)

# -L (--max-line-length): 输出最长行的字节数
wc -L /etc/ssh/sshd_config          # 检查配置文件是否有超长行

# 不加参数: 同时输出行数, 单词数, 字节数
wc /etc/hosts                       # 输出: <行> <词> <字节> /etc/hosts

# 多文件统计并汇总
wc -l /var/log/*.log                 # 输出每个文件的行数及总计

# 统计压缩日志行数 (不落地)
zcat /var/log/syslog.*.gz | wc -l

# 结合 find 统计代码行数
find /project/src -name "*.py" | xargs wc -l | tail -1  # 只看总计行
```

---

### 7.2 校验算法工具全集

**算法对比:**

| 算法 | 输出位数 | 速度 | 抗碰撞性 | 安全用途 |
|---|---|---|---|---|
| `sum` (BSD/SYSV) | 16-bit / 32-bit | 极快 | 无 | 仅基础校验 |
| `cksum` (CRC-32) | 32-bit | 极快 | 弱 | 文件完整性检测 |
| `md5sum` (MD5) | 128-bit | 快 | 已破解 | 不推荐用于安全场景 |
| `sha1sum` (SHA-1) | 160-bit | 快 | 已破解 | 不推荐 |
| `sha256sum` (SHA-256) | 256-bit | 中 | 强 | 当前推荐 (软件分发) |
| `sha512sum` (SHA-512) | 512-bit | 中 | 极强 | 高安全要求场景 |
| `b2sum` (BLAKE2) | 可变 | 最快 | 极强 | 现代推荐 (性能+安全兼顾) |

```bash
# sum: 最原始的校验工具 (基于字节求和, 不推荐用于安全场景)
sum /etc/passwd                      # 输出: <校验值> <块数> 文件名
sum -s /etc/passwd                   # -s: SYSV 算法 (与默认 BSD 算法不同)

# cksum: 基于 CRC-32 的校验 (比 sum 更可靠)
cksum /etc/shadow                    # 输出: <CRC> <字节数> 文件名
# 适用于检测意外数据损坏 (bit rot), 不适合检测恶意篡改

# md5sum: MD5 哈希
md5sum /etc/os-release               # 输出: <32位十六进制> 文件名
md5sum -b binary_file.bin            # -b: 以二进制模式读取 (Windows 兼容)

# sha256sum: SHA-256 哈希 (推荐)
sha256sum linux-6.9.tar.xz           # 下载后验证软件包完整性

# sha512sum: SHA-512 哈希
sha512sum critical_backup.tar.gz

# b2sum: BLAKE2 哈希 (速度最快的密码学安全哈希)
b2sum -l 256 file.bin                # -l: 指定输出位数 (可变长度是 BLAKE2 特性)
b2sum file.bin                       # 默认 512-bit 输出

# ============================================================
# 批量生成校验文件并核验
# ============================================================

# 生成 SHA-256 校验文件 (.sha256)
sha256sum /backup/*.tar.gz > /backup/checksums.sha256
# 文件格式: <哈希值>  <文件名> (两个空格分隔)

# 核验所有文件 (批量验证)
sha256sum -c /backup/checksums.sha256
# -c (--check): 读取校验文件并逐一核验
# 输出: 文件名: OK  或  文件名: FAILED
# 程序以非零状态退出如果有文件校验失败

# 静默模式 (只输出失败项)
sha256sum -c --quiet /backup/checksums.sha256
# --quiet: 不输出 OK 的行, 只输出 FAILED 的行

# --status: 完全静默, 只通过退出码报告结果 (脚本中使用)
sha256sum --status -c checksums.sha256 && echo "All OK" || echo "Integrity check FAILED"

# --warn: 对格式错误的校验行发出警告
sha256sum --warn -c checksums.sha256

# 完整的备份 + 校验工作流示例
BACKUP_DIR="/backup/$(date +%Y%m%d)"
mkdir -p "$BACKUP_DIR"

# 步骤 1: 创建备份
tar -czf "$BACKUP_DIR/etc.tar.gz" /etc
tar -czf "$BACKUP_DIR/home.tar.gz" /home

# 步骤 2: 生成多种格式的校验文件
md5sum    "$BACKUP_DIR"/*.tar.gz > "$BACKUP_DIR/MD5SUMS"
sha256sum "$BACKUP_DIR"/*.tar.gz > "$BACKUP_DIR/SHA256SUMS"

# 步骤 3: 校验 (可在任何时间点执行)
cd "$BACKUP_DIR"
sha256sum -c SHA256SUMS

# 步骤 4: 对 .gz 文件进行 gzip 内置 CRC 校验
gzip -t "$BACKUP_DIR"/*.tar.gz && echo "All gzip archives are valid"

# 生成目录树的递归校验文件
find /backup -type f -name "*.tar.gz" | sort | xargs sha256sum > /backup/all_checksums.sha256

# 使用 rhash 工具 (支持多种哈希并行计算)
rhash --sha256 --md5 --crc32 -r /backup/ --output=/backup/rhash_checksums.txt
```

---

## 8. 多维度对比表格

### 8.1 压缩算法全维度性能矩阵

| 指标 | Gzip (-6) | Bzip2 (-9) | XZ (-6) | Zstd (-3) | Zstd (-19) | LZ4 |
|---|---|---|---|---|---|---|
| **算法基础** | LZ77 + Huffman | BWT + Huffman | LZMA2 | ANS + LZ77 | ANS + LZ77 | LZ4 |
| **典型压缩率** (Linux 内核源码) | ~3.0x | ~3.5x | ~5.0x | ~3.5x | ~4.8x | ~2.1x |
| **压缩速度** (MB/s) | ~100 | ~15 | ~5 | ~400 | ~20 | ~700 |
| **解压速度** (MB/s) | ~300 | ~50 | ~150 | ~1500 | ~1200 | ~4000 |
| **内存占用** (压缩) | ~256KB | ~900KB | ~100MB | ~2MB | ~512MB | ~256KB |
| **内存占用** (解压) | ~32KB | ~4MB | ~65MB | ~2MB | ~512MB | ~64KB |
| **多线程支持** | 需 pigz | 需 pbzip2 | 原生 -T | 原生 -T0 | 原生 -T0 | 有限 |
| **流式支持** | 完整 | 完整 | 完整 | 完整 | 完整 | 完整 |
| **随机访问** | 否 | 否 | 否 (块级) | 是 (帧级) | 是 (帧级) | 是 (帧级) |
| **字典支持** | 否 | 否 | 否 | 是 | 是 | 是 |
| **自适应压缩** | 否 | 否 | 否 | 是 (--adapt) | 是 | 否 |
| **典型使用场景** | HTTP, 日志轮转 | 中等归档 | 软件包分发 | 实时备份, 数据库 | 长期归档 | 数据库 WAL, 容器层 |
| **工具可用性** | 所有发行版 | 所有发行版 | 所有发行版 | 需安装 | 需安装 | 需安装 |
| **文件后缀** | `.gz` | `.bz2` | `.xz` | `.zst` | `.zst` | `.lz4` |
| **魔数 (Hex)** | `1F 8B` | `42 5A 68` | `FD 37 7A 58 5A 00` | `28 B5 2F FD` | `28 B5 2F FD` | `04 22 4D 18` |

---

### 8.2 归档格式功能特性与元数据保留对比

| 特性 | `tar` (GNU) | `cpio` | `zip` |
|---|---|---|---|
| **POSIX 标准** | 部分 (ustar/pax) | 是 | 否 |
| **文件权限** | 完整 | 完整 | 有限 (Unix 扩展) |
| **所有权 (UID/GID)** | 完整 | 完整 | 否 |
| **时间戳** | mtime/atime/ctime | mtime | mtime |
| **符号链接** | 完整 | 完整 | 有限 |
| **硬链接** | 完整 | 完整 | 否 (重复存储) |
| **设备文件** | 完整 | 完整 | 否 |
| **稀疏文件** | 是 (--sparse) | 否 | 否 |
| **扩展属性 (xattr)** | 是 (GNU 扩展) | 否 | 否 |
| **ACL** | 是 (--xattrs-include) | 否 | 否 |
| **长路径名** | 是 (pax 格式) | 是 (newc) | 是 (ZIP64) |
| **随机访问成员** | 否 (顺序) | 否 (顺序) | 是 (Central Directory) |
| **增量更新归档** | 是 (-u/-r) | 是 (-A) | 是 (-u) |
| **内置压缩** | 否 (外部管道) | 否 | 是 (DEFLATE/Store) |
| **跨平台兼容** | 中等 | 低 | 极高 |
| **加密支持** | 否 (需外部) | 否 | 有限 (AES-256 需 7-zip) |
| **主要使用场景** | Linux 系统备份/分发 | initramfs, 流式传输 | 跨平台文件交换 |
| **典型应用** | `.tar.gz`, `.tar.xz` | 内核 initramfs | `.zip`, Office 文档 |

---

### 8.3 `cp` vs `rsync` vs `dd` 应用边界对比

| 维度 | `cp` | `rsync` | `dd` |
|---|---|---|---|
| **操作层次** | 文件系统层 (VFS 抽象) | 文件系统层 (增量逻辑) | 块设备层 (物理字节) |
| **元数据保留** | 有限 (-a 模式) | 完整 (-a 模式) | 完整 (1:1 物理克隆) |
| **增量传输** | 否 (每次全量) | 是 (Rolling Checksum) | 否 (每次全量) |
| **网络传输** | 需配合 scp/nfs | 原生 SSH 支持 | 需配合 nc/ssh 管道 |
| **磁盘/分区克隆** | 否 | 否 | 是 |
| **MBR/EFI 备份** | 否 | 否 | 是 |
| **稀疏文件支持** | 是 (--sparse) | 是 (--sparse) | 需 conv=sparse |
| **进度显示** | 否 (需 rsync -P) | 是 (--info=progress2) | 是 (status=progress) |
| **断点续传** | 否 | 是 (--partial) | 否 |
| **限速** | 否 | 是 (--bwlimit) | 否 (需外部工具) |
| **排除规则** | 否 | 是 (--exclude) | 否 |
| **速度 (本地 SSD)** | 接近 cp_limit | 稍慢于 cp | 受 bs 影响, 大 bs 接近设备上限 |
| **典型场景** | 本地快速文件复制 | 备份, 部署, 镜像同步 | 磁盘克隆, 固件写入, 恢复镜像 |
| **危险程度** | 低 | 中 (--delete 慎用) | 极高 (写错设备号毁数据) |

---

## 9. 附录: 技术溯源归纳

### 9.1 关键系统调用: 高效数据流转接口

| 系统调用 | 原型 | 核心作用 | 使用场景 |
|---|---|---|---|
| `pipe(2)` | `int pipe(int pipefd[2])` | 创建匿名管道, `pipefd[0]` 读端, `pipefd[1]` 写端 | Shell 管道 `|` 的底层实现 |
| `dup2(2)` | `int dup2(int oldfd, int newfd)` | 将 `newfd` 指向 `oldfd` 指向的文件描述符 | Shell 重定向 `>`, `<`, `2>&1` 的实现 |
| `sendfile(2)` | `ssize_t sendfile(int out_fd, int in_fd, off_t *offset, size_t count)` | 内核内直接将文件数据拷贝到 socket, 零拷贝 (Zero-Copy) | nginx 静态文件服务, `scp` 文件传输 |
| `splice(2)` | `ssize_t splice(int fd_in, loff_t *off_in, int fd_out, loff_t *off_out, size_t len, unsigned int flags)` | 在两个文件描述符之间移动数据, 不经过用户空间 | 管道数据转发, 高性能代理 |
| `vmsplice(2)` | `ssize_t vmsplice(int fd, const struct iovec *iov, size_t nr_segs, unsigned int flags)` | 将用户空间内存页映射进管道, 减少内存拷贝 | 高性能数据流处理 |
| `mmap(2)` | `void *mmap(void *addr, size_t length, int prot, int flags, int fd, off_t offset)` | 将文件映射到进程地址空间 | rsync 读取文件内容计算 checksum |
| `lseek(2)` SEEK_HOLE | `off_t lseek(int fd, off_t offset, SEEK_HOLE)` | 定位到文件的下一个"空洞"起始位置 | `tar --sparse` 检测稀疏文件空洞 |
| `lseek(2)` SEEK_DATA | `off_t lseek(int fd, off_t offset, SEEK_DATA)` | 定位到文件的下一个有数据区域 | 与 SEEK_HOLE 配合遍历稀疏文件结构 |

```bash
# 验证 sendfile 零拷贝路径: 使用 strace 跟踪 nginx 静态文件服务
strace -e trace=sendfile64 nginx -g "daemon off;" &
curl http://localhost/large_static_file.bin > /dev/null
# 可以观察到 sendfile64(4, 5, [0], 1073741824) = 1073741824 等调用

# 演示 splice 的管道零拷贝 (C 代码级别验证)
# splice 允许数据从管道读端直接转移到 socket, 全程不经过用户空间缓冲区
# 这是 cat big_file | nc remote 比同等功能 Python 脚本快的底层原因

# 验证 tar --sparse 对 SEEK_HOLE 的使用
strace -e trace=lseek tar --sparse -cf /dev/null sparse_file.img 2>&1 | grep SEEK_HOLE
```

---

### 9.2 压缩文件魔数 (Magic Number) 速查表

文件魔数是文件开头的固定字节序列, 用于标识文件格式, 不依赖文件扩展名。`file(1)` 命令即通过 `/usr/share/misc/magic` 数据库查找魔数来识别文件类型。

| 格式 | 魔数 (Hex) | ASCII 表示 | 字节位置 |
|---|---|---|---|
| **gzip** | `1F 8B` | `.ë` | 0-1 |
| **bzip2** | `42 5A 68` | `BZh` | 0-2 |
| **xz** | `FD 37 7A 58 5A 00` | `ý7zXZ.` | 0-5 |
| **zstd** | `28 B5 2F FD` | `(µ/ý` | 0-3 |
| **lz4** | `04 22 4D 18` | `."M.` | 0-3 |
| **zip** | `50 4B 03 04` | `PK..` | 0-3 |
| **zip (空/加密)** | `50 4B 05 06` | `PK..` | 0-3 |
| **7-zip** | `37 7A BC AF 27 1C` | `7z¼¯'.` | 0-5 |
| **tar (ustar)** | `75 73 74 61 72` | `ustar` | 257-261 |
| **cpio (newc)** | `30 37 30 37 30 31` | `070701` | 0-5 |
| **cpio (crc)** | `30 37 30 37 30 32` | `070702` | 0-5 |
| **ar (.a/.deb)** | `21 3C 61 72 63 68 3E` | `!<arch>` | 0-6 |
| **ELF** | `7F 45 4C 46` | `.ELF` | 0-3 |

```bash
# 通过魔数识别文件格式 (不依赖扩展名)
file unknown_compressed_file
# 输出: unknown_compressed_file: XZ compressed data

# 手动查看魔数
xxd archive.tar.gz | head -2
# 输出首行应包含: 1f8b (gzip 魔数)

# 查看 bzip2 魔数
xxd file.bz2 | head -1
# 输出: 00000000: 425a 6839 3141 5926 5359 ...  BZh9AY&SY...

# 即使扩展名错误也能识别
mv archive.tar.gz archive.xyz
file archive.xyz
# 输出: archive.xyz: gzip compressed data, from Unix, last modified: ...

# 批量识别目录中所有文件的真实格式
find /suspicious_dir -type f | xargs file | grep -v "ASCII\|text"
```

---

### 9.3 并行计算优化: 多核 CPU 压缩实战

现代 CPU 的单核性能提升趋于平缓, 充分利用多核是提升压缩吞吐量的关键。

#### 9.3.1 `pigz` — 并行 gzip

`pigz` (Parallel Implementation of GZip) 将输入数据分为 128KB 的块, 每块由独立线程压缩, 最终拼接为标准 gzip 格式, 完全兼容 `gunzip`。

```bash
# 安装 (大多数发行版)
apt install pigz     # Debian/Ubuntu
dnf install pigz     # RHEL/Fedora

# 基本用法 (替代 gzip)
pigz -k -9 large_file.bin               # -k: 保留原文件; -9: 最高压缩级别

# -p <N>: 指定线程数 (默认为 CPU 核数)
pigz -p 8 -6 large_file.bin             # 使用 8 线程
pigz -p 0 -9 large_file.bin             # -p 0 自动使用所有核心

# 与 tar 集成 (两种方式)
tar -I "pigz -9 -p 8" -cf archive.tar.gz /data    # 方式 1: -I 指定压缩程序
tar -cf - /data | pigz -9 -p 8 > archive.tar.gz   # 方式 2: 管道

# 解压 (多线程)
pigz -d archive.gz
tar -I pigz -xf archive.tar.gz

# 测速对比
time gzip -9 -c /large_file.bin > /dev/null
time pigz -9 -c /large_file.bin > /dev/null        # 理论上 N 核快 N 倍
```

#### 9.3.2 `pbzip2` — 并行 bzip2

```bash
# 安装
apt install pbzip2

# 基本用法
pbzip2 -9 -k large_file.bin             # 并行 bzip2 压缩

# -p <N>: 线程数
pbzip2 -p8 -9 large_file.bin            # 8 线程

# 与 tar 集成
tar -I pbzip2 -cf archive.tar.bz2 /data
tar -I pbzip2 -xf archive.tar.bz2

# 解压
pbzip2 -d archive.bz2
```

#### 9.3.3 `pixz` — 并行 xz (支持索引)

`pixz` 的独特优势: 创建的 `.xz` 归档包含**索引 (Index)**, 允许在不完整解压的情况下随机访问 `.tar.xz` 的特定文件。

```bash
# 安装
apt install pixz

# 并行压缩 tar 归档 (与 tar 直接集成)
tar -Ipixz -cf archive.tar.xz /data

# 指定线程数
tar -I "pixz -t 8" -cf archive.tar.xz /data
# -t 8: 使用 8 线程

# pixz 的随机访问特性: 列出归档中特定文件 (无需解压)
pixz -l archive.tar.xz | grep "\.conf$"    # 只查看 .conf 文件列表

# 从大型 .tar.xz 中直接提取特定文件 (利用索引跳过无关数据)
pixz -x archive.tar.xz etc/nginx/nginx.conf
# 传统 xzcat + tar 需要从头解压; pixz 利用索引直接定位目标块

# 解压
pixz -d archive.tar.xz
```

#### 9.3.4 性能对比测试 (以压缩 1GB 随机数据为基准)

```bash
# 生成 1GB 测试数据 (可压缩数据)
dd if=/dev/zero bs=1M count=1024 | tr '\0' '\141' > /tmp/test_1gb.bin
# tr '\0' '\141': 将零字节替换为 'a', 制造可压缩的重复数据

# 单线程 gzip
time gzip -6 -k -c /tmp/test_1gb.bin > /dev/null

# 8 线程 pigz
time pigz -6 -p 8 -k -c /tmp/test_1gb.bin > /dev/null

# 单线程 xz
time xz -6 -k -c /tmp/test_1gb.bin > /dev/null

# 8 线程 xz
time xz -T8 -6 -k -c /tmp/test_1gb.bin > /dev/null

# zstd 自动多线程
time zstd -T0 -9 -k -c /tmp/test_1gb.bin > /dev/null

# lz4 (极速参考)
time lz4 -9 -k -c /tmp/test_1gb.bin > /dev/null
```

#### 9.3.5 综合并行压缩备份脚本示例

```bash
#!/usr/bin/env bash
# 综合并行压缩备份脚本
# 功能: 备份指定目录, 使用 zstd 多线程压缩, 生成 SHA-256 校验文件

set -euo pipefail                        # 严格模式: 遇错退出, 未定义变量报错, 管道错误传播

SOURCE_DIR="${1:?Usage: $0 <source_dir> <backup_dir>}"
BACKUP_DIR="${2:?Usage: $0 <source_dir> <backup_dir>}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
CPU_CORES=$(nproc)                       # 自动检测 CPU 核数
ARCHIVE_NAME="backup_${TIMESTAMP}.tar.zst"
ARCHIVE_PATH="${BACKUP_DIR}/${ARCHIVE_NAME}"
CHECKSUM_FILE="${BACKUP_DIR}/checksums.sha256"

mkdir -p "$BACKUP_DIR"

echo "[$(date)] 开始备份: $SOURCE_DIR → $ARCHIVE_PATH (线程数: $CPU_CORES)"

# 使用 zstd 多线程压缩, --adapt 自适应 I/O 速度, --progress 显示进度
tar \
    --sparse \                           # 处理稀疏文件
    --numeric-owner \                    # 使用数字 UID/GID
    --exclude-vcs \                      # 排除版本控制目录
    --exclude="*.pyc" \
    --exclude="__pycache__" \
    -cf - "$SOURCE_DIR" |               # 写入 stdout
    zstd -T${CPU_CORES} -9 \            # 多线程 zstd 压缩
         --adapt \                       # 自适应速度
         --progress \                    # 显示进度
         -o "$ARCHIVE_PATH"             # 输出到目标文件

# 生成 SHA-256 校验值
sha256sum "$ARCHIVE_PATH" >> "$CHECKSUM_FILE"
echo "[$(date)] 备份完成: $(du -sh "$ARCHIVE_PATH" | cut -f1)"

# 验证归档可读性
zstdcat "$ARCHIVE_PATH" | tar -tf - > /dev/null && \
    echo "[$(date)] 归档完整性验证通过" || \
    { echo "[$(date)] 错误: 归档验证失败!"; exit 1; }

# 清理 30 天前的备份
find "$BACKUP_DIR" -name "backup_*.tar.zst" -mtime +30 -delete
echo "[$(date)] 旧备份清理完成"
```
