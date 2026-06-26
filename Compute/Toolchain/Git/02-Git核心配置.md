# Git 核心配置与管理

---

## 本章教学目录

1. [配置级别与物理路径](#1. 配置级别与物理路径)
2. [身份初始化与凭证存储模式](#2-身份初始化与凭证存储模式)
3. [SSH 密钥配置与排错](#3-SSH 密钥配置与排错)
4. [多账号隔离与多密钥共存](#4-多账号隔离与多密钥共存)
5. [忽略文件与匹配规则](#5-忽略文件与匹配规则)
6. [配置的多维检索与精准查看](#6-配置的多维检索与精准查看)
7. [错误配置的精准注销与物理删除](#7-错误配置的精准注销与物理删除)
8. [基础用户信息与标识配置](#8-基础用户信息与标识配置)
9. [核心文本编辑器与终端行为配置](#9-核心文本编辑器与终端行为配置)
10. [多平台换行符差异的终极治理](#10-多平台换行符差异的终极治理)
11. [跨平台终端乱码的物理修复](#11-跨平台终端乱码的物理修复)
12. [网络连接与代理通道配置](#12-网络连接与代理通道配置)
13. [别名配置](#13-别名配置)

---

## 1. 配置级别与物理路径

Git 的配置系统采用三层级联覆盖机制, 优先级从高到低依次为: 局部 (local) > 全局 (global) > 系统 (system). 当同一个键在多个层级同时存在时, 低层级的值会被高层级的值物理覆盖.

### 1.1 三个层级详解

#### --system (系统级)

作用范围覆盖当前机器上的所有用户和所有仓库, 通常由系统管理员设置.

| 操作系统 | 物理文件绝对路径 |
|---|---|
| Windows | `C:\Program Files\Git\etc\gitconfig` |
| macOS / Linux | `/etc/gitconfig` |

#### --global (用户级)

作用范围覆盖当前登录用户下的所有仓库. 这是开发者日常使用最频繁的配置层级.

| 操作系统 | 物理文件绝对路径 |
|---|---|
| Windows | `C:\Users\你的用户名\.gitconfig` |
| macOS / Linux | `~/.gitconfig` |

#### --local (项目级)

作用范围仅限于当前 Git 仓库, 配置信息物理存储在项目根目录的隐藏目录内.

| 操作系统 | 物理文件绝对路径 |
|---|---|
| 所有平台 | `当前仓库根目录/.git/config` |

### 1.2 核心命令

```bash
# 查看当前生效的所有配置 (含来源文件路径)
git config --list --show-origin

# 查看全局配置
git config --global --list

# 查看某一项具体配置
git config user.name
git config user.email

# 直接查看配置文件
cat ~/.gitconfig

# 直接用默认编辑器打开全局配置文件进行手动编辑
git config --global --edit

# 直接用默认编辑器打开项目级配置文件
git config --local --edit

# 直接用默认编辑器打开系统级配置文件
git config --system --edit
```

---

## 2. 身份初始化与凭证存储模式

### 2.1 身份配置

在任何操作之前, 必须先完成全局身份注册. 每一次 `git commit` 都会将以下两个值永久写入提交对象的元数据中.

```bash
git config --global user.name "Your Name"
git config --global user.email "your_email@example.com"
```

### 2.2 凭证存储四大机制

当使用 HTTPS 协议与远端平台 (如 GitHub, GitLab) 交互时, Git 需要凭证来完成身份验证. 每次手动输入密码极为低效, Git 提供了以下四种凭证存储机制.

#### cache 模式 (内存缓存)

将凭证临时存储在内存进程中, 进程退出或超时后自动清除. 适用于临时登录的公共服务器.

```bash
# 启用 cache 模式, 默认缓存 15 分钟 (900 秒)
git config --global credential.helper cache

# 自定义缓存超时时间, 将过期时长设置为 1 小时 (3600 秒)
git config --global credential.helper 'cache --timeout=3600'
```

#### store 模式 (明文磁盘存储)

将凭证以明文形式永久写入磁盘文件 `~/.git-credentials`.

```bash
git config --global credential.helper store
```

> **安全警告**: store 模式下, 你的账号和密码/Token 以裸奔的明文形态落盘. 任何能读取该文件的进程或攻击者都可以直接窃取凭证. 在个人专属的安全机器上可以接受, 严禁在公共服务器或团队共享环境中使用.

#### osxkeychain 模式 (macOS 专属)

调用 macOS 系统自带的"钥匙串访问 (Keychain Access)"加密存储中心, 凭证以加密形态存储在系统安全域内, 无法被直接读取. 这是 macOS 平台上安全性最高、体验最无缝的首选方案.

```bash
git config --global credential.helper osxkeychain
```

#### manager-core 模式 (Windows / 跨平台)

调用 Git Credential Manager (GCM), 将凭证写入 Windows 系统的"凭据管理器 (Credential Manager)"或其他平台的对应安全存储区. 这是 Windows 平台的标准首选方案.

```bash
git config --global credential.helper manager-core
```

---

## 3. SSH 密钥配置与排错

SSH 密钥认证是连接 GitHub, GitLab 等远端平台的核心手段, 相比 HTTPS + 凭证方案, 它在安全性和自动化场景下具有压倒性优势. 本节给出完整无遗漏的配置步骤.

### 3.1 算法选型

| 算法 | 推荐度 | 说明 |
|---|---|---|
| `ed25519` | 强烈推荐 (2026 年现代标准首选) | 基于椭圆曲线, 密钥短、运算快、安全强度顶级. 所有主流平台均已全面支持. |
| `rsa` | 仅作兼容性备用 | 兼容老旧服务器的传统算法. 目前必须使用至少 4096 位才能通过 GitHub 等现代平台的安全审计, 不足位数会被拒绝. |

### 3.2 生成密钥

```bash
# 推荐: 生成 ed25519 密钥 (-C 参数添加注释标签, 通常填写邮箱以便识别)
ssh-keygen -t ed25519 -C "your_email@example.com"

# 兼容性备用: 生成 RSA 4096 位密钥 (仅用于不支持 ed25519 的老旧服务器)
ssh-keygen -t rsa -b 4096 -C "your_email@example.com"
```

### 3.3 交互过程全拆解

执行生成命令后, 终端会依次弹出三次交互提示:

```
Enter file in which to save the key (/home/user/.ssh/id_ed25519):
```
**含义**: 询问密钥对文件的物理保存路径. 直接按 `Enter` 使用括号内的默认路径 `~/.ssh/id_ed25519` (私钥) 和 `~/.ssh/id_ed25519.pub` (公钥). 如果需要生成多套密钥 (多账号场景), 在此处指定不同的文件名.

```
Enter passphrase (empty for no passphrase):
```
**含义**: 询问是否为私钥设置一个本地解密口令 (Passphrase). 这是一个额外的本地安全层 —— 即使私钥文件被盗, 没有口令也无法使用. 个人开发者追求便捷可直接按 `Enter` 跳过 (不设口令), 高安全要求场景建议设置.

```
Enter same passphrase again:
```
**含义**: 二次确认口令输入. 如果上一步跳过, 此处同样直接按 `Enter`.

### 3.4 快捷复制公钥到剪贴板

生成完成后, 需要将公钥 (`.pub` 文件内容) 粘贴到目标平台 (如 GitHub Settings -> SSH Keys).

```bash
# Windows (PowerShell 或 Git Bash)
cat ~/.ssh/id_ed25519.pub | clip

# macOS
pbcopy < ~/.ssh/id_ed25519.pub

# Linux (需安装 xclip 或 xsel)
cat ~/.ssh/id_ed25519.pub | xclip -selection clipboard

# 通用备用方案: 直接打印公钥内容, 手动全选复制
cat ~/.ssh/id_ed25519.pub
```

### 3.5 物理文件权限控制 (Linux / macOS 必做)

在 Linux 和 macOS 下, SSH 客户端会严格检查密钥相关目录和文件的权限. 如果权限过于宽松 (如被其他用户可读), SSH 会直接拒绝连接并报错 `WARNING: UNPROTECTED PRIVATE KEY FILE!`. 必须执行以下权限收紧命令:

```bash
# .ssh 目录: 仅所有者可读写执行
chmod 700 ~/.ssh

# 私钥文件: 仅所有者可读写 (严禁任何执行或组/其他用户权限)
chmod 600 ~/.ssh/id_ed25519

# 公钥文件: 所有者可读写, 其他人只读 (公钥本来就是公开的)
chmod 644 ~/.ssh/id_ed25519.pub
```

### 3.6 连通性验证

将公钥添加到平台后, 执行以下命令验证 SSH 链路是否物理连通:

```bash
# 验证与 GitHub 的 SSH 连接
ssh -T git@github.com

# 验证与 GitLab 的 SSH 连接
ssh -T git@gitlab.com
```

**首次连接时的 `yes` 操作的物理意义**: 终端会弹出如下提示:

```
The authenticity of host 'github.com (IP地址)' can't be established.
ED25519 key fingerprint is SHA256:xxxxxx.
Are you sure you want to continue connecting (yes/no/[fingerprint])?
```

输入 `yes` 并回车后, Git 会将 GitHub 服务器的公钥指纹物理写入 `~/.ssh/known_hosts` 文件. 这个动作的本质是"将该服务器标记为可信主机", 后续连接时 SSH 会自动比对指纹, 防止中间人攻击 (MITM). 连接成功后终端会输出:

```
Hi username! You've successfully authenticated, but GitHub does not provide shell access.
```

---

## 4. 多账号隔离与多密钥共存

### 4.1 场景痛点

许多开发者在同一台电脑上同时维护两个身份: 公司 GitLab 账号 (使用企业邮箱) 和个人 GitHub 账号. 默认情况下 SSH 客户端无法区分应该使用哪套密钥去连接哪个平台, 导致认证失败或身份混乱.

### 4.2 独立密钥生成

使用 `-f` 参数为不同账号生成独立命名的密钥文件:

```bash
# 生成公司账号密钥, 保存为 id_ed25519_work
ssh-keygen -t ed25519 -C "work_email@company.com" -f ~/.ssh/id_ed25519_work

# 生成个人账号密钥, 保存为 id_ed25519_personal
ssh-keygen -t ed25519 -C "personal_email@gmail.com" -f ~/.ssh/id_ed25519_personal
```

分别将 `~/.ssh/id_ed25519_work.pub` 添加到公司 GitLab, 将 `~/.ssh/id_ed25519_personal.pub` 添加到个人 GitHub.

### 4.3 路由中枢配置: `~/.ssh/config`

这是多账号共存方案的核心. 通过编写 `~/.ssh/config` 文件, 告知 SSH 客户端在访问不同主机时应使用哪个身份文件进行路由.

```bash
# 创建或编辑 SSH 配置文件
vim ~/.ssh/config
```

写入以下内容:

```
# 公司 GitLab 账号配置
Host gitlab-work
    HostName gitlab.company.com
    User git
    IdentityFile ~/.ssh/id_ed25519_work

# 个人 GitHub 账号配置
Host github-personal
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519_personal
```

**字段逐行硬核解析:**

| 字段 | 作用 |
|---|---|
| `Host` | 自定义的连接别名 (快捷名称). 你在 `git clone` 或 `git remote` 中使用这个名字来触发该规则. |
| `HostName` | 目标服务器的真实域名或 IP 地址. SSH 客户端实际发起 TCP 连接时使用此值. |
| `User` | SSH 登录的用户名. 对于 GitHub 和 GitLab, 统一固定为 `git`. |
| `IdentityFile` | 物理指定本次连接使用哪一个私钥文件. 这是路由隔离的核心字段. |

**使用方式示例** —— 克隆仓库时, 用 `Host` 别名替换原始域名:

```bash
# 原始 GitHub SSH 地址: git@github.com:username/repo.git
# 使用别名后:
git clone git@github-personal:username/repo.git

# 原始 GitLab SSH 地址: git@gitlab.company.com:team/project.git
# 使用别名后:
git clone git@gitlab-work:team/project.git
```

### 4.4 关键补遗: Author 身份翻车预防

**严正警告**: SSH 路由解决的是"用哪个密钥连接"的问题, 但 `git commit` 中写入的 Author 信息 (user.name 和 user.email) 是由 Git 配置决定的, 与 SSH 无关.

如果你的全局配置 `~/.gitconfig` 中设置的是个人邮箱, 而你在公司仓库中提交了代码, 那么企业审计日志中将永久记录你的私人邮箱. 这在合规敏感的商业项目中是严重事故.

**解决方案**: 在每一个公司仓库中, 进入仓库目录后立即执行局部覆盖:

```bash
cd /path/to/company-project

# 仅在当前仓库中覆盖全局身份配置
git config --local user.name "Your Real Name"
git config --local user.email "work_email@company.com"
```

---

## 5. 忽略文件与匹配规则

### 5.1 核心作用

以下类型的文件绝对不能进入版本仓库:

- **编译产物**: `target/`, `dist/`, `*.class`, `*.pyc`
- **本地环境变量**: `.env`, `.env.local` (含数据库密码、API 密钥等敏感信息)
- **依赖包目录**: `node_modules/`, `vendor/`
- **系统垃圾文件**: macOS 的 `.DS_Store`, Windows 的 `Thumbs.db`
- **IDE 私有配置**: `.idea/`, `.vscode/` (某些情况下)

### 5.2 `.gitignore` 语法详解

在项目根目录创建 `.gitignore` 文件, 每行写一条规则.

```gitignore
# 这是注释, 以 # 开头的行会被 Git 完全忽略

# * 通配符: 匹配任意数量的任意字符 (不跨目录)
*.log          # 忽略所有 .log 后缀文件
*.pyc          # 忽略所有 Python 编译缓存文件

# / 斜杠的位置决定匹配行为:
/dist          # 仅忽略根目录下的 dist 目录 (不递归匹配子目录中的 dist)
node_modules/  # 忽略任意层级下名为 node_modules 的目录

# ! 感叹号: 取反规则, 强制保留某个被前面规则忽略的文件
*.env
!.env.example  # 先忽略所有 .env 文件, 再强制保留 .env.example 作为模板

# ** 双星号: 跨目录递归匹配
logs/**/*.log  # 匹配 logs 目录下任意深度的所有 .log 文件
```

### 5.3 关键补遗: 全局忽略配置

项目级 `.gitignore` 无法处理所有场景. 例如, `.DS_Store` 是 macOS 系统行为产生的, 不应该写进每一个项目的 `.gitignore` 中 (这会污染项目规范). `core.excludesfile` 参数允许你配置一个对当前机器上所有 Git 仓库生效的全局忽略文件.

```bash
# 第一步: 创建全局忽略文件 (文件名和路径可自定义)
touch ~/.gitignore_global

# 第二步: 将全局忽略文件路径注册到 Git 全局配置
git config --global core.excludesfile ~/.gitignore_global
```

`~/.gitignore_global` 文件内容示例:

```gitignore
# macOS 系统文件
.DS_Store
.AppleDouble

# Windows 系统文件
Thumbs.db
Desktop.ini

# JetBrains IDE 私有目录
.idea/

# VS Code 用户私有目录
.vscode/

# 临时文件
*.swp
*.swo
```

### 5.4 物理缓存大坑: `git rm --cached`

`.gitignore` 只对**尚未被 Git 追踪**的文件生效. 如果一个文件在添加 `.gitignore` 规则之前已经被 `git add` 或 `git commit` 过, Git 的索引 (index) 中已经存有该文件的物理缓存条目, `.gitignore` 对它完全无效.

必须手动将其从索引中驱逐:

```bash
# 从 Git 索引中移除单个文件的缓存 (不删除本地磁盘文件)
git rm --cached path/to/the/file

# 递归移除整个目录的缓存 (如 node_modules 被误提交后)
git rm -r --cached node_modules/

# 执行完以上命令后, 提交这次"清除缓存"的变更
git commit -m "chore: remove tracked files that should be ignored"
```

此后 `.gitignore` 中的对应规则才会真正生效.

---

## 6. 配置的多维检索与精准查看

在企业级环境中, 配置项繁多且来源复杂, 掌握精准检索手段是排查问题的核心能力.

### 6.1 全量包含路径审查

```bash
git config --list --show-origin
```

输出每一行配置的同时, 在行首标注该配置是从哪一个物理磁盘文件中读取的. 这是排查"我明明改了配置, 为什么没有生效"类问题的终极手段, 可以直接暴露多层覆盖关系.

输出示例:
```
file:/etc/gitconfig     core.autocrlf=input
file:/Users/user/.gitconfig     user.name=Your Name
file:/Users/user/.gitconfig     user.email=your@email.com
file:.git/config        user.email=work@company.com
```

### 6.2 指定作用域审查

```bash
# 仅查看项目级配置, 排除全局和系统配置的干扰
git config --local --list

# 仅查看用户级全局配置
git config --global --list

# 仅查看系统级配置
git config --system --list
```

### 6.3 单一键值精准提取

```bash
# 直接获取当前生效的 user.name 值 (自动应用覆盖优先级)
git config user.name

# 指定从全局层级提取
git config --global user.email
```

### 6.4 正则表达式模糊匹配检索

```bash
# 查找所有键名中包含 url 的配置项 (极高频高阶参数)
git config --get-regexp url
```

此命令会聚合输出所有包含 `url` 关键字的配置项, 例如各个 remote 的地址、代理 URL 等, 极大提升在复杂多远端环境下的排查效率.

```bash
# 查找所有代理相关配置
git config --get-regexp proxy

# 查找所有 remote 相关配置
git config --get-regexp remote
```

---

## 7. 错误配置的精准注销与物理删除

**严禁**用文本编辑器手动打开 `.gitconfig` 文件进行人肉删除. 手动操作极易引入格式错误 (空行、编码问题) 导致 Git 解析失败. 应始终使用以下标准命令操作.

### 7.1 单一键值精准物理抹除

```bash
# 从全局配置文件中彻底删除 user.name 这一行
git config --global --unset user.name

# 从项目级配置中删除
git config --local --unset user.email
```

`--unset` 的底层动作是定位目标配置文件中对应的键值行并将其整行彻底销毁, 而非置空.

### 7.2 相同键名多值重复报错的终极解法

**核心避坑点**: 开发者有时会因为反复执行 `git config --global user.name "xxx"` 而在配置文件中产生多行相同的 `user.name` 条目. 此时使用普通 `--unset` 会报错:

```
error: cannot unset an option: multiple values for user.name
```

这种情况必须使用 `--unset-all` 进行全量清洗:

```bash
# 一次性删除配置文件中所有名为 user.name 的重复条目
git config --global --unset-all user.name

# 清洗完毕后, 重新设置正确的唯一值
git config --global user.name "Correct Name"
```

---

## 8. 基础用户信息与标识配置

### 8.1 身份标识绑定

```bash
git config --global user.name "Your Name"
git config --global user.email "your_email@example.com"
```

### 8.2 职场防翻车铁律

在商业项目中, 通常需要在公司专属仓库中单独配置企业邮箱, 将其从全局身份中隔离出来.

**操作步骤**:

```bash
# 进入公司项目目录
cd /path/to/company-repo

# 仅在当前仓库中覆盖全局配置 (注意: 此处不使用 --global, 使用 --local)
git config --local user.email "yourname@company.com"
git config --local user.name "Your Full Name"

# 验证当前仓库的身份配置已生效
git config user.email
```

**为什么这个铁律如此重要**: 企业级代码审计系统 (如 SonarQube, 合规扫描工具) 会解析每一个 `commit object` 中的 Author 字段. 如果个人 Gmail 地址或测试用的随机代号混入了企业审计日志, 轻则触发权限告警, 重则违反信息安全合规条款. 这是许多初入职场开发者的高频翻车点.

---

## 9. 核心文本编辑器与终端行为配置

### 9.1 默认编辑器修改 (`core.editor`)

当执行以下操作时, Git 会自动调用 `core.editor` 所配置的外部编辑器:
- 执行不带 `-m` 参数的 `git commit` (弹出编辑器填写提交信息)
- 执行 `git rebase -i` (交互式变基, 弹出编辑器修改提交计划)
- 执行 `git merge --edit` (弹出编辑器修改合并提交信息)

```bash
# 配置为 VS Code (强烈推荐)
git config --global core.editor "code --wait"

# 配置为 Vim
git config --global core.editor "vim"

# 配置为 Nano (对 Vim 不熟悉的初学者备用)
git config --global core.editor "nano"

# 配置为 Sublime Text
git config --global core.editor "subl -n -w"
```

**`--wait` 参数的物理挂起机制**: 以 VS Code 为例, `code --wait` 指示 Git 启动 VS Code 窗口后进入物理阻塞状态, 挂起当前终端进程, 等待 VS Code 窗口被关闭. 只有当你在 VS Code 中保存文件并关闭对应的标签页后, Git 进程才会恢复执行并读取你写入的提交信息. 如果不加 `--wait`, Git 进程会在 VS Code 还未打开的瞬间就继续执行, 读取到空文件而中止提交.

### 9.2 终端颜色高亮 (`color.ui`)

```bash
git config --global color.ui auto
```

`auto` 模式下, Git 会智能判断当前输出目标: 若输出到支持 ANSI 颜色的终端, 则自动启用彩色渲染; 若输出被管道重定向到文件或其他程序, 则自动关闭颜色转义码, 避免产生乱码.

---

## 10. 多平台换行符差异的终极治理

### 10.1 问题的物理本质

- **Windows 平台**: 文本文件的行尾使用 `CRLF` (`\r\n`, 两个字节) 作为换行符.
- **macOS / Linux 平台**: 文本文件的行尾使用 `LF` (`\n`, 一个字节) 作为换行符.

当 Windows 开发者和 Linux 开发者协作时, 如果换行符未被统一处理, 会出现"整个文件所有行都被标记为已修改"的伪 diff 噪音, 严重污染代码审查和 `git blame` 结果.

### 10.2 本地全局控制: `core.autocrlf`

```bash
# Windows 开发者推荐配置
# 检出时: Git 自动将仓库中的 LF 转换为本地的 CRLF
# 提交时: Git 自动将本地的 CRLF 物理转换回 LF 再落库
git config --global core.autocrlf true

# macOS / Linux 开发者推荐配置
# 检出时: 保持文件换行符不变
# 提交时: 若检测到 CRLF, 自动将其物理转换为 LF 再落库
git config --global core.autocrlf input
```

**团队硬性抹平参数** —— 从源头掐断脏换行符:

```bash
# 若文件中存在混合换行符 (CRLF 和 LF 混用), 直接拒绝提交并报警
git config --global core.safecrlf true
```

### 10.3 企业级工程强约束: `.gitattributes`

`core.autocrlf` 是依赖每个人主动配置的君子协定. 一旦团队中有成员忘记配置, 脏换行符就会污染仓库. `.gitattributes` 文件将换行符控制规则随代码一同提交入库, 物理强制覆盖所有成员的本地配置, 是团队级的终极解决方案.

在项目根目录创建 `.gitattributes` 文件:

```bash
touch .gitattributes
```

写入以下内容:

```gitattributes
# 对所有文本文件: Git 自动检测类型, 检出时按平台规则转换, 落库时统一使用 LF
* text=auto eol=lf

# 对特定脚本文件: 强制使用 LF (保证在 Linux/macOS 上可执行)
*.sh text eol=lf
*.bash text eol=lf

# 对 Windows 批处理文件: 强制使用 CRLF
*.bat text eol=crlf
*.cmd text eol=crlf

# 对二进制文件: 声明为 binary, 完全禁止换行符转换
*.png binary
*.jpg binary
*.zip binary
*.exe binary
```

将此文件提交入库后, 它对克隆该仓库的所有成员立即生效, 无论其本地如何配置 `core.autocrlf`.

---

## 11. 跨平台终端乱码的物理修复

由于 Windows 默认使用 GBK/GB2312 编码, 而 Linux/macOS 使用 UTF-8 编码, 在中文环境下极易出现以下乱码现象:

- `git status` 中的中文文件名显示为 `\344\270\255\346\226\207` 形式的八进制转义序列
- `git log` 中的中文提交信息出现乱码或方块字

### 11.1 文件名非 ASCII 转义禁用 (`core.quotepath`)

```bash
git config --global core.quotepath false
```

**物理本质**: Git 默认会将所有非 ASCII 字符 (包括中文) 的文件名转义为八进制序列, 以保证在各种终端下的"安全"输出. `core.quotepath false` 关闭这一转义保护, 让 Git 直接以原始字节流输出路径, 由终端自行渲染中文字符. 这一步是解决 `git status` 中文乱码的核心命令.

### 11.2 日志输出编码锁定 (`i18n.logOutputEncoding`)

```bash
git config --global i18n.logOutputEncoding utf-8
```

强行指定终端在阅读和渲染 `git log` 输出时的解码格式为 UTF-8, 解决 `git log` 中提交信息汉字破碎的问题.

### 11.3 提交日志编码锁定 (`i18n.commitEncoding`)

```bash
git config --global i18n.commitEncoding utf-8
```

确保本地生成的提交对象 (commit object) 中的描述文本 (commit message) 全部以标准 UTF-8 字节流落盘, 从源头保证提交信息的编码一致性, 防止其他平台或成员拉取日志时出现乱码.

### 11.4 一键配置: 中文环境标准对齐

```bash
git config --global core.quotepath false
git config --global i18n.logOutputEncoding utf-8
git config --global i18n.commitEncoding utf-8
```

---

## 12. 网络连接与代理通道配置

在网络受限环境下 (如需要通过代理访问 GitHub), 正确配置 Git 的代理通道是保证正常工作的前提.

### 12.1 全局 HTTP / HTTPS 代理配置

```bash
# 注入全局 HTTP 代理 (将端口 7890 替换为你本地代理软件的实际端口)
git config --global http.proxy http://127.0.0.1:7890

# 注入全局 HTTPS 代理
git config --global https.proxy http://127.0.0.1:7890

# 取消全局 HTTP 代理
git config --global --unset http.proxy

# 取消全局 HTTPS 代理
git config --global --unset https.proxy
```

### 12.2 针对特定域名定向开启代理 (URL 匹配机制)

全局代理会让所有 Git 流量都走代理通道, 包括访问公司内网 GitLab 的流量. 这会导致内网访问失败. Git 支持基于 URL 前缀的精准代理路由:

```bash
# 只有当 Git 访问以 https://github.com 开头的远程源时, 才物理走代理通道
git config --global http.https://github.com.proxy http://127.0.0.1:7890
```

**该配置的精妙之处**: 访问 `https://github.com/*` 的流量走代理; 访问公司内部 `http://gitlab.company.internal/*` 的流量保持直连. 两套网络流量被精准隔离, 彻底解决内外网冲突问题.

```bash
# 取消针对 GitHub 的定向代理
git config --global --unset http.https://github.com.proxy
```

---

## 13. 别名配置

### 13.1 命令别名定制 (`alias`)

通过别名配置, 将高频使用的复杂命令压缩为简短指令, 大幅提升日常操作效率.

```bash
# 基础操作缩写
git config --global alias.st status
git config --global alias.co checkout
git config --global alias.br branch
git config --global alias.ci commit
git config --global alias.unstage 'reset HEAD --'

# 硬核高亮日志别名: 将 git log --graph --oneline --decorate --all 压缩为 git lg
git config --global alias.lg "log --graph --oneline --decorate --all --color"

# 更完整的日志格式别名 (含作者和时间)
git config --global alias.ll "log --pretty=format:'%C(yellow)%h%Creset %C(bold blue)%an%Creset %C(green)%ar%Creset %s' --graph"
```

**使用效果对比**:

```bash
# 原始命令
git log --graph --oneline --decorate --all --color

# 配置别名后等效的简化命令
git lg
```

所有别名配置最终写入 `~/.gitconfig` 文件的 `[alias]` 区块:

```ini
[alias]
    st = status
    co = checkout
    br = branch
    ci = commit
    lg = log --graph --oneline --decorate --all --color
    ll = log --pretty=format:'%C(yellow)%h%Creset %C(bold blue)%an%Creset %C(green)%ar%Creset %s' --graph
```

### 13.2 凭证存储管理器配置 (`credential.helper`)

此配置告知 Git 使用何种机制来记忆 HTTP/HTTPS 协议下的账号密码, 免去每次 `push` / `pull` 都要手动输入凭证的痛苦 (详见第 2 节).

```bash
# 永久磁盘存储 (简单但不安全, 明文落盘)
git config --global credential.helper store

# Windows 系统凭据管理器 (安全, 推荐 Windows 用户使用)
git config --global credential.helper wincred

# macOS 系统钥匙串 (安全, 推荐 macOS 用户使用)
git config --global credential.helper osxkeychain

# Git Credential Manager - 跨平台方案 (Git for Windows 内置)
git config --global credential.helper manager-core
```

---

## 附录: 新机器快速初始化脚本

以下命令集合了本章所有核心配置项, 可作为新开发环境的一键初始化脚本使用 (请按实际情况替换占位值):

```bash
#!/usr/bin/env bash
# Git 新机器初始化配置脚本

# --- 身份配置 ---
git config --global user.name "Your Name"
git config --global user.email "your_email@example.com"

# --- 编辑器配置 ---
git config --global core.editor "code --wait"

# --- 终端显示 ---
git config --global color.ui auto

# --- 中文编码修复 ---
git config --global core.quotepath false
git config --global i18n.logOutputEncoding utf-8
git config --global i18n.commitEncoding utf-8

# --- 换行符处理 (macOS/Linux 使用 input, Windows 使用 true) ---
git config --global core.autocrlf input
git config --global core.safecrlf true

# --- 凭证存储 (macOS) ---
git config --global credential.helper osxkeychain

# --- 别名 ---
git config --global alias.st status
git config --global alias.co checkout
git config --global alias.br branch
git config --global alias.ci commit
git config --global alias.lg "log --graph --oneline --decorate --all --color"

# --- 验证 ---
git config --list --show-origin
```
