# 第四章: 函数 (Functions)

---

## 4.1 函数的定义与抽象

### 4.1.1 `def` 关键字与定义语法

在 Python 中, 使用 `def` 关键字来声明一个函数。基本语法结构如下:

```python
def function_name(parameters):
    """文档字符串 (Docstring)"""
    # 函数体
    return value
```

一个完整的示例:

```python
def greet(name):
    """向指定用户打招呼。"""
    return f"Hello, {name}!"

print(greet("Alice"))  # 输出: Hello, Alice!
```

### 4.1.2 底层逻辑: 函数是"一等公民" (First-class Object)

Python 中的函数是**一等公民 (First-class Object)**。这意味着函数与整数、字符串、列表一样, 本质上都是对象。这一特性带来了以下三种强大的能力:

| 能力 | 说明 | 示例 |
|---|---|---|
| **赋值给变量** | 函数本身可以被赋值给一个变量 | `f = greet` |
| **作为参数传递** | 函数可以作为另一个函数的参数 | `map(greet, names)` |
| **作为返回值** | 函数可以返回另一个函数 | 闭包 (Closure) 的基础 |

```python
def greet(name):
    return f"Hello, {name}!"

# 1. 将函数赋值给变量
say_hello = greet
print(say_hello("Bob"))  # 输出: Hello, Bob!

# 2. 将函数作为参数传递给另一个函数
names = ["Alice", "Bob", "Charlie"]
results = list(map(greet, names))
print(results)  # 输出: ['Hello, Alice!', 'Hello, Bob!', 'Hello, Charlie!']

# 3. 函数作为返回值 (构造闭包)
def make_multiplier(n):
    def multiplier(x):
        return x * n
    return multiplier  # 返回的是函数对象本身, 而非调用结果

double = make_multiplier(2)
print(double(5))  # 输出: 10
```

### 4.1.3 文档字符串 (Docstrings)

文档字符串 (Docstring) 是紧跟在函数定义后的第一条语句, 使用三引号 `"""..."""` 括起来。它是 Python 工程化协作的基石, 被存储在函数对象的 `__doc__` 属性中。

```python
def calculate_area(radius):
    """
    计算圆的面积。

    Args:
        radius (float): 圆的半径, 必须为正数。

    Returns:
        float: 圆的面积。

    Raises:
        ValueError: 如果 radius 为负数, 则抛出此异常。
    """
    import math
    if radius < 0:
        raise ValueError("半径不能为负数")
    return math.pi * radius ** 2
```

通过内置的 `help()` 函数, Python 解释器会读取 `__doc__` 属性并格式化输出:

```python
help(calculate_area)
# 输出:
# Help on function calculate_area in module __main__:
#
# calculate_area(radius)
#     计算圆的面积。
#     ...

# 也可以直接访问 __doc__ 属性
print(calculate_area.__doc__)
```

---

## 4.2 函数参数详解 (核心难点)

### 4.2.1 默认值参数 (Default Arguments)

可以为函数的参数提供一个预设值。当调用者未传入该参数时, 自动使用默认值:

```python
def power(base, exponent=2):
    """计算 base 的 exponent 次方, 默认求平方。"""
    return base ** exponent

print(power(3))     # 输出: 9  (使用默认 exponent=2)
print(power(3, 3))  # 输出: 27 (覆盖默认值)
```

> **Note:** 带有默认值的参数必须排列在无默认值参数的**后面**, 否则 Python 解释器将抛出 `SyntaxError`。

---

### ⚠️ 必坑指南: 禁止使用可变对象作为默认值

这是 Python 初学者最经典的陷阱之一。**严禁**使用列表 `[]`、字典 `{}` 等可变对象作为参数默认值。

**底层原理:** 函数的默认值对象在 `def` 语句执行时**只被创建一次**, 并以静态方式绑定到函数对象的 `__defaults__` 属性上。此后每次调用该函数, 所有调用共享的是同一个可变对象, 而非每次新建一个。

```python
# ❌ 错误示范: 使用可变列表作为默认值
def append_item_bad(item, container=[]):
    container.append(item)
    return container

print(append_item_bad(1))  # 期望: [1], 实际输出: [1]
print(append_item_bad(2))  # 期望: [2], 实际输出: [1, 2]  ← 污染了!
print(append_item_bad(3))  # 期望: [3], 实际输出: [1, 2, 3] ← 持续累积!

# 验证: 默认值被静态存储在 __defaults__ 属性中
print(append_item_bad.__defaults__)  # 输出: ([1, 2, 3],)
```

```python
# ✅ 正确做法: 使用 None 作为哨兵值, 在函数体内动态创建
def append_item_good(item, container=None):
    if container is None:
        container = []  # 每次调用都创建全新的列表
    container.append(item)
    return container

print(append_item_good(1))  # 输出: [1]
print(append_item_good(2))  # 输出: [2]  ← 正确隔离!
print(append_item_good(3))  # 输出: [3]  ← 每次独立!
```

---

### 4.2.2 关键字参数 (Keyword Arguments)

调用函数时, 可以通过 `参数名=值` 的形式明确指定参数, 无需遵守位置顺序, 大幅提升代码可读性:

```python
def create_user(name, age, role="guest"):
    return f"用户: {name}, 年龄: {age}, 角色: {role}"

# 通过关键字参数, 顺序可以调换
print(create_user(age=25, name="Alice", role="admin"))
# 输出: 用户: Alice, 年龄: 25, 角色: admin
```

---

### 4.2.3 特殊参数: 分隔符语法 (`/` 与 `*`)

Python 提供了两个特殊的分隔符来精确控制参数的传递方式。

#### 参数分类总览

```
def func(pos_only, /, normal, *, kwd_only):
         |           |         |
         |           |         └─ * 右侧: 仅限关键字参数
         |           └─ / 和 * 之间: 位置或关键字参数 (默认模式)
         └─ / 左侧: 仅位置参数
```

#### (1) 仅位置参数 (Positional-only): `/` 符号

`/` 左侧的参数**只能通过位置传递**, 不允许使用关键字形式。这常见于内置函数, 用于隐藏内部实现细节或避免参数名冲突:

```python
def add(x, y, /):
    """x 和 y 是仅位置参数。"""
    return x + y

print(add(1, 2))      # ✅ 正确: 通过位置传递
# print(add(x=1, y=2))  # ❌ 错误: TypeError, 不允许使用关键字
```

#### (2) 仅限关键字参数 (Keyword-only): `*` 符号

`*` 右侧的参数**只能通过关键字传递**, 不允许通过位置传递。这在函数有多个可选参数时, 能强制调用者写出清晰的参数名:

```python
def send_email(recipient, *, subject, body):
    """recipient 是位置参数, subject 和 body 是仅限关键字参数。"""
    print(f"收件人: {recipient}, 主题: {subject}")

send_email("alice@example.com", subject="会议通知", body="明天上午十点。")  # ✅ 正确
# send_email("alice@example.com", "会议通知", "明天上午十点。")             # ❌ 错误: TypeError
```

#### (3) 综合示例: 混合使用 `/` 和 `*`

```python
def complex_func(pos_only, /, standard, *, kwd_only):
    """
    pos_only  : 仅位置参数 (/ 左侧)
    standard  : 位置或关键字参数 (/ 和 * 之间, 默认模式)
    kwd_only  : 仅限关键字参数 (* 右侧)
    """
    print(f"pos_only={pos_only}, standard={standard}, kwd_only={kwd_only}")

# ✅ 合法调用
complex_func(1, 2, kwd_only=3)
complex_func(1, standard=2, kwd_only=3)

# ❌ 非法: pos_only 不能用关键字传递
# complex_func(pos_only=1, standard=2, kwd_only=3)

# ❌ 非法: kwd_only 不能用位置传递
# complex_func(1, 2, 3)
```

---

## 4.3 解构魔法与语法糖 (Unpacking Sugar)

### 4.3.1 收集参数: `*args` 与 `**kwargs`

当不确定调用者会传入多少个参数时, 可以使用收集参数来"兜底":

**`*args`**: 将所有多余的**位置参数**收集为一个**元组 (tuple)**:

```python
def sum_all(*args):
    """接收任意数量的位置参数并求和。"""
    print(f"接收到的参数类型: {type(args)}, 内容: {args}")
    return sum(args)

print(sum_all(1, 2, 3))        # 输出: 接收到的参数类型: <class 'tuple'>, 内容: (1, 2, 3)
print(sum_all(10, 20, 30, 40)) # 输出: 接收到的参数类型: <class 'tuple'>, 内容: (10, 20, 30, 40)
```

**`**kwargs`**: 将所有多余的**关键字参数**收集为一个**字典 (dict)**:

```python
def print_info(**kwargs):
    """接收任意数量的关键字参数并打印。"""
    print(f"接收到的参数类型: {type(kwargs)}, 内容: {kwargs}")
    for key, value in kwargs.items():
        print(f"  {key}: {value}")

print_info(name="Alice", age=25, city="Beijing")
# 输出:
# 接收到的参数类型: <class 'dict'>, 内容: {'name': 'Alice', 'age': 25, 'city': 'Beijing'}
#   name: Alice
#   age: 25
#   city: Beijing
```

**混合使用 (参数顺序规范):**

```python
# 正确的参数顺序: 普通参数 → *args → 仅限关键字参数 → **kwargs
def full_example(first, *args, option=False, **kwargs):
    print(f"first={first}")
    print(f"args={args}")
    print(f"option={option}")
    print(f"kwargs={kwargs}")

full_example(1, 2, 3, option=True, extra="hello")
# 输出:
# first=1
# args=(2, 3)
# option=True
# kwargs={'extra': 'hello'}
```

---

### 4.3.2 实参解包语法糖 (Argument Unpacking)

收集 (`*args`/`**kwargs`) 是在**函数定义侧**将散列参数"打包"成容器。

解包 (Unpacking) 则是反向操作: 在**函数调用侧**将容器"炸开", 把其中的元素逐一填入函数的形参槽位。

#### `*` 解包列表/元组

```python
def add_three(a, b, c):
    return a + b + c

numbers = [1, 2, 3]

# ❌ 直接传入列表会报错: TypeError (只传了 1 个参数)
# add_three(numbers)

# ✅ 使用 * 将列表解包, 等价于 add_three(1, 2, 3)
print(add_three(*numbers))  # 输出: 6

# 同样适用于元组
coords = (10, 20, 30)
print(add_three(*coords))   # 输出: 60
```

#### `**` 解包字典

```python
def describe_person(name, age, city):
    print(f"{name} 今年 {age} 岁, 来自 {city}。")

person_info = {"name": "Bob", "age": 30, "city": "Shanghai"}

# ✅ 使用 ** 将字典解包, 等价于 describe_person(name="Bob", age=30, city="Shanghai")
describe_person(**person_info)
# 输出: Bob 今年 30 岁, 来自 Shanghai。
```

#### 综合对比: 打包 vs 解包

```python
# --- 定义侧: 打包 (Packing) ---
def packed(*args, **kwargs):
    # args 此时是元组: (1, 2, 3)
    # kwargs 此时是字典: {'x': 10, 'y': 20}
    print(args, kwargs)

# --- 调用侧: 解包 (Unpacking) ---
my_list = [1, 2, 3]
my_dict = {"x": 10, "y": 20}

packed(*my_list, **my_dict)
# 输出: (1, 2, 3) {'x': 10, 'y': 20}
```

---

## 4.4 Lambda 表达式与匿名逻辑

### 4.4.1 极简语法

`lambda` 表达式用于创建简短的**匿名函数**, 无需 `def` 语句和显式的 `return`。语法结构如下:

```
lambda 参数列表 : 返回值表达式
```

```python
# 等价的两种写法:

# 方式一: 使用 def 定义具名函数
def square(x):
    return x ** 2

# 方式二: 使用 lambda 定义匿名函数
square_lambda = lambda x: x ** 2

print(square(5))        # 输出: 25
print(square_lambda(5)) # 输出: 25
```

> **Note:** `lambda` 只能包含**单个表达式**, 不能包含语句 (如 `if...else` 语句块、`for` 循环等)。它是为了简洁而生的工具, 而非 `def` 的完整替代品。

---

### 4.4.2 应用语法糖: 在高阶函数中作为 `key` 参数

`lambda` 最常见的使用场景是作为 `sorted()`, `min()`, `max()`, `filter()`, `map()` 等高阶函数的 `key` 参数, 提供即时的排序/过滤逻辑, 无需为此单独定义一个具名函数:

```python
students = [
    {"name": "Charlie", "grade": 88},
    {"name": "Alice",   "grade": 95},
    {"name": "Bob",     "grade": 72},
]

# 按 grade 字段从低到高排序
sorted_by_grade = sorted(students, key=lambda s: s["grade"])
for student in sorted_by_grade:
    print(student)
# 输出:
# {'name': 'Bob',     'grade': 72}
# {'name': 'Charlie', 'grade': 88}
# {'name': 'Alice',   'grade': 95}

# 找出成绩最高的学生
top_student = max(students, key=lambda s: s["grade"])
print(top_student["name"])  # 输出: Alice

# 找出名字最短的学生
shortest_name = min(students, key=lambda s: len(s["name"]))
print(shortest_name["name"])  # 输出: Bob

# 多字段排序: 先按成绩降序, 再按名字升序
data = [("Alice", 90), ("Bob", 90), ("Charlie", 85)]
result = sorted(data, key=lambda x: (-x[1], x[0]))
print(result)
# 输出: [('Alice', 90), ('Bob', 90), ('Charlie', 85)]
```

---

## 4.5 函数注解与编码风格

### 4.5.1 函数注解 (Type Hints / Annotations)

Python 3.0+ 引入了函数注解语法, 允许为参数和返回值附加**类型提示 (Type Hints)**:

```python
def greet(name: str, times: int = 1) -> str:
    """
    生成问候语。

    Args:
        name (str): 被问候者的姓名。
        times (int): 重复次数, 默认为 1。

    Returns:
        str: 格式化后的问候字符串。
    """
    return (f"Hello, {name}! " * times).strip()

result: str = greet("Alice", times=3)
print(result)  # 输出: Hello, Alice! Hello, Alice! Hello, Alice!
```

注解信息被存储在函数对象的 `__annotations__` 属性中:

```python
print(greet.__annotations__)
# 输出: {'name': <class 'str'>, 'times': <class 'int'>, 'return': <class 'str'>}
```

> **Note:** Python 的类型注解在**运行时不做强制检查**, 它是写给人看的文档, 也是写给静态分析工具 (如 `mypy`, `pyright`) 和 IDE 看的机器可读规范。在大型工程协作中, 它能显著减少因类型误用导致的 Bug, 并为代码补全提供精确依据。

#### 复杂类型注解 (使用 `typing` 模块)

```python
from typing import List, Dict, Optional, Tuple, Union

def process_data(
    items: List[int],
    config: Dict[str, Union[int, str]],
    label: Optional[str] = None
) -> Tuple[int, List[int]]:
    """处理数据并返回统计信息。"""
    total = sum(items)
    return total, sorted(items)
```

---

### 4.5.2 编码风格: PEP 8 规范

PEP 8 是 Python 官方的代码风格指南。遵守它是工程协作的基本素养。

#### 函数命名: 蛇形命名法 (snake_case)

```python
# ✅ 正确: 小写字母 + 下划线分隔
def calculate_total_price(unit_price, quantity):
    pass

# ❌ 错误: 驼峰命名 (Java 风格)
def calculateTotalPrice(unitPrice, quantity):
    pass

# ❌ 错误: 全大写
def CALCULATE_TOTAL_PRICE(UNIT_PRICE, QUANTITY):
    pass
```

#### 参数间的空格处理

```python
# ✅ 正确: 逗号后加一个空格, 等号两侧不加空格 (默认值/关键字参数)
def connect(host, port=8080, timeout=30):
    pass

connect(host="localhost", port=3306)

# ❌ 错误: 逗号后无空格, 等号两侧加了空格
def connect(host,port = 8080,timeout = 30):
    pass
```

#### 代码块的逻辑留白

```python
# ✅ 正确: 顶层函数之间空两行, 方法之间空一行, 逻辑组之间空一行
import math


def calculate_circle_area(radius: float) -> float:
    """计算圆面积。"""
    if radius < 0:
        raise ValueError("半径不能为负数")

    area = math.pi * radius ** 2
    return area


def calculate_rectangle_area(width: float, height: float) -> float:
    """计算矩形面积。"""
    return width * height
```

---

## 4.6 作用域与 LEGB 规则

### 4.6.1 LEGB 查找链

当 Python 在代码中遇到一个变量名时, 它按照 **LEGB** 顺序依次向外查找, 在第一个找到该名字的作用域处停止:

```
L (Local)    → 当前函数内部定义的局部变量
E (Enclosed) → 外层嵌套函数的作用域 (闭包)
G (Global)   → 当前模块的全局作用域
B (Built-in) → Python 内置命名空间 (如 print, len, range)
```

```python
# 演示 LEGB 查找链
x = "Global"          # G: 全局作用域

def outer():
    x = "Enclosed"    # E: 外层函数作用域

    def inner():
        x = "Local"   # L: 局部作用域
        print(x)      # 查找到 L, 输出: Local

    def inner_no_local():
        print(x)      # L 中无 x, 向上找到 E, 输出: Enclosed

    inner()
    inner_no_local()

outer()

def check_global():
    print(x)          # L 和 E 均无 x, 找到 G, 输出: Global

check_global()

# Built-in 示例: 若局部没有定义 len, 则使用内置的 len
print(len([1, 2, 3]))  # 找到 B 中的内置函数 len, 输出: 3
```

---

### 4.6.2 `global` 与 `nonlocal` 声明

#### `global`: 在函数内部修改全局变量

```python
count = 0  # 全局变量

def increment():
    global count       # 声明: 下面的 count 指的是全局作用域中的那个 count
    count += 1         # 修改全局变量

increment()
increment()
print(count)  # 输出: 2

# 对比: 不使用 global 则只是创建局部变量, 不影响全局
def increment_local():
    count = 0          # 这里创建了一个全新的局部变量, 与全局的 count 无关
    count += 1

increment_local()
print(count)  # 仍然输出: 2, 全局 count 未受影响
```

#### `nonlocal`: 在嵌套函数中修改外层函数的变量

```python
def make_counter():
    count = 0                  # Enclosed 作用域中的变量

    def increment():
        nonlocal count         # 声明: 下面的 count 指的是外层函数的 count
        count += 1
        return count

    return increment

counter = make_counter()
print(counter())  # 输出: 1
print(counter())  # 输出: 2
print(counter())  # 输出: 3
```

#### `global` vs `nonlocal` 适用边界对比

| 关键字 | 目标作用域 | 典型用途 |
|---|---|---|
| `global` | 模块的全局作用域 (G) | 在函数中修改模块级状态 |
| `nonlocal` | 最近一层外层函数的作用域 (E) | 在内层函数中修改闭包变量 |

> **Note:** 过度依赖 `global` 会使代码的状态管理变得混乱、难以测试。在现代 Python 工程中, 应优先通过函数参数传递数据, 或使用类 (class) 来封装可变状态。`nonlocal` 在构建闭包和装饰器时有其合理的用武之地。

---

## 4.7 具体使用与应用场景

本节通过六个贴近实际的小案例, 将前面所有知识点落地。每段代码力求简短、注释详尽, 方便初学者对照阅读。

---

### 4.7.1 场景一: 购物车结算 (默认值参数 + 关键字参数)

**场景描述:** 电商网站结算时, 折扣率通常有一个默认值, 但也允许会员单独指定。

```python
# ---------- 函数定义 ----------
def checkout(price, quantity, discount=0.0):
    """
    计算购物车结算金额。

    参数:
        price    (float): 单价 (元)
        quantity (int)  : 购买数量
        discount (float): 折扣率, 取值 0.0~1.0, 默认不打折 (0.0)

    返回值:
        float: 实付金额
    """
    total = price * quantity          # 先算原价总额
    save  = total * discount          # 折扣金额 = 总额 × 折扣率
    final = total - save              # 实付 = 原价 - 折扣
    return final


# ---------- 调用示例 ----------

# 普通用户: 不打折, discount 使用默认值 0.0
bill1 = checkout(29.9, 3)
print(f"普通用户应付: {bill1:.2f} 元")   # 输出: 普通用户应付: 89.70 元

# 会员用户: 打九折, 用关键字参数明确指定 discount
bill2 = checkout(29.9, 3, discount=0.1)
print(f"会员用户应付: {bill2:.2f} 元")   # 输出: 会员用户应付: 80.73 元

# 大促活动: 打七折
bill3 = checkout(price=99.0, quantity=2, discount=0.3)
print(f"活动价应付:   {bill3:.2f} 元")   # 输出: 活动价应付:   138.60 元
```

---

### 4.7.2 场景二: 日志打印工具 (`*args` + `**kwargs`)

**场景描述:** 写一个通用日志函数, 既能接收任意数量的消息, 也能附带任意附加信息 (如模块名、用户 ID 等)。

```python
# ---------- 函数定义 ----------
def log(*messages, level="INFO", **extra):
    """
    通用日志打印函数。

    参数:
        *messages  : 任意数量的日志消息 (被收集为元组)
        level      : 日志级别, 仅限关键字传递, 默认 "INFO"
        **extra    : 任意附加上下文信息 (被收集为字典)
    """
    # 把所有消息用空格拼接成一行
    msg_text = " ".join(str(m) for m in messages)

    # 把附加信息格式化成 key=value 形式
    extra_text = ", ".join(f"{k}={v}" for k, v in extra.items())

    # 打印最终日志行
    if extra_text:
        print(f"[{level}] {msg_text} | {extra_text}")
    else:
        print(f"[{level}] {msg_text}")


# ---------- 调用示例 ----------

# 只传一条消息
log("服务器启动成功")
# 输出: [INFO] 服务器启动成功

# 传多条消息拼接
log("用户登录", "alice", "成功")
# 输出: [INFO] 用户登录 alice 成功

# 指定日志级别 (仅限关键字参数)
log("数据库连接失败", level="ERROR")
# 输出: [ERROR] 数据库连接失败

# 附带额外上下文信息
log("订单创建", level="DEBUG", user_id=42, order_id=1008)
# 输出: [DEBUG] 订单创建 | user_id=42, order_id=1008
```

---

### 4.7.3 场景三: 批量发邮件 (`**` 解包字典)

**场景描述:** 已经把邮件配置存在字典里, 想直接"炸开"传给发送函数, 避免逐个写参数。

```python
# ---------- 函数定义 ----------
def send_email(to, subject, body, cc=None):
    """
    模拟发送邮件。

    参数:
        to      (str): 收件人地址
        subject (str): 邮件主题
        body    (str): 邮件正文
        cc      (str): 抄送地址, 可选
    """
    print(f"收件人: {to}")
    print(f"主  题: {subject}")
    print(f"正  文: {body}")
    if cc:
        print(f"抄  送: {cc}")
    print("--- 发送完毕 ---")


# ---------- 调用示例 ----------

# 邮件配置存在字典中 (例如从配置文件读取)
email_config = {
    "to":      "alice@example.com",
    "subject": "本周工作汇报",
    "body":    "请查收附件。",
    "cc":      "boss@example.com",
}

# 使用 ** 解包字典, 等价于逐个写出所有关键字参数
send_email(**email_config)
# 输出:
# 收件人: alice@example.com
# 主  题: 本周工作汇报
# 正  文: 请查收附件。
# 抄  送: boss@example.com
# --- 发送完毕 ---
```

---

### 4.7.4 场景四: 成绩排行榜 (lambda + `sorted`)

**场景描述:** 有一份学生成绩列表, 需要按多种规则排序展示, 使用 `lambda` 临时指定排序逻辑, 无需额外定义函数。

```python
# ---------- 数据准备 ----------
students = [
    {"name": "Alice",   "score": 88, "age": 20},
    {"name": "Bob",     "score": 95, "age": 22},
    {"name": "Charlie", "score": 88, "age": 19},
    {"name": "Diana",   "score": 72, "age": 21},
]

# ---------- 按分数从高到低排序 ----------
# lambda s: s["score"] 表示: 取每个学生的 score 字段作为排序依据
# reverse=True 表示降序
by_score = sorted(students, key=lambda s: s["score"], reverse=True)

print("=== 按分数排名 ===")
for rank, s in enumerate(by_score, start=1):   # enumerate 从 1 开始计数
    print(f"第 {rank} 名: {s['name']} ({s['score']} 分)")
# 输出:
# 第 1 名: Bob (95 分)
# 第 2 名: Alice (88 分)
# 第 3 名: Charlie (88 分)
# 第 4 名: Diana (72 分)


# ---------- 分数相同时, 按年龄从小到大排 (多字段排序) ----------
# lambda 返回一个元组: 先按 score 降序 (取负值), 再按 age 升序
by_score_then_age = sorted(students, key=lambda s: (-s["score"], s["age"]))

print("\n=== 按分数排名 (同分按年龄升序) ===")
for rank, s in enumerate(by_score_then_age, start=1):
    print(f"第 {rank} 名: {s['name']} ({s['score']} 分, {s['age']} 岁)")
# 输出:
# 第 1 名: Bob (95 分, 22 岁)
# 第 2 名: Charlie (88 分, 19 岁)   ← 同为 88 分, 年龄更小排前面
# 第 3 名: Alice (88 分, 20 岁)
# 第 4 名: Diana (72 分, 21 岁)
```

---

### 4.7.5 场景五: 计数器工厂 (闭包 + `nonlocal`)

**场景描述:** 需要在多个地方各自维护独立的计数器 (例如统计不同商品的点击次数), 用闭包封装状态, 互不干扰。

```python
# ---------- 工厂函数定义 ----------
def make_counter(name, start=0):
    """
    创建一个带名字的独立计数器。

    参数:
        name  (str): 计数器的名称
        start (int): 初始值, 默认从 0 开始

    返回值:
        function: 一个每次调用就 +1 并打印当前值的函数
    """
    count = start           # count 存活在"闭包"里, 每个计数器独享一份

    def increment():
        nonlocal count      # 声明: 修改的是外层函数里的 count, 不是新建局部变量
        count += 1
        print(f"[{name}] 当前计数: {count}")

    return increment        # 返回内层函数对象 (不是调用结果)


# ---------- 使用示例 ----------

# 创建两个完全独立的计数器
apple_clicks  = make_counter("苹果")
banana_clicks = make_counter("香蕉", start=10)  # 香蕉从 10 开始计

apple_clicks()   # 输出: [苹果] 当前计数: 1
apple_clicks()   # 输出: [苹果] 当前计数: 2
banana_clicks()  # 输出: [香蕉] 当前计数: 11
apple_clicks()   # 输出: [苹果] 当前计数: 3  ← 苹果和香蕉互不影响
banana_clicks()  # 输出: [香蕉] 当前计数: 12
```

---

### 4.7.6 场景六: 数据清洗管道 (函数作为参数 + `*` 列表解包)

**场景描述:** 对一批原始数据依次执行多个清洗步骤 (去空格、转小写、去掉特殊字符等), 将每个步骤封装成独立函数, 再用一个管道函数串联起来。体现函数作为一等公民的实际价值。

```python
# ---------- 各清洗步骤函数 ----------

def strip_spaces(text):
    """去掉字符串首尾的空白字符。"""
    return text.strip()


def to_lowercase(text):
    """将字符串转换为全小写。"""
    return text.lower()


def remove_special_chars(text):
    """只保留字母、数字和下划线, 其余字符全部删除。"""
    # 遍历每个字符, 只保留字母/数字/下划线
    return "".join(ch for ch in text if ch.isalnum() or ch == "_")


# ---------- 管道函数 ----------

def pipeline(data, *steps):
    """
    对 data 依次执行 steps 中的每个处理函数。

    参数:
        data   : 原始数据 (字符串)
        *steps : 任意数量的处理函数, 按顺序依次执行

    返回值:
        经过所有步骤处理后的最终结果
    """
    result = data
    for step in steps:          # steps 是一个函数元组, 逐个调用
        result = step(result)   # 上一步的输出作为下一步的输入
    return result


# ---------- 调用示例 ----------

raw_inputs = [
    "  Hello World!  ",
    "  USER_Name@123  ",
    "  Café & Résumé  ",
]

# 把三个清洗函数放进列表
cleaning_steps = [strip_spaces, to_lowercase, remove_special_chars]

print("=== 数据清洗结果 ===")
for raw in raw_inputs:
    # 使用 * 将列表解包, 等价于 pipeline(raw, strip_spaces, to_lowercase, remove_special_chars)
    clean = pipeline(raw, *cleaning_steps)
    print(f"原始: {repr(raw):30s} → 清洗后: {repr(clean)}")

# 输出:
# 原始: '  Hello World!  '           → 清洗后: 'hello world'
# 原始: '  USER_Name@123  '          → 清洗后: 'user_name123'
# 原始: '  Café & Résumé  '          → 清洗后: 'caf rsm'
```

---

### 本节知识点与场景对照表

| 场景 | 核心知识点 | 一句话总结 |
|---|---|---|
| 购物车结算 | 默认值参数, 关键字参数 | 参数有合理预设, 调用时按需覆盖 |
| 日志打印工具 | `*args`, `**kwargs`, 仅限关键字参数 | 接收数量不定的消息和上下文 |
| 批量发邮件 | `**` 字典解包 | 把配置字典直接"炸开"填入参数 |
| 成绩排行榜 | `lambda` + `sorted` | 即时逻辑, 无需额外定义具名函数 |
| 计数器工厂 | 闭包, `nonlocal` | 用函数封装状态, 实例间互不干扰 |
| 数据清洗管道 | 函数一等公民, `*` 列表解包 | 函数可以像数据一样传递和组合 |

---

## 4.8 本章小结

本章系统地覆盖了 Python 函数的核心知识体系, 并通过六个真实场景完成了实战演练:

- **函数定义**: `def` 关键字, 函数是一等公民, `Docstring` 规范。
- **参数系统**: 默认值参数 (及可变默认值陷阱), 关键字参数, `/` 与 `*` 分隔符, `*args` 与 `**kwargs`。
- **解包语法糖**: `*` 解包列表/元组, `**` 解包字典。
- **Lambda**: 匿名函数语法及在高阶函数中的应用。
- **类型注解**: `def func(a: int) -> str:` 语法, `__annotations__` 属性, 静态检查价值。
- **PEP 8 风格**: 蛇形命名, 空格规范, 逻辑留白。
- **LEGB 规则**: 作用域查找链, `global` 与 `nonlocal` 的适用边界。

掌握这些知识点, 是编写**清晰、健壮、Pythonic** 代码的坚实基础。
