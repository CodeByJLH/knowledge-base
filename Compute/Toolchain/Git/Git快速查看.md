# 1. 版本控制

- 集中式版本控制工具

集中化的版本控制系统诸如 `CVS`、`SVN`、`VSS`等, 都有一个单一的集中管理的服务器, 保存所有文件的修订版本, 而协同工作的人们都通过客户端连到这台服务器, 取出最新的文件或 者提交更新。多年以来, 这已成为版本控制系统的标准做法。这种做法带来了许多好处, 每个人都可以在一定程度上看到项目中的其他人正在做些什么。而管理员也可以轻松掌控每个开发者的权限, 并且管理一个集中化的版本控制系统, 要远比在各个客户端上维护本地数据库来得轻松容易。 事分两面, 有好有坏。这么做显而易见的缺点是中央服务器的单点故障。如果服务器宕机一小时, 那么在这一小时内, 谁都无法提交更新, 也就无法协同工作。

- 分布式版本控制工具

Git 是一个**分布式版本控制系统**，由 Linus Torvalds 于 2005 年为管理 Linux 内核开发而创建。Git是一个免费的、开源的分布式版本控制系统(Distributed Version Control System, 简称DVCS), 可以快速高效地处理从小型到大型的各种项目。 Git易于学习, 占地面积小, 性能极快。它具有廉价的本地库, 方便的暂存区域和多个工作 流分支等特性。其性能优于`Subversion`、`CVS`、`Perforce`和`ClearCase`等版本控制工具。

## 1.1 Git 的核心优势

| 特性       | 说明                                           |
| ---------- | ---------------------------------------------- |
| 分布式     | 每个开发者本地都有完整的仓库副本，无需持续联网 |
| 高性能     | 提交、分支、合并等操作速度极快                 |
| 数据完整性 | 使用 SHA-1 哈希算法保证数据不被篡改            |
| 非线性开发 | 支持数千个并行分支同时开发                     |
| 开源免费   | 完全开源，社区活跃                             |

## 1.2 集中式 vs 分布式

集中式(SVN):
开发者A ──┐
开发者B ──┼──► 中央服务器(所有历史记录)
开发者C ──┘

分布式(Git):
开发者A(完整仓库)──┐
开发者B(完整仓库)──┼──► 远程仓库(同步中心)
开发者C(完整仓库)──┘

# 2. Git 环境配置

## 2.1 安装 Git

**Windows**: 

```bash
# 方式一：官网下载安装包
# https://git-scm.com/download/win

# 方式二：使用 winget 包管理器
winget install --id Git.Git -e --source winget

# 方式三：使用 Chocolatey
choco install git
```

**macOS：**

```bash
# 方式一：使用 Homebrew(推荐)
brew install git

# 方式二：使用 Xcode Command Line Tools
xcode-select --install
```

**Linux(Ubuntu/Debian)：**

```bash
sudo apt update
sudo apt install git -y
```

**Linux(CentOS/RHEL)：**

```
sudo yum install git -y
# 或使用 dnf
sudo dnf install git -y
```

**验证安装：**

```bash
git --version
# 输出示例：git version 2.43.0
```

## 2.2 全局配置

Git 配置分为三个级别，优先级从高到低：

| 级别   | 作用范围 | 配置文件位置     | 参数       |
| ------ | -------- | ---------------- | ---------- |
| 当地的 | 当前仓库 | `.git/config`    | `--local`  |
| 全球的 | 当前用户 | `~/.gitconfig`   | `--global` |
| 系统   | 所有用户 | `/etc/gitconfig` | `--system` |

**配置用户信息(必须配置)：**

```bash
# 设置全局用户名(提交时显示的作者名)
git config --global user.name "Your Name"

# 设置全局邮箱(提交时显示的作者邮箱)
git config --global user.email "your.email@example.com"
```

**配置默认编辑器：**

```bash
# 设置为 VS Code
git config --global core.editor "code --wait"

# 设置为 Vim
git config --global core.editor "vim"

# 设置为 Nano
git config --global core.editor "nano"
```

**配置默认分支名称：**

```bash
# 将默认分支名从 master 改为 main(GitHub 新仓库默认)
git config --global init.defaultBranch main
```

**配置换行符处理(跨平台协作关键配置)：**

```bash
# Windows 系统：提交时将 CRLF 转换为 LF，检出时将 LF 转换为 CRLF
git config --global core.autocrlf true

# macOS/Linux 系统：提交时将 CRLF 转换为 LF，检出时不转换
git config --global core.autocrlf input

# 不做任何转换(不推荐跨平台使用)
git config --global core.autocrlf false
```

**配置命令别名(提升效率)：**

```bash
# 为常用命令设置短别名
git config --global alias.st status        # git st = git status
git config --global alias.co checkout      # git co = git checkout
git config --global alias.br branch        # git br = git branch
git config --global alias.ci commit        # git ci = git commit
git config --global alias.lg "log --oneline --graph --decorate --all"  # 美化日志
```

**配置 HTTP 代理(如需科学上网)：**

```bash
# 设置 HTTP 代理
git config --global http.proxy http://127.0.0.1:7890

# 设置 HTTPS 代理
git config --global https.proxy https://127.0.0.1:7890

# 取消代理设置
git config --global --unset http.proxy
git config --global --unset https.proxy
```

**查看配置信息：**

```bash
# 查看所有配置及其来源文件
git config --list --show-origin

# 查看全局配置
git config --global --list

# 查看某一项具体配置
git config user.name
git config user.email

# 直接查看配置文件
cat ~/.gitconfig
```

**删除配置项：**

```bash
# 删除全局配置中的某项
git config --global --unset user.name

# 编辑全局配置文件
git config --global --edit
```

------

## 2.3 SSH 密钥配置

SSH 方式连接远程仓库更安全，无需每次输入密码。

**生成 SSH 密钥对：**

```bash
# 生成 ED25519 类型密钥(推荐，更安全)
# -t: 密钥类型  -C: 注释(通常用邮箱)  -f: 指定文件名
ssh-keygen -t ed25519 -C "your.email@example.com"

# 生成 RSA 类型密钥(兼容性更好)
# -b: 密钥位数(推荐 4096)
ssh-keygen -t rsa -b 4096 -C "your.email@example.com"

# 按提示操作：
# Enter file: 直接回车使用默认路径 (~/.ssh/id_ed25519)
# Enter passphrase: 设置密钥密码(可为空，但建议设置)
```

**查看并复制公钥：**

```bash
# 查看公钥内容(将此内容添加到 GitHub/GitLab)
cat ~/.ssh/id_ed25519.pub

# macOS 直接复制到剪贴板
pbcopy < ~/.ssh/id_ed25519.pub

# Windows Git Bash 复制到剪贴板
clip < ~/.ssh/id_ed25519.pub
```

**添加到 SSH Agent：**

```bash
# 启动 SSH Agent
eval "$(ssh-agent -s)"

# 将私钥添加到 Agent(这样不用每次输入密码)
ssh-add ~/.ssh/id_ed25519
```

**测试 SSH 连接：**

```bash
# 测试 GitHub 连接
ssh -T git@github.com
# 成功输出：Hi username! You've successfully authenticated...

# 测试 GitLab 连接
ssh -T git@gitlab.com

# 测试时显示详细调试信息
ssh -vT git@github.com
```

**多账号 SSH 配置(~/.ssh/config)：**

```bash
# 编辑 SSH 配置文件
vim ~/.ssh/config
```



```txt
# GitHub 个人账号
Host github.com
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519_github

# GitHub 公司账号
Host github-work
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519_work

# GitLab
Host gitlab.com
    HostName gitlab.com
    User git
    IdentityFile ~/.ssh/id_ed25519_gitlab
    ServerAliveInterval 60
```



```bash
# 使用公司账号克隆仓库(使用自定义 Host)
git clone git@github-work:company/project.git
```

------

# 3. Git 基本概念

## 3.1 三个区域

理解 Git 的三个区域是掌握 Git 的关键：

```txt
┌─────────────────────────────────────────────────────────────┐
│                        工作区 (Working Directory)            │
│              你实际编辑文件的地方，就是项目文件夹              │
└────────────────────────┬────────────────────────────────────┘
                         │ git add
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                      暂存区 (Staging Area / Index)           │
│          临时存放即将提交的变更，位于 .git/index 文件         │
└────────────────────────┬────────────────────────────────────┘
                         │ git commit
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                       仓库 (Repository)                      │
│             永久保存提交历史，位于 .git/ 目录                 │
└─────────────────────────────────────────────────────────────┘
```

## 3.2 文件的四种状态

```txt
未跟踪 (Untracked)
    │
    │  git add
    ▼
已暂存 (Staged)
    │
    │  git commit
    ▼
已提交/未修改 (Committed/Unmodified)
    │
    │  编辑文件
    ▼
已修改 (Modified)
    │
    │  git add
    └──────────────► 已暂存 (Staged)
```

| 状态   | 说明                           |
| ------ | ------------------------------ |
| 未追踪 | 新文件，Git 尚未跟踪           |
| 摆拍   | 已 `git add`，等待提交         |
| 修改的 | 已跟踪文件发生了修改，但未暂存 |
| 坚定的 | 文件已安全保存在本地数据库     |

## 3.3 .git 目录结构

```txt
.git/
├── HEAD           # 指向当前分支的指针
├── config         # 仓库级配置文件
├── index          # 暂存区数据
├── COMMIT_EDITMSG # 最近一次提交的 message
├── objects/       # Git 对象数据库(存储所有数据)
│   ├── pack/      # 打包压缩的对象
│   └── info/
├── refs/          # 引用(分支、标签等)
│   ├── heads/     # 本地分支
│   ├── remotes/   # 远程分支
│   └── tags/      # 标签
├── logs/          # 引用变更历史(reflog 数据)
└── hooks/         # Git 钩子脚本目录
```

## 3.4 Git 对象模型

Git 本质上是一个内容寻址文件系统，有四种对象类型：

| 对象类型 | 说明                                          |
| -------- | --------------------------------------------- |
| 斑点     | 存储文件内容                                  |
| 树       | 存储目录结构(引用 blob 和其他 tree)           |
| 犯罪     | 存储提交信息(引用 tree，包含作者、时间、消息) |
| 标签     | 存储标签信息(引用 commit)                     |

------

# 4. 常用命令详解

## 4.1 初始化仓库

```bash
# 在当前目录初始化一个新的 Git 仓库
# 会创建 .git 隐藏目录
git init

# 在指定目录初始化仓库
git init my-project

# 初始化裸仓库(没有工作区，通常用作远程仓库服务器)
# --bare: 创建裸仓库，约定俗成以 .git 结尾命名
git init --bare project.git

# 指定初始分支名称
git init -b main
git init --initial-branch=main
```

## 4.2 克隆仓库

```bash
# 基本克隆(克隆到当前目录下的同名文件夹)
git clone https://github.com/user/repo.git

# 克隆到指定目录名
git clone https://github.com/user/repo.git my-folder

# 使用 SSH 协议克隆(需配置 SSH 密钥)
git clone git@github.com:user/repo.git

# 克隆指定分支(-b 或 --branch)
git clone -b develop https://github.com/user/repo.git

# 浅克隆：只克隆最近 N 次提交(减少下载量，加快速度)
# --depth: 指定历史深度
git clone --depth 1 https://github.com/user/repo.git

# 克隆包含子模块的仓库
# --recurse-submodules: 自动初始化并更新子模块
git clone --recurse-submodules https://github.com/user/repo.git

# 克隆后只获取单个分支(减少带宽)
# --single-branch: 只克隆指定分支
git clone --single-branch -b main https://github.com/user/repo.git

# 使用部分克隆(Git 2.22+，按需下载对象)
git clone --filter=blob:none https://github.com/user/repo.git
```

## 4.3 查看状态

```bash
# 查看工作区和暂存区的状态(标准格式)
git status

# 短格式输出(更简洁)
# ?? = 未跟踪  A = 已暂存新文件  M = 已修改  D = 已删除
git status -s
git status --short

# 显示分支信息的短格式
git status -sb

# 忽略子模块状态变化
git status --ignore-submodules
```

**输出说明：**

```text
On branch main                          # 当前分支
Your branch is up to date with 'origin/main'.  # 与远程同步状态

Changes to be committed:               # 暂存区(已 add 未 commit)
  (use "git restore --staged <file>..." to unstage)
        new file:   newfile.txt        # 新增文件
        modified:   README.md          # 修改的文件

Changes not staged for commit:         # 工作区(已修改未 add)
  (use "git add <file>..." to update what will be committed)
        modified:   src/main.js        # 已修改但未暂存

Untracked files:                       # 未跟踪的新文件
  (use "git add <file>..." to include in what will be committed)
        temp.txt
```

## 4.4 添加文件到暂存区

```bash
# 添加指定文件到暂存区
git add filename.txt

# 添加多个指定文件
git add file1.txt file2.txt file3.js

# 添加当前目录下所有变更(新增、修改、删除)
git add .

# 添加所有变更(包括根目录，等同于 git add .)
git add -A
git add --all

# 只添加已跟踪文件的修改和删除(不包含新文件)
git add -u
git add --update

# 添加指定目录下的所有文件
git add src/

# 使用通配符添加特定类型文件
git add *.js
git add **/*.test.js  # 递归匹配所有子目录中的测试文件

# 交互式添加(可以选择部分文件)
git add -i
git add --interactive

# 补丁模式：交互式选择文件的部分内容(hunk)添加
# 这个命令非常有用，可以将一个文件的不同修改分多次提交
# y=暂存该块 n=跳过 s=拆分 e=手动编辑 q=退出
git add -p
git add --patch
```

## 4.5 提交

```bash
# 提交暂存区内容，会打开编辑器填写提交信息
git commit

# 直接指定提交信息(-m = --message)
git commit -m "feat: add user login functionality"

# 多行提交信息(第一行为标题，空行后为正文)
git commit -m "feat: add user login" -m "- Add JWT authentication
- Add password encryption
- Add session management"

# 跳过 git add，直接提交所有已跟踪文件的修改
# 注意：新文件(Untracked)不会被包含
git commit -a -m "fix: update user model"
git commit --all -m "fix: update user model"

# 修改最后一次提交(未推送前使用)
# 可以修改提交信息或追加暂存区的内容
# --amend: 修正最近一次提交
git commit --amend
git commit --amend -m "fix: correct commit message"

# 修改最后一次提交但不修改提交信息
git commit --amend --no-edit

# 修改提交时间
git commit --amend --date="2024-01-15T10:30:00"

# 指定提交作者(临时覆盖全局配置)
git commit --author="Other Dev <other@example.com>" -m "chore: initial setup"

# 创建空提交(常用于触发 CI/CD 或标记重要节点)
git commit --allow-empty -m "chore: trigger CI pipeline"

# 提交时跳过 pre-commit 钩子(谨慎使用)
git commit --no-verify -m "fix: hotfix skip hooks"

# 签名提交(需要配置 GPG 密钥)
git commit -S -m "feat: signed commit"
```

**提交信息规范(Conventional Commits)：**

```txt
<类型>[可选范围]: <描述>

[可选正文]

[可选脚注]
```

| 类型       | 说明                   |
| ---------- | ---------------------- |
| `feat`     | 新功能                 |
| `fix`      | 修复 Bug               |
| `docs`     | 文档变更               |
| `style`    | 代码格式(不影响逻辑)   |
| `refactor` | 代码重构               |
| `perf`     | 性能优化               |
| `test`     | 添加测试               |
| `chore`    | 构建过程或辅助工具变更 |
| `ci`       | CI 配置变更            |
| `revert`   | 回滚提交               |

## 4.6 查看差异

```bash
# 查看工作区与暂存区的差异(未 add 的修改)
git diff

# 查看暂存区与最新提交的差异(已 add 未 commit 的修改)
git diff --staged
git diff --cached  # 等价命令

# 查看工作区与最新提交的差异(包含已暂存和未暂存)
git diff HEAD

# 查看指定文件的差异
git diff src/main.js

# 比较两个分支之间的差异
git diff main develop

# 比较两个提交之间的差异
git diff abc1234 def5678

# 只显示差异的文件名(不显示具体内容)
git diff --name-only

# 显示差异文件名及变更状态(A=新增 M=修改 D=删除)
git diff --name-status

# 显示统计信息(每个文件的增删行数)
git diff --stat

# 使用单词级别的差异对比(而非行级别)
git diff --word-diff

# 忽略空白字符变化
git diff -w
git diff --ignore-all-space

# 忽略行尾空白
git diff --ignore-space-at-eol
```

## 4.7 删除和移动文件

```bash
# 删除文件(同时从工作区和暂存区删除)
# 等同于：rm file.txt && git add file.txt
git rm file.txt

# 强制删除(文件有未提交的修改时)
git rm -f file.txt

# 只从暂存区删除(保留工作区文件)
# 常用于：误将某文件 add 到暂存区，或将文件加入 .gitignore
git rm --cached file.txt

# 递归删除目录
git rm -r old-directory/

# 使用通配符删除
git rm *.log

# 移动/重命名文件
# 等同于：mv old.txt new.txt && git rm old.txt && git add new.txt
git mv old-filename.txt new-filename.txt

# 移动文件到其他目录
git mv src/util.js lib/util.js
```

# 5. 分支管理

## 5.1 分支基本操作

```bash
# 查看本地所有分支(当前分支前有 * 号)
git branch

# 查看所有分支(包含远程分支)
git branch -a
git branch --all

# 查看远程分支
git branch -r
git branch --remotes

# 查看分支及最新提交信息
git branch -v
git branch --verbose

# 查看分支及与上游分支的关系
git branch -vv

# 创建新分支(不切换)
git branch feature/user-auth

# 基于指定提交创建分支
git branch hotfix/bug-fix abc1234

# 基于远程分支创建本地分支
git branch feature/login origin/feature/login

# 删除本地分支(已合并的分支)
git branch -d feature/login

# 强制删除本地分支(未合并也删除，谨慎使用)
git branch -D feature/login-abandoned

# 重命名分支
git branch -m old-branch-name new-branch-name

# 重命名当前分支
git branch -m new-name

# 设置分支的上游(跟踪)分支
git branch -u origin/main
git branch --set-upstream-to=origin/main

# 取消设置上游分支
git branch --unset-upstream

# 查看已合并到当前分支的分支列表
git branch --merged

# 查看未合并到当前分支的分支列表
git branch --no-merged
```

## 5.2 切换分支

```bash
# 切换到已有分支
git checkout branch-name

# 创建并切换到新分支(-b = 创建 + 切换)
git checkout -b feature/new-feature

# 基于远程分支创建并切换(自动设置跟踪)
git checkout -b feature/login origin/feature/login

# 切换到上一个分支(- 表示上一个分支，类似 cd -)
git checkout -

# 新版推荐：使用 switch 命令切换分支(Git 2.23+)
git switch branch-name

# 创建并切换(-c = create)
git switch -c feature/new-feature

# 基于远程分支创建并切换
git switch -c feature/login --track origin/feature/login

# 切换到上一个分支
git switch -
```

## 5.3 合并分支

```bash
# 将指定分支合并到当前分支
# 默认使用 fast-forward(如果可以)
git merge feature/user-auth

# 禁用 fast-forward，强制创建合并提交(保留分支历史)
# --no-ff: 即使可以 fast-forward 也创建 merge commit
git merge --no-ff feature/user-auth

# 合并时自动生成提交信息
git merge --no-ff -m "Merge feature/user-auth into main" feature/user-auth

# 只使用 fast-forward 合并(如果不能 fast-forward 则报错)
git merge --ff-only feature/hotfix

# Squash 合并：将目标分支所有提交压缩为一个(不自动提交)
# 适合将功能分支的多个零碎提交整合为一个整洁的提交
git merge --squash feature/messy-branch
git commit -m "feat: implement user authentication"  # 手动提交

# 合并时出现冲突后，放弃合并恢复原状
git merge --abort

# 合并远程分支
git merge origin/main

# 合并指定提交(cherry-pick 更适合，见下方)
```

**解决合并冲突：**

```bash
# 1. 查看冲突文件
git status

# 2. 冲突文件内容格式：
# <<<<<<< HEAD          ← 当前分支(HEAD)的内容
# 当前分支的代码
# =======               ← 分隔符
# 要合并分支的代码
# >>>>>>> feature/xxx   ← 待合并分支的内容

# 3. 手动编辑文件解决冲突(保留需要的代码，删除冲突标记)

# 4. 将解决后的文件标记为已解决
git add resolved-file.txt

# 5. 完成合并提交
git commit

# 使用图形化工具解决冲突
git mergetool

# 解决冲突时选择使用"我们的"版本(当前分支)
git checkout --ours conflicted-file.txt

# 解决冲突时选择使用"他们的"版本(合并进来的分支)
git checkout --theirs conflicted-file.txt
```

------

## 5.4 变基(Rebase)

> ⚠️ **黄金法则：不要对已推送到公共仓库的提交进行 rebase！**

```bash
# 将当前分支变基到目标分支
# 作用：将当前分支的提交"移植"到目标分支的顶端
git rebase main

# 变基指定分支到目标分支
git rebase main feature/login

# 变基时出现冲突后的处理：
# 1. 解决冲突文件
# 2. 标记已解决
git add resolved-file.txt
# 3. 继续变基
git rebase --continue
# 或者跳过当前提交(该提交的修改已在目标分支存在)
git rebase --skip
# 或者终止变基，恢复原状
git rebase --abort

# 交互式变基(最强大的历史整理工具)
# 对最近 3 个提交进行整理
# -i: 交互模式  HEAD~3: 最近3个提交
git rebase -i HEAD~3

# 对指定提交之后的所有提交进行整理
git rebase -i abc1234

# 交互式变基命令说明：
# pick   = 保留该提交不变
# reword = 保留提交，但修改提交信息
# edit   = 保留提交，但暂停以便修改内容
# squash = 将该提交合并到前一个提交(保留两者信息)
# fixup  = 将该提交合并到前一个提交(丢弃该提交信息)
# drop   = 删除该提交
# exec   = 执行 shell 命令

# 使用 rebase 保持线性历史(fetch 后使用)
git pull --rebase origin main
```

**merge vs rebase 对比：**

```
merge(保留完整历史):
A---B---C  main
     \
      D---E  feature

合并后:
A---B---C---F  main
     \     /
      D---E

rebase(线性历史):
A---B---C  main
         \
          D'--E'  feature(提交被重写)
```

## 5.5 Cherry-pick(拣选提交)

```bash
# 将指定提交应用到当前分支
# 适合从其他分支挑选特定修复应用到当前分支
git cherry-pick abc1234

# 拣选多个提交
git cherry-pick abc1234 def5678

# 拣选一个范围内的提交(不含 start，含 end)
git cherry-pick start..end

# 拣选后不自动提交(留在暂存区供检查)
git cherry-pick -n abc1234
git cherry-pick --no-commit abc1234

# 拣选并保留原始提交信息(包含原 commit hash)
git cherry-pick -x abc1234

# 拣选时出现冲突的处理
git cherry-pick --continue   # 解决冲突后继续
git cherry-pick --skip       # 跳过当前提交
git cherry-pick --abort      # 终止并恢复原状
```

# 6. 远程仓库操作

## 6.1 管理远程仓库

```bash
# 查看远程仓库列表
git remote

# 查看远程仓库详细信息(URL、fetch/push 地址)
git remote -v
git remote --verbose

# 添加远程仓库
# origin 是默认的远程仓库别名(可以自定义)
git remote add origin https://github.com/user/repo.git

# 添加多个远程仓库
git remote add upstream https://github.com/original/repo.git  # 原始仓库(fork 场景)
git remote add backup git@backup-server:user/repo.git

# 查看某个远程仓库的详细信息
git remote show origin

# 修改远程仓库 URL
git remote set-url origin https://github.com/user/new-repo.git

# 将 HTTPS URL 改为 SSH URL
git remote set-url origin git@github.com:user/repo.git

# 重命名远程仓库别名
git remote rename origin old-origin

# 删除远程仓库配置(只删除本地配置，不影响远程)
git remote remove backup
git remote rm backup

# 清理已删除的远程分支引用(同步远程删除状态)
git remote prune origin
```

------

## 6.2 获取与拉取

```bash
# fetch：获取远程最新数据，但不合并到本地分支
# 下载后存储在 origin/branch-name 形式的远程跟踪分支
git fetch origin

# 获取所有远程仓库的更新
git fetch --all

# 获取并清理本地已删除的远程分支引用
git fetch -p origin
git fetch --prune origin

# 获取指定远程分支
git fetch origin main

# 获取所有标签
git fetch --tags origin

# pull：获取远程数据并合并到当前分支
# 等同于：git fetch origin + git merge origin/current-branch
git pull

# pull 并使用 rebase 代替 merge(保持线性历史)
git pull --rebase origin main

# 拉取指定远程分支并合并
git pull origin develop

# 拉取并强制覆盖本地(谨慎使用，会丢失本地提交)
# 先 fetch，再强制重置
git fetch origin
git reset --hard origin/main

# 设置 pull 默认使用 rebase
git config --global pull.rebase true
```

**fetch vs pull：**

```bash
git fetch:
  remote: A---B---C (origin/main)
  local:  A---B     (main)

  执行后:
  origin/main 更新为 C，但本地 main 不变
  允许你先检查变更再决定是否合并

git pull:
  自动合并，适合独立分支开发
  团队协作推荐先 fetch 后手动 merge/rebase
```

## 6.3 推送

```bash
# 推送本地分支到远程仓库
git push origin main

# 推送当前分支到同名远程分支
git push

# 首次推送并设置上游跟踪分支(之后 git push 即可)
# -u = --set-upstream
git push -u origin main
git push --set-upstream origin main

# 推送本地分支到不同名的远程分支
git push origin local-branch:remote-branch

# 推送所有本地分支
git push --all origin

# 推送所有标签
git push --tags origin

# 推送指定标签
git push origin v1.0.0

# 强制推送(⚠️ 危险操作，会覆盖远程历史)
# 通常用于 rebase 后更新远程分支，严禁在公共分支使用
git push --force origin feature/my-branch
git push -f origin feature/my-branch

# 更安全的强制推送：只有远程没有新提交时才强制推送
# --force-with-lease: 如果远程有他人新提交则拒绝(推荐替代 -f)
git push --force-with-lease origin feature/my-branch

# 删除远程分支
git push origin --delete feature/old-branch
git push origin :feature/old-branch  # 等价的旧语法

# 删除远程标签
git push origin --delete v1.0.0-beta
git push origin :refs/tags/v1.0.0-beta

# 推送但不触发远程钩子(如 CI/CD)
git push --no-verify origin feature/wip
```

# 7. 日志与版本回退

## 7.1 查看日志

```bash
# 查看提交历史(默认显示：hash、作者、日期、提交信息)
git log

# 单行格式显示(--oneline：简短hash + 提交信息)
git log --oneline

# 图形化显示分支合并历史
git log --graph

# 显示所有分支的图形化日志(最常用的美化格式)
git log --oneline --graph --decorate --all

# 显示最近 N 条提交
git log -5
git log -n 5

# 显示每次提交的具体改动(diff)
git log -p
git log --patch

# 显示每次提交的文件变更统计
git log --stat

# 显示每次提交变更的文件名
git log --name-only

# 显示变更文件名及状态
git log --name-status

# 按作者筛选
git log --author="John"
git log --author="john@example.com"

# 按日期范围筛选
git log --after="2024-01-01"
git log --before="2024-12-31"
git log --after="2024-01-01" --before="2024-06-30"
git log --since="2 weeks ago"
git log --until="yesterday"

# 按提交信息关键字搜索
git log --grep="login"
git log --grep="fix" --grep="bug" --all-match  # 同时匹配多个关键字

# 按文件搜索(只显示影响该文件的提交)
git log -- src/main.js
git log --follow -- old-name.js  # --follow: 跟踪文件重命名

# 按内容变更搜索(搜索增加或删除了指定字符串的提交)
# -S: 搜索新增或删除了指定字符串的提交(pickaxe 搜索)
git log -S "function login"

# -G: 使用正则表达式搜索
git log -G "def.*login"

# 查看两个分支间的差异提交
git log main..feature/login      # feature/login 有但 main 没有的提交
git log main...feature/login     # 两个分支各自独有的提交(三点)

# 自定义格式输出
git log --pretty=format:"%h - %an, %ar : %s"
# 格式说明：
# %H = 完整 commit hash
# %h = 短 commit hash
# %an = 作者名
# %ae = 作者邮箱
# %ad = 提交日期(--date 控制格式)
# %ar = 相对时间(如 2 days ago)
# %cn = 提交者名
# %s  = 提交信息标题
# %b  = 提交信息正文

# 设置日期格式
git log --date=short          # 2024-01-15
git log --date=format:"%Y/%m/%d %H:%M"  # 自定义格式

# 美化日志(推荐设置为别名)
git log --oneline --graph --decorate --all
```

**设置美化日志别名：**

```bash
git config --global alias.lg "log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit"
# 使用：git lg
```

## 7.2 查看历史操作记录(reflog)

```bash
# 查看所有引用变更记录(包括已删除的提交，非常有用)
# reflog 是你的后悔药，几乎所有误操作都可以通过 reflog 找回
git reflog

# 查看指定分支的 reflog
git reflog show main

# 查看最近 10 条 reflog
git reflog -10

# 根据 reflog 恢复误删除的分支
# 先找到被删除分支的最后一次提交 hash
git reflog
# 然后基于该 hash 创建分支
git branch recovered-branch HEAD@{3}
```

## 7.3 版本回退

理解三种回退方式的区别：

```txt
HEAD~1 表示父提交，HEAD~2 表示祖父提交，以此类推
也可以使用 commit hash 代替 HEAD~N
```

### reset - 重置(移动 HEAD 指针)

```bash
# --soft: 只移动 HEAD，暂存区和工作区不变(修改变为已暂存状态)
# 适合：撤销提交，但保留修改并重新提交
git reset --soft HEAD~1

# --mixed(默认): 移动 HEAD，重置暂存区，工作区不变(修改变为未暂存)
# 适合：撤销 add 和 commit，保留文件修改
git reset HEAD~1
git reset --mixed HEAD~1

# --hard: 移动 HEAD，重置暂存区和工作区(所有修改丢失)
# ⚠️ 危险操作！会丢失工作区修改
# 适合：彻底丢弃某次提交及之后的所有修改
git reset --hard HEAD~1

# 回退到指定 commit
git reset --hard abc1234

# 回退到远程分支的状态(丢弃本地所有超前提交)
git reset --hard origin/main

# 仅将指定文件从暂存区移出(不影响工作区)
# 等同于：git restore --staged filename
git reset HEAD filename.txt
git reset -- filename.txt

# 用 reflog 找回 hard reset 后"丢失"的提交
git reflog
git reset --hard HEAD@{2}  # 恢复到 reflog 中指定的状态
```

**reset 三种模式对比：**

| 模式            | 头   | 暂存区 | 工作区 | 常见用途     |
| --------------- | ---- | ------ | ------ | ------------ |
| `--soft`        | 移动 | 不变   | 不变   | 合并多个提交 |
| `--mixed`(默认) | 移动 | 重置   | 不变   | 撤销 add     |
| `--hard`        | 移动 | 重置   | 重置   | 彻底丢弃修改 |

### revert - 回滚(创建反向提交)

```bash
# 创建一个新提交来撤销指定提交的修改
# 不会改变历史，适合已推送到远程的提交
git revert abc1234

# 撤销最近一次提交
git revert HEAD

# 撤销但不自动创建提交(将修改放入暂存区)
git revert -n abc1234
git revert --no-commit abc1234

# 撤销一个范围内的提交
git revert HEAD~3..HEAD

# 撤销合并提交(需指定保留哪个父提交)
# -m 1: 保留第一个父提交(主分支)
git revert -m 1 merge-commit-hash
```

**reset vs revert 选择：**

```txt
本地未推送的提交 → 使用 reset(可以重写历史)
已推送的公共提交 → 使用 revert(不破坏历史，添加新提交)
```

### restore - 恢复(Git 2.23+)

```bash
# 丢弃工作区的修改(恢复到暂存区/最新提交的状态)
git restore filename.txt

# 丢弃所有工作区修改
git restore .

# 将文件从暂存区撤回工作区(撤销 git add)
git restore --staged filename.txt
git restore --staged .  # 撤销所有已暂存文件

# 同时撤销暂存区和工作区(相当于 reset --hard 单个文件)
git restore --staged --worktree filename.txt

# 从指定提交恢复文件到工作区
git restore --source=HEAD~2 filename.txt

# 从指定分支恢复文件
git restore --source=main -- src/config.js
```

# 8. 标签管理

## 8.1 创建标签

```bash
# 创建轻量标签(lightweight)：只是一个指向提交的引用
git tag v1.0.0

# 为指定提交创建轻量标签
git tag v1.0.0 abc1234

# 创建附注标签(annotated)：包含完整元数据，推荐用于发布
# -a: 创建附注标签  -m: 标签信息
git tag -a v1.0.0 -m "Release version 1.0.0"

# 为指定提交创建附注标签
git tag -a v1.0.0 -m "Release 1.0.0" abc1234

# 创建带签名的标签(需要 GPG 密钥)
git tag -s v1.0.0 -m "Signed release 1.0.0"
```

## 8.2 查看标签

```bash
# 列出所有标签
git tag
git tag -l
git tag --list

# 按模式过滤标签(需要加 -l 才能使用通配符)
git tag -l "v1.*"
git tag -l "v2.0.*"

# 查看标签详细信息(附注标签会显示创建信息)
git show v1.0.0

# 查看所有标签及其对应的提交
git log --oneline --tags --no-walk
```

## 8.3 推送标签

```bash
# 推送单个标签到远程
git push origin v1.0.0

# 推送所有本地标签到远程
git push origin --tags

# 推送所有附注标签(不包含轻量标签)
git push origin --follow-tags
```

## 8.4 删除标签

```bash
# 删除本地标签
git tag -d v1.0.0-beta
git tag --delete v1.0.0-beta

# 删除远程标签(两种方式等价)
git push origin --delete v1.0.0-beta
git push origin :refs/tags/v1.0.0-beta
```

## 8.5 检出标签

```bash
# 检出标签(会进入"分离 HEAD"状态)
git checkout v1.0.0

# 基于标签创建新分支(推荐，避免分离 HEAD)
git checkout -b hotfix/v1.0.1 v1.0.0
git switch -c hotfix/v1.0.1 v1.0.0
```

# 9. Git 忽略规则

## 9.1 .gitignore 文件

```bash
# 在项目根目录创建 .gitignore 文件
touch .gitignore

# .gitignore 生效范围：
# - 项目根目录的 .gitignore 对整个项目生效
# - 子目录中的 .gitignore 只对该子目录生效
# - 只对【未跟踪】的文件生效，已跟踪文件需先移除再忽略
```

**常见 .gitignore 规则语法：**

```.gitignore
# ========================
# 注释使用 # 号
# ========================

# 忽略指定文件
secret.txt
config/database.yml

# 忽略所有 .log 扩展名文件
*.log

# 忽略所有 .tmp 文件(任意目录下)
**/*.tmp

# 忽略指定目录(/ 结尾表示目录)
node_modules/
dist/
build/
.cache/

# 忽略任意目录下的 debug 文件夹
**/debug/

# 使用 ! 取反(排除例外，不忽略)
*.log
!important.log       # 但不忽略 important.log

# 忽略根目录下的 TODO，但不忽略子目录的 TODO
/TODO

# 忽略 doc 目录下的所有 .txt(不递归子目录)
doc/*.txt

# 忽略 doc 目录及其子目录下的所有 .pdf
doc/**/*.pdf

# 使用 ? 匹配单个字符
temp?.txt           # 匹配 temp1.txt, tempA.txt 等

# 使用 [] 匹配字符范围
*.[oa]              # 匹配 .o 或 .a 文件
```

**常用项目 .gitignore 模板：**

```.gitignore
# ========================
# 操作系统生成文件
# ========================
.DS_Store           # macOS
.DS_Store?
._*
.Spotlight-V100
.Trashes
Thumbs.db           # Windows
ehthumbs.db
desktop.ini

# ========================
# 编辑器/IDE 文件
# ========================
.vscode/
!.vscode/settings.json    # 团队共享 VS Code 配置
!.vscode/extensions.json  # 团队共享扩展推荐
.idea/              # JetBrains IDE
*.swp               # Vim
*.swo
*~                  # Emacs 备份文件
.project            # Eclipse
.classpath

# ========================
# Node.js 项目
# ========================
node_modules/
npm-debug.log*
yarn-debug.log*
yarn-error.log*
.npm
.env                # 环境变量(含敏感信息，必须忽略！)
.env.local
.env.*.local
dist/
build/
coverage/           # 测试覆盖率报告
.nyc_output

# ========================
# Python 项目
# ========================
__pycache__/
*.py[cod]
*$py.class
*.so
.Python
venv/
env/
ENV/
.env
*.egg-info/
dist/
build/
.pytest_cache/
.coverage
htmlcov/

# ========================
# Java 项目
# ========================
*.class
*.jar
*.war
*.ear
target/
.mvn/
!.mvn/wrapper/
*.iml

# ========================
# 日志和临时文件
# ========================
*.log
logs/
tmp/
temp/
*.tmp
*.bak
*.backup
*.pid
```

## 9.2 忽略规则管理命令

```bash
# 检查文件为何被忽略(找出匹配的忽略规则)
git check-ignore -v filename.txt

# 检查某路径是否被忽略
git check-ignore -v src/secret.key

# 强制添加被忽略的文件(-f = --force)
git add -f ignored-but-needed.txt

# 移除已跟踪文件的跟踪(添加到忽略后使用)
# 场景：将已提交的文件加入 .gitignore，需先移除追踪
git rm --cached sensitive-config.txt
git rm -r --cached node_modules/  # 递归移除目录
git add .gitignore
git commit -m "chore: stop tracking sensitive files"

# 全局 .gitignore(适用于所有仓库，如 IDE 文件)
git config --global core.excludesfile ~/.gitignore_global
# 然后编辑 ~/.gitignore_global 添加全局忽略规则
```

**三种忽略规则来源(优先级从高到低)：**

| 来源              | 文件位置              | 特点                   |
| ----------------- | --------------------- | ---------------------- |
| 命令行            | -                     | 最高优先级             |
| 项目 .gitignore   | 各目录下              | 随仓库提交，团队共享   |
| .git/info/exclude | 仓库内                | 不随仓库提交，个人使用 |
| 全局 gitignore    | `~/.gitignore_global` | 适用于所有仓库         |

# 10. 常见工作流

## 10.1 Git Flow(功能强大，适合版本发布型项目)

```txt
主要分支：
  main/master  ← 生产环境代码，只能从 release/hotfix 合并
  develop      ← 开发集成分支，功能分支从这里创建

支持分支：
  feature/*    ← 新功能开发
  release/*    ← 发布准备
  hotfix/*     ← 生产环境紧急修复
```

```bash
# ========== 功能开发流程 ==========

# 1. 从 develop 创建功能分支
git checkout develop
git pull origin develop
git checkout -b feature/user-authentication

# 2. 开发功能，提交代码
git add .
git commit -m "feat: add JWT authentication"
git commit -m "feat: add password hashing"

# 3. 推送功能分支
git push -u origin feature/user-authentication

# 4. 功能完成，合并回 develop(通常通过 Pull Request)
git checkout develop
git merge --no-ff feature/user-authentication
git push origin develop

# 5. 删除功能分支
git branch -d feature/user-authentication
git push origin --delete feature/user-authentication

# ========== 发布流程 ==========

# 1. 从 develop 创建 release 分支
git checkout develop
git checkout -b release/1.2.0

# 2. 在 release 分支上做最后调整(bug fix、版本号更新等)
vim package.json  # 更新版本号
git commit -m "chore: bump version to 1.2.0"

# 3. 合并到 main 并打标签
git checkout main
git merge --no-ff release/1.2.0
git tag -a v1.2.0 -m "Release version 1.2.0"
git push origin main --tags

# 4. 同时合并回 develop(保持同步)
git checkout develop
git merge --no-ff release/1.2.0
git push origin develop

# 5. 删除 release 分支
git branch -d release/1.2.0

# ========== 热修复流程 ==========

# 1. 从 main 创建 hotfix 分支
git checkout main
git checkout -b hotfix/fix-critical-bug

# 2. 修复 bug
git commit -m "fix: resolve critical security vulnerability"

# 3. 合并到 main 并打标签
git checkout main
git merge --no-ff hotfix/fix-critical-bug
git tag -a v1.2.1 -m "Hotfix 1.2.1"
git push origin main --tags

# 4. 同时合并到 develop
git checkout develop
git merge --no-ff hotfix/fix-critical-bug
git push origin develop

# 5. 删除 hotfix 分支
git branch -d hotfix/fix-critical-bug
```

## 10.2 GitHub Flow(简单高效，适合持续部署项目)

```tex
核心理念：main 分支始终可部署，功能开发用 Pull Request 进行 Code Review
```

```bash
# 1. 从最新的 main 创建功能分支
git checkout main
git pull origin main
git checkout -b feature/add-search-function

# 2. 开发功能，频繁提交
git add .
git commit -m "feat: add search input component"
git add .
git commit -m "feat: implement search API integration"
git add .
git commit -m "test: add search unit tests"

# 3. 推送分支并创建 Pull Request(在 GitHub 上操作)
git push -u origin feature/add-search-function
# 在 GitHub 上创建 PR，指定 Reviewers 进行 Code Review

# 4. Review 通过后合并(通常在 GitHub 上点击 Merge 按钮)
# 也可以在本地操作：
git checkout main
git merge --no-ff feature/add-search-function
git push origin main

# 5. 立即部署(CI/CD 自动触发)

# 6. 清理分支
git branch -d feature/add-search-function
git push origin --delete feature/add-search-function
```

## 10.3 Fork 工作流(适合开源项目贡献)

```bash
# 1. Fork 原始仓库(在 GitHub 上点击 Fork)

# 2. 克隆你的 Fork
git clone git@github.com:your-username/original-repo.git
cd original-repo

# 3. 添加原始仓库为 upstream
git remote add upstream git@github.com:original-owner/original-repo.git

# 4. 创建功能分支进行开发
git checkout -b fix/typo-in-readme

# 5. 开发并提交
git add README.md
git commit -m "docs: fix typo in installation section"

# 6. 在推送前，先同步原始仓库的最新变更
git fetch upstream
git rebase upstream/main   # 或 git merge upstream/main

# 7. 推送到你的 Fork
git push origin fix/typo-in-readme

# 8. 在 GitHub 上向原始仓库提交 Pull Request

# 9. 日常同步上游变更
git fetch upstream
git checkout main
git merge upstream/main
git push origin main
```

## 10.4 Stash(暂存工作区修改)

```bash
# 场景：当前在功能分支开发到一半，突然需要切换到其他分支处理紧急问题

# 将当前工作区和暂存区的修改保存到 stash 栈
git stash
git stash save  # 等价命令

# 保存时添加描述信息(推荐)
git stash save "feat: half-done user login form"
git stash push -m "feat: half-done user login form"

# 保存包含未跟踪文件(默认不保存新文件)
git stash -u
git stash --include-untracked

# 保存所有(包括被忽略的文件)
git stash -a
git stash --all

# 交互式选择要保存的修改
git stash -p
git stash --patch

# 查看 stash 列表
git stash list
# 输出：
# stash@{0}: On feature/login: feat: half-done user login form
# stash@{1}: On main: WIP quick fix

# 查看 stash 内容
git stash show           # 查看最新 stash 的文件列表
git stash show -p        # 查看详细 diff
git stash show stash@{1} # 查看指定 stash

# 恢复 stash(应用并保留 stash 记录)
git stash apply          # 应用最新的 stash
git stash apply stash@{2}  # 应用指定的 stash

# 恢复 stash(应用并删除 stash 记录)
git stash pop            # 应用最新 stash 并删除
git stash pop stash@{1}  # 应用指定 stash 并删除

# 删除 stash
git stash drop           # 删除最新 stash
git stash drop stash@{1} # 删除指定 stash

# 清空所有 stash
git stash clear

# 从 stash 创建新分支(避免应用时的冲突)
git stash branch feature/new-branch stash@{0}
```

## 10.5 Worktree(多工作区)

```bash
# 场景：需要同时在多个分支上工作，但不想频繁切换分支

# 查看所有工作区
git worktree list

# 添加新工作区(检出指定分支到指定目录)
git worktree add ../project-hotfix hotfix/critical-bug

# 基于新分支添加工作区
git worktree add -b feature/new-feature ../project-feature main

# 工作完成后移除工作区目录并清理
rm -rf ../project-hotfix
git worktree prune   # 清理不存在的工作区记录
```

# 11. 常见问题

## 11.1 撤销操作

**Q: 如何撤销工作区的修改(未 add)？**

```bash
# 恢复单个文件
git restore filename.txt     # 推荐(Git 2.23+)
git checkout -- filename.txt  # 旧版写法

# 恢复所有文件
git restore .
git checkout -- .
```

**Q: 如何撤销暂存区的文件(已 add 未 commit)？**

```bash
# 将文件从暂存区移出(修改保留在工作区)
git restore --staged filename.txt  # 推荐
git reset HEAD filename.txt         # 旧版写法

# 将所有文件从暂存区移出
git restore --staged .
```

**Q: 如何修改最后一次提交？**

```bash
# 修改提交信息
git commit --amend -m "new commit message"

# 追加文件到最后一次提交(不修改提交信息)
git add forgotten-file.txt
git commit --amend --no-edit
```

**Q: 如何撤销已推送的提交？**

```bash
# 使用 revert 创建反向提交(安全，推荐)
git revert HEAD       # 撤销最近一次
git revert abc1234    # 撤销指定提交
git push origin main

# 或使用 reset + 强制推送(危险！仅个人分支使用)
git reset --hard HEAD~1
git push --force-with-lease origin feature/my-branch
```

## 11.2 解决常见错误

**Q: 推送时提示 "rejected - non-fast-forward"**

```bash
# 原因：远程有你本地没有的提交
# 解决方案一：先拉取再推送
git pull --rebase origin main
git push origin main

# 解决方案二：强制推送(仅确认远程新提交不重要时)
git push --force-with-lease origin main
```

**Q: 误删了分支如何恢复？**

```bash
# 1. 通过 reflog 找到被删除分支的最后一次提交 hash
git reflog | grep "branch-name"

# 2. 基于该 hash 重新创建分支
git branch recovered-branch abc1234

# 或使用一行命令
git checkout -b recovered-branch abc1234
```

**Q: 克隆/推送速度很慢？**

```bash
# 方案一：使用 SSH 代替 HTTPS
git remote set-url origin git@github.com:user/repo.git

# 方案二：设置代理
git config --global http.proxy http://127.0.0.1:7890

# 方案三：增加 HTTP 缓冲区大小
git config --global http.postBuffer 524288000  # 500MB

# 方案四：使用浅克隆
git clone --depth 1 https://github.com/user/repo.git
```

**Q: 提交时出现 "Please tell me who you are"？**

```bash
# 配置用户名和邮箱
git config --global user.name "Your Name"
git config --global user.email "your@email.com"
```

**Q: 合并时发现有大量不必要的冲突？**

```bash
# 开启 rerere(记录解决冲突的方式，下次自动应用)
git config --global rerere.enabled true

# 查看 rerere 记录
git rerere status
```

**Q: 如何找到引入 Bug 的提交？**

```bash
# 使用二分查找(bisect)快速定位 bug 引入的提交
# 1. 开始二分查找
git bisect start

# 2. 标记当前(有 bug)版本为 bad
git bisect bad

# 3. 标记已知正常的版本为 good
git bisect good v1.0.0

# 4. Git 会自动 checkout 到中间的提交，测试后标记
git bisect good   # 这个版本没有 bug
git bisect bad    # 这个版本有 bug

# 5. 重复步骤 4 直到 Git 找到第一个 bad 提交

# 6. 结束 bisect，返回原始状态
git bisect reset

# 自动化 bisect(提供测试脚本)
git bisect start HEAD v1.0.0
git bisect run npm test   # 测试脚本：成功返回0，失败返回非0
```

## 11.3 大文件处理

```bash
# 使用 Git LFS(Large File Storage)管理大文件
# 安装 Git LFS
git lfs install

# 跟踪大文件类型
git lfs track "*.psd"
git lfs track "*.zip"
git lfs track "*.mp4"

# 查看被 LFS 跟踪的文件
git lfs ls-files

# 查看 LFS 跟踪规则(存储在 .gitattributes)
cat .gitattributes

# 提交 .gitattributes
git add .gitattributes
git commit -m "chore: configure Git LFS for binary files"
```

## 11.4 实用技巧

```bash
# 查看某个文件的所有修改记录
git log --follow -p src/main.js

# 查看某行代码是谁写的(blame 追责)
git blame filename.js

# 显示更多上下文信息的 blame
git blame -L 10,20 filename.js  # 只查看第 10-20 行
git blame -w filename.js         # 忽略空白字符变化

# 清理未跟踪的文件和目录(慎用)
git clean -n           # 预演(显示将要删除什么，不实际删除)
git clean -f           # 删除未跟踪文件
git clean -fd          # 删除未跟踪文件和目录
git clean -fxd         # 删除包括 .gitignore 忽略的文件

# 压缩数据库，提高性能
git gc
git gc --aggressive    # 更强力的清理(耗时较长)

# 验证仓库完整性
git fsck

# 查看仓库大小
git count-objects -vH

# 查看当前 HEAD 指向
cat .git/HEAD
git rev-parse HEAD     # 显示当前 commit hash

# 显示某个提交的详细信息
git show abc1234
git show HEAD          # 显示最新提交
git show HEAD:filename # 显示该提交中某个文件的内容

# 对比两个分支共同祖先以来的差异
git diff main...feature/login

# 将 patch 文件应用到仓库
git apply patch-file.patch

# 创建 patch 文件(可通过邮件发送)
git format-patch HEAD~3  # 最近3次提交生成 patch

# 统计代码贡献
git shortlog -sn --no-merges   # 按提交数量统计各作者贡献
git log --author="John" --oneline | wc -l  # 统计某作者提交数

# 查找包含某字符串的提交
git log --all --source -S "todo: fix this"

# 配合 grep 使用
git log --oneline | grep "feat:"
```

## 11.5 Git Hooks(钩子)

Git 钩子是在特定事件发生时自动执行的脚本，位于 `.git/hooks/` 目录。

**常用钩子类型：**

| 钩子名称     | 触发时机            | 常见用途              |
| ------------ | ------------------- | --------------------- |
| `pre-commit` | `git commit` 执行前 | 代码格式检查、Lint    |
| `commit-msg` | 提交信息写入后      | 验证提交信息格式      |
| `pre-push`   | `git push`执行前    | 运行测试              |
| `post-merge` | 合并完成后          | 更新依赖(npm install) |
| `pre-rebase` | rebase 开始前       | 防止误操作            |

**示例：pre-commit 钩子**

```bash
# 创建 pre-commit 钩子
cat > .git/hooks/pre-commit << 'EOF'
#!/bin/sh
# 在提交前运行 ESLint 检查

echo "🔍 Running ESLint..."
npm run lint

if [ $? -ne 0 ]; then
  echo "❌ ESLint failed. Please fix errors before committing."
  exit 1
fi

echo "✅ ESLint passed."
exit 0
EOF

# 给钩子添加执行权限
chmod +x .git/hooks/pre-commit
```

**示例：commit-msg 钩子(验证 Conventional Commits)**

```bash
cat > .git/hooks/commit-msg << 'EOF'
#!/bin/sh
# 验证提交信息是否符合 Conventional Commits 规范

COMMIT_MSG=$(cat "$1")
PATTERN="^(feat|fix|docs|style|refactor|perf|test|chore|ci|revert)(\(.+\))?: .{1,100}"

if ! echo "$COMMIT_MSG" | grep -qE "$PATTERN"; then
  echo "❌ Invalid commit message format!"
  echo "📝 Expected: <type>[scope]: <description>"
  echo "📝 Example: feat(auth): add user login functionality"
  exit 1
fi

echo "✅ Commit message format is valid."
exit 0
EOF

chmod +x .git/hooks/commit-msg
```

**使用 Husky 管理团队共享钩子：**

```bash
# 安装 Husky(Node.js 项目)
npm install --save-dev husky
npx husky init

# 添加 pre-commit 钩子
echo "npm run lint" > .husky/pre-commit
chmod +x .husky/pre-commit
```

## 11.6 参考资源

| 资源               | 链接                                                         |
| ------------------ | ------------------------------------------------------------ |
| Git 官方文档       | https://git-scm.com/doc                                      |
| Pro Git 书籍(中文) | https://git-scm.com/book/zh/v2                               |
| 传统承诺           | [https://www.conventionalcommits.org](https://www.conventionalcommits.org/) |
| Git 流程(原文)     | https://nvie.com/posts/a-successful-git-branching-model/     |
| GitHub 流程        | https://docs.github.com/en/get-started/quickstart/github-flow |
| .gitignore 模板    | https://github.com/github/gitignore                          |
| Git LFS            | [https://git-lfs.com](https://git-lfs.com/)                  |
| 交互式学习 Git     | https://learngitbranching.js.org/?locale=zh_CN               |