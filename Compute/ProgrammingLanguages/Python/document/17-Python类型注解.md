# 第 17 章: Python 类型注解体系 (Type Hinting System)

> **本章目标**: 不仅教你类型注解的基础语法, 更要从底层视角拆解其"真伪本质", 帮助你建立清晰、硬核的心智模型。

---

## 17.1 颠覆认知: Python 类型注解的真与伪

### 一个让整个团队彻夜未眠的生产事故

深夜 02:17, 某电商平台的订单系统突然开始批量抛出异常:

```
AttributeError: 'NoneType' object has no attribute 'get'
```

事故根源是一个核心的 `fetch_order_detail()` 函数。这个函数长达 300 余行, 内部调用了三个第三方物流 API。三个月前, 其中一家物流商悄悄变更了接口协议: 当订单处于"异常拦截"状态时, 原本返回 `dict` 的接口开始返回 `None`。

由于函数的入参和出参没有任何类型标注, 接盘维护这段代码的工程师在没有任何契约约束的情况下, 直接调用了 `.get("tracking_id")`, 完全没有意识到返回值可能是 `None`。

**这次事故影响了 4 万笔订单, 线上故障持续了 3 小时 40 分钟。**

根本原因只有一个: **函数的物理契约（入参类型、返回值类型）对所有人都是不可见的黑盒。**

---

### 核心认知: 彻底击碎你的错误直觉

在我们深入语法之前, 必须严肃地告诉你一件关键的事:

> **Python 的类型注解在本质上是"伪类型校验"或"提示性标签"（Type Hints）。在程序运行时, Python 解释器（CPython）会完全无视类型注解, 绝对不会因为你把类型写错了而在运行时报错或拦截。它对运行时的物理内存、执行性能没有任何直接加速作用。**

用代码来彻底证明这一点:

```python
# Python 解释器运行时完全无视类型注解的铁证
# 这段代码声称 add() 接收两个 int, 返回一个 str
# 但实际上我们传入列表, 也完全不会报错

def add(a: int, b: int) -> str:
    # 注意: 这里实际返回的是 int, 而非声明的 str
    # CPython 不会检查, 不会拦截, 不会报错
    return a + b

# 甚至可以传入字符串, 解释器照样执行
result = add("hello, ", "world")
print(result)   # 输出: hello, world
print(type(result))  # 输出: <class 'str'>

# 传入列表? 同样不报错（只要列表支持 + 运算）
result2 = add([1, 2], [3, 4])
print(result2)  # 输出: [1, 2, 3, 4]
```

---

### 类型注解的物理去向: `__annotations__` 字典

那么, 类型注解写进去之后, 究竟去了哪里?

**答案: 它们被存入了函数或类对象的 `__annotations__` 属性字典中, 作为运行时可任意读写的普通元数据。**

从 CPython 底层来看 (`Objects/funcobject.c` 中的 `PyFunctionObject` 结构体), 函数对象持有一个 `func_annotations` 指针, 它指向的正是这个字典。这意味着类型注解在物理层面就是一个普通的 Python `dict`, 与任何其他字典没有本质区别。

下面这段脚本, 让你亲眼见证"类型注解只是可任意揉捏的普通数据":

```python
# 演示 __annotations__ 的物理本质
# 目的: 证明类型注解在运行时就是一个普通的字典

def greet(name: str, age: int) -> str:
    return f"Hello, {name}! You are {age} years old."

# 步骤 1: 读取函数原始声明的注解字典
# __annotations__ 是一个普通的 Python dict 对象
original_annotations: dict = greet.__annotations__
print("原始注解字典:", original_annotations)
# 输出: {'name': <class 'str'>, 'age': <class 'int'>, 'return': <class 'str'>}

# 步骤 2: 篡改注解字典 —— 把 age 的类型从 int 改成 float
# 这是对一个普通字典做 key 赋值, Python 解释器不会阻止任何操作
greet.__annotations__["age"] = float
print("篡改 age 后:", greet.__annotations__)
# 输出: {'name': <class 'str'>, 'age': <class 'float'>, 'return': <class 'str'>}

# 步骤 3: 注入一个根本不存在的虚假字段
greet.__annotations__["fake_param"] = list
print("注入虚假字段后:", greet.__annotations__)
# 输出: {'name': <class 'str'>, 'age': <class 'float'>, 'return': <class 'str'>, 'fake_param': <class 'list'>}

# 步骤 4: 函数本身依然正常运行, 解释器完全不在乎字典里写了什么
result: str = greet("Alice", 30)
print("函数调用结果:", result)
# 输出: Hello, Alice! You are 30 years old.
```

---

### 物理流向图: Python 类型注解的完整生命周期

```
┌─────────────────────────────────────────────────────────────────────┐
│                     你的 Python 源码文件 (.py)                       │
│                                                                     │
│   def fetch_user(uid: int) -> dict | None:                         │
│       ...                                                           │
└──────────────┬──────────────────────────────────────────────────────┘
               │
               ├─────────────────────────────────────────────┐
               │                                             │
               ▼                                             ▼
┌──────────────────────────┐              ┌──────────────────────────────┐
│   阶段 1: 编写时          │              │   阶段 2: 运行前 (静态分析)   │
│   IDE 智能辅助            │              │   mypy / pyright 扫描器       │
│                          │              │                              │
│  PyCharm / VS Code       │              │  像雷达一样扫描全部源码,        │
│  读取 __annotations__    │              │  构建类型推断图谱。             │
│  提供 100% 精准补全:       │              │  发现类型冲突即输出            │
│                          │              │  "编译期级别"错误报告,         │
│  fetch_user(uid=▌)       │              │  阻断错误代码进入代码仓库。     │
│      → 提示: uid: int    │              │                              │
│  返回值 → dict 的所有方法  │              │  error: Item "None" of      │
│          自动弹出        │              │  "dict | None" has no attr   │
│                          │              │  "get"  [union-attr]         │
└──────────────────────────┘              └──────────────────────────────┘
                                                          │
                                                          │ 通过静态检查
                                                          ▼
                              ┌────────────────────────────────────────┐
                              │   阶段 3: 运行时 (CPython 解释器)        │
                              │                                        │
                              │   CPython 将类型注解元数据存入           │
                              │   func.__annotations__ 字典后,         │
                              │   完全"擦除"所有类型约束,               │
                              │   只执行纯粹的动态业务逻辑。             │
                              │                                        │
                              │   类型注解 → 对性能/内存零影响           │
                              │   类型错误 → 运行时不报错、不拦截        │
                              └────────────────────────────────────────┘
```

---

### 现代工程的守护神: mypy 静态检查工具

既然解释器不管类型, 我们就需要在代码提交和运行前引入外部工具进行强力卡点。`mypy` 正是这个"前置门卫"。

**安装与使用:**

```bash
# 安装 mypy
pip install mypy

# 对单个文件执行静态检查
mypy your_script.py

# 对整个项目目录执行检查
mypy src/

# 开启严格模式 (推荐企业项目使用)
mypy --strict your_script.py
```

`mypy` 的工作逻辑可以类比为"编译期类型检查": 它在代码运行之前, 像雷达一样扫描全部源码, 构建类型推断图谱, 将所有潜在的类型冲突（包括你可能忘写的 `None` 判断）转化为精确的错误报告, 在问题进入生产环境之前将其消灭。

---

## 17.2 筑基: 基础类型注解实战

### 变量注解

```python
# 基础内置类型的变量注解语法
# 格式: 变量名: 类型 = 初始值

user_id: int = 1001
price: float = 99.9
is_active: bool = True
username: str = "alice"
raw_data: bytes = b"\x89PNG"

# 只声明类型, 不赋初始值 (常用于类属性声明)
# 此时变量并未真正存在于内存中, 只在 __annotations__ 中留有记录
pending_count: int
```

### 函数三要素注解

```python
# 函数注解的完整语法范式:
# def 函数名(形参: 类型, 形参: 类型 = 默认值) -> 返回类型:

def create_user(
    name: str,             # 形参注解: name 必须是字符串
    age: int,              # 形参注解: age 必须是整数
    role: str = "viewer",  # 带默认值的形参注解: 默认权限为 "viewer"
) -> dict:                 # 返回值注解: 返回一个字典
    return {"name": name, "age": age, "role": role}


# 无返回值的函数使用 None 作为返回类型注解
def log_event(message: str, level: str = "INFO") -> None:
    print(f"[{level}] {message}")
```

### 容器类型注解: 新旧时代对比

Python 3.9 之前, 内置容器（`list`, `dict` 等）不支持直接作为泛型使用, 必须从 `typing` 模块导入大写别名。Python 3.9+ ([PEP 585]) 彻底解决了这一问题。

```python
# ── 新时代: Python 3.9+ (PEP 585) ──────────────────────────────────
# 直接使用内置原生类进行泛型注解, 无需导入任何模块

scores: list[int] = [98, 87, 76]
config: dict[str, float] = {"threshold": 0.95, "lr": 0.001}
point: tuple[float, float] = (3.14, 2.71)
unique_tags: set[str] = {"python", "typing", "mypy"}

# 嵌套容器
leaderboard: list[dict[str, int]] = [{"alice": 100}, {"bob": 88}]


# ── 旧时代: Python 3.8 及以下 ───────────────────────────────────────
# 必须从 typing 模块导入大写泛型别名
# 原因: 旧版 CPython 的内置类型不支持下标操作（即 list[int] 会报 TypeError）

from typing import List, Dict, Tuple, Set

scores_old: List[int] = [98, 87, 76]
config_old: Dict[str, float] = {"threshold": 0.95}
point_old: Tuple[float, float] = (3.14, 2.71)
unique_tags_old: Set[str] = {"python", "typing"}
```

**新旧语法速查对比表:**

| 语义 | Python 3.9+ (推荐) | Python 3.8 及以下 |
|---|---|---|
| 整数列表 | `list[int]` | `List[int]` |
| 字符串到浮点数的字典 | `dict[str, float]` | `Dict[str, float]` |
| 双浮点数元组 | `tuple[float, float]` | `Tuple[float, float]` |
| 字节集合 | `set[bytes]` | `Set[bytes]` |
| 嵌套字典列表 | `list[dict[str, int]]` | `List[Dict[str, int]]` |

`Note`: *阅读开源老项目源码时看到大写的 `List`、`Dict` 不要困惑, 这是历史遗留写法, 功能完全相同, 只是 Python 3.9+ 已不再推荐。*

---

## 17.3 进阶: 复杂场景下的现代类型组合

### Union 与防御 None 的终极武器 Optional

```python
# ── Union: 表达"可能是多种类型之一" ─────────────────────────────────

# Python 3.10+ (PEP 604): 推荐使用竖线语法, 简洁直观
def parse_id(raw: str | int) -> int:
    return int(raw)

# Python 3.9 及以下: 使用 Union (功能等价)
from typing import Union
def parse_id_old(raw: Union[str, int]) -> int:
    return int(raw)


# ── Optional: 生产环境中引发 90% 崩溃的高危场景 ─────────────────────
# str | None 与 Optional[str] 完全等价
# 含义: 该返回值要么是一个字符串, 要么是 None

from typing import Optional

def find_user(user_id: int) -> dict | None:  # 3.10+ 写法
    # 模拟数据库查询: 找不到用户时返回 None
    db = {1: {"name": "Alice"}, 2: {"name": "Bob"}}
    return db.get(user_id)


# ── mypy 强制要求: 使用 None 可能的返回值前必须做类型守卫 ─────────────
# 以下是"危险代码" —— mypy 会拒绝这段代码通过检查:
#
#   user = find_user(999)
#   print(user["name"])   # error: Item "None" of "dict | None" has no attribute "__getitem__"
#
# 正确的防御写法: Type Guard (类型守卫)
def display_user(user_id: int) -> None:
    user: dict | None = find_user(user_id)

    # mypy 要求: 必须先排除 None 的可能性, 才能安全访问字典
    if user is None:
        print(f"用户 {user_id} 不存在。")
        return

    # 经过 is None 检查后, mypy 将 user 的类型收窄为 dict
    print(f"用户名: {user['name']}")
```

### 类型别名与万能的 Any

```python
# ── 类型别名 (Type Alias): 用业务语义替代技术术语 ─────────────────────
# 将复杂的类型表达式赋值给一个有意义的名字
# 极大提升代码可读性, 尤其在复杂业务模型中效果显著

# Python 3.12+: 推荐使用 type 关键字声明别名
type UserID = int
type OrderID = int
type UserProfile = dict[str, str | int]

# Python 3.9 ~ 3.11: 使用 TypeAlias 显式声明
from typing import TypeAlias
UserID_old: TypeAlias = int

# Python 3.8: 直接赋值 (隐式别名, 功能相同)
UserID_compat = int

# 使用别名: 函数签名瞬间具备业务语义
def transfer_points(from_uid: UserID, to_uid: UserID, amount: int) -> None:
    pass  # 比 from_uid: int 更清晰地传达了业务意图


# ── typing.Any: 彻底关闭静态检查的逃生舱门 ─────────────────────────
from typing import Any

# Any 的含义: 告诉 mypy "我知道自己在做什么, 请对这个变量闭嘴"
# mypy 会接受 Any 类型与任何其他类型的混用, 不产生任何警告
def legacy_adapter(data: Any) -> Any:
    # 用于对接无法改造的老旧系统或动态结构极强的代码
    return data

# ⚠️  强烈警告: 绝对不要图省事而滥用 Any
# 一旦你在某个关键变量上使用了 Any, 整条类型防线从该点开始瞬间崩溃
# mypy 的保护半径将从该变量向下游全部失效, 退化回"裸奔"状态
# 正确心态: Any 是针对真实无法描述的动态类型的最后手段, 而非懒人语法糖
```

### 鸭子类型的终极代码体现: Protocol

`Protocol` ([PEP 544]) 实现了"结构化子类型（Structural Subtyping）"——只要一个对象"看起来像鸭子、走起来像鸭子", 静态检查器就认可它是鸭子, 无需显式继承任何基类。这在解耦系统架构时拥有极强的威力。

```python
from typing import Protocol, runtime_checkable

# 定义一个协议: 任何实现了 log(message: str) 方法的对象,
# 都被认为满足 SupportsLog 协议, 无需显式继承
@runtime_checkable  # 允许在运行时使用 isinstance() 进行协议检查
class SupportsLog(Protocol):
    def log(self, message: str) -> None:
        ...  # 协议只声明接口契约, 不提供实现


# ── 两个完全独立的类, 互不相关, 也不继承 SupportsLog ──────────────────

class FileLogger:
    # 只要实现了 log(message: str) -> None, 就自动满足 SupportsLog 协议
    def log(self, message: str) -> None:
        print(f"[FILE] {message}")


class CloudLogger:
    def log(self, message: str) -> None:
        print(f"[CLOUD] {message}")

    def flush(self) -> None:
        pass  # 有额外方法完全没问题, 协议是最小接口约束


# ── 函数接受协议类型, 而非具体类 ─────────────────────────────────────
# 参数类型声明为 SupportsLog, 表示: "我只需要你能 log(), 其他不关心"
# mypy 会验证: 传入的对象是否真的实现了 log(message: str) -> None
def process_order(order_id: int, logger: SupportsLog) -> None:
    logger.log(f"开始处理订单 {order_id}")
    # ... 业务逻辑 ...
    logger.log(f"订单 {order_id} 处理完成")


# FileLogger 和 CloudLogger 均可传入, 无需继承任何基类
# mypy 只凭"方法特征签名"就完成了类型合法性验证
process_order(1001, FileLogger())
process_order(1002, CloudLogger())

# 运行时检查: isinstance 也能正常工作 (因为加了 @runtime_checkable)
print(isinstance(FileLogger(), SupportsLog))  # 输出: True
```

---

## 17.4 现代化工程神器: Pydantic 运行期强类型校验

### 从伪类型到真校验的动机

`mypy` 是一把强大的"运行前"武器, 但它对运行时动态涌入的外部数据无能为力: 前端 POST 过来的 JSON、数据库读取的字段值, 这些数据的类型正确性在代码运行之前根本无法静态判断。

此时, 我们需要 **Pydantic** —— 一个在运行时实施真正强类型校验的数据验证库。它是现代 Python 后端（FastAPI、Django REST）的核心基础设施。

```bash
pip install pydantic
```

### Pydantic 核心: 数据解析与硬性拦截

```python
from pydantic import BaseModel, ValidationError

# 定义一个 Pydantic 模型: 声明每个字段的类型
# Pydantic 会在实例化时对所有字段进行运行时强类型校验
class OrderItem(BaseModel):
    product_id: int       # 运行时必须能被解析为 int
    name: str             # 运行时必须能被解析为 str
    quantity: int         # 运行时必须能被解析为 int
    unit_price: float     # 运行时必须能被解析为 float


# ── 绝活 1: 智能数据解析与自动类型转换 (Coercion) ────────────────────
# 外部数据来源（如 JSON 反序列化）中的字段类型往往与预期不完全一致
# Pydantic 会尝试将其智能转换为目标类型

item_from_json = OrderItem(
    product_id="42",      # 传入字符串 "42", Pydantic 自动转换为整数 42
    name="Python Book",
    quantity=3.0,         # 传入浮点数 3.0, Pydantic 自动转换为整数 3
    unit_price="29.9",    # 传入字符串 "29.9", Pydantic 自动转换为浮点数 29.9
)

# 所有字段均已在内存中完成物理类型转换
print(item_from_json.product_id)  # 输出: 42 (int)
print(item_from_json.quantity)    # 输出: 3 (int)
print(item_from_json.unit_price)  # 输出: 29.9 (float)
print(type(item_from_json.product_id))  # 输出: <class 'int'>


# ── 绝活 2: 硬性拦截不可转换的脏数据 ─────────────────────────────────
# 当传入完全无法转换的数据时, Pydantic 瞬间抛出 ValidationError
# 错误报告包含精确的字段路径和失败原因, 在系统边界处彻底御敌于国门之外

try:
    bad_item = OrderItem(
        product_id="abc",     # "abc" 无法转换为 int, 直接触发校验错误
        name="Broken Item",
        quantity=1,
        unit_price=10.0,
    )
except ValidationError as e:
    # ValidationError 包含结构化的 JSON 格式错误报告
    # 精确指出: 哪个字段、什么类型、为什么失败
    print(e)
    # 输出示例:
    # 1 validation error for OrderItem
    # product_id
    #   Input should be a valid integer, unable to parse string as an integer
    #   [type=int_parsing, input_value='abc', input_url=...]
```

---

## 17.5 避坑指南

### 避坑 1: 自引用的"先有鸡还是先有蛋"陷阱

在编写类方法时, 如果你想让方法返回当前类的实例（例如实现链式调用或工厂方法）, 在 Python 3.10 之前直接使用类名会引发 `NameError`, 因为在类定义完成之前, 类名尚未进入作用域。

```python
# ── 错误示范: 在 Python 3.9 及以下会直接崩溃 ────────────────────────
#
# class QueryBuilder:
#     def where(self, condition: str) -> QueryBuilder:  # NameError!
#         # 类定义尚未完成, QueryBuilder 这个名字还不存在
#         ...


# ── 解决方案 A: Python 3.10+ 原生支持, 无需任何额外操作 ───────────────
class QueryBuilder_v310:
    def where(self, condition: str) -> "QueryBuilder_v310":  # 字符串形式仍可用
        return self

    def build(self) -> str:
        return "SELECT * ..."


# ── 解决方案 B: from __future__ import annotations (推荐, 兼容 3.7+) ──
# PEP 563: 将整个文件的所有类型注解推迟到运行时才求值 (懒求值)
# 这样类名在注解被"真正读取"时已经存在于作用域中
from __future__ import annotations

class QueryBuilder:
    def where(self, condition: str) -> QueryBuilder:  # 此时不再报错
        # __future__ 让注解变成字符串存储, 不在类定义时立即求值
        return self

    def limit(self, n: int) -> QueryBuilder:  # 链式调用返回自身
        return self

    def build(self) -> str:
        return "SELECT * ..."

# 链式调用正常工作
query = QueryBuilder().where("age > 18").limit(10).build()
print(query)  # 输出: SELECT * ...


# ── 解决方案 C: 字符串包裹 (兼容 Python 3.7+ 无需 __future__) ─────────
class Node:
    def __init__(self, value: int) -> None:
        self.value: int = value
        self.next: "Node | None" = None  # 用字符串包裹类名, 延迟求值
```

### 避坑 2: 可变对象默认参数的投毒陷阱

这是 Python 初学者最经典的陷阱之一, 与类型注解结合时同样危险:

```python
# ── 错误示范: 可变对象 [] 作为默认参数 ──────────────────────────────
# 这个 [] 在函数定义时只被创建一次, 之后所有调用共享同一个列表对象
# 结果是: 每次调用都会污染上一次调用遗留的数据

def add_tag_wrong(tag: str, tag_list: list[str] = []) -> list[str]:
    tag_list.append(tag)
    return tag_list

print(add_tag_wrong("python"))   # 输出: ['python']
print(add_tag_wrong("mypy"))     # 输出: ['python', 'mypy'] ← 被上次调用污染!
print(add_tag_wrong("pydantic")) # 输出: ['python', 'mypy', 'pydantic'] ← 灾难!


# ── 正确写法: 使用 None 作为哨兵值, 函数体内安全初始化 ────────────────
# list[str] | None = None 是标准的工程范式
# None 是不可变对象, 作为默认参数永远安全

def add_tag(tag: str, tag_list: list[str] | None = None) -> list[str]:
    if tag_list is None:
        # 每次调用都会在函数体内创建全新的列表对象, 互不干扰
        tag_list = []
    tag_list.append(tag)
    return tag_list

print(add_tag("python"))   # 输出: ['python']
print(add_tag("mypy"))     # 输出: ['mypy'] ← 干净, 独立, 正确
print(add_tag("pydantic")) # 输出: ['pydantic']
```

---

## 17.6 战略生命线: 类型注解在企业级开发中的终极价值

理解了技术细节, 我们必须上升到工程战略层面, 回答一个核心问题: **在一个 10 人以上的协作团队中, 类型注解到底值不值得投入?**

答案是: **绝对值得, 它是现代 Python 大型项目走向工程可维护性的绝对基石。**

**价值一: IDE 能力的质变**

没有类型注解时, IDE 只能通过猜测来提供补全（"玄学补全"）。有了类型注解, IDE 掌握了每个变量的精确类型, 代码跳转、重构、自动补全的精准度从"50% 猜测"直接提升到 **100% 物理确定**。重命名一个方法, IDE 能精确找到所有引用点; 调用一个函数, IDE 能精确列出所有有效的返回值属性。

**价值二: 函数即契约, 代码即文档**

类型注解让每一个函数的"物理边界"在签名处一目了然:

```python
# 没有类型注解的版本: 接盘者必须通读 200 行源码才能理解这个函数
def process(data, config, mode):
    ...

# 有类型注解的版本: 接盘者 0 秒理解接口契约, 无需运行, 无需 Debug
def process(
    data: list[dict[str, str | int]],
    config: dict[str, float],
    mode: "strict" | "loose",  # Python 3.12+ 支持字面量类型联合
) -> tuple[list[dict], int]:   # 返回: (处理结果列表, 错误计数)
    ...
```

后者让代码阅读者、接盘维护者在不运行、不 Debug 的前提下, 瞬间看清模块的物理边界与契约。**类型注解不是负担, 而是团队协作效率的乘数放大器。**

---

## 课后练习题

### 题目 1: 手动提取注解与真伪验证

编写一个故意写错类型的函数, 然后通过 `__annotations__` 验证"解释器确实不在乎", 再手动篡改注解字典。

```python
# ── 题目 1 完整参考答案 ──────────────────────────────────────────────

# 故意写错类型的恶作剧函数:
# 签名声明: 接收 int, 返回 str
# 实际行为: 传入列表, 返回列表 (与声明完全不符)
def fake_typed(x: int, y: int) -> str:
    # 运行时: Python 解释器完全无视上面的类型声明
    # 你传什么进来, 它就操作什么
    return x + y  # 实际上执行列表拼接或整数相加, 取决于传入类型


# ── 步骤 1: 证明解释器无视类型注解 ──────────────────────────────────
# 传入两个列表 (与声明的 int 完全不符), 运行正常, 无任何报错
result = fake_typed([1, 2, 3], [4, 5, 6])
print("运行时结果:", result)       # 输出: [1, 2, 3, 4, 5, 6]
print("结果类型:", type(result))  # 输出: <class 'list'>
# 结论: 解释器不仅没报错, 还成功返回了列表而非声明的 str


# ── 步骤 2: 提取原始注解字典 ─────────────────────────────────────────
# __annotations__ 是一个存储在函数对象上的普通 Python 字典
annotations: dict = fake_typed.__annotations__
print("\n原始注解字典:", annotations)
# 输出: {'x': <class 'int'>, 'y': <class 'int'>, 'return': <class 'str'>}


# ── 步骤 3: 篡改注解字典 ─────────────────────────────────────────────
# 对一个普通字典做写操作, Python 不会阻止任何篡改行为
fake_typed.__annotations__["x"] = list       # 把 x 的类型从 int 改为 list
fake_typed.__annotations__["return"] = float  # 把返回类型从 str 改为 float
fake_typed.__annotations__["injected"] = bytes  # 注入一个根本不存在的虚假参数

print("篡改后的注解字典:", fake_typed.__annotations__)
# 输出: {'x': <class 'list'>, 'y': <class 'int'>, 'return': <class 'float'>, 'injected': <class 'bytes'>}


# ── 步骤 4: 篡改后函数依然正常运行 ──────────────────────────────────
result2 = fake_typed([10], [20])
print("篡改注解后调用结果:", result2)  # 输出: [10, 20], 函数行为丝毫不受影响
# 结论: __annotations__ 只是元数据字典, 对运行时逻辑没有任何物理约束力
```

---

### 题目 2: 高危 None 隔离与 mypy 防御拦截

设计一个电商用户信息查询场景, 演示 `mypy` 如何精确拦截 `None` 安全隐患。

```python
# ── 题目 2 完整参考答案 ──────────────────────────────────────────────

# 模拟用户数据库
_USER_DB: dict[int, dict[str, str | int]] = {
    1: {"name": "Alice", "email": "alice@example.com", "age": 28},
    2: {"name": "Bob",   "email": "bob@example.com",   "age": 35},
}


# 用 | None 正确注解返回类型: 用户可能存在, 也可能不存在
# 这一注解迫使所有调用方在使用返回值前必须处理 None 的情况
def get_user_by_id(user_id: int) -> dict[str, str | int] | None:
    # 数据库中无此 ID 时, dict.get() 返回 None
    return _USER_DB.get(user_id)


# ── 危险代码 (mypy 会拒绝此段代码通过检查) ───────────────────────────
# def show_user_email_dangerous(user_id: int) -> None:
#     user = get_user_by_id(user_id)
#     print(user["email"])  # mypy 报错:
#                           # error: Value of type "dict[str, str | int] | None"
#                           # is not indexable  [index]
#                           # 因为 user 可能是 None, None 不支持下标访问
#
# mypy 精确报告:
#   test.py:XX: error: Item "None" of "dict[str, str | int] | None"
#   has no attribute "__getitem__"  [union-attr]


# ── 正确的防御写法: 类型守卫 (Type Guard) ─────────────────────────────
def show_user_email(user_id: int) -> None:
    # user 的类型此时为 dict[str, str | int] | None
    user: dict[str, str | int] | None = get_user_by_id(user_id)

    # 类型守卫: 在访问字典之前必须先排除 None 的可能性
    # mypy 在此处将 user 的类型"收窄"(Narrowing) 为 dict[str, str | int]
    if user is None:
        print(f"错误: 用户 ID {user_id} 不存在于数据库中。")
        return  # 提前返回, 避免进入后续逻辑

    # 此时 mypy 确认 user 一定是 dict, 下标访问 100% 安全
    email: str | int = user["email"]
    print(f"用户邮箱: {email}")


# ── 验证两种调用场景 ──────────────────────────────────────────────────
show_user_email(1)    # 输出: 用户邮箱: alice@example.com
show_user_email(999)  # 输出: 错误: 用户 ID 999 不存在于数据库中。

# 运行时不再有任何 AttributeError 或 TypeError 的可能
# mypy 在代码提交前就已通过"类型守卫"机制将这条防线筑牢
```

---

## 本章知识图谱

```
Python 类型注解体系
│
├── 本质认知
│   ├── 运行时: 纯元数据, 存入 __annotations__ 字典
│   ├── CPython 完全无视, 不校验, 不拦截
│   └── 价值在运行前: IDE 补全 + mypy 静态检查
│
├── 基础语法
│   ├── 变量注解: name: str = "alice"
│   ├── 函数注解: def f(x: int, y: int = 0) -> str
│   └── 容器注解: list[int] / dict[str, float] (3.9+)
│
├── 复杂类型
│   ├── Union / |: int | str (3.10+) 或 Union[int, str]
│   ├── Optional / | None: 强制类型守卫
│   ├── TypeAlias: UserID = int
│   ├── Any: 关闭检查的逃生舱 (慎用)
│   └── Protocol: 结构化鸭子类型, 无需继承
│
├── 运行时强校验
│   └── Pydantic BaseModel: 数据转换 + ValidationError
│
└── 工程陷阱
    ├── 自引用: from __future__ import annotations
    └── 可变默认参数: 使用 None 替代 []
```
