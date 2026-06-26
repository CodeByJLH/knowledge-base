# 第十四章: 强制访问控制 (MAC)、安全上下文与 SELinux 深度防御

---

## 目录

1. [安全模型底层原理](#1-安全模型底层原理)
2. [状态感知与动态切换](#2-状态感知与动态切换)
3. [安全上下文深度操纵](#3-安全上下文深度操纵)
4. [策略持久化与上下文修复](#4-策略持久化与上下文修复)
5. [布尔值与功能微调](#5-布尔值与功能微调)
6. [审计日志与排障分析](#6-审计日志与排障分析)
7. [网络端口安全](#7-网络端口安全)
8. [多维度对比表格](#8-多维度对比表格)
9. [附录: 技术溯源归纳](#9-附录-技术溯源归纳)

---

## 1. 安全模型底层原理

### 1.1 DAC 与 MAC 的本质区别

**自主访问控制 (DAC, Discretionary Access Control)** 是传统 Unix/Linux 的权限模型。
其核心逻辑是: 资源的所有者 (Owner) 自主决定其他主体对该资源的访问权限。
这意味着一个拥有 `root` 权限或文件 owner 身份的进程, 可以任意修改权限、绕过访问限制。

**强制访问控制 (MAC, Mandatory Access Control)** 的决策权被移交给系统级的集中策略 (Policy)。
任何主体 (包括 `root`) 都无法绕过 MAC 策略的裁决。
MAC 在 DAC 之后被内核评估: 即便 DAC 允许了一次访问, MAC 仍可拒绝它。

```
[进程发起系统调用]
       |
       v
  [DAC 检查] --- 拒绝 ---> [EACCES, 结束]
       |
     允许
       |
       v
  [MAC 检查 (SELinux AVC)] --- 拒绝 ---> [EACCES + AVC 审计日志, 结束]
       |
     允许
       |
       v
  [系统调用执行]
```

| 维度 | DAC | MAC (SELinux) |
|---|---|---|
| 决策主体 | 资源所有者 | 集中化安全策略 |
| root 权限影响 | root 可绕过 | root 受策略约束 |
| 适用场景 | 通用多用户环境 | 高安全等级服务隔离 |
| 策略修改者 | 文件所有者 | 系统管理员 (Policy Admin) |

### 1.2 主体、客体与策略的三元组关系

SELinux 的访问决策由三个核心实体构成:

- **主体 (Subject)**: 发起访问请求的实体, 通常是进程 (Process)。每个进程都有一个安全上下文 (Security Context), 其核心是 **类型 (Type)**, 也称为 **域 (Domain)**。
- **客体 (Object)**: 被访问的资源, 包括文件、目录、套接字、端口等。每个客体同样拥有一个安全上下文, 其核心是 **类型 (Type)**。
- **策略 (Policy)**: 一组规则的集合, 以 `allow <subject_domain> <object_type>:<object_class> { <permissions> };` 的形式定义, 明确声明哪些域可以对哪些类型的客体执行哪些操作。

```
主体 (Subject)                策略规则 (Policy Rule)               客体 (Object)
[httpd_t 域的进程]  ---访问--->  allow httpd_t httpd_sys_content_t:file { read open };  ---作用于--->  [httpd_sys_content_t 类型的文件]
```

**访问向量缓存 (AVC, Access Vector Cache)**: 为避免每次系统调用都重新查询策略库, 内核维护一个 AVC 来缓存最近的访问决策 (允许/拒绝)。这是 SELinux 性能的关键优化机制。

### 1.3 深度思考: SELinux Relabeling 的底层机制 (xattr)

SELinux 安全上下文存储在文件系统的 **扩展属性 (xattr, Extended Attributes)** 中, 具体的命名空间为 `security.selinux`。

```bash
# 直接读取文件的 xattr 安全上下文 (无需 SELinux 工具)
getfattr -n security.selinux /var/www/html/index.html
# 输出示例: security.selinux="system_u:object_r:httpd_sys_content_t:s0"

# 验证文件系统是否挂载了 xattr 支持 (ext4/xfs/btrfs 默认支持)
tune2fs -l /dev/sda1 | grep "Default mount options"
```

**全局 Relabeling (重打标签)** 的触发与执行逻辑:
1. 系统检测到 `/.autorelabel` 文件存在。
2. 在 systemd 的 `local-fs.target` 之前, `selinux-autorelabel-mark.service` 触发。
3. `fixfiles -f relabel /` 遍历整个文件系统, 依据 `/etc/selinux/<SELINUXTYPE>/contexts/files/file_contexts` 策略数据库, 通过 `setxattr()` 系统调用逐一重写每个文件的 `security.selinux` xattr 值。
4. 完成后删除 `/.autorelabel` 并重启系统。

> **为何需要 Relabeling**: 当从 `disabled` 模式切换到 `enforcing` 时, 磁盘上的文件在禁用期间完全没有 xattr 安全标签。此时必须执行全局 Relabeling, 否则 SELinux 无法为任何客体做出有意义的访问决策。

### 1.4 多级安全 (MLS) 与多类别安全 (MCS) 模型

#### MLS (Multi-Level Security)

MLS 源自 Bell-LaPadula 模型, 其核心是 **分级保密 (Sensitivity Level)**。
安全级别使用 `s0` ~ `s15` 表示 (s0 最低, s15 最高)。

核心规则:
- **No Read Up**: 低级别主体不可读取高级别客体。
- **No Write Down**: 高级别主体不可写入低级别客体 (防止信息降级泄露)。

#### MCS (Multi-Category Security)

MCS 是 MLS 的一种简化实现, 广泛用于 RHEL/CentOS 的 `targeted` 策略中 (尤其是容器隔离)。
它不使用分层级别, 而是使用 **类别 (Category)** 标签 `c0` ~ `c1023`。

**应用场景**: OpenShift/Podman 为每个容器分配唯一的随机 MCS 标签对 (如 `s0:c123,c456`), 从而保证即便两个容器运行相同的进程类型 (如 `container_t`), 它们也无法互相访问对方的文件系统挂载点。

```bash
# 查看容器进程的 MCS 标签 (需要 podman/docker)
ps -eZ | grep container
# 示例输出: system_u:system_r:container_t:s0:c234,c891  /usr/bin/python3
```

**为何 MLS/MCS 比单纯的 TE (类型强制) 更安全**:

类型强制 (TE, Type Enforcement) 通过域和类型的组合实现进程隔离。但是, 两个运行于同一域 (如 `httpd_t`) 的进程天然共享同等的访问权限。MCS 在 TE 之上增加了一个正交的隔离维度: 即便两个进程属于同一类型, 只要它们的 MCS 类别标签不匹配, SELinux 就会拒绝跨类别的访问。这在多租户、容器化场景中至关重要。

---

## 2. 状态感知与动态切换

### 2.1 配置文件溯源: `/etc/selinux/config`

这是 SELinux 的主配置文件, 在系统启动时由 `init` 进程读取, 决定 SELinux 的初始运行状态。

```bash
# /etc/selinux/config 完整注解
cat /etc/selinux/config
```

```bash
# 该文件控制系统下次启动时 SELinux 的状态
# SELINUX= 可以取以下三个值:
#   enforcing  - SELinux 安全策略被强制执行, 拒绝非授权访问并记录日志
#   permissive - SELinux 仅记录日志, 但不实际拒绝任何访问 (调试模式)
#   disabled   - SELinux 完全关闭, 内核不加载策略 (需要重启生效, 且需 Relabeling)
SELINUX=enforcing

# SELINUXTYPE= 指定要加载的策略集:
#   targeted   - 仅保护特定的网络服务进程 (httpd, sshd 等), 其他进程运行在 unconfined_t
#   minimum    - targeted 的最小化版本, 仅保护极少数进程
#   mls        - 完整的多级安全策略, 保护所有进程, 复杂度极高
SELINUXTYPE=targeted
```

**策略文件存储路径**:

```bash
# 查看当前加载的策略类型对应的目录结构
ls -la /etc/selinux/targeted/
# contexts/   - 进程、文件、用户的上下文映射规则
# policy/     - 编译后的二进制策略文件 (policy.33 等)
# seusers     - Linux 用户到 SELinux 用户的映射

# 文件上下文规则数据库 (restorecon 的依据)
ls /etc/selinux/targeted/contexts/files/
# file_contexts          - 主规则文件
# file_contexts.bin      - 二进制加速版本
# file_contexts.homedirs - 用户家目录专用规则
# file_contexts.local    - semanage fcontext -a 写入此处的自定义规则
```

**内核接口路径 `/sys/fs/selinux/`**:

```bash
# SELinux 的 securityfs 挂载点, 直接反映内核中的 SELinux 运行时状态
ls /sys/fs/selinux/
# enforce    - 当前强制状态 (1=enforcing, 0=permissive)
# status     - 详细状态结构体
# policy     - 当前加载的二进制策略
# avc/       - AVC 缓存统计目录

# 直接读取内核强制状态 (不经过任何工具)
cat /sys/fs/selinux/enforce
# 输出: 1

# 查看 AVC 缓存命中统计
cat /sys/fs/selinux/avc/cache_stats
```

**策略模块存储路径 `/var/lib/selinux/`**:

```bash
ls /var/lib/selinux/targeted/
# active/    - 当前激活的策略模块 (.pp 文件)
# tmp/       - 策略编译临时目录
# modules/   - semodule 管理的已安装模块

ls /var/lib/selinux/targeted/active/modules/
# 每个目录对应一个已安装的策略模块
```

### 2.2 `sestatus` - 状态检阅

```bash
# 语法: sestatus [-v] [-b]

# 基本状态查看
sestatus
# 输出示例:
# SELinux status:                 enabled
# SELinuxfs mount:                /sys/fs/selinux
# SELinux mount point:            /sys/fs/selinux
# Loaded policy name:             targeted
# Current mode:                   enforcing
# Mode from config file:          enforcing
# Policy MLS status:              enabled
# Policy deny_unknown status:     allowed
# Memory protection checking:     actual (secure)
# Max kernel policy version:      33

# -v: 详细模式, 同时显示关键文件和进程的安全上下文
sestatus -v
# 输出示例 (额外显示):
# Process contexts:
# Current context:                unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
# Init context:                   system_u:system_r:init_t:s0
# /sbin/agetty                    system_u:system_r:getty_t:s0
#
# File contexts:
# Controlling terminal:           unconfined_u:object_r:user_devpts_t:s0
# /etc/passwd                     system_u:object_r:passwd_file_t:s0
# /etc/shadow                     system_u:object_r:shadow_t:s0
# /bin/bash                       system_u:object_r:shell_exec_t:s0

# -b: 列出所有布尔值及其当前状态
sestatus -b | head -20
```

### 2.3 `selinuxenabled` - 脚本检测

```bash
# 语法: selinuxenabled
# 无输出, 通过退出码 (Exit Code) 传递结果: 0=已启用, 1=未启用
# 设计用于 shell 脚本的条件判断

# 在 Shell 脚本中的标准用法
if selinuxenabled; then
    echo "SELinux 已启用, 执行标签修复..."
    restorecon -Rv /var/www/html/
else
    echo "SELinux 未启用, 跳过上下文操作。"
fi
```

### 2.4 `setenforce` - 模式动态切换

```bash
# 语法: setenforce <Enforcing|Permissive|1|0>
# 注意: 此命令仅修改运行时状态, 不修改 /etc/selinux/config
# 系统重启后将恢复为配置文件中的状态

# 切换到 Permissive 模式 (调试时常用, 不拒绝操作但继续记录日志)
setenforce 0
# 或
setenforce Permissive

# 切换回 Enforcing 模式
setenforce 1
# 或
setenforce Enforcing

# 验证当前运行时模式
getenforce
# 输出: Enforcing / Permissive
```

> **为何 `setenforce` 无法在 `disabled` 状态下使用**:
> `disabled` 状态意味着 SELinux 内核模块在启动时未被加载, `/sys/fs/selinux` 没有挂载, `securityfs` 不存在。`setenforce` 通过写入 `/sys/fs/selinux/enforce` 来改变状态, 若该文件系统不存在, 命令将以 `Could not set enforcing status: Permission denied` 或类似错误退出。从 `disabled` 切换需要修改 `/etc/selinux/config` 并重启系统, 且必须执行 Relabeling。

### 2.5 `avcstat` - AVC 缓存统计

```bash
# 语法: avcstat [-c] [interval]

# 显示当前 AVC 缓存快照统计
avcstat
# 输出示例:
# lookups  hits  misses  allocs  reclaims  frees
# 1234567  1234500  67   67      12        55

# -c: 清零累计统计后显示 (相当于从当前时刻开始计数)
avcstat -c

# 每 2 秒持续刷新一次, 用于实时观察拒绝请求频率
avcstat 2
# 高 misses 数量意味着大量新的访问决策请求, 可能预示策略配置问题
```

---

## 3. 安全上下文深度操纵

### 3.1 安全上下文四元组深度解析

SELinux 安全上下文的完整格式为:

```
user:role:type:level
```

| 字段 | 含义 | 示例值 | 说明 |
|---|---|---|---|
| user | SELinux 用户 | `system_u`, `unconfined_u` | 不是 Linux 用户名, 是 SELinux 策略中定义的身份 |
| role | 角色 | `system_r`, `object_r`, `unconfined_r` | 文件客体几乎总是 `object_r`; 进程使用 `system_r` 或 `unconfined_r` |
| type | 类型/域 | `httpd_t`, `httpd_sys_content_t` | **核心字段**, TE 策略的基础; 进程的类型称为"域 (Domain)" |
| level | MLS/MCS 级别 | `s0`, `s0:c123,c456` | MLS 级别或 MCS 类别标签; targeted 策略下通常为 `s0` |

### 3.2 查看安全上下文标签

```bash
# --- 文件与目录 ---
# ls -Z: 查看文件/目录的 SELinux 上下文
ls -Z /var/www/html/
# system_u:object_r:httpd_sys_content_t:s0 index.html

ls -Zd /etc/
# system_u:object_r:etc_t:s0 /etc/

# --- 进程 ---
# ps -eZ: 查看所有进程的 SELinux 上下文
ps -eZ | grep httpd
# system_u:system_r:httpd_t:s0  1234 ?  00:00:01 httpd

# 查看当前 shell 进程的上下文
ps -Z -p $$

# --- 当前用户身份 ---
# id -Z: 查看当前登录用户的 SELinux 上下文
id -Z
# unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023

# --- 网络套接字 ---
# netstat -anZ 或 ss -anZ: 查看网络连接的 SELinux 上下文
# 注意: 较新的系统推荐使用 ss
ss -anpZ | grep httpd
# LISTEN  0  128  0.0.0.0:80  *  users:(("httpd",pid=1234,fd=4)) system_u:system_r:httpd_t:s0
```

### 3.3 `chcon` - 临时修改文件上下文

```bash
# 语法: chcon [OPTION]... CONTEXT FILE...
#        chcon [OPTION]... [-u USER] [-r ROLE] [-l RANGE] [-t TYPE] FILE...
#        chcon [OPTION]... --reference=RFILE FILE...

# --- 修改单一字段 ---

# -t: 仅修改类型 (最常用场景)
chcon -t httpd_sys_content_t /srv/myapp/index.html
# 将文件类型改为 httpd 可读的内容类型

# -u: 仅修改 SELinux 用户
chcon -u system_u /srv/myapp/index.html

# -r: 仅修改角色
chcon -r object_r /srv/myapp/index.html

# --- 修改完整上下文 ---
chcon system_u:object_r:httpd_sys_content_t:s0 /srv/myapp/index.html

# --- 递归修改目录 ---
# -R: 递归处理目录下所有文件和子目录
chcon -R -t httpd_sys_content_t /srv/myapp/

# --- --reference: 复制参考文件的完整上下文 (快速同步标签) ---
# 将 /srv/myapp/new_file.html 的上下文设置为与 /var/www/html/index.html 完全一致
chcon --reference=/var/www/html/index.html /srv/myapp/new_file.html

# 验证修改结果
ls -Z /srv/myapp/new_file.html
# system_u:object_r:httpd_sys_content_t:s0 /srv/myapp/new_file.html
```

> **重要警告**: `chcon` 的修改是**临时的**。执行 `restorecon` 或系统全局 Relabeling 后, `chcon` 的修改将被策略数据库中的规则覆盖。若需要永久生效, 必须使用 `semanage fcontext`。

### 3.4 `runcon` - 以指定上下文运行命令

```bash
# 语法: runcon CONTEXT COMMAND [ARGS...]
#        runcon [-c] [-u USER] [-r ROLE] [-t TYPE] [-l RANGE] COMMAND [ARGS...]

# 以完整的指定上下文运行命令
runcon system_u:system_r:httpd_t:s0 /usr/sbin/httpd -t
# 以 httpd_t 域测试 httpd 的配置文件解析是否会被 SELinux 拒绝

# 仅替换类型字段, 其余继承当前上下文
runcon -t httpd_t /usr/bin/curl http://localhost/
# 模拟 httpd 进程发起网络连接, 验证 httpd_t 域下网络访问是否被策略允许

# 在测试新策略时的核心工作流:
# 1. 编写新策略模块
# 2. 使用 runcon 以目标域运行应用程序
# 3. 观察 /var/log/audit/audit.log 中是否仍有 AVC 拒绝记录
# 4. 确认无误后, 加载策略模块

# 注意: runcon 需要 CAP_MAC_ADMIN 或相应的 SELinux 策略允许才能切换到其他域
# 在 unconfined_t 域下通常可以执行
```

---

## 4. 策略持久化与上下文修复

### 4.1 `semanage fcontext` - 持久化文件上下文策略

`semanage` (SELinux Policy Management) 用于修改策略存储 (Policy Store), 其修改持久化写入 `/etc/selinux/targeted/contexts/files/file_contexts.local`。这是 `chcon` 与 `semanage fcontext` 的根本区别:

| 工具 | 存储位置 | 重启后存续 | `restorecon` 后存续 |
|---|---|---|---|
| `chcon` | 文件 xattr (直接修改磁盘标签) | 是 (直到 relabeling) | **否** (被策略库覆盖) |
| `semanage fcontext` | `/etc/selinux/.../file_contexts.local` | **是** | **是** (策略库的一部分) |

```bash
# 语法: semanage fcontext [-a|-d|-m|-l|-D|-C] [选项] [目标]

# --- 添加新的文件上下文规则 ---
# -a: 添加 (add)
# -t: 指定类型
# 路径使用扩展正则表达式 (ERE), (/.*)? 表示匹配目录本身及其所有递归内容
semanage fcontext -a -t httpd_sys_content_t "/srv/myapp(/.*)?"
# 将 /srv/myapp/ 及其所有子文件/目录注册为 httpd 可访问的内容类型

# 为带有 home 目录的用户 web 目录添加规则
semanage fcontext -a -t httpd_sys_content_t "/home/[^/]+/public_html(/.*)?"

# 添加完整上下文 (包含用户和角色)
semanage fcontext -a -f f -u system_u -r object_r -t sshd_key_t "/etc/ssh/ssh_host_.*_key"
# -f f: 仅匹配普通文件 (f=file, d=directory, l=symlink, p=pipe, s=socket, b=block, c=char, a=all)

# --- 列出所有文件上下文规则 ---
# -l: 列出 (list)
semanage fcontext -l | head -30
# 仅列出本地自定义规则 (非系统默认)
semanage fcontext -l -C
# -C: 仅显示本地 (Customized) 规则, 即通过 semanage 添加的规则

# --- 修改已有规则 ---
# -m: 修改 (modify)
semanage fcontext -m -t httpd_sys_rw_content_t "/srv/myapp/uploads(/.*)?"

# --- 删除规则 ---
# -d: 删除 (delete)
semanage fcontext -d "/srv/myapp(/.*)?"

# --- 完整工作流 (添加规则后必须执行 restorecon 使其生效) ---
semanage fcontext -a -t httpd_sys_content_t "/srv/newapp(/.*)?"
restorecon -Rv /srv/newapp/
# restorecon 读取策略数据库 (包含 file_contexts.local), 将规则实际写入文件 xattr
```

### 4.2 `restorecon` - 上下文同步修复

```bash
# 语法: restorecon [-F] [-R] [-n] [-p] [-v] [-e EXCLUDE] PATH...

# 将单个文件的上下文恢复为策略数据库中定义的值
restorecon /var/www/html/index.html

# -R: 递归处理目录 (Recursive)
# -v: 详细输出, 显示每一个被修改的文件 (verbose)
restorecon -Rv /var/www/html/
# 输出示例:
# Relabeled /var/www/html/index.html from unconfined_u:object_r:default_t:s0 to system_u:object_r:httpd_sys_content_t:s0

# -F: 强制重新标记所有文件, 即使上下文看起来已正确 (Force)
# 通常在更新策略后使用, 确保所有文件标签与新策略一致
restorecon -FRv /var/www/html/

# -n: 空运行 (dry-run), 不实际修改, 只显示将要进行的更改
restorecon -Rvn /var/www/html/

# -e: 排除指定目录 (exclude)
restorecon -Rv -e /proc -e /sys /

# -p: 显示进度条 (对大型目录有用)
restorecon -RFvp /home/
```

### 4.3 `fixfiles` - 文件系统级别重打标签

```bash
# 语法: fixfiles [-v] [-F] {check|restore|relabel|verify} [FILESYSTEM | PATH...]
# 注意: fixfiles 是对 restorecon 的高级封装, 适用于全系统级操作

# check: 检查但不修复 (类似 restorecon -n)
fixfiles check

# restore: 恢复文件上下文 (等同于 restorecon -R /)
fixfiles restore

# relabel: 强制对整个文件系统重打标签
# 警告: 这是高耗时操作, 在生产系统上需要计划停机窗口
fixfiles -F relabel

# 对指定路径重打标签
fixfiles relabel /srv/myapp/

# verify: 验证文件上下文是否与策略一致, 列出不匹配项
fixfiles verify /etc/
```

### 4.4 `autorelabel` 机制 - 系统启动时的全局标签修复

```bash
# 手动触发系统下次启动时的全局 Relabeling
# 方法 1: 创建 /.autorelabel 标志文件
touch /.autorelabel
# 系统在下次启动的 local-fs.target 阶段检测到此文件后:
# 1. 调用 fixfiles -f relabel / 重新标记整个文件系统
# 2. 删除 /.autorelabel 文件
# 3. 重新启动系统

# 方法 2: 通过 grub 内核参数 (单次启动, 适用于故障修复)
# 在 GRUB 启动菜单编辑内核命令行, 追加:
# enforcing=0 autorelabel=1
# 这会以 Permissive 模式启动并自动触发 relabeling

# 常见触发场景:
# - 从 disabled 切换到 enforcing
# - 大规模更新 SELinux 策略包后
# - 从备份恢复大量文件后
```

---

## 5. 布尔值与功能微调

SELinux 布尔值 (Boolean) 是策略中预定义的开关, 允许管理员在不重新编译策略的情况下调整 SELinux 行为。

### 5.1 `getsebool` - 查询布尔值

```bash
# 语法: getsebool [-a] [boolean_name]

# 列出所有布尔值及其当前状态
getsebool -a
# 输出示例:
# abrt_anon_write --> off
# httpd_can_network_connect --> off
# httpd_can_network_connect_db --> off
# httpd_enable_cgi --> on

# 查看指定布尔值的状态
getsebool httpd_can_network_connect
# httpd_can_network_connect --> off

# 查看多个布尔值
getsebool httpd_can_network_connect httpd_can_network_connect_db
```

### 5.2 `setsebool` - 设置布尔值

```bash
# 语法: setsebool [-P] boolean_name {on|off|true|false|1|0}
#        setsebool [-P] boolean_name=value ...

# 临时开启 (仅当前运行时, 重启后失效)
setsebool httpd_can_network_connect on

# -P: 持久化 (Persistent), 修改写入磁盘策略存储, 重启后依然有效
setsebool -P httpd_can_network_connect on
# 此命令将修改 /etc/selinux/targeted/booleans.subs_dist 或策略数据库

# 同时设置多个布尔值 (持久化)
setsebool -P httpd_can_network_connect=on httpd_can_network_connect_db=on

# 关闭布尔值 (持久化)
setsebool -P httpd_can_network_connect off

# 验证修改
getsebool httpd_can_network_connect
# httpd_can_network_connect --> on
```

### 5.3 `semanage boolean` - 带描述的布尔值查询

```bash
# 语法: semanage boolean [-l] [-C] [-D]

# 列出所有布尔值、当前状态、默认状态及人类可读描述
semanage boolean -l
# 输出示例 (列: SELinux boolean, State, Default, Description):
# httpd_can_network_connect     (off , off)  Allow httpd to can network connect
# httpd_can_network_connect_db  (off , off)  Allow httpd to can network connect db
# httpd_enable_cgi              (on  , on )  Allow httpd to enable cgi

# 仅列出被本地修改过的布尔值 (与默认值不同的)
semanage boolean -l -C

# 搜索特定关键词相关的布尔值
semanage boolean -l | grep httpd

# 常用布尔值速查:
# httpd_can_network_connect      - 允许 httpd 发起出站 TCP 连接
# httpd_can_network_connect_db   - 允许 httpd 连接数据库端口
# httpd_use_nfs                  - 允许 httpd 访问 NFS 挂载的文件
# httpd_read_user_content        - 允许 httpd 读取用户家目录内容
# samba_enable_home_dirs         - 允许 Samba 共享用户家目录
# allow_user_mysql_connect       - 允许普通用户连接 MySQL
```

---

## 6. 审计日志与排障分析

### 6.1 AVC 日志解析: `/var/log/audit/audit.log`

当 SELinux 拒绝一次访问时, `auditd` 会向 `/var/log/audit/audit.log` 写入一条 `type=AVC` 记录。

**典型 AVC 拒绝日志示例**:

```
type=AVC msg=audit(1718000000.123:456): avc:  denied  { read } for  pid=1234 comm="httpd" name="index.html" dev="sda1" ino=5678 scontext=system_u:system_r:httpd_t:s0 tcontext=unconfined_u:object_r:user_home_t:s0 tclass=file permissive=0
```

**字段解析**:

| 字段 | 值 | 含义 |
|---|---|---|
| `avc:` | `denied` | 访问被拒绝 (也可能是 `granted`) |
| `{ read }` | `read` | 被拒绝的具体权限动作 |
| `pid` | `1234` | 发起请求的进程 PID |
| `comm` | `"httpd"` | 发起请求的进程名 |
| `name` | `"index.html"` | 被访问的客体文件名 |
| `scontext` | `system_u:system_r:httpd_t:s0` | **主体 (Subject)** 安全上下文 (发起进程) |
| `tcontext` | `unconfined_u:object_r:user_home_t:s0` | **目标 (Target)** 安全上下文 (被访问客体) |
| `tclass` | `file` | 客体类别 (file, dir, tcp_socket, process 等) |
| `permissive` | `0` | 0=enforcing 模式下被拒绝; 1=permissive 模式下仅记录 |

```bash
# 实时监控 AVC 拒绝日志
tail -f /var/log/audit/audit.log | grep "avc:  denied"

# 统计各类拒绝的频率
grep "avc:  denied" /var/log/audit/audit.log | awk '{print $NF}' | sort | uniq -c | sort -rn

# ausearch: 使用 audit 工具搜索特定类型的日志
ausearch -m AVC -ts recent        # 最近 10 分钟的 AVC 事件
ausearch -m AVC -ts today         # 今天的所有 AVC 事件
ausearch -m AVC -c httpd          # 与 httpd 进程相关的 AVC 事件
ausearch -m AVC --success no      # 所有被拒绝的事件
```

### 6.2 `audit2why` - 拒绝原因精准定位

```bash
# 语法: audit2why [-a] [-i INPUT_FILE]

# 从标准输入读取 AVC 日志并解释原因
grep "avc:  denied" /var/log/audit/audit.log | audit2why
# 输出示例:
# type=AVC ...
# Was caused by:
#   Missing type enforcement (TE) allow rule.
#   You can use audit2allow to generate a loadable module to allow this access.

# -a: 自动读取 /var/log/audit/audit.log 中的全部 AVC 记录
audit2why -a

# 当原因是缺少布尔值时, audit2why 会提示:
# Was caused by:
#   The boolean httpd_can_network_connect was set incorrectly.
#   Description: Allow httpd to make network connections
#   Allow access by executing:
#   # setsebool -P httpd_can_network_connect 1
```

### 6.3 `sealert` - 综合分析与修复建议

```bash
# 语法: sealert [-a LOGFILE] [-l ID] [-s LEVEL]
# 注意: sealert 属于 setroubleshoot-server 包
# 安装: dnf install setroubleshoot-server

# 分析整个审计日志并输出结构化的修复建议报告
sealert -a /var/log/audit/audit.log
# 输出示例:
# SELinux is preventing httpd from read access on the file /srv/myapp/index.html.
# *****  Plugin restorecon (99.5 confidence) suggests  **********************
# If you want to fix the label.
# /srv/myapp/index.html default label should be httpd_sys_content_t.
# Then you can run restorecon.
# Do: restorecon -v /srv/myapp/index.html

# 通过 dbus 实时监控 SELinux 告警 (需要 setroubleshootd 服务运行)
# systemctl enable --now setroubleshootd
sealert -l "*"   # 列出所有告警
```

### 6.4 `audit2allow` - 构建自定义策略模块

```bash
# 语法: audit2allow [-a] [-i INPUT] [-M MODULE_NAME] [-l] [-R]

# 步骤 1: 从日志生成人类可读的 TE 规则 (预览)
grep "avc:  denied" /var/log/audit/audit.log | audit2allow
# 输出示例:
# #============= httpd_t ==============
# allow httpd_t user_home_t:file { read open };

# 步骤 2: -a 读取所有日志, -M 指定模块名称, 生成 .te 和 .pp 文件
audit2allow -a -M myhttpd_local
# 生成文件:
# myhttpd_local.te  - 人类可读的类型强制规则文件 (可手动审查和编辑)
# myhttpd_local.pp  - 编译后的二进制策略包 (Policy Package)

# 步骤 3: 检查 .te 文件内容 (安全审查, 避免创建过于宽松的规则)
cat myhttpd_local.te

# 步骤 4: 手动编译 .te 到 .pp (如果手动修改了 .te 文件)
checkmodule -M -m -o myhttpd_local.mod myhttpd_local.te   # 编译为 .mod
semodule_package -o myhttpd_local.pp -m myhttpd_local.mod  # 打包为 .pp

# 从指定输入文件生成模块 (不使用 -a)
ausearch -m AVC -ts today | audit2allow -M myhttpd_today

# -R: 尝试推荐使用已有的布尔值, 而非生成新规则 (推荐优先使用)
ausearch -m AVC | audit2allow -R
```

### 6.5 `semodule` - 策略模块管理

```bash
# 语法: semodule [-i|-r|-l|-d|-e|-R|-B] [MODULE...]

# -i: 安装/更新策略模块
semodule -i myhttpd_local.pp
# 安装后立即生效, 无需重启

# -l: 列出所有已安装的策略模块
semodule -l
semodule -l | grep myhttpd   # 过滤自定义模块

# -r: 移除指定模块
semodule -r myhttpd_local

# -d: 禁用模块 (不卸载, 但使其不生效)
semodule -d myhttpd_local

# -e: 重新启用被禁用的模块
semodule -e myhttpd_local

# -R: 重新加载当前所有模块 (策略更新后使用)
semodule -R

# -B: 重新构建并重新加载策略 (全量操作, 耗时较长)
semodule -B
```

---

## 7. 网络端口安全

### 7.1 `semanage port` - 端口标签管理

SELinux 对网络端口也进行类型标记。守护进程只能绑定到其策略允许的端口类型上。

```bash
# 语法: semanage port [-a|-d|-m|-l|-C] [-t TYPE] [-p PROTOCOL] PORTNUMBER[-PORTNUMBER]

# 列出所有已定义的端口标签
semanage port -l
# 输出示例:
# SELinux Port Type         Proto    Port Number
# http_port_t               tcp      80, 81, 443, 488, 8008, 8009, 8443, 9000
# ssh_port_t                tcp      22

# 仅列出本地自定义的端口规则
semanage port -l -C

# --- 添加非标准端口 ---
# 允许 httpd 监听 TCP 8081 端口
semanage port -a -t http_port_t -p tcp 8081
# -a: 添加 (add)
# -t: 类型
# -p: 协议 (tcp 或 udp)

# 允许 sshd 监听非标准端口 2222
semanage port -a -t ssh_port_t -p tcp 2222

# 为自定义应用添加 UDP 端口
semanage port -a -t dns_port_t -p udp 5353

# --- 修改已有端口规则 ---
# -m: 修改 (modify), 用于修改系统预定义规则的类型
semanage port -m -t http_port_t -p tcp 8080

# --- 删除自定义端口规则 ---
# -d: 删除 (delete), 只能删除本地添加的规则, 不能删除系统默认规则
semanage port -d -t http_port_t -p tcp 8081

# 验证: 查看 httpd 现在允许绑定的端口
semanage port -l | grep http_port_t

# 查看当前监听套接字的 SELinux 标签
ss -tlnpZ | grep httpd
```

**完整工作流示例 - 将 Nginx 配置为监听 8443 端口**:

```bash
# 1. 检查 8443 是否已被标记
semanage port -l | grep 8443
# 若无输出, 则需要添加

# 2. 添加端口标签
semanage port -a -t http_port_t -p tcp 8443

# 3. 修改 Nginx 配置监听 8443
# vim /etc/nginx/nginx.conf → listen 8443 ssl;

# 4. 启动 Nginx, 观察是否有 AVC 拒绝
systemctl start nginx
ausearch -m AVC -c nginx -ts recent
```

---

## 8. 多维度对比表格

### 8.1 运行模式对比: Enforcing vs Permissive vs Disabled

| 维度 | Enforcing | Permissive | Disabled |
|---|---|---|---|
| 策略是否加载 | 是 | 是 | 否 |
| 访问拒绝是否生效 | **是** | 否 | 否 |
| AVC 日志是否记录 | 是 | **是** | 否 |
| 文件 xattr 标签 | 有 | 有 | **无** |
| 系统性能开销 | 中等 (AVC 缓存优化) | 中等 | **最低** |
| 安全等级 | **最高** | 中 (仅审计) | **最低** |
| 适用场景 | 生产环境 | 开发调试/策略测试 | 不推荐 |
| 切换到 Enforcing 需重启 | - | 否 (setenforce 1) | **是** (需 Relabeling) |

### 8.2 上下文修改工具对比: `chcon` vs `semanage fcontext`

| 维度 | `chcon` | `semanage fcontext` |
|---|---|---|
| 操作层次 | 直接写文件 xattr | 修改策略数据库规则 |
| 重启后是否存续 | 是 (标签在磁盘上) | 是 (规则在策略库中) |
| `restorecon` 后是否存续 | **否** (被策略库覆盖) | **是** (规则即是策略库) |
| 全局 Relabeling 后是否存续 | **否** | **是** |
| 是否支持正则表达式路径 | 否 | 是 |
| 适用场景 | 临时测试、快速原型 | 生产环境永久配置 |
| 需要 `restorecon` 配合 | 否 (直接生效) | **是** (需要 `restorecon` 将规则应用到磁盘) |

### 8.3 策略类型对比: `targeted` vs `mls`

| 维度 | `targeted` | `mls` |
|---|---|---|
| 保护范围 | 特定网络服务进程 (httpd, sshd 等) | **所有进程** |
| 未受保护进程域 | `unconfined_t` (几乎无限制) | 无 `unconfined_t` 域 |
| MLS 级别强制 | 仅 MCS (s0:cX,cY) | 完整 MLS (s0~s15) |
| 配置复杂度 | **低**, 开箱即用 | **极高**, 需要专业培训 |
| 性能开销 | 较低 | 较高 |
| 适用场景 | 通用服务器、企业环境 | 政府、军事、绝密数据处理 |
| 对应 SELINUXTYPE 值 | `targeted` | `mls` |
| 容器隔离支持 | 良好 (MCS) | 完整 (MLS+MCS) |

### 8.4 TE vs RBAC 在 SELinux 内部的职责对比

| 维度 | 类型强制 (TE, Type Enforcement) | 基于角色的访问控制 (RBAC) |
|---|---|---|
| 核心抽象 | **类型 (Type) / 域 (Domain)** | **角色 (Role)** |
| 控制对象 | 进程对文件/资源的访问权限 | 用户可以进入哪些进程域 |
| 策略粒度 | 细粒度 (文件级、操作级) | 粗粒度 (角色级) |
| 主要防御目标 | 进程间隔离、资源访问控制 | 用户权限分离 |
| 在上下文中的位置 | `user:role:`**type**`:level` | `user:`**role**`:type:level` |
| 举例 | `httpd_t` 域不能读取 `shadow_t` 文件 | `sysadm_r` 角色可进入 `sysadm_t` 域 |
| 在 targeted 策略中 | **主要机制** | 有限使用 (多数用户映射到 `unconfined_r`) |
| 在 mls 策略中 | 主要机制之一 | 完整实现 (staff_r, sysadm_r, secadm_r 等) |

---

## 9. 附录: 技术溯源归纳

### 9.1 关键路径图谱

```
SELinux 相关文件系统路径总览
│
├── /etc/selinux/                           # 主配置目录
│   ├── config                              # 全局状态与策略类型配置 (SELINUX=, SELINUXTYPE=)
│   └── targeted/                           # 当前加载的策略类型目录 (以 targeted 为例)
│       ├── contexts/                       # 上下文规则目录
│       │   ├── files/
│       │   │   ├── file_contexts           # 系统默认文件上下文规则 (包管理器维护)
│       │   │   ├── file_contexts.bin       # 二进制加速索引
│       │   │   ├── file_contexts.homedirs  # 用户家目录规则
│       │   │   └── file_contexts.local     # semanage fcontext 写入的自定义规则 ★
│       │   ├── default_contexts            # 登录时的默认上下文映射
│       │   └── users/                      # SELinux 用户上下文配置
│       ├── policy/
│       │   └── policy.33                   # 编译后的二进制策略文件 (内核加载此文件)
│       └── seusers                         # Linux 用户名 → SELinux 用户名的映射表
│
├── /var/lib/selinux/                       # 策略模块的存储与管理目录
│   └── targeted/
│       ├── active/
│       │   ├── modules/                    # 已安装的策略模块 (.pp 文件)
│       │   └── policy.kern                 # 当前激活的策略 (从 modules/ 构建)
│       └── tmp/                            # 策略编译临时目录
│
├── /var/log/audit/
│   └── audit.log                           # auditd 审计日志 (AVC 拒绝记录在此) ★
│
└── /sys/fs/selinux/                        # SELinux securityfs 内核接口 (运行时状态)
    ├── enforce                             # 当前模式: 1=enforcing, 0=permissive
    ├── status                              # 内核状态结构体
    ├── policy                              # 当前加载的策略二进制
    ├── booleans/                           # 每个布尔值对应一个文件
    │   └── httpd_can_network_connect       # 内容: "0 0" 或 "1 1"
    └── avc/
        └── cache_stats                     # AVC 缓存命中/未命中统计
```

### 9.2 排障标准化流程 (Standard SOP)

```
┌─────────────────────────────────────────────────────────────────────────────┐
│  SELinux 拒绝排障 SOP (Standard Operating Procedure)                        │
└─────────────────────────────────────────────────────────────────────────────┘

Step 1: 确认问题是否由 SELinux 导致
   │
   ├── $ setenforce 0   # 临时切换到 Permissive 模式
   ├── 重现问题
   │   ├── 问题消失 → 确认是 SELinux 拒绝, 继续 Step 2
   │   └── 问题依然 → SELinux 不是原因, 检查 DAC 权限/应用配置
   └── !! 完成排查后务必执行 setenforce 1 !!

Step 2: 定位 AVC 拒绝记录
   │
   ├── $ ausearch -m AVC -ts recent
   ├── $ grep "avc:  denied" /var/log/audit/audit.log | tail -20
   └── 识别关键字段: scontext (发起者), tcontext (目标), tclass (客体类别), {permission}

Step 3: 分析拒绝原因
   │
   ├── $ audit2why -a                  # 精准解释原因
   │   ├── 原因是布尔值 → 继续 Step 4a
   │   ├── 原因是文件标签错误 → 继续 Step 4b
   │   └── 原因是缺少 TE 规则 → 继续 Step 4c
   └── $ sealert -a /var/log/audit/audit.log  # 获取综合修复建议

Step 4a: 修复 - 调整布尔值
   │
   └── $ setsebool -P <boolean_name> on     # 持久化开启布尔值

Step 4b: 修复 - 修正文件标签
   │
   ├── $ semanage fcontext -a -t <correct_type_t> "/path/to/dir(/.*)?"  # 添加永久规则
   └── $ restorecon -Rv /path/to/dir                                     # 应用规则

Step 4c: 修复 - 构建自定义策略模块
   │
   ├── $ ausearch -m AVC -ts today | audit2allow -M mymodule_name  # 生成模块
   ├── 审查 mymodule_name.te 文件 (人工检查规则是否过于宽松)
   └── $ semodule -i mymodule_name.pp                              # 安装模块

Step 5: 验证
   │
   ├── $ setenforce 1   # 确保在 Enforcing 模式下验证
   ├── 重现原始操作, 确认问题已解决
   └── $ ausearch -m AVC -ts recent   # 确认无新的 AVC 拒绝
```

```bash
# 完整排障脚本示例 (将上述 SOP 自动化)
#!/bin/bash
# selinux_debug.sh - SELinux AVC 快速排障脚本

echo "=== [1] 当前 SELinux 状态 ==="
sestatus

echo -e "\n=== [2] 最近 5 分钟的 AVC 拒绝 ==="
ausearch -m AVC -ts recent 2>/dev/null | grep "avc:  denied" || echo "无 AVC 拒绝记录"

echo -e "\n=== [3] 拒绝原因分析 ==="
ausearch -m AVC -ts recent 2>/dev/null | audit2why 2>/dev/null || echo "无需分析"

echo -e "\n=== [4] 布尔值建议 ==="
ausearch -m AVC -ts recent 2>/dev/null | audit2allow -R 2>/dev/null || echo "无布尔值建议"
```

### 9.3 安全上下文转换图

```
进程 (主体) 如何通过策略获取对文件 (客体) 的访问权限

┌──────────────────────────────────────────────────────────────────────┐
│  场景: 用户通过 SSH 登录, 启动 httpd, httpd 读取 Web 内容文件         │
└──────────────────────────────────────────────────────────────────────┘

[1] 用户登录
    Linux User: alice
    PAM + SELinux Login Context:
         ↓ 查询 /etc/selinux/targeted/seusers
    SELinux User: unconfined_u
         ↓ 查询 contexts/default_contexts
    Shell 进程: unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023

[2] 域转换 (Domain Transition) - exec() 触发
    alice 执行: systemctl start httpd
         ↓
    systemd (init_t) exec() /usr/sbin/httpd
         ↓
    内核检查策略:
    type_transition init_t httpd_exec_t:process httpd_t;
    ↑ 当 init_t 域的进程执行 httpd_exec_t 类型的文件时, 子进程转换到 httpd_t 域
         ↓
    httpd 进程: system_u:system_r:httpd_t:s0

[3] 文件访问决策 (AVC 查询)
    httpd (httpd_t) 尝试读取 /var/www/html/index.html
         ↓
    内核 AVC 查询:
    主体: httpd_t
    客体: httpd_sys_content_t (文件类型)
    操作: file:{ read open getattr }
         ↓ 查找策略规则
    allow httpd_t httpd_sys_content_t:file { read open getattr };  ← 规则存在
         ↓
    ✅ 允许访问

[4] 跨类型访问被拒绝
    httpd (httpd_t) 尝试读取 /etc/shadow
         ↓
    客体: shadow_t
    操作: file:{ read }
         ↓ 查找策略规则
    无匹配的 allow 规则  (没有 allow httpd_t shadow_t:file read;)
         ↓
    ❌ AVC: denied { read } scontext=system_u:system_r:httpd_t:s0
             tcontext=system_u:object_r:shadow_t:s0 tclass=file
    记录审计日志 → /var/log/audit/audit.log
```

### 9.4 Security/Safety Note

> **生产环境操作规范**:
>
> 1. **永远不要在生产环境长期运行 `Permissive` 模式**。`Permissive` 仅用于调试窗口期, 完成后立即 `setenforce 1`。
> 2. **审查 `audit2allow` 生成的规则**。自动生成的 `.te` 文件可能包含过于宽松的规则 (如 `allow httpd_t self:process *;`)。在 `semodule -i` 之前务必人工审查 `.te` 文件内容。
> 3. **优先使用布尔值, 而非自定义模块**。内置布尔值经过充分测试, 自定义模块可能引入安全漏洞。
> 4. **`semanage fcontext` 规则的路径使用最小化原则**。避免使用 `"/(.*)?"` 这类过于宽泛的正则表达式。
> 5. **版本控制自定义策略模块**。将 `.te` 文件纳入 Git 仓库管理, 记录每次变更的原因。
> 6. **监控 `avcstat` 中的 `misses` 指标**。高频的缓存未命中可能预示策略配置问题或安全事件。
