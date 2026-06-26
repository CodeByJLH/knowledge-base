# 第六章: 模块与包 (Modules & Packages)

> **本章目标**: 理解 Python 代码组织的核心机制, 掌握模块、包的创建与导入, 深入底层运行原理, 并能够构建工程化的项目结构。

---

## 6.1 为什么需要模块与包?

想象你正在建造一座摩天大楼。没有人会把所有电线、水管、钢筋全部堆在一个房间里——工程师会将它们**按功能分区、分层管理**。Python 的模块与包正是解决同一个问题的答案: 将代码组织成可复用、可维护、可独立测试的单元。

随着项目规模扩大, 把所有代码写在一个 `.py` 文件里会带来以下问题:

- **难以维护**: 数千行代码堆在一起, 修改一处可能引发连锁反应。
- **难以协作**: 多人同时编辑同一文件冲突不断。
- **难以复用**: 好用的功能无法在其他项目中直接调用。
- **命名空间污染**: 所有变量、函数挤在全局作用域, 命名冲突频发。

模块与包正是 Python 解决这些问题的工程化答案。

---

## 6.2 核心概念辨析: 模块、包与库

在深入细节之前, 先把三个容易混淆的核心概念厘清楚。

### 6.2.1 模块 (Module)

**模块就是一个单独的 `.py` 文件**。它是 Python 代码组织的最小单元。

```
my_utils.py      ← 这就是一个模块
calculator.py    ← 这也是一个模块
```

一个模块可以包含:
- **变量**: 模块级别的常量或配置
- **函数**: 可复用的功能单元
- **类**: 数据结构与行为的封装
- **可执行代码**: 导入时会被自动执行的语句

### 6.2.2 包 (Package)

**包是一个包含 `__init__.py` 文件的目录**。它是将多个相关模块组织在一起的容器。

```
my_package/          ← 这是一个包 (目录)
├── __init__.py      ← 这个文件的存在, 使目录变成了包 (必须!)
├── module_a.py      ← 包内的模块
└── module_b.py      ← 包内的另一个模块
```

**Note**: *没有 `__init__.py` 的目录只是一个普通文件夹, Python 不会将其识别为包 (在 Python 3.3+ 中有"命名空间包"的概念, 但初学阶段请始终保留 `__init__.py`)。*

### 6.2.3 库 (Library)

**库是一个更宽泛的概念**, 它可以是:
- 一个单独的模块 (如 `math`)
- 一个包 (如 `os`)
- 多个包的集合 (如 `Django`, `NumPy`)

库通常是指**可供他人复用的代码集合**, 强调的是"可复用性"这一用途属性, 而非具体的文件结构形态。

```
层级关系 (从小到大):
模块 (单个 .py 文件)
  ↓ 多个模块组合
包 (含 __init__.py 的目录)
  ↓ 多个包/模块组合
库 (可供复用的代码集合, 概念层面)
```

---

## 6.3 `__name__` 与脚本执行模式

### 6.3.1 `__name__` 是什么?

每个 Python 模块都有一个内置属性 `__name__`。它的值取决于模块被使用的方式:

| 使用方式 | `__name__` 的值 |
|---|---|
| **直接运行** (`python my_module.py`) | `"__main__"` |
| **被其他文件导入** (`import my_module`) | `"my_module"` (模块文件名) |

### 6.3.2 `if __name__ == "__main__":` 的本质

这行代码是 Python 中最重要的惯用法之一。它让同一个文件**既能作为独立脚本运行, 又能作为模块被安全导入**。

```python
# 文件名: calculator.py
# 这是一个既可以直接运行, 也可以被导入的模块

def add(a, b):
    """
    加法函数。
    当此模块被导入时, 这个函数的定义会被执行并注册到命名空间中。
    """
    return a + b

def subtract(a, b):
    """减法函数。"""
    return a - b

def multiply(a, b):
    """乘法函数。"""
    return a * b

# ─────────────────────────────────────────────────
# 关键保护块: 只有当此文件被【直接运行】时才执行
# 当此文件被【import】时, __name__ 的值是 "calculator",
# 条件为 False, 以下测试代码不会执行。
# ─────────────────────────────────────────────────
if __name__ == "__main__":
    # 这里是模块的自测代码 (Self-test / Demo)
    print("=== 计算器模块自测 ===")
    
    # 测试加法
    result_add = add(10, 5)
    print(f"10 + 5 = {result_add}")   # 预期输出: 15
    
    # 测试减法
    result_sub = subtract(10, 5)
    print(f"10 - 5 = {result_sub}")   # 预期输出: 5
    
    # 测试乘法
    result_mul = multiply(10, 5)
    print(f"10 × 5 = {result_mul}")   # 预期输出: 50
    
    print("✓ 所有测试通过!")
```

**直接运行时** (`python calculator.py`):
```
=== 计算器模块自测 ===
10 + 5 = 15
10 - 5 = 5
10 × 5 = 50
✓ 所有测试通过!
```

**被其他文件导入时** (`import calculator`):
```python
# 文件名: main.py

import calculator  # 导入时, calculator.py 中的函数定义被执行
                   # 但 if __name__ == "__main__" 块被跳过

# 直接使用导入的函数, 不会触发任何测试输出
print(calculator.add(3, 7))    # 输出: 10
print(calculator.multiply(4, 6))  # 输出: 24
```

**Note**: *`if __name__ == "__main__":` 是 Python 的最佳实践, 而非语法强制要求。养成这个习惯, 可以让你的每一个模块都拥有内置的演示与测试能力。*

---

## 6.4 搜索路径机制: Python 如何找到模块?

当你写下 `import math` 时, Python 并不是魔法般地知道 `math` 在哪里。它遵循一套**严格的搜索顺序**。

### 6.4.1 `sys.path` —— 搜索路径列表

`sys.path` 是一个字符串列表, 存储了 Python 查找模块的所有目录路径。Python 按列表顺序逐一搜索, **找到第一个匹配项即停止**。

```python
# 文件名: explore_syspath.py
# 目的: 探索 Python 的模块搜索路径

import sys  # 导入 sys 模块, 它提供了对 Python 解释器的访问接口

print("Python 模块搜索路径 (sys.path):")
print("=" * 50)

# sys.path 是一个列表, 每个元素是一个目录字符串
# Python 会按照列表顺序依次搜索模块
for index, path in enumerate(sys.path):
    print(f"  [{index}] {path}")
```

典型输出示例 (路径因操作系统和环境而异):
```
Python 模块搜索路径 (sys.path):
==================================================
  [0] /home/user/my_project          ← ① 入口脚本所在目录 (最高优先级)
  [1] /home/user/my_project/lib      ← ② PYTHONPATH 环境变量中的路径
  [2] /usr/lib/python3.11            ← ③ Python 标准库目录
  [3] /usr/lib/python3.11/lib-dynload
  [4] /usr/local/lib/python3.11/dist-packages  ← ④ 第三方包 (site-packages)
```

### 6.4.2 搜索顺序详解

```
搜索顺序 (优先级从高到低):

① 入口脚本目录 (或交互式环境的当前目录)
        ↓  未找到
② PYTHONPATH 环境变量指定的目录
        ↓  未找到
③ Python 标准库目录
        ↓  未找到
④ site-packages (第三方包安装目录, 如 pip install 的包)
        ↓  仍未找到
    ⑤ 抛出 ModuleNotFoundError 异常
```

### 6.4.3 动态修改搜索路径

有时你需要在运行时临时添加搜索路径 (例如在非标准位置存放了自定义模块):

```python
# 文件名: dynamic_path.py
# 目的: 演示如何动态修改 sys.path

import sys
import os

# 方法一: 直接追加路径字符串
# 将自定义模块目录添加到搜索路径的末尾
sys.path.append("/home/user/my_custom_libs")

# 方法二: 插入到列表开头 (优先级最高, 会覆盖同名的标准库模块!)
# 警告: 谨慎使用, 可能导致意外的模块覆盖
sys.path.insert(0, "/home/user/high_priority_libs")

# 方法三 (推荐): 使用相对路径, 增强代码可移植性
# os.path.dirname(__file__) 获取当前脚本所在目录
# os.path.abspath 将相对路径转换为绝对路径
current_dir = os.path.dirname(os.path.abspath(__file__))
libs_dir = os.path.join(current_dir, "libs")  # 当前目录下的 libs 子目录

if libs_dir not in sys.path:  # 避免重复添加
    sys.path.insert(0, libs_dir)

print(f"已添加路径: {libs_dir}")
print(f"当前搜索路径数量: {len(sys.path)}")
```

> **⚠️ 避坑**: 动态修改 `sys.path` 只在当前进程中生效, 程序结束后失效。对于正式项目, 应通过正确的包结构或虚拟环境来管理依赖, 而非频繁修改 `sys.path`。

---

## 6.5 内建函数与标准库

### 6.5.1 内建函数 (Built-in Functions) —— Python 的底层本能

你每天使用的 `print()`, `len()`, `range()`, `type()` 从来不需要 `import`。这是因为它们属于 `builtins` 模块, Python 解释器启动时**自动加载**到所有命名空间中。

```python
# 文件名: explore_builtins.py
# 目的: 探索 Python 的内建函数来源

import builtins  # 虽然通常不需要显式导入, 但可以显式引用

# 查看所有内建名称的数量
all_builtins = dir(builtins)
print(f"Python 内建名称总数: {len(all_builtins)}")  # 通常约 160 个

# 筛选出所有内建函数 (名称不以 _ 开头的可调用对象)
builtin_funcs = [name for name in all_builtins
                 if not name.startswith("_") and callable(getattr(builtins, name))]

print(f"\n常用内建函数 (共 {len(builtin_funcs)} 个):")
# 每行打印 6 个, 方便阅读
for i in range(0, len(builtin_funcs), 6):
    print("  " + ", ".join(builtin_funcs[i:i+6]))

# 验证: print 函数实际上来自 builtins 模块
print(f"\nprint 函数的来源: {print.__module__}")  # 输出: builtins
print(f"len 函数的来源:   {len.__module__}")    # 输出: builtins
```

### 6.5.2 "自带电池" 哲学 (Batteries Included)

Python 的设计哲学之一是 **"Batteries Included"** (自带电池)。这意味着标准安装包含了海量实用模块, 无需安装任何第三方包即可完成大多数常见任务。

```python
# 文件名: standard_library_tour.py
# 目的: 巡览 Python 标准库的核心模块

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# sys 模块: Python 解释器的内部变量与函数
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
import sys

print("=== sys 模块 ===")
print(f"Python 版本:      {sys.version}")         # 完整版本字符串
print(f"Python 版本信息:  {sys.version_info}")     # 结构化版本元组
print(f"操作系统平台:     {sys.platform}")         # 'linux', 'win32', 'darwin'
print(f"最大整数值:       {sys.maxsize}")           # 平台最大整数
print(f"命令行参数:       {sys.argv}")              # 运行脚本时的命令行参数列表
print(f"默认编码:         {sys.getdefaultencoding()}")  # 通常是 'utf-8'

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# os 模块: 操作系统接口
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
import os

print("\n=== os 模块 ===")
print(f"当前工作目录:     {os.getcwd()}")            # 获取当前工作目录
print(f"操作系统类型:     {os.name}")                # 'nt' (Windows), 'posix' (Unix/Mac)
print(f"CPU 核心数:       {os.cpu_count()}")         # 可用 CPU 数量
print(f"用户主目录:       {os.path.expanduser('~')}")  # 展开 ~ 为完整路径

# os.path: 跨平台路径操作子模块
path_example = "/home/user/documents/report.txt"
print(f"\nos.path 路径操作演示 (路径: {path_example}):")
print(f"  目录部分:  {os.path.dirname(path_example)}")    # /home/user/documents
print(f"  文件名:    {os.path.basename(path_example)}")   # report.txt
print(f"  无扩展名:  {os.path.splitext(path_example)[0]}")  # /home/user/documents/report
print(f"  扩展名:    {os.path.splitext(path_example)[1]}")  # .txt

# 路径拼接 (推荐使用 os.path.join 而非字符串拼接, 保证跨平台兼容)
new_path = os.path.join("/home", "user", "projects", "myapp", "main.py")
print(f"  路径拼接:  {new_path}")   # /home/user/projects/myapp/main.py

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# math 模块: 数学函数
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
import math

print("\n=== math 模块 ===")
print(f"π (圆周率):       {math.pi}")               # 3.141592653589793
print(f"e (自然常数):     {math.e}")                 # 2.718281828459045
print(f"√16:              {math.sqrt(16)}")          # 4.0
print(f"2 的 10 次方:     {math.pow(2, 10)}")        # 1024.0
print(f"向上取整 3.2:     {math.ceil(3.2)}")         # 4
print(f"向下取整 3.9:     {math.floor(3.9)}")        # 3
print(f"绝对值 -5.5:      {math.fabs(-5.5)}")        # 5.5
print(f"sin(π/2):         {math.sin(math.pi / 2)}")  # 1.0 (正弦值)
print(f"log(100, 10):     {math.log(100, 10)}")      # 2.0 (以 10 为底 100 的对数)
```

### 6.5.3 `dir()` 函数 —— 模块探索利器

`dir()` 是探索 Python 对象内部结构的最强工具之一。它返回一个对象所有**属性和方法**的名称列表。

```python
# 文件名: explore_with_dir.py
# 目的: 掌握 dir() 函数的两种核心用法

import math
import os

# ────────────────────────────────────────
# 用法一: dir() 不带参数 —— 查看【当前作用域】的所有名称
# ────────────────────────────────────────
my_variable = 42
my_list = [1, 2, 3]

print("=== dir() 不带参数: 当前作用域 ===")
current_scope_names = dir()
# 过滤掉以双下划线开头的内置名称, 只看用户定义的名称
user_names = [name for name in current_scope_names if not name.startswith("__")]
print(f"当前作用域中的用户定义名称: {user_names}")
# 输出类似: ['math', 'my_list', 'my_variable', 'os']

# ────────────────────────────────────────
# 用法二: dir(object) 带参数 —— 查看【特定对象】的所有属性和方法
# ────────────────────────────────────────
print("\n=== dir(math): 探索 math 模块 ===")
math_names = dir(math)
print(f"math 模块共有 {len(math_names)} 个属性/方法")

# 过滤出不以 _ 开头的公开接口 (Public API)
math_public = [name for name in math_names if not name.startswith("_")]
print(f"math 模块的公开接口 ({len(math_public)} 个):")
# 每行打印 8 个
for i in range(0, len(math_public), 8):
    print("  " + ", ".join(math_public[i:i+8]))

# 探索字符串对象的方法
print("\n=== dir('hello'): 探索字符串的方法 ===")
str_methods = [m for m in dir("hello") if not m.startswith("_")]
print(f"字符串的公开方法 ({len(str_methods)} 个):")
for i in range(0, len(str_methods), 8):
    print("  " + ", ".join(str_methods[i:i+8]))

# 配合 help() 使用: 查看某个方法的详细说明
print("\n=== 使用 help() 查看方法详情 ===")
help(math.sqrt)  # 查看 sqrt 函数的文档字符串
```

> **💡 技巧**: `dir()` + `help()` 是探索陌生模块的黄金组合。先用 `dir()` 列出所有可用名称, 再用 `help()` 查看感兴趣的函数/方法的详细文档。

---

## 6.6 多种导入语法详解

Python 提供了多种导入语法, 各有其适用场景和优劣。

### 6.6.1 四种导入方式对比

```python
# 文件名: import_styles.py
# 目的: 对比四种导入方式的语法、效果与适用场景

# ════════════════════════════════════════
# 方式一: import module (推荐常用方式)
# ════════════════════════════════════════
import math
import os

# 使用时需要加模块前缀 math. / os.
# 优点: 清晰表明函数来源, 避免命名冲突
# 适用: 日常开发的首选方式
result = math.sqrt(25)     # 明确知道 sqrt 来自 math 模块
cwd   = os.getcwd()        # 明确知道 getcwd 来自 os 模块
print(f"√25 = {result}, 当前目录 = {cwd}")

# ════════════════════════════════════════
# 方式二: from module import name (按需导入)
# ════════════════════════════════════════
from math import sqrt, pi, ceil
from os import getcwd, path

# 使用时不需要模块前缀, 更简洁
# 优点: 减少代码冗余, 适合频繁使用某几个函数的场景
# 风险: 若导入的名称与局部变量同名, 会发生命名冲突
result2 = sqrt(36)     # 直接调用, 无需 math. 前缀
result3 = ceil(3.14)   # 直接调用
print(f"√36 = {result2}, ceil(3.14) = {result3}, π = {pi:.4f}")

# ════════════════════════════════════════
# 方式三: import module as alias (别名导入)
# ════════════════════════════════════════
import math as m
import os.path as osp
import datetime as dt

# 为模块指定短别名, 减少输入量
# 优点: 既保留了命名空间隔离, 又简化了书写
# 标准惯例: numpy -> np, pandas -> pd, matplotlib.pyplot -> plt
result4 = m.sqrt(49)           # 使用别名 m 代替 math
exists  = osp.exists("/tmp")   # 使用别名 osp 代替 os.path
today   = dt.date.today()      # 使用别名 dt 代替 datetime
print(f"√49 = {result4}, /tmp 存在: {exists}, 今天: {today}")

# ════════════════════════════════════════
# 方式四: from module import * (通配符导入 ⚠️ 慎用!)
# ════════════════════════════════════════
from math import *  # 将 math 的所有公开名称导入当前命名空间

# 此后可以直接使用 math 中的所有函数和常量
result5 = sin(pi / 6)    # 直接使用, 无需 math. 前缀
result6 = cos(0)          # 直接使用
print(f"sin(π/6) = {result5:.4f}, cos(0) = {result6:.1f}")

# ⚠️ 严重风险演示: 通配符导入的命名污染
x = 100
print(f"导入前 e 的值 (自定义变量): {x}")   # x = 100

# 如果你在此之前定义了变量 e = 2.71 (自然常数的近似值),
# from math import * 会用 math.e 覆盖你的变量!
# 这种静默覆盖极难调试!
print(f"from math import * 后, e 的值: {e}")  # e = 2.718... (math.e, 覆盖了任何同名变量!)
```

### 6.6.2 导入方式选择指南

```
┌─────────────────────────────────────────────────────────┐
│              导入方式选择决策树                          │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  是否是第三方大型库 (numpy, pandas)?                    │
│    ↓ 是                                                 │
│    → 使用 import X as alias (遵循社区惯例)              │
│                                                         │
│  是否只需要模块中的 1-3 个函数?                        │
│    ↓ 是                                                 │
│    → 使用 from module import func1, func2               │
│                                                         │
│  是否需要模块中的大多数功能?                            │
│    ↓ 是                                                 │
│    → 使用 import module (保留命名空间前缀)              │
│                                                         │
│  是否是 from X import * ?                               │
│    → ⛔ 避免使用! 仅在交互式探索时考虑                  │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

---

## 6.7 包的工程化设计

### 6.7.1 构建你的第一个包

让我们构建一个真实的项目结构来理解包的设计。设想我们在开发一个**数学工具箱 (mathtools)**:

```
mathtools/                    ← 顶层包目录
├── __init__.py               ← 包的初始化文件 (必须!)
├── basic.py                  ← 子模块: 基础运算
├── advanced.py               ← 子模块: 高级运算
└── geometry/                 ← 子包 (嵌套包)
    ├── __init__.py           ← 子包的初始化文件 (必须!)
    ├── shapes.py             ← 子包的子模块: 形状计算
    └── coordinates.py        ← 子包的子模块: 坐标计算
```

在脑海中把这棵目录树可视化:

```
mathtools (根包)
    │
    ├── basic.py (模块)        → 加法、减法、乘除
    ├── advanced.py (模块)     → 平方根、对数、幂运算
    │
    └── geometry (子包)
            │
            ├── shapes.py      → 圆形、矩形、三角形面积
            └── coordinates.py → 直角坐标、极坐标转换
```

现在来实现这些文件:

```python
# ── 文件: mathtools/basic.py ──────────────────────────────
# 基础数学运算模块
# 本模块被 mathtools 包导入时, 路径为 mathtools.basic

# 模块级常量: 版本号 (在包内部使用, 供调试追踪)
MODULE_VERSION = "1.0.0"

def add(a, b):
    """
    两数相加。
    
    参数:
        a (int|float): 第一个加数
        b (int|float): 第二个加数
    返回:
        int|float: 两数之和
    """
    return a + b

def subtract(a, b):
    """两数相减。返回 a - b 的结果。"""
    return a - b

def multiply(a, b):
    """两数相乘。"""
    return a * b

def divide(a, b):
    """
    两数相除。
    包含除零错误检查, 避免程序崩溃。
    """
    if b == 0:
        # 抛出 ValueError 而非 ZeroDivisionError, 提供更友好的错误信息
        raise ValueError(f"除数不能为零! 你提供的除数是: {b}")
    return a / b
```

```python
# ── 文件: mathtools/advanced.py ──────────────────────────────
# 高级数学运算模块
# 本模块依赖 Python 标准库的 math 模块

import math  # 从标准库导入 math, 用于底层数学运算

def square_root(n):
    """
    计算平方根。
    
    注意: 本函数内部调用了 math.sqrt,
    但对外暴露的接口名称是 square_root, 更具语义化。
    """
    if n < 0:
        raise ValueError(f"负数没有实数平方根! 输入值: {n}")
    return math.sqrt(n)

def power(base, exponent):
    """计算 base 的 exponent 次幂。"""
    return math.pow(base, exponent)

def logarithm(n, base=math.e):
    """
    计算对数。
    
    参数:
        n (float):    真数 (必须大于 0)
        base (float): 底数 (默认为自然常数 e, 即自然对数)
    """
    if n <= 0:
        raise ValueError(f"对数的真数必须大于 0! 输入值: {n}")
    return math.log(n, base)
```

```python
# ── 文件: mathtools/geometry/shapes.py ──────────────────────────────
# 几何形状计算子模块
# 本模块属于 mathtools.geometry 子包, 完整导入路径: mathtools.geometry.shapes

import math  # 需要 math.pi 计算圆的面积和周长

# ─── 圆形 ────────────────────────────────────────
def circle_area(radius):
    """
    计算圆的面积。
    公式: π × r²
    
    参数:
        radius (float): 半径, 必须为正数
    """
    if radius <= 0:
        raise ValueError(f"半径必须为正数, 收到: {radius}")
    # math.pi 是标准库提供的高精度圆周率
    return math.pi * radius ** 2

def circle_perimeter(radius):
    """
    计算圆的周长。
    公式: 2 × π × r
    """
    if radius <= 0:
        raise ValueError(f"半径必须为正数, 收到: {radius}")
    return 2 * math.pi * radius

# ─── 矩形 ────────────────────────────────────────
def rectangle_area(width, height):
    """
    计算矩形面积。
    公式: 宽 × 高
    """
    return width * height

def rectangle_perimeter(width, height):
    """
    计算矩形周长。
    公式: 2 × (宽 + 高)
    """
    return 2 * (width + height)

# ─── 三角形 ────────────────────────────────────────
def triangle_area(base, height):
    """
    计算三角形面积 (已知底和高)。
    公式: (底 × 高) / 2
    """
    return (base * height) / 2

def triangle_area_heron(a, b, c):
    """
    用海伦公式计算三角形面积 (已知三边长)。
    公式: √(s × (s-a) × (s-b) × (s-c)), 其中 s = (a+b+c)/2
    """
    s = (a + b + c) / 2  # 半周长
    area_squared = s * (s - a) * (s - b) * (s - c)
    if area_squared < 0:
        raise ValueError("三条边长无法构成有效三角形!")
    return math.sqrt(area_squared)
```

### 6.7.2 `__init__.py` —— 包的门面

`__init__.py` 是包最重要的文件。它有三个核心作用:

1. **标记身份**: 告诉 Python "这个目录是一个包"
2. **初始化逻辑**: 包被导入时自动执行的代码
3. **控制公开接口**: 决定 `from package import *` 时暴露哪些名称

```python
# ── 文件: mathtools/__init__.py ──────────────────────────────
# mathtools 包的初始化文件
# 当用户执行 import mathtools 或 from mathtools import X 时, 此文件首先被执行。

# ─── 包的元信息 ────────────────────────────────────────
# 这些变量是 Python 包的标准惯例, 工具链 (如 pip, setuptools) 会读取它们
__version__ = "1.2.0"         # 包的版本号
__author__  = "Python 教程"   # 作者
__email__   = "tutorial@example.com"

# ─── 主动导入子模块, 简化用户的使用路径 ────────────────────────────────────────
# 没有这些导入, 用户必须写: from mathtools.basic import add
# 有了这些导入, 用户可以直接写: from mathtools import add
from mathtools.basic import add, subtract, multiply, divide
from mathtools.advanced import square_root, power, logarithm

# ─── 控制 from mathtools import * 的行为 ────────────────────────────────────────
# __all__ 明确定义了通配符导入时对外暴露的公开接口
# 未列在 __all__ 中的名称, 在 from mathtools import * 时不会被导入
__all__ = [
    # 基础运算函数 (来自 basic 子模块)
    "add",
    "subtract",
    "multiply",
    "divide",
    # 高级运算函数 (来自 advanced 子模块)
    "square_root",
    "power",
    "logarithm",
    # 版本信息
    "__version__",
]

# ─── 包初始化时执行的逻辑 ────────────────────────────────────────
# 可在此处做环境检查、资源预加载等操作
print(f"mathtools 包 v{__version__} 已加载。")  # 生产环境通常不打印, 此处仅用于演示
```

```python
# ── 文件: mathtools/geometry/__init__.py ──────────────────────────────
# geometry 子包的初始化文件

# 从子模块中提升常用函数到子包的顶层命名空间
# 使用户可以写 from mathtools.geometry import circle_area
# 而非 from mathtools.geometry.shapes import circle_area
from mathtools.geometry.shapes import (
    circle_area,
    circle_perimeter,
    rectangle_area,
    rectangle_perimeter,
    triangle_area,
    triangle_area_heron,
)

# 子包的公开接口声明
__all__ = [
    "circle_area",
    "circle_perimeter",
    "rectangle_area",
    "rectangle_perimeter",
    "triangle_area",
    "triangle_area_heron",
]
```

### 6.7.3 使用我们构建的包

```python
# ── 文件: main.py (项目根目录) ──────────────────────────────
# 演示如何使用 mathtools 包的各种导入方式

# 方式一: 导入顶层包 (利用 __init__.py 中的提升导入)
from mathtools import add, square_root
print(f"3 + 4 = {add(3, 4)}")                  # 输出: 7
print(f"√144 = {square_root(144)}")             # 输出: 12.0

# 方式二: 从子模块精准导入
from mathtools.basic import divide
from mathtools.advanced import logarithm

print(f"10 / 3 = {divide(10, 3):.4f}")          # 输出: 3.3333
print(f"ln(e) = {logarithm(2.718281828):.4f}")  # 输出: 1.0000 (自然对数)

# 方式三: 从子包导入
from mathtools.geometry import circle_area, rectangle_area

circle_a = circle_area(5)            # 半径为 5 的圆的面积
rect_a   = rectangle_area(4, 6)      # 4×6 矩形的面积
print(f"圆面积 (r=5):  {circle_a:.4f}")   # 输出: 78.5398
print(f"矩形面积 (4×6): {rect_a}")        # 输出: 24

# 方式四: 使用别名简化子包名
import mathtools.geometry as geo

# 通过别名访问子包中的函数
print(f"周长 (r=5): {geo.circle_perimeter(5):.4f}")  # 输出: 31.4159
```

---

## 6.8 `__all__` 与导入控制

### 6.8.1 为什么需要 `__all__`?

```python
# 文件名: demo_all.py
# 目的: 演示 __all__ 对命名空间污染的防护作用

# ─── 没有 __all__ 的模块 (危险!) ───────────────────────────────
# 假设 dirty_module.py 的内容:
#
#   import os          ← 导入的外部模块
#   import sys         ← 导入的外部模块
#   _private_var = 42  ← 私有变量 (约定俗成)
#   PUBLIC_API = "hello"  ← 真正的公开接口
#
# 当用户执行 from dirty_module import * 时:
# os, sys, _private_var, PUBLIC_API 全部被导入到当前命名空间!
# 这会带来极大的命名污染风险。

# ─── 有 __all__ 的模块 (安全!) ───────────────────────────────
# 假设 clean_module.py 的内容:
#
#   import os    ← 内部使用的导入
#   import sys   ← 内部使用的导入
#   _helper = "内部使用"  ← 私有辅助变量
#
#   __all__ = ["PUBLIC_API", "process_data"]  ← 精确声明公开接口!
#
#   PUBLIC_API = "hello"
#   def process_data(): pass
#
# 当用户执行 from clean_module import * 时:
# 只有 PUBLIC_API 和 process_data 被导入。
# os, sys, _helper 全部被屏蔽。

# __all__ 的本质: 它是一份"对外承诺书"
# 明确告知使用者: "这些是我的稳定公开接口, 其余都是内部实现细节。"
```

### 6.8.2 `__all__` 的最佳实践

```python
# 文件名: api_module.py
# 目的: 演示 __all__ 的规范用法

import os    # 内部依赖 (不应对外暴露)
import math  # 内部依赖 (不应对外暴露)

# ─── 私有内部函数 (以 _ 开头) ───────────────────────────────
def _validate_input(value):
    """内部验证函数, 不对外暴露。"""
    if not isinstance(value, (int, float)):
        raise TypeError(f"期望数字类型, 收到: {type(value).__name__}")
    return True

# ─── 公开 API 函数 ───────────────────────────────
def safe_sqrt(value):
    """对外公开的安全平方根计算函数。"""
    _validate_input(value)  # 调用内部验证函数
    if value < 0:
        raise ValueError("不支持负数平方根")
    return math.sqrt(value)

def safe_log(value, base=10):
    """对外公开的安全对数计算函数。"""
    _validate_input(value)
    if value <= 0:
        raise ValueError("对数真数必须大于 0")
    return math.log(value, base)

LIBRARY_VERSION = "2.0.1"  # 对外公开的常量

# __all__: 精确定义公开接口
# from api_module import * 只会导入以下三个名称:
__all__ = ["safe_sqrt", "safe_log", "LIBRARY_VERSION"]
# os, math, _validate_input 均被屏蔽, 不会被通配符导入
```

---

## 6.9 相对导入

### 6.9.1 绝对导入 vs 相对导入

**绝对导入**: 从项目根目录开始写完整的导入路径。
**相对导入**: 使用 `.` 和 `..` 表示当前包和父包的相对位置。

```python
# ── 文件结构 ───────────────────────────────
# my_project/
# ├── main.py
# └── mypackage/
#     ├── __init__.py
#     ├── module_a.py
#     ├── module_b.py
#     └── subpkg/
#         ├── __init__.py
#         └── module_c.py
```

```python
# ── 文件: mypackage/module_b.py ──────────────────────────────
# 演示相对导入的使用

# ─── 绝对导入 (推荐, 更清晰) ───────────────────────────────
# 从项目根目录开始写完整路径
from mypackage.module_a import some_function  # 绝对路径导入

# ─── 相对导入 (仅在包内部使用!) ───────────────────────────────
# . 代表当前包 (mypackage)
from . import module_a                    # 导入当前包中的 module_a
from .module_a import some_function       # 从当前包的 module_a 导入函数

# .. 代表父包 (当前包的上一级)
# 此语法只在 subpkg/module_c.py 中才有意义 (从 subpkg 到 mypackage)
# from .. import module_a               # 在 subpkg 内部: 导入父包的 module_a
# from ..module_b import something      # 在 subpkg 内部: 导入父包的 module_b 中的名称
```

```python
# ── 文件: mypackage/subpkg/module_c.py ──────────────────────────────
# 演示从深层子包进行相对导入

# . 代表当前包 (subpkg)
from . import __init__                    # 导入当前子包 (不常用, 仅演示)

# .. 代表父包 (mypackage)
from .. import module_a                   # 从父包 mypackage 导入 module_a
from ..module_b import some_function      # 从父包的 module_b 导入函数

# 相对导入的 . 计数规则:
# .    = 当前包
# ..   = 父包
# ...  = 父父包 (祖父包)
# 以此类推, 每多一个点就往上一级
```

> **⚠️ 重要限制**: 相对导入**只能在包内部使用**。直接用 `python module_b.py` 运行包内的模块时, 相对导入会失败并报错 `ImportError: attempted relative import with no known parent package`。

---

## 6.10 底层机制: 字节码与 `__pycache__`

### 6.10.1 Python 的执行流程

当你运行一个 `.py` 文件时, Python 并非直接逐行解释源代码。背后经历了以下步骤:

```
源代码 (.py 文件)
        ↓ 词法分析 + 语法分析
抽象语法树 (AST, Abstract Syntax Tree)
        ↓ 编译
字节码 (.pyc 文件, 存储于 __pycache__/)
        ↓ 解释执行
Python 虚拟机 (CPython VM)
        ↓ 最终
程序输出
```

### 6.10.2 `__pycache__` 目录揭秘

```python
# 文件名: explore_pycache.py
# 目的: 了解 __pycache__ 的工作机制

import os
import sys
import py_compile  # Python 标准库: 手动触发字节码编译

# 查看当前 Python 解释器版本
print(f"Python 版本: {sys.version_info.major}.{sys.version_info.minor}")
# 输出: Python 版本: 3.11 (以实际版本为准)

# __pycache__ 目录的命名规则:
# .pyc 文件名格式: 模块名.CPython-版本号.pyc
# 例如: calculator.cpython-311.pyc
# 这个命名允许不同 Python 版本共存 (Python 3.10 和 3.11 的字节码互不干扰)

# 手动查看 __pycache__ 内容 (如果存在)
pycache_path = os.path.join(os.getcwd(), "__pycache__")

if os.path.exists(pycache_path):
    print(f"\n__pycache__ 目录内容:")
    for f in os.listdir(pycache_path):
        file_path = os.path.join(pycache_path, f)
        size = os.path.getsize(file_path)
        print(f"  {f}  ({size} 字节)")
else:
    print("\n当前目录下还没有 __pycache__ 目录")
    print("运行 import 语句后会自动创建。")
```

运行 `import calculator` 后, 目录结构变化:

```
── 导入前 ──          ── 导入后 ──
my_project/           my_project/
└── calculator.py     ├── calculator.py
                      └── __pycache__/
                          └── calculator.cpython-311.pyc  ← 自动生成!
```

### 6.10.3 性能真相: 加速的是"加载", 不是"运行"

这是初学者最常见的误解:

```
┌─────────────────────────────────────────────────────────┐
│               字节码缓存的真相                           │
├────────────────────────┬────────────────────────────────┤
│  ✅ 确实加速的部分     │  ❌ 不会加速的部分              │
├────────────────────────┼────────────────────────────────┤
│  读取源码并解析         │  函数执行速度                  │
│  词法分析 / 语法分析   │  循环运行速度                  │
│  编译为字节码           │  算法的时间复杂度              │
│  (即"加载"阶段)        │  I/O 操作速度                  │
├────────────────────────┴────────────────────────────────┤
│  本质: .pyc 是"跳过了源码编译"步骤的快捷方式            │
│  一旦模块加载完毕进入执行阶段, .pyc 与 .py 运行速度相同  │
│                                                         │
│  类比: .pyc 就像"速溶咖啡粉" vs "咖啡豆"               │
│        冲泡更快, 但喝的过程 (执行) 一样花时间           │
└─────────────────────────────────────────────────────────┘
```

```python
# 文件名: pycache_demo.py
# 目的: 用时间测量验证字节码缓存只加速"加载"而非"执行"

import time
import importlib

# ─── 第一次导入: 需要编译, 稍慢 ───────────────────────────────
start = time.perf_counter()
import math                     # 第一次导入, 可能触发字节码生成
end = time.perf_counter()
print(f"第一次导入 math: {(end - start) * 1000:.3f} 毫秒")

# ─── 重新导入: 从字节码加载, 略快 ───────────────────────────────
importlib.reload(math)           # 强制重新加载模块

start = time.perf_counter()
importlib.reload(math)           # 此次加载利用 __pycache__ 中的 .pyc
end = time.perf_counter()
print(f"重新加载 math:  {(end - start) * 1000:.3f} 毫秒")

# ─── 函数执行速度完全一样 ───────────────────────────────
# 无论是否有 .pyc 缓存, math.sqrt(16) 的执行时间完全相同
start = time.perf_counter()
for _ in range(1_000_000):
    math.sqrt(16)  # 执行 100 万次, 测量纯执行速度
end = time.perf_counter()
print(f"math.sqrt 执行 100 万次: {(end - start) * 1000:.1f} 毫秒")
print("(此速度与是否有 .pyc 缓存完全无关)")
```

---

## 6.11 常用标准库实战

### 6.11.1 `datetime` —— 时间处理

```python
# 文件名: datetime_demo.py
# 目的: 掌握 Python 日期时间处理的核心用法

from datetime import datetime, date, timedelta

# ─── 获取当前时间 ───────────────────────────────
now = datetime.now()              # 当前本地时间 (带时分秒)
today = date.today()              # 今天的日期 (不带时分秒)

print(f"当前时间: {now}")          # 输出: 2024-03-15 14:30:25.123456
print(f"今天日期: {today}")        # 输出: 2024-03-15
print(f"年: {now.year}, 月: {now.month}, 日: {now.day}")
print(f"时: {now.hour}, 分: {now.minute}, 秒: {now.second}")

# ─── 格式化日期时间 ───────────────────────────────
# strftime: string format time (将 datetime 转为字符串)
formatted = now.strftime("%Y年%m月%d日 %H:%M:%S")
print(f"\n格式化输出: {formatted}")  # 输出: 2024年03月15日 14:30:25

# 常用格式代码:
# %Y: 四位年份  %m: 两位月份  %d: 两位日期
# %H: 24 小时制  %M: 分钟  %S: 秒
iso_format = now.strftime("%Y-%m-%dT%H:%M:%S")  # ISO 8601 格式
print(f"ISO 格式: {iso_format}")  # 输出: 2024-03-15T14:30:25

# ─── 解析日期字符串 ───────────────────────────────
# strptime: string parse time (将字符串转为 datetime)
date_str = "2024-12-25 09:00:00"
parsed = datetime.strptime(date_str, "%Y-%m-%d %H:%M:%S")
print(f"\n解析字符串: {date_str} → {parsed}")

# ─── 时间计算 (timedelta) ───────────────────────────────
# timedelta 表示时间间隔 (时长)
one_week   = timedelta(weeks=1)
three_days = timedelta(days=3)
two_hours  = timedelta(hours=2)

next_week = today + one_week
print(f"\n今天: {today}")
print(f"一周后: {next_week}")
print(f"三天前: {today - three_days}")

# 计算两个日期之间的天数差
start_date = date(2024, 1, 1)   # 2024 年元旦
end_date   = date(2024, 12, 31) # 2024 年最后一天
diff = end_date - start_date
print(f"\n2024 年共有 {diff.days + 1} 天")
```

### 6.11.2 综合实战: 用包结构管理代码

```python
# 文件名: project_demo.py
# 目的: 演示在真实项目中如何协同使用多个标准库模块

import os
import sys
import math
import datetime

def generate_report(data_points):
    """
    生成数学统计报告。
    
    本函数综合使用了多个标准库模块:
    - math: 计算统计值 (平方根、对数)
    - os: 获取运行环境信息
    - sys: 获取 Python 版本信息
    - datetime: 生成报告时间戳
    
    参数:
        data_points (list): 数值数据列表
    返回:
        str: 格式化的报告字符串
    """
    if not data_points:
        raise ValueError("数据列表不能为空!")
    
    n = len(data_points)
    
    # ─── 基础统计 (使用内建函数) ───────────────────────────────
    total   = sum(data_points)      # 内建函数: 求和
    mean    = total / n             # 平均值
    minimum = min(data_points)      # 内建函数: 最小值
    maximum = max(data_points)      # 内建函数: 最大值
    
    # ─── 标准差 (使用 math 模块) ───────────────────────────────
    # 方差 = Σ(x - mean)² / n
    variance = sum((x - mean) ** 2 for x in data_points) / n
    std_dev  = math.sqrt(variance)  # 标准差 = √方差
    
    # ─── 报告元数据 (使用 os, sys, datetime) ───────────────────────────────
    now       = datetime.datetime.now()
    report_time = now.strftime("%Y-%m-%d %H:%M:%S")
    python_ver  = f"{sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro}"
    platform    = sys.platform
    
    # ─── 组装报告字符串 ───────────────────────────────
    report = f"""
╔══════════════════════════════════════╗
║         数学统计分析报告              ║
╠══════════════════════════════════════╣
║  生成时间: {report_time}
║  Python 版本: {python_ver}  平台: {platform}
╠══════════════════════════════════════╣
║  数据点数量: {n:>6}
║  总和:       {total:>10.2f}
║  平均值:     {mean:>10.2f}
║  最小值:     {minimum:>10.2f}
║  最大值:     {maximum:>10.2f}
║  标准差:     {std_dev:>10.2f}
╚══════════════════════════════════════╝
"""
    return report

if __name__ == "__main__":
    # 模块自测: 直接运行此文件时执行
    test_data = [23.5, 45.2, 12.8, 67.1, 34.9, 56.3, 28.4, 41.7, 19.6, 52.0]
    print(generate_report(test_data))
```

---

## 6.12 避坑指南

### 6.12.1 ⚠️ 循环导入 (Circular Imports)

**循环导入**是初学者最常踩的坑之一。当两个模块互相导入对方时就会发生:

```
module_a.py 导入 module_b
module_b.py 导入 module_a  ← 形成循环!
```

```python
# 错误示范: 循环导入
# ── 文件: bad_a.py ──────────────────────────────
from bad_b import func_b   # bad_a 导入 bad_b

def func_a():
    return "我是 A"

# ── 文件: bad_b.py ──────────────────────────────
from bad_a import func_a   # bad_b 又导入 bad_a → 形成循环!

def func_b():
    return "我是 B"

# 运行任一文件时会报错:
# ImportError: cannot import name 'func_a' from partially initialized module 'bad_a'
```

**正确解决方案**:

```python
# 解决方案一: 重构代码, 提取共享逻辑到第三个模块
# ── 文件: common.py (新增共享模块) ──────────────────────────────
# 将两个模块共同依赖的逻辑抽取到此文件
SHARED_CONFIG = {"version": "1.0"}

def shared_helper():
    return "我是共享工具函数"

# ── 文件: good_a.py ──────────────────────────────
from common import shared_helper  # 只依赖 common, 不依赖 good_b

def func_a():
    helper_result = shared_helper()  # 调用共享函数
    return f"A 调用了 {helper_result}"

# ── 文件: good_b.py ──────────────────────────────
from common import shared_helper  # 只依赖 common, 不依赖 good_a

def func_b():
    helper_result = shared_helper()
    return f"B 调用了 {helper_result}"
```

```python
# 解决方案二: 延迟导入 (在函数内部导入, 而非模块顶层)
# 适用于无法轻易重构代码结构时的临时方案

# ── 文件: delayed_a.py ──────────────────────────────
def func_a():
    # 将导入语句放在函数内部
    # 仅在函数被调用时才执行导入, 此时两个模块都已初始化完毕
    from delayed_b import func_b  # 延迟导入
    result_b = func_b()
    return f"A 调用了 B: {result_b}"
```

### 6.12.2 ⚠️ 命名冲突 —— 自定义文件遮蔽标准库

这是一个极其隐蔽的错误, 可能让你调试数小时!

```
错误场景:
你创建了一个名为 string.py 的文件 (与 Python 标准库同名!)
当任何代码执行 import string 时, 会加载你的 string.py 而非标准库的 string!
```

```python
# 文件名: naming_conflict_demo.py (演示命名冲突的危险性)
# ⛔ 危险: 假设当前目录下有一个 string.py 文件

# 情景一: 你在当前目录创建了 string.py, 内容是你自己的代码
# import string  → 导入的是你的 string.py, 而非标准库!

# 情景二: 同名文件导致的错误
try:
    import string               # 尝试导入 string 模块
    print(string.ascii_letters) # 标准库有这个属性
except AttributeError as e:
    print(f"错误: {e}")
    print("很可能是当前目录有一个同名的 string.py 遮蔽了标准库!")
    print("检查 sys.path[0] 目录中的文件命名!")

# ─── 预防措施 ───────────────────────────────
# 以下是一些容易与标准库冲突的常见命名, 务必避免:
DANGEROUS_NAMES = [
    "string.py",    # 遮蔽 string 模块
    "os.py",        # 遮蔽 os 模块 (极度危险!)
    "sys.py",       # 遮蔽 sys 模块 (极度危险!)
    "math.py",      # 遮蔽 math 模块
    "random.py",    # 遮蔽 random 模块
    "json.py",      # 遮蔽 json 模块
    "time.py",      # 遮蔽 time 模块
    "logging.py",   # 遮蔽 logging 模块
    "test.py",      # 可能与测试框架冲突
    "input.py",     # 遮蔽内建函数名 (不是模块, 但也有风险)
]

print("\n⚠️ 以下文件名会遮蔽同名标准库, 务必避免使用:")
for name in DANGEROUS_NAMES:
    print(f"  ✗  {name}")
```

### 6.12.3 避坑总结

```
┌─────────────────────────────────────────────────────────┐
│                   常见坑与解决方案                       │
├───────────────────┬─────────────────────────────────────┤
│  问题             │  解决方案                           │
├───────────────────┼─────────────────────────────────────┤
│  循环导入         │  提取共享逻辑到第三模块              │
│                   │  或使用函数内部延迟导入              │
├───────────────────┼─────────────────────────────────────┤
│  命名遮蔽         │  避免使用标准库同名文件              │
│  (自定义文件      │  给自定义模块起有意义的项目专属名称  │
│   覆盖标准库)     │  (如 my_utils.py, project_math.py)  │
├───────────────────┼─────────────────────────────────────┤
│  命名空间污染     │  避免 from module import *           │
│  (通配符导入)     │  使用 __all__ 明确声明公开接口       │
├───────────────────┼─────────────────────────────────────┤
│  相对导入错误     │  包内部用相对导入                    │
│                   │  包外部 (直接运行) 用绝对导入        │
├───────────────────┼─────────────────────────────────────┤
│  找不到模块       │  检查 sys.path, 确认安装包           │
│  (ModuleNotFound) │  虚拟环境是否激活?                   │
└───────────────────┴─────────────────────────────────────┘
```

---

## 6.13 文档查阅指南

学会查阅官方文档是每位 Python 开发者必备的核心技能。

### 6.13.1 官方文档入口

```
Python 官方文档: https://docs.python.org/zh-cn/3/

关键页面:
├── 教程 (Tutorial):      https://docs.python.org/zh-cn/3/tutorial/
├── 标准库参考 (Library): https://docs.python.org/zh-cn/3/library/
├── 模块索引 (Index):     https://docs.python.org/zh-cn/3/py-modindex.html
└── 语言参考 (Reference): https://docs.python.org/zh-cn/3/reference/
```

### 6.13.2 用代码内省文档

```python
# 文件名: doc_guide.py
# 目的: 学会在代码中查阅文档

import math
import os

# ─── 方法一: help() 函数 ───────────────────────────────
# 查看模块的完整文档
help(math)               # 查看 math 模块的所有函数文档
help(math.sqrt)          # 查看 sqrt 函数的文档
help(str.format)         # 查看字符串 format 方法的文档
help(os.path)            # 查看 os.path 子模块的文档

# ─── 方法二: __doc__ 属性 ───────────────────────────────
# 快速查看某个对象的文档字符串
print(math.__doc__[:100])         # math 模块的文档 (前 100 字符)
print(math.sqrt.__doc__)          # sqrt 函数的完整文档字符串
print(list.append.__doc__)        # list.append 方法的文档字符串

# ─── 方法三: dir() 初探 + help() 深入 ───────────────────────────────
# 先用 dir() 列出模块所有名称, 再用 help() 查看感兴趣的部分
print("\n=== 探索 os.path 模块 ===")
os_path_funcs = [f for f in dir(os.path) if not f.startswith("_")]
print(f"os.path 的公开函数: {os_path_funcs}")

# 对感兴趣的函数调用 help()
help(os.path.join)        # 查看路径拼接函数的文档
help(os.path.exists)      # 查看路径存在检查函数的文档

# ─── 方法四: __file__ 属性 (找到模块的源文件位置) ───────────────────────────────
print(f"\nmath 模块位置: {getattr(math, '__file__', '内建模块, 无文件')}")
print(f"os 模块位置:   {os.__file__}")
# 你可以打开这些 .py 文件直接阅读源代码!
```

---

## 6.14 本章总结

本章系统学习了 Python 模块与包的核心机制。以下是知识要点回顾:

```
第六章知识图谱:

模块 (Module)
    ├── 定义: 单个 .py 文件
    ├── __name__: 区分"直接运行"与"被导入"
    ├── if __name__ == "__main__": 模块自测保护块
    └── sys.path: 模块搜索路径 (4 级优先级)

包 (Package)
    ├── 定义: 含 __init__.py 的目录
    ├── __init__.py: 包的身份标记 + 初始化逻辑 + 接口控制
    ├── __all__: 控制 import * 的暴露范围
    └── 相对导入: . (当前包) / .. (父包), 仅限包内部

底层机制
    ├── __pycache__/: 字节码缓存目录
    ├── .pyc 文件: 编译后的字节码
    └── 加速"加载"而非"运行"

导入语法
    ├── import module (推荐)
    ├── from module import name (按需导入)
    ├── import module as alias (别名)
    └── from module import * (⚠️ 慎用)

避坑清单
    ├── ⚠️ 循环导入: 提取共享逻辑或延迟导入
    ├── ⚠️ 命名遮蔽: 避免与标准库同名
    └── ⚠️ 命名污染: 避免通配符导入
```

---

## 6.15 练习题

**练习 1**: 创建一个名为 `mymath` 的包, 包含 `operations.py` (加减乘除) 和 `stats.py` (均值、最大值、最小值)。在 `__init__.py` 中提升所有函数到包顶层, 并设置 `__all__`。

**练习 2**: 在你的 `operations.py` 中, 使用 `if __name__ == "__main__":` 编写一组自测代码, 确保直接运行时打印测试结果, 被导入时保持静默。

**练习 3**: 编写一段代码, 使用 `dir()` 和循环打印出 `os` 模块中所有包含 "path" 字样的名称。

**练习 4**: 创建两个模块 `module_x.py` 和 `module_y.py`, 尝试制造一个循环导入, 观察报错信息, 然后重构代码修复它。

**练习 5**: 使用 `datetime` 和 `os` 模块, 编写一个函数 `log_message(msg)`, 将 `[时间戳] 消息` 的格式写入当前目录下的 `app.log` 文件中。

---

*本章由 Python 教程编写组整理。如需进一步探索标准库, 请访问 [docs.python.org/zh-cn/3/library/](https://docs.python.org/zh-cn/3/library/) 查阅完整文档。*
