# 第二章: 变量、数据类型与运算符

> **本章目标: ** 彻底理解 Python 的变量模型, 掌握核心数据类型, 熟练运用运算符, 并养成从第一天起就受益终身的工程编码习惯。

---

## 2.1 变量的本质: 从"盒子"到"标签"

### 2.1.1 打破最常见的误区

几乎所有 Python 入门书籍都会用这样一句话介绍变量: 

> *"变量就像一个盒子, 你可以把数据放进去。"*

这个比喻直觉上很舒适, 但它是**错误的**, 而且会在你学习列表、函数参数、对象引用时给你埋下无数隐患。请在现在就将它遗忘。

**Python 变量的真实模型是: 变量是一张"标签", 它被贴在某个已经存在于内存中的"对象"上。**

具体来说, Python 的内存世界由两种东西构成: 
- **对象(Object)**: 真正存储数据的实体, 位于内存的堆区, 有自己的地址、类型和值。
- **变量(Variable)**: 只是一个名字, 它通过指针"绑定"(bind)到某个对象上。

```
                  ┌──────────────────────┐
变量名 x ─────────▶│  对象: int, 值 = 42   │
                  │  内存地址: 0x7f3c...  │
                  └──────────────────────┘
```

执行赋值语句 `x = 42` 时, Python 做了这几件事: 
1. 在内存堆区创建一个 `int` 类型、值为 `42` 的对象。
2. 让变量名 `x` 指向这个对象的内存地址。

**没有"盒子"被创建, 数据也没有被"放入"任何地方。**

---

### 2.1.2 用 `id()` 函数做一次亲眼验证

Python 内置的 `id()` 函数返回一个对象的唯一标识符——在 CPython 中, 这就是对象的**内存地址**。让我们用它来做一次决定性的实验。

**实验一: 重新赋值时, 变量换了"标签"贴的对象**

```python
x = 42
print(id(x))   # 输出示例: 140234567890

x = 100
print(id(x))   # 输出示例: 140234567930(地址变了！)
```

`x = 100` 并不是修改了原来那个 `42` 的盒子, 而是让标签 `x` 脱离了 `42` 对象, 重新贴到了 `100` 对象上。

---

**实验二(核心): `b = a` 让两个标签贴在同一个对象上**

```python
a = [1, 2, 3]
b = a

print(id(a))          # 输出示例: 140234512345
print(id(b))          # 输出示例: 140234512345(完全相同！)
print(id(a) == id(b)) # True
```

`b = a` **不会复制列表**。它只是让 `b` 这张新标签, 与 `a` 贴在了同一个列表对象上。

```
变量 a ───┐
          ├──▶  [1, 2, 3]  (同一个列表对象)
变量 b ───┘
```

**这会带来什么后果？**

```python
a = [1, 2, 3]
b = a

b.append(4)      # 通过 b 修改列表

print(a)         # [1, 2, 3, 4] — a 也"变了"！
print(b)         # [1, 2, 3, 4]
```

`a` 看起来被改变了, 但实际上是: `a` 和 `b` 指向**同一个对象**, 通过任何一个名字修改, 另一个自然"感知"到了变化。这不是 bug, 这是 Python 变量模型的必然结果。

> **工程启示: ** 如果你确实需要一份独立的列表副本, 请使用切片 `b = a[:]` 或 `b = a.copy()`, 我们将在列表章节深入讨论。

---

**补充知识: 小整数缓存(Small Integer Caching)**

CPython 有一个优化: 对于 -5 到 256 范围内的整数, Python 会预先创建好这些对象, 并在整个程序生命周期内复用它们, 不会重复创建。

```python
a = 100
b = 100
print(id(a) == id(b))  # True(复用了同一个对象)

a = 1000
b = 1000
print(id(a) == id(b))  # False(超出缓存范围, 创建了两个对象)
```

这是一个 CPython 的实现细节, 了解它有助于你理解为何某些 `is` 比较结果出人意料(`is` 比较对象标识, `==` 比较对象值, 二者不可混用)。

---

## 2.2 变量与文件命名的工程实践

良好的命名是工程素养的第一道门槛, 也是团队协作的隐性契约。

### 2.2.1 变量命名规则

**硬性语法规则(违反则报 `SyntaxError`): **

| 规则 | 合法示例 | 非法示例 |
|------|----------|----------|
| 必须以字母或下划线 `_` 开头 | `name`, `_count` | `1name`, `@score` |
| 其余字符可为字母、数字、下划线 | `user_age_2` | `user-age`, `user age` |
| 大小写敏感 | `count` 与 `Count` 是两个不同变量 | — |
| 不能与关键字同名 | — | `if`, `for`, `class`, `return` |

查看所有保留关键字: 
```python
import keyword
print(keyword.kwlist)
# ['False', 'None', 'True', 'and', 'as', 'assert', 'async', 'await',
#  'break', 'class', 'continue', 'def', 'del', 'elif', 'else', ...
```

---

**PEP 8 规范(软性约定, 但请视为强制): **

Python 社区通过 [PEP 8](https://peps.python.org/pep-0008/) 统一了代码风格。关于命名, 核心约定如下: 

| 场景 | 风格 | 示例 |
|------|------|------|
| 普通变量、函数名 | `snake_case`(蛇形命名) | `user_name`, `total_price` |
| 类名 | `PascalCase`(大驼峰) | `UserProfile`, `HttpClient` |
| 常量 | `UPPER_SNAKE_CASE` | `MAX_RETRY`, `BASE_URL` |
| "私有"变量(约定俗成) | 单下划线前缀 `_` | `_internal_cache` |

```python
# ❌ 不规范
userName = "Alice"          # 驼峰命名(Java 风格, Python 中不用于变量)
TOTALCOUNT = 0              # 全大写但无下划线分隔

# ✅ 规范
user_name = "Alice"
total_count = 0
MAX_CONNECTIONS = 100       # 常量
```

---

**⚠️ 避坑: 中文变量名的陷阱**

Python 3 从语法层面支持 Unicode, 因此这段代码完全合法: 

```python
用户名 = "张伟"
年龄 = 28
print(f"{用户名} 今年 {年龄} 岁")  # 张伟 今年 28 岁
```

然而, **在任何生产代码、开源项目、团队协作项目中, 你都绝对不应该使用非英文变量名**, 原因如下: 

1. **工具链兼容性**: 部分老旧的代码分析工具、linter、IDE 插件对非 ASCII 标识符的支持不完整。
2. **团队协作**: 国际化团队中, 非英文命名会直接造成阅读障碍, 违反基本职业礼仪。
3. **终端与版本控制**: 在某些系统配置下, 终端编码问题会导致变量名显示为乱码。
4. **行业惯例**: 全球所有主流开源库、框架均使用英文命名。在其上构建的代码也应保持一致性。

> **结论: ** 中文变量名可以用于个人学习时的临时实验, 一旦代码进入协作或生产环境, 必须全部切换为英文 `snake_case` 命名。

---

### 2.2.2 Python 文件命名规则

**基本规则: ** Python 源代码文件必须以 `.py` 作为后缀, 如 `my_script.py`。

文件命名同样遵循 `snake_case`, 全部小写, 以下划线分隔单词。

---

**🚨 重大警告: 禁止使用与标准库同名的文件名**

这是初学者最容易踩到、影响最深远的陷阱之一。

**绝对禁止** 将你的练习文件命名为以下名称(以及任何其他 Python 标准库模块名): 

```
test.py    math.py    random.py    os.py    sys.py
string.py  time.py    json.py      re.py    io.py
```

**为什么？理解模块导入的底层机制。**

当你在代码中写下 `import math` 时, Python 解释器会按照以下顺序搜索名为 `math` 的模块: 

```
1. sys.modules 缓存(已加载过的模块)
2. 内置模块(built-in modules, 编译进解释器)
3. 【当前工作目录】
4. PYTHONPATH 环境变量指定的目录
5. 标准库目录
6. site-packages(第三方库目录)
```

**关键在第 3 步**: Python 在找标准库之前, 会先扫描**当前目录**。

如果你的项目目录下存在一个 `math.py`, 执行任何 `import math` 时, Python 找到的都是你的文件, 而不是标准库里的数学模块。

```python
# 假设你在桌面创建了一个 math.py, 里面只有: 
# x = 1

# 然后在同目录下的另一个文件中写道: 
import math
print(math.sqrt(9))  # AttributeError: module 'math' has no attribute 'sqrt'
                      # 因为导入的是你自己的 math.py！
```

这种错误极难排查, 因为报错信息不会直接告诉你"你的文件名冲突了"。

> **工程准则: ** 在创建新的 `.py` 文件时, 养成先查询 Python 标准库模块列表的习惯。推荐在文件名前加上项目前缀或功能描述词, 如 `calculator_utils.py`、`my_math_tools.py`。

---

## 2.3 数据类型与自动推断

### 2.3.1 Python 的类型系统概述

Python 是**强类型、动态类型**语言: 

- **强类型(Strongly Typed)**: 类型之间不会发生隐式的不合理转换(`"3" + 3` )会报错, 而不是静默产生 `"33"` 或 `6`)。
- **动态类型(Dynamically Typed)**: 变量的类型不需要声明, Python 在运行时根据赋值的对象自动确定。

```python
x = 42          # x 当前指向一个 int 对象
x = "hello"     # x 现在指向一个 str 对象, 完全合法
x = [1, 2, 3]   # x 现在指向一个 list 对象
```

使用 `type()` 函数可以在运行时查询任意对象的类型: 

```python
print(type(42))          # <class 'int'>
print(type(3.14))        # <class 'float'>
print(type("hello"))     # <class 'str'>
print(type(True))        # <class 'bool'>
print(type(None))        # <class 'NoneType'>
```

注意 `type()` 返回的是 `<class ...>`, 这提示我们: 在 Python 中, **一切皆对象**, 每种类型都是一个类(class)。

---

### 2.3.2 整数(`int`)

Python 的 `int` 支持**任意精度**(arbitrary precision), 理论上没有大小限制, 上限仅受物理内存约束。

```python
# 普通整数
age = 28
year = 2024

# Python 可以毫不费力地处理天文数字
googol = 10 ** 100
print(googol)  # 1 后面跟 100 个 0, 精确无误

# 可读性技巧: 用下划线作为千位分隔符(Python 3.6+)
population = 1_400_000_000
price = 9_999_999
print(population)  # 1400000000
```

不同进制的整数字面量: 

```python
binary = 0b1010     # 二进制, 值为 10
octal = 0o17        # 八进制, 值为 15
hexadecimal = 0xFF  # 十六进制, 值为 255

print(binary, octal, hexadecimal)  # 10 15 255
```

---

### 2.3.3 浮点数(`float`)与 IEEE 754

`float` 类型遵循 **IEEE 754 双精度浮点数**标准, 使用 64 位存储(1 位符号、11 位指数、52 位尾数)。

```python
pi = 3.14159
speed = 2.998e8    # 科学计数法: 2.998 × 10^8

print(type(pi))    # <class 'float'>
```

**⚠️ 浮点数精度陷阱(所有程序员必知)**

```python
print(0.1 + 0.2)          # 0.30000000000000004
print(0.1 + 0.2 == 0.3)   # False ！！！
```

这不是 Python 的 bug, 而是 IEEE 754 标准的固有特性: `0.1` 这个十进制小数无法被二进制浮点数精确表示, 只能无限逼近。

**在生产环境中比较浮点数的正确方式: **

```python
import math

# 方式一: 使用 math.isclose()(推荐)
print(math.isclose(0.1 + 0.2, 0.3))         # True
print(math.isclose(0.1 + 0.2, 0.3, rel_tol=1e-9))  # True

# 方式二: 对于金融计算, 使用 decimal 模块
from decimal import Decimal
result = Decimal("0.1") + Decimal("0.2")
print(result)         # 0.3(精确)
print(result == Decimal("0.3"))  # True
```

> **工程准则: ** 永远不要用 `==` 直接比较两个浮点数的相等性。对于金融、科学计算等精度敏感场景, 使用 `decimal.Decimal` 或 `fractions.Fraction`。

---

### 2.3.4 字符串(`str`)

字符串是 Python 中使用最频繁的类型之一, 有多种字面量语法: 

**单引号与双引号: 完全等价, 按上下文选择**

```python
name = 'Alice'
greeting = "Hello, World!"

# 实用技巧: 内容含单引号时, 用双引号包裹(反之亦然), 避免转义
message1 = "It's a beautiful day."  # 内含单引号, 用双引号包裹
message2 = 'She said "Hi!"'         # 内含双引号, 用单引号包裹
```

**三引号(`'''` 或 `"""`): 多行字符串**

```python
poem = """
静夜思
床前明月光, 
疑是地上霜。
"""

sql_query = '''
    SELECT user_id, user_name
    FROM users
    WHERE age > 18
    ORDER BY created_at DESC;
'''

print(poem)
print(sql_query)
```

三引号字符串会原样保留换行符和缩进, 常用于多行文本、SQL 语句、文档字符串(docstring)。

---

**转义字符(Escape Characters)**

当字符串内容包含特殊字符时, 使用反斜杠 `\` 进行转义: 

| 转义序列 | 含义 |
|----------|------|
| `\n` | 换行(Newline) |
| `\t` | 制表符(Tab) |
| `\\` | 字面反斜杠 `\` |
| `\'` | 字面单引号 `'` |
| `\"` | 字面双引号 `"` |
| `\r` | 回车(Carriage Return) |
| `\uXXXX` | Unicode 字符(4 位十六进制) |

```python
path_bad = "C:\new_folder\test.txt"  # ❌ \n 和 \t 被解析为换行和制表符！
path_good = "C:\\new_folder\\test.txt"  # ✅ 双反斜杠
path_raw = r"C:\new_folder\test.txt"    # ✅ 原始字符串(r 前缀), \n \t 不转义

print("第一行\n第二行")   # 输出两行
print("姓名:\t张伟")      # 姓名:	张伟
print(r"姓名:\t张伟")      # 姓名:\t张伟
print(path_raw)           # C:\new_folder\test.txt
```

> **工程建议: ** 处理 Windows 文件路径时, 优先使用原始字符串 `r"..."` 或 `pathlib.Path`, 避免转义错误。

**f-string(格式化字符串, Python 3.6+)**

现代 Python 最推荐的字符串格式化方式: 

```python
name = "Alice"
age = 30
salary = 15000.5

print(f"姓名: {name}, 年龄: {age}")          # 姓名: Alice, 年龄: 30
print(f"月薪: {salary:.2f} 元")              # 月薪: 15000.50 元
print(f"两年后: {age + 2} 岁")               # 两年后: 32 岁(可以包含表达式)
```

---

### 2.3.5 布尔值(`bool`)

`bool` 是 `int` 的子类, 只有两个值: `True` 和 `False`(注意首字母大写)。

```python
is_admin = True
has_permission = False

print(type(True))   # <class 'bool'>
print(int(True))    # 1
print(int(False))   # 0

# 布尔值可参与算术运算(因为是 int 子类)
print(True + True)  # 2
print(True * 5)     # 5
```

以下值在布尔上下文中被视为 `False`(称为"假值", Falsy): 
`0`、`0.0`、`""`(空字符串)、`[]`(空列表)、`{}`(空字典)、`None`

其余值均为 `True`(Truthy)。

```python
print(bool(0))        # False
print(bool(""))       # False
print(bool([]))       # False
print(bool(None))     # False
print(bool(42))       # True
print(bool("hello"))  # True
```

---

### 2.3.6 空值(`None`)

`None` 是 Python 中的空值, 表示"没有值"或"未定义"。它是 `NoneType` 类型的唯一实例, 是一个**单例对象(Singleton)**。

```python
result = None
print(result)        # None
print(type(None))    # <class 'NoneType'>

# 判断一个变量是否为 None, 应使用 is, 而非 ==
if result is None:
    print("result 还没有被赋值")
```

**为什么用 `is` 而不是 `==`？**

因为 `None` 是单例, 整个程序中只有一个 `None` 对象。`is` 比较的是对象标识(内存地址), 语义更精确；而 `==` 比较的是值, 对于自定义了 `__eq__` 方法的对象, `== None` 的行为可能出乎意料。

> **约定: ** 检查 `None` 时, 始终使用 `is None` 或 `is not None`。

---

## 2.4 运算符的艺术

### 2.4.1 算术运算符

| 运算符 | 名称 | 示例 | 结果 |
|--------|------|------|------|
| `+` | 加法 | `3 + 2` | `5` |
| `-` | 减法 | `3 - 2` | `1` |
| `*` | 乘法 | `3 * 2` | `6` |
| `/` | **浮点除法** | `5 / 2` | `2.5` |
| `//` | **整除(地板除)** | `5 // 2` | `2` |
| `%` | 取余(模运算) | `5 % 2` | `1` |
| `**` | 幂运算 | `2 ** 8` | `256` |

**重点: `/` 与 `//` 的对比**

这是 Python 2 → Python 3 最重要的变化之一: 

```python
# / 永远返回 float(即使整除)
print(10 / 2)    # 5.0(注意是 float)
print(7 / 2)     # 3.5
print(type(10 / 2))  # <class 'float'>

# // 返回向下取整的整数(地板除)
print(10 // 2)   # 5(int)
print(7 // 2)    # 3(不是 3.5, 截断小数部分)
print(-7 // 2)   # -4(向负无穷取整！不是 -3)
print(type(7 // 2))  # <class 'int'>
```

> **⚠️ 陷阱: ** `//` 是"地板除"(向负无穷取整), 不是"截断除"(向零取整)。`-7 // 2` 的结果是 `-4`, 不是 `-3`。如果你需要向零截断, 应使用 `int(-7 / 2)` 即 `-3`。

**取余与幂运算: **

```python
# % 取余: 结果的符号与除数相同
print(17 % 5)    # 2   (17 = 3 * 5 + 2)
print(-17 % 5)   # 3   (-17 = -4 * 5 + 3, 注意不是 -2)

# 常见用途: 判断奇偶
print(10 % 2 == 0)   # True, 偶数
print(7 % 2 == 0)    # False, 奇数

# ** 幂运算
print(2 ** 10)        # 1024
print(9 ** 0.5)       # 3.0(开方, 因为 x^0.5 = √x)
print(2 ** -1)        # 0.5(负指数)
```

---

### 2.4.2 比较运算符

| 运算符 | 含义 | 示例 | 结果 |
|--------|------|------|------|
| `==` | 等于(值相等) | `5 == 5` | `True` |
| `!=` | 不等于 | `5 != 3` | `True` |
| `>` | 大于 | `5 > 3` | `True` |
| `<` | 小于 | `5 < 3` | `False` |
| `>=` | 大于等于 | `5 >= 5` | `True` |
| `<=` | 小于等于 | `4 <= 5` | `True` |

**Python 特有语法: 比较链(Chained Comparisons)**

Python 允许直接书写数学中的区间判断, 无需 `and` 拼接: 

```python
x = 15

# 其他语言的写法(仍然合法, 但不够 Pythonic)
if x > 10 and x < 20:
    print("x 在 10 到 20 之间")

# Python 推荐写法: 比较链(语法糖, 直观且高效)
if 10 < x < 20:
    print("x 在 10 到 20 之间")  # ✅

# 还可以多段链式比较
score = 85
if 60 <= score < 70:
    print("及格")
elif 70 <= score < 85:
    print("良好")
elif 85 <= score <= 100:
    print("优秀")
```

Python 的比较链不仅是语法糖, 在语义上也与数学完全一致: `10 < x < 20` 被解析为 `10 < x and x < 20`, 其中 `x` 只被求值一次。

---

### 2.4.3 逻辑运算符与短路求值

| 运算符 | 含义 | 示例 |
|--------|------|------|
| `and` | 逻辑与 | `True and False` → `False` |
| `or` | 逻辑或 | `True or False` → `True` |
| `not` | 逻辑非 | `not True` → `False` |

> ⚠️ **注意**: Python 的逻辑判断直接使用英文单词 `and`、`or`、`not`，而不用 `&&`、`||`、`!`；符号 `&` 和 `|` 专用于位运算或集合操作，不支持双符号写法。

**短路求值(Short-circuit Evaluation)**

Python 的 `and` 和 `or` 运算符具有短路特性, 即在结果已经确定时, 停止计算后续表达式: 

- **`A and B`**: 若 `A` 为假(Falsy), 则结果必为假, **不再计算 `B`**, 直接返回 `A`。
- **`A or B`**: 若 `A` 为真(Truthy), 则结果必为真, **不再计算 `B`**, 直接返回 `A`。

```python
# 演示短路: 右侧有副作用(调用函数)
def side_effect():
    print("我被执行了！")
    return True

# and 短路: 左侧为 False, 右侧不执行
result = False and side_effect()  # 不会打印任何东西
print(result)  # False

# or 短路: 左侧为 True, 右侧不执行
result = True or side_effect()    # 不会打印任何东西
print(result)  # True
```

**短路求值的实际应用: **

```python
# 安全地访问可能为 None 的对象
user = None
name = user and user.get("name")  # user 为 None(Falsy), 短路, 不会执行 user.get(...)
print(name)  # None, 没有抛出 AttributeError

# 提供默认值(Python 惯用法)
config = {}
timeout = config.get("timeout") or 30  # 如果 get 返回 None 或 0, 使用默认值 30
print(timeout)  # 30
```

> **注意: ** `and` 和 `or` 返回的是参与运算的**对象本身**, 而不一定是 `True/False`: 
>
> ```python
> print(0 or "default")   # "default"(0 是 Falsy, 返回右侧)
> print(5 or "default")   # 5(5 是 Truthy, 短路返回左侧)
> print(5 and "ok")       # "ok"(5 是 Truthy, 继续求值, 返回右侧)
> ```

---

### 2.4.4 复合赋值运算符

复合赋值运算符是算术/位运算与赋值的简写: 

```python
x = 10
x += 3    # 等价于 x = x + 3   → x = 13
x -= 2    # 等价于 x = x - 2   → x = 11
x *= 4    # 等价于 x = x * 4   → x = 44
x //= 3   # 等价于 x = x // 3  → x = 14
x %= 5    # 等价于 x = x % 5   → x = 4
x **= 3   # 等价于 x = x ** 3  → x = 64
x /= 8    # 等价于 x = x / 8   → x = 8.0(注意变为 float)

# 字符串同样支持 +=(拼接)
greeting = "Hello"
greeting += ", World!"
print(greeting)  # Hello, World!
```

---

### 2.4.5 运算符优先级与括号工程实践

**优先级表(从高到低): **

| 优先级 | 运算符 | 说明 |
|--------|--------|------|
| 1(最高) | `**` | 幂运算 |
| 2 | `+x`, `-x`, `~x` | 一元正、负、按位取反 |
| 3 | `*`, `/`, `//`, `%` | 乘法、除法类 |
| 4 | `+`, `-` | 加减法 |
| 5 | `<<`, `>>` | 位移运算 |
| 6 | `&` | 按位与 |
| 7 | `^` | 按位异或 |
| 8 | `|` | 按位或 |
| 9 | `==`, `!=`, `>`, `<`, `>=`, `<=`, `is`, `in` 等 | 比较运算 |
| 10 | `not` | 逻辑非 |
| 11 | `and` | 逻辑与 |
| 12(最低) | `or` | 逻辑或 |

---

**🔴 工程铁律: 用括号明确优先级, 而不是依赖记忆**

即便你能背下完整的优先级表, 在写复杂表达式时也必须主动添加括号。代码是写给人读的: 

```python
# 以下两行计算结果相同, 但哪个更易读？
result1 = 2 + 3 * 4 ** 2 - 1      # ❌ 读者需要在脑中运行优先级规则
result2 = 2 + (3 * (4 ** 2)) - 1  # ✅ 意图一目了然

# 逻辑运算: 括号消除歧义
a, b, c = True, False, True
# not 的优先级高于 ==, 这行代码的意思是: (not a) == b
tricky = not a == b       # ❌ 容易误读
clear1 = (not a) == b     # ✅ 明确: 先对 a 取非, 再与 b 比较
clear2 = not (a == b)     # ✅ 明确: 先比较 a 和 b, 再取非

print(tricky)  # False     ← (not True) == False → False == False → True... 
               # 等等, 让我重新算... 这就是问题所在！
print(clear1)  # False     ← (not True) == False → False == False → True
# 读者不应该需要在脑中运算才能理解代码意图
```

> **工程准则: ** 当表达式中混合了两种及以上类别的运算符(如算术 + 比较、比较 + 逻辑)时, **一律加括号**。这不是过度谨慎, 这是对未来维护代码的人(包括六个月后的你自己)的尊重。

---

## 2.5 内置"武器库": 发现与使用

### 2.5.1 用 `dir()` 探索内置工具

Python 提供了 `dir()` 函数来查看一个对象(或命名空间)拥有哪些属性和方法。在 REPL(交互式终端)中, 这是探索 Python 的利器。

```python
# 查看所有内置名称(函数、类、常量、异常等)
all_builtins = dir(__builtins__)
print(all_builtins)

# 输出节选: 
# ['ArithmeticError', 'AssertionError', ..., 'abs', 'all', 'any',
#  'bool', 'breakpoint', 'bytearray', 'bytes', 'callable', 'chr',
#  'compile', 'complex', 'copyright', 'delattr', 'dict', 'dir',
#  'divmod', 'enumerate', 'eval', ..., 'float', 'format', 'frozenset',
#  'getattr', 'globals', 'hasattr', 'hash', 'help', 'hex', 'id',
#  'input', 'int', 'isinstance', 'issubclass', 'iter', 'len', 'list',
#  'locals', 'map', 'max', 'memoryview', 'min', 'next', 'object',
#  'oct', 'open', 'ord', 'pow', 'print', 'property', 'range', 'repr',
#  'reversed', 'round', 'set', 'setattr', 'slice', 'sorted', 'staticmethod',
#  'str', 'sum', 'super', 'tuple', 'type', 'vars', 'zip']
```

在这个列表中, 你能找到许多我们即将频繁使用的工具。

---

### 2.5.2 类型转换函数(类构造器)

在 Python 中, `int()`、`float()`、`str()`、`bool()` 看起来像函数, 但从语法层面来说, 它们是**类(class)的构造器(constructor)**。调用它们, 实际上是在调用类的 `__init__` 方法来创建该类的一个新实例。

```python
print(type(int))    # <class 'type'>  — int 本身是一个类
print(type(str))    # <class 'type'>  — str 本身是一个类

# 调用构造器, 创建新对象
x = int(3.9)        # float → int, 截断小数(不是四舍五入！)
print(x)            # 3
print(type(x))      # <class 'int'>
```

**常用类型转换: **

```python
# str → int
age_str = "28"
age_int = int(age_str)
print(age_int + 2)   # 30

# int/float → str
price = 99.9
price_str = str(price)
print("价格: " + price_str)  # 价格: 99.9

# str → float
score_str = "95.5"
score = float(score_str)
print(score * 1.1)   # 105.05

# 各类型 → bool
print(bool(0))        # False
print(bool(""))       # False
print(bool(None))     # False
print(bool([]))       # False
print(bool(1))        # True
print(bool("hi"))     # True

# 进制转换构造器
print(int("1010", 2))   # 10(二进制字符串转十进制)
print(int("FF", 16))    # 255(十六进制字符串转十进制)
```

**错误的转换会立即抛出异常: **

```python
int("hello")         # ❌ ValueError: invalid literal for int() with base 10: 'hello'
int("3.14")          # ❌ ValueError: 字符串 "3.14" 不是整数格式, 必须先转 float
float("abc")         # ❌ ValueError
```

---

### 2.5.3 其他常用内置函数速览

| 函数 | 用途 | 示例 |
|------|------|------|
| `abs(x)` | 绝对值 | `abs(-5)` → `5` |
| `round(x, n)` | 四舍五入 | `round(3.456, 2)` → `3.46` |
| `max(a, b, ...)` | 最大值 | `max(3, 1, 4, 1, 5)` → `5` |
| `min(a, b, ...)` | 最小值 | `min(3, 1, 4, 1, 5)` → `1` |
| `sum(iterable)` | 求和 | `sum([1, 2, 3, 4])` → `10` |
| `len(obj)` | 长度 | `len("hello")` → `5` |
| `pow(x, y)` | 幂(等价 `**`) | `pow(2, 8)` → `256` |
| `divmod(x, y)` | 同时返回商和余 | `divmod(17, 5)` → `(3, 2)` |
| `hex(n)` | 整数转十六进制字符串 | `hex(255)` → `'0xff'` |
| `bin(n)` | 整数转二进制字符串 | `bin(10)` → `'0b1010'` |
| `oct(n)` | 整数转八进制字符串 | `oct(8)` → `'0o10'` |
| `chr(n)` | Unicode 码点 → 字符 | `chr(65)` → `'A'` |
| `ord(c)` | 字符 → Unicode 码点 | `ord('A')` → `65` |
| `input(prompt)` | 读取用户输入(返回 str) | `name = input("请输入姓名: ")` |

---

## 2.6 本章综合实战: 类型感知的简易计算器

以下代码综合运用了本章所有知识点, 请逐行阅读并理解每一处设计决策: 

```python
"""
simple_calculator.py
一个类型感知的简易命令行计算器
演示: input(), 类型转换, 算术运算符, f-string, 浮点数处理
"""

import math  # 注意: 文件不能命名为 math.py！

def main():
    print("=" * 40)
    print("  简易计算器(支持两个数的运算)")
    print("=" * 40)

    # input() 始终返回 str, 必须显式转换
    num1_str = input("请输入第一个数字: ")
    num2_str = input("请输入第二个数字: ")

    # 转换为 float 以支持小数
    num1 = float(num1_str)
    num2 = float(num2_str)

    print(f"\n  num1 = {num1}, 类型: {type(num1)}")
    print(f"  num2 = {num2}, 类型: {type(num2)}")
    print("-" * 40)

    # 算术运算
    add_result    = num1 + num2
    sub_result    = num1 - num2
    mul_result    = num1 * num2

    # 除法需要保护除数不为零
    if num2 != 0:
        div_result     = num1 / num2
        floor_result   = num1 // num2
        mod_result     = num1 % num2
    else:
        div_result = floor_result = mod_result = None

    power_result  = num1 ** num2

    # 用括号明确优先级, 增强可读性
    combined = (num1 + num2) * (num1 - num2)  # 而不是 num1 + num2 * num1 - num2

    print(f"  加法    {num1} + {num2}  = {add_result}")
    print(f"  减法    {num1} - {num2}  = {sub_result}")
    print(f"  乘法    {num1} × {num2}  = {mul_result}")

    if div_result is not None:   # 正确: 用 is not None 而非 != None
        print(f"  浮点除  {num1} / {num2}  = {div_result:.6f}")
        print(f"  整除    {num1} // {num2} = {floor_result}")
        print(f"  取余    {num1} % {num2}  = {mod_result}")
    else:
        print("  ⚠️  除数为零, 跳过除法运算。")

    print(f"  幂运算  {num1} ** {num2} = {power_result}")
    print(f"  组合式  ({num1}+{num2})*({num1}-{num2}) = {combined}")

    # 浮点数精度提示
    print("\n[浮点数精度提示]")
    raw = 0.1 + 0.2
    print(f"  0.1 + 0.2 的原始值 = {raw}")
    print(f"  0.1 + 0.2 == 0.3 ? {0.1 + 0.2 == 0.3}")
    print(f"  math.isclose(0.1+0.2, 0.3) = {math.isclose(raw, 0.3)}")

if __name__ == "__main__":
    main()
```

**运行示例: **

```
========================================
  简易计算器(支持两个数的运算)
========================================
请输入第一个数字: 7
请输入第二个数字: 2

  num1 = 7.0, 类型: <class 'float'>
  num2 = 2.0, 类型: <class 'float'>
----------------------------------------
  加法    7.0 + 2.0  = 9.0
  减法    7.0 - 2.0  = 5.0
  乘法    7.0 × 2.0  = 14.0
  浮点除  7.0 / 2.0  = 3.500000
  整除    7.0 // 2.0 = 3.0
  取余    7.0 % 2.0  = 1.0
  幂运算  7.0 ** 2.0 = 49.0
  组合式  (7.0+2.0)*(7.0-2.0) = 45.0

[浮点数精度提示]
  0.1 + 0.2 的原始值 = 0.30000000000000004
  0.1 + 0.2 == 0.3 ? False
  math.isclose(0.1+0.2, 0.3) = True
```

---

## 2.7 本章小结

| 知识点 | 核心结论 |
|--------|----------|
| 变量模型 | 变量是标签, 不是盒子；`b = a` 让两个标签指向同一对象 |
| `id()` | 返回对象内存地址, 是验证引用关系的利器 |
| 变量命名 | 强制规则 + PEP 8 `snake_case` + 生产环境只用英文 |
| 文件命名 | 绝不使用标准库同名文件名, 否则导致模块导入冲突 |
| `int` | 无限精度, 支持二/八/十六进制字面量 |
| `float` | IEEE 754 标准, 不可用 `==` 直接比较；用 `math.isclose()` |
| `str` | 单/双/三引号各有用途；`r""` 原始字符串；f-string 是首选格式化方式 |
| `None` | 单例对象, 检查时使用 `is None` |
| `/` vs `//` | `/` 永远返回 float；`//` 是地板除(向负无穷取整)|
| 短路求值 | `and`/`or` 在结果确定时提前停止计算 |
| 括号优先级 | 复杂表达式始终加括号；永远不要依赖默认优先级规则 |
| 类型转换 | `int()`, `float()`, `str()` 是类构造器, 不是普通函数 |

---

## 2.8 练习题

**练习 1(变量模型): ** 执行以下代码, 记录 `id()` 的输出, 并用"标签贴在对象上"的模型解释每一步发生了什么。
```python
a = 5
b = a
a = 10
print(a, b)      # 输出是什么？为什么 b 没有变？
print(id(a), id(b))
```

**练习 2(命名规范): ** 指出以下变量名中哪些不符合规范, 并说明原因, 然后给出修正版本: 
```python
2fast = True
UserName = "Alice"
_temp = 0
my-var = 5
totalPriceUSD = 100
```

**练习 3(浮点数): ** 不运行代码, 预测以下表达式的结果, 然后在 Python 中验证: 
```python
print(type(10 / 5))
print(type(10 // 5))
print(-9 // 2)
print(9 % -2)
```

**练习 4(运算符优先级): ** 为以下表达式添加括号, 使其意图清晰, 并验证添加括号前后结果一致: 
```python
result = 2 + 3 ** 2 * 4 - 1
is_valid = not x > 10 and y < 20 or z == 0
```

**练习 5(综合): ** 编写一个脚本(注意: 文件名不能是 `math.py`), 让用户输入一个圆的半径(字符串形式), 将其转换为 `float`, 计算并输出面积和周长, 结果保留两位小数。使用 `math.pi` 作为圆周率。

```python
import math

# 输入并立即转换
r = float(input("请输入半径: "))

# 计算
area = math.pi * r**2
circumference = 2 * math.pi * r

# 输出 (使用 f-string 格式化)
print(f"面积: {area:.2f}")
print(f"周长: {circumference:.2f}")
```

