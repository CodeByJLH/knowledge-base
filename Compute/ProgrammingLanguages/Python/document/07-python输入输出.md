# 第七章：输入与输出 (Input and Output)

> **本章导读**: 数据的流动是程序的灵魂。本章将带你掌握 Python 中数据"进出"程序的全部艺术——从优雅地格式化屏幕输出, 到安全地读写磁盘文件, 再到与世界互联互通的 JSON 数据交换格式。掌握这些技能, 你将能够编写出真正能处理真实世界数据的工程级程序。

---

## 7.1 格式化输出的艺术 (Fancy Output Formatting)

将数据以清晰、专业的方式呈现给用户, 是软件工程师不可或缺的基本功。Python 提供了多种格式化工具, 从最现代的 f-string 到历史悠久的 `%` 运算符, 各有其适用场景。

---

### 7.1.1 f-strings: 现代标准 (Python 3.6+)

f-string (格式化字符串字面量) 是目前最推荐的格式化方式。其语法简洁直观: 在字符串前加 `f` 或 `F`, 然后用花括号 `{}` 嵌入任意 Python 表达式。

**基础用法**

```python
# -*- coding: utf-8 -*-
# 基础 f-string 演示

name = "Alice"
age = 30
# 直接在字符串中嵌入变量, 无需任何转换函数
greeting = f"你好, {name}! 你今年 {age} 岁了。"
print(greeting)
# 输出: 你好, Alice! 你今年 30 岁了。

# 花括号内可以是任意表达式
print(f"三年后你将是 {age + 3} 岁。")
# 输出: 三年后你将是 33 岁。
```

**场景一: 财务报表——控制小数位数与千位分隔符**

在财务场景中, 数字的展示格式至关重要。冒号 `:` 后面跟的是格式规范 (Format Spec)。

```python
# -*- coding: utf-8 -*-
# 财务报表格式化演示
# 格式规范语法: {变量:填充字符对齐方式宽度.精度类型}

revenue = 1_234_567.891  # Python 支持用下划线分隔大数字, 提升可读性
tax_rate = 0.13
tax = revenue * tax_rate
net_profit = revenue - tax

print("=" * 45)
print(f"{'财务摘要报告':^43}")       # ^43 表示在宽度 43 内居中对齐
print("=" * 45)

# :.2f 表示保留 2 位小数的浮点数
# :>15,.2f 表示: 右对齐, 宽度 15, 千位逗号分隔符, 保留 2 位小数
print(f"{'营业收入:':<15} ¥{revenue:>15,.2f}")
print(f"{'税金 (13%):':<15} ¥{tax:>15,.2f}")
print(f"{'净利润:':<15} ¥{net_profit:>15,.2f}")
print("-" * 45)

# :.2% 将小数自动转换为百分比格式
print(f"{'利润率:':<15}  {net_profit / revenue:>14.2%}")
print("=" * 45)
```

输出效果:

```
=============================================
               财务摘要报告
=============================================
营业收入:           ¥  1,234,567.89
税金 (13%):         ¥    160,493.83
净利润:             ¥  1,074,074.08
---------------------------------------------
利润率:                          87.00%
=============================================
```

**场景二: 日期格式化**

```python
# -*- coding: utf-8 -*-
# 日期格式化演示
from datetime import datetime

now = datetime.now()

# 使用 strftime 格式符在 f-string 中格式化日期
# %Y: 四位年份, %m: 两位月份, %d: 两位日期
print(f"今天是: {now:%Y年%m月%d日}")
# 输出示例: 今天是: 2024年07月15日

# %H: 小时(24H), %M: 分钟, %S: 秒
print(f"当前时间: {now:%H:%M:%S}")
# 输出示例: 当前时间: 14:35:22

# 组合使用
print(f"完整时间戳: {now:%Y-%m-%d %H:%M:%S}")
# 输出示例: 完整时间戳: 2024-07-15 14:35:22
```

**进阶技巧: 调试语法糖 `f"{var=}"` (Python 3.8+)**

在调试代码时, 我们常常需要打印 "变量名 = 变量值" 这样的信息。`f"{var=}"` 语法糖让这件事变得极其便捷。

```python
# -*- coding: utf-8 -*-
# f-string 调试语法糖演示 (Python 3.8+)

def calculate_discount(price, discount_rate):
    """计算折扣后价格"""
    # 在变量名后加 = 号, f-string 会自动打印 "变量名=变量值"
    # 这在日志输出和调试时极其有用, 省去了手动拼写变量名的麻烦
    print(f"调试信息: {price=}, {discount_rate=}")

    discounted_price = price * (1 - discount_rate)
    # 也可以用于表达式
    print(f"调试信息: {price * (1 - discount_rate)=:.2f}")
    return discounted_price

result = calculate_discount(199.99, 0.15)
print(f"最终价格: {result:.2f}")

# 输出:
# 调试信息: price=199.99, discount_rate=0.15
# 调试信息: price * (1 - discount_rate)=169.99
# 最终价格: 169.99
```

> **性能说明**: f-string 比 `.format()` 和 `%` 运算符都要快。原因在于 f-string 在 Python 编译阶段就被处理成字节码中的高效操作, 而 `.format()` 是在运行时调用字符串方法进行解析的, `%` 运算符同样需要运行时解析格式字符串。因此在性能敏感的循环中, 优先使用 f-string。

---

### 7.1.2 `str.format()`: 灵活的占位符

`str.format()` 是 Python 3 早期的官方格式化方案, 至今仍广泛使用。它通过 `{}` 占位符接收 `.format()` 传入的参数。

```python
# -*- coding: utf-8 -*-
# str.format() 高级用法演示

# --- 基础用法: 按位置传参 ---
msg = "产品: {}, 数量: {}, 单价: {:.2f} 元".format("苹果", 5, 3.5)
print(msg)
# 输出: 产品: 苹果, 数量: 5, 单价: 3.50 元

# --- 通过名称访问关键字参数 ---
# 使用命名参数让模板更具可读性, 且参数顺序不再重要
template = "员工 {name} 本月工资为 {salary:,.2f} 元, 部门: {dept}"
print(template.format(name="张三", dept="研发部", salary=18500.0))
# 输出: 员工 张三 本月工资为 18,500.00 元, 部门: 研发部

# --- 通过索引访问列表元素 ---
coordinates = [116.39, 39.91]
# {0[0]} 表示第一个参数的第 0 个元素
print("北京坐标: 经度 {0[0]}, 纬度 {0[1]}".format(coordinates))
# 输出: 北京坐标: 经度 116.39, 纬度 39.91

# --- 通过键名访问字典 ---
product = {"name": "MacBook Pro", "price": 15999, "stock": 42}
# 将字典用 ** 解包后传入, 即可通过键名访问
print("商品: {name}, 价格: ¥{price:,}, 库存: {stock} 台".format(**product))
# 输出: 商品: MacBook Pro, 价格: ¥15,999, 库存: 42 台
```

---

### 7.1.3 手动对齐: `str.rjust()`, `str.ljust()`, `str.zfill()`

这三个方法提供了最底层的字符串对齐能力, 适合在不使用 f-string 格式规范的场景下构建规整的纯 ASCII 表格。

```python
# -*- coding: utf-8 -*-
# 手动对齐方法演示: 构建一个规整的 ASCII 乘法表局部

print("使用 str.rjust() 手动构建乘法表")
print("-" * 35)

# rjust(width): 右对齐, 左侧用空格填充至 width 个字符
# ljust(width): 左对齐, 右侧用空格填充至 width 个字符
# zfill(width): 右对齐, 左侧用 '0' 填充 (常用于订单号、编号等)

for i in range(1, 6):
    row = ""
    for j in range(1, 6):
        # 每个乘积结果右对齐, 占 4 个字符宽度
        row += str(i * j).rjust(4)
    print(row)

print()

# zfill 场景: 生成固定位数的订单编号
order_ids = [1, 42, 999, 10000]
print("订单编号 (zfill 补零):")
for oid in order_ids:
    # zfill(6) 确保编号始终是 6 位, 不足补 0
    print(f"  ORDER-{str(oid).zfill(6)}")

print()

# --- 与 f-string 对齐方式的灵活性对比 ---
# f-string 格式: {变量:填充字符对齐符号宽度}
# > 右对齐, < 左对齐, ^ 居中对齐
# f-string 更灵活, 可以指定任意填充字符
title = "销售报告"
# f-string 可以用 * 号填充居中
print(f"{title:*^30}")  # 输出: *************销售报告*************

# str.center() 也能做到居中, 但 f-string 更简洁
print(title.center(30, "*"))  # 效果相同
```

输出效果:

```
使用 str.rjust() 手动构建乘法表
-----------------------------------
   1   2   3   4   5
   2   4   6   8  10
   3   6   9  12  15
   4   8  12  16  20
   5  10  15  20  25

订单编号 (zfill 补零):
  ORDER-000001
  ORDER-000042
  ORDER-000999
  ORDER-010000
```

> **选择建议**: 在现代 Python 代码中, 应优先使用 f-string 进行对齐操作 (如 `f"{val:>10}"`), 因为它更简洁且无需调用方法。`rjust/ljust/zfill` 在需要对已有字符串变量进行动态对齐时, 或者在 Python 3.5 及以下版本中仍有价值。

---

### 7.1.4 旧式格式化 `%` — 遗留语法 ⚠️

`%` 格式化运算符是 Python 从 C 语言继承而来的最古老格式化方式。

> **⚠️ 遗留语法警告**: `%` 格式化已被视为"遗留语法 (Legacy Syntax)"。**强烈建议**在新代码中使用 f-string 代替。仅在维护 Python 2 遗留代码库时使用此语法。

```python
# -*- coding: utf-8 -*-
# % 格式化 — 仅作了解, 维护旧代码时使用

name = "Bob"
score = 95.678

# %s: 字符串, %d: 整数, %f: 浮点数, %.2f: 保留 2 位小数的浮点数
print("姓名: %s, 得分: %.2f" % (name, score))
# 输出: 姓名: Bob, 得分: 95.68

# 字典方式传参
data = {"city": "上海", "pop": 24_870_895}
print("城市: %(city)s, 人口: %(pop)d" % data)
# 输出: 城市: 上海, 人口: 24870895

# 等价的现代 f-string 写法 (推荐):
print(f"姓名: {name}, 得分: {score:.2f}")
print(f"城市: {data['city']}, 人口: {data['pop']:,}")
```

---

## 7.2 文件读写与工程实践 (Reading and Writing Files)

程序的数据往往需要持久化存储——保存到磁盘, 供下次启动时重新读取。Python 提供了强大而安全的文件 I/O 体系。

---

### 7.2.1 `open()` 函数深度解析

`open()` 是文件操作的核心入口, 其完整签名为:

```python
open(file, mode='r', buffering=-1, encoding=None, errors=None, newline=None, closefd=True, opener=None)
```

**文件模式 (mode) 详细对比**

| 模式 | 全称 | 行为 | 文件不存在时 | 文件已存在时 |
|------|------|------|-------------|-------------|
| `'r'` | 只读 | 仅读取 | **报错** | 从头读取 |
| `'w'` | 写入 | 仅写入 | 创建新文件 | **⚠️ 立即清空内容** |
| `'a'` | 追加 | 仅写入 | 创建新文件 | 在末尾追加 |
| `'x'` | 独占创建 | 仅写入 | 创建新文件 | **报错** |
| `'r+'` | 读写 | 读和写 | **报错** | 从头覆盖 (不清空) |
| `'w+'` | 读写 | 读和写 | 创建新文件 | **⚠️ 立即清空内容** |
| `'a+'` | 读追加 | 读和写 | 创建新文件 | 读取全部, 末尾追加 |
| `'b'` | 二进制 | 附加在以上模式后 (如 `'rb'`, `'wb'`) | — | 以字节方式读写 |

> **⚠️ 高危操作警告**: 以 `'w'` 或 `'w+'` 模式打开一个**已存在的文件**时, Python 会**立即、不可逆地清空该文件的全部内容**, 甚至在你写入任何数据之前就已经发生! 在生产环境中, 覆盖重要文件前务必进行备份或使用 `'x'` 模式防止意外覆盖。

**编码防坑: `encoding='utf-8'` 的不可替代性**

```python
# -*- coding: utf-8 -*-
# 编码问题复现与解决方案演示

# --- 问题场景 ---
# 在 Windows 系统上, 默认编码通常是 'gbk' 或 'cp936'
# 在 macOS/Linux 上, 默认编码是 'utf-8'
# 如果不指定 encoding, 同一份代码在不同操作系统上行为不一致!

import sys
print(f"当前系统默认编码: {sys.getdefaultencoding()}")
print(f"当前文件系统编码: {sys.getfilesystemencoding()}")

# --- 正确做法: 始终显式指定 encoding='utf-8' ---
# 这样无论代码在 Windows、macOS 还是 Linux 上运行, 行为都完全一致
with open("demo_utf8.txt", "w", encoding="utf-8") as f:
    f.write("你好, 世界! Hello, World! 日本語テスト\n")
    f.write("这份文件使用 UTF-8 编码, 在所有平台上都能正确读写中文。\n")

# 读取时同样指定 encoding='utf-8'
with open("demo_utf8.txt", "r", encoding="utf-8") as f:
    content = f.read()
    print(content)

# --- 如果你 "忘记" 指定编码, 在 Windows 上可能会报错: ---
# UnicodeDecodeError: 'gbk' codec can't decode byte 0xXX
# 或者读出一堆乱码: ä½ å¥½, ä¸–ç•Œ!
```

**错误处理: 用 `try-except` 守护文件操作**

健壮的程序必须能优雅地处理文件操作中可能出现的各种异常。

```python
# -*- coding: utf-8 -*-
# 文件操作异常处理完整演示

import os

def safe_read_file(filepath):
    """
    安全地读取文件内容。
    使用 try-except 捕获文件操作中最常见的三类异常:
    - FileNotFoundError: 文件路径不存在
    - PermissionError:   程序没有权限读取该文件
    - UnicodeDecodeError: 文件编码与指定编码不匹配
    """
    try:
        # 尝试以 utf-8 编码打开文件
        with open(filepath, "r", encoding="utf-8") as f:
            content = f.read()
            print(f"[成功] 读取文件: {filepath}, 共 {len(content)} 个字符。")
            return content

    except FileNotFoundError:
        # 文件或目录不存在时触发
        print(f"[错误] 文件不存在: '{filepath}'")
        print("  请检查文件路径是否正确, 或文件是否已被移动/删除。")
        return None

    except PermissionError:
        # 文件被其他程序占用, 或当前用户无读取权限时触发
        print(f"[错误] 无权限读取文件: '{filepath}'")
        print("  请检查文件权限设置, 或关闭占用该文件的其他程序。")
        return None

    except UnicodeDecodeError as e:
        # 文件编码与 utf-8 不匹配时触发
        print(f"[错误] 编码解析失败: {e}")
        print("  该文件可能不是 UTF-8 编码, 请尝试 'gbk' 或 'latin-1'。")
        return None

def safe_write_file(filepath, content, mode="w"):
    """
    安全地写入文件内容。
    mode 默认为 'w' (覆盖写入), 可传入 'a' 进行追加写入。
    """
    try:
        with open(filepath, mode, encoding="utf-8") as f:
            f.write(content)
            print(f"[成功] 已写入文件: {filepath}")
    except PermissionError:
        print(f"[错误] 无权限写入文件: '{filepath}'")
        print("  该文件可能是只读文件, 或所在目录没有写入权限。")
    except OSError as e:
        # OSError 是 PermissionError 和 FileNotFoundError 的父类
        # 捕获其他磁盘错误, 如磁盘空间不足 (errno.ENOSPC)
        print(f"[错误] 写入失败 (系统错误): {e}")

# 测试调用
safe_read_file("一个不存在的文件.txt")
safe_write_file("output_test.txt", "这是一段测试内容。\n")
safe_read_file("output_test.txt")
```

---

### 7.2.2 上下文管理器: `with` 语句的深层原理

`with` 语句是 Python 中处理资源管理的"语法糖"。它的背后是**上下文管理协议**: 任何实现了 `__enter__` 和 `__exit__` 方法的对象都可以用 `with` 语句管理。

```python
# -*- coding: utf-8 -*-
# with 语句原理深度解析

# ============================================================
# 【不使用 with】的危险写法——资源泄露风险演示
# ============================================================
f = None
try:
    f = open("test.txt", "w", encoding="utf-8")
    f.write("手动管理文件对象\n")
    # 假设这里发生了某个异常...
    # raise ValueError("模拟一个程序错误")
    # 如果上面这行被取消注释, f.close() 将永远不会被调用!
    # 文件句柄将一直占用系统资源, 直到程序退出 (或者更糟, 导致数据丢失)
finally:
    # 必须在 finally 块中手动关闭, 以保证即使出错也能关闭
    # 这正是 with 语句所自动处理的
    if f:
        f.close()
        print("文件已手动关闭 (try-finally 写法, 繁琐)")

# ============================================================
# 【使用 with】的优雅写法——自动资源管理
# ============================================================
# with 语句在进入代码块时调用文件对象的 __enter__ 方法
# 在退出代码块时 (无论是正常退出还是因异常退出), 自动调用 __exit__ 方法
# __exit__ 方法内部会调用 f.close(), 确保文件被安全关闭
with open("test.txt", "w", encoding="utf-8") as f:
    # --- with 块的作用域从这里开始 ---
    # 变量 f 在此作用域内有效
    f.write("使用 with 语句管理文件\n")
    f.write("即使此处发生异常, 文件也会被自动、安全地关闭!\n")
    # --- with 块结束, __exit__ 被自动调用, 文件安全关闭 ---

# with 块结束后, f 仍然存在于外部作用域, 但已经关闭
# 尝试在 with 块外使用 f 将引发 ValueError: I/O operation on closed file.
print(f"with 块结束后, f.closed = {f.closed}")  # 输出: True

# 同时打开多个文件 (Python 3 支持在一个 with 语句中管理多个上下文)
# 常见于文件格式转换场景: 读取一个文件, 写入另一个文件
with open("input.txt", "w", encoding="utf-8") as src, \
     open("output.txt", "w", encoding="utf-8") as dst:
    src.write("原始数据\n")
    dst.write("处理后的数据\n")
    # 两个文件都会在 with 块结束时被自动关闭
print("两个文件已同时关闭。")
```

---

### 7.2.3 文件对象方法实战

**核心读取方法对比**

```python
# -*- coding: utf-8 -*-
# 文件读取方法完整演示

# 首先创建一个用于演示的测试文件
with open("sample.txt", "w", encoding="utf-8") as f:
    f.write("第一行: Python 入门\n")
    f.write("第二行: 文件读写\n")
    f.write("第三行: 数据处理\n")
    f.write("第四行: JSON 模块\n")
    f.write("第五行: 课后练习\n")

print("=" * 40)

# --- 方法一: .read() ---
# 一次性读取文件的全部内容到一个字符串
# 优点: 简单方便
# 缺点: 对于超大文件 (GB 级), 会将整个文件加载到内存, 可能导致内存溢出!
with open("sample.txt", "r", encoding="utf-8") as f:
    full_content = f.read()   # 读取全部内容
    print("【.read() 输出】")
    print(full_content)

print("=" * 40)

# --- 方法二: .readline() ---
# 每次调用读取一行 (包含行尾的 \n 换行符)
# 适合需要逐行处理且需要手动控制读取节奏的场景
with open("sample.txt", "r", encoding="utf-8") as f:
    print("【.readline() 输出 (前两行)】")
    line1 = f.readline()
    print(repr(line1))        # repr() 可以显示字符串中的转义字符, 如 \n
    line2 = f.readline()
    print(repr(line2))

print("=" * 40)

# --- 方法三: .readlines() ---
# 读取全部内容, 返回一个列表, 每个元素是一行 (含 \n)
# 优点: 可以用列表索引直接访问任意行
# 缺点: 同 .read(), 会将全部内容加载到内存
with open("sample.txt", "r", encoding="utf-8") as f:
    all_lines = f.readlines()
    print(f"【.readlines() 输出】共 {len(all_lines)} 行")
    print(all_lines)

print("=" * 40)
```

**处理 GB 级超大文件: 迭代器方案**

```python
# -*- coding: utf-8 -*-
# 超大文件处理方案——使用迭代器逐行读取
#
# 核心原理: 直接对文件对象 f 使用 for 循环时,
# Python 内部使用迭代器协议, 每次只从磁盘读取一行到内存缓冲区。
# 这意味着无论文件有多大 (1GB, 10GB, 100GB),
# 程序的内存占用都只与单行数据的大小有关, 而非整个文件大小。
# 这是处理日志文件、大型 CSV 数据集的标准工程实践。

import os

# 创建一个模拟的"大文件" (演示用)
with open("large_file.log", "w", encoding="utf-8") as f:
    for i in range(1, 100001):
        f.write(f"2024-07-15 10:{i % 60:02d}:00 [INFO] 处理第 {i} 条记录, 状态: 成功\n")

file_size_mb = os.path.getsize("large_file.log") / (1024 * 1024)
print(f"模拟日志文件大小: {file_size_mb:.2f} MB")

# --- 内存高效的逐行处理 ---
error_count = 0
# 关键: "for line in f:" 使用迭代器, 一次只加载一行到内存
with open("large_file.log", "r", encoding="utf-8") as f:
    for line_num, line in enumerate(f, start=1):
        # strip() 去除行首行尾的空白字符和换行符
        line = line.strip()

        # 只处理包含特定关键词的行, 其余行处理后立即被垃圾回收
        if "[ERROR]" in line:
            error_count += 1

        # 每处理 10000 行输出一次进度 (在真实场景中很有用)
        if line_num % 10000 == 0:
            print(f"  已处理 {line_num:,} 行...")

print(f"处理完毕! 共扫描 {line_num:,} 行, 发现 {error_count} 条错误日志。")
```

**文件指针: `.tell()` 与 `.seek()` 的随机访问**

> **形象比喻**: 将文件想象成一盘磁带, 文件指针就像录音机上的磁头——它标记着"当前读写位置"。`tell()` 是询问磁头现在停在磁带的哪个位置 (返回字节偏移量), 而 `seek()` 则是命令磁头跳转到磁带的指定位置, 实现随机访问, 不必从头播放到目标位置。

```python
# -*- coding: utf-8 -*-
# .tell() 和 .seek() 随机访问演示
# 这在需要多次读取同一文件特定部分时非常有用

with open("sample.txt", "r", encoding="utf-8") as f:

    # tell() 返回当前文件指针位置 (距文件开头的字节数)
    pos_start = f.tell()
    print(f"初始位置 (字节): {pos_start}")   # 输出: 0

    # 读取第一行, 指针自动移动到第一行末尾
    first_line = f.readline()
    print(f"读取第一行: '{first_line.strip()}'")

    pos_after_line1 = f.tell()
    print(f"读完第一行后的位置 (字节): {pos_after_line1}")

    # 继续读取第二行
    second_line = f.readline()
    print(f"读取第二行: '{second_line.strip()}'")

    # --- seek() 跳转演示 ---
    # seek(offset, whence) 有三种模式:
    # seek(n, 0) 或 seek(n): 从文件开头 (磁带起点) 向后跳 n 个字节
    # seek(n, 1):              从当前位置向后跳 n 个字节
    # seek(n, 2):              从文件末尾向前跳 n 个字节 (n 通常为负数或 0)

    print("\n--- 使用 seek() 跳回第一行 ---")
    # 跳回到文件起点
    f.seek(0)
    print(f"seek(0) 后的位置: {f.tell()}")   # 输出: 0

    # 重新读取第一行, 验证 seek() 确实将"磁头"移回了起点
    re_first_line = f.readline()
    print(f"重新读取第一行: '{re_first_line.strip()}'")

    # 跳到第一行结束的位置 (相当于直接从第二行开始读)
    f.seek(pos_after_line1)
    target_line = f.readline()
    print(f"从位置 {pos_after_line1} 开始读取: '{target_line.strip()}'")

    # seek(0, 2): 将磁头移到磁带末尾
    f.seek(0, 2)
    file_size_bytes = f.tell()
    print(f"\n文件总大小: {file_size_bytes} 字节")
```

---

### 7.2.4 跨平台路径管理: `pathlib.Path`

在旧式 Python 代码中, 路径通常用字符串表示: `"data/input/" + "file.txt"`。这种方式在 Windows (`\`) 和 Unix/macOS (`/`) 之间存在兼容性问题。`pathlib` 模块 (Python 3.4+) 彻底解决了这个问题。

```python
# -*- coding: utf-8 -*-
# pathlib.Path 跨平台路径管理演示
# pathlib 是处理文件系统路径的现代标准

from pathlib import Path

# ============================================================
# 语法糖: 用 / 运算符拼接路径, 替代繁琐的字符串拼接
# ============================================================
# 旧式写法 (不推荐, 存在跨平台问题):
# import os
# old_path = os.path.join("data", "config", "settings.json")

# 现代 pathlib 写法:
base_dir = Path(".")          # 当前目录
data_dir = base_dir / "data"  # 使用 / 运算符拼接路径 (自动处理 / 和 \ 的差异)
config_file = data_dir / "config" / "settings.json"

print(f"构建的路径: {config_file}")
# 在 Windows 上输出: data\config\settings.json
# 在 Unix 上输出:    data/config/settings.json

# ============================================================
# 场景一: 判断文件或目录是否存在
# ============================================================
print(f"\n'{config_file}' 是否存在: {config_file.exists()}")
print(f"'{data_dir}' 是目录吗: {data_dir.is_dir()}")
print(f"'{config_file}' 是文件吗: {config_file.is_file()}")

# ============================================================
# 场景二: 创建目录、写入和读取文件
# ============================================================
# mkdir(parents=True, exist_ok=True): 递归创建所有父目录, 且目录已存在时不报错
(base_dir / "output" / "reports").mkdir(parents=True, exist_ok=True)

output_file = base_dir / "output" / "reports" / "summary.txt"
# Path 对象可以直接用于 open() 函数
with open(output_file, "w", encoding="utf-8") as f:
    f.write("这是 pathlib 生成路径的测试文件。\n")

print(f"\n文件已写入: {output_file.resolve()}")  # resolve() 返回绝对路径

# ============================================================
# 场景三: 列出目录下所有特定类型的文件
# ============================================================
# 创建一些测试 JSON 文件用于演示
json_dir = base_dir / "json_demo"
json_dir.mkdir(exist_ok=True)
for i in range(1, 4):
    (json_dir / f"config_{i}.json").write_text(f'{{"id": {i}}}', encoding="utf-8")
(json_dir / "readme.txt").write_text("这不是 JSON 文件", encoding="utf-8")

# glob("*.json"): 列出目录下所有 .json 文件 (仅当前目录)
# rglob("*.json"): 递归列出所有子目录中的 .json 文件
print(f"\n'{json_dir}' 目录下的所有 .json 文件:")
json_files = list(json_dir.glob("*.json"))
for jf in sorted(json_files):
    # .name 属性获取纯文件名 (不含目录)
    # .stem 属性获取不含扩展名的文件名
    # .suffix 属性获取扩展名 (如 '.json')
    print(f"  - {jf.name} (大小: {jf.stat().st_size} 字节)")

print(f"\n共找到 {len(json_files)} 个 JSON 文件。")

# ============================================================
# Path 对象的其他常用属性
# ============================================================
p = Path("/home/user/projects/myapp/data/config.json")
print(f"\n路径分析:")
print(f"  完整路径:  {p}")
print(f"  父目录:    {p.parent}")
print(f"  文件名:    {p.name}")
print(f"  文件主干:  {p.stem}")
print(f"  扩展名:    {p.suffix}")
print(f"  各部分:    {p.parts}")
```

---

## 7.3 结构化数据处理: JSON 模块

JSON (JavaScript Object Notation) 是互联网时代最通用的数据交换格式, 几乎所有 Web API 都使用它传输数据。Python 的内置 `json` 模块让你可以轻松地在 Python 对象和 JSON 字符串之间进行转换。

---

### 7.3.1 核心概念: 序列化与反序列化

- **序列化 (Serialization)**: 将 Python 对象 → JSON 格式 (字符串或文件)。就像把一个复杂的乐高模型拍成照片。
- **反序列化 (Deserialization)**: 将 JSON 格式 → Python 对象。就像根据照片重新搭建乐高模型。

**Python 类型与 JSON 类型的对应关系**

| Python 类型 | JSON 类型 | 示例 |
|------------|----------|------|
| `dict` | object | `{"key": "value"}` |
| `list`, `tuple` | array | `[1, 2, 3]` |
| `str` | string | `"hello"` |
| `int`, `float` | number | `42`, `3.14` |
| `True` / `False` | `true` / `false` | — |
| `None` | `null` | — |

> **安全警告**: 永远不要用 `eval()` 解析来自外部的数据 (如用户输入、网络接口返回值)! `eval()` 会执行字符串中的任意 Python 代码, 这是一个严重的安全漏洞, 攻击者可以借此在你的服务器上执行恶意命令。**使用 `json.loads()` 代替**, 它只能解析标准 JSON 格式, 不会执行任何代码。

---

### 7.3.2 核心函数: `dump/load` vs `dumps/loads`

这四个函数是 json 模块的核心。记忆要点: **有 `s` 的处理字符串 (String), 没有 `s` 的处理文件 (File)**。

```python
# -*- coding: utf-8 -*-
# json 模块核心函数完整演示

import json

# ============================================================
# dumps / loads: 处理字符串 (String)
# 场景: Web API 数据传输、在内存中处理 JSON 数据
# ============================================================

# --- json.dumps(): Python 对象 → JSON 字符串 ---
python_data = {
    "name": "李明",
    "age": 28,
    "is_vip": True,
    "scores": [98, 85, 92],
    "address": None    # None 会被序列化为 null
}

# 基础序列化
json_string = json.dumps(python_data)
print("【基础序列化】")
print(json_string)
print(f"类型: {type(json_string)}")  # <class 'str'>

# 美化输出: indent=4 添加缩进让 JSON 可读, ensure_ascii=False 正确显示中文
# ensure_ascii=True (默认) 会将中文编码为 \uXXXX 形式, 中文变成乱码
# ensure_ascii=False 则保留 Unicode 字符原样输出, 中文正常显示
json_pretty = json.dumps(python_data, indent=4, ensure_ascii=False)
print("\n【美化输出 (indent=4, ensure_ascii=False)】")
print(json_pretty)

# 对比: ensure_ascii=True 时中文的样子 (默认行为, 不推荐在中文项目中使用)
json_ascii = json.dumps(python_data, indent=4, ensure_ascii=True)
print("\n【ensure_ascii=True 时中文变成转义序列】")
print(json_ascii[:80] + "...")  # 只显示前 80 个字符作为对比

print("\n" + "=" * 50)

# --- json.loads(): JSON 字符串 → Python 对象 ---
json_from_api = '{"user_id": 1001, "username": "zhang_san", "active": true, "balance": 500.50}'

# 安全地将 JSON 字符串解析为 Python 字典
# ⚠️ 永远不要用 eval() 代替 json.loads()! 那是严重的安全漏洞!
parsed_data = json.loads(json_from_api)
print("【反序列化 JSON 字符串】")
print(f"类型: {type(parsed_data)}")       # <class 'dict'>
print(f"用户名: {parsed_data['username']}")
print(f"余额: {parsed_data['balance']:.2f} 元")
# 注意: JSON 的 true 自动转换为 Python 的 True
print(f"账户激活: {parsed_data['active']}, 类型: {type(parsed_data['active'])}")

print("\n" + "=" * 50)

# ============================================================
# dump / load: 处理文件 (File)
# 场景: 保存配置文件、持久化存储应用数据
# ============================================================

# --- 场景: 将复杂的嵌套字典保存为 .json 配置文件 ---
app_config = {
    "app_name": "数据分析平台",
    "version": "2.1.0",
    "database": {
        "host": "localhost",
        "port": 5432,
        "name": "analytics_db",
        "pool_size": 10
    },
    "logging": {
        "level": "INFO",
        "file": "logs/app.log",
        "max_size_mb": 100
    },
    "features": {
        "dark_mode": True,
        "auto_backup": True,
        "backup_interval_hours": 24
    }
}

config_path = "app_config.json"

# json.dump(): 将 Python 对象直接序列化写入文件对象
# 参数说明:
#   indent=4:            每层缩进 4 个空格, 使 JSON 文件人类可读
#   ensure_ascii=False:  正确保存中文字符, 不转义为 \uXXXX
#   sort_keys=True:      按字母顺序排列键名, 使配置文件更规整
with open(config_path, "w", encoding="utf-8") as f:
    json.dump(app_config, f, indent=4, ensure_ascii=False, sort_keys=True)

print(f"【配置文件已保存至 '{config_path}'】")

# --- 程序启动时重新读取配置文件 ---
# json.load(): 从文件对象直接反序列化为 Python 对象
with open(config_path, "r", encoding="utf-8") as f:
    loaded_config = json.load(f)    # 整个 JSON 文件被解析为 Python 字典

print("\n【程序重启后读取配置文件】")
print(f"应用名称: {loaded_config['app_name']}")
print(f"版本号:   {loaded_config['version']}")
print(f"数据库地址: {loaded_config['database']['host']}:{loaded_config['database']['port']}")
print(f"日志级别: {loaded_config['logging']['level']}")
print(f"夜间模式: {'已开启' if loaded_config['features']['dark_mode'] else '已关闭'}")

# 打印生成的 JSON 文件内容 (验证格式正确)
print(f"\n【'{config_path}' 文件内容预览】")
with open(config_path, "r", encoding="utf-8") as f:
    print(f.read())
```

---

## 7.4 课后练习题与参考答案

---

### 练习 1: f-string 格式化薪资单

**题目**: 编写一个 Python 程序, 使用 f-string 打印一份格式规整的员工薪资单。薪资单应包含: 员工姓名、基本工资、绩效奖金、税金 (税率 20%)、实发工资。所有金额保留 2 位小数并使用千位分隔符, 薪资单整体宽度对齐美观。

**参考答案**:

```python
# -*- coding: utf-8 -*-
# 练习 1 参考答案: 使用 f-string 打印格式化薪资单
# 知识点: f-string 格式规范 (:.2f, :,, :<, :>, :^), 字符串对齐

def print_payslip(name, base_salary, performance_bonus):
    """
    打印格式化薪资单。
    参数:
        name (str):                员工姓名
        base_salary (float):       基本工资 (元)
        performance_bonus (float): 绩效奖金 (元)
    """
    # --- 计算各项数值 ---
    TAX_RATE = 0.20                            # 税率常量, 20%
    gross_salary = base_salary + performance_bonus  # 税前总工资
    tax = gross_salary * TAX_RATE              # 税金
    net_salary = gross_salary - tax            # 实发工资 (税后)

    # --- 定义薪资单宽度常量 ---
    TOTAL_WIDTH = 48         # 薪资单总宽度 (字符数)
    LABEL_WIDTH = 15         # 左侧标签列宽度
    VALUE_WIDTH = 18         # 右侧数值列宽度

    # --- 打印薪资单 ---
    # 边框使用 = 号填充, 标题居中
    print(f"\n{'=' * TOTAL_WIDTH}")
    print(f"{'员 工 薪 资 单':^{TOTAL_WIDTH - 4}}")    # 标题在 TOTAL_WIDTH-4 的宽度内居中
    print(f"{'=' * TOTAL_WIDTH}")

    # 每一行: 标签左对齐 + 数值右对齐 + 千位分隔符 + 2 位小数
    # f"{'标签':<LABEL_WIDTH}" 表示标签在 LABEL_WIDTH 宽度内左对齐
    # f"¥{数值:>{VALUE_WIDTH},.2f}" 表示数值在 VALUE_WIDTH 宽度内右对齐, 千位逗号, 2 位小数
    print(f"  {'员工姓名:':<{LABEL_WIDTH}} {name:>{VALUE_WIDTH}}")
    print(f"  {'基本工资:':<{LABEL_WIDTH}} ¥{base_salary:>{VALUE_WIDTH - 1},.2f}")
    print(f"  {'绩效奖金:':<{LABEL_WIDTH}} ¥{performance_bonus:>{VALUE_WIDTH - 1},.2f}")
    print(f"  {'-' * (TOTAL_WIDTH - 4)}")
    print(f"  {'税前合计:':<{LABEL_WIDTH}} ¥{gross_salary:>{VALUE_WIDTH - 1},.2f}")

    # 税率用百分比格式 :.2% 展示
    print(f"  {'税金 (税率:':<{LABEL_WIDTH - 4}}{TAX_RATE:.0%}): ¥{tax:>{VALUE_WIDTH - 5},.2f}")
    print(f"  {'=' * (TOTAL_WIDTH - 4)}")

    # 实发工资突出显示
    print(f"  {'★ 实发工资:':<{LABEL_WIDTH}} ¥{net_salary:>{VALUE_WIDTH - 1},.2f}")
    print(f"{'=' * TOTAL_WIDTH}\n")


# --- 测试调用 ---
print_payslip("张伟", 15000.00, 3500.00)
print_payslip("李婷婷", 28000.00, 12000.00)
print_payslip("王博", 8500.50, 500.00)
```

**预期输出**:

```
================================================
              员 工 薪 资 单
================================================
  员工姓名:                   张伟
  基本工资:          ¥     15,000.00
  绩效奖金:          ¥      3,500.00
  --------------------------------------------
  税前合计:          ¥     18,500.00
  税金 (税率:20%):   ¥      3,700.00
  ============================================
  ★ 实发工资:        ¥     14,800.00
================================================
```

---

### 练习 2: 词频统计器

**题目**: 编写一个 Python 脚本, 读取一个文本文件, 统计其中每个单词出现的频率, 并将出现次数最多的 10 个单词及其频率保存到一个新的文本文件中。要求:
- 统计时忽略大小写 (将 "Hello" 和 "hello" 视为同一个词)
- 忽略标点符号
- 结果按出现次数从高到低排序

**参考答案**:

```python
# -*- coding: utf-8 -*-
# 练习 2 参考答案: 词频统计器
# 知识点: 文件读写 (with 语句), 字符串处理, collections.Counter, f-string 格式化输出

import re                          # 正则表达式模块, 用于去除标点符号
from collections import Counter    # Counter 是专为计数设计的字典子类
from pathlib import Path            # 跨平台路径管理

def create_sample_text():
    """创建一个用于测试的示例文本文件"""
    # 这里用英文示例, 因为中文词频统计需要分词库
    sample_text = """
    Python is a versatile programming language. Python is easy to learn.
    Python is widely used in data science, web development, and automation.
    Many developers love Python because Python code is readable and clean.
    Python has a large community and many useful libraries.
    Learning Python is a great investment for any developer.
    Data science with Python is becoming more and more popular.
    Python Python Python - everyone loves Python!
    The Python community is friendly and helpful to new developers.
    Programming in Python is fun and rewarding for developers.
    """
    with open("sample_text.txt", "w", encoding="utf-8") as f:
        f.write(sample_text)
    print("示例文本文件 'sample_text.txt' 已创建。")

def count_word_frequency(input_filepath, output_filepath, top_n=10):
    """
    统计文本文件中的词频并保存结果。

    参数:
        input_filepath (str):  输入文本文件路径
        output_filepath (str): 输出结果文件路径
        top_n (int):           输出频率最高的前 N 个词, 默认 10
    """
    input_path = Path(input_filepath)

    # --- 步骤 1: 安全读取输入文件 ---
    # 使用 try-except 处理文件不存在和权限错误
    try:
        with open(input_path, "r", encoding="utf-8") as f:
            # 使用迭代器逐行读取, 内存高效
            # 即使文件很大, 内存占用也只与单行大小有关
            raw_text = f.read()
    except FileNotFoundError:
        print(f"[错误] 文件未找到: '{input_filepath}'")
        return
    except PermissionError:
        print(f"[错误] 无权限读取: '{input_filepath}'")
        return

    # --- 步骤 2: 文本预处理 ---
    # 统一转为小写, 消除大小写差异 (Hello 和 hello 算同一个词)
    text_lower = raw_text.lower()

    # 使用正则表达式将所有非字母字符替换为空格
    # [^a-z\s] 匹配: 不是小写字母 (a-z) 且不是空白字符 (\s) 的所有字符
    text_clean = re.sub(r"[^a-z\s]", " ", text_lower)

    # split() 按空白字符分割, 自动处理多余的空格和换行
    words = text_clean.split()

    # 过滤掉常见的无意义停用词 (stop words)
    stop_words = {"a", "an", "the", "is", "in", "and", "to", "for",
                  "of", "with", "are", "be", "it", "at", "by", "as"}
    filtered_words = [w for w in words if w not in stop_words and len(w) > 1]

    # --- 步骤 3: 统计词频 ---
    # Counter 会自动统计每个元素的出现次数
    word_counter = Counter(filtered_words)
    top_words = word_counter.most_common(top_n)   # 返回频率最高的前 N 个 (词, 次数) 元组

    total_words = len(filtered_words)
    unique_words = len(word_counter)

    # --- 步骤 4: 将结果保存到输出文件 ---
    # 使用 'w' 模式写入 (注意: 如果文件已存在, 内容会被清空并重写)
    output_path = Path(output_filepath)
    try:
        with open(output_path, "w", encoding="utf-8") as f:
            # 写入文件头信息
            f.write(f"词频统计报告\n")
            f.write(f"来源文件: {input_filepath}\n")
            f.write(f"有效单词总数: {total_words:,}\n")
            f.write(f"不重复词汇数: {unique_words:,}\n")
            f.write(f"统计最高频词: Top {top_n}\n")
            f.write("=" * 40 + "\n")
            f.write(f"{'排名':<6} {'单词':<20} {'次数':<8} {'占比'}\n")
            f.write("-" * 40 + "\n")

            # 将每个词的统计结果写入文件
            for rank, (word, count) in enumerate(top_words, start=1):
                # 计算该词占有效词汇总数的百分比
                percentage = count / total_words * 100
                # f-string 格式: 排名右对齐, 单词左对齐, 次数右对齐, 百分比保留 2 位小数
                f.write(f"{rank:<6} {word:<20} {count:<8} {percentage:.2f}%\n")

        print(f"\n[成功] 词频统计完成!")
        print(f"  有效词汇: {total_words:,} 个, 不重复词汇: {unique_words:,} 个")
        print(f"  结果已保存至: '{output_filepath}'")

    except PermissionError:
        print(f"[错误] 无权限写入: '{output_filepath}'")
        return

    # 同时在控制台预览结果
    print(f"\n  --- Top {top_n} 高频词预览 ---")
    for rank, (word, count) in enumerate(top_words[:5], start=1):
        print(f"  {rank}. '{word}': {count} 次")

# --- 主程序入口 ---
create_sample_text()
count_word_frequency("sample_text.txt", "word_frequency_result.txt", top_n=10)
```

---

### 练习 3: 联系人管理器 (JSON 持久化)

**题目**: 利用 JSON 模块实现一个简单的命令行"联系人管理"程序, 要求支持: 添加联系人、查看所有联系人、按姓名搜索、删除联系人, 并将联系人数据持久化保存到 JSON 文件中 (程序重启后数据不丢失)。

**参考答案**:

```python
# -*- coding: utf-8 -*-
# 练习 3 参考答案: 基于 JSON 持久化的联系人管理器
# 知识点: json.dump/load (文件读写), pathlib.Path, 异常处理, f-string 格式化

import json
from pathlib import Path

# --- 全局配置 ---
# 联系人数据文件路径, 使用 pathlib.Path 确保跨平台兼容
CONTACTS_FILE = Path("contacts.json")


# ============================================================
# 数据持久化: 读取与保存
# ============================================================

def load_contacts():
    """
    从 JSON 文件加载联系人数据。
    如果文件不存在 (首次运行), 返回空字典。
    如果文件内容损坏 (JSONDecodeError), 打印警告并返回空字典。

    返回:
        dict: 联系人字典, 格式为 {姓名: {手机, 邮箱, 备注}}
    """
    # CONTACTS_FILE.exists() 是 pathlib 的优雅写法, 替代 os.path.exists()
    if not CONTACTS_FILE.exists():
        # 文件不存在表示首次运行, 返回空字典即可
        return {}

    try:
        # json.load() 直接从文件对象反序列化, 无需先 read() 再 loads()
        with open(CONTACTS_FILE, "r", encoding="utf-8") as f:
            return json.load(f)
    except json.JSONDecodeError:
        # 文件存在但内容不是合法的 JSON (如文件被意外损坏)
        print(f"[警告] '{CONTACTS_FILE}' 文件格式损坏, 已重置为空联系人列表。")
        return {}
    except PermissionError:
        print(f"[错误] 无权限读取 '{CONTACTS_FILE}'。")
        return {}


def save_contacts(contacts):
    """
    将联系人字典保存到 JSON 文件。

    参数:
        contacts (dict): 要保存的联系人字典
    """
    try:
        # json.dump() 直接序列化到文件对象
        # indent=4:            使 JSON 文件有良好的缩进格式, 方便人工查看
        # ensure_ascii=False:  中文名字和备注直接保存, 不转义为 \uXXXX
        # sort_keys=True:      按键名排序, 使文件更整洁
        with open(CONTACTS_FILE, "w", encoding="utf-8") as f:
            json.dump(contacts, f, indent=4, ensure_ascii=False, sort_keys=True)
    except PermissionError:
        print(f"[错误] 无权限写入 '{CONTACTS_FILE}', 数据未保存!")


# ============================================================
# 联系人操作函数
# ============================================================

def add_contact(contacts, name, phone, email="", note=""):
    """
    添加或更新联系人。

    参数:
        contacts (dict): 联系人字典 (会被直接修改)
        name (str):      联系人姓名 (作为唯一标识键)
        phone (str):     手机号码
        email (str):     电子邮箱 (可选)
        note (str):      备注信息 (可选)
    """
    if not name or not phone:
        print("[错误] 姓名和电话不能为空!")
        return

    # 如果姓名已存在, 则更新; 否则新建
    action = "已更新" if name in contacts else "已添加"
    contacts[name] = {
        "phone": phone,
        "email": email,
        "note": note
    }
    # 每次修改后立即保存, 防止程序意外退出导致数据丢失
    save_contacts(contacts)
    print(f"[成功] 联系人 '{name}' {action}。")


def list_contacts(contacts):
    """
    打印所有联系人的格式化列表。

    参数:
        contacts (dict): 联系人字典
    """
    if not contacts:
        print("[提示] 联系人列表为空。")
        return

    print(f"\n{'=' * 60}")
    print(f"  共 {len(contacts)} 位联系人")
    print(f"{'=' * 60}")
    # 按姓名字母顺序排序显示
    print(f"  {'姓名':<12} {'电话':<15} {'邮箱':<25} {'备注'}")
    print(f"  {'-' * 56}")
    for name in sorted(contacts):
        info = contacts[name]
        # ljust() 确保即使邮箱为空, 列也能对齐
        print(f"  {name:<12} {info['phone']:<15} {info.get('email', ''):<25} {info.get('note', '')}")
    print(f"{'=' * 60}\n")


def search_contact(contacts, keyword):
    """
    按姓名关键词模糊搜索联系人。

    参数:
        contacts (dict): 联系人字典
        keyword (str):   搜索关键词
    """
    # 使用列表推导式过滤包含关键词的联系人 (大小写不敏感)
    results = {name: info for name, info in contacts.items()
               if keyword.lower() in name.lower()}

    if not results:
        print(f"[提示] 未找到包含 '{keyword}' 的联系人。")
        return

    print(f"\n[搜索结果] 关键词 '{keyword}' 匹配到 {len(results)} 位联系人:")
    for name, info in results.items():
        print(f"  - {name}: {info['phone']}"
              + (f", {info['email']}" if info.get('email') else "")
              + (f" [备注: {info['note']}]" if info.get('note') else ""))


def delete_contact(contacts, name):
    """
    按姓名删除联系人。

    参数:
        contacts (dict): 联系人字典 (会被直接修改)
        name (str):      要删除的联系人姓名
    """
    if name not in contacts:
        print(f"[提示] 联系人 '{name}' 不存在。")
        return

    del contacts[name]
    save_contacts(contacts)
    print(f"[成功] 联系人 '{name}' 已删除。")


# ============================================================
# 主程序演示
# ============================================================

def main():
    """演示联系人管理器的完整使用流程"""
    print("🚀 联系人管理器启动...")

    # 程序启动时从 JSON 文件加载联系人数据
    # 如果文件不存在 (首次运行), 返回空字典
    contacts = load_contacts()
    print(f"   已从 '{CONTACTS_FILE}' 加载 {len(contacts)} 位联系人。\n")

    # --- 添加联系人 ---
    add_contact(contacts, "张三", "138-0013-8000", "zhangsan@example.com", "大学同学")
    add_contact(contacts, "李四", "139-0013-9000", "lisi@work.com",       "工作同事")
    add_contact(contacts, "王芳", "186-0018-6000", "",                     "邻居")
    add_contact(contacts, "张小明", "177-0017-7000", "zm@qq.com",          "张三的弟弟")
    add_contact(contacts, "陈丽",  "155-0015-5000", "chenli@gmail.com",   "健身房朋友")

    # --- 查看所有联系人 ---
    list_contacts(contacts)

    # --- 按关键词搜索 ---
    search_contact(contacts, "张")    # 搜索所有姓张的联系人

    # --- 更新联系人信息 ---
    print("\n更新李四的手机号...")
    add_contact(contacts, "李四", "150-0015-0000", "lisi_new@work.com", "工作同事 (已换号)")

    # --- 删除联系人 ---
    delete_contact(contacts, "王芳")

    # --- 最终列表 ---
    list_contacts(contacts)

    # 展示 JSON 文件实际内容 (让学习者看到数据是如何被持久化的)
    print(f"📄 '{CONTACTS_FILE}' 文件内容:")
    print("-" * 40)
    with open(CONTACTS_FILE, "r", encoding="utf-8") as f:
        print(f.read())

    print("✅ 演示完毕! 下次启动程序时, 联系人数据将自动从 JSON 文件恢复。")


if __name__ == "__main__":
    main()
```

---

## 本章小结

本章我们系统地掌握了 Python 输入与输出的完整体系:

**格式化输出**: f-string 是现代 Python 的首选——语法简洁、性能最优、功能强大 (支持数值精度、对齐、千位分隔符、日期格式、调试语法糖等)。`str.format()` 在需要复用模板时仍有价值, `%` 运算符则仅用于维护旧代码。

**文件读写**: 永远使用 `with` 语句管理文件对象——它通过上下文管理协议确保文件在任何情况下都能被自动、安全地关闭, 从根本上消除了资源泄露风险。始终显式指定 `encoding='utf-8'` 以确保跨平台的编码一致性。处理超大文件时, 使用 `for line in f:` 迭代器模式而非 `readlines()`, 以将内存占用控制在常量级别。

**路径管理**: 使用 `pathlib.Path` 和 `/` 运算符构建路径, 彻底告别操作系统路径分隔符带来的跨平台兼容性问题。

**JSON 处理**: `json` 模块是与外部世界交换结构化数据的标准工具。`dump/load` 处理文件, `dumps/loads` 处理字符串。使用 `ensure_ascii=False` 正确处理中文, 使用 `indent` 生成可读的 JSON 文件。永远用 `json.loads()` 而非 `eval()` 解析外部数据。

> **工程实践黄金法则**: 文件操作 + `try-except` 异常处理 + `with` 语句 + `encoding='utf-8'` + `pathlib.Path` — 这五件套的组合, 是编写生产级 Python I/O 代码的标准范式。
