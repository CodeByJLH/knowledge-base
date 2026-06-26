# 第三章: 流程控制

> **目标读者:** 有一定编程基础 (如 C/C++) 的初学者, 希望深入理解 Python 流程控制的语法本质与设计哲学。

---

## 3. 缩进哲学与代码块 (Indentation & Scope)

### 3.1.1 Python 为何放弃大括号?

在 C 语言中, 代码块由一对大括号 `{}` 界定, 缩进仅是程序员的视觉习惯, 对解释器/编译器毫无意义:

```c
// C 语言: 大括号定义代码块, 缩进可有可无
if (x > 0) {
    printf("positive\n");
printf("这行也在 if 块外, 但编译器不关心缩进\n");
}
```

Python 则做出了一个激进的设计决定: **以强制缩进 (Mandatory Indentation) 取代大括号**, 将代码的视觉层次直接映射为语法层次。Python 解释器通过分析每一行的 **缩进级别 (Indent Level)** 来确定代码块的归属关系, 进而维护其 **作用域 (Scope)**。

```python
# Python: 缩进本身就是语法, 定义了代码块的边界
if x > 0:
    print("positive")     # 缩进一级 -> 属于 if 块
    print("仍在 if 块内") # 相同缩进 -> 仍属于 if 块
print("已退出 if 块")     # 无缩进 -> 在 if 块外部
```

这一设计的核心优势是: **强制代码具备可读性**, 消除了"语法上合法但视觉上误导"的代码风格。

### 3.1.2 PEP 8 缩进规范与解析陷阱

**PEP 8** 是 Python 官方代码风格指南, 对缩进有明确规定:

- **标准:** 每个缩进级别使用 **4 个半角空格 (Space)**。
- **严禁:** 在同一项目中混合使用 Tab 和 Space。

> **Note:** 混用 Tab 与 Space 是一个底层解析错误 (底层 `IndentationError` 或 `TabError`), 而非仅仅是风格问题。Python 3 已直接拒绝编译混用缩进的文件。

```python
# 正确示例: 统一使用 4 个空格
def greet(name):
    if name:
        print(f"Hello, {name}!")  # 4 个空格
    else:
        print("Hello, stranger!") # 4 个空格

# 错误示例 (切勿混用): 以下代码在 Python 3 中会抛出 TabError
def broken():
	print("这里用了 Tab")  # Tab 字符
    print("这里用了空格")  # 4 个 Space -> TabError!
```

---

## 3.2 条件判断与赋值表达式 (Conditionals)

### 3.2.1 `if / elif / else` 的逻辑分支

Python 的条件判断语法遵循以下结构, **每个分支头部必须以冒号 `:` 结尾**, 这是 Python 语法强制要求的分隔符:

```python
score = 85

# 冒号 ":" 是语法必需元素, 不可省略
if score >= 90:
    grade = "A"
elif score >= 80:   # elif = else if, 可以有任意多个
    grade = "B"
elif score >= 70:
    grade = "C"
else:               # 最终兜底分支, 只能有一个
    grade = "F"

print(f"成绩等级: {grade}")  # 输出: 成绩等级: B
```

> **Note:** 冒号 `:` 的遗漏是初学者最常见的 `SyntaxError` 来源, 务必将其理解为"代码块开始"的强制标志。

### 3.2.2 隐式布尔测试 (Truthy & Falsy)

Python 的条件判断不要求表达式必须是严格的 `bool` 类型。解释器会对条件表达式进行 **隐式类型转换 (Implicit Boolean Coercion)**, 将其评估为 `True` 或 `False`。

**被视为 `False` (Falsy) 的值:**

| 类别 | 具体值 |
|------|--------|
| 空值 | `None` |
| 布尔假 | `False` |
| 数值零 | `0`, `0.0`, `0j` (复数零) |
| 空字符串 | `""`, `''` |
| 空容器 | `[]`, `()`, `{}`, `set()` |
| 空字节 | `b""` |

**除上述值以外, 所有对象均被视为 `True` (Truthy)。**

```python
# 对比 C 语言风格 (冗余) vs Python 风格 (简洁)

user_list = []

# C 语言思维: 显式比较长度
if len(user_list) == 0:
    print("列表为空")

# Python 惯用法: 直接利用空容器的 Falsy 特性
if not user_list:
    print("列表为空")  # 更加 Pythonic

# 更多 Falsy 测试示例
name = ""
if not name:
    print("姓名未填写")  # "" 是 Falsy, 条件成立

count = 0
if not count:
    print("计数为零")    # 0 是 Falsy, 条件成立

data = None
if data is None:        # 对于 None, 推荐使用 "is None" 进行身份判断
    print("数据不存在")
```

> **Note:** 与 C 语言"非零即真"的简单规则不同, Python 的 Falsy 系统覆盖了**空对象**的概念, 让空值检查更加自然直观。

### 3.2.3 三元表达式 (Ternary Expression)

Python 提供了一种简洁的单行条件赋值语法: **`X if Condition else Y`**。

其求值逻辑为: 若 `Condition` 为真则返回 `X`, 否则返回 `Y`。

```python
age = 20

# 传统 if-else 写法 (4 行)
if age >= 18:
    status = "成年"
else:
    status = "未成年"

# 三元表达式 (1 行), 语义完全等价
status = "成年" if age >= 18 else "未成年"
print(status)  # 输出: 成年

# 适用场景: 简单的条件赋值
# 不推荐: 嵌套三元表达式 (可读性急剧下降)
# result = "A" if x > 90 else "B" if x > 80 else "C"  # 避免此类写法
```

### 3.2.4 海象运算符 (Walrus Operator `:=`)

**Python 3.8** 引入了 `:=` 运算符, 官方昵称为"海象运算符 (Walrus Operator)"。它允许在 **表达式内部** 完成赋值操作, 从而消除某些场景下的冗余代码。

```python
import re

# 场景一: 优化 while 循环中的重复调用
# 传统写法: 需要在循环外先调用一次, 循环末尾再调用一次
line = input("请输入 (输入 quit 退出): ")
while line != "quit":
    print(f"你输入了: {line}")
    line = input("请输入 (输入 quit 退出): ")  # 重复调用

# 海象运算符写法: 赋值与条件判断合并为一步
while (line := input("请输入 (输入 quit 退出): ")) != "quit":
    print(f"你输入了: {line}")  # line 已在 while 条件中完成赋值

# 场景二: 优化 if 语句中的重复计算
data = "Python 3.10 released"

# 传统写法
match_result = re.search(r"\d+\.\d+", data)
if match_result:
    print(f"找到版本号: {match_result.group()}")

# 海象运算符写法: 赋值与判断合一
if match_result := re.search(r"\d+\.\d+", data):
    print(f"找到版本号: {match_result.group()}")  # 输出: 找到版本号: 3.10
```

> **Note:** `:=` 的括号在 `while` 语句中通常是必要的, 以避免与普通赋值 `=` 产生语法歧义。

---

## 3.3 循环结构 (Looping)

### 3.3.1 `for` 循环与迭代器协议 (Iterator Protocol)

Python 的 `for` 循环与 C 语言中的计数循环 `for (int i = 0; i < n; i++)` 在本质上完全不同。

Python `for` 循环的底层机制是 **迭代器协议 (Iterator Protocol)**: 它调用对象的 `__iter__()` 方法获取迭代器, 随后反复调用 `__next__()` 方法逐一取出元素, 直至捕获 `StopIteration` 异常为止。

这意味着 **任何实现了迭代器协议的对象都可以被 `for` 直接遍历**, 包括列表、字符串、字典、文件对象等。

```python
# 遍历列表: 直接获取元素, 无需下标
fruits = ["apple", "banana", "cherry"]
for fruit in fruits:
    print(fruit)
# 输出: apple / banana / cherry (逐行)

# 遍历字符串: 字符串也是可迭代对象
for char in "Python":
    print(char, end=" ")  # 输出: P y t h o n

# 遍历字典: 默认迭代键 (key)
config = {"host": "localhost", "port": 8080}
for key in config:
    print(f"{key} -> {config[key]}")

# 遍历键值对: 使用 .items()
for key, value in config.items():
    print(f"{key} = {value}")
# 输出: host = localhost / port = 8080
```

### 3.3.2 `while` 循环与死循环风险

`while` 循环基于 **条件 (Condition)** 驱动: 每次迭代前检查条件, 条件为 Truthy 则继续执行, 为 Falsy 则退出。

```python
# 基本用法: 倒计时
countdown = 5
while countdown > 0:
    print(f"倒计时: {countdown}")
    countdown -= 1  # 关键: 必须修改循环变量, 否则产生死循环
print("发射!")

# 结合 break 的常见模式: 用于需要"先执行后判断"的场景
while True:             # 显式无限循环
    user_input = input("请输入指令: ")
    if user_input == "exit":
        print("程序退出")
        break           # 通过 break 主动终止循环
    print(f"执行指令: {user_input}")
```

> **Warning:** 死循环 (Infinite Loop) 产生的根本原因是 **循环条件永远不会变为 Falsy**。常见原因包括: (1) 忘记在循环体内修改循环变量; (2) 修改了错误的变量; (3) 条件逻辑本身存在缺陷。在生产代码中, 应为所有 `while True` 循环设置明确的退出路径或最大迭代次数限制。

### 3.3.3 `enumerate()` 函数: 优雅地获取索引

当需要在遍历时同时获取元素的 **索引 (Index)** 和 **值 (Value)** 时, 应使用内置函数 `enumerate()`, 而非手动维护计数器。

```python
languages = ["Python", "Rust", "Go", "TypeScript"]

# 反面示例: 手动维护计数器 (冗余且易错)
i = 0
for lang in languages:
    print(f"{i}: {lang}")
    i += 1

# 正确做法: 使用 enumerate(), 返回 (index, value) 元组
for index, lang in enumerate(languages):
    print(f"{index}: {lang}")
# 输出:
# 0: Python
# 1: Rust
# 2: Go
# 3: TypeScript

# enumerate() 支持自定义起始索引 (start 参数)
for rank, lang in enumerate(languages, start=1):
    print(f"第 {rank} 名: {lang}")
# 输出: 第 1 名: Python / 第 2 名: Rust / ...
```

---

## 3.4 等差数列生成 (`range` 函数)

### 3.4.1 惰性求值与内存效率

`range()` 是 Python 内置的 **不可变序列类型 (Immutable Sequence Type)**。与列表不同, `range` 对象采用 **惰性求值 (Lazy Evaluation)**: 它仅存储 `start`, `stop`, `step` 三个参数, 并在每次迭代时 **按需计算** 当前元素的值, 而不会预先在内存中生成整个数列。

```python
# range 对象本身极其轻量, 无论范围多大内存占用几乎相同
small_range = range(10)
large_range = range(1_000_000_000)  # 十亿个数, 但内存占用与 small_range 相同

import sys
print(sys.getsizeof(small_range))  # 输出: 48 (字节)
print(sys.getsizeof(large_range))  # 输出: 48 (字节) -> 惰性求值的体现

# 若确实需要列表, 可显式转换 (此时才占用大量内存)
numbers = list(range(10))  # [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
```

### 3.4.2 参数详解: `start`, `stop`, `step`

`range(start, stop, step)` 的完整签名包含三个参数:

- **`start`:** 数列起始值 (含), 默认为 `0`。
- **`stop`:** 数列终止值 (**不含**, 开区间), **必填**。
- **`step`:** 步长 (增量或减量), 默认为 `1`。

> **Warning:** `stop` 参数采用 **开区间 (Exclusive Upper Bound)** 设计, 即生成的序列 **不包含** `stop` 本身。这与 Python 切片 (Slicing) 的惯例保持一致, 但对 C 语言背景的开发者而言是常见陷阱。

```python
# 单参数: range(stop) -> 从 0 到 stop-1
for i in range(5):
    print(i, end=" ")
# 输出: 0 1 2 3 4  (注意: 不包含 5!)

print()

# 双参数: range(start, stop)
for i in range(2, 8):
    print(i, end=" ")
# 输出: 2 3 4 5 6 7  (注意: 不包含 8!)

print()

# 三参数: range(start, stop, step) -> 正步长
for i in range(0, 20, 5):
    print(i, end=" ")
# 输出: 0 5 10 15  (注意: 不包含 20!)

print()

# 三参数: range(start, stop, step) -> 负步长 (倒序)
for i in range(10, 0, -2):
    print(i, end=" ")
# 输出: 10 8 6 4 2  (注意: 不包含 0!)

print()

# 陷阱演示: step 方向与 start/stop 关系错误 -> 生成空序列
empty = list(range(5, 0, 1))   # step 为正但 start > stop -> 空列表 []
print(empty)                    # 输出: []
```

---

## 3.5 循环控制 (`break` 与 `continue`)

### 3.5.1 `break` vs `continue` 的本质区别

| 关键字 | 作用域 | 行为描述 |
|--------|--------|----------|
| `break` | 整个循环 | **立即终止**当前所在的最内层循环, 跳至循环后的第一条语句 |
| `continue` | 当前迭代 | **跳过**本次迭代的剩余代码, 直接进入下一次迭代的条件判断 |

```python
numbers = [1, 3, 7, 2, 9, 4, 6]

# break 示例: 找到第一个偶数后立即停止搜索
print("=== break 演示 ===")
for n in numbers:
    if n % 2 == 0:
        print(f"找到第一个偶数: {n}")
        break               # 找到后立即跳出整个循环
    print(f"  {n} 是奇数, 继续...")
# 输出:
#   1 是奇数, 继续...
#   3 是奇数, 继续...
#   7 是奇数, 继续...
# 找到第一个偶数: 2

print("\n=== continue 演示 ===")
# continue 示例: 跳过所有奇数, 只打印偶数
for n in numbers:
    if n % 2 != 0:
        continue            # 跳过本次迭代, 回到 for 的下一轮
    print(f"偶数: {n}")     # 只有偶数才能到达此行
# 输出:
# 偶数: 2
# 偶数: 4
# 偶数: 6
```

### 3.5.2 `for-else` 结构: Python 特有语法

Python 允许在 `for` 和 `while` 循环后附加一个 `else` 子句。其执行规则如下:

- 若循环 **正常遍历完毕** (未被 `break` 中断), 则执行 `else` 块。
- 若循环被 `break` **提前终止**, 则 **跳过** `else` 块。

这一语法的典型应用场景是: **在循环中执行搜索任务**, 用 `else` 处理"未找到"的情况, 避免引入额外的标志变量 (Flag Variable)。

```python
def find_prime_factor(n):
    """在 2 到 n-1 之间寻找 n 的质因数。"""
    for i in range(2, n):
        if n % i == 0:
            print(f"{n} 不是质数, 它能被 {i} 整除")
            break           # 找到因数 -> 跳出循环, 跳过 else
    else:
        # 仅当循环完整跑完 (没有触发 break) 时才执行
        print(f"{n} 是一个质数!")

find_prime_factor(17)   # 输出: 17 是一个质数!
find_prime_factor(18)   # 输出: 18 不是质数, 它能被 2 整除

# 对比: 不使用 for-else, 需要额外的标志变量 (冗余)
def find_prime_factor_verbose(n):
    found_factor = False    # 额外的标志变量
    for i in range(2, n):
        if n % i == 0:
            found_factor = True
            break
    if not found_factor:    # 等价于 for-else 中的 else 块
        print(f"{n} 是一个质数!")
```

---

## 3.6 空操作占位 (`pass` 语句)

### 3.6.1 语法必要性

Python 的强制缩进规则要求: **所有代码块 (如 `if`, `for`, `def`, `class` 等) 内部必须至少包含一条语句**。当需要定义一个暂时为空的代码块时 (例如占位符函数或待实现的类), 直接留空会导致 `IndentationError`。

`pass` 是一个 **空操作语句 (No-op Statement)**, 其唯一作用是在语法上填满代码块, 不产生任何实际效果。这与 C 语言中的空大括号 `{}` 在语义上等价。

```python
# C 语言: 空大括号合法
# void placeholder() {}

# Python: 空代码块非法, 会抛出 IndentationError
# def placeholder():
#     # 这里什么都没有 -> SyntaxError: expected an indented block

# 正确做法: 使用 pass 填充空块
def placeholder():
    pass    # 语法合法, 不执行任何操作

class EmptyClass:
    pass    # 定义一个暂时没有任何属性和方法的类

# 在 if/for 中的占位用法
for item in range(10):
    if item % 2 == 0:
        pass    # TODO: 后续补充偶数处理逻辑
    else:
        print(f"奇数: {item}")

# 异常处理中的静默忽略 (谨慎使用)
try:
    risky_operation = 1 / 0
except ZeroDivisionError:
    pass        # 明确表达"此处有意忽略该异常"
```

---

## 3.7 结构化模式匹配 (`match` 语句)

### 3.7.1 Python 3.10+ 的现代语法

`match-case` 语句于 **Python 3.10** 正式引入 (PEP 634), 提供了比多层 `if-elif` 链更强大、更具表达力的分支控制机制。

> **Note:** `match` 语句远不止是 `switch-case` 的替代品。它实现的是 **结构化模式匹配 (Structural Pattern Matching)**, 能够对数据的 **结构和内容** 同时进行解构与匹配。

**字面值匹配 (Literal Matching)** 是最基础的用法, 行为类似传统语言的 `switch`:

```python
# 传统 if-elif 链 (冗余)
def get_day_type_old(day):
    if day == "Monday" or day == "Tuesday" or day == "Wednesday" \
            or day == "Thursday" or day == "Friday":
        return "工作日"
    elif day == "Saturday" or day == "Sunday":
        return "周末"
    else:
        return "未知"

# match-case 写法 (简洁清晰)
def get_day_type(day):
    match day:
        case "Saturday" | "Sunday":  # "|" 表示"或", 多个字面值共享同一 case
            return "周末"
        case "Monday" | "Tuesday" | "Wednesday" | "Thursday" | "Friday":
            return "工作日"
        case _:                      # "_" 是通配符, 匹配所有未定义的情况
            return "未知"

print(get_day_type("Saturday"))  # 输出: 周末
print(get_day_type("Monday"))    # 输出: 工作日
print(get_day_type("Holiday"))   # 输出: 未知
```

### 3.7.2 通配符 `_` 与 Catch-all 模式

通配符 `_` 在 `match` 语句中充当 **"万能匹配 (Catch-all)"** 角色, 等价于传统语言 `switch` 中的 `default` 分支。它匹配任何值, 且 **不进行绑定** (即不会将匹配到的值赋给任何变量)。

```python
def handle_http_status(status_code):
    match status_code:
        case 200:
            print("OK: 请求成功")
        case 301 | 302:
            print("Redirect: 资源已移动")
        case 404:
            print("Not Found: 资源不存在")
        case 500:
            print("Internal Server Error: 服务器内部错误")
        case _:                  # Catch-all: 处理所有其他状态码
            print(f"未知状态码: {status_code}")

handle_http_status(200)  # 输出: OK: 请求成功
handle_http_status(418)  # 输出: 未知状态码: 418
```

### 3.7.3 解构匹配 (Destructuring Pattern): 模式匹配的核心威力

`match` 语句最强大之处在于能够对 **复杂数据结构** 进行 **解构匹配 (Destructuring)**, 在匹配的同时完成变量绑定。

```python
# 序列解构: 匹配列表/元组的结构
def process_command(command):
    """解析命令列表, 根据结构执行不同操作。"""
    match command:
        case []:                        # 匹配空列表
            print("命令为空")
        case ["quit"]:                  # 匹配只含 "quit" 的列表
            print("退出程序")
        case ["go", direction]:         # 匹配两元素列表, 绑定第二个元素到 direction
            print(f"向 {direction} 移动")
        case ["attack", target, *modifiers]:  # *rest 捕获剩余元素
            print(f"攻击目标: {target}, 附加修饰: {modifiers}")
        case [first, *rest]:            # 通用序列匹配: 绑定首元素和剩余元素
            print(f"未知命令, 首词: {first}, 其余: {rest}")

process_command([])                          # 输出: 命令为空
process_command(["go", "north"])             # 输出: 向 north 移动
process_command(["attack", "dragon", "fire", "ice"])
# 输出: 攻击目标: dragon, 附加修饰: ['fire', 'ice']

# 字典解构: 匹配字典结构 (允许字典有额外的键)
def handle_event(event):
    """根据事件字典的结构分派处理逻辑。"""
    match event:
        case {"type": "click", "x": x, "y": y}:
            print(f"鼠标点击: ({x}, {y})")
        case {"type": "keypress", "key": key}:
            print(f"键盘按键: {key}")
        case {"type": event_type}:      # 提取 type 字段到变量 event_type
            print(f"未处理的事件类型: {event_type}")
        case _:
            print("非法事件格式")

handle_event({"type": "click", "x": 100, "y": 200})
# 输出: 鼠标点击: (100, 200)
handle_event({"type": "keypress", "key": "Enter"})
# 输出: 键盘按键: Enter

# 嵌套结构匹配: 处理复杂的嵌套数据
def classify_point(point):
    """对二维/三维坐标点进行分类。"""
    match point:
        case (0, 0):
            print("原点")
        case (0, y):                    # x=0, y 绑定到变量
            print(f"Y 轴上, y={y}")
        case (x, 0):                    # y=0, x 绑定到变量
            print(f"X 轴上, x={x}")
        case (x, y) if x == y:          # 附加守卫条件 (Guard)
            print(f"对角线上, x=y={x}")
        case (x, y):                    # 一般位置
            print(f"普通坐标点: ({x}, {y})")

classify_point((0, 0))    # 输出: 原点
classify_point((0, 5))    # 输出: Y 轴上, y=5
classify_point((3, 3))    # 输出: 对角线上, x=y=3
classify_point((2, 7))    # 输出: 普通坐标点: (2, 7)
```

> **Note:** `match-case` 中的 `case variable_name` 语法 (不加引号的名称) 执行的是 **捕获绑定**, 而非值比较。这与字面值匹配 `case "string"` 或 `case 42` 有本质区别。理解这一区分是正确使用模式匹配的关键。

---

## 总结

| 特性 | 核心要点 |
|------|----------|
| 强制缩进 | 4 空格标准, 禁止混用 Tab/Space |
| 条件判断 | 冒号必需, 善用 Falsy 进行空值检查 |
| 三元表达式 | `X if Cond else Y`, 适合简单赋值 |
| 海象运算符 | `:=` 在表达式内赋值, 消除冗余调用 |
| `for` 循环 | 本质是迭代器协议, 非计数循环 |
| `range()` | 惰性求值, `stop` 为开区间 (不含) |
| `break/continue` | 终止整个循环 vs 跳过当前迭代 |
| `for-else` | `else` 仅在未触发 `break` 时执行 |
| `pass` | 语法占位符, 填充空代码块 |
| `match-case` | 结构化模式匹配, 支持解构与守卫条件 |
