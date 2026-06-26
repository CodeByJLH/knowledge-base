# Git 本地命令与参数全景指南

> 本章目标: 彻底穷尽 Git 本地核心命令及高阶参数. 每个参数均配有明确的代码示例和应用场景解释.

---

## 本章教学目录

1. [仓库初始化](#1-仓库初始化)
2. [状态精细审查](#2-状态精细审查)
3. [暂存区的精准控制](#3-暂存区的精准控制)
4. [快照的高级存证](#4-快照的高级存证)
5. [代码差异的对比](#5-代码差异的对比)
6. [历史日志](#6-历史日志)
7. [文件的物理安全移除与重命名](#7-文件的物理安全移除与重命名)
8. [本地撤销&重置&安全反悔](#8-本地撤销&重置&安全反悔)
9. [标签管理](#9-标签管理)
10. [时空倒流的本地终极后悔药](#10-时空倒流的本地终极后悔药)

---

## 1. 仓库初始化

`git init` 是一切 Git 工作流的起点. 它在当前目录下创建一个隐藏的 `.git` 子目录, 该目录是整个版本控制系统的物理大脑, 存储着所有对象、引用和配置.

### 1.1 无参数基础用法

```bash
# 在当前目录初始化一个全新的 Git 仓库
git init .
```

执行后, Git 会在当前目录生成 `.git/` 目录, 其核心结构如下:

```
.git/
├── HEAD          # 指向当前所在分支的指针
├── config        # 仓库级别的配置文件
├── objects/      # 存储所有 commit, tree, blob 对象的数据库
└── refs/         # 存储分支与标签的引用指针
```

### 1.2 `--initial-branch=<branch-name>` (或 `-b`)

**语法:**

```bash
git init -b main
# 或等价的完整写法
git init --initial-branch=main
```

**工程意义:**

Git 2.28 之前, `git init` 默认将初始分支命名为 `master`. 现代企业工作流已普遍迁移至 `main` 作为主分支命名规范 (GitHub、GitLab 均已将默认分支切换为 `main`).

在不显式指定 `-b` 的情况下, 初始分支名取决于用户本机的 `init.defaultBranch` 全局配置. 在多人协作的团队中, 若成员机器配置不一致, 极易导致仓库初始化后分支名混乱. 因此, **在企业 CI/CD 脚手架脚本中, 务必显式传入 `-b main`**, 将分支名作为确定性参数写死, 消除环境差异.

```bash
# 企业脚手架中的标准写法
mkdir my-service && cd my-service
git init -b main
echo "# My Service" > README.md
git add .
git commit -m "chore: initial commit"
```

### 1.3 `--bare`: 创建裸仓库

```bash
git init --bare /srv/git/my-project.git
```

**工作仓库与裸仓库的物理区别:**

| 维度 | 工作仓库 (Working Repository) | 裸仓库 (Bare Repository) |
|---|---|---|
| 目录结构 | 项目根目录 + 隐藏的 `.git/` 子目录 | 只有 `.git/` 内部的内容, 无工作区文件 |
| 工作区 | 存在, 可直接编辑源代码文件 | 不存在, 无任何源代码文件 |
| 典型用途 | 开发者本地工作 | 作为中央服务器接收 `git push` |
| 命名惯例 | `my-project/` | `my-project.git/` |

**裸仓库的核心应用场景:**

当团队没有 GitHub/GitLab 等托管平台时, 可在内网服务器上用 `--bare` 搭建私有中央仓库. 裸仓库没有工作区, 因此它**永远不会产生工作区与提交之间的冲突**, 这使它天然适合作为多人 `push` 的汇聚点. 若向一个有工作区的普通仓库 `push`, Git 会因为担心覆盖你正在编辑的文件而拒绝接受推送.

```bash
# --- 在内网服务器 192.168.1.100 上操作 ---
mkdir -p /srv/git
git init --bare /srv/git/my-project.git

# --- 在开发者本机操作 ---
git clone ssh://user@192.168.1.100/srv/git/my-project.git
cd my-project
# ... 开发, 提交 ...
git push origin main   # 可以正常推送, 因为服务端是裸仓库
```

---

## 2. 状态精细审查

`git status` 是开发者在 Git 三大区域 (工作区、暂存区、本地仓库) 之间导航的核心仪表盘.

### 2.1 无参数基础用法: 三段式输出解析

```bash
git status
```

标准输出被划分为逻辑清晰的三段:

```
On branch main
Your branch is up to date with 'origin/main'.   <-- 第一段: 分支与上游状态

Changes to be committed:                          <-- 第二段: 暂存区 (已 add, 待 commit)
  (use "git restore --staged <file>..." to unstage)
        modified:   src/app.js

Changes not staged for commit:                    <-- 第三段: 工作区 (已修改, 未 add)
  (use "git add <file>..." to update what will be committed)
        modified:   README.md

Untracked files:                                  <-- 第三段补充: 全新文件 (从未被追踪)
  (use "git add <file>..." to include in what will be committed)
        .env.local
```

### 2.2 `-s` (或 `--short`): 精简输出与状态码详解

```bash
git status -s
```

输出示例:

```
M  src/app.js
 M README.md
?? .env.local
A  new-feature.js
AM config.json
```

**双字符状态码全解:**

每行输出由两个字符位组成: **第一位**代表暂存区状态, **第二位**代表工作区状态.

| 状态码 | 第一位 (暂存区) | 第二位 (工作区) | 含义 |
|---|---|---|---|
| `??` | ? | ? | 未追踪的全新文件 (Untracked), 从未被 `git add` 过 |
| `A ` | A | (空) | 新文件已加入暂存区, 工作区无额外修改 |
| ` M` | (空) | M | 已追踪文件在工作区有修改, 但尚未 `git add` |
| `M ` | M | (空) | 已追踪文件的修改已加入暂存区, 工作区无额外变化 |
| `MM` | M | M | 文件有修改并已暂存, 但暂存后工作区又产生了新的修改 |
| `AM` | A | M | 新文件已暂存, 但暂存后工作区又对该文件做了修改 |

### 2.3 `-b` (或 `--branch`): 在精简模式下显示分支信息

单独使用 `-s` 时会隐去分支信息. `-b` 可将分支状态补充回来, 两者常联合使用:

```bash
git status -sb
```

输出示例:

```
## main...origin/main [ahead 2, behind 1]
M  src/app.js
?? .env.local
```

`[ahead 2, behind 1]` 表示本地比远端多 2 个提交 (待 push), 同时远端有 1 个提交本地尚未同步 (待 pull).

### 2.4 `--ignored`: 显示被 .gitignore 忽略的文件

```bash
git status --ignored
```

输出示例:

```
Ignored files:
  (use "git add -f <file>..." to include in what will be committed)
        node_modules/
        .env
        dist/
```

**核心应用场景: 排查忽略规则冲突.** 当你添加了 `.gitignore` 规则但某个文件依然出现在 `git status` 的未追踪列表中时, 用 `--ignored` 可以验证该规则是否真的生效, 从而快速定位忽略规则书写错误或路径不匹配的问题.

---

## 3. 暂存区的精准控制

`git add` 的本质是将文件的当前快照写入暂存区 (Index), 为下一次 `commit` 做准备.

### 3.1 暂存指定文件或目录

```bash
# 暂存单个文件
git add src/app.js

# 暂存整个目录下的所有变更
git add src/

# 同时暂存多个文件
git add README.md package.json
```

### 3.2 `.` 与 `-A` 与 `-u` 的终极对比

这三个参数均用于批量暂存, 但对三类文件的处理行为存在关键差异:

| 参数 | 新文件 (Untracked) | 修改文件 (Modified) | 已删除文件 (Deleted) | 作用范围 |
|---|:---:|:---:|:---:|---|
| `git add .` | 暂存 | 暂存 | 暂存 | 当前目录及其子目录 |
| `git add -A` (或 `--all`) | 暂存 | 暂存 | 暂存 | 整个仓库根目录 |
| `git add -u` (或 `--update`) | **不暂存** | 暂存 | 暂存 | 整个仓库根目录 |

**关键区别:** `git add .` 受当前工作目录位置影响, 若在子目录执行则只处理该子目录. `-A` 始终作用于整个仓库. `-u` 专门用于"只提交变更, 忽略一切新文件"的场景, 常见于不希望意外将临时文件纳入版本控制的情况.

```bash
# 场景: 只想提交已追踪文件的修改, 不理会新建的临时文件
git add -u
git commit -m "fix: update tracked files only"
```

### 3.3 `-p` (或 `--patch`): 交互式分块暂存

这是 Git 中最精细的暂存控制手段. 它会将文件的修改拆分为若干个独立的代码块 (hunk), 让你逐一决定每个块是否进入暂存区.

```bash
git add -p src/app.js
```

进入交互界面后, Git 会逐块展示差异并等待你输入指令:

```diff
@@ -10,7 +10,9 @@ function init() {
   const config = loadConfig();
+  // 新增: 初始化日志模块
+  initLogger(config.logLevel);
   startServer(config.port);
 }
Stage this hunk [y,n,q,a,d,s,e,?]?
```

**交互快捷键详解:**

| 快捷键 | 含义 |
|---|---|
| `y` | 暂存当前这个 hunk |
| `n` | 跳过当前 hunk, 不暂存 |
| `s` | 将当前 hunk 拆分 (split) 成更小的子块 (需要 hunk 内有不相邻的修改) |
| `e` | 手动编辑当前 hunk 的内容后再决定 |
| `q` | 退出交互模式, 已做的选择保留 |
| `a` | 暂存当前文件剩余的所有 hunk |
| `d` | 跳过当前文件剩余的所有 hunk |
| `?` | 显示帮助信息 |

**实战价值:** 假设你在一次开发中同时修复了一个 bug 和新增了一个功能, 但想将它们拆成两次独立的 commit 以保持提交历史整洁. `git add -p` 让你无需改动代码, 就能将同一文件的不同修改分批次提交.

### 3.4 `-f` (或 `--force`): 强制暂存被忽略的文件

```bash
# 假设 .gitignore 中有 "*.log" 规则
# 以下命令会直接报错:
git add debug.log   # error: The following paths are ignored by your .gitignore

# 使用 -f 强制突破忽略规则:
git add -f debug.log
```

**应用场景:** 将某个特定的配置模板文件 (如 `.env.example`) 强制纳入版本控制, 即使 `.gitignore` 中有 `.env*` 的通配规则.

---

## 4. 快照的高级存证

`commit` 是将暂存区的快照永久写入本地仓库对象数据库的操作, 每次 commit 会生成一个不可变的 SHA-1 哈希标识符.

### 4.1 `-m <msg>`: 单行提交信息

```bash
git commit -m "feat: add user authentication module"
```

### 4.2 无 `-m` 参数: 调用编辑器编写结构化日志

```bash
git commit
```

执行后会打开 `$GIT_EDITOR` 或 `$EDITOR` 配置的编辑器 (默认通常为 vim). 此模式下可编写符合 Conventional Commits 规范的多行结构化日志:

```
feat(auth): implement JWT-based login flow

This commit introduces a stateless JWT authentication system
to replace the legacy session-based approach.

- Add /api/auth/login and /api/auth/refresh endpoints
- Integrate jsonwebtoken library for token signing
- Add middleware for protected route validation

Closes #142
Breaking-Change: Session cookies are no longer issued
```

**结构说明:** 第一行为 Header (类型 + 范围 + 简述), 空一行后为 Body (详细说明), 再空一行为 Footer (关联 Issue 或标注破坏性变更).

### 4.3 `-a` (或 `--all`): 跳过暂存区直接提交已追踪文件

```bash
git commit -a -m "fix: correct typo in config"
```

**重要限制:** `-a` 只对**已追踪文件** (即曾经被 `git add` 过的文件) 生效. 对于**从未被追踪过的新文件 (Untracked)**, `-a` 完全无效, 这些文件仍然不会被提交. 这是新手最常踩中的大坑之一.

```bash
touch new-file.js
git commit -a -m "test"   # new-file.js 不会被包含在此次 commit 中!
```

### 4.4 `--amend`: 修补最后一次提交

**场景一: 修改上一次的错误提交信息**

```bash
git commit -m "fxi: correct typo"   # 拼写错误
git commit --amend -m "fix: correct typo"   # 就地修正, 不产生新的 commit 节点
```

**场景二: 将漏提交的文件塞入上一次 commit**

```bash
git commit -m "feat: add login page"
# 发现忘记暂存样式文件
git add src/login.css
git commit --amend --no-edit   # --no-edit 表示不修改提交信息, 直接合并
```

执行后, `git log` 中只会看到一条 commit 记录, 好像那个遗漏的文件从一开始就在里面. SHA-1 哈希会改变, 因此**禁止对已推送到远端的 commit 执行 `--amend`**, 否则会造成历史分叉, 强制要求协作者 `force pull`.

### 4.5 `--allow-empty`: 产生空提交

```bash
git commit --allow-empty -m "ci: trigger pipeline for dependency audit"
```

**应用场景:** 部分 CI/CD 系统 (如 Jenkins、GitHub Actions) 以 `git push` 事件作为流水线触发器. 当你需要在不改动任何代码的情况下手动触发一次构建或测试时, `--allow-empty` 可以创建一个没有文件变动的空 commit 来触发推送事件.

---

## 5. 代码差异的对比

`git diff` 用于在 Git 的三大区域之间进行代码差异比对. 理解它的输出格式是读懂变更的基础.

**diff 输出格式解读:**

```diff
diff --git a/src/app.js b/src/app.js
index 3a1f2b4..9c8e1d0 100644
--- a/src/app.js          <-- 修改前的版本 (a)
+++ b/src/app.js          <-- 修改后的版本 (b)
@@ -10,7 +10,8 @@        <-- 变更位置: 修改前从第10行起共7行, 修改后从第10行起共8行
   const config = loadConfig();
-  startServer(config.port);     <-- 红色: 被删除的行
+  initLogger(config.logLevel);  <-- 绿色: 新增的行
+  startServer(config.port);
 }
```

### 5.1 无参数: 比对工作区与暂存区

```bash
git diff
```

回答的问题: "我改了哪些东西但还没有 `git add`?"

### 5.2 `--staged` (或 `--cached`): 比对暂存区与 HEAD

```bash
git diff --staged
```

回答的问题: "如果我现在执行 `git commit`, 到底有哪些代码会被写入历史?" 这是 commit 前做最后审查的终极命令.

### 5.3 `HEAD`: 比对工作区与最后一次提交

```bash
git diff HEAD
```

回答的问题: "自上次提交以来, 我所有的改动 (无论是否已暂存) 加在一起是什么?"

### 5.4 `--stat`: 只显示文件级别的统计摘要

```bash
git diff --stat HEAD
```

输出示例:

```
 src/app.js       |  5 +++--
 src/auth.js      | 42 ++++++++++++++++++++++++++++++++++++++++++
 tests/auth.test  |  8 --------
 3 files changed, 45 insertions(+), 10 deletions(-)
```

**应用场景:** 在 code review 开始时快速了解本次变更的规模和影响范围, 无需逐行阅读.

### 5.5 比对任意两个提交之间的差异

```bash
# 比对两个具体的 commit
git diff a1b2c3d 4e5f6g7

# 比对最近两次提交
git diff HEAD~1 HEAD

# 只查看统计摘要
git diff --stat HEAD~3 HEAD
```

---

## 6. 历史日志

### 6.1 结构美化参数

```bash
# 最常用的组合: 单行 + 图形化分支线 + 显示引用标签
git log --oneline --graph --decorate
```

输出示例:

```
* a1b2c3d (HEAD -> main, tag: v1.2.0) feat: add payment module
* 9f8e7d6 fix: resolve cart total calculation bug
| * 3c4d5e6 (feature/checkout) feat: wip checkout flow
|/
* 1a2b3c4 (origin/main) chore: update dependencies
```

`--decorate` 在哈希值旁边显示所有指向该 commit 的分支名和标签名.

### 6.2 数量与内容过滤参数

```bash
# 只显示最近 5 条
git log --oneline -n 5

# 显示日志的同时内联展示每次提交的完整 diff
git log -p

# 显示日志的同时附带每次提交的文件增删行数统计
git log --stat
```

### 6.3 维度检索参数

**按作者过滤:**

```bash
git log --author="Zhang San"
git log --author="zhangsan@company.com"
```

**按时间范围过滤:**

```bash
# 绝对时间
git log --since="2024-01-01" --until="2024-03-31"

# 相对时间 (更灵活)
git log --since="2 weeks ago"
git log --since="yesterday"
```

**在提交信息中搜索关键字:**

```bash
# 找出所有提交信息中包含 "hotfix" 字样的 commit
git log --grep="hotfix" --oneline
```

**`-S<string>`: Pickaxe 源代码历史搜索**

```bash
git log -S"calculateTax" --oneline
```

这是 `git log` 中最底层也最强大的捡漏参数. 它不是搜索提交信息, 而是**直接扫描每次提交的代码变更内容**, 找出那些使字符串 `calculateTax` 在代码库中的出现次数发生变化的 commit.

**实战价值:** 当你需要追溯一个函数或变量是"什么时候被初次引入代码库的"或"哪次提交彻底删除了它", `-S` 是唯一可靠的手段. 普通的 `--grep` 只搜索提交信息, 对代码内容一无所知.

```bash
# 组合使用: 显示引入该函数的完整 diff
git log -S"calculateTax" -p --oneline
```

---

## 7. 文件的物理安全移除与重命名

### 为什么不能直接用操作系统命令删改文件

在 Git 仓库中直接执行系统的 `rm file.js` 或鼠标右键删除, 只是删除了工作区的物理文件. Git 的**暂存区索引 (Index) 中仍然记录着该文件**, 导致 `git status` 显示该文件处于 "deleted" 的未暂存状态, 你还需要额外执行 `git add -u` 才能将删除动作纳入暂存区. 而 `git rm` 将这两步合而为一.

### 7.1 `git rm <file>`: 同步删除工作区与暂存区

```bash
git rm src/legacy-module.js
git commit -m "refactor: remove deprecated legacy module"
```

执行后, 物理文件被删除, 且删除动作已自动进入暂存区, 直接 `commit` 即可.

### 7.2 `git rm --cached <file>`: 仅清除暂存区索引, 保留物理文件

```bash
git rm --cached config/database.yml
```

**救命场景: 不小心提交了敏感配置文件**

这是团队协作中最高频的紧急操作之一. 完整的自救流程如下:

```bash
# 第一步: 不小心把含密码的配置文件提交了
git add config/database.yml
git commit -m "feat: add db config"   # 已进入历史, 但还未 push

# 第二步: 用 --cached 将其从暂存区和追踪列表中剔除, 但保留本地物理文件
git rm --cached config/database.yml

# 第三步: 立即将其加入 .gitignore, 防止日后再次被误提交
echo "config/database.yml" >> .gitignore

# 第四步: 提交这次"清理"操作
git add .gitignore
git commit -m "security: remove sensitive config from tracking"

# 注意: 若已经 push 到远端, 还需要 git push --force 并通知所有协作者
# 旧的历史中仍有敏感信息, 需要使用 git filter-repo 等工具彻底清除历史
```

### 7.3 `git mv <old_file> <new_file>`: 重命名或移动文件

```bash
git mv src/utils.js src/helpers/utils.js
git commit -m "refactor: move utils to helpers directory"
```

**底层本质:** `git mv` 是以下三条命令的封装:

```bash
mv src/utils.js src/helpers/utils.js   # 1. 系统级物理移动
git rm src/utils.js                    # 2. 从暂存区移除旧路径
git add src/helpers/utils.js           # 3. 将新路径加入暂存区
```

**关键优势:** Git 会自动识别这是一次重命名操作 (而非删旧+建新), 从而**完整保留该文件从创建至今的所有提交历史**. 之后执行 `git log src/helpers/utils.js` 依然能看到文件在旧路径下的全部历史记录.

---

## 8. 本地撤销&重置&安全反悔

### 8.1 `git reset`: 传统多功能重核武器

`git reset <commit>` 将当前分支的 HEAD 指针强制移动到指定的 commit, 并根据参数决定如何处理暂存区和工作区.

**`--soft`: 只回滚仓库指针, 保留暂存区和工作区**

```bash
git reset --soft HEAD~1
```

效果: 最后一次 commit "消失", 但那次 commit 中的文件改动依然停留在暂存区, 随时可以重新 `commit`. 常用于"我 commit 太快了, 想重新整理提交信息或合并多个 commit".

**`--mixed` (默认): 回滚仓库和暂存区, 保留工作区**

```bash
git reset HEAD~1
# 等价于
git reset --mixed HEAD~1
```

效果: 最后一次 commit 消失, 暂存区也被清空, 但工作区的代码文件完好无损. 你需要重新 `git add` 才能再次提交. 常用于"我 add 错了, 要重新整理哪些文件进这次 commit".

**`--hard`: 三区同步抹平 (高危操作)**

```bash
git reset --hard HEAD~1
```

效果: 最后一次 commit 的所有内容从三个区域**彻底蒸发**, 工作区代码文件直接回滚. **未经提交的本地修改将永久丢失**, 无法通过常规手段找回.

**安全防范守则:**

- 执行 `--hard` 前, 务必用 `git stash` 或手动备份确认工作区无未保存的重要代码.
- `--hard` 之后若发现误操作, 立即执行 `git reflog` (见第 10 节) 是唯一的补救途径.
- **严禁**在已 `push` 到公共分支的 commit 上执行 `git reset`.

### 8.2 `git revert <commit_id>`: 生产环境安全防护

```bash
git revert a1b2c3d
```

**`reset` vs `revert` 的本质哲学对比:**

| 维度 | `git reset` | `git revert` |
|---|---|---|
| 操作哲学 | "抹除历史, 时光倒流" | "向前追加一次反向提交, 以错制错" |
| 历史线 | 历史线被截断或重写 | 历史线持续向前延伸 |
| 原始 commit | 从历史中消失 | 原始 commit 永久保留 |
| 协作安全性 | 对已 push 的 commit 使用会造成历史分叉 | 完全安全, 可安心 push |
| 适用场景 | 本地私有分支的整理 | 公共分支的线上回滚 |

**职场铁律: 公共分支上绝对禁止使用 `reset`**

在多人协作中, `main`、`release` 等公共分支上的每一个 commit 都已经被其他协作者的本地仓库 `fetch` 并作为"基准点"使用. 若你用 `git reset` 抹除了其中一个 commit 并强制推送, 所有协作者的历史线将与远端产生分叉, 他们下次 `pull` 时会产生大量难以处理的合并冲突, 严重时会导致代码丢失.

`git revert` 的"追加反向提交"哲学使得历史线永远只增不减, 所有人都可以安全地 `pull` 并看到完整的回滚记录.

```bash
# 生产环境紧急回滚标准操作流程
git log --oneline -5        # 第一步: 找到有问题的 commit 哈希
git revert a1b2c3d          # 第二步: 创建反向提交
git push origin main        # 第三步: 安全推送, 无需 --force
```

### 8.3 `git restore`: 现代微外科专职命令 (Git 2.23+)

Git 2.23 将原来 `git checkout` 的文件撤销功能独立为专职的 `git restore` 命令, 语义更清晰.

**撤销工作区的修改 (回到上次暂存或提交的状态):**

```bash
# 丢弃工作区对 app.js 的所有未暂存修改
git restore src/app.js

# 丢弃所有未暂存的修改
git restore .
```

**警告:** 此操作会**永久丢失**工作区中未暂存的修改, 且无法撤销.

**将文件从暂存区踢回工作区 (`--staged`):**

```bash
# 将误暂存的文件从暂存区移除, 保留工作区修改
git restore --staged src/app.js
```

这相当于撤销了 `git add`, 文件回到"已修改但未暂存"的状态.

---

## 9. 标签管理

标签 (Tag) 是对某个特定 commit 的具名引用, 通常用于标记软件发布版本 (如 `v1.0.0`).

### 9.1 创建轻量标签

```bash
git tag v1.0.0-beta
```

**物理本质:** 轻量标签仅仅是 `refs/tags/` 目录下的一个文本文件, 内容是它所指向的 commit 的 SHA-1 哈希值. 它不在对象数据库中生成独立的对象, 没有任何附加元数据.

### 9.2 创建附注标签 (生产推荐)

```bash
git tag -a v1.0.0 -m "Release version 1.0.0: GA release with payment module"
```

**为什么企业生产环境推荐附注标签:**

附注标签会在 Git 的对象数据库 (`objects/`) 中生成一个独立的 `tag` 类型对象, 该对象包含:

- 标签创建者的姓名与邮箱
- 标签创建的时间戳
- 标签说明信息 (release notes)
- 指向目标 commit 的指针

这使得附注标签具备完整的可追溯性和可审计性. 在合规性要求严格的企业环境中, 每个版本由谁在何时打的标签都有据可查. 此外, 附注标签可以用 GPG 私钥签名, 提供密码学级别的防篡改保证.

### 9.3 给历史提交补打标签

```bash
# 先找到目标 commit 的哈希值
git log --oneline

# 对过去的某个 commit 补打附注标签
git tag -a v0.9.5 9f8e7d6 -m "Backfill: tag the pre-GA release candidate"
```

### 9.4 查看标签列表

```bash
git tag

# 按通配符过滤
git tag -l "v1.*"
```

### 9.5 查看标签详细元数据

```bash
git show v1.0.0
```

对于**附注标签**, 输出会先展示标签对象的元数据, 再展示它所指向的 commit 内容:

```
tag v1.0.0
Tagger: Zhang San <zhangsan@company.com>
Date:   Mon Jan 15 14:30:00 2024 +0800

Release version 1.0.0: GA release with payment module

commit a1b2c3d4e5f6... (tag: v1.0.0)
Author: Zhang San <zhangsan@company.com>
Date:   Mon Jan 15 10:00:00 2024 +0800

    feat: finalize payment integration
...
```

对于**轻量标签**, `git show` 直接展示 commit 内容, 没有独立的标签元数据段.

### 9.6 本地删除标签

```bash
git tag -d v1.0.0-beta
```

注意: 此命令只删除本地标签. 若标签已推送至远端, 需额外执行 `git push origin --delete v1.0.0-beta`.

---

## 10. 时空倒流的本地终极后悔药

### 10.1 概念解析: reflog 与 git log 的本质区别

`git log` 沿着分支的 commit 链向上遍历, **只能看到从当前 HEAD 出发可以顺着父指针摸到的那些 commit**. 一旦某个 commit 被 `reset` 抛弃, 它就脱离了分支链, 从 `git log` 中永久"消失".

`git reflog` (Reference Log, 引用日志) 记录的是**本地仓库中 HEAD 指针的所有物理移动轨迹**, 无论这个移动是由 `commit`、`checkout`、`reset`、`merge` 还是 `rebase` 触发的. 它是一个只写的本地操作日志, 默认保留 90 天内的记录.

| 维度 | `git log` | `git reflog` |
|---|---|---|
| 记录内容 | 当前分支可达的 commit 历史 | HEAD 在本地的所有历史移动轨迹 |
| 对 reset 的可见性 | 被 reset 抛弃的 commit 不可见 | 仍然可见 |
| 数据范围 | 可被 push 到远端 | **纯本地**, 不跟随 push/clone 传播 |
| 保留期限 | 永久 (只要对象未被 GC) | 默认 90 天 |

### 10.2 实战自救: 从 `git reset --hard` 误操作中完整恢复代码

**事故场景:** 开发者写了三天的代码, 误执行了 `git reset --hard HEAD~5`, 本地最新的 5 个 commit 连同工作区代码全部"消失".

**完整复活流程:**

```bash
# 第一步: 不要惊慌, 立即执行 reflog 查看 HEAD 的历史轨迹
git reflog
```

输出示例:

```
1a2b3c4 (HEAD -> main) HEAD@{0}: reset: moving to HEAD~5
9f8e7d6 HEAD@{1}: commit: feat: complete payment flow
8e7d6c5 HEAD@{2}: commit: feat: add cart persistence
7d6c5b4 HEAD@{3}: commit: fix: resolve checkout race condition
6c5b4a3 HEAD@{4}: commit: feat: wip user profile page
5b4a3f2 HEAD@{5}: commit: feat: initialize payment module
```

```bash
# 第二步: 确认你想恢复到的那个 commit 哈希 (即 reset 发生之前的最后一个 commit)
# 从 reflog 中可以看到, 误操作前的最后一个 commit 是 9f8e7d6

# 第三步: 用 git reset --hard 将 HEAD 重新指向那个"失落"的 commit
git reset --hard 9f8e7d6
```

```bash
# 第四步: 验证代码是否完整恢复
git log --oneline -6
```

输出:

```
9f8e7d6 (HEAD -> main) feat: complete payment flow
8e7d6c5 feat: add cart persistence
7d6c5b4 fix: resolve checkout race condition
6c5b4a3 feat: wip user profile page
5b4a3f2 feat: initialize payment module
...
```

三天的代码奇迹般地全部复活. 这一切能够实现, 是因为 `git reset --hard` 只是移动了分支指针, 并没有立即删除那些对象. 对象会在 `git gc` 垃圾回收运行之前一直保存在 `objects/` 数据库中. 而 `reflog` 作为记录了那些对象哈希值的日志, 成为了唯一能够找回它们的线索.

**使用 `git checkout` 的替代恢复方式 (非破坏性预览):**

```bash
# 若不确定哈希是否正确, 可以先用 checkout 进入"游离 HEAD"状态预览代码
git checkout 9f8e7d6

# 确认代码无误后, 再创建一个新分支保存它
git checkout -b recovery/payment-feature

# 最终合并回主分支
git checkout main
git merge recovery/payment-feature
```
