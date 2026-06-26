# Git 分支管理与高级合并技术

---

## 本章教学目录

1. [什么是Git分支的本质](#1.-什么是Git分支的本质)
2. [分支创建与切换](#2-分支创建与切换)
3. [分支过滤与追溯命令](#3-分支过滤与追溯命令)
4. [分支合并](#4-分支合并)
5. [git变基](#5-git变基)
6. [代码冲突的产生与合规解决](#6-代码冲突的产生与合规解决)
7. [拣选提交](#7-拣选提交)
8. [暂存未完成的工作](#8-暂存未完成的工作)
9. [本章小结](#9-本章小结)

---

## 1. 什么是Git分支的本质

### 1.1 指针哲学: 分支在磁盘上的真实形态

很多开发者对"分支"的理解停留在概念层面, 以为切换分支就是在复制一套代码. 这是一个根本性的误解. 要真正掌握 Git 分支, 必须从文件系统层面把它看透.

**分支文件的物理位置**

当你在一个 Git 仓库中执行 `git branch feature-login` 时, Git 在磁盘上所做的全部工作, 仅仅是在以下路径创建了一个纯文本文件:

```
.git/refs/heads/feature-login
```

你可以直接用 `cat` 命令验证它的内容:

```bash
cat .git/refs/heads/feature-login
# 输出示例:
a3f5c2e1b9d4f7a8c0e2b5d8f1a4c7e0b3d6f9a2
```

这就是一个 Git 分支文件的全部内容: **一个 40 位的十六进制哈希字符串, 加上一个换行符, 合计 41 字节**. 没有更多了.

这个 40 位哈希, 正是该分支当前所指向的那个 commit 对象的 SHA-1 校验和. Git 的对象数据库(存储在 `.git/objects/` 下)通过这个哈希就能精准定位到对应的快照.

**分支的本质结论**: 一个分支, 在物理上就是 `.git/refs/heads/` 目录下的一个 41 字节的文本文件, 里面存的是一个 commit 哈希. 分支的"移动", 就是用新的 commit 哈希覆盖这个文件. 仅此而已.

---

### 1.2 HEAD 与分支的血缘关系: 嵌套指针模型

理解了分支的本质之后, 我们需要再引入一个关键角色: `HEAD`.

`HEAD` 是一个特殊的指针文件, 位于:

```
.git/HEAD
```

查看它的内容:

```bash
cat .git/HEAD
# 输出:
ref: refs/heads/main
```

`HEAD` 并不直接指向某个 commit, 而是指向**当前所在的分支引用路径**. 这构成了一个两级嵌套的指针结构:

```
HEAD  -->  refs/heads/main  -->  commit a3f5c2e...
```

用中文直白地翻译这个结构:

- `HEAD` 说: "我现在站在 `main` 分支上."
- `main` 分支文件说: "我当前指向哈希为 `a3f5c2e...` 的那个 commit."

当你执行 `git commit` 提交新代码时, Git 做了三件事:
1. 创建一个新的 commit 对象, 将其哈希记为 `b7d9e1f...`
2. 将当前分支文件(`refs/heads/main`)的内容更新为新哈希 `b7d9e1f...`
3. `HEAD` 本身不变, 它依然指向 `main`, 但 `main` 已经向前迈了一步

**创建新分支的物理代价**

正因为分支的本质如此轻量, 创建一个新分支的成本极低:

```bash
git branch experiment
```

Git 的全部工作: 读取当前 `HEAD` 所指向的 commit 哈希, 然后在 `.git/refs/heads/` 下写入一个名为 `experiment` 的新文件, 内容就是那个哈希值. **没有任何文件内容被复制, 没有任何目录结构被克隆.** 无论你的项目有多少 GB 的文件, 这个操作都在毫秒内完成.

这与 SVN 等传统版本控制系统的"分支即目录拷贝"模型有着天壤之别. Git 分支的廉价性, 是它鼓励频繁创建分支、拥抱分支驱动开发(Feature Branch Workflow)的根本技术基础.

---

## 2. 分支创建与切换

### 2.1 git branch: 分支管理的瑞士军刀

`git branch` 是分支管理的核心命令. 以下是其全部高频参数的详解.

**不带任何参数: 列出本地分支**

```bash
git branch
```

输出示例:

```
  develop
  feature-auth
* main
  hotfix-crash
```

`*` 号标记的是当前活动分支(即 `HEAD` 当前所指向的分支). 这个列表来自于 `.git/refs/heads/` 目录下的所有文件枚举.

---

**`<branch_name>`: 基于当前 commit 创建新分支**

```bash
git branch feature-payment
```

在当前 `HEAD` 所指向的 commit 节点处, 创建一个新的分支指针. 注意: 此命令只创建分支, **不切换**. 执行后 `HEAD` 仍然指向原来的分支.

---

**`-v` 或 `--verbose`: 显示各分支的最新 commit 摘要**

```bash
git branch -v
```

输出示例:

```
  develop      3c8a1f2 Fix login session timeout
  feature-auth a7e4d91 Add JWT token validation
* main         1b2c3d4 Merge pull request #42
  hotfix-crash f9e8d7c Patch null pointer in order service
```

每一行除分支名外, 还附带了该分支最新 commit 的**短哈希**和**提交说明**. 在多分支环境中快速定位各分支进度时极为有用.

---

**`-d` 或 `--delete`: 安全删除分支**

```bash
git branch -d feature-auth
```

Git 在执行此命令前, 会主动检查: **该分支上的所有 commit 是否都已经被合并到当前分支(或其上游分支)中?** 如果存在未合并的提交, Git 会拒绝删除并报错:

```
error: The branch 'feature-auth' is not fully merged.
If you are sure you want to delete it, run 'git branch -D feature-auth'.
```

**为什么会报错?** 这是 Git 的安全卫士机制. 一个分支文件本身只是一个 41 字节的指针, 删除它不会立刻清除 commit 对象. 但如果没有任何引用指向那些 commit, 它们将在 Git 的垃圾回收(`git gc`)运行时被永久清除, 导致代码真实丢失. `-d` 参数的存在, 是为了在你"不小心"删除包含有效工作的分支时给出最后一道防线.

---

**`-D`: 强制物理删除分支**

```bash
git branch -D feature-wip
```

`-D` 是 `--delete --force` 的简写. 它绕过合并状态检查, 直接删除分支文件. 如果该分支上存在未合并的 commit, 那些 commit 对象将失去所有引用, 最终被 GC 清除. **请在完全确认代码可以丢弃时才使用此命令.**

---

**`-m <new_name>`: 重命名当前分支**

```bash
# 将当前所在分支重命名
git branch -m feature-new-name

# 重命名指定分支
git branch -m old-name new-name
```

此操作在物理层面就是将 `.git/refs/heads/old-name` 文件重命名为 `.git/refs/heads/new-name`. 如果该分支已经推送到远程, 还需要额外处理远程端的引用

---

**常用参数**: 

```bash
# 查看分支及与上游分支的关系
git branch -vv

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

---

### 2.2 git checkout 与 git switch: 分支切换的两代命令

**经典命令: `git checkout`**

```bash
git checkout develop
```

**底层发生了什么?** 这一条命令触发了 Git 的三步操作:
1. 将 `.git/HEAD` 文件内容改写为 `ref: refs/heads/develop`
2. 读取 `develop` 分支所指向的 commit 对象, 解析出该快照下的完整文件树
3. 用该文件树的内容**覆盖当前工作区**, 使工作区与 `develop` 分支的最新快照保持一致

切换分支前, Git 会检查工作区是否干净. 如果有未提交的修改且与目标分支存在冲突, Git 会拒绝切换以防止数据丢失.

**高频组合: 创建并立刻切换**

```bash
git checkout -b feature-dashboard
```

等价于依次执行:

```bash
git branch feature-dashboard
git checkout feature-dashboard
```

切换分支: 

```bash
# 切换到上一个分支(- 表示上一个分支，类似 cd -)
git checkout -
```

---

**现代命令: `git switch`(Git 2.23+ 引入)**

`git checkout` 承载了太多职责(切换分支, 恢复文件等), 语义不清晰. Git 2.23 版本引入了语义更纯粹的 `git switch`:

```bash
# 切换到已有分支
git switch develop

# 创建并切换(-c 对应 checkout 的 -b)
git switch -c feature-dashboard

# 基于远程分支创建并切换
git switch -c feature/login --track origin/feature/login

# 切换到上一个分支
git switch -
```

`git switch` 与 `git checkout` 在分支切换这一功能上完全等效, 底层机制相同. 新项目和新团队推荐优先使用 `git switch`, 语义更明确, 更不容易误操作.

---

## 3. 分支过滤与追溯命令

在只有三四个分支的小项目中, 用 `git branch` 目视筛选绰绰有余. 但在企业级仓库中, 分支数量可能达到数十甚至数百个. 以下参数是多分支协作环境中的提效核心工具.

### 3.1 `--merged`: 定位已完成任务的分支

```bash
git branch --merged
```

此命令列出所有**其最新 commit 是当前分支祖先**的分支. 换句话说, 这些分支的所有代码已经完整地出现在了当前分支的历史中.

输出示例(当前在 `main` 分支):

```
  feature-login
  hotfix-v1.2.1
* main
```

**实战价值**: `--merged` 列表中的分支(除当前分支本身外)是**可以安全执行 `git branch -d` 删除的**. 它们的代码已经并入主线, 分支文件本身已经是一个没有实际意义的悬空指针, 删除它只是一次清理操作, 不会有任何代码损失.

定期执行以下组合命令可以高效清理已完成的分支:

```bash
# 列出已合并分支(排除 main 和 develop)
git branch --merged | grep -v "^\* \|main\|develop"

# 批量删除
git branch --merged | grep -v "^\* \|main\|develop" | xargs git branch -d
```

---

### 3.2 `--no-merged`: 识别含有未并入代码的分支

```bash
git branch --no-merged
```

此命令列出所有**包含至少一个 commit 尚未出现在当前分支历史中**的分支.

输出示例:

```
  feature-payment
  experiment-new-arch
  wip-refactor-db
```

**安全警告**: `--no-merged` 列表中的分支意味着其中存在**在当前分支上看不到的独立提交**. 如果此时对这些分支执行 `git branch -d`, Git 会报错拒绝(这正是 `-d` 的安全机制所在). 如果你使用 `git branch -D` 强制删除, 那些未合并的 commit 将失去所有引用, **在下次 `git gc` 时被永久销毁, 且无法通过常规手段恢复.** 请在充分确认代码可废弃后再执行.

---

### 3.3 `--contains <commit_id>`: 职场排查的精准追溯利器

```bash
git branch --contains a3f5c2e
```

此命令回答的问题是: **"哪些分支的提交历史中包含了这个特定的 commit?"**

Git 的实现原理是: 从每个分支的最新 commit 出发, 沿着父节点链向上遍历整个 DAG(有向无环图), 检查目标 commit 哈希是否出现在路径上. 包含它的分支全部列出.

**典型职场应用场景**

**场景一: Bug 修复补丁追踪**

线上发现一个严重 Bug, 开发者在 `hotfix-v2` 分支上提交了修复 commit(哈希 `f1e2d3c`). 现在需要确认这个修复是否已经被合并到了 `main`, `release/v3`, `release/v4` 等多条发布分支中:

```bash
git branch --contains f1e2d3c
# 如果输出里没有 release/v3, 说明那条发布线还没有这个修复, 需要立刻 cherry-pick
```

**场景二: 审计未授权代码合并**

安全审计时, 某个敏感提交的哈希被标记为"未经审核", 需要快速查出它已经悄悄进入了哪些分支:

```bash
git branch --contains <suspicious_commit_hash>
```

输出的每一个分支都是需要进行代码审查或回滚评估的目标.

---

### 3.4 `--no-contains <commit_id>`: 反向筛选缺失特定提交的分支

```bash
git branch --no-contains f1e2d3c
```

列出所有**历史中不包含**指定 commit 的分支. 这是 `--contains` 的补集操作. 应用场景:

- 确定哪些分支**还没有**收到某个功能提交或安全补丁, 从而制定批量 cherry-pick 或 merge 的计划.

---

### 3.5 参数组合表: 分支检索速查

| 参数 | 语义 | 典型用途 |
|---|---|---|
| `--merged` | 已全部合并到当前分支 | 清理已完成分支 |
| `--no-merged` | 含有未合并到当前分支的提交 | 盘点在途工作 |
| `--contains <hash>` | 历史中包含指定 commit | 追踪补丁扩散范围 |
| `--no-contains <hash>` | 历史中不包含指定 commit | 找出缺失补丁的分支 |
| `-v` | 显示各分支最新 commit 摘要 | 多分支快速状态总览 |

---

## 4. 分支合并

当你执行 `git merge <branch>` 时, Git 并不会无脑地执行一种固定的合并方式. 它首先会分析当前分支与目标分支在 DAG(提交有向无环图)中的**拓扑关系**, 然后选择最合适的合并策略. 理解这两种策略是读懂 `git log --graph` 输出的前提.

### 4.1 快进合并 (Fast-forward Merge)

**触发条件**: 目标分支(被合并进来的分支)是当前分支的直接下游, 即当前分支的最新 commit 是目标分支历史的一部分. 用拓扑语言表述: 当前分支的 HEAD 是目标分支 HEAD 的祖先节点.

**图示**

合并前:

```
main:    A --- B
                \
feature:         C --- D --- E
```

此时 `main` 的 HEAD 在 `B`, `feature` 从 `B` 派生, 在 `B` 之后新增了 `C`, `D`, `E`.

执行 `git merge feature`(站在 `main` 上)后:

```
main:    A --- B --- C --- D --- E
```

**物理过程**: Git 没有创建任何新的 commit 对象. 它仅仅将 `main` 分支文件(`.git/refs/heads/main`)的内容从 `B` 的哈希改写为 `E` 的哈希. 指针向前"快进"了. 整个操作的磁盘写入量: 41 字节.

这就是"快进合并"名称的由来——指针直接快进到前方, 中间没有任何新节点被创建.

---

**`--no-ff`: 强制关闭快进, 保留合并节点**

```bash
git merge --no-ff feature
```

`--no-ff`(no fast-forward)会强制 Git 即使在可以快进的情况下, 也创建一个全新的 Merge Commit:

```
main:    A --- B ----------- M (Merge commit, 有两个父节点: B 和 E)
                \           /
feature:         C --- D --- E
```

**为什么企业团队普遍要求 `--no-ff`?**

- **历史可读性**: 快进合并后, `feature` 分支上的提交直接混入了 `main` 的线性历史, 无法通过 `git log --graph` 看出哪些提交属于同一个功能分支的工作. `--no-ff` 会保留分支的拓扑结构, 让每一次功能合并都有迹可查.
- **代码审查可追溯**: 合并节点 `M` 的提交说明通常包含"Merge feature/xxx into main", 这使得 `git log` 中每一个功能单元的起止点清晰可见.
- **回滚原子性**: 当某个功能需要整体回滚时, `--no-ff` 产生的合并节点使得 `git revert <merge_commit_hash> -m 1` 可以一次性撤销整个功能分支的所有变更. 而快进合并则没有这样的原子回滚点.

---

### 4.2 三方合并 (Three-way Merge)

**触发条件**: 两个分支在分叉后**各自都有了新的提交**, 没有一方是另一方的纯粹祖先. 双方在 DAG 上平行发展, 形成了分叉拓扑.

**图示**

```
main:    A --- B --- C --- F
              \
feature:       D --- E
```

`main` 从 `B` 之后有了 `C` 和 `F`; `feature` 从 `B` 之后有了 `D` 和 `E`. 双方的最新节点 `F` 和 `E` 都不是对方的祖先.

**三方比对的底层机制**

Git 要合并 `feature` 进 `main`, 需要搞清楚"谁改了什么". 它的做法是:

1. **寻找最近共同祖先 (LCA, Lowest Common Ancestor)**: 在 DAG 中向上追溯, 找到 `F` 和 `E` 的最近公共节点. 在上面的例子中, 公共祖先是 `B`.
2. **三方数据源**:
   - **Base**: 公共祖先 `B` 的文件快照(代表"分叉前的原始状态")
   - **Ours**: `main` 分支最新 commit `F` 的文件快照
   - **Theirs**: `feature` 分支最新 commit `E` 的文件快照
3. **差异对比与自动合并**:
   - 对于某一行代码, 如果 `Ours` 与 `Base` 相比有修改, 而 `Theirs` 与 `Base` 相比没有变化, 则采用 `Ours` 的版本(`main` 的修改胜出).
   - 反之, 如果只有 `Theirs` 改了, 则采用 `Theirs` 的版本(`feature` 的修改胜出).
   - 如果 `Ours` 和 `Theirs` 都相对 `Base` 做了不同的修改, 则产生**冲突**(详见 6.6 节).
4. **生成 Merge Commit**: 三方比对完成后, Git 创建一个全新的 commit 对象. 这个 commit 对象的特殊之处在于它有**两个父节点**(`F` 和 `E`), 这在 commit 对象的元数据中以两行 `parent` 字段体现.

合并后的拓扑:

```
main:    A --- B --- C --- F --- M
              \               /
feature:       D ---------- E
```

`M` 就是那个拥有两个父节点的 Merge Commit. `git log --graph` 中的"合流线"正是由此而来.

---

## 5. git变基

### 5.1 变基的物理本质

`rebase` 是 Git 中最容易被误解、也最强大的操作之一. 它的字面含义是"重新设定基底".

**场景设定**

```
main:    A --- B --- C --- F
              \
feature:       D --- E
```

站在 `feature` 分支上执行:

```bash
git rebase main
```

**变基的底层执行过程**

1. **寻找分叉点**: Git 找到 `feature` 与 `main` 的最近公共祖先, 即 `B`.
2. **提取补丁**: Git 将 `feature` 分支上自 `B` 以来的每一个 commit(`D`, `E`)计算出对应的**差异补丁(diff patch)**.
3. **逐一重放**: Git 将这些补丁依次应用到 `main` 的最新节点 `F` 之上. 每次应用成功后, 生成一个全新的 commit 对象(内容与原 `D`, `E` 相同, 但**哈希值完全不同**, 因为父节点变了).
4. **移动分支指针**: 将 `feature` 分支指针移动到新生成的最后一个 commit 上.

**变基后的结果**:

```
main:    A --- B --- C --- F
                          \
feature:                   D' --- E'
```

`D'` 和 `E'` 是 `D` 和 `E` 的"重生版本": 内容相同, 但亲缘关系已经改变. 此时 `feature` 看起来就像是在 `F` 的基础上直接发展起来的, 历史线是完全线性的.

随后执行 `git checkout main && git merge feature` 将会触发一次快进合并, 最终 `main` 的历史是一条完美的直线, 没有任何分叉痕迹.

---

### 5.2 深度对比: merge vs rebase

| 对比维度 | `git merge` | `git rebase` |
|---|---|---|
| **历史形态** | 网状(DAG 拓扑保留分叉与合流节点)| 线性(历史被整理为一条直线)|
| **是否产生新 commit** | 产生 Merge Commit(有两个父节点)| 不产生合并节点, 但会复制并重写原有 commit|
| **原始 commit 哈希** | 完全保留, 无任何修改 | 被复制的 commit 拥有全新哈希, 原哈希失效 |
| **冲突处理** | 一次性处理所有冲突, 在 Merge Commit 中闭环 | 逐 commit 处理冲突, 每个有冲突的 commit 都需要单独解决并 `--continue` |
| **历史可读性** | 真实反映了代码的并行开发过程 | 历史更清晰整洁, 适合阅读和 `git bisect` 二分查找 |
| **团队协作安全性** | 完全安全, 不改写已有历史 | 对未推送的私有分支安全; 对已推送的公共分支极其危险 |
| **适用场景** | 功能分支向主干的正式合并 | 个人功能分支在推送前的本地历史整理 |

---

### 5.3 黄金法则: 禁止在公共远程分支上执行 rebase

**这是 Git 协作中最重要的一条红线, 没有之一.**

**为什么是红线?**

假设团队中有开发者 Alice 和 Bob. `feature-api` 分支已经被推送到远程, Bob 也在本地拉取了这个分支并在其基础上开始了新的工作:

```
remote/feature-api:  A --- B --- C
Bob's local:         A --- B --- C --- D --- E
```

此时 Alice 在本地对 `feature-api` 执行了 rebase(将其变基到最新的 `main`):

```
Alice's rebased local: A --- B' --- C'   (B 和 C 被重写, 哈希变了)
```

Alice 将 rebase 后的结果强制推送(`git push --force`)到远程:

```
remote/feature-api:  A --- B' --- C'
```

**此时 Bob 的噩梦开始了**:
- Bob 本地的历史是 `A --- B --- C --- D --- E`, 其中 `D` 和 `E` 的父节点是旧的 `C`
- 远程的历史是 `A --- B' --- C'`, 旧的 `B` 和 `C` 的哈希已经消失
- 当 Bob 执行 `git pull` 时, Git 会尝试将 Bob 的 `D`, `E` 与远程的 `B'`, `C'` 进行三方合并. 由于 `B/C` 和 `B'/C'` 内容相同但哈希不同, Git 会将它们视为两组不同的变更集, 导致 `B` 和 `C` 的代码被**重复提交**, 历史中出现大量幽灵 commit
- Bob 的分支历史将彻底错乱, 几乎只能通过 `git reflog` 手动救援

**黄金法则的表述**: `rebase` 只能施加于**你个人尚未推送到任何远程仓库的私有本地分支**上. 一旦一个 commit 已经出现在远程仓库, 且其他人已经(或可能已经)基于它开展了工作, 这个 commit 就是神圣不可侵犯的历史节点, 任何 rebase 操作都不得触碰它.

**安全使用 rebase 的模式**:

```bash
# 正确: 在本地功能分支上, 将其变基到最新主干, 整理后再推送
git switch feature-my-work
git rebase main
# 在 feature-my-work 从未被 push 的前提下, 这是安全的

# 危险: 永远不要这样做
git switch main
git rebase feature-branch   # 改写了 main 的历史!
git push --force            # 团队灾难的起点
```

---

## 6. 代码冲突的产生与合规解决

### 6.1 冲突产生的底层原因

冲突的本质是三方合并引擎的**决策失败**. 回顾三方合并的机制:

- 如果某行代码只有 `Ours`(当前分支)相对于公共祖先有修改 → 自动采用 `Ours`
- 如果某行代码只有 `Theirs`(被合并分支)相对于公共祖先有修改 → 自动采用 `Theirs`
- **如果 `Ours` 和 `Theirs` 都对公共祖先中的同一行(或相邻行)做了不同的修改 → 合并引擎无法自动裁决, 冲突发生**

从代码层面举例:

公共祖先中某行: `const timeout = 3000;`
`main` 分支修改为: `const timeout = 5000;`
`feature` 分支修改为: `const timeout = 10000;`

两个分支都动了同一行, 且改成了不同的值. Git 不知道哪个是"对的", 只能把两个版本都摆出来, 让人类来裁决.

---

### 6.2 物理状态剖析: 冲突时的终端与文件状态

当三方合并遭遇冲突时, 终端提示符通常会变成:

```
(main|MERGING) $
```

这表明当前仓库处于一个**中间悬停状态**: 合并已开始但尚未完成. 此时 `.git/MERGE_HEAD` 文件存在(记录了被合并分支的 commit 哈希), `.git/MERGE_MSG` 文件包含了预填写的合并提交说明.

执行 `git status` 可以看到:

```
On branch main
You have unmerged paths.

Unmerged paths:
  (use "git add <file>..." to mark resolution)
        both modified:   src/config.js
```

打开冲突文件 `src/config.js`, 会看到 Git 注入的冲突标记:

```javascript
function getConfig() {
  return {
<<<<<<< HEAD
    timeout: 5000,
=======
    timeout: 10000,
>>>>>>> feature-performance
    retries: 3
  };
}
```

**三段冲突标记的语义解析**:

| 标记 | 含义 |
|---|---|
| `<<<<<<< HEAD` | 以下内容来自**当前分支**(`HEAD` 指向的分支, 即 `main`)|
| `=======` | 分隔线: 上方是 `Ours`, 下方是 `Theirs` |
| `>>>>>>> feature-performance` | 以上内容来自**被合并进来的分支**(`feature-performance`)|

`<<<<<<< HEAD` 与 `=======` 之间是你当前分支的版本; `=======` 与 `>>>>>>> feature-performance` 之间是来自对方分支的版本.

---

### 6.3 解决冲突的标准四步流水线

**第一步: 定位所有冲突文件**

```bash
git status
# 或者通过 grep 快速定位冲突标记
grep -rn "<<<<<<" src/
```

**第二步: 手动编辑, 做出裁决并清除所有冲突标记**

用编辑器打开每个冲突文件, 根据业务逻辑决定最终版本. 修改后的文件中**不能残留任何 `<<<<<<<`, `=======`, `>>>>>>>` 标记符号**, 否则这些字符串会真实地出现在你的源代码中:

```javascript
// 裁决: 采用 feature 分支的 10000ms 超时(经过性能测试验证)
function getConfig() {
  return {
    timeout: 10000,
    retries: 3
  };
}
```

**第三步: 执行 `git add` 告知 Git 冲突已解决**

```bash
git add src/config.js
```

`git add` 在这里并不是"添加新文件"的意思, 而是向 Git 的暂存区(Index)发出信号: "这个文件的冲突已经被人工处理完毕, 请更新其在暂存区中的状态, 标记为已解决." Git 会将其从"Unmerged"状态移出.

**第四步: 执行 `git commit` 完成合并闭环**

```bash
git commit
```

由于 `.git/MERGE_MSG` 中已经预填了合并提交说明(通常是"Merge branch 'feature-performance' into main"), 直接 `:wq` 保存即可. 这次提交就是最终的 Merge Commit, 拥有两个父节点, 标志着合并过程的彻底完成.

---

### 6.4 中途放弃: 合并与变基的急停命令

如果在处理冲突的过程中越改越乱, 或者发现不应该在此时执行合并, 可以使用急停命令将仓库恢复到合并操作开始之前的干净状态:

```bash
# 放弃正在进行的 merge
git merge --abort

# 放弃正在进行的 rebase
git rebase --abort
```

这两条命令会清除所有中间状态文件(`.git/MERGE_HEAD`, `.git/rebase-merge/` 等), 将 `HEAD` 和工作区完整还原到操作开始前的状态. 是陷入混乱时的可靠后退路径.

---

## 7. 拣选提交

### 7.1 应用场景: 精准摘取单个提交

设想以下职场场景:

`main` 是生产发布分支. `feature-v2` 是一个正在开发中的大功能分支, 其中包含了大量未经测试的实验性代码. 某天, 你发现 `feature-v2` 分支上的某一个 commit(哈希 `9f3a1e7`)修复了一个在生产环境上也存在的严重 Bug. 你需要立刻把这个修复应用到 `main` 上, 但绝对不能把 `feature-v2` 上其他那些未成熟的代码一并带过去.

`git merge feature-v2` 会把整个分支全部并进来, 不是我们要的. 这时 `cherry-pick` 就是唯一正确的工具.

### 7.2 命令实战

```bash
git switch main
git cherry-pick 9f3a1e7
```

执行成功后, `main` 分支上会出现一个全新的 commit, 其内容与 `9f3a1e7` 完全一致.

**摘取多个连续 commit**:

```bash
# 摘取从 A 到 B 的所有 commit(不含 A, 含 B)
git cherry-pick A..B

# 摘取从 A 到 B 的所有 commit(含 A 和 B)
git cherry-pick A^..B

# 拣选多个提交
git cherry-pick abc1234 def5678
```

**常用参数**: 

```bash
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



---

### 7.3 底层动作详解

`cherry-pick` 的底层逻辑与 `rebase` 中的单步"补丁重放"完全相同:

1. **计算差异**: Git 计算目标 commit `9f3a1e7` 相对于其父节点的差异补丁(即这次提交究竟改了哪些文件的哪些行).
2. **应用补丁**: 将这个差异补丁应用到当前 `HEAD`(`main` 的最新节点)所代表的文件快照之上.
3. **生成新 commit**: 如果应用成功, 创建一个新的 commit 对象. 这个新 commit 的内容与 `9f3a1e7` 相同, 但其**父节点是 `main` 的前一个 commit**, 因此它拥有一个**全新的 SHA-1 哈希值**. 原始的 `9f3a1e7` 依然完整地存在于 `feature-v2` 分支的历史中, 二者互不影响.

**如果 cherry-pick 过程中遇到冲突**, 处理方式与 merge 冲突完全一致: 手动解决 → `git add` → `git cherry-pick --continue`. 放弃则执行 `git cherry-pick --abort`.

---

## 8. 暂存未完成的工作

### 8.1 场景痛点: 工作区不干净时的切换困境

设想你正在 `feature-checkout` 分支上修改支付逻辑, 已经改了三个文件, 但工作还没完成, 不适合提交. 此时运营同学告知生产环境 `main` 分支上有一个 P0 级崩溃 Bug 需要立刻修复.

直接切换分支会有什么问题? 如果工作区的改动与 `main` 分支存在文件冲突, Git 会拒绝切换. 即使不冲突, 将一个只写了一半的 feature 代码带入 `main` 分支的工作区也是危险的.

你不想提交一个"WIP: 写了一半"的 commit 来污染历史. `git stash` 是专为这个场景设计的解决方案.

---

### 8.2 核心命令矩阵

**压入暂存栈**

```bash
# 最简形式: 将当前工作区和暂存区的所有已跟踪文件改动压入栈
git stash

# 附加描述信息(推荐, 多个 stash 并存时必须这样做)
git stash save "WIP: refactoring checkout payment logic"
```

**查看暂存列表**

```bash
git stash list
```

输出示例:

```
stash@{0}: WIP on feature-checkout: a3f5c2e Implement cart total
stash@{1}: WIP on feature-checkout: WIP: refactoring checkout payment logic
stash@{2}: On main: hotfix temp save
```

`stash@{0}` 是最新压入的(栈顶), 数字越大越久远.

**恢复并弹出栈顶**

```bash
git stash pop
```

将 `stash@{0}` 的内容恢复到工作区, 同时将其从暂存列表中删除. 这是最常用的恢复操作.

**恢复特定暂存但不销毁**

```bash
git stash apply stash@{1}
```

将 `stash@{1}` 的内容应用到当前工作区, 但暂存列表中的 `stash@{1}` 条目依然保留. 适合需要将同一份 stash 内容应用到多个分支的场景.

**销毁特定暂存**

```bash
git stash drop stash@{1}
```

从列表中彻底删除 `stash@{1}`, 无法恢复.

**清空所有暂存**

```bash
git stash clear
```

清空整个 stash 栈. **执行前请三思**, 所有暂存的内容将不可恢复.

---

### 8.3 stash 的底层逻辑

`git stash` 的实现远比"临时保存"这个词语更有深度. 当你执行 `git stash` 时, Git 实际上在内部创建了**两个特殊的 commit 对象**:

1. **Index commit**: 保存当前**暂存区**(Staging Area / Index)的状态快照
2. **Working Tree commit**: 保存当前**工作区**未暂存改动的快照, 其父节点指向上面的 Index commit

这两个 commit 对象被存储在 Git 对象数据库中(`.git/objects/`), 并由 `refs/stash` 这个特殊引用以链表形式串联起来, 形成 stash 栈.

执行完 `git stash` 后, Git 将工作区和暂存区重置到当前分支最新 commit 的干净状态. 你的分支瞬间变得"Unmodified", 可以自由切换到任何分支去处理紧急任务.

```bash
# 典型的完整 stash 工作流
git stash save "WIP: payment refactor"   # 1. 将当前改动压栈, 工作区恢复干净
git switch main                           # 2. 切换到主干
git switch -c hotfix-null-pointer        # 3. 从主干创建修复分支
# ... 修复 Bug, 提交, 合并回 main ...
git switch feature-checkout              # 4. 回到原功能分支
git stash pop                            # 5. 弹出暂存, 恢复之前的工作现场
```

---

## 9. 本章小结

本章从物理磁盘层面彻底拆解了 Git 分支的本质——一个 41 字节的指针文件. 在此基础上, 我们系统梳理了分支管理的全部基础与高级操作参数, 尤其是 `--merged`, `--no-merged`, `--contains` 等在职场多分支协作中极具价值的检索工具.

合并策略一章揭示了 Fast-forward 与 Three-way Merge 的 DAG 拓扑决策逻辑, 以及 `--no-ff` 在企业实践中保留历史完整性的重要性. 变基(`rebase`)章节在讲清楚补丁重放机制的同时, 严肃申明了黄金法则——禁止在公共分支上改写历史.

冲突解决的四步流水线, 以及 `cherry-pick` 的补丁摘取模型和 `stash` 的临时 commit 机制, 共同构成了一套完整的本地分支作战工具体系. 掌握这些工具背后的对象模型, 才能在任何复杂的分支场景下做到胸有成竹, 不慌不乱.
