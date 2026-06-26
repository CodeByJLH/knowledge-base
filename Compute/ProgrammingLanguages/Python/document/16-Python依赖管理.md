# 第十六章: Python 依赖管理体系

## 16.1 包管理核心: pip 与云端到本地的物理去向

### 什么是包与远程仓库

PyPI(Python Package Index)是 Python 生态的中央软件仓库, 本质上是一个托管在 `https://pypi.org` 的巨型公共注册表。任何人都可以将自己打包好的 Python 模块上传至此, 供全球开发者免费下载。截止 2024 年, PyPI 已收录超过 50 万个独立项目包。

`pip` 是 Python 的官方包管理工具, 可以形象地将其比喻为一位**自动化物流快递员**——你只需下达一条指令(`pip install requests`), 它便会自动完成以下全套流程: 联系 PyPI 服务器查询包的元数据, 解析依赖关系, 从远端下载对应的归档文件, 并将其无损安装到本地文件系统的指定目录中。

### pip 核心命令矩阵

| 命令 | 功能说明 | 典型用法 |
|---|---|---|
| `pip install <pkg>` | 从 PyPI 下载并安装包 | `pip install requests==2.31.0` |
| `pip uninstall <pkg>` | 卸载已安装的包 | `pip uninstall requests` |
| `pip list` | 列出当前环境中所有已安装包及其版本 | `pip list` |
| `pip show <pkg>` | 展示某个包的详细元数据(版本, 路径, 依赖等) | `pip show requests` |
| `pip config` | 读写 pip 的持久化配置(如镜像源) | `pip config set global.index-url <url>` |
| `pip freeze` | 将当前环境的精确依赖快照输出到标准输出 | `pip freeze > requirements.txt` |
| `pip install -r` | 从 requirements 文件批量安装所有包 | `pip install -r requirements.txt` |

**配置国内镜像源(永久生效)**

在中国大陆网络环境下, 直连 PyPI 下载速度极慢。将全局镜像源切换至阿里云或清华大学镜像, 可将物理下载耗时从分钟级压缩至秒级。

```bash
# 永久修改全局镜像源为阿里云(写入 ~/.config/pip/pip.conf 或 %APPDATA%\pip\pip.ini)
pip config set global.index-url https://mirrors.aliyun.com/pypi/simple/

# 验证配置是否生效
pip config list
```

单次临时使用镜像源: 

```bash
pip install requests -i https://mirrors.aliyun.com/pypi/simple/
```

### 包的物理落脚点与初始化

执行 `pip install` 后, 包文件会被写入当前 Python 解释器对应的 `site-packages` 目录。不同平台的物理路径如下: 

| 平台 | 典型物理路径 |
|---|---|
| Linux / macOS (系统级) | `/usr/lib/python3.x/site-packages/` |
| Linux / macOS (用户级) | `~/.local/lib/python3.x/site-packages/` |
| Windows (系统级) | `C:\Python3x\Lib\site-packages\` |
| 虚拟环境(任意平台) | `<venv>/lib/python3.x/site-packages/` |

以 `requests` 包为例, 安装后 `site-packages` 中会出现以下物理文件: 

```
site-packages/
├── requests/                  # 包的源码目录(含 __init__.py)
│   ├── __init__.py
│   ├── adapters.py
│   ├── api.py
│   └── ...
└── requests-2.31.0.dist-info/ # 包的元数据目录(版本、许可证、依赖清单)
    ├── METADATA
    ├── RECORD                 # 记录所有已安装文件的路径与哈希
    └── WHEEL
```

**`import` 的检索顺序**

当解释器遇到 `import requests` 时, 它会按 `sys.path` 列表的顺序逐一扫描目录, 直到找到 `requests/` 目录或 `requests.py` 文件为止。`site-packages` 被自动加入 `sys.path`, 因此 pip 安装的包总能被找到。

```python
import sys

# 打印解释器的完整包检索路径列表
for path in sys.path:
    print(path)
```

**`Note`**: *`sys.path` 的第一个元素通常是空字符串 `''`, 代表当前工作目录, 这意味着本地同名文件会遮蔽(shadow)已安装的同名包——这是初学者常见的诡异 bug 来源。*

### 二进制 Wheels 格式的物理秘密

PyPI 上的同一个包往往会同时提供两种归档格式: 

**Source Distribution(`.tar.gz`)**

这是包的源代码压缩包。安装时 pip 会先解压, 然后在本地执行构建编译流程(`python setup.py build`)。若该包含有 C/C++ 扩展(如 `numpy`, `Pillow`), 本地必须预装对应的 C 编译器(`gcc`/`MSVC`)及系统头文件, 否则构建过程会因缺少 `gcc` 或 `Python.h` 而直接爆出难以排查的编译错误。

**Built Distribution(`.whl` / Wheel 格式)**

Wheel 文件(PEP 427)本质上是一个命名规则严谨的 ZIP 压缩包, 文件名格式如下: 

```
requests-2.31.0-py3-none-any.whl
│              │    │    │
│              │    │    └── ABI 标签: none = 无 C 扩展, any = 纯 Python 通用
│              │    └─────── Python 实现标签: py3 = CPython 3.x
│              └──────────── Python 版本标签
└─────────────────────────── 包名与版本
```

pip 安装 Wheel 时, 无需编译, 仅需将 ZIP 内容直接解压到 `site-packages` 目录。这使得含 C 扩展的重量级包(如 `scipy`)的安装时间从"等待编译的数分钟"压缩到"纯解压的几秒钟", 且完全消除了对本地 C 编译器的依赖。

pip 的优先级策略: 在同等版本号下, pip 会**优先选择 Wheel**, 仅在 Wheel 不存在或平台不匹配时才回退到源码包。

---

## 16.2 工业标准: Requirements 文件生态与隐式污染

### 经典生产灾难导入

2022 年某知名电商公司曾遭遇这样一场"幽灵灾难": 深夜例行部署时, CI/CD 流水线执行了 `pip install flask`, 自动抓取了 Flask 刚刚发布的 `2.3.0` 版本。该版本悄然废弃了 `before_first_request` 装饰器(Breaking Change), 而旧代码中大量使用了这个 API。线上服务在凌晨 3 点全部崩溃, 直到天亮排查了两小时才定位到根因。

**根本原因**: `pip install flask` 未指定版本号, 始终抓取最新版——这是生产环境的大忌。

### 实战工作流

**步骤一: 导出精确依赖快照**

```bash
# 将当前虚拟环境所有包的精确版本号冻结输出到文件
# pip freeze 的输出格式为 package==x.y.z, 精确到补丁版本
pip freeze > requirements.txt
```

`requirements.txt` 的典型内容: 

```
certifi==2024.2.2
charset-normalizer==3.3.2
idna==3.6
requests==2.31.0
urllib3==2.2.1
```

**步骤二: 理解版本限定符语法**

| 限定符 | 含义 | 示例 | 适用场景 |
|---|---|---|---|
| `==` | 精准锁定, 只允许这个确切版本 | `requests==2.31.0` | 生产环境, 要求确定性 |
| `>=` | 大于等于, 允许任意高版本 | `requests>=2.28.0` | 内部工具, 接受自动升级 |
| `<=` | 小于等于, 设定版本上限 | `requests<=2.31.0` | 已知高版本存在破坏性变更 |
| `!=` | 排除某个特定的问题版本 | `requests!=2.30.0` | 该版本存在已知严重 bug |
| `~=` | 波浪号兼容符, 允许最后一位自由变化 | `requests~=2.31.0` 等价于 `>=2.31.0, <2.32` | 补丁级自动修复 |
| `,` 组合 | 同时施加多个约束(取交集) | `requests>=2.28.0, <3.0.0` | 允许次版本升级, 拒绝大版本 |

**步骤三: 在新环境中一键复原**

```bash
# 创建全新虚拟环境
python -m venv .venv
source .venv/bin/activate  # Windows: .venv\Scripts\activate

# 按照快照文件精确安装所有依赖
pip install -r requirements.txt
```

**Note**: *`pip freeze` 会将虚拟环境中的每一个包(包括间接依赖)以 `==` 精准锁定, 这正是它的价值——任何人在任何机器上执行 `pip install -r requirements.txt`, 都会得到与你完全相同的环境。*

### 隐式依赖(Transitive Dependencies)的致命缺陷

`requirements.txt` 存在一个先天的架构性缺陷: 它是一个**扁平化的线性列表**, 无法表达依赖之间的**层级父子关系**。

考虑以下场景: 你的项目只真正"主动依赖"两个包: `flask` 和 `celery`。但 `pip freeze` 的输出可能长达 30 行, 因为 `flask` 自己依赖了 `werkzeug`, `jinja2`, `click`; `celery` 又依赖了 `kombu`, `billiard`, `amqp`……

```
# 你真正需要关心的(顶层直接依赖):
flask==3.0.2
celery==5.3.6

# 你从未主动安装的(传递性间接依赖, 被 pip freeze 混入同一文件):
werkzeug==3.0.1
jinja2==3.1.3
click==8.1.7
kombu==5.3.4
billiard==4.2.0
amqp==5.2.0
# ... 以及更深层的间接依赖 ...
```

**后果**: 六个月后, 当你想把 `flask` 升级到最新版时, 你不知道 `werkzeug==3.0.1` 这一行是 `flask` 的间接依赖还是你自己某天手动装的。没有人敢随意删除或升级任何一行, `requirements.txt` 逐渐演变成一个无人敢碰的"考古现场"。

这正是现代工具链(Poetry, uv)引入**分层锁文件**机制的核心动因。

---

## 16.3 噩梦降临: 深度剖析"依赖地狱(Dependency Hell)"

### 拓扑冲突案例还原

设想你的项目同时依赖包 `A` 和包 `C`: 

```
你的项目
├── A (机器学习框架 v1.0)
│   └── 要求: B (数值计算库) >= 2.0
└── C (数据可视化库 v3.5)
    └── 要求: B (数值计算库) < 1.5
```

包 `B` 的合法版本区间: `A` 要求 `[2.0, +∞)`, `C` 要求 `(-∞, 1.5)`, 两者的**交集为空集 ∅**。这在数学上是一个无解的线性不等式组, 在工程上则是一场无法调和的版本冲突——即依赖地狱。

### 旧版 pip 的破坏性逻辑: 后浪推前浪

旧版 pip(20.3 之前)采用"贪心顺序安装"策略, 没有全局依赖图的概念: 

```bash
# 第一步: 安装 A, pip 顺带装上 B 2.0
pip install package-a   # 安装 B 2.0 ✓

# 第二步: 安装 C, C 要求 B < 1.5
# 旧版 pip 直接将 B 2.0 卸载并强制降级为 B 1.4 ——"后浪推前浪"
pip install package-c   # 将 B 2.0 → 1.4 ✗
```

此后, 当代码中调用包 `A` 的功能时, `A` 在运行时动态加载 `B`, 发现 `B` 版本为 `1.4`, 其在 `2.0` 中新增的方法不存在, 立即抛出 `AttributeError` 或 `ImportError`。环境处于**被物理污染的非健康状态**, 且错误信息通常晦涩难懂, 排查成本极高。

### 现代 pip 的回溯解析机制(Backtracking)

现代 pip(20.3+ 引入, 基于 PEP 600 及 pubgrub 算法思想)在安装任何包之前, 先构建**有向无环图(DAG)**来对整个依赖空间进行全局推理: 

```
依赖 DAG 示意:

project
  ├─▶ A  ──requires──▶  B >= 2.0
  └─▶ C  ──requires──▶  B < 1.5

版本区间交集计算:
  [2.0, +∞) ∩ (-∞, 1.5) = ∅  ← 无解

触发回溯(Backtracking), 终止安装, 输出冲突报告:
ERROR: Cannot install package-a and package-c because these package versions
have conflicting dependencies.
  package-a requires B>=2.0
  package-c requires B<1.5
```

现代 pip **拒绝产生一个残缺状态**, 宁可以清晰的错误信息终止安装, 也不会悄悄写入一个自相矛盾的环境。这是"御敌于国门之外"的防御性工程哲学。

**Note**: *回溯算法在依赖树极度复杂时可能耗时较长(几十秒甚至数分钟), 这是正常现象——它在为你做数学上的全局搜索, 总好过安装后才发现运行时崩溃。*

---

## 16.4 现代化工程风向: 下一代包管理与确定性构建

### pyproject.toml 统一项目配置

PEP 518 确立了 `pyproject.toml` 作为 Python 项目的**统一配置入口**, 取代了历史上散落在 `setup.py`, `setup.cfg`, `MANIFEST.in` 等多个文件中的碎片化配置。

```toml
# pyproject.toml 的标准结构示例
[build-system]
requires = ["poetry-core"]
build-backend = "poetry.core.masonry.api"

[tool.poetry]
name = "my-service"
version = "0.1.0"

[tool.poetry.dependencies]
python = "^3.11"
requests = "^2.31.0"   # 只声明顶层直接依赖
flask = "^3.0.0"

[tool.poetry.dev-dependencies]
pytest = "^8.0"
```

### 锁文件的终极使命

Poetry 执行 `poetry lock` 后, 会生成 `poetry.lock` 文件。这是一份**完全展开的、包含所有层级依赖的精确快照**, 格式如下(节选): 

```toml
# poetry.lock(由工具自动生成, 禁止手动编辑)
[[package]]
name = "requests"
version = "2.31.0"
description = "Python HTTP for Humans."

[package.dependencies]
certifi = ">=2017.4.17"
charset-normalizer = ">=2,<4"

[metadata.files]
# 每个文件的 SHA-256 哈希值——这是供应链安全的核心
requests = [
    {file = "requests-2.31.0-py3-none-any.whl", hash = "sha256:58cd2187..."},
    {file = "requests-2.31.0.tar.gz",           hash = "sha256:942c5a75..."},
]
```

**为什么锁文件必须提交到 Git 仓库？**

| 场景 | 无锁文件 | 有锁文件提交至 Git |
|---|---|---|
| 新同事 `git clone` 后安装依赖 | 各自得到不同版本, "在我机器上没问题" | 100% 复现与 CI 相同的环境 |
| CI/CD 流水线构建 | 可能抓取昨晚刚发布的破坏性新版 | 精确还原锁定版本, 构建结果确定性 100% |
| 供应链投毒攻击 | 攻击者可篡改 PyPI 上的包内容而无法察觉 | SHA-256 哈希不匹配则立即拒绝安装并报错 |

SHA-256 哈希校验是对抗**中间人攻击(MITM)**与**供应链投毒**的绝对防线。即使镜像服务器被入侵, 篡改后的包文件哈希值必然与锁文件中的记录不符, Poetry/pip 会立即拒绝安装。

### 技术前沿: uv——Rust 驱动的超快包管理工具

`uv` 是由 Astral 公司用 **Rust** 语言从零重写的 Python 包管理工具(2024 年发布, 已获 Python 社区广泛采用)。其极致性能来自两项操作系统底层技术: 

**全局内容寻址缓存(Content-Addressed Cache)**

传统 pip 为每个虚拟环境独立复制包文件。`uv` 在用户主目录维护一个全局缓存, 每个包只按其内容哈希存储**一份**物理文件: 

```
~/.cache/uv/wheels/
└── requests-2.31.0-py3-none-any-<sha256>.whl  # 全局唯一, 只存一份
```

**文件系统硬链接(Hard Links)**

当多个虚拟环境需要同一个包时, `uv` 不复制文件, 而是在各 `site-packages` 下建立**硬链接**——指向同一块磁盘 inode 的多个目录条目。多个环境共享同一份物理字节, 磁盘占用近乎为零增量。

**性能对比**

| 操作 | pip | uv |
|---|---|---|
| 全新安装(无缓存) | ~30s | ~3s |
| 缓存命中安装 | ~5s | **<100ms** |
| 磁盘占用(10 个共享依赖的 venv) | 10x | ~1x(硬链接) |

```bash
# 安装 uv
pip install uv

# 用 uv 创建虚拟环境并安装依赖(比 pip 快 10-100 倍)
uv venv .venv
uv pip install -r requirements.txt

# 或直接使用 uv 的项目管理模式(类似 Poetry)
uv init my-project
uv add requests flask
uv lock   # 生成 uv.lock
uv sync   # 按锁文件同步环境
```

---

## 避坑指南: 可编辑模式的软路由秘密(pip install -e .)

当你正在开发一个内部公共库(例如公司的 `common-utils` 组件), 同时另一个项目需要引用它时, 常规 `pip install` 存在一个致命痛点——每次修改 `common-utils` 的源码后, 你必须重新执行 `pip install` 才能让改动在调用方生效。

**可编辑模式**(Editable Install, PEP 660)彻底解决了这个问题。

```bash
# 假设目录结构如下:
# ~/projects/
# ├── common-utils/   ← 你正在开发的内部库(含 pyproject.toml 或 setup.py)
# └── my-service/     ← 调用方项目

# 在 my-service 的虚拟环境中, 以可编辑模式安装 common-utils
cd ~/projects/my-service
source .venv/bin/activate
pip install -e ../common-utils
```

**物理实现原理**

`pip install -e .` 不会将任何源码文件复制到 `site-packages`。它只在 `site-packages` 中写入一个极小的"软路由"文件: 

```
# 旧版(setup.py 项目): 写入 .egg-link 文件
site-packages/common-utils.egg-link
↓ 内容: 指向 ~/projects/common-utils/ 的绝对路径

# 新版(pyproject.toml 项目, PEP 660): 写入 .pth 文件或动态加载器
site-packages/common-utils.pth
↓ 内容: /home/user/projects/common-utils/src
```

Python 解释器在启动时会扫描 `site-packages` 中的所有 `.pth` 文件, 并将其中的路径**追加到 `sys.path`**。于是, `import common_utils` 实际上直接加载的是 `~/projects/common-utils/` 下的源文件。

**核心工程价值**

```
修改 ~/projects/common-utils/common_utils/utils.py
         ↓
         无需重新 pip install
         ↓
在 my-service 中直接 import common_utils —— 改动实时生效
```

这在以下场景中具有不可替代的战略价值: 编写与调试企业级多仓库 Monorepo 中的共享组件、实时验证库的 API 设计、同时修改库本身与调用方代码时的快速迭代。

```python
# 验证可编辑安装是否生效
import common_utils
import inspect

# 若可编辑安装成功, 此路径将指向你的本地源码目录
print(inspect.getfile(common_utils))
# 输出: /home/user/projects/common-utils/common_utils/__init__.py
```

**Note**: *可编辑安装要求源码目录中存在 `pyproject.toml`(现代方式)或 `setup.py`(旧式)。裸目录无法被 `pip install -e` 识别。*

---

## 课后练习题

### 题目 1: 纯 Python 依赖冲突模拟器

用纯 Python 代码模拟一个简单的依赖树拓扑解析器。编写一个函数, 接收一个表达依赖关系的嵌套字典数据结构(例如: A 依赖 `B>=2.0`, C 依赖 `B<1.5`), 模拟包管理工具发现版本区间冲突的计算过程。当算法检测到无解的交集时, 抛出自定义的 `DependencyConflictError`, 并输出一份包含冲突路径的工程审计报告。

### 参考答案

```python
# dependency_resolver.py
# 演示核心主题: 版本区间交集计算 + 冲突路径追踪

from __future__ import annotations
from dataclasses import dataclass, field


# ── 版本号与区间原语 ──────────────────────────────────────────────

@dataclass(order=True)
class Version:
    """
    三段式语义化版本号的最小表示。
    使用元组比较, 直接映射到 Python 的字典序比较规则,
    避免引入任何外部依赖(如 packaging 库)。
    """
    major: int
    minor: int
    patch: int

    def __str__(self) -> str:
        return f"{self.major}.{self.minor}.{self.patch}"

    @staticmethod
    def parse(s: str) -> "Version":
        # 将 "2.0" 补全为 "2.0.0" 再解析, 兼容两段式版本号输入
        parts = s.strip().split(".")
        parts += ["0"] * (3 - len(parts))
        return Version(*map(int, parts))


@dataclass
class VersionConstraint:
    """
    单条版本约束: 一个操作符 + 一个版本号。
    支持 >=, <=, >, <, == 五种标准操作符。
    """
    op: str      # 操作符字符串, 如 ">="
    ver: Version # 约束基准版本

    def allows(self, v: Version) -> bool:
        """
        判断给定版本 v 是否满足本条约束。
        直接利用 Version 的 dataclass order 比较实现。
        """
        match self.op:
            case ">=": return v >= self.ver
            case "<=": return v <= self.ver
            case ">":  return v > self.ver
            case "<":  return v < self.ver
            case "==": return v == self.ver
            case _:    raise ValueError(f"未知操作符: {self.op}")

    @staticmethod
    def parse(s: str) -> "VersionConstraint":
        # 解析 ">=2.0", "<1.5" 等格式的约束字符串
        s = s.strip()
        for op in (">=", "<=", "!=", ">", "<", "=="):
            if s.startswith(op):
                return VersionConstraint(op, Version.parse(s[len(op):]))
        raise ValueError(f"无法解析约束: {s}")

    def __str__(self) -> str:
        return f"{self.op}{self.ver}"


# ── 自定义异常 ────────────────────────────────────────────────────

class DependencyConflictError(Exception):
    """
    当依赖关系图(DAG)中存在版本区间无解交集时抛出。
    携带完整的冲突路径信息, 便于上层工具生成审计报告。
    """
    def __init__(self, pkg: str, conflicts: list[tuple[str, str]]):
        # pkg: 发生冲突的包名
        # conflicts: [(要求方包名, 约束字符串), ...] 的列表
        self.pkg = pkg
        self.conflicts = conflicts
        report_lines = [
            f"\n{'='*55}",
            f"  依赖冲突审计报告 (Dependency Conflict Report)",
            f"{'='*55}",
            f"  冲突包: {pkg}",
            f"  冲突约束来源:",
        ]
        for requester, constraint in conflicts:
            report_lines.append(f"    - {requester} 要求 {pkg}{constraint}")
        report_lines += [
            f"  结论: 上述约束的版本区间交集为空集 ∅, 无法同时满足。",
            f"  建议: 升级或降级其中一个顶层依赖包以解除冲突。",
            f"{'='*55}",
        ]
        super().__init__("\n".join(report_lines))


# ── 候选版本数据库 ────────────────────────────────────────────────

# 模拟 PyPI 上包 B 的所有已发布版本列表
# 真实的 pip 会从 PyPI JSON API 拉取这份数据
AVAILABLE_VERSIONS: dict[str, list[Version]] = {
    "B": [
        Version(1, 0, 0), Version(1, 2, 0), Version(1, 4, 9),
        Version(2, 0, 0), Version(2, 1, 0), Version(3, 0, 0),
    ]
}


# ── 核心解析器 ────────────────────────────────────────────────────

def resolve(dependency_graph: dict[str, dict[str, list[str]]]) -> dict[str, Version]:
    """
    对依赖图进行版本约束求解。

    参数格式:
        {
            "A": {"B": [">=2.0"]},   # 包 A 要求 B 满足 >=2.0
            "C": {"B": ["<1.5"]},    # 包 C 要求 B 满足 <1.5
        }

    返回: 每个被依赖包的最终解析版本(取满足所有约束的最高版本)
    抛出: DependencyConflictError(当某个包的约束区间交集为空)
    """
    # 第一遍扫描: 收集针对每个包的所有约束及其来源(构建约束聚合表)
    # 格式: { "B": [("A", ConstraintObj), ("C", ConstraintObj)] }
    aggregated: dict[str, list[tuple[str, VersionConstraint]]] = {}

    for requester, deps in dependency_graph.items():
        for pkg, constraint_strs in deps.items():
            if pkg not in aggregated:
                aggregated[pkg] = []
            for cs in constraint_strs:
                aggregated[pkg].append((requester, VersionConstraint.parse(cs)))

    resolved: dict[str, Version] = {}

    # 第二遍扫描: 对每个被依赖包, 在候选版本集上过滤所有约束
    for pkg, constraints in aggregated.items():
        candidates = AVAILABLE_VERSIONS.get(pkg, [])

        # 逐一筛选: 保留同时满足所有约束的候选版本
        valid = [
            v for v in candidates
            if all(c.allows(v) for _, c in constraints)  # 所有约束必须同时成立(逻辑与)
        ]

        if not valid:
            # 约束区间交集为空集, 触发冲突报告并终止解析
            raise DependencyConflictError(
                pkg=pkg,
                conflicts=[(req, str(c)) for req, c in constraints]
            )

        # 取所有合法版本中最高的一个(贪心最优策略)
        resolved[pkg] = max(valid)

    return resolved


# ── 演示入口 ──────────────────────────────────────────────────────

if __name__ == "__main__":
    # 场景一: 存在版本冲突的依赖图
    # A 要求 B>=2.0, C 要求 B<1.5 —— 区间无交集
    conflict_graph = {
        "A": {"B": [">=2.0"]},
        "C": {"B": ["<1.5"]},
    }

    print("【场景一】存在版本冲突:")
    try:
        result = resolve(conflict_graph)
    except DependencyConflictError as e:
        print(e)

    print()

    # 场景二: 可成功解析的依赖图
    # A 要求 B>=2.0, D 要求 B<3.0 —— 区间交集为 [2.0, 3.0), 有解
    resolvable_graph = {
        "A": {"B": [">=2.0"]},
        "D": {"B": ["<3.0"]},
    }

    print("【场景二】可成功解析:")
    result = resolve(resolvable_graph)
    for pkg, ver in result.items():
        print(f"  ✓ 解析结果: {pkg} == {ver}")
```

**预期运行结果**

```
【场景一】存在版本冲突:

=======================================================
  依赖冲突审计报告 (Dependency Conflict Report)
=======================================================
  冲突包: B
  冲突约束来源:
    - A 要求 B>=2.0
    - C 要求 B<1.5
  结论: 上述约束的版本区间交集为空集 ∅, 无法同时满足。
  建议: 升级或降级其中一个顶层依赖包以解除冲突。
=======================================================

【场景二】可成功解析:
  ✓ 解析结果: B == 2.1.0
```

**原理解析**

场景二中, 满足 `B>=2.0` 且 `B<3.0` 的候选版本为 `{2.0.0, 2.1.0}`, 算法取最高版本 `2.1.0` 作为最终解析结果。这与现代 pip 的"在合法区间内取最高版本"的贪心策略完全一致。

---

## 本章小结

| 知识点 | 核心结论 |
|---|---|
| pip 与 PyPI | pip 是"快递员", PyPI 是"中央仓库"; 包的物理落脚点是 `site-packages` |
| Wheel vs tar.gz | 优先选 Wheel: 无需编译, 秒级安装, 免除对 C 编译器的依赖 |
| requirements.txt | `pip freeze` 生成精确快照; 生产环境必须使用 `==` 精准锁定 |
| 隐式依赖缺陷 | 扁平列表无法区分顶层依赖与传递依赖, 现代工具引入分层锁文件解决 |
| 依赖地狱 | 本质是版本约束区间的交集为空; 现代 pip 通过 DAG 回溯算法提前检测 |
| 锁文件 + 哈希 | 必须提交 Git; SHA-256 哈希是对抗供应链投毒的绝对防线 |
| uv | Rust 编写; 硬链接 + 全局缓存, 安装速度比 pip 快 10~100 倍 |
| 可编辑安装 | `.pth` 软路由直接指向源码目录; 修改源码无需重新安装, 开发利器 |
