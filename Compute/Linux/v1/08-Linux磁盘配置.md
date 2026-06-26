# 1. 概览

Linux 里, 磁盘并不是“直接拿来存文件”这么简单。通常会先经过几个层次: 

1. **物理磁盘 / 虚拟磁盘**: 例如 `/dev/sda`、`/dev/nvme0n1`
2. **分区**: 例如 `/dev/sda1`、`/dev/sda2`
3. **文件系统**: 例如 ext4、xfs、btrfs
4. **挂载点**: 例如 `/`、`/home`、`/data`

Linux 把所有存储设备都组织到一棵统一的目录树中。你看见的 `/home`、`/var`、`/mnt/data`, 本质上都是把某个分区或磁盘“接入”到目录树里的结果。

---

# 2. Linux 文件系统基础

## 2.1 什么是文件系统

文件系统(Filesystem)决定了数据在磁盘上如何组织、存取、删除、恢复, 以及权限、日志、碎片管理等行为。

常见文件系统: 

- **ext4**: Linux 上最常见, 稳定、通用、兼容性好
- **XFS**: 适合大文件、高并发场景, 企业服务器常见
- **Btrfs**: 支持快照、子卷、压缩、校验和, 功能强但复杂度更高
- **F2FS**: 面向闪存设备优化, 常见于 SSD、eMMC
- **vfat / exFAT / NTFS**: 常用于 U 盘、移动硬盘、Windows 兼容场景

## 2.2 文件系统的核心作用

文件系统主要负责: 

- 把文件和目录映射到磁盘块
- 管理空闲空间
- 维护文件权限、所有者、时间戳
- 在崩溃时尽量减少数据损坏(日志型文件系统)
- 提高性能和可靠性

## 2.3 Linux 中常见目录用途

Linux 文件系统是“目录树”结构, 常见目录大致含义如下: 

- `/`: 根目录, 整个系统的起点
- `/boot`: 启动相关文件, 如内核、引导器配置
- `/home`: 普通用户的家目录
- `/root`: 超级用户 root 的家目录
- `/var`: 日志、缓存、邮件、队列等经常变化的数据
- `/tmp`: 临时文件
- `/usr`: 应用程序和共享库
- `/etc`: 系统配置文件
- `/mnt`、`/media`: 临时挂载点或可移动设备挂载点

---

# 3. 分区基础

## 3.1 什么是分区

分区是把一块磁盘划分成多个逻辑区域。每个分区可以单独格式化为不同文件系统, 也可以用于不同用途。

例如: 

- `/dev/sda1` 挂载为 `/boot`
- `/dev/sda2` 挂载为 `/`
- `/dev/sda3` 挂载为 `/home`

这样做的好处是: 

- 系统和用户数据分离, 便于维护
- 某个分区满了, 不一定影响整个系统
- 备份和恢复更灵活
- 重装系统时可保留 `/home`

## 3.2 MBR 和 GPT

分区表记录磁盘怎么分区。常见两种: 

- **MBR**: 老式方案, 兼容性好, 但限制较多
- **GPT**: 现代方案, 支持大容量磁盘、更多分区、结构更可靠

一般来说: 

- 老机器、旧系统可能见到 MBR
- 现代 Linux 系统一般推荐 GPT

## 3.3 主分区、扩展分区、逻辑分区

这是 MBR 时代的概念: 

- **主分区**: 直接可用
- **扩展分区**: 作为容器
- **逻辑分区**: 在扩展分区内部划分

GPT 下通常不再强调这些概念, 直接创建多个普通分区即可。

---

# 4. 查看磁盘、分区和文件系统

## 4.1 常用查看命令

```bash
# 显示块设备、分区、挂载点, 非常常用。
lsblk
```

```bash
# 查看磁盘和分区表信息。
sudo fdisk -l
```

```bash
# 查看已挂载文件系统的空间使用情况, 并显示文件系统类型。
df -hT
```

```bash
# 查看分区的 UUID、类型等信息。
blkid
```

```bash
# 查看当前所有挂载。
mount
```

## 4.2 示例解读

假设 `lsblk` 输出如下: 

```text
NAME   MAJ:MIN RM   SIZE RO TYPE MOUNTPOINTS
sda      8:0    0   500G  0 disk
├─sda1   8:1    0   1G    0 part /boot
├─sda2   8:2    0   100G  0 part /
└─sda3   8:3    0   399G  0 part /home
```

含义是: 

- `/dev/sda` 是一块 500G 磁盘
- `sda1` 挂载到 `/boot`
- `sda2` 挂载到根目录 `/`
- `sda3` 挂载到 `/home`

---

# 5. 创建分区和文件系统

> 注意: 下面操作会修改磁盘数据, 务必确认设备名, 避免误删。

## 5.1 使用 `fdisk` 创建分区

适合 MBR 或 GPT 下的基本分区管理。

```bash
sudo fdisk /dev/sdb
```

常见交互命令: 

- `p`: 查看分区表
- `n`: 新建分区
- `d`: 删除分区
- `t`: 修改分区类型
- `w`: 保存退出
- `q`: 不保存退出

## 5.2 使用 `parted` 创建分区

`parted` 更适合 GPT 和较大的磁盘。

```bash
sudo parted /dev/sdb
```

常见操作: 

```bash
mklabel gpt
mkpart primary ext4 1MiB 100%
print
quit
```

## 5.3 格式化文件系统

分区创建后, 需要格式化为文件系统。

格式化为 ext4: 

```bash
sudo mkfs.ext4 /dev/sdb1
```

格式化为 XFS: 

```bash
sudo mkfs.xfs /dev/sdb1
```

格式化为 FAT: 

```bash
sudo mkfs.vfat /dev/sdb1
```

## 5.4 为文件系统命名(可选)

可以给文件系统设置标签, 方便识别。

```bash
sudo e2label /dev/sdb1 data
```

或者在格式化时指定标签: 

```bash
sudo mkfs.ext4 -L data /dev/sdb1
```

---

# 6. 挂载与卸载

## 6.1 什么是挂载

挂载就是把某个分区或设备接到目录树中的某个目录上。挂载后, 这个目录就成为该文件系统的入口。

例如: 

```bash
sudo mount /dev/sdb1 /data
```

表示把 `/dev/sdb1` 挂载到 `/data`。

## 6.2 挂载前准备目录

挂载点目录必须存在: 

```bash
sudo mkdir -p /data
```

## 6.3 查看挂载效果

```bash
df -hT /data
mount | grep /data
```

## 6.4 卸载文件系统

```bash
sudo umount /data
```

也可以按设备卸载: 

```bash
sudo umount /dev/sdb1
```

如果提示设备忙, 可以先查看占用: 

```bash
sudo lsof +f -- /data
sudo fuser -vm /data
```

## 6.5 临时挂载与开机自动挂载

- `mount`: 临时挂载, 重启后失效
- `/etc/fstab`: 开机自动挂载配置

---

## 7. `/etc/fstab`: 自动挂载核心配置

`/etc/fstab` 决定系统启动时自动挂载哪些文件系统。

## 7.1 配置格式

每一行通常包含 6 列: 

```text
<设备> <挂载点> <文件系统类型> <挂载选项> <dump> <fsck>
```

例如: 

```bash
UUID=1234-5678 /data ext4 defaults 0 2
```

字段解释: 

- `UUID=1234-5678`: 用 UUID 指定设备, 稳定性比 `/dev/sdb1` 更好
- `/data`: 挂载点
- `ext4`: 文件系统类型
- `defaults`: 默认挂载选项
- `0`: 是否使用 dump 备份, 通常不用
- `2`: 开机是否用 fsck 检查, 根分区通常是 1, 其它分区常用 2

## 7.2 推荐使用 UUID

设备名 `/dev/sdb1` 可能因为硬盘顺序变化而变动, UUID 更稳定。

查看 UUID: 

```bash
blkid
```

## 7.3 常见挂载选项

- `defaults`: 默认选项
- `ro`: 只读
- `rw`: 读写
- `noatime`: 不更新访问时间, 减少写入
- `nosuid`: 禁止 suid 位生效
- `nodev`: 不解析设备文件
- `noexec`: 禁止直接执行该挂载点中的可执行文件

示例: 

```bash
UUID=1234-5678 /data ext4 defaults,noatime 0 2
```

## 7.4 测试 `/etc/fstab`

修改后, 务必先测试: 

```bash
sudo mount -a
```

如果没有报错, 说明配置基本正确。

---

## 8. 磁盘配额(Disk Quota)

磁盘配额用于限制用户或用户组在某个文件系统上能使用的空间和 inode 数量, 防止单个用户占满磁盘。

## 8.1 配额的作用

磁盘配额通常用于: 

- 多用户服务器
- 教学实验环境
- 共享存储
- 防止日志、缓存、临时文件无限增长

## 8.2 配额限制的对象

配额可以限制: 

- **块数/容量**: 文件占用多少空间
- **inode 数量**: 能创建多少个文件

inode 配额很重要, 因为大量小文件也会耗尽资源。

## 8.3 常见配额类型

- **用户配额**: 限制单个用户
- **组配额**: 限制某个用户组
- **项目配额**: 在某些文件系统中支持更细粒度的项目限制

## 8.4 启用配额前的准备

以 ext4 为例, 需要在 `/etc/fstab` 中为目标分区加入 quota 相关挂载参数。

示例: 

```bash
UUID=1234-5678 /home ext4 defaults,usrquota,grpquota 0 2
```

然后重新挂载: 

```bash
sudo mount -o remount /home
```

## 8.5 创建配额数据库

在很多发行版中, 会使用 `quotacheck` 创建并检查配额数据库。

```bash
sudo quotacheck -cum /home
sudo quotacheck -cgm /home
```

参数说明: 

- `-c`: 创建配额文件
- `-u`: 用户配额
- `-g`: 组配额
- `-m`: 在文件系统仍挂载的情况下检查(某些场景下使用)

然后启用配额: 

```bash
sudo quotaon /home
```

## 8.6 设置用户配额

使用: 

```bash
sudo edquota -u alice
```

会打开编辑器, 让你为用户 `alice` 设置软限制和硬限制。

典型含义: 

- **soft limit(软限制)**: 可以短时间超出, 通常有宽限期
- **hard limit(硬限制)**: 绝对上限, 不能超过

例如: 

```text
Disk quotas for user alice (uid 1001):
  Filesystem   blocks   soft   hard   inodes   soft   hard
  /dev/sda3    102400   200000 250000  1200     5000   6000
```

这表示: 

- 空间软限制 200000 blocks
- 空间硬限制 250000 blocks
- inode 软限制 5000
- inode 硬限制 6000

## 8.7 设置组配额

```bash
sudo edquota -g developers
```

## 8.8 查看配额使用情况

```bash
quota -u alice
quota -g developers
repquota /home
```

## 8.9 配额宽限期

软限制超过后, 一般会有宽限期。可查看或修改: 

```bash
sudo edquota -t
```

## 8.10 配额生效验证

确认: 

1. `/etc/fstab` 已加 `usrquota` / `grpquota`
2. 文件系统已重新挂载
3. 配额数据库已建立
4. `quotaon` 已启用
5. `repquota` 能查看到统计

---

# 9. 常见文件系统与挂载场景建议

## 9.1 根分区 `/`

建议放操作系统核心文件, 容量适中, 不要太小。

## 9.2 `/home`

建议单独分区, 方便用户数据隔离和系统重装。

## 9.3 `/var`

日志、缓存、数据库等变化大, 建议对高负载服务器单独分区。

## 9.4 `/boot`

有时单独分区, 便于引导兼容性, 尤其是特殊加密、RAID、老旧系统场景。

## 9.5 `/data`

业务数据常单独挂载到 `/data`, 便于扩容、迁移和备份。

---

# 10. 实战示例: 新增一块数据盘并挂载

假设新盘是 `/dev/sdb`, 目标挂载到 `/data`。

## 10.1 确认磁盘

```bash
lsblk
```

## 10.2 分区

使用 `fdisk`: 

```bash
sudo fdisk /dev/sdb
```

在交互界面中: 

- 输入 `n` 新建分区
- 回车接受默认起始扇区
- 回车接受默认结束扇区
- 输入 `w` 保存

## 10.3 格式化

```bash
sudo mkfs.ext4 /dev/sdb1
```

## 10.4 创建挂载点并挂载

```bash
sudo mkdir -p /data
sudo mount /dev/sdb1 /data
```

## 10.5 获取 UUID

```bash
blkid /dev/sdb1
```

## 10.6 配置开机自动挂载

编辑 `/etc/fstab`: 

```bash
sudo nano /etc/fstab
```

加入一行: 

```bash
UUID=你的UUID /data ext4 defaults,noatime 0 2
```

## 10.7 测试

```bash
sudo umount /data
sudo mount -a
```

如果没有报错, 说明配置成功。

---

# 11. 常见问题与排错

## 11.1 挂载失败: unknown filesystem type

可能原因: 

- 分区还没格式化
- 文件系统类型写错
- 内核不支持该文件系统

排查命令: 

```bash
blkid
lsblk -f
```

## 11.2 `mount` 提示设备忙

说明设备正在被进程使用。

排查: 

```bash
sudo lsof +f -- /mountpoint
sudo fuser -vm /mountpoint
```

## 11.3 `fstab` 写错导致无法启动

这是最常见的风险之一。建议: 

- 使用 UUID
- 先手动测试 `mount -a`
- 重要系统先备份 `/etc/fstab`

## 11.4 配额不生效

检查: 

- 是否在 `/etc/fstab` 中加入 `usrquota` / `grpquota`
- 是否执行了 `quotaon`
- 是否重新挂载了文件系统
- 是否在正确的文件系统上启用了配额

## 11.5 空间没满但无法写入

可能是 inode 用完了。查看: 

```bash
df -i
```

如果 inode 已满, 需要删除大量小文件或调整存储策略。

---

# 12. 最佳实践

- 生产环境优先使用 **UUID** 配置挂载
- 重要数据单独分区或单独挂载
- 修改 `/etc/fstab` 后先执行 `mount -a`
- 服务器上合理规划 `/var`、`/home`、`/data`
- 定期检查磁盘使用率、inode 使用率和配额状态
- 不要在不了解设备名的情况下直接对整块盘执行格式化命令

---

# 13. 常用命令速查

```bash
lsblk                  # 查看磁盘与分区
fdisk -l               # 查看分区表
blkid                  # 查看 UUID 和文件系统类型
df -hT                 # 查看磁盘使用情况
mount                  # 查看当前挂载
umount /mnt            # 卸载文件系统
mkfs.ext4 /dev/sdb1    # 格式化为 ext4
mkdir -p /data         # 创建挂载点
mount /dev/sdb1 /data  # 临时挂载
mount -a               # 测试 fstab
quotacheck -cum /home  # 检查并建立用户配额
quotaon /home          # 启用配额
repquota /home         # 查看配额报告
edquota -u user        # 编辑用户配额
```

---

# 14. 总结

Linux 的存储管理可以概括为三件事: 

1. **分区**: 把磁盘划分成可管理的逻辑区域
2. **挂载**: 把分区接入目录树, 供系统使用
3. **配额**: 限制用户或组对磁盘空间和文件数量的占用

理解这三部分后, 你就能更好地完成磁盘规划、系统部署、数据隔离和服务器维护。

---

如果你需要, 我还可以把这份内容继续整理成: 

- **适合直接交作业的简洁版**
- **适合服务器运维的实战版**
- **带命令示例和图解的增强版**

