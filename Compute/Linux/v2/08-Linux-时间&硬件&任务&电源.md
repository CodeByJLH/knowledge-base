# 第八章: 时钟脉冲、硬件指纹、任务调度与电源管理

---

## 目录

1. [系统信息与硬件指纹](#1-系统信息与硬件指纹)
2. [时间与时钟的底层架构](#2-时间与时钟的底层架构)
3. [任务调度与自动化](#3-任务调度与自动化)
4. [电源管理与状态切换](#4-电源管理与状态切换)
5. [用户会话控制](#5-用户会话控制)
6. [多维度对比表格](#6-多维度对比表格)
7. [附录: 本章技术溯源归纳](#7-附录: 本章技术溯源归纳)

---

## 深度思考: DMI, SMBIOS 与虚拟化边界

**DMI (Desktop Management Interface)** 是由 DMTF (Distributed Management Task Force) 制定的硬件信息标准框架, 定义了一套访问系统硬件元数据的 API 规范。**SMBIOS (System Management BIOS)** 则是 DMI 的物理实现载体 — 它是固件 (Firmware) 在 POST (Power-On Self-Test) 阶段将主板、CPU、内存等硬件信息写入内存中的一张只读表格。

**关系链**: `BIOS/UEFI 固件 → 写入 SMBIOS 表 → 存储于物理内存低地址段 → dmidecode 读取 /dev/mem 或 /sys/class/dmi/id/ → 解码输出`。

```
SMBIOS 表结构 (内存布局示意):
┌──────────────────────────────────────────────┐
│  SMBIOS Entry Point (入口点, 锚定在物理内存)   │
│  ├── Anchor String: "_SM_" (32-bit) 或        │
│  │                  "_SM3_" (64-bit SMBIOS3)  │
│  ├── Structure Table Length                   │
│  └── Structure Table Address                  │
│                                               │
│  SMBIOS Structures (Type 0 ~ Type 127+):      │
│  ├── Type 0: BIOS Information                 │
│  ├── Type 1: System Information               │
│  ├── Type 4: Processor Information            │
│  ├── Type 17: Memory Device                   │
│  └── ...                                      │
└──────────────────────────────────────────────┘
```

**为何在 Docker 容器中 `dmidecode` 失效?**

Docker 容器默认以非特权 (unprivileged) 模式运行, 没有访问 `/dev/mem` 的权限 (该设备需要 `CAP_SYS_RAWIO` 能力位)。`/sys/class/dmi/id/` 虽然在宿主机上可读, 但默认不挂载进容器的命名空间。因此 `dmidecode` 在容器内会报 `Permission denied` 或返回空数据。解决方案是在 Kubernetes/Docker 中以特权模式运行, 或从宿主机提前导出 DMI 数据。

---

## 1. 系统信息与硬件指纹

### 1.1 内核与架构信息

#### `uname` — 打印系统信息 (Print System Information)

**配置关联**: 内核版本信息来源于编译时嵌入的字符串, 运行时可通过 `/proc/version` 查阅。

```bash
# 语法: uname [OPTION]...

uname -s   # --kernel-name: 输出内核名称, 通常为 "Linux"
uname -n   # --nodename: 输出网络节点主机名 (与 hostname 一致)
uname -r   # --kernel-release: 输出内核发行版本号, 如 "6.8.0-45-generic"
uname -v   # --kernel-version: 输出内核版本字符串 (含编译时间戳)
uname -m   # --machine: 输出硬件架构, 如 "x86_64", "aarch64"
uname -p   # --processor: 输出处理器类型 (有时与 -m 相同或输出 "unknown")
uname -i   # --hardware-platform: 输出硬件平台 (如 "x86_64" 或 "unknown")
uname -o   # --operating-system: 输出操作系统名称, 通常为 "GNU/Linux"
uname -a   # --all: 按 s, n, r, v, m, p, i, o 顺序输出全部信息
           # 示例输出: Linux myhost 6.8.0-45-generic #45-Ubuntu SMP x86_64 GNU/Linux
```

```bash
# 实用场景: 脚本中判断内核主版本号
KERNEL_MAJOR=$(uname -r | cut -d'.' -f1)
echo "当前内核主版本: ${KERNEL_MAJOR}"

# 查看完整内核编译信息 (底层配置文件)
cat /proc/version
# 输出: Linux version 6.8.0 (buildd@lcy02-amd64-043) (gcc 13.2.0, ...) #45-Ubuntu SMP

# 查看内核启动参数 (GRUB 传入的 cmdline)
cat /proc/cmdline
```

#### `arch` — 显示机器架构 (Display Machine Architecture)

```bash
# 语法: arch
# 等价于 uname -m, 输出当前 CPU 架构标识符

arch
# 可能输出: x86_64 | aarch64 | armv7l | riscv64 | s390x

# 配置溯源: 该值由内核在启动时从 CPUID 指令获取, 存储于内核数据结构
# 可通过以下路径交叉验证
cat /sys/devices/cpu/modalias    # 包含架构信息的模态别名
grep "^model name" /proc/cpuinfo | head -1  # CPU 型号字符串
```

#### `nproc` — 打印可用处理单元数量 (Print Number of Processing Units)

```bash
# 语法: nproc [OPTION]

nproc
# 输出当前进程 cgroup 允许使用的逻辑 CPU 核心数 (受 CPU affinity 限制)
# 示例输出: 8

nproc --all
# --all: 忽略 CPU affinity 限制, 输出系统全部逻辑核心数
# 注意: 在 Docker 容器中 nproc 与 nproc --all 结果可能不同

# 配置溯源: 底层读取 /proc/cpuinfo 中的 processor 条目数量
grep -c "^processor" /proc/cpuinfo   # 直接统计逻辑核心数
grep "^cpu cores" /proc/cpuinfo | uniq  # 每个物理 CPU 的物理核心数
grep "^physical id" /proc/cpuinfo | sort -u | wc -l  # 物理 CPU 数量

# 查看 NUMA 拓扑 (Non-Uniform Memory Access)
ls /sys/devices/system/node/          # 列出 NUMA 节点
cat /sys/devices/system/node/node0/cpulist  # node0 上的 CPU 列表
```

---

### 1.2 主机身份 (Host Identity)

#### `hostname` — 查看或设置主机名 (Get/Set Hostname)

**配置关联**:
- 静态主机名持久化存储于 `/etc/hostname`。
- `hostname` 命令的运行时修改不持久, 重启后恢复。

```bash
# 语法: hostname [OPTION] [NAME]

hostname
# 无参数: 输出当前系统主机名

hostname -s
# --short (-s): 输出短主机名 (截断第一个 "." 之前的部分)
# myserver.example.com → myserver

hostname -f
# --fqdn (-f): 输出完全限定域名 (FQDN, Fully Qualified Domain Name)
# 依赖 /etc/hosts 或 DNS 解析配置

hostname -d
# --domain (-d): 输出 DNS 域名部分 (FQDN 中第一个 "." 之后的部分)

hostname -i
# --ip-address (-i): 解析主机名对应的 IP 地址 (查询 /etc/hosts 或 DNS)

hostname -I
# --all-ip-addresses (-I): 输出所有网络接口的 IP 地址 (不进行 DNS 解析)

hostname -A
# --all-fqdns (-A): 输出所有 FQDN (每个网络接口分别解析)

hostname newname
# 临时设置主机名 (需要 root 权限, 重启失效)
# 等价于: echo "newname" > /proc/sys/kernel/hostname

# 永久修改主机名 (推荐方式)
echo "newserver" | sudo tee /etc/hostname
sudo hostname newserver   # 立即生效, 无需重启

# 配置溯源
cat /etc/hostname          # 持久化静态主机名
cat /proc/sys/kernel/hostname  # 内核运行时主机名 (可直接写入修改)
```

#### `hostnamectl` — systemd 主机名管理 (systemd Hostname Control)

**配置关联**: 修改通过 `systemd-hostnamed` 服务写入 `/etc/hostname` 及 `/etc/machine-info`。

```bash
# 语法: hostnamectl [OPTIONS] COMMAND

hostnamectl
# 无参数: 显示完整主机身份信息 (三类主机名 + 操作系统 + 内核 + 硬件信息)

hostnamectl status
# 与无参数等价, 明确查询当前状态
# 输出示例:
#  Static hostname: myserver
#  Pretty hostname: My Production Server
#        Icon name: computer-server
#          Chassis: server
#       Machine ID: a1b2c3d4e5f6...
#          Boot ID: f1e2d3c4b5a6...
# Operating System: Ubuntu 24.04.1 LTS
#           Kernel: Linux 6.8.0-45-generic
#     Architecture: x86-64

hostnamectl set-hostname "newserver"
# 同时设置三类主机名 (静态/瞬态/图标) 为同一值

hostnamectl set-hostname "newserver" --static
# --static: 仅修改静态主机名 (写入 /etc/hostname, 持久化)

hostnamectl set-hostname "My Dev Box" --pretty
# --pretty: 设置图标主机名 (Pretty Hostname), 允许空格和 Unicode
# 写入 /etc/machine-info 中的 PRETTY_HOSTNAME 字段

hostnamectl set-hostname "runtime-name" --transient
# --transient: 仅修改瞬态主机名 (内核运行时, 重启失效)

hostnamectl set-chassis "server"
# 设置机箱类型: desktop | laptop | server | tablet | handset | vm | container

hostnamectl set-deployment "production"
# 设置部署环境标签: development | staging | production 等

hostnamectl set-location "Rack 3, DC-Beijing"
# 设置物理位置描述信息

# 配置溯源
cat /etc/hostname       # 静态主机名
cat /etc/machine-info   # Pretty Hostname, Chassis, Deployment, Location
```

#### `hostid` — 显示主机数字标识符 (Display Host Numeric ID)

```bash
# 语法: hostid
# 输出一个 32-bit 十六进制数字, 用于标识主机
# 该值通常基于网络接口 MAC 地址或 /etc/machine-id 派生

hostid
# 示例输出: 007f0101 (即 127.1.1.0 的大端字节序十六进制)

# 配置溯源: machine-id 是更可靠的唯一标识符
cat /etc/machine-id           # 128-bit UUID, 安装时生成, 持久化
cat /var/lib/dbus/machine-id  # D-Bus 使用的 machine-id (通常为符号链接)

# 生成新的 machine-id (谨慎操作, 会影响 systemd journal 等)
sudo systemd-machine-id-setup  # 若 /etc/machine-id 为空时初始化
```

---

### 1.3 硬件深度解码: `dmidecode`

`dmidecode` 直接读取 SMBIOS 表, 将二进制结构解码为人类可读文本。它有两条访问路径:
1. **现代路径 (优先)**: `/sys/firmware/dmi/tables/DMI` 和 `/sys/firmware/dmi/tables/smbios_entry_point` (需要 root)。
2. **传统路径 (回退)**: `/dev/mem` (需要 `CAP_SYS_RAWIO` + 内核未启用 `CONFIG_STRICT_DEVMEM`)。

```bash
# 语法: dmidecode [OPTIONS]
# 需要 root 权限

dmidecode
# 无参数: 输出全部 SMBIOS 信息 (通常数百行)

dmidecode --version
# 输出 dmidecode 工具版本号

dmidecode --dump
# 将 SMBIOS 表的原始二进制数据以十六进制转储输出

dmidecode --dump-bin /tmp/smbios.bin
# --dump-bin <FILE>: 将 SMBIOS 原始二进制表转储到文件 (用于离线分析)

dmidecode --from-dump /tmp/smbios.bin
# --from-dump <FILE>: 从转储文件读取并解析, 无需 root (用于审计/调试)

# ─────────────────────────────────────────────
# 核心参数: -t / --type <TYPE> 按类型过滤输出
# ─────────────────────────────────────────────

dmidecode -t 0
# Type 0: BIOS Information — 厂商、版本、发布日期、ROM 大小、支持特性

dmidecode -t 1
# Type 1: System Information — 制造商、产品名、版本、序列号、UUID、SKU Number

dmidecode -t 2
# Type 2: Base Board (Motherboard) Information — 主板厂商、型号、序列号

dmidecode -t 3
# Type 3: System Enclosure/Chassis — 机箱类型 (Tower/Rack/Blade)、序列号

dmidecode -t 4
# Type 4: Processor Information — CPU Socket、类型、制造商、版本、频率、核心数

dmidecode -t 7
# Type 7: Cache Information — L1/L2/L3 缓存大小、速度、关联方式

dmidecode -t 9
# Type 9: System Slots — PCI/PCIe 插槽信息、当前使用状态

dmidecode -t 11
# Type 11: OEM Strings — 厂商自定义字符串信息

dmidecode -t 16
# Type 16: Physical Memory Array — 内存阵列的最大容量、插槽数量

dmidecode -t 17
# Type 17: Memory Device — 每个内存条的大小、速度、类型 (DDR4/DDR5)、制造商、序列号

dmidecode -t 19
# Type 19: Memory Array Mapped Address — 内存地址映射

dmidecode -t 32
# Type 32: System Boot Information — 系统上次启动状态

dmidecode -t 38
# Type 38: IPMI Device Information — 带外管理 (IPMI/BMC) 接口信息

dmidecode -t 41
# Type 41: Onboard Devices Extended Information — 板载设备 (如 NIC、音频)

# 使用关键字别名 (比数字更易记)
dmidecode -t bios        # 等价于 -t 0
dmidecode -t system      # 等价于 -t 1
dmidecode -t baseboard   # 等价于 -t 2
dmidecode -t chassis     # 等价于 -t 3
dmidecode -t processor   # 等价于 -t 4
dmidecode -t memory      # 等价于 -t 16,17
dmidecode -t cache       # 等价于 -t 7
dmidecode -t connector   # 等价于 -t 8
dmidecode -t slot        # 等价于 -t 9

# 实用: 提取系统序列号 (用于资产管理)
dmidecode -t 1 | grep -i "serial number"

# 实用: 统计内存条信息
dmidecode -t 17 | grep -E "Size:|Speed:|Type:|Manufacturer:|Part Number:"

# 配置溯源: /sys/class/dmi/id/ 提供无需 dmidecode 的部分 DMI 访问
ls /sys/class/dmi/id/
cat /sys/class/dmi/id/board_vendor   # 主板厂商
cat /sys/class/dmi/id/board_name     # 主板型号
cat /sys/class/dmi/id/product_name   # 产品名称
cat /sys/class/dmi/id/product_uuid   # 系统 UUID (root 权限)
cat /sys/class/dmi/id/sys_vendor     # 系统厂商
cat /sys/class/dmi/id/bios_version   # BIOS 版本
cat /sys/class/dmi/id/bios_date      # BIOS 发布日期
```

---

### 1.4 硬件规格检索

#### `lscpu` — 显示 CPU 架构信息 (List CPU Architecture Information)

**配置关联**: 读取 `/proc/cpuinfo` 并结合 `sysfs` 中的拓扑信息整合输出。

```bash
# 语法: lscpu [OPTIONS]

lscpu
# 无参数: 以键值对格式输出完整 CPU 信息
# 包含: 架构、字节序、CPU 数量、线程/核心/Socket 数、NUMA 节点、缓存、虚拟化特性等

lscpu -a
# --all (-a): 在 --extended 模式下显示所有 CPU (含离线 CPU)

lscpu -b
# --online (-b): 仅显示在线 CPU (配合 --extended 使用)

lscpu -c
# --offline (-c): 仅显示离线 CPU

lscpu -e
# --extended (-e): 以表格形式输出每个逻辑 CPU 的详细信息
# 列包含: CPU, CORE, SOCKET, NODE, CACHE, ONLINE, MAXMHZ, MINMHZ

lscpu -e=CPU,CORE,SOCKET,CACHE
# 指定 --extended 模式下输出的列

lscpu -p
# --parse (-p): 以逗号分隔的可解析格式输出 (适合脚本处理)

lscpu -p=CPU,CORE,SOCKET,MAXMHZ
# 指定 --parse 输出的字段

lscpu -J
# --json (-J): 以 JSON 格式输出 (适合程序化处理)

lscpu -y
# --physical (-y): 在 --extended 模式下使用物理 ID 替代逻辑 ID

lscpu -x
# --hex (-x): 打印十六进制 CPU set masks

# 配置溯源
cat /proc/cpuinfo                          # 原始 CPU 信息 (每个逻辑核一段)
cat /sys/devices/system/cpu/cpu0/topology/core_id      # CPU0 的物理核心 ID
cat /sys/devices/system/cpu/cpu0/topology/physical_package_id  # 所属物理 Socket
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq      # 当前运行频率 (kHz)
cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq      # 最大频率 (kHz)
```

#### `lsblk` — 列出块设备 (List Block Devices)

```bash
# 语法: lsblk [OPTIONS] [DEVICE...]

lsblk
# 无参数: 以树状结构列出所有块设备 (磁盘、分区、LVM、RAID)

lsblk -a
# --all (-a): 显示所有设备, 包含空设备 (无分区的磁盘)

lsblk -b
# --bytes (-b): 以字节为单位显示大小 (而非人类可读单位)

lsblk -d
# --nodeps (-d): 不显示从属设备 (仅显示顶层磁盘, 不含分区)

lsblk -D
# --discard (-D): 显示 TRIM/discard 能力 (SSD 优化相关: DISC-ALN, DISC-GRAN, DISC-MAX)

lsblk -e 7
# --exclude (-e) <LIST>: 排除指定主设备号的设备 (7 = loop devices)

lsblk -f
# --fs (-f): 显示文件系统信息 (FSTYPE, LABEL, UUID, MOUNTPOINT)
# 配置溯源: UUID 信息同时存在于 /etc/fstab 中

lsblk -i
# --ascii (-i): 使用 ASCII 字符绘制树结构 (SSH 终端兼容性更好)

lsblk -J
# --json (-J): 以 JSON 格式输出

lsblk -l
# --list (-l): 以列表 (非树状) 格式输出

lsblk -m
# --perms (-m): 显示设备所有者、组和权限模式

lsblk -n
# --noheadings (-n): 不输出列标题行

lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,UUID
# --output (-o) <LIST>: 自定义输出列
# 常用列: NAME, KNAME, MAJ:MIN, FSAVAIL, FSSIZE, FSTYPE, FSUSED,
#         FSUSE%, MOUNTPOINT, LABEL, UUID, VENDOR, MODEL, SERIAL,
#         SIZE, STATE, OWNER, GROUP, MODE, RO, RM, HOTPLUG, ROTA, TRAN

lsblk -p
# --paths (-p): 输出完整设备路径 (如 /dev/sda 而非 sda)

lsblk -r
# --raw (-r): 以原始格式输出 (无树状线条, 适合 awk/cut 处理)

lsblk -S
# --scsi (-S): 仅输出 SCSI 设备及其属性 (HCTL, TRANSPORT, SUBSYSTEMS)

lsblk -t
# --topology (-t): 显示设备的拓扑信息 (对齐偏移、最小/最优 I/O 大小等)

lsblk -z
# --zoned (-z): 显示分区设备信息 (ZBD, Zoned Block Device)

# 实用: 查找特定磁盘的 UUID 用于 /etc/fstab
lsblk -o NAME,UUID,FSTYPE /dev/sda
```

#### `lspci` — 列出 PCI 设备 (List PCI Devices)

```bash
# 语法: lspci [OPTIONS]
# 读取 /sys/bus/pci/ 和 /proc/bus/pci/ (或直接访问配置空间)
# 设备 ID 数据库位于 /usr/share/misc/pci.ids 或 /usr/share/hwdata/pci.ids

lspci
# 无参数: 简要列出所有 PCI/PCIe 设备 (Bus:Slot.Function 格式)

lspci -v
# --verbose (-v): 显示详细信息 (子系统、能力、资源)

lspci -vv
# 更详细: 显示完整的 PCI 能力链表 (Capabilities)

lspci -vvv
# 最详细: 包含所有已知字段 (调试级别)

lspci -k
# --kernel (-k): 显示处理每个设备的内核驱动和可用驱动模块
# 关键: 可判断设备是否被正确驱动

lspci -n
# 以数字形式显示 vendor/device ID (不查询数据库)

lspci -nn
# 同时显示设备名称和数字 ID [vendor:device]

lspci -s 00:1f.2
# -s [[[[<domain>]:]<bus>]:][<slot>][.[<func>]]: 过滤指定 BDF 地址的设备

lspci -d 8086:
# -d [<vendor>]:[<device>][:<class>]: 按 vendor ID 过滤 (8086 = Intel)

lspci -t
# -t: 以树状格式显示 PCI 总线拓扑

lspci -m
# --machine (-m): 以机器可读格式输出

lspci -mm
# 以 PCI 卡形式的机器可读格式输出

lspci -x
# 以十六进制转储前 64 字节的 PCI 配置空间

lspci -xxx
# 转储完整的 256 字节 PCI 配置空间 (需要 root)

lspci -xxxx
# 转储完整的 4096 字节 PCIe 扩展配置空间 (需要 root)

lspci -Q
# --query-dns (-Q): 通过 DNS 查询未知 ID (网络访问 pci.ids 数据库)

# 实用: 检查显卡和驱动
lspci -k | grep -A 3 "VGA\|3D\|Display"

# 配置溯源
ls /sys/bus/pci/devices/         # PCI 设备 sysfs 节点
cat /sys/bus/pci/devices/0000:00:1f.2/vendor   # 厂商 ID
cat /sys/bus/pci/devices/0000:00:1f.2/class    # 设备类别
```

#### `lsusb` — 列出 USB 设备 (List USB Devices)

```bash
# 语法: lsusb [OPTIONS]
# 读取 /sys/bus/usb/devices/ 和 /dev/bus/usb/
# ID 数据库: /usr/share/misc/usb.ids 或 /usr/share/hwdata/usb.ids

lsusb
# 无参数: 列出所有 USB 总线和设备 (Bus/Device 编号 + ID + 描述)

lsusb -v
# --verbose (-v): 显示详细描述符信息 (需要 root 才能读取所有设备)

lsusb -s [[bus]:][devnum]
# -s: 过滤特定总线号和设备号
lsusb -s 001:003   # 只显示 Bus 001 上的 Device 003

lsusb -d vendor:product
# -d: 按 vendor ID 和 product ID 过滤
lsusb -d 046d:     # 只显示罗技 (Logitech) 设备

lsusb -t
# -t: 以树状结构显示 USB 拓扑 (包含传输速度 M=Full, H=High, S=Super)

lsusb -D /dev/bus/usb/001/003
# -D <device>: 显示指定设备文件的详细信息 (不扫描全部)

lsusb -V
# --version (-V): 显示版本信息

# 配置溯源
ls /sys/bus/usb/devices/           # USB 设备 sysfs 节点
cat /sys/bus/usb/devices/1-1/idVendor   # USB 设备厂商 ID
cat /sys/bus/usb/devices/1-1/product    # USB 设备产品名称
cat /sys/bus/usb/devices/1-1/speed      # 连接速度 (Mbps)
```

---

### 1.5 系统运行状态: `uptime`

**配置关联**: 运行时间数据来源于 `/proc/uptime`。

```bash
# 语法: uptime [OPTIONS]

uptime
# 无参数: 输出当前时间、运行时长、登录用户数、1/5/15 分钟平均负载
# 示例: 14:32:01 up 5 days, 3:21,  2 users,  load average: 0.52, 0.48, 0.45

uptime -p
# --pretty (-p): 以友好可读格式输出运行时长
# 示例输出: up 5 days, 3 hours, 21 minutes

uptime -s
# --since (-s): 输出系统启动的绝对时间戳
# 示例输出: 2026-05-06 11:10:45

uptime -V
# --version (-V): 显示版本信息

# 配置溯源
cat /proc/uptime
# 输出两列: 系统启动后的秒数  空闲 CPU 时间总秒数 (多核累加)
# 示例: 457284.52 3618273.08

# 负载均值的底层数据
cat /proc/loadavg
# 输出: 1分钟均值 5分钟均值 15分钟均值 运行中/总进程数 最近PID
# 示例: 0.52 0.48 0.45 2/312 18743
```

---

## 2. 时间与时钟的底层架构

### 2.1 双时钟模型 (Dual Clock Model) 深度解析

Linux 系统维护两套相互独立的时钟:

```
硬件时钟 (RTC, Real-Time Clock):
┌─────────────────────────────────────────────────────┐
│  位置: 主板 CMOS 芯片 (如 Motorola MC146818)         │
│  独立电源: CMOS 纽扣电池维持 (断电不丢失)             │
│  精度: ±10~50 ppm (parts per million), 存在漂移       │
│  读取接口:                                           │
│    /dev/rtc0          (字符设备, 直接 ioctl 访问)     │
│    /sys/class/rtc/rtc0/  (sysfs 接口)                │
│  存储格式: 本地时间 (Local Time) 或 UTC, 取决于配置   │
│  配置: /etc/adjtime 第三行 (LOCAL 或 UTC)            │
└────────────────────┬────────────────────────────────┘
                     │ 系统启动时同步
                     ▼
系统时钟 (System Clock):
┌─────────────────────────────────────────────────────┐
│  位置: 内核内存 (jiffies + xtime 数据结构)            │
│  基准: 从 RTC 读取初始值, 之后由 TSC/HPET/PIT 驱动   │
│  精度: 依赖硬件时钟源 (TSC 约 ±1 ppm, NTP 校正后更高)│
│  系统调用: clock_gettime(CLOCK_REALTIME, &ts)        │
│  内核接口: /proc/driver/rtc (RTC 状态)               │
│            /proc/timer_list (所有活跃 timer)         │
└────────────────────┬────────────────────────────────┘
                     │ NTP/PTP 持续校正
                     ▼
               UTC 协调世界时
                     │ tzdata 时区转换
                     ▼
               本地显示时间
```

**关键同步事件**:
1. **系统启动**: 内核从 RTC 读取初始时间, 写入系统时钟 (`/etc/adjtime` 决定是否需要 UTC 转换)。
2. **运行期间**: NTP 客户端 (chrony/systemd-timesyncd) 持续微调系统时钟 (slew 模式, 不跳变)。
3. **系统关闭**: 可选择将系统时钟写回 RTC (`hwclock --systohc`)。

**配置关联**:
- `/etc/localtime` — 符号链接到 `/usr/share/zoneinfo/<Region>/<City>`, 定义本地时区。
- `/etc/timezone` — 文本文件, 存储时区名称字符串 (如 `Asia/Shanghai`)。
- `/etc/adjtime` — RTC 漂移补偿系数 + UTC/LOCAL 标志。

---

### 2.2 `date` — 时间格式化与计算

```bash
# 语法: date [OPTION]... [+FORMAT]
#        date [-u|--utc|--universal] [MMDDhhmm[[CC]YY][.ss]]

date
# 无参数: 输出当前本地时间 (默认格式)
# 示例: Mon May 11 14:32:01 CST 2026

date -u
# --utc (--universal): 输出 UTC 时间

date -R
# --rfc-email (-R): 输出 RFC 5322 格式 (邮件头时间格式)
# 示例: Mon, 11 May 2026 14:32:01 +0800

date --rfc-3339=seconds
# --rfc-3339=TIMESPEC: 输出 RFC 3339 格式 (TIMESPEC: date|seconds|ns)
# 示例: 2026-05-11 14:32:01+08:00

date -I
# --iso-8601 (-I): 输出 ISO 8601 格式 (默认精度为 date)
date -Iseconds   # 精确到秒: 2026-05-11T14:32:01+08:00
date -Ins        # 精确到纳秒: 2026-05-11T14:32:01,123456789+08:00

date -d "2026-01-01"
# --date (-d) <STRING>: 解析并显示指定时间字符串

date -d "yesterday"         # 昨天
date -d "2 days ago"        # 2 天前
date -d "next friday"       # 下一个周五
date -d "2026-05-01 + 30 days"  # 相对计算
date -d "@1746950000"       # Unix 时间戳转换 (@ 前缀)

date -f /tmp/dates.txt
# --file (-f) <FILE>: 从文件中逐行读取时间字符串并格式化输出

date -r /etc/hostname
# --reference (-r) <FILE>: 显示指定文件的最后修改时间

# 格式化输出 (FORMAT 占位符)
date "+%Y-%m-%d %H:%M:%S"   # 2026-05-11 14:32:01
date "+%s"                   # Unix 时间戳 (秒)
date "+%N"                   # 纳秒部分
date "+%Z"                   # 时区缩写 (如 CST)
date "+%z"                   # 时区偏移 (+0800)
date "+%j"                   # 一年中的第几天 (001-366)
date "+%W"                   # 一年中的第几周 (00-53, 周一为第一天)
date "+%A"                   # 完整星期名 (如 Monday)
date "+%B"                   # 完整月份名 (如 May)
date "+%s%N"                 # 毫秒级时间戳 (截取前13位)

# 设置系统时间 (需要 root, 硬核手动设置, 现代环境建议用 timedatectl)
date --set="2026-05-11 15:00:00"
date 050515002026.00          # 传统格式: MMDDhhmm[[CC]YY][.ss]
```

---

### 2.3 `hwclock` — RTC 操作与漂移校正

**配置关联**: 漂移系数持久化存储于 `/etc/adjtime`。

```bash
# 语法: hwclock [FUNCTION] [OPTION...]
# 访问路径: 优先 /dev/rtc0, 回退到 /dev/rtc 或 ISA 直接访问

hwclock
# 无参数: 读取并显示硬件时钟时间

hwclock -r
# --show (--read, -r): 读取 RTC 时间并显示 (含漂移估算后的时间)

hwclock --verbose
# --verbose: 显示详细调试信息 (包括 adjtime 文件内容和漂移计算)

hwclock -s
# --hctosys (-s): 将 RTC 时间写入系统时钟 (Hardware Clock TO System)
# 系统启动脚本会执行此操作

hwclock -w
# --systohc (-w): 将系统时钟写入 RTC (System TO Hardware Clock)
# 应在 NTP 同步后执行, 确保 RTC 时间准确

hwclock -a
# --adjust (-a): 根据 /etc/adjtime 中的漂移系数对 RTC 进行校正
# adjtime 格式:
# 第一行: 漂移系数 (秒/天) 上次校正时间戳 校正零项
# 第二行: 上次调整时的 Unix 时间戳
# 第三行: UTC 或 LOCAL (指明 RTC 存储的是 UTC 还是本地时间)

hwclock --predict
# --predict: 预测指定时间点时 RTC 的实际时间 (考虑漂移)

hwclock --set --date="2026-05-11 14:00:00"
# --set: 直接设置 RTC 时间到指定值 (需要 --date 参数)

hwclock --utc
# --utc: 声明 RTC 存储 UTC 时间 (影响 hctosys 时的转换)

hwclock --localtime
# --localtime: 声明 RTC 存储本地时间 (不推荐, 尤其是多系统环境)

hwclock --noadjfile
# --noadjfile: 不读取 /etc/adjtime (绕过漂移校正)

hwclock --adjfile /etc/adjtime.custom
# --adjfile <FILE>: 指定自定义 adjtime 文件路径

hwclock -D
# --debug (-D): 输出调试信息 (已废弃, 新版用 --verbose)

hwclock --test
# --test: 模拟运行 (不实际写入 RTC, 仅显示将要执行的操作)

# 配置溯源
cat /etc/adjtime
# 示例内容:
# 0.000000 1746950000 0.000000
# 1746950000
# UTC

ls /sys/class/rtc/rtc0/
cat /sys/class/rtc/rtc0/time        # RTC 当前时间 (HH:MM:SS)
cat /sys/class/rtc/rtc0/date        # RTC 当前日期 (YYYY-MM-DD)
cat /sys/class/rtc/rtc0/since_epoch # 自 Epoch 的秒数
cat /proc/driver/rtc                # RTC 驱动状态 (若已加载)
```

---

### 2.4 `timedatectl` — systemd 时间管理中枢

**配置关联**: 通过 `systemd-timedated` 服务管理 `/etc/localtime` 符号链接和 RTC 设置。

```bash
# 语法: timedatectl [OPTIONS] COMMAND

timedatectl
# 无参数 / timedatectl status: 显示综合时间状态
# 输出包含: 本地时间、UTC 时间、RTC 时间、时区、NTP 状态、RTC 是否 UTC

timedatectl status
# 示例输出:
#                Local time: Mon 2026-05-11 14:32:01 CST
#            Universal time: Mon 2026-05-11 06:32:01 UTC
#                  RTC time: Mon 2026-05-11 06:32:01
#                 Time zone: Asia/Shanghai (CST, +0800)
# System clock synchronized: yes
#               NTP service: active
#           RTC in local TZ: no

timedatectl list-timezones
# 列出所有可用时区 (来源于 /usr/share/zoneinfo/)
timedatectl list-timezones | grep Asia   # 过滤亚洲时区

timedatectl set-timezone Asia/Shanghai
# 设置系统时区: 等价于重新创建 /etc/localtime 符号链接
# 等价于: ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime

timedatectl set-time "2026-05-11 14:00:00"
# 设置系统时间 (会自动禁用 NTP 同步)
# 时间格式: "YYYY-MM-DD HH:MM:SS" 或 "HH:MM:SS" 或 "YYYY-MM-DD"

timedatectl set-ntp true
# 启用 NTP 时间同步 (激活 systemd-timesyncd 或 chrony/ntpd)

timedatectl set-ntp false
# 禁用 NTP 同步 (手动设置时间前必须禁用)

timedatectl set-local-rtc 0
# 设置 RTC 使用 UTC 存储 (推荐, 0=false 即使用 UTC)
# 会更新 /etc/adjtime 第三行

timedatectl set-local-rtc 1
# 设置 RTC 使用本地时间 (与 Windows 双系统共存时可能需要)

timedatectl show
# 以 KEY=VALUE 格式输出 (机器可读, 适合脚本)

timedatectl show-timesync
# 显示 systemd-timesyncd 的详细同步状态 (若使用该后端)

timedatectl timesync-status
# 详细显示 NTP 同步状态: 服务器、轮询间隔、频率调整值等

# 配置溯源
ls -la /etc/localtime           # 符号链接指向的时区文件
cat /etc/timezone               # 时区字符串 (部分发行版使用)
cat /etc/adjtime                # RTC 调整信息
ls /usr/share/zoneinfo/         # 全部时区数据文件
```

---

### 2.5 网络时间同步 (NTP Synchronization)

#### `systemd-timesyncd` — 轻量级 NTP 客户端

```bash
# 配置文件: /etc/systemd/timesyncd.conf
# 状态文件: /var/lib/systemd/timesync/clock (保存上次同步时间戳)

# 查看服务状态
systemctl status systemd-timesyncd

# 编辑配置 (示例配置)
cat /etc/systemd/timesyncd.conf
# [Time]
# NTP=ntp.aliyun.com ntp1.aliyun.com      # 首选 NTP 服务器 (空格分隔多个)
# FallbackNTP=0.pool.ntp.org 1.pool.ntp.org  # 备用 NTP 服务器
# RootDistanceMaxSec=5                     # 最大根距离 (秒)
# PollIntervalMinSec=32                    # 最小轮询间隔 (秒)
# PollIntervalMaxSec=2048                  # 最大轮询间隔 (秒)
# ConnectionRetrySec=30                    # 连接失败重试间隔

# 修改配置后重启服务
sudo systemctl restart systemd-timesyncd

# 查看同步详情
timedatectl timesync-status
# 输出: Server, Poll interval, Leap, Version, Stratum, Reference, Offset, Delay...

# 日志追踪
journalctl -u systemd-timesyncd -f
```

#### `chronyc` — 精密 NTP 管理工具

**配置关联**: 主配置文件 `/etc/chrony/chrony.conf` (Debian/Ubuntu) 或 `/etc/chrony.conf` (RHEL/Fedora)。

```bash
# 安装: sudo apt install chrony (Ubuntu) / sudo dnf install chrony (Fedora)
# 守护进程: chronyd
# 客户端工具: chronyc

# --- 核心 chrony.conf 配置示例 ---
# /etc/chrony/chrony.conf:
#
# server ntp.aliyun.com iburst          # iburst: 初始快速同步 (发送多个包)
# server time.cloudflare.com iburst
# pool pool.ntp.org iburst maxsources 4 # pool: 使用 DNS 轮询池
# sourcedir /run/chrony-dhcp            # 从 DHCP 获取的 NTP 服务器目录
# driftfile /var/lib/chrony/drift       # 频率漂移记录文件
# makestep 1.0 3                        # 系统时间偏差 >1s 时允许步进调整, 最多 3 次
# rtcsync                               # 将系统时钟定期同步到 RTC
# logdir /var/log/chrony                # 日志目录
# log measurements statistics tracking  # 启用测量/统计/跟踪日志

# 启动 chrony
sudo systemctl enable --now chronyd

# --- chronyc 交互命令 ---

chronyc tracking
# 显示系统时钟跟踪状态:
# Reference ID (当前同步的 NTP 服务器 IP 和名称)
# Stratum (层级: 1=直连 GPS/原子钟, 2=连接 Stratum-1, 以此类推)
# Ref time (最后一次参考时间更新的 UTC 时间)
# System time (系统时钟相对 NTP 的偏差)
# Last offset (最后一次调整的偏移量)
# RMS offset (均方根偏移)
# Frequency (频率误差, ppm)
# Residual freq, Skew (剩余频率误差和不确定性)
# Root delay, Root dispersion (网络延迟和时钟离散)
# Update interval (轮询间隔)
# Leap status (闰秒状态)

chronyc sources
# 列出所有 NTP 时间源及其状态:
# * = 当前选中的同步源
# + = 可用的候选源
# - = 合并后排除的源
# ? = 连接中或状态未知
# x = 被标记为假时钟
# ~ = 时间变动过大

chronyc sources -v
# -v: 显示列标题说明

chronyc sourcestats
# 显示每个时间源的统计信息:
# NP (样本数), NR (已使用样本数), Span (时间跨度),
# Freq Skew (频率偏差), Offset (当前偏移), Std Dev (标准差)

chronyc sourcestats -v

chronyc activity
# 显示在线/离线源的数量统计

chronyc ntpdata <SERVER>
# 显示指定 NTP 服务器的原始 NTP 数据包信息

chronyc makestep
# 立即强制步进调整系统时钟 (而非缓慢 slew)
# 仅在初始化或时间严重偏离时使用

chronyc burst 4/8
# 向所有源发送一批 NTP 请求 (用于快速采样)
# 格式: burst <good>/<max>  (good=成功采样数目标, max=最大发送数)

chronyc online
# 将所有标记为离线的源切换为在线模式

chronyc offline
# 将所有源标记为离线 (如断网前)

chronyc pollingrate <SOURCE> <RATE>
# 修改指定源的轮询速率 (秒)

chronyc settime "2026-05-11 14:00:00"
# 手动设置 chrony 内部时间 (chrony 需以手动模式启动)

chronyc waitsync [<cycles> [<delta> [<offset> [<interval>]]]]
# 等待时钟同步完成 (适合启动脚本中使用)
# cycles: 最大等待轮数; delta: 频率误差阈值; offset: 时间偏移阈值

chronyc -a <COMMAND>
# -a: 使用 /etc/chrony/chrony.conf 中的 commandkey 认证 (本地管理员)

# 配置溯源
cat /etc/chrony/chrony.conf          # 主配置文件
cat /var/lib/chrony/drift            # 频率漂移记录 (格式: 频率误差 误差估计)
ls /var/log/chrony/                  # 日志文件目录
cat /run/chrony/chronyd.pid          # chronyd 进程 PID
```

---

## 3. 任务调度与自动化

### 3.1 `crontab` — 周期性任务调度

**配置文件层次**:

```
/etc/crontab                  # 系统级 crontab (含用户名字段)
/etc/cron.d/                  # 独立的 crontab 片段 (软件包安装时使用)
/etc/cron.hourly/             # 每小时运行的脚本目录
/etc/cron.daily/              # 每天运行的脚本目录
/etc/cron.weekly/             # 每周运行的脚本目录
/etc/cron.monthly/            # 每月运行的脚本目录
/var/spool/cron/crontabs/     # 用户个人 crontab 文件目录 (用户名为文件名)
/etc/cron.allow               # 白名单: 仅列出的用户可使用 crontab
/etc/cron.deny                # 黑名单: 列出的用户禁止使用 crontab
                              # 若两者均不存在, 则只有 root 可用
```

**5 段式 Cron 语法** (系统 crontab 为 6 段, 含用户名):

```
┌─────────── 分钟 (0-59)
│ ┌───────── 小时 (0-23)
│ │ ┌─────── 月份中的天 (1-31)
│ │ │ ┌───── 月份 (1-12 或 jan-dec)
│ │ │ │ ┌─── 星期中的天 (0-7, 0 和 7 均为周日, 或 sun-sat)
│ │ │ │ │
* * * * *  command_to_execute

特殊字符:
  *    — 任意值 (通配)
  ,    — 列表 (如 1,3,5)
  -    — 范围 (如 1-5)
  /    — 步长 (如 */15 = 每15分钟; 0-59/5 = 每5分钟)
  @reboot  — 系统启动后执行一次
  @yearly  / @annually — 等价于 0 0 1 1 *
  @monthly             — 等价于 0 0 1 * *
  @weekly              — 等价于 0 0 * * 0
  @daily   / @midnight — 等价于 0 0 * * *
  @hourly              — 等价于 0 * * * *
```

```bash
# 语法: crontab [OPTIONS] [FILE]

crontab -l
# --list (-l): 列出当前用户的 crontab 内容

crontab -l -u alice
# -u <USER>: 操作指定用户的 crontab (需要 root)

crontab -e
# --edit (-e): 使用 $EDITOR 编辑当前用户的 crontab
# 默认编辑器通过 select-editor 命令配置

crontab -r
# --remove (-r): 删除当前用户的全部 crontab (谨慎!)

crontab -i
# --prompt (-i): 删除前提示确认 (与 -r 联用: crontab -ir)

crontab /tmp/mycron.txt
# 从文件导入并替换当前 crontab

# ─────────────────────────────────────────
# 典型 crontab 条目示例
# ─────────────────────────────────────────

# 每天凌晨 2:30 执行备份脚本, 输出重定向到日志
# 30 2 * * * /usr/local/bin/backup.sh >> /var/log/backup.log 2>&1

# 每 15 分钟检查磁盘空间
# */15 * * * * df -h | mail -s "Disk Report" admin@example.com

# 每周一早上 8 点清理临时文件
# 0 8 * * 1 find /tmp -mtime +7 -delete

# 每月 1 日和 15 日执行报表
# 0 9 1,15 * * /opt/scripts/monthly_report.sh

# 系统启动后初始化应用
# @reboot /opt/myapp/start.sh

# /etc/crontab 系统级格式示例 (含用户名字段)
# 17 * * * * root    cd / && run-parts --report /etc/cron.hourly
# 25 6 * * * root    test -x /usr/sbin/anacron || { cd / && run-parts --report /etc/cron.daily; }

# run-parts 执行目录中所有脚本
run-parts --test /etc/cron.daily   # --test: 仅列出将要执行的脚本, 不实际执行
run-parts --report /etc/cron.daily # --report: 执行并输出有标准输出的脚本名

# 查看 cron 执行日志
grep CRON /var/log/syslog          # Ubuntu/Debian
journalctl -u cron                 # systemd journal 查询
```

---

### 3.2 `at` — 单次延时任务

```bash
# 语法: at [-V] [-q QUEUE] [-f FILE] [-mMlv] TIMESPEC...
# 依赖服务: atd (需要运行: sudo systemctl enable --now atd)
# 队列文件: /var/spool/cron/atjobs/
# 权限控制: /etc/at.allow / /etc/at.deny (逻辑同 cron)

# 交互式创建任务
at 15:30               # 今天下午 3:30 执行
at 15:30 tomorrow      # 明天下午 3:30
at now + 1 hour        # 1 小时后
at now + 30 minutes    # 30 分钟后
at midnight            # 今晚午夜
at noon tomorrow       # 明天中午
at 2:00am next week    # 下周凌晨 2 点
at 05/20/2026          # 指定日期

# 交互式输入命令后按 Ctrl+D 提交

at -f /tmp/commands.sh now + 5 minutes
# -f <FILE>: 从文件读取要执行的命令 (而非交互输入)

at -m now + 1 hour
# -m: 任务完成后发送邮件通知 (即使没有标准输出)

atq
# 列出当前用户的待执行任务队列 (等价于 at -l)
# 输出: 任务ID 执行时间 队列名 用户名

atq -q b
# -q <QUEUE>: 指定队列 (a-z 和 A-Z, a 为默认, b-z 优先级递减)

atrm 3
# 删除任务 ID 为 3 的任务 (等价于 at -r 3 或 at -d 3)

at -c 3
# -c <JOB>: 显示任务 3 的完整执行脚本内容 (含环境变量设置)

batch
# 与 at 类似, 但在系统负载低于 1.5 时才执行 (不指定精确时间)
# 示例: echo "heavy_compute_script.sh" | batch

# 配置溯源
ls /var/spool/cron/atjobs/   # at 任务脚本文件 (以任务 ID 命名)
cat /etc/at.allow            # 白名单用户 (若存在)
cat /etc/at.deny             # 黑名单用户
```

---

### 3.3 Systemd Timers — 现代任务调度 (Modern Task Scheduling)

Systemd Timer 由两个 Unit 文件联动: `.timer` 文件定义触发时间, `.service` 文件定义执行内容。

```bash
# 配置文件位置:
# /lib/systemd/system/         — 发行版/软件包提供的 (不要直接修改)
# /etc/systemd/system/         — 管理员自定义 (优先级更高)
# /run/systemd/system/         — 运行时临时 (重启消失)
# ~/.config/systemd/user/      — 用户级 Timer (无需 root)
```

**示例: 创建每日数据库备份 Timer**

```bash
# Step 1: 创建 Service 文件 (定义要执行的任务)
sudo tee /etc/systemd/system/db-backup.service << 'EOF'
[Unit]
Description=Daily Database Backup
# 声明此 Service 由对应 Timer 激活, 而非直接启动
After=network.target postgresql.service

[Service]
Type=oneshot
# Type=oneshot: 任务执行完毕即退出 (适合备份/脚本类任务)
User=postgres
ExecStart=/usr/local/bin/pg_backup.sh
# StandardOutput 和 StandardError 默认写入 journal
StandardOutput=journal
StandardError=journal
EOF

# Step 2: 创建 Timer 文件 (定义触发规则)
sudo tee /etc/systemd/system/db-backup.timer << 'EOF'
[Unit]
Description=Trigger Daily Database Backup at 02:30

[Timer]
# OnCalendar: 使用日历时间表达式 (类似 cron 但语义更清晰)
OnCalendar=*-*-* 02:30:00
# 等价于 cron: 30 2 * * *

# AccuracySec: 允许的触发精度误差 (systemd 可在窗口内选择最佳时间批量触发)
# 默认 1min, 设为 1s 可提高精度
AccuracySec=1s

# Persistent=true: 若系统在应触发时处于关机状态, 开机后立即补执行
Persistent=true

# RandomizedDelaySec: 在触发时间附近随机延迟 (分散多个 Timer 同时触发的负载)
RandomizedDelaySec=5min

# WakeSystem: 是否从 suspend 状态唤醒系统来执行任务 (Cron 无此能力!)
WakeSystem=false

[Install]
WantedBy=timers.target
EOF

# Step 3: 重载并启用
sudo systemctl daemon-reload
sudo systemctl enable --now db-backup.timer

# 查看所有 Timer 状态
systemctl list-timers --all
# 输出列: NEXT (下次触发时间), LEFT (距下次触发), LAST (上次触发),
#         PASSED (距上次触发), UNIT (Timer 名), ACTIVATES (对应的 Service)

# 手动触发 Service (测试用)
sudo systemctl start db-backup.service

# 查看执行日志
journalctl -u db-backup.service -f
journalctl -u db-backup.service --since "1 hour ago"
```

**OnCalendar 时间表达式语法**:

```bash
# 格式: DayOfWeek Year-Month-Day Hour:Minute:Second
# 支持通配符 * 和列表/范围

systemd-analyze calendar "*-*-* 02:30:00"      # 每天 02:30:00
systemd-analyze calendar "Mon *-*-* 08:00:00"  # 每周一 08:00
systemd-analyze calendar "*-*-1 00:00:00"      # 每月1日 00:00
systemd-analyze calendar "quarterly"            # 每季度第一天 00:00
systemd-analyze calendar "weekly"              # 等价于 "Mon *-*-* 00:00:00"
systemd-analyze calendar "daily"               # 等价于 "*-*-* 00:00:00"
systemd-analyze calendar "hourly"              # 等价于 "*-*-* *:00:00"
# systemd-analyze calendar 可验证表达式并显示下 10 次触发时间

# OnBootSec: 系统启动后延迟执行 (相对触发器)
# OnActiveSec: Timer 激活后延迟执行
# OnStartupSec: systemd 启动后延迟执行 (与 OnBootSec 类似)
# OnUnitActiveSec: 对应 Service 上次激活后的延迟
# OnUnitInactiveSec: 对应 Service 上次停止后的延迟

# 示例: 启动后 5 分钟执行一次, 之后每 1 小时执行一次
# [Timer]
# OnBootSec=5min
# OnUnitActiveSec=1h
```

**用户级 Timer (无需 root)**:

```bash
# 创建用户级 Service 和 Timer
mkdir -p ~/.config/systemd/user/

cat > ~/.config/systemd/user/my-script.service << 'EOF'
[Unit]
Description=My Personal Script

[Service]
Type=oneshot
ExecStart=%h/scripts/my_script.sh
EOF

cat > ~/.config/systemd/user/my-script.timer << 'EOF'
[Unit]
Description=Run My Script Every Hour

[Timer]
OnCalendar=hourly
Persistent=true

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now my-script.timer
systemctl --user list-timers
journalctl --user -u my-script.service
```

---

## 4. 电源管理与状态切换

### 4.1 电源操作指令

#### `shutdown` — 系统关机/重启调度

**配置关联**: `shutdown` 通过向 `systemd` 发送指令实现, 相关 Target 在 `/lib/systemd/system/` 下。

```bash
# 语法: shutdown [OPTIONS] [TIME] [WALL_MESSAGE]

shutdown -h now
# -h: halt or poweroff (取决于系统配置, 通常为 poweroff)
# now: 立即执行 (等价于 +0)

shutdown -H now
# -H (--halt): 强制 halt (停止 CPU, 但不一定切断电源)

shutdown -P now
# -P (--poweroff): 关机并切断电源 (发送 ACPI S5 指令)

shutdown -r now
# -r (--reboot): 立即重启

shutdown -h +10
# +10: 10 分钟后关机

shutdown -r 02:30
# 计划在凌晨 02:30 重启

shutdown -h +5 "System maintenance in 5 minutes, please save your work!"
# WALL_MESSAGE: 向所有登录用户广播警告消息 (通过 wall 命令)

shutdown -c
# --cancel (-c): 取消已计划的 shutdown (取消 /run/systemd/shutdown/ 中的计划)

shutdown --no-wall
# 不发送 wall 警告消息

shutdown -k now "Test shutdown broadcast"
# -k: 仅发送警告消息, 不实际执行关机 (测试用)

# 配置溯源
ls /run/systemd/shutdown/       # 存在则表示有计划中的 shutdown 操作
cat /run/systemd/shutdown/scheduled  # 计划时间和模式

# 等价的 systemctl 操作
systemctl poweroff              # 等价于 shutdown -P now
systemctl reboot                # 等价于 shutdown -r now
systemctl halt                  # 等价于 shutdown -H now
```

#### `reboot`, `halt`, `poweroff` — 直接电源控制

```bash
# 这三个命令在现代 systemd 系统中均为 systemctl 的包装器

reboot
# 立即重启 (等价于 systemctl reboot)

reboot --force
# --force (-f): 第一次使用跳过 systemd, 直接重启 (紧急情况)
# --force --force (两次 -f): 立即强制重启 (类似 kill -9, 最后手段)

halt
# 停止系统 CPU 但不切断电源 (历史用法, 现代等价于 poweroff)

halt --force
# 跳过 systemd 直接 halt

poweroff
# 关机并切断电源

poweroff --force
# 跳过 systemd 直接 poweroff (紧急)

# systemctl 高级电源状态
systemctl suspend
# 挂起到内存 (S3 状态): 保持内存供电, CPU 停止, 快速唤醒
# 配置: /etc/systemd/sleep.conf

systemctl hibernate
# 休眠到磁盘 (S4 状态): 内存内容写入 swap 分区后断电, 唤醒时恢复
# 前提: swap 分区/文件大小 >= 物理内存大小
# 内核参数: resume=/dev/sdXY (在 /etc/default/grub 中配置)

systemctl hybrid-sleep
# 混合休眠: 同时执行 suspend 和 hibernate
# 先挂起到内存 (快速唤醒), 同时将内存写入磁盘 (防断电丢失)

systemctl suspend-then-hibernate
# 先挂起到内存, 经过 HibernateDelaySec 后自动转为 hibernate

# 配置休眠行为
cat /etc/systemd/sleep.conf
# [Sleep]
# AllowSuspend=yes
# AllowHibernation=yes
# AllowSuspendThenHibernate=yes
# AllowHybridSleep=yes
# HibernateDelaySec=180min   # suspend-then-hibernate 的等待时间
# SuspendMode=                # 传递给 /sys/power/disk 的值
# HibernateMode=platform      # hibernate 方式: platform|shutdown|reboot|test

# 配置溯源
cat /sys/power/state            # 系统支持的电源状态 (freeze mem disk)
cat /sys/power/disk             # 休眠方法 (platform/shutdown/reboot)
cat /sys/power/mem_sleep        # suspend 方法 (s2idle shallow deep)
cat /proc/swaps                 # 当前 swap 分区信息 (hibernate 需要)
```

---

### 4.2 运行级别与 Systemd Target (Runlevel & Target)

#### 传统运行级别 (Legacy Runlevel)

```bash
# /etc/inittab — 传统 SysVinit 配置文件 (现代 systemd 系统已废弃)
# 格式: id:runlevel:action:process
# 0: 关机 (Halt)
# 1: 单用户模式 (Single User Mode, 仅 root)
# 2: 多用户模式 (无网络, Debian 传统默认)
# 3: 完整多用户模式 (有网络, RHEL 传统默认, 无图形界面)
# 4: 未定义 (用户自定义)
# 5: 完整多用户模式 + 图形界面 (X11)
# 6: 重启 (Reboot)
# S/s: 单用户模式

runlevel
# 显示上一个和当前运行级别
# 输出: N 5 (N = 无上一个级别, 5 = 当前级别)
# 注意: 在 systemd 系统中, 此命令兼容性运行, 从 utmp 读取

init 3
# Legacy: 切换到运行级别 3 (systemd 系统中会转换为 isolate 操作)
```

#### 现代 Systemd Target

```bash
# Systemd Target 与传统运行级别的映射:
# runlevel0.target → poweroff.target      (关机)
# runlevel1.target → rescue.target        (单用户/救援模式)
# runlevel2.target → multi-user.target    (多用户, 无图形)
# runlevel3.target → multi-user.target    (多用户, 无图形)
# runlevel4.target → multi-user.target    (未定义, 映射到多用户)
# runlevel5.target → graphical.target     (多用户 + 图形界面)
# runlevel6.target → reboot.target        (重启)

# Target 文件位置
ls /lib/systemd/system/*.target     # 发行版提供的 Target
ls /etc/systemd/system/*.target     # 管理员自定义 Target

# 查看当前默认 Target
systemctl get-default
# 输出: graphical.target 或 multi-user.target

# 设置默认启动 Target (永久)
sudo systemctl set-default multi-user.target
# 等价于: ln -sf /lib/systemd/system/multi-user.target \
#                /etc/systemd/system/default.target

sudo systemctl set-default graphical.target

# 切换 Target (不重启, 即时生效)
sudo systemctl isolate multi-user.target
# isolate: 停止所有不属于目标 Target 依赖树的 Unit, 启动 Target 需要的 Unit
# 注意: 只有 AllowIsolate=yes 的 Target 才能被 isolate

sudo systemctl isolate graphical.target      # 切换到图形界面
sudo systemctl isolate rescue.target         # 进入救援模式 (root 登录)
sudo systemctl isolate emergency.target      # 进入紧急模式 (最小环境)

# 查看 Target 详情
systemctl status graphical.target
systemctl cat graphical.target               # 查看 Target 文件内容

# 分析 Target 依赖树
systemctl list-dependencies graphical.target
systemctl list-dependencies multi-user.target --reverse  # 谁依赖它

# 在 GRUB 启动时临时切换 Target (内核参数)
# 在 GRUB 界面按 'e' 编辑启动项, 在 linux 行末尾添加:
# systemd.unit=rescue.target     — 救援模式
# systemd.unit=emergency.target  — 紧急模式
# init=/bin/bash                 — 直接进入 bash (最底层)

# 配置溯源
cat /lib/systemd/system/graphical.target
# [Unit]
# Description=Graphical Interface
# Documentation=man:systemd.special(7)
# Requires=multi-user.target
# Wants=display-manager.service
# Conflicts=rescue.service rescue.target
# After=multi-user.target rescue.service rescue.target display-manager.service
# AllowIsolate=yes

ls -la /etc/systemd/system/default.target   # 符号链接指向默认 Target
```

---

## 5. 用户会话控制

### 5.1 会话状态查询

```bash
# 配置关联:
# /var/run/utmp    — 当前登录用户信息 (二进制, 实时)
# /var/log/wtmp   — 历史登录记录 (二进制, 累积)
# /var/log/btmp   — 失败登录记录 (二进制, last -f 读取)
# /var/log/lastlog — 每用户最后一次登录记录 (二进制, lastlog 命令读取)
```

#### `who` — 显示当前登录用户

```bash
# 语法: who [OPTION]... [ FILE | ARG1 ARG2 ]

who
# 无参数: 列出当前登录用户 (用户名, 终端, 登录时间, 来源 IP/主机)

who -a
# --all (-a): 显示所有信息 (等价于 -b -d --login -p -r -t -T -u)

who -b
# --boot (-b): 显示系统上次启动时间

who -d
# --dead (-d): 显示已死亡的进程 (exit 状态)

who -H
# --heading (-H): 显示列标题

who -l
# --login (-l): 显示系统登录进程 (getty 进程)

who -m
# 仅显示与当前 stdin 相关的用户 (等价于 who am i)

who -p
# --process (-p): 显示由 init 激活的活动进程

who -q
# --count (-q): 仅显示用户名列表和总数

who -r
# --runlevel (-r): 显示当前运行级别

who -s
# --short (-s): 仅显示名称, 终端, 时间 (默认行为)

who -T
# --mesg (-T, -w): 显示用户终端消息状态 (+允许/- 禁止/? 未知)

who -u
# --users (-u): 显示登录用户列表 (含登录持续时间和 PID)

who am i
# 显示当前 shell 会话的用户信息 (谁打开了此终端)

who /var/log/wtmp | tail -20
# 从历史记录文件读取 (非默认的 /var/run/utmp)
```

#### `w` — 显示登录用户及其活动

```bash
# 语法: w [OPTIONS] [USER]

w
# 综合显示: 系统负载 + 每个登录用户的终端、登录时间、空闲时间、CPU 使用和当前命令

w -h
# --no-header (-h): 不显示头部 (uptime 行和列标题)

w -f
# --from (-f): 切换 FROM 列 (来源 IP) 的显示

w -i
# --ip-addr (-i): 在 FROM 列中显示 IP 地址 (而非主机名)

w -s
# --short (-s): 简短格式 (去掉登录时间和 CPU 列)

w -u
# --no-current (-u): 在统计 CPU 时间时忽略用户名

w alice
# 只显示用户 alice 的会话信息

# 输出列说明:
# USER    — 用户名
# TTY     — 终端名 (pts/0 = 伪终端, tty1 = 物理终端)
# FROM    — 来源 IP 或主机名
# LOGIN@  — 登录时间
# IDLE    — 空闲时长 (自上次按键)
# JCPU    — 该终端上所有进程消耗的 CPU 时间
# PCPU    — 当前进程消耗的 CPU 时间
# WHAT    — 当前执行的命令
```

#### `users` — 简单列出登录用户

```bash
# 语法: users [FILE]

users
# 输出所有当前登录的用户名 (空格分隔, 可能有重复)

users /var/log/wtmp
# 从指定文件读取 (历史记录)
```

#### `last` — 查看历史登录记录

```bash
# 语法: last [OPTIONS] [USER...] [TTY...]
# 读取 /var/log/wtmp (默认)

last
# 显示所有用户的登录/注销历史 (最新在最前)

last alice
# 仅显示用户 alice 的登录记录

last pts/0
# 仅显示 pts/0 终端的登录记录

last reboot
# 显示系统重启记录 (伪用户 reboot)

last shutdown
# 显示系统关机记录

last -n 20
# -n <NUM> (-<NUM>): 仅显示最近 N 条记录

last -a
# --hostlast (-a): 将主机名显示在最后一列 (方便宽终端)

last -d
# --dns (-d): 对 IP 地址进行 DNS 反向解析

last -F
# --fulltimes (-F): 显示完整的登录和注销时间戳

last -i
# --ip (-i): 以 IP 地址格式显示主机 (不解析主机名)

last -R
# --nohostname (-R): 不显示主机名列

last -s "2026-05-01" -t "2026-05-11"
# -s/--since <TIME>: 起始时间过滤
# -t/--until <TIME>: 结束时间过滤

last -w
# --fullnames (-w): 显示完整用户名和域名

last -x
# --system (-x): 显示系统关机/运行级别变更记录

last -f /var/log/wtmp.1
# -f <FILE>: 从指定文件读取 (查阅归档日志)

# 配置溯源: wtmp 文件轮换由 logrotate 管理
cat /etc/logrotate.d/wtmp    # wtmp 轮换配置
```

#### `lastb` — 查看登录失败记录 (安全审计)

```bash
# 语法: lastb [OPTIONS] [USER...] [TTY...]
# 读取 /var/log/btmp (需要 root 或 adm 组权限)
# 注意: btmp 可能不存在, 需要 PAM 配置写入失败记录

sudo lastb
# 列出所有失败的登录尝试 (暴力破解攻击的直接证据)

sudo lastb -n 50
# 最近 50 条失败记录

sudo lastb -a
# 显示完整主机名 (识别攻击来源)

sudo lastb -i
# 显示原始 IP (不做 DNS 解析, 更快)

sudo lastb -F
# 显示完整时间戳

# 安全实践: 统计 SSH 暴力破解来源 IP
sudo lastb | awk '{print $3}' | sort | uniq -c | sort -rn | head -20

# 配置溯源
ls -la /var/log/btmp    # btmp 文件 (二进制)
```

#### `lastlog` — 查看每用户最后一次登录

```bash
# 语法: lastlog [OPTIONS]
# 读取 /var/log/lastlog (稀疏二进制文件)

lastlog
# 显示所有用户的最后一次登录时间 (包含从未登录的用户)

lastlog -u alice
# --user (-u) <USER>: 仅显示指定用户

lastlog -u 1000-1100
# -u <MIN-MAX>: 显示 UID 范围内的用户

lastlog -t 7
# --time (-t) <DAYS>: 仅显示最近 N 天内有登录的用户

lastlog -b 30
# --before (-b) <DAYS>: 仅显示 N 天前登录的用户 (检测长期未活跃账户)
```

---

### 5.2 会话退出

```bash
# exit [N]
# 退出当前 shell, 返回退出码 N (默认为最后一条命令的退出码)
exit 0    # 成功退出
exit 1    # 错误退出

# logout
# 退出登录 shell (仅在 login shell 中有效, 交互式子 shell 中会报错)
logout

# 快捷键等价
# Ctrl+D: 发送 EOF 信号给当前 shell, 效果等同于 exit

# 终止指定终端会话
pkill -KILL -t pts/1   # 强制终止 pts/1 上的所有进程 (踢出用户)
```

---

## 6. 多维度对比表格

### 6.1 `dmidecode --type` 常用类型编号映射表

| Type | 关键字 | 描述 (Description) | 包含的关键信息 |
|------|--------|--------------------|----------------|
| 0 | `bios` | BIOS 信息 | 厂商、版本、发布日期、ROM 大小、特性标志 |
| 1 | `system` | 系统信息 | 制造商、产品名、序列号、UUID、SKU、Family |
| 2 | `baseboard` | 主板信息 | 主板厂商、型号、序列号、资产标签 |
| 3 | `chassis` | 机箱信息 | 机箱类型、厂商、序列号、资产标签 |
| 4 | `processor` | 处理器信息 | Socket、类型、家族、厂商、版本、主频、核心数 |
| 5 | - | 内存控制器 (已废弃) | 兼容旧系统 |
| 6 | - | 内存模块 (已废弃) | 兼容旧系统 |
| 7 | `cache` | 缓存信息 | L1/L2/L3 大小、速度、关联方式、ECC 类型 |
| 8 | `connector` | 端口连接器 | 内部/外部连接器类型 |
| 9 | `slot` | 系统插槽 | PCIe/PCI 插槽类型、状态、当前用途 |
| 10 | - | 板载设备 (已废弃) | 板载设备列表 |
| 11 | - | OEM 字符串 | 厂商自定义信息 |
| 12 | - | 系统配置选项 | 固件可配置选项 |
| 13 | - | BIOS 语言信息 | 支持的语言列表 |
| 14 | - | 组信关联 | Unit 组关联 |
| 15 | - | 系统事件日志 | BIOS 事件日志信息 |
| 16 | `memory` | 物理内存阵列 | 最大容量、ECC 类型、槽位数量 |
| 17 | `memory` | 内存设备 | 每条内存大小、速度、类型、厂商、序列号 |
| 18 | - | 32 位内存错误信息 | 内存 ECC 错误记录 |
| 19 | - | 内存阵列映射地址 | 物理内存地址范围 |
| 20 | - | 内存设备映射地址 | 每条内存的地址范围 |
| 21 | - | 内置指针设备 | 触摸板/鼠标类型 |
| 22 | - | 便携式电池 | 笔记本电池信息 |
| 23 | - | 系统重置 | 自动重置策略 |
| 24 | - | 硬件安全 | 安全开关状态 |
| 25 | - | 系统电源控制 | 定时开机设置 |
| 26 | - | 电压探针 | 电压传感器 |
| 27 | - | 冷却设备 | 风扇/散热器信息 |
| 28 | - | 温度探针 | 温度传感器 |
| 29 | - | 电流探针 | 电流传感器 |
| 30 | - | 带外远程访问 | 调制解调器信息 |
| 31 | - | Boot Integrity Services | BIS 入口点 |
| 32 | - | 系统引导信息 | 上次启动状态 |
| 33 | - | 64 位内存错误信息 | 64 位 ECC 错误 |
| 34 | - | 管理设备 | 硬件监控芯片 |
| 35 | - | 管理设备组件 | 监控芯片关联传感器 |
| 36 | - | 管理设备阈值 | 传感器报警阈值 |
| 37 | - | 内存通道 | 内存通道映射 |
| 38 | - | IPMI 设备信息 | BMC/IPMI 接口地址 |
| 39 | - | 系统电源供应 | 电源规格、型号 |
| 40 | - | Additional Info | 附加信息 |
| 41 | - | 板载设备扩展信息 | 现代板载设备信息 |
| 42 | - | 管理控制器主机接口 | MCTP 接口 |

---

### 6.2 `date` vs `hwclock` vs `timedatectl` 功能定位对照

| 维度 | `date` | `hwclock` | `timedatectl` |
|------|--------|-----------|---------------|
| **操作对象** | 系统时钟 (System Clock) | 硬件时钟 (RTC) | 统一管理两者 |
| **底层接口** | `clock_gettime()` / `settimeofday()` | `/dev/rtc0` ioctl | `systemd-timedated` DBus |
| **时区感知** | 读取 `/etc/localtime` | 读取 `/etc/adjtime` | 管理 `/etc/localtime` 符号链接 |
| **NTP 集成** | 无 | 无 | 可启用/禁用 NTP 服务 |
| **格式化输出** | 强 (丰富的 `%` 格式符) | 弱 | 中 (固定格式) |
| **相对时间计算** | 支持 (`-d "2 days ago"`) | 不支持 | 不支持 |
| **漂移校正** | 不支持 | 支持 (`--adjust`) | 依赖后端 |
| **需要 root** | 设置时需要 | 始终需要 | 设置时需要 |
| **脚本友好性** | 高 | 中 | 中 (`show` 子命令) |
| **典型用途** | 脚本中获取/格式化时间戳 | 读写 RTC, 漂移校正 | 日常时区/NTP 管理 |

---

### 6.3 `Cron` vs `Systemd Timer` 深度对比

| 维度 | Cron | Systemd Timer |
|------|------|---------------|
| **配置方式** | 单行 `crontab` 条目 | 两个 Unit 文件 (`.timer` + `.service`) |
| **时间精度** | 最小 1 分钟 | 最小 1 秒 (`AccuracySec=1us` 可达微秒) |
| **错误日志** | 依赖邮件 (MAILTO) 或重定向 | `journalctl -u <name>.service` 统一管理 |
| **依赖管理** | 无法声明服务依赖 | 完整 `After=/Requires=/Wants=` 依赖链 |
| **唤醒系统** | 不支持 | `WakeSystem=true` 可从 suspend 唤醒 |
| **错过补执行** | 不补执行 | `Persistent=true` 开机后补执行 |
| **负载平衡** | 无 | `RandomizedDelaySec` 随机分散触发 |
| **用户级任务** | `crontab -e` | `systemctl --user` |
| **监控状态** | `grep CRON /var/log/syslog` | `systemctl list-timers` |
| **执行环境** | 继承 crond 的最小环境 | 完整 systemd Service 环境控制 |
| **条件过滤** | 不支持 | `ConditionPathExists=`, `OnlyIf=` 等 |
| **资源限制** | 不支持 | `MemoryLimit=`, `CPUQuota=` 等 |
| **移植性** | POSIX 标准, 普遍兼容 | 仅 systemd 系统 |
| **学习成本** | 低 | 中 (需了解 Unit 文件语法) |
| **适用场景** | 简单周期任务, 跨平台脚本 | 复杂依赖任务, 需日志/资源控制的场景 |

---

### 6.4 `shutdown` vs `poweroff` vs `halt` 底层 ACPI 状态差异

| 命令 | 等价 systemctl | ACPI 状态 | 内核行为 | 电源状态 |
|------|---------------|-----------|----------|----------|
| `shutdown -H` / `halt` | `systemctl halt` | S5 (Soft Off) → CPU Halt | 停止所有进程, 调用 `halt()` 系统调用, CPU 停止执行指令 | 主板可能保持通电 (ATX 5V Standby) |
| `shutdown -P` / `poweroff` | `systemctl poweroff` | S5 (Soft Off) | 停止所有进程, 发送 ACPI `_PTS(5)` 通知, 再发送 `_GTS(5)`, 最终写入 `/sys/power/state` = `off` | 完全断电 (ATX 关闭 12V/5V, 仅保留 5VSB) |
| `reboot` | `systemctl reboot` | S5 → S0 (Working) | 停止所有进程, 发送 ACPI 重置信号, 或调用 `reboot()` 系统调用 | 断电后立即重新上电 |
| `systemctl suspend` | - | S3 (Sleep) | 冻结进程, 保存 CPU 寄存器到内存, 关闭非必要电源域 | 内存保持供电, 其余组件断电 |
| `systemctl hibernate` | - | S4 (Hibernate) | 内存内容序列化写入 swap, 调用 `hibernate()` | 完全断电, 唤醒时从 swap 恢复 |
| `systemctl hybrid-sleep` | - | S3 + S4 预备 | 同时执行 S3 挂起和 S4 快照写入 | 内存供电 (快速唤醒), 磁盘有备份 (防掉电) |

---

## 7. 附录: 本章技术溯源归纳

### A.1 核心系统调用 (Core System Calls)

| 系统调用 | 原型 | 功能 | 相关命令 |
|----------|------|------|----------|
| `uname(2)` | `int uname(struct utsname *buf)` | 获取内核名称、版本、架构等 | `uname` |
| `sysinfo(2)` | `int sysinfo(struct sysinfo *info)` | 获取系统运行时间、内存使用、负载均值 | `uptime`, `free` |
| `clock_gettime(2)` | `int clock_gettime(clockid_t clk_id, struct timespec *tp)` | 获取指定时钟的时间 | `date`, `chronyc` |
| `clock_settime(2)` | `int clock_settime(clockid_t clk_id, const struct timespec *tp)` | 设置指定时钟的时间 | `date --set` |
| `settimeofday(2)` | `int settimeofday(const struct timeval *tv, const struct timezone *tz)` | 设置系统时间 (已被 `clock_settime` 取代) | `hwclock -s` |
| `adjtimex(2)` | `int adjtimex(struct timex *buf)` | 读取/调整内核时钟参数 (NTP slew 机制) | `chronyc`, `ntpd` |
| `reboot(2)` | `int reboot(int magic1, int magic2, int cmd, void *arg)` | 系统重启/关机 (magic 值防误触) | `reboot`, `shutdown` |
| `getpid(2)` | `pid_t getpid(void)` | 获取当前进程 PID | 各类工具内部使用 |

### A.2 ACPI 电源状态 (ACPI Power States S0~S5)

| 状态 | 名称 | 功耗 | 唤醒延迟 | 描述 |
|------|------|------|----------|------|
| **S0** | Working (工作) | 最高 | 0 | 系统完全运行, CPU 执行指令 |
| **S1** | Sleep (POS) | 高 | 极短 | CPU 停止执行但缓存保持, 内存刷新 |
| **S2** | Sleep | 中 | 短 | CPU 断电, 缓存内容丢失, 内存保持 |
| **S3** | Suspend to RAM (STR) | 低 | ~1s | 仅内存供电, CPU 和外设断电 (Linux `suspend`) |
| **S4** | Suspend to Disk (STD) | 极低 | ~30s | 内存内容保存到磁盘后完全断电 (Linux `hibernate`) |
| **S5** | Soft Off (软关机) | 极低 | ~30s | 系统关闭, 仅 5V Standby 供电 (支持远程唤醒) |
| **G3** | Mechanical Off | 0 | 长 | 完全断电 (拔掉电源) |

### A.3 关键路径速查 (Key Path Reference)

| 路径 | 类型 | 用途 |
|------|------|------|
| `/proc/cpuinfo` | 虚拟文件 | 逻辑 CPU 详细信息 |
| `/proc/meminfo` | 虚拟文件 | 内存使用统计 |
| `/proc/uptime` | 虚拟文件 | 系统运行时间和 CPU 空闲时间 |
| `/proc/loadavg` | 虚拟文件 | 系统负载均值 |
| `/proc/version` | 虚拟文件 | 内核版本和编译信息 |
| `/proc/cmdline` | 虚拟文件 | 内核启动参数 |
| `/proc/driver/rtc` | 虚拟文件 | RTC 驱动状态 |
| `/proc/swaps` | 虚拟文件 | 当前 swap 分区信息 |
| `/sys/class/dmi/id/` | sysfs | DMI/SMBIOS 信息 (部分无需 root) |
| `/sys/class/rtc/rtc0/` | sysfs | RTC 设备属性 |
| `/sys/power/state` | sysfs | 可写入电源状态控制接口 |
| `/sys/power/disk` | sysfs | hibernate 方式配置 |
| `/sys/devices/system/cpu/` | sysfs | CPU 拓扑、频率、热插拔 |
| `/sys/bus/pci/devices/` | sysfs | PCI 设备属性 |
| `/sys/bus/usb/devices/` | sysfs | USB 设备属性 |
| `/sys/firmware/dmi/tables/` | sysfs | 原始 SMBIOS 表 (root) |
| `/dev/rtc0` | 字符设备 | RTC 直接访问 |
| `/dev/mem` | 字符设备 | 物理内存访问 (受 STRICT_DEVMEM 限制) |
| `/etc/hostname` | 配置文件 | 静态主机名 |
| `/etc/machine-id` | 配置文件 | 系统唯一 128-bit UUID |
| `/etc/machine-info` | 配置文件 | Pretty Hostname, Chassis, Location |
| `/etc/localtime` | 符号链接 | 当前时区 (→ /usr/share/zoneinfo/) |
| `/etc/timezone` | 配置文件 | 时区名称字符串 |
| `/etc/adjtime` | 配置文件 | RTC 漂移系数 + UTC/LOCAL 标志 |
| `/etc/chrony/chrony.conf` | 配置文件 | chrony NTP 主配置 |
| `/etc/systemd/timesyncd.conf` | 配置文件 | systemd-timesyncd NTP 配置 |
| `/etc/crontab` | 配置文件 | 系统级 crontab |
| `/etc/cron.d/` | 目录 | 软件包 crontab 片段 |
| `/etc/cron.{hourly,daily,weekly,monthly}/` | 目录 | 周期执行脚本 |
| `/var/spool/cron/crontabs/` | 目录 | 用户个人 crontab |
| `/var/spool/cron/atjobs/` | 目录 | at 任务队列 |
| `/etc/cron.allow` / `/etc/cron.deny` | 配置文件 | cron 用户权限控制 |
| `/etc/at.allow` / `/etc/at.deny` | 配置文件 | at 用户权限控制 |
| `/lib/systemd/system/*.target` | Unit 文件 | 系统 Target 定义 |
| `/etc/systemd/system/*.timer` | Unit 文件 | 自定义 Timer |
| `/etc/systemd/system/default.target` | 符号链接 | 默认启动 Target |
| `/etc/systemd/sleep.conf` | 配置文件 | 休眠/挂起行为配置 |
| `/etc/inittab` | 配置文件 | SysVinit 配置 (Legacy, 现代系统不使用) |
| `/var/run/utmp` | 二进制文件 | 当前登录用户 (实时) |
| `/var/log/wtmp` | 二进制文件 | 历史登录记录 |
| `/var/log/btmp` | 二进制文件 | 失败登录记录 |
| `/var/log/lastlog` | 二进制文件 | 每用户最后登录记录 |
| `/etc/os-release` | 配置文件 | 发行版标识信息 |

---

### A.4 DMI 术语表 (DMI Terminology)

| 术语 | 全称 | 含义 |
|------|------|------|
| **UUID** | Universally Unique Identifier | 128-bit 全局唯一标识符, 格式为 `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`。系统 UUID 由主板固件写入 SMBIOS Type 1, 用于在大型环境中唯一标识一台物理机器。 |
| **SKU** | Stock Keeping Unit | 库存单位, 由 OEM 厂商定义, 用于区分同款产品的不同配置版本 (如内存大小、存储规格的差异)。存储于 SMBIOS Type 1 的 SKU Number 字段。 |
| **Asset Tag** | Asset Tag | 资产标签, 由企业 IT 管理员手动设置或通过 BIOS/固件工具写入, 用于资产管理系统中追踪设备。存储于 SMBIOS Type 2 (主板) 和 Type 3 (机箱) 中。 |
| **Serial Number** | Serial Number | 序列号, 由制造商在出厂时写入, 全球唯一。用于质保查询和设备追踪。存储于 Type 1/2/3/17 等多处。 |
| **FQDN** | Fully Qualified Domain Name | 完全限定域名, 如 `server01.prod.example.com`。包含主机名和完整 DNS 域名。 |
| **SMBIOS** | System Management BIOS | DMTF 定义的标准, 规定了 BIOS/UEFI 如何将硬件信息以结构化格式写入系统内存供操作系统读取。 |
| **DMI** | Desktop Management Interface | DMTF 早期制定的管理接口标准, SMBIOS 是其实现形式。现两个术语在语境中常混用。 |
| **IPMI** | Intelligent Platform Management Interface | 带外管理接口标准, 允许通过独立的 BMC (Baseboard Management Controller) 芯片远程管理服务器 (即使主操作系统崩溃)。DMI Type 38 记录 IPMI 信息。 |
| **POST** | Power-On Self-Test | 上电自检, BIOS/UEFI 在系统上电后执行的硬件初始化和自检过程, 期间完成 SMBIOS 表的写入。 |
| **ppm** | Parts Per Million | 百万分之一, 时钟精度单位。1 ppm 的晶振每天误差约 86.4 ms。 |
| **Stratum** | Stratum (NTP 层级) | NTP 时间服务器的层级指标。Stratum 1 直连原子钟/GPS, Stratum 2 同步自 Stratum 1, 以此类推。层级越低越精确。 |
| **TSC** | Time Stamp Counter | CPU 内置的高精度计数器 (x86 指令 `RDTSC`), 每个时钟周期递增, 是现代 Linux 系统时钟的主要驱动来源。 |
| **HPET** | High Precision Event Timer | 高精度事件定时器, 主板芯片组提供, 精度约 100 ns, 作为 TSC 不稳定时的备用时钟源。 |
