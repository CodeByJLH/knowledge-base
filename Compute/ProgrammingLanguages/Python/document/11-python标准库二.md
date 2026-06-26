# 第十一章: 标准库简介 (二) —— 高级工具与工程化进阶

> **阅读定位**: 本章从"能用"跨越到"用好"。每一个工具的引入都对应一个真实的工程痛点, 重点覆盖多线程同步、二进制协议、精度计算和生产级日志四大核心领域。

------

## 11.1 reprlib 与 pprint: 优雅的对象展示

### 工程背景: 当对象变得"巨大"时

调试是开发的日常。但当你在交互式终端或日志中意外打印了一个包含 100 万元素的列表时, 控制台会被淹没, 甚至造成终端卡死。`reprlib` 和 `pprint` 是解决**可读性**与**安全性**的两把手术刀。

### 11.1.1 reprlib: 可截断的安全表示

`reprlib` 提供了 `repr()` 内置函数的一个受限版本。其核心价值是: **无论对象有多大, 输出长度永远受控**。

```python
import reprlib

# ============================================================
# 演示: reprlib.repr 对大型对象的安全截断
# ============================================================

# --- 场景 1: 大型列表 ---
# 想象这是从数据库查出的 10 万条 ID 列表
large_list = list(range(1, 100001))

# 标准 repr: 会输出全部 10 万个元素, 完全不可读
# print(repr(large_list))  # ← 危险! 请勿在生产日志中使用

# reprlib.repr: 自动截断, 只显示前几个元素和总结性省略符
safe_repr = reprlib.repr(large_list)
print(f"reprlib.repr (列表):\n  {safe_repr}")
# 输出: [0, 1, 2, 3, 4, 5, ...]

# --- 场景 2: 深层嵌套结构 ---
nested = {"level1": {"level2": {"level3": {"level4": list(range(50))}}}}
print(f"\nreprlib.repr (嵌套字典):\n  {reprlib.repr(nested)}")

# --- 场景 3: 长字符串 ---
long_string = "Python " * 1000  # 7000 个字符
print(f"\nreprlib.repr (长字符串):\n  {reprlib.repr(long_string)}")

# ============================================================
# 演示: 自定义 reprlib.Repr 的截断参数
# ============================================================

# 创建自定义的 Repr 实例, 覆盖默认限制参数
custom_repr = reprlib.Repr()

# maxlist:   列表最多显示的元素数量 (默认: 6)
custom_repr.maxlist   = 3

# maxdict:   字典最多显示的键值对数量 (默认: 4)
custom_repr.maxdict   = 2

# maxstring: 字符串最多显示的字符数量 (默认: 30)
custom_repr.maxstring = 20

# maxlevel:  递归展开的最大层级深度 (默认: 6)
custom_repr.maxlevel  = 2

sample_data = {
    "users":   list(range(100)),
    "scores":  [9.5, 8.3, 7.1, 6.8, 9.0],
    "config":  {"host": "db-prod-01", "port": 5432, "pool": 10},
    "comment": "This is a very long description string that should be truncated",
}

print(f"\n自定义截断参数的 repr:\n  {custom_repr.repr(sample_data)}")

# ============================================================
# 演示: 为自定义类实现 reprlib 集成
# ============================================================

class DataPipeline:
    """
    演示如何让自定义类与 reprlib 友好集成。
    在数据处理类中, __repr__ 方法是调试的第一道防线。
    """
    def __init__(self, name: str, records: list):
        self.name    = name
        self.records = records  # 可能包含数百万条记录

    def __repr__(self) -> str:
        # 设计意图: 展示关键元信息 (名称, 总数量), 而非全量数据
        # 用 reprlib.repr 安全截断 records 的预览
        records_preview = reprlib.repr(self.records)
        return (
            f"DataPipeline("
            f"name={self.name!r}, "
            f"total={len(self.records)}, "
            f"preview={records_preview})"
        )


pipeline = DataPipeline("sales_2024", list(range(500000)))
print(f"\n自定义类的 repr:\n  {pipeline!r}")
# 输出: DataPipeline(name='sales_2024', total=500000, preview=[0, 1, 2, 3, 4, 5, ...])
```

### 11.1.2 pprint: 结构化美化输出

`pprint` (Pretty Printer) 专为**多层嵌套结构**的可读性输出而生。它在保持语法合法性的同时, 智能地插入换行和缩进。

```python
import pprint
import json

# ============================================================
# 演示: pprint 的核心参数控制
# ============================================================

# 模拟一个典型的 API 响应体 (多层嵌套 JSON)
api_response = {
    "status": "success",
    "code": 200,
    "data": {
        "users": [
            {
                "id": 1,
                "name": "Alice Zhang",
                "roles": ["admin", "editor", "viewer"],
                "metadata": {"created_at": "2024-01-15", "last_login": "2024-03-20", "region": "cn-north"},
            },
            {
                "id": 2,
                "name": "Bob Li",
                "roles": ["viewer"],
                "metadata": {"created_at": "2024-02-01", "last_login": "2024-03-18", "region": "cn-east"},
            },
        ],
        "pagination": {"page": 1, "per_page": 20, "total": 2, "total_pages": 1},
    },
    "request_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
}

print("=== 标准 print (不可读) ===")
print(api_response)

print("\n=== pprint 默认参数 ===")
pprint.pprint(api_response)

print("\n=== pprint 参数详解 ===")

# indent: 每一层缩进的空格数 (默认: 1)
# 增大 indent 可以让层级关系更清晰
print("indent=4 (更宽松的缩进):")
pprint.pprint(api_response, indent=4)

# width: 每行最大字符数 (默认: 80)
# 超过此宽度时, 容器会被强制换行展示
print("\nwidth=40 (强制紧凑换行):")
pprint.pprint(api_response, width=40)

# depth: 最大展开层级数 (默认: 无限制)
# 超过此深度的内容用 ... 替代, 用于快速了解顶层结构
print("\ndepth=2 (只展开前 2 层):")
pprint.pprint(api_response, depth=2)
# 输出示例: {'code': 200, 'data': {...}, 'request_id': '...', 'status': 'success'}

# sort_dicts: 是否对字典键排序 (Python 3.8+, 默认: True)
# 在调试时, 排序输出方便快速定位特定键
print("\nsort_dicts=False (保留插入顺序):")
pprint.pprint(api_response, sort_dicts=False)

# compact: 紧凑模式 (默认: False)
# True: 尽量将小元素放在同一行; False: 每个元素独占一行
print("\ncompact=True (紧凑模式):")
pprint.pprint(api_response, compact=True)

# --- pprint.pformat: 返回字符串而非直接打印 ---
# 用于将格式化结果写入日志文件或变量
formatted_str = pprint.pformat(api_response, indent=2, depth=3)
# 可以将 formatted_str 写入日志: logger.debug("API Response:\n%s", formatted_str)
print(f"\npformat 返回字符串 (前 100 字符): {formatted_str[:100]}...")
```

------

## 11.2 textwrap 与 string.Template: 文本格式化工程

### 11.2.1 textwrap: 自动换行与段落整形

`textwrap` 解决了一个在 CLI 工具、报告生成和邮件模板中反复出现的问题: **如何优雅地控制文本的宽度和缩进?**

```python
import textwrap

# ============================================================
# 演示: textwrap 的核心功能
# ============================================================

# 模拟一段来自数据库的原始长文本 (包含不规则空白)
raw_description = """
    Python 是一种广泛使用的解释型、高级编程语言。其设计哲学强调代码的可读性。
    Python 的语法允许程序员用更少的代码行表达概念，无论是在小型脚本还是大型应用程序中。
    它支持多种编程范式，包括面向对象、命令式、函数式和过程式编程。
"""

print("=== 原始文本 ===")
print(raw_description)

# --- textwrap.wrap: 将段落按指定宽度换行, 返回字符串列表 ---
wrapped_lines = textwrap.wrap(raw_description, width=40)
print("=== wrap(width=40) ===")
for line in wrapped_lines:
    print(f"|{line}|")  # 用竖线标记每行边界

# --- textwrap.fill: wrap 的快捷版, 直接返回拼接后的字符串 ---
filled = textwrap.fill(raw_description, width=50)
print(f"\n=== fill(width=50) ===\n{filled}")

# --- textwrap.dedent: 移除公共前导空白 (反缩进) ---
# 在多行字符串字面量中非常有用, 可以保持代码的视觉缩进
# 同时移除字符串内容的多余前导空格
indented_code = """
    def hello():
        print("world")
        return True
"""
dedented = textwrap.dedent(indented_code)
print(f"=== dedent (移除公共缩进) ===\n{dedented}")

# --- textwrap.indent: 为每行添加前缀 ---
# 应用场景: 生成引用块、代码注释、邮件引用格式
code_snippet = "for i in range(10):\n    print(i)\n    # some comment"

# 为所有行添加 4 空格缩进
indented = textwrap.indent(code_snippet, "    ")
print(f"=== indent (添加 4 空格) ===\n{indented}")

# 条件缩进: 只为非空行添加前缀 (predicate 参数)
quoted = textwrap.indent(
    code_snippet,
    prefix="> ",
    predicate=lambda line: line.strip()  # 只处理非空行
)
print(f"=== indent (邮件引用格式) ===\n{quoted}")

# --- textwrap.shorten: 截断文本并添加省略符 ---
# 用于 UI 列表、卡片摘要等需要固定宽度的场景
long_title = "Python 3.12 发布了许多令人激动的新特性，包括改进的错误消息和性能优化"
shortened = textwrap.shorten(long_title, width=30, placeholder="...")
print(f"\n=== shorten(width=30) ===\n{shortened}")
```

### 11.2.2 string.Template: 安全模板与格式化漏洞防御

#### f-string vs str.format vs Template 核心对比

| 特性               | f-string           | `str.format()`                  | `string.Template`                            |
| ------------------ | ------------------ | ------------------------------- | -------------------------------------------- |
| 语法               | `f"Hello {name}"`  | `"Hello {name}".format(name=x)` | `Template("Hello $name").substitute(name=x)` |
| 求值时机           | **定义时立即求值** | 调用时求值                      | 调用时求值                                   |
| 可执行任意表达式   | ✅ 是 (`f"{1+1}"`)  | 部分支持                        | ❌ 否 (纯占位符)                              |
| 模板可外部存储     | ❌ 否               | 部分可以                        | ✅ 是 (数据库/文件)                           |
| 防格式化字符串注入 | ❌ 不安全           | ❌ 不安全                        | ✅ 安全                                       |
| 性能               | 最快               | 中等                            | 最慢                                         |
| 推荐场景           | 内部代码格式化     | 通用格式化                      | **用户提供模板/配置文件**                    |

> `Security Note`: *格式化字符串漏洞 (Format String Vulnerability): 当用户提供的字符串直接被用作 f-string 或 `str.format()` 的模板时, 攻击者可以通过精心构造的输入访问任意对象属性, 甚至泄露敏感数据 (如环境变量、配置对象)。`string.Template` 由于不支持执行任意表达式, 是处理不可信模板的**唯一安全选择**。*

```python
import string
import os

# ============================================================
# 演示: 格式化字符串安全漏洞 vs Template 防御
# ============================================================

# --- 漏洞复现: f-string 与 format 的危险性 ---

class Config:
    """模拟包含敏感信息的配置对象。"""
    SECRET_KEY = "super-secret-production-key-12345"
    DATABASE_URL = "postgresql://admin:password@db-host/proddb"

config = Config()

# 危险场景: 假设 user_template 来自用户输入 (数据库/表单/配置文件)
user_malicious_input = "{config.__class__.__dict__}"

# format() 漏洞: 攻击者可以通过 {obj.attr} 语法访问任意对象属性!
# 以下代码在真实场景下会泄露 Config 的所有属性
try:
    # 注意: 这里故意演示漏洞, 真实生产代码中绝不应该这样做
    leaked_data = user_malicious_input.format(config=config)
    print(f"[LEAK DEMO] format() 泄露的数据:\n  {leaked_data[:100]}...")
except Exception as e:
    print(f"format() 异常: {e}")

# --- Template 防御: 安全的用户模板处理 ---
print("\n=== string.Template 安全演示 ===")

# Template 只支持 $identifier 或 ${identifier} 语法
# 不支持任意 Python 表达式, 因此无法访问对象属性
safe_template_str = "你好, $username! 你的订单 ${order_id} 已确认."

# 创建 Template 对象
tmpl = string.Template(safe_template_str)

# --- substitute: 严格替换, 缺少变量时抛出 KeyError ---
try:
    result = tmpl.substitute(username="张三", order_id="ORD-20240115-001")
    print(f"substitute 成功: {result}")
except KeyError as e:
    print(f"缺少变量: {e}")

# --- safe_substitute: 宽松替换, 缺少变量时保留原始占位符 ---
# 应用场景: 模板分步填充, 第一步只填部分变量
partial_result = tmpl.safe_substitute(username="李四")
print(f"safe_substitute (部分填充): {partial_result}")
# 输出: 你好, 李四! 你的订单 ${order_id} 已确认.

# --- 恶意输入尝试: Template 如何安全处理 ---
malicious_template_str = "$__class__.__dict__"  # 尝试访问类属性
try:
    # Template 仅允许合法的 Python 标识符作为变量名
    # $__class__ 会被尝试解析, 但由于没有提供该键, 会抛出 KeyError
    # 关键: 即使提供了值, 也不会执行属性访问链 (. 不是 Template 语法的一部分)
    malicious_tmpl = string.Template(malicious_template_str)
    result = malicious_tmpl.safe_substitute()
    print(f"Template 处理恶意输入结果: {result}")
    # 输出: $__class__.__dict__ (原样返回, 无法执行任何代码!)
except Exception as e:
    print(f"Template 安全拒绝: {e}")

# ============================================================
# 演示: Template 的工程级应用 - 从外部文件加载模板
# ============================================================

# 场景: 邮件通知系统, 模板存储在数据库中, 由运营人员维护
# 运营人员不懂 Python, 无法使用 f-string; 使用 Template 既安全又易读

EMAIL_TEMPLATE = string.Template("""
尊敬的 $recipient_name 您好,

您于 $order_date 提交的订单 #$order_id 已更新为以下状态:

  状态: $status
  预计送达: $estimated_delivery
  金额: ¥$amount

如有疑问请联系: $support_email

此致
$company_name 客服团队
""")

email_content = EMAIL_TEMPLATE.substitute(
    recipient_name    = "王小明",
    order_date        = "2024-01-15",
    order_id          = "ORD-20240115-888",
    status            = "已发货",
    estimated_delivery = "2024-01-18",
    amount            = "299.00",
    support_email     = "support@example.com",
    company_name      = "示例电商",
)

print(f"\n=== 生成的邮件内容 ===\n{email_content}")

# --- 自定义 Template 分隔符 ---
# 当 $ 符号与内容冲突时 (如 Shell 脚本模板), 可继承 Template 并修改分隔符
class ShellTemplate(string.Template):
    # delimiter: 修改占位符前缀 (默认是 $)
    # 这里改为 @ 符号, 避免与 Shell 变量 $VAR 冲突
    delimiter = "@"

shell_tmpl = ShellTemplate("#!/bin/bash\necho 'Deploying @app_name to @environment'")
print(shell_tmpl.substitute(app_name="myapp", environment="production"))
```

------

## 11.3 struct: 二进制数据的编解码

### 为什么需要 struct?

在网络协议解析、二进制文件读写 (如 BMP, WAV, ELF) 和跨语言数据交换 (与 C/C++ 程序通信) 场景中, 数据以**原始字节流**传输, 没有 Python 对象的类型信息。`struct` 模块提供了 Python 数据类型与 C 语言底层内存布局之间的**双向转换能力**。

### 字节序 (Endianness): 跨平台的地雷

```
大端序 (Big-Endian):    最高有效字节 (MSB) 存储在低地址
  整数 0x12345678 在内存中: [0x12] [0x34] [0x56] [0x78]
  特点: 符合人类阅读习惯 (高位在前)
  使用者: 网络协议 (TCP/IP, HTTP), SPARC, PowerPC

小端序 (Little-Endian): 最低有效字节 (LSB) 存储在低地址
  整数 0x12345678 在内存中: [0x78] [0x56] [0x34] [0x12]
  特点: CPU 直接寻址更高效
  使用者: x86, x64, ARM (通常), Intel

混合/中间端: 某些历史遗留系统 (如部分 ARM 旧版)
```

> `Note`: *网络字节序 (Network Byte Order) 规定使用大端序。当你的程序与网络协议交互时, 必须使用 `>` (大端) 格式符进行转换, 这也是 `socket.htonl()` 等函数存在的原因。*

### struct 格式符速查

| 格式符 | C 类型           | Python 类型 | 字节数 |
| ------ | ---------------- | ----------- | ------ |
| `b`    | `signed char`    | int         | 1      |
| `B`    | `unsigned char`  | int         | 1      |
| `h`    | `short`          | int         | 2      |
| `H`    | `unsigned short` | int         | 2      |
| `i`    | `int`            | int         | 4      |
| `I`    | `unsigned int`   | int         | 4      |
| `l`    | `long`           | int         | 4      |
| `q`    | `long long`      | int         | 8      |
| `f`    | `float`          | float       | 4      |
| `d`    | `double`         | float       | 8      |
| `s`    | `char[]`         | bytes       | 1 * n  |
| `x`    | 填充字节         | -           | 1      |
| `?`    | `_Bool`          | bool        | 1      |

| 字节序前缀 | 含义                         | 对齐方式 |
| ---------- | ---------------------------- | -------- |
| `@`        | 原生字节序 + 原生对齐 (默认) | 平台相关 |
| `=`        | 原生字节序 + 标准大小        | 无填充   |
| `<`        | 小端序 + 标准大小            | 无填充   |
| `>`        | 大端序 + 标准大小            | 无填充   |
| `!`        | 网络字节序 (= 大端)          | 无填充   |

```python
import struct

# ============================================================
# 演示 1: 基础 pack/unpack - 理解内存布局
# ============================================================

print("=== 字节序差异演示 ===")

value = 0x12345678  # 十进制: 305419896

# struct.pack(format, *values): 将 Python 值打包为二进制字节串
# 格式: '>I' = 大端序 (>) + 无符号整数 I (4字节)
big_endian    = struct.pack(">I", value)
little_endian = struct.pack("<I", value)

# 以十六进制显示每个字节, 清晰看到字节顺序的差异
big_hex    = " ".join(f"{b:02X}" for b in big_endian)
little_hex = " ".join(f"{b:02X}" for b in little_endian)

print(f"原始值:       0x{value:08X} ({value})")
print(f"大端序字节:   [{big_hex}]    ← 高位字节在前 (符合阅读顺序)")
print(f"小端序字节:   [{little_hex}]    ← 低位字节在前 (x86 CPU 的原生格式)")

# struct.unpack(format, buffer): 从二进制字节串还原 Python 值
# 返回值是元组, 即使只有一个值 (因为格式串可以指定多个字段)
restored_big,    = struct.unpack(">I", big_endian)
restored_little, = struct.unpack("<I", little_endian)
print(f"\n大端解包结果: {restored_big} (0x{restored_big:08X})")
print(f"小端解包结果: {restored_little} (0x{restored_little:08X})")

# ============================================================
# 演示 2: 解析二进制文件头 (模拟 BMP 图像文件头)
# ============================================================

print("\n=== 模拟解析 BMP 文件头 ===")

# BMP 文件头格式 (14 字节):
#   偏移  大小  类型      含义
#   0     2     char[2]   魔数 "BM"
#   2     4     uint32    文件总大小 (字节)
#   6     2     uint16    保留字段 1 (必须为 0)
#   8     2     uint16    保留字段 2 (必须为 0)
#   10    4     uint32    像素数据偏移量

# 创建一个模拟的 BMP 文件头
# 格式字符串 '<2sIHHI' 解析:
#   <    = 小端序 (BMP 规范使用小端)
#   2s   = 2 字节字符串 (魔数)
#   I    = 4 字节无符号整数 (文件大小)
#   H    = 2 字节无符号短整数 (保留字段 1)
#   H    = 2 字节无符号短整数 (保留字段 2)
#   I    = 4 字节无符号整数 (像素数据偏移)
BMP_HEADER_FORMAT = "<2sIHHI"
BMP_HEADER_SIZE   = struct.calcsize(BMP_HEADER_FORMAT)
print(f"BMP 头部结构大小: {BMP_HEADER_SIZE} 字节")

# struct.pack 构造二进制文件头
# 设想: 这是一个 800x600 RGB 图像
image_width    = 800
image_height   = 600
pixel_data_offset = 54  # BMP 文件中像素数据的起始偏移 (14 + 40 信息头)
file_size      = pixel_data_offset + image_width * image_height * 3  # 3 通道 RGB

bmp_header = struct.pack(
    BMP_HEADER_FORMAT,
    b"BM",           # 魔数: 标识这是 BMP 文件 (必须是 ASCII 字节串)
    file_size,       # 文件总大小
    0,               # 保留字段 1
    0,               # 保留字段 2
    pixel_data_offset  # 像素数据偏移量
)

print(f"构造的 BMP 头部 (hex): {bmp_header.hex()}")
print(f"头部字节数: {len(bmp_header)}")

# 现在模拟从文件读取后解析
magic, fsize, res1, res2, px_offset = struct.unpack(BMP_HEADER_FORMAT, bmp_header)

print(f"\n解析 BMP 文件头:")
print(f"  魔数:             {magic.decode('ascii')} ({'✓ 合法 BMP' if magic == b'BM' else '✗ 非 BMP 文件'})")
print(f"  文件总大小:       {fsize:,} 字节 ({fsize / 1024:.1f} KB)")
print(f"  保留字段 1:       {res1} ({'✓' if res1 == 0 else '✗ 应为 0'})")
print(f"  保留字段 2:       {res2} ({'✓' if res2 == 0 else '✗ 应为 0'})")
print(f"  像素数据偏移:     {px_offset} 字节")

# ============================================================
# 演示 3: struct.iter_unpack - 高效解析二进制数组
# ============================================================

print("\n=== iter_unpack 批量解析传感器数据 ===")

# 场景: 从 IoT 设备接收到一段连续的传感器读数
# 每条记录: 2字节设备ID (H) + 4字节温度 (f, IEEE 754 浮点) + 4字节时间戳 (I)
SENSOR_FORMAT = ">HfI"  # 大端序, 网络传输
SENSOR_SIZE   = struct.calcsize(SENSOR_FORMAT)
print(f"每条传感器记录大小: {SENSOR_SIZE} 字节")

# 构造 5 条模拟传感器数据
import time
sensor_data = b""
for i in range(5):
    sensor_data += struct.pack(
        SENSOR_FORMAT,
        1000 + i,                # 设备 ID
        20.0 + i * 0.5,          # 温度 (°C)
        int(time.time()) + i     # UNIX 时间戳
    )

print(f"总二进制数据长度: {len(sensor_data)} 字节")

# iter_unpack: 迭代器模式, 按固定格式逐条解析
# 相比 unpack 循环, 避免了手动计算偏移量的麻烦
print("\n解析传感器读数:")
print(f"{'设备ID':>8} {'温度 (°C)':>12} {'时间戳':>12}")
print("-" * 36)
for device_id, temperature, timestamp in struct.iter_unpack(SENSOR_FORMAT, sensor_data):
    print(f"{device_id:>8} {temperature:>12.1f} {timestamp:>12}")
```

------

## 11.4 threading: 并发工程与同步原语

### 并发模型全景图

```
Python 并发选择决策树:

任务类型?
    │
    ├─ IO 密集型 (网络请求, 文件读写, 数据库查询)
    │       │
    │       ├─ 任务数量少 (<1000)?    → threading (线程池)
    │       └─ 任务数量多 (>1000)?    → asyncio (协程, 更低开销)
    │
    └─ CPU 密集型 (数学计算, 图像处理, 数据压缩)
            │
            └─ 必须绕过 GIL             → multiprocessing (进程池)
                                          或 C 扩展 (NumPy, Cython)

结论: threading 在 CPU 密集型任务上因 GIL 无法实现真正的并行!
```

### 11.4.1 Thread 生命周期与基础用法

```python
import threading
import time
import random

# ============================================================
# 演示 1: Thread 对象的生命周期
# ============================================================

# Thread 生命周期状态:
#
#  [创建] → [就绪] → [运行] → [终止]
#             ↑              ↓
#         (start 调用)   (run 方法返回或抛异常)
#
# 可以通过 t.is_alive() 检查线程是否还在运行

def worker_task(worker_id: int, work_duration: float) -> None:
    """
    模拟工作线程的任务函数。
    每个线程执行独立的工作, 互不干扰 (在无共享数据的情况下)。
    """
    thread_name = threading.current_thread().name  # 获取当前线程名称
    print(f"[{thread_name}] Worker-{worker_id} 开始工作...")

    # 模拟 IO 等待 (网络请求, 文件读取等)
    # 注意: time.sleep 会释放 GIL, 允许其他线程在等待期间运行
    # 这就是为什么 threading 对 IO 密集型任务有效
    time.sleep(work_duration)

    print(f"[{thread_name}] Worker-{worker_id} 完成工作 (耗时: {work_duration:.2f}s)")


print("=== 线程基础: 串行 vs 并发耗时对比 ===\n")

tasks = [(1, 1.2), (2, 0.8), (3, 1.5), (4, 0.5), (5, 1.0)]  # (worker_id, duration)
total_serial_time = sum(d for _, d in tasks)
print(f"串行执行预计总耗时: {total_serial_time:.1f}s")

# 创建线程列表
threads = []
for worker_id, duration in tasks:
    # target: 线程要执行的函数
    # args:   传递给函数的参数元组
    # name:   线程的可读名称 (调试时非常有用)
    t = threading.Thread(
        target=worker_task,
        args=(worker_id, duration),
        name=f"WorkerThread-{worker_id}",
        daemon=False  # daemon=True: 主线程退出时不等待此线程; False: 等待它完成
    )
    threads.append(t)

# 启动所有线程
start_time = time.perf_counter()
for t in threads:
    t.start()  # start() 创建 OS 线程并调用 run() 方法, 不阻塞主线程

# join(): 阻塞调用线程 (这里是主线程) 直到被 join 的线程终止
# 必须 join 所有线程才能保证程序在所有工作完成后才结束
for t in threads:
    t.join()

elapsed = time.perf_counter() - start_time
print(f"\n并发执行实际耗时: {elapsed:.2f}s (理论最小值: {max(d for _, d in tasks):.1f}s)")
print(f"加速比: {total_serial_time / elapsed:.1f}x")
```

### 11.4.2 Race Condition 与 Lock 同步原语

**竞态条件 (Race Condition)** 是多线程编程中最危险的 Bug 类别之一: 多个线程同时读写共享数据, 最终结果依赖于线程的执行顺序 (不确定性)。

```python
import threading
import time

# ============================================================
# 演示 2: 竞态条件复现 与 Lock 解决方案
# ============================================================

# 场景: 多个线程同时对共享计数器进行累加
# 这是一个经典的"读-改-写" (Read-Modify-Write) 竞态条件

class UnsafeCounter:
    """
    不安全的计数器: 没有同步保护。

    竞态条件发生的机制 (以 Python 字节码层面分析):
        counter += 1 实际上是 3 条字节码指令:
            1. LOAD_FAST  counter   ← 读取当前值 (线程 A 读到 100)
            2. LOAD_CONST 1
            3. INPLACE_ADD          ← 执行加法 (线程 A 计算 101)
            4. STORE_FAST counter   ← 写回 (线程 B 可能在这之前也读到 100!)

        如果线程 A 在步骤 1 后被 OS 调度器切换到线程 B:
            线程 B: 读到 100, 计算 101, 写回 101
            线程 A: 继续从步骤 2 执行, 写回 101 (而非 102!)
            → 一次累加丢失了!
    """
    def __init__(self):
        self.count = 0

    def increment(self):
        # 这个操作不是原子的!
        current = self.count      # 读
        time.sleep(0.0001)        # 人为增加被打断的概率 (模拟 OS 调度切换)
        self.count = current + 1  # 写


class SafeCounter:
    """线程安全的计数器: 使用 Lock 保护共享状态。"""
    def __init__(self):
        self.count = 0
        # threading.Lock: 互斥锁 (Mutual Exclusion Lock)
        # 同一时刻只有一个线程可以持有锁 (处于"锁定"状态)
        # 其他试图获取锁的线程将被阻塞 (进入等待状态)
        self._lock = threading.Lock()

    def increment(self):
        # 使用上下文管理器自动获取和释放锁
        # 等价于: self._lock.acquire() ... self._lock.release()
        # 使用 with 语句的好处: 即使发生异常, 锁也会被自动释放
        # 不释放锁 = 死锁 (Deadlock), 是多线程编程中最严重的错误之一
        with self._lock:
            # 临界区 (Critical Section): 同一时刻只有一个线程执行此区域
            current = self.count
            time.sleep(0.0001)       # 模拟 OS 调度, 但在锁保护下不会出问题
            self.count = current + 1
            # 退出 with 块: 自动释放锁, 下一个等待线程可以获取锁


def stress_test(counter, num_threads: int = 10, increments_per_thread: int = 100):
    """多线程压力测试: 验证计数器在并发下的正确性。"""
    def worker():
        for _ in range(increments_per_thread):
            counter.increment()

    threads = [threading.Thread(target=worker) for _ in range(num_threads)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()

    expected = num_threads * increments_per_thread
    return counter.count, expected


print("=== 竞态条件演示 ===\n")

unsafe_counter = UnsafeCounter()
actual, expected = stress_test(unsafe_counter, num_threads=5, increments_per_thread=50)
print(f"[不安全计数器]")
print(f"  预期值:  {expected}")
print(f"  实际值:  {actual}")
print(f"  丢失次数: {expected - actual} ({'❌ 存在竞态条件!' if actual != expected else '幸运地通过'})")

safe_counter = SafeCounter()
actual, expected = stress_test(safe_counter, num_threads=5, increments_per_thread=50)
print(f"\n[安全计数器 (Lock)]")
print(f"  预期值:  {expected}")
print(f"  实际值:  {actual}")
print(f"  结果:    {'✅ 完全正确!' if actual == expected else '❌ 仍有问题'}")
```

### 11.4.3 高级同步原语

```python
import threading
import queue
import time

# ============================================================
# 演示 3: threading.Event 和 threading.Condition
# ============================================================

# --- threading.Event: 线程间的信号通知机制 ---
# 用途: 一个线程等待另一个线程完成某项初始化工作
# 正确替代: 不要用 time.sleep() 轮询等待, 那会浪费 CPU 并且不可靠!

shutdown_event = threading.Event()  # 初始状态: 未设置 (False)

def long_running_service():
    """模拟一个持续运行的后台服务。"""
    print("[后台服务] 服务已启动, 等待停止信号...")
    # event.wait(): 阻塞直到事件被设置 (set())
    # timeout=None 表示无限等待 (可传入秒数)
    # 返回 True (被设置) 或 False (超时)
    received = shutdown_event.wait(timeout=5.0)
    if received:
        print("[后台服务] 收到停止信号, 正在优雅关闭...")
    else:
        print("[后台服务] 等待超时, 自动退出.")

service_thread = threading.Thread(target=long_running_service, daemon=True)
service_thread.start()

time.sleep(1.0)  # 模拟主线程做了一些工作

# event.set(): 通知所有等待此事件的线程
shutdown_event.set()
service_thread.join()
print("[主线程] 后台服务已停止.\n")

# --- threading.Semaphore: 控制并发资源访问数量 ---
# 场景: 限制同时连接数据库的最大线程数 (连接池)

MAX_DB_CONNECTIONS = 3
db_semaphore = threading.Semaphore(MAX_DB_CONNECTIONS)  # 最多 3 个线程同时持有

def db_query_task(task_id: int):
    """模拟需要数据库连接的任务。"""
    print(f"  [Task-{task_id}] 等待数据库连接...")
    with db_semaphore:  # 获取一个信号量 (若已满则阻塞)
        print(f"  [Task-{task_id}] ✅ 获得连接, 执行查询")
        time.sleep(0.5)  # 模拟查询耗时
        print(f"  [Task-{task_id}] 查询完成, 释放连接")
    # 退出 with 块: 信号量计数 +1, 允许下一个等待的线程获取连接

print("=== Semaphore: 数据库连接池模拟 (最大 3 个并发) ===")
threads = [threading.Thread(target=db_query_task, args=(i,)) for i in range(8)]
for t in threads:
    t.start()
for t in threads:
    t.join()
print()

# ============================================================
# 演示 4: queue.Queue - 线程安全的生产者-消费者模式
# ============================================================

# queue.Queue 是多线程编程中最推荐的线程间通信方式
# 它内置了锁机制, 是线程安全的 FIFO 队列
# 避免了手动管理锁的复杂性

print("=== 生产者-消费者模式 (queue.Queue) ===\n")

task_queue  = queue.Queue(maxsize=5)  # 最大容量 5, 超出时 put() 阻塞
result_queue = queue.Queue()

# 哨兵值 (Sentinel): 用特殊值通知消费者"工作已结束"
SENTINEL = None

def producer(num_tasks: int):
    """生产者: 向队列中放入任务。"""
    for i in range(num_tasks):
        task_queue.put(f"task-{i:03d}")  # 队列满时会阻塞
        print(f"[生产者] 放入: task-{i:03d} (队列大小: {task_queue.qsize()})")
        time.sleep(0.1)
    # 发送哨兵值通知消费者结束
    task_queue.put(SENTINEL)
    print("[生产者] 所有任务已提交.")

def consumer(consumer_id: int):
    """消费者: 从队列中取出并处理任务。"""
    while True:
        # task_done() 搭配 join() 使用, 实现精确的"所有任务已处理"通知
        task = task_queue.get(block=True)  # 队列空时阻塞等待
        if task is SENTINEL:
            # 将哨兵值放回队列, 通知其他消费者也退出 (如果有多个消费者)
            task_queue.put(SENTINEL)
            print(f"[消费者-{consumer_id}] 收到停止信号, 退出.")
            break
        # 模拟处理耗时
        time.sleep(0.2)
        result = f"{task}_processed"
        result_queue.put(result)
        task_queue.task_done()  # 通知队列: 此任务已处理完毕
        print(f"[消费者-{consumer_id}] 完成: {result}")

prod = threading.Thread(target=producer, args=(8,))
cons = threading.Thread(target=consumer, args=(1,))
prod.start()
cons.start()
prod.join()
cons.join()
print(f"\n处理完成的任务数: {result_queue.qsize()}")
```

### 11.4.4 GIL: 全局解释器锁深度解析

```
GIL (Global Interpreter Lock) 工作机制:
┌─────────────────────────────────────────────────────────┐
│  CPython 解释器                                         │
│                                                         │
│  ┌──────────────────────────────────────────────────┐  │
│  │                    GIL (互斥锁)                  │  │
│  │  只有持有 GIL 的线程才能执行 Python 字节码        │  │
│  └──────────────────────────────────────────────────┘  │
│       ↑                    ↑                            │
│  线程 A (持有 GIL)      线程 B (等待 GIL)              │
│  执行字节码...           被阻塞...                      │
│                                                         │
│  GIL 释放时机:                                          │
│    - 每执行 100 条字节码 (sys.getswitchinterval)        │
│    - 进行 IO 操作 (read/write/socket 等) 时自动释放     │
│    - 调用释放 GIL 的 C 扩展时 (如 NumPy 的矩阵运算)    │
└─────────────────────────────────────────────────────────┘

结论:
  IO 密集型: 线程在等待 IO 时会释放 GIL → threading 有效
  CPU 密集型: 线程始终持有 GIL → threading 无法实现真并行
              → 使用 multiprocessing 或 concurrent.futures.ProcessPoolExecutor
```

> `Note`: *GIL 并非 Python 语言规范的一部分, 它是 CPython 实现的细节。Jython 和 IronPython 没有 GIL。Python 3.12+ 引入了实验性的"无 GIL"模式 (PEP 703), 未来版本可能彻底移除 GIL。*

> `Note`: *避坑指南: **永远不要使用 `time.sleep()` 作为线程同步机制**。`sleep` 无法保证执行顺序, 且在负载变化时会引入不可预测的时序问题。正确的线程同步工具: `Lock`, `Event`, `Condition`, `Semaphore`, `queue.Queue`。*

------

## 11.5 logging: 生产级日志系统架构

### 为什么 print 不够用?

| 特性       | `print()`      | `logging`                           |
| ---------- | -------------- | ----------------------------------- |
| 日志级别   | ❌ 无           | ✅ DEBUG/INFO/WARNING/ERROR/CRITICAL |
| 时间戳     | ❌ 需手动添加   | ✅ 自动附加                          |
| 线程安全   | ❌ 输出可能交错 | ✅ 内置线程安全                      |
| 输出目标   | 仅 stdout      | ✅ 文件/控制台/网络/邮件             |
| 生产关闭   | ❌ 需逐个删除   | ✅ 改级别即可静默                    |
| 结构化输出 | ❌ 纯字符串     | ✅ JSON/自定义格式                   |

### 11.5.1 日志系统的三层架构

```
Logger (记录器)
    │  应用代码通过 Logger 发出日志消息
    │
    ▼
Filter (过滤器) [可选]
    │  对日志记录进行额外过滤
    │
    ▼
Handler (处理器)
    │  决定日志输出到哪里 (控制台/文件/网络...)
    │  一个 Logger 可以绑定多个 Handler
    │
    ▼
Formatter (格式化器)
    │  决定日志的最终文本格式
    │  每个 Handler 有独立的 Formatter
    │
    ▼
最终输出 (控制台/文件/Syslog/Email...)
import logging
import logging.handlers
import sys
import os
from datetime import datetime

# ============================================================
# 演示: 生产级日志系统 - 错误进文件, 调试进控制台
# ============================================================

def setup_production_logger(
    name: str,
    log_dir: str = "logs",
    console_level: int = logging.DEBUG,
    file_level:    int = logging.WARNING,
) -> logging.Logger:
    """
    工厂函数: 创建一个生产级的双通道日志器。

    架构设计:
      - 控制台 Handler: 输出 DEBUG 及以上级别 (开发时看实时信息)
      - 文件 Handler:   只记录 WARNING 及以上级别 (生产环境持久化错误)
      - 轮转文件 Handler: 按大小自动滚动, 防止日志文件无限增长

    Args:
        name:          Logger 名称 (通常使用 __name__)
        log_dir:       日志文件存储目录
        console_level: 控制台最低日志级别
        file_level:    文件最低日志级别

    Returns:
        配置完成的 Logger 实例
    """
    os.makedirs(log_dir, exist_ok=True)

    # 获取或创建 Logger (同名 Logger 全局唯一)
    # 使用模块名作为 Logger 名称是最佳实践, 方便追踪日志来源
    logger = logging.getLogger(name)

    # 设置 Logger 自身的最低级别为所有 Handler 中最低的那个
    # Logger 级别是"第一道过滤", Handler 级别是"第二道过滤"
    logger.setLevel(min(console_level, file_level))

    # 防止重复添加 Handler (在模块被多次导入时会触发)
    if logger.handlers:
        return logger

    # --- Handler 1: 控制台输出 ---
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(console_level)

    # 控制台格式: 彩色友好, 包含时间、级别、模块名
    console_formatter = logging.Formatter(
        fmt="%(asctime)s [%(levelname)-8s] %(name)s:%(lineno)d - %(message)s",
        datefmt="%H:%M:%S"  # 控制台只显示时分秒, 更简洁
    )
    console_handler.setFormatter(console_formatter)

    # --- Handler 2: 滚动文件输出 ---
    # RotatingFileHandler: 文件超过 maxBytes 时自动轮转
    # backupCount: 保留最近 N 个备份文件 (app.log, app.log.1, app.log.2...)
    log_file = os.path.join(log_dir, f"{name.replace('.', '_')}.log")
    file_handler = logging.handlers.RotatingFileHandler(
        filename=log_file,
        maxBytes=10 * 1024 * 1024,  # 每个文件最大 10MB
        backupCount=5,               # 保留 5 个备份
        encoding="utf-8",            # 明确指定编码, 防止中文乱码
    )
    file_handler.setLevel(file_level)

    # 文件格式: 详细, 包含完整日期时间、进程/线程 ID
    file_formatter = logging.Formatter(
        fmt=(
            "%(asctime)s | %(levelname)-8s | %(process)d:%(thread)d | "
            "%(name)s:%(funcName)s:%(lineno)d | %(message)s"
        ),
        datefmt="%Y-%m-%d %H:%M:%S"
    )
    file_handler.setFormatter(file_formatter)

    # --- Handler 3: 定时轮转 (按日期) ---
    # TimedRotatingFileHandler: 每天午夜创建新文件
    daily_log_file = os.path.join(log_dir, f"{name.replace('.', '_')}_daily.log")
    daily_handler = logging.handlers.TimedRotatingFileHandler(
        filename=daily_log_file,
        when="midnight",      # 轮转时间点: midnight (每天), H (每小时), W0 (每周一)
        interval=1,           # 每 1 天轮转一次
        backupCount=30,       # 保留 30 天的日志
        encoding="utf-8",
        utc=True,             # 使用 UTC 时间计算轮转点 (生产推荐, 避免夏令时问题)
    )
    daily_handler.setLevel(logging.INFO)
    daily_handler.setFormatter(file_formatter)

    # 将所有 Handler 注册到 Logger
    logger.addHandler(console_handler)
    logger.addHandler(file_handler)
    logger.addHandler(daily_handler)

    return logger


# --- 使用演示 ---
logger = setup_production_logger(
    name="myapp.core",
    log_dir="demo_logs",
    console_level=logging.DEBUG,
    file_level=logging.WARNING,
)

print("=== 日志系统演示 ===\n")

# 不同级别的日志
logger.debug("调试信息: 变量 x=%d, y=%s", 42, "hello")     # 只出现在控制台
logger.info("服务启动成功, 监听端口 8080")                   # 只出现在控制台
logger.warning("磁盘使用率已超过 80%%")                       # 控制台 + 文件
logger.error("数据库连接失败: %s", "Connection refused")      # 控制台 + 文件

# exception: 自动附加当前异常的堆栈跟踪 (在 except 块中使用!)
try:
    result = 1 / 0
except ZeroDivisionError:
    logger.exception("发生了除零错误, 完整堆栈:")  # 控制台 + 文件

logger.critical("系统内存耗尽, 即将崩溃!")  # 最高级别

# ============================================================
# 演示: 结构化日志 (JSON 格式) - 与日志聚合系统集成的必备实践
# ============================================================

import json as json_module

class JsonFormatter(logging.Formatter):
    """
    将日志格式化为 JSON 字符串。
    在使用 ELK Stack, Grafana Loki, Datadog 等日志聚合平台时必不可少。
    JSON 日志可以被这些系统自动解析和索引, 支持复杂查询。
    """
    def format(self, record: logging.LogRecord) -> str:
        # LogRecord 包含了关于日志事件的所有信息
        log_data = {
            "timestamp": datetime.utcnow().isoformat() + "Z",
            "level":     record.levelname,
            "logger":    record.name,
            "message":   record.getMessage(),
            "module":    record.module,
            "function":  record.funcName,
            "line":      record.lineno,
            "thread_id": record.thread,
            "process_id": record.process,
        }
        # 如果存在异常信息, 将其序列化为字符串
        if record.exc_info:
            log_data["exception"] = self.formatException(record.exc_info)
        return json_module.dumps(log_data, ensure_ascii=False)


# 配置 JSON 格式的日志
json_logger = logging.getLogger("myapp.json")
json_logger.setLevel(logging.DEBUG)
json_handler = logging.StreamHandler(sys.stdout)
json_handler.setFormatter(JsonFormatter())
json_logger.addHandler(json_handler)

print("\n=== JSON 结构化日志输出 ===")
json_logger.info("用户登录成功")

# 清理演示文件
import shutil
if os.path.exists("demo_logs"):
    shutil.rmtree("demo_logs")
```

------

## 11.6 weakref: 弱引用与内存感知缓存

### 引用计数与垃圾回收基础

```
Python 内存管理 - 引用计数机制:

  obj = MyObject()    ← obj 持有对 MyObject 实例的"强引用"
                        MyObject 实例的引用计数: 1

  other = obj         ← other 也持有强引用
                        引用计数: 2

  del obj             ← 引用计数: 1 (还有 other)
  del other           ← 引用计数: 0 → GC 立即回收内存

  弱引用 (weakref) 的特殊性:
    weak = weakref.ref(obj)
                        引用计数: 不增加! 仍为 1
    del obj            ← 引用计数变为 0 → GC 回收
    weak()             ← 返回 None (对象已被回收)
```

**核心价值**: 弱引用允许你**持有一个对象的引用而不阻止它被垃圾回收**。这对于实现**缓存** (Cache) 至关重要: 缓存应该在内存压力大时自动让出空间, 而不是强制持有所有缓存对象导致内存泄漏。

```python
import weakref
import gc

# ============================================================
# 演示 1: weakref.ref 基础 - 弱引用不阻止 GC
# ============================================================

class HeavyResource:
    """模拟一个占用大量内存的资源对象 (如大型图像, 数据集)。"""
    def __init__(self, name: str, data_size_mb: int):
        self.name = name
        # 分配模拟数据 (真实场景可能是大型 NumPy 数组)
        self._data = bytearray(data_size_mb * 1024)  # 模拟内存占用
        print(f"  [HeavyResource] '{name}' 已创建 ({data_size_mb} KB 数据)")

    def __del__(self):
        # __del__ 在对象被 GC 回收时调用, 用于演示回收时机
        print(f"  [HeavyResource] '{self.name}' 已被 GC 回收!")

    def process(self) -> str:
        return f"处理结果来自 '{self.name}'"


print("=== 弱引用基础演示 ===\n")

# 创建对象并建立强引用 + 弱引用
resource = HeavyResource("image_001", 512)
weak_ref = weakref.ref(resource)  # 创建弱引用, 引用计数不变

print(f"弱引用调用 (对象存活): {weak_ref()}")          # 返回对象本身
print(f"对象是否存活: {weak_ref() is not None}")       # True

# 删除强引用 -> 引用计数归零 -> GC 立即回收
print("\n删除强引用...")
del resource

# 强制触发垃圾回收 (通常 CPython 会立即回收, 但显式调用更明确)
gc.collect()

print(f"\n弱引用调用 (对象已回收): {weak_ref()}")      # 返回 None
print(f"对象是否存活: {weak_ref() is not None}")       # False

# ============================================================
# 演示 2: WeakValueDictionary - 自动失效的对象缓存池
# ============================================================

print("\n\n=== WeakValueDictionary: 内存感知缓存池 ===\n")

class ResourceCache:
    """
    基于 WeakValueDictionary 的对象缓存池。

    设计特点:
      - 缓存命中时直接返回已有对象 (避免重复创建)
      - 当外部不再持有对象的强引用时, 缓存条目自动消失
      - 缓存本身不会阻止 GC 回收对象, 避免内存泄漏

    对比普通字典缓存:
      - 普通 dict: 缓存持有强引用 → 对象永不被 GC → 内存只增不减 → 内存泄漏!
      - WeakValueDictionary: 缓存不持有强引用 → 外部不用时自动回收 → 内存安全
    """
    def __init__(self):
        # WeakValueDictionary: 键是强引用, 值是弱引用
        # 当值对象没有其他强引用时, 该键值对自动从字典中删除
        self._cache = weakref.WeakValueDictionary()
        self._miss_count = 0   # 缓存未命中次数 (实际创建了新对象)
        self._hit_count  = 0   # 缓存命中次数 (复用了已有对象)

    def get(self, resource_id: str, size_kb: int = 64) -> HeavyResource:
        """获取资源, 优先从缓存返回。"""
        if resource_id in self._cache:
            # 缓存命中: 返回已有对象
            self._hit_count += 1
            print(f"  [缓存] ✅ 命中: '{resource_id}'")
            return self._cache[resource_id]
        else:
            # 缓存未命中: 创建新对象并缓存
            self._miss_count += 1
            print(f"  [缓存] ❌ 未命中: '{resource_id}', 正在创建...")
            resource = HeavyResource(resource_id, size_kb)
            self._cache[resource_id] = resource  # 存入弱引用字典
            return resource

    @property
    def stats(self) -> dict:
        return {
            "cache_size":  len(self._cache),
            "hit_count":   self._hit_count,
            "miss_count":  self._miss_count,
            "hit_rate":    (self._hit_count / max(1, self._hit_count + self._miss_count) * 100),
        }


cache = ResourceCache()

# 第一次访问: 缓存未命中, 创建新对象
r1 = cache.get("model_resnet50", 1024)

# 第二次访问相同 ID: 缓存命中, 复用对象
r2 = cache.get("model_resnet50", 1024)
print(f"  r1 is r2: {r1 is r2}")  # True: 是同一个对象

# 访问不同资源
r3 = cache.get("model_vgg16", 512)

print(f"\n当前缓存状态: {cache.stats}")

# 释放 r1 和 r2 的强引用
# WeakValueDictionary 中 "model_resnet50" 对应的弱引用将自动失效
print("\n释放 r1 和 r2...")
del r1, r2
gc.collect()

print(f"GC 后缓存状态: {cache.stats}")
# 现在 cache_size 应该减少了 (model_resnet50 被回收)

# ============================================================
# 演示 3: weakref.finalize - 对象销毁时的回调
# ============================================================

print("\n\n=== weakref.finalize: 析构回调 ===\n")

class DatabaseConnection:
    """模拟数据库连接, 演示 finalize 确保资源清理。"""
    def __init__(self, conn_str: str):
        self.conn_str = conn_str
        self._is_connected = True
        print(f"  [DB] 连接已建立: {conn_str}")

    def close(self):
        if self._is_connected:
            self._is_connected = False
            print(f"  [DB] 连接已关闭: {self.conn_str}")


conn = DatabaseConnection("postgresql://localhost/mydb")

# weakref.finalize: 当 conn 对象被 GC 回收时, 自动调用 conn.close
# 这是一种安全网 (Safety Net), 防止资源泄漏
# 注意: 不应替代显式的 close() 调用, 而是作为兜底保障
finalizer = weakref.finalize(conn, conn.close)

print(f"finalizer 是否存活: {finalizer.alive}")

del conn
gc.collect()

print(f"finalizer 是否存活: {finalizer.alive}")  # False, 已触发
```

------

## 11.7 高性能数据结构三件套: deque, bisect, heapq

### 11.7.1 collections.deque: 双端队列

#### list vs deque 性能对比

| 操作                   | `list`   | `deque`      | 说明                     |
| ---------------------- | -------- | ------------ | ------------------------ |
| `append(x)` (右端)     | O(1)*    | O(1)         | list 均摊 O(1)           |
| `appendleft(x)` (左端) | O(n)     | **O(1)**     | list 需移动所有元素!     |
| `pop()` (右端)         | O(1)     | O(1)         | 相同                     |
| `popleft()` (左端)     | **O(n)** | **O(1)**     | 关键差异!                |
| `insert(i, x)` (中间)  | O(n)     | O(n)         | 相同                     |
| 随机访问 `[i]`         | O(1)     | O(n)         | deque 不支持高效随机访问 |
| 内存布局               | 连续数组 | 双向链表分块 | 各有优劣                 |

> `Note`: *性能点拨: 在万级数据下, `list.pop(0)` 每次需要将所有剩余元素向前移动一位 (O(n) 内存复制), 而 `deque.popleft()` 只需更新两个指针 (O(1))。在处理 10 万个元素时, `deque.popleft()` 比 `list.pop(0)` 快约 **1000 倍**。*

```python
from collections import deque
import time
import timeit

# ============================================================
# 演示 1: list.pop(0) vs deque.popleft() 性能对比
# ============================================================

n = 50000  # 测试规模

# list.pop(0) 性能测试
list_time = timeit.timeit(
    stmt="""
while lst:
    lst.pop(0)
""",
    setup=f"lst = list(range({n}))",
    number=1
)

# deque.popleft() 性能测试
deque_time = timeit.timeit(
    stmt="""
while dq:
    dq.popleft()
""",
    setup=f"from collections import deque; dq = deque(range({n}))",
    number=1
)

print(f"=== list.pop(0) vs deque.popleft() ({n} 个元素) ===")
print(f"  list.pop(0):     {list_time:.4f} 秒")
print(f"  deque.popleft(): {deque_time:.4f} 秒")
print(f"  性能比: deque 快 {list_time / deque_time:.0f}x")

# ============================================================
# 演示 2: deque 的核心特性与应用场景
# ============================================================

print("\n=== deque 核心 API 演示 ===\n")

# 初始化: 可以从任意可迭代对象创建
dq = deque([1, 2, 3, 4, 5])

# 双端操作
dq.append(6)          # 右端添加: [1,2,3,4,5,6]
dq.appendleft(0)      # 左端添加: [0,1,2,3,4,5,6]
print(f"双端添加后: {list(dq)}")

right = dq.pop()      # 右端弹出: 返回 6, deque 变为 [0,1,2,3,4,5]
left  = dq.popleft()  # 左端弹出: 返回 0, deque 变为 [1,2,3,4,5]
print(f"弹出元素: left={left}, right={right}")
print(f"弹出后: {list(dq)}")

# rotate: 循环旋转 (正数向右, 负数向左)
# 应用场景: 实现循环缓冲区、任务调度轮询
dq.rotate(2)   # 向右旋转 2 步: [4,5,1,2,3]
print(f"rotate(2): {list(dq)}")
dq.rotate(-2)  # 向左旋转 2 步: 还原为 [1,2,3,4,5]
print(f"rotate(-2): {list(dq)}")

# extend / extendleft: 批量添加
dq.extend([6, 7, 8])            # 从右端批量添加
dq.extendleft([0, -1])          # 从左端批量添加 (注意: 顺序被反转!)
print(f"extend 后: {list(dq)}")

# maxlen: 有界双端队列 (满时自动从另一端丢弃)
# 应用场景: 保留最近 N 条记录 (日志窗口, 移动平均窗口)
recent_logs = deque(maxlen=5)   # 只保留最近 5 条
for i in range(10):
    recent_logs.append(f"log-{i:02d}")
print(f"\nmaxlen=5 的滑动窗口 (共 10 条): {list(recent_logs)}")
# 输出: ['log-05', 'log-06', 'log-07', 'log-08', 'log-09']

# ============================================================
# 演示 3: deque 实现生产者-消费者滑动窗口
# ============================================================

print("\n=== 实时流量监控: 最近 60 秒请求数 ===")

# 场景: 监控 API 每秒的请求量, 始终保持最近 60 秒的数据
traffic_window = deque(maxlen=60)

import random
for second in range(90):  # 模拟 90 秒的流量数据
    requests_per_second = random.randint(100, 1000)
    traffic_window.append(requests_per_second)

avg_rps = sum(traffic_window) / len(traffic_window)
max_rps = max(traffic_window)
print(f"最近 {len(traffic_window)} 秒平均 RPS: {avg_rps:.0f}")
print(f"最近 {len(traffic_window)} 秒峰值 RPS: {max_rps}")
```

### 11.7.2 bisect: 有序列表的高效插入

**核心问题**: 如果你有一个已排序的列表, 如何在插入新元素后保持有序?

- 朴素方法: 插入后调用 `sort()` → O(n log n), 每次插入代价高
- `bisect.insort()`: 二分查找插入位置 → O(log n) 查找 + O(n) 移动, 总体 O(n), 但**无需重排序**

```python
import bisect

# ============================================================
# 演示: bisect 的核心函数
# ============================================================

print("=== bisect: 有序列表操作 ===\n")

# --- bisect.bisect_left vs bisect.bisect_right ---
sorted_scores = [60, 70, 70, 80, 90, 95, 100]

target = 70
# bisect_left:  返回最左边的合法插入位置 (在相等元素的左侧)
# bisect_right: 返回最右边的合法插入位置 (在相等元素的右侧, 默认行为)
left_pos  = bisect.bisect_left(sorted_scores, target)
right_pos = bisect.bisect_right(sorted_scores, target)

print(f"有序列表: {sorted_scores}")
print(f"查找值 {target}: bisect_left={left_pos}, bisect_right={right_pos}")
# left=1 (在第一个 70 之前), right=3 (在最后一个 70 之后)

# --- bisect.insort: 插入并保持有序 ---
new_score = 75
bisect.insort(sorted_scores, new_score)  # 等价于 insort_right (默认)
print(f"\n插入 {new_score} 后: {sorted_scores}")
# 输出: [60, 70, 70, 75, 80, 90, 95, 100]

# ============================================================
# 演示: bisect 实现成绩分级系统 (经典应用)
# ============================================================

print("\n=== 成绩分级系统 ===")

# 分级边界 (已排序!): [60, 70, 80, 90] 将分数空间划分为 5 段
grade_boundaries = [60, 70, 80, 90]
grade_labels     = ["F", "D", "C", "B", "A"]
#   < 60  → index 0 → F
#   60-69 → index 1 → D
#   70-79 → index 2 → C
#   80-89 → index 3 → B
#   >= 90 → index 4 → A

def get_grade(score: int) -> str:
    """使用 bisect 将分数映射到等级, O(log n) 时间复杂度。"""
    # bisect_right 返回值即为 grade_labels 的索引
    idx = bisect.bisect_right(grade_boundaries, score)
    return grade_labels[idx]

test_scores = [45, 60, 72, 85, 90, 100, 59, 70]
print(f"{'分数':>6} {'等级':>6}")
print("-" * 14)
for score in test_scores:
    print(f"{score:>6} {get_grade(score):>6}")

# ============================================================
# 演示: 实时排行榜维护 (insort 的生产场景)
# ============================================================

print("\n=== 实时竞技排行榜 (保持有序) ===")

leaderboard = []  # 升序排列: 最后一个是最高分

player_scores = [
    ("Alice",  9500), ("Bob",   7200), ("Charlie", 8800),
    ("Diana",  9100), ("Eve",   6500), ("Frank",   9800),
]

for name, score in player_scores:
    # insort 在 O(log n) 查找位置后执行插入, 始终保持列表有序
    # 避免了每次 append 后调用 sort() 的 O(n log n) 代价
    bisect.insort(leaderboard, (score, name))  # 元组先按第一个元素比较
    print(f"  {name} 加入: 当前排行 (后 3 名) = {leaderboard[-3:]}")

print(f"\n最终前 3 名:")
for rank, (score, name) in enumerate(reversed(leaderboard[:3+len(leaderboard)]), 1):
    print(f"  #{rank}: {name} ({score})")
    if rank >= 3:
        break
```

### 11.7.3 heapq: 堆与优先队列

**堆 (Heap)** 是一种特殊的完全二叉树, 满足"堆性质": 父节点的值总是 ≤ (最小堆) 或 ≥ (最大堆) 其子节点。Python 的 `heapq` 实现的是**最小堆 (Min-Heap)**。

```
最小堆内存布局 (以列表 [1,3,5,7,9,8,6] 为例):

         1           ← 堆顶 (最小值), 对应 list[0]
        / \
       3   5
      / \ / \
     7  9 8  6

列表形式: [1, 3, 5, 7, 9, 8, 6]
索引:      0  1  2  3  4  5  6

父子关系:
  父节点 i 的左子节点: 2*i + 1
  父节点 i 的右子节点: 2*i + 2
  子节点 i 的父节点:  (i-1) // 2

核心时间复杂度:
  heappush (插入):   O(log n)  ← 向上冒泡 (sift up)
  heappop  (弹出最小值): O(log n)  ← 向下沉降 (sift down)
  heapify  (建堆):   O(n)      ← 比逐个 push 更高效
  查看最小值 [0]:    O(1)      ← 堆顶就是最小值
import heapq

# ============================================================
# 演示 1: heapq 基础操作
# ============================================================

print("=== heapq 基础: 最小堆 ===\n")

# heapq.heapify: 将普通列表原地转换为堆 (O(n) 时间, 比逐个 push 更高效)
data = [9, 3, 7, 1, 5, 8, 2, 6, 4]
heapq.heapify(data)
print(f"heapify 后 (堆): {data}")
print(f"堆顶 (最小值): {data[0]}")  # 始终是最小值

# heapq.heappush: 向堆中插入元素 (O(log n))
heapq.heappush(data, 0)           # 插入比当前最小值更小的元素
heapq.heappush(data, 10)          # 插入较大元素
print(f"\npush(0) 和 push(10) 后: {data}")
print(f"新堆顶: {data[0]}")  # 0 成为新最小值

# heapq.heappop: 弹出并返回最小元素 (O(log n))
# 弹出后堆自动重新排列以维持堆性质
while data:
    smallest = heapq.heappop(data)
    print(f"  heappop: {smallest}")

# ============================================================
# 演示 2: heapq.nlargest / nsmallest - 求 Top-K
# ============================================================

print("\n=== Top-K 问题: nlargest / nsmallest ===\n")

# 场景: 从百万级销售数据中找出 Top 10 畅销品
sales_data = [
    {"product": "商品A", "sales": 15000},
    {"product": "商品B", "sales": 3200},
    {"product": "商品C", "sales": 87000},
    {"product": "商品D", "sales": 42000},
    {"product": "商品E", "sales": 9800},
    {"product": "商品F", "sales": 63000},
    {"product": "商品G", "sales": 5500},
    {"product": "商品H", "sales": 95000},
    {"product": "商品I", "sales": 27000},
    {"product": "商品J", "sales": 71000},
]

# nlargest(n, iterable, key): 返回最大的 n 个元素
# 时间复杂度: O(n log k), 远优于排序后切片的 O(n log n)
# 当 k << n 时 (如找 Top 10 in 10 million), 性能优势极大
top3 = heapq.nlargest(3, sales_data, key=lambda x: x["sales"])
print("Top 3 畅销品:")
for rank, item in enumerate(top3, 1):
    print(f"  #{rank}: {item['product']} - {item['sales']:,} 件")

# ============================================================
# 演示 3: 优先队列 - 任务调度系统
# ============================================================

print("\n=== 优先队列: 任务调度系统 ===\n")

class TaskScheduler:
    """
    基于堆实现的优先队列任务调度器。

    设计细节:
    - 堆存储元组: (priority, sequence, task_name, callback)
    - priority: 数值越小优先级越高 (最小堆特性)
    - sequence: 相同优先级时按任务加入顺序排列 (FIFO 保证)
                必须加入 sequence 是因为: 如果 priority 相同, Python 会
                继续比较元组的下一个元素, 若 task_name 不可比较则抛 TypeError
    """
    def __init__(self):
        self._heap    = []
        self._counter = 0  # 序列号, 保证相同优先级的任务按 FIFO 顺序执行

    def add_task(self, priority: int, task_name: str, callback=None):
        """
        添加任务。

        Args:
            priority:  优先级数值, 越小越优先 (建议使用 1-10)
            task_name: 任务描述
            callback:  任务执行函数
        """
        # 元组设计: (priority, sequence, name, callback)
        # sequence 打破相同 priority 时的平局, 保证确定性排序
        entry = (priority, self._counter, task_name, callback)
        heapq.heappush(self._heap, entry)
        self._counter += 1
        print(f"  [调度器] 添加任务: '{task_name}' (优先级: {priority})")

    def run_next(self) -> str | None:
        """弹出并执行优先级最高的任务。"""
        if not self._heap:
            return None
        priority, _, task_name, callback = heapq.heappop(self._heap)
        if callback:
            callback()
        print(f"  [调度器] 执行任务: '{task_name}' (优先级: {priority})")
        return task_name

    def run_all(self):
        """按优先级顺序执行所有任务。"""
        print("\n--- 开始执行所有任务 ---")
        while self._heap:
            self.run_next()
        print("--- 所有任务完成 ---")


scheduler = TaskScheduler()

# 乱序添加任务
scheduler.add_task(5, "发送营销邮件")
scheduler.add_task(1, "⚠️  安全漏洞修复 (紧急)")
scheduler.add_task(3, "生成日报报告")
scheduler.add_task(1, "⚠️  数据库备份失败恢复 (紧急)")
scheduler.add_task(2, "处理支付回调")
scheduler.add_task(4, "图片压缩任务")

scheduler.run_all()
# 执行顺序应为: 优先级 1 (按加入顺序) → 2 → 3 → 4 → 5
```

------

## 11.8 decimal: 高精度十进制浮点运算

### 浮点数的本质缺陷

计算机使用**二进制浮点数** (IEEE 754) 表示小数。但许多十进制小数 (如 0.1) **无法被精确表示为二进制分数**, 就像 1/3 在十进制中无法被有限小数精确表示一样。

$$0.1_{10} = 0.0001100110011\overline{0011}_{2} \quad \text{(无限循环二进制小数)}$$

这个微小的表示误差在金融计算中会导致严重问题。

#### float vs decimal 核心对比

| 特性               | `float` (IEEE 754)         | `decimal.Decimal`             |
| ------------------ | -------------------------- | ----------------------------- |
| 底层表示           | 二进制浮点 (base-2)        | 十进制浮点 (base-10)          |
| 精度               | 约 15-17 位有效数字 (固定) | 任意精度 (可配置, 默认 28 位) |
| `0.1 + 0.2 == 0.3` | ❌ False                    | ✅ True                        |
| 性能               | 极快 (硬件 FPU 加速)       | 慢 10-100 倍 (软件实现)       |
| 内存占用           | 8 字节                     | 约 200 字节                   |
| 适用场景           | 科学计算, 图形渲染         | **金融, 货币, 税务, 对账**    |
| 舍入控制           | 无                         | 8 种舍入模式                  |

```python
import decimal
from decimal import Decimal, getcontext, localcontext, ROUND_HALF_EVEN, ROUND_HALF_UP, ROUND_DOWN

# ============================================================
# 演示 1: 浮点误差复现 vs Decimal 精确计算
# ============================================================

print("=== 浮点精度问题演示 ===\n")

# --- 经典案例: 0.1 + 0.2 ---
float_result = 0.1 + 0.2
print(f"float:   0.1 + 0.2 = {float_result}")
print(f"float:   0.1 + 0.2 == 0.3: {float_result == 0.3}")
print(f"float:   repr(0.1) = {repr(0.1)}")  # 显示完整的二进制近似值

# Decimal 字符串初始化 vs 浮点数初始化
decimal_correct   = Decimal("0.1") + Decimal("0.2")  # ← 正确: 从字符串创建
decimal_incorrect = Decimal(0.1)   + Decimal(0.2)    # ← 错误: 继承了浮点数的误差!

print(f"\nDecimal (字符串): 0.1 + 0.2 = {decimal_correct}")
print(f"Decimal (字符串): == 0.3: {decimal_correct == Decimal('0.3')}")
print(f"Decimal (浮点数): 0.1 + 0.2 = {decimal_incorrect}")  # 仍有误差!
print(f"Decimal (浮点数): repr = {repr(Decimal(0.1))}")       # 暴露了 float 的真实值

# ============================================================
# 演示 2: 精度上下文控制
# ============================================================

print("\n=== 精度上下文控制 ===\n")

# getcontext(): 获取当前线程的十进制上下文
ctx = getcontext()
print(f"默认精度 (prec): {ctx.prec}")           # 28 位有效数字
print(f"默认舍入模式: {ctx.rounding}")           # ROUND_HALF_EVEN

# --- 全局修改精度 ---
getcontext().prec = 50  # 设置为 50 位有效数字

# 演示高精度计算: π 的近似值 (使用 arctan 公式)
one    = Decimal(1)
three  = Decimal(3)
# 这不是精确的 π, 只是演示高精度 Decimal 计算
high_precision_div = one / three
print(f"\n1/3 (50 位精度): {high_precision_div}")

# 恢复默认精度
getcontext().prec = 28

# --- localcontext: 临时修改精度 (推荐方式) ---
# 在特定计算块中使用不同精度, 不影响其他代码
# 类似于临时修改 locale 设置
print("\n使用 localcontext 临时提高精度:")
with localcontext() as ctx:
    ctx.prec = 60  # 在此 with 块内使用 60 位精度
    result = Decimal(2).sqrt()  # 计算 √2
    print(f"  √2 (60 位精度): {result}")
# 退出 with 块后, 精度自动恢复为 28
result_default = Decimal(2).sqrt()
print(f"√2 (默认 28 位): {result_default}")

# ============================================================
# 演示 3: 舍入策略在财务计算中的应用
# ============================================================

print("\n=== 舍入策略 (财务场景) ===\n")

# 不同舍入模式说明:
# ROUND_HALF_EVEN  (银行家舍入): 0.5 时向最近的偶数舍入
#                                  避免统计上的系统性偏差, 国际财务标准
# ROUND_HALF_UP    (四舍五入):   0.5 时向正无穷方向舍入 (大众认知的四舍五入)
# ROUND_DOWN       (截断):       直接截断, 向零方向舍入
# ROUND_UP         (进位):       向远离零的方向舍入
# ROUND_CEILING    (上取整):     向正无穷方向舍入
# ROUND_FLOOR      (下取整):     向负无穷方向舍入

# quantize: 将 Decimal 舍入到指定精度
# 参数: Decimal('0.01') 表示保留 2 位小数
two_places = Decimal("0.01")

test_values = [
    Decimal("2.345"), Decimal("2.355"), Decimal("2.5"),
    Decimal("-2.5"),  Decimal("2.500001"),
]

print(f"{'原始值':<12} {'HALF_EVEN':>12} {'HALF_UP':>10} {'DOWN':>8}")
print("-" * 44)
for val in test_values:
    r_even = val.quantize(two_places, rounding=ROUND_HALF_EVEN)
    r_up   = val.quantize(two_places, rounding=ROUND_HALF_UP)
    r_down = val.quantize(two_places, rounding=ROUND_DOWN)
    print(f"{str(val):<12} {str(r_even):>12} {str(r_up):>10} {str(r_down):>8}")

# ============================================================
# 演示 4: 财务对账单完整示例
# ============================================================

print("\n=== 财务对账单: 高精度累加与税费计算 ===\n")

# 模拟订单明细 (金额使用字符串初始化 Decimal!)
orders = [
    {"id": "ORD-001", "amount": "1299.99", "qty": 2},
    {"id": "ORD-002", "amount": "59.90",   "qty": 5},
    {"id": "ORD-003", "amount": "3888.00", "qty": 1},
    {"id": "ORD-004", "amount": "199.50",  "qty": 3},
    {"id": "ORD-005", "amount": "0.99",    "qty": 100},
]

TAX_RATE      = Decimal("0.06")   # 6% 增值税
DISCOUNT_RATE = Decimal("0.95")   # 95 折优惠

print(f"{'订单':>8} {'单价':>10} {'数量':>6} {'小计':>12}")
print("-" * 40)

total_before_discount = Decimal("0")
for order in orders:
    unit_price = Decimal(order["amount"])   # 从字符串创建, 精确!
    qty        = Decimal(order["qty"])
    subtotal   = unit_price * qty
    total_before_discount += subtotal
    print(f"{order['id']:>8} {str(unit_price):>10} {order['qty']:>6} {str(subtotal):>12}")

# 应用折扣 (结果可能有很多小数位)
total_after_discount = total_before_discount * DISCOUNT_RATE

# 计算增值税 (在折扣后的金额上计算)
tax_amount = total_after_discount * TAX_RATE

# 最终应付金额
final_amount = total_after_discount + tax_amount

# 舍入到分 (2 位小数), 使用银行家舍入 (国际标准)
final_rounded = final_amount.quantize(Decimal("0.01"), rounding=ROUND_HALF_EVEN)

print("=" * 40)
print(f"{'折扣前合计':>20}: ¥{total_before_discount}")
print(f"{'9.5 折后':>20}: ¥{total_after_discount}")
print(f"{'增值税 (6%)':>20}: ¥{tax_amount.quantize(Decimal('0.01'), rounding=ROUND_HALF_EVEN)}")
print(f"{'最终应付 (舍入)':>20}: ¥{final_rounded}")

# 对比: 如果使用 float 计算会有什么问题
float_total = sum(float(o["amount"]) * o["qty"] for o in orders)
float_final = float_total * float(DISCOUNT_RATE) * (1 + float(TAX_RATE))
print(f"\n[警告] float 计算结果: ¥{float_final:.10f}")
print(f"       Decimal 结果:    ¥{float(final_rounded):.10f}")
print(f"       误差:            ¥{abs(float_final - float(final_rounded)):.10f}")
```

------

## 课后练习题

### 练习 1: 多线程日志系统 (综合: threading + logging)

**任务**: 3 个线程并发工作, 每个线程的启动与结束都带时间戳地记录到文件中。

```python
import threading
import logging
import time
import random
import os

# ============================================================
# 多线程日志系统完整实现
# ============================================================

def setup_thread_safe_logger(log_file: str = "thread_demo.log") -> logging.Logger:
    """
    配置线程安全的日志器。
    logging 模块本身是线程安全的 (内置锁), 无需额外同步。
    关键: 多个线程共享同一个 Logger 实例是安全的。
    """
    logger = logging.getLogger("thread_demo")
    logger.setLevel(logging.DEBUG)

    if logger.handlers:
        return logger

    # 文件 Handler: 记录所有线程的日志
    file_handler = logging.FileHandler(log_file, encoding="utf-8", mode="w")
    file_handler.setLevel(logging.DEBUG)

    # 控制台 Handler
    console_handler = logging.StreamHandler()
    console_handler.setLevel(logging.INFO)

    # 格式中包含 %(threadName)s 自动记录线程名
    formatter = logging.Formatter(
        "%(asctime)s.%(msecs)03d | %(levelname)-8s | %(threadName)-20s | %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S"
    )
    file_handler.setFormatter(formatter)
    console_handler.setFormatter(formatter)

    logger.addHandler(file_handler)
    logger.addHandler(console_handler)
    return logger


def worker_thread(thread_id: int, logger: logging.Logger, work_items: int = 5):
    """
    工作线程函数: 模拟处理多个任务。

    设计要点:
    - 使用共享的 logger 记录日志 (线程安全)
    - 每个关键事件 (启动/任务开始/任务完成/结束) 都有时间戳
    - 模拟不同的处理时间 (随机 sleep), 反映真实并发场景
    """
    thread_name = threading.current_thread().name

    # 线程启动日志
    logger.info(f"Thread-{thread_id} 启动, 将处理 {work_items} 个任务")

    completed = 0
    failed    = 0

    for item_id in range(1, work_items + 1):
        task_name = f"Task-{thread_id}-{item_id:02d}"
        logger.debug(f"开始处理: {task_name}")

        # 模拟工作 (随机耗时)
        work_time = random.uniform(0.1, 0.8)
        time.sleep(work_time)

        # 模拟偶发错误
        if random.random() < 0.1:  # 10% 概率失败
            failed += 1
            logger.warning(f"{task_name} 处理失败 (模拟错误), 耗时 {work_time:.2f}s")
        else:
            completed += 1
            logger.info(f"{task_name} 处理成功, 耗时 {work_time:.2f}s")

    # 线程结束日志
    logger.info(
        f"Thread-{thread_id} 结束, "
        f"成功: {completed}/{work_items}, "
        f"失败: {failed}/{work_items}"
    )


LOG_FILE = "thread_demo.log"
logger = setup_thread_safe_logger(LOG_FILE)

logger.info("=" * 60)
logger.info("多线程日志演示系统启动")
logger.info("=" * 60)

# 创建 3 个工作线程
threads = []
for i in range(1, 4):
    t = threading.Thread(
        target=worker_thread,
        args=(i, logger, 4),
        name=f"WorkerThread-{i:02d}",  # 有意义的线程名会出现在日志中
        daemon=False
    )
    threads.append(t)

# 同时启动所有线程
start_time = time.perf_counter()
for t in threads:
    t.start()

# 等待所有线程完成
for t in threads:
    t.join()

elapsed = time.perf_counter() - start_time
logger.info(f"所有线程已完成, 总耗时: {elapsed:.2f}s")

print(f"\n日志文件已保存至: {LOG_FILE}")
print(f"日志行数: {len(open(LOG_FILE).readlines())}")

# 清理
if os.path.exists(LOG_FILE):
    os.remove(LOG_FILE)
```

------

### 练习 2: 二进制协议解析器 (综合: struct)

**任务**: 模拟解析一个自定义二进制协议报文。

```python
import struct
import hashlib

# ============================================================
# 自定义二进制协议:
#
# 帧格式 (总计 29 字节):
#   偏移  大小  类型    字段名      说明
#   0     4     uint32  magic       魔数: 0xDEADBEEF
#   4     1     uint8   version     协议版本
#   5     1     uint8   msg_type    消息类型 (1=心跳, 2=数据, 3=命令)
#   6     4     uint32  sequence    序列号 (递增)
#   10    4     uint32  timestamp   UNIX 时间戳
#   14    10    char[10] payload    有效载荷 (固定 10 字节, 不足补 \x00)
#   24    4     uint32  checksum    前 24 字节的 CRC32 校验码 (用于验证完整性)
#   28    1     uint8   end_marker  帧结束标记: 0xAA
# ============================================================

PROTOCOL_FORMAT = "!IBBIIs10I B"  # 暂不用, 手动分字段更清晰
MAGIC_NUMBER    = 0xDEADBEEF
END_MARKER      = 0xAA

FRAME_HEADER_FORMAT = "!IBBI"      # magic + version + msg_type + sequence
FRAME_META_FORMAT   = "I10sI B"    # timestamp + payload + checksum + end_marker
FULL_FRAME_FORMAT   = "!IBBIIs10sIB"  # 使用小写 s 表示字节串

# 正确的完整帧格式:
# ! = 网络字节序 (大端)
# I = uint32 (magic: 4字节)
# B = uint8  (version: 1字节)
# B = uint8  (msg_type: 1字节)
# I = uint32 (sequence: 4字节)
# I = uint32 (timestamp: 4字节)
# 10s = bytes (payload: 10字节)
# I = uint32 (checksum: 4字节)
# B = uint8  (end_marker: 1字节)
FRAME_FORMAT = "!IBBIIs10sIB"

# 计算帧大小
FRAME_SIZE = struct.calcsize(FRAME_FORMAT)
print(f"协议帧大小: {FRAME_SIZE} 字节")


def create_frame(
    version:  int,
    msg_type: int,
    sequence: int,
    timestamp: int,
    payload:  bytes,
) -> bytes:
    """
    构造符合协议规范的二进制帧。

    Args:
        version:   协议版本号
        msg_type:  消息类型 (1/2/3)
        sequence:  递增序列号
        timestamp: UNIX 时间戳
        payload:   有效载荷 (最多 10 字节, 不足用 0x00 填充)

    Returns:
        二进制帧字节串
    """
    # 将 payload 填充或截断为固定 10 字节
    padded_payload = payload[:10].ljust(10, b"\x00")

    # 先构造不含校验和的部分 (前 24 字节)
    header = struct.pack(
        "!IBBIIs10s",  # 不含 checksum 和 end_marker
        MAGIC_NUMBER,
        version,
        msg_type,
        sequence,
        timestamp,
        b"",           # 4字节的 I 需要一个空占位
        padded_payload,
    )
    # 修正: 重新构造前 24 字节用于计算校验和
    # 格式: ! I B B I I 10s = 4+1+1+4+4+10 = 24 字节
    data_for_checksum = struct.pack(
        "!IBBII10s",
        MAGIC_NUMBER,
        version,
        msg_type,
        sequence,
        timestamp,
        padded_payload,
    )

    # 计算 CRC32 校验码
    import zlib
    checksum = zlib.crc32(data_for_checksum) & 0xFFFFFFFF

    # 构造完整帧
    frame = data_for_checksum + struct.pack("!IB", checksum, END_MARKER)
    return frame


def parse_frame(raw_bytes: bytes) -> dict:
    """
    解析二进制帧, 返回结构化数据字典。
    包含完整性验证: 魔数检查 + CRC32 校验。
    """
    FRAME_TOTAL_FORMAT = "!IBBII10sIB"
    expected_size = struct.calcsize(FRAME_TOTAL_FORMAT)

    if len(raw_bytes) != expected_size:
        raise ValueError(f"帧长度错误: 期望 {expected_size} 字节, 实际 {len(raw_bytes)} 字节")

    # 解包所有字段
    magic, version, msg_type, sequence, timestamp, payload, checksum, end_marker = \
        struct.unpack(FRAME_TOTAL_FORMAT, raw_bytes)

    # 验证魔数
    if magic != MAGIC_NUMBER:
        raise ValueError(f"魔数不匹配: 期望 0x{MAGIC_NUMBER:08X}, 实际 0x{magic:08X}")

    # 验证结束标记
    if end_marker != END_MARKER:
        raise ValueError(f"结束标记错误: 期望 0x{END_MARKER:02X}, 实际 0x{end_marker:02X}")

    # 验证校验和
    import zlib
    data_for_checksum = raw_bytes[:24]  # 前 24 字节
    expected_checksum = zlib.crc32(data_for_checksum) & 0xFFFFFFFF
    if checksum != expected_checksum:
        raise ValueError(f"CRC32 校验失败: 期望 0x{expected_checksum:08X}, 实际 0x{checksum:08X}")

    return {
        "magic":      f"0x{magic:08X}",
        "version":    version,
        "msg_type":   {1: "HEARTBEAT", 2: "DATA", 3: "COMMAND"}.get(msg_type, "UNKNOWN"),
        "sequence":   sequence,
        "timestamp":  timestamp,
        "payload":    payload.rstrip(b"\x00").decode("utf-8", errors="replace"),
        "checksum":   f"0x{checksum:08X}",
        "integrity":  "✅ 通过",
    }


# --- 演示 ---
import time as time_module

print("\n=== 二进制协议演示 ===\n")

# 构造测试帧
test_frame = create_frame(
    version   = 2,
    msg_type  = 2,  # DATA 类型
    sequence  = 1001,
    timestamp = int(time_module.time()),
    payload   = b"Hello,IoT",
)

print(f"构造的二进制帧 (hex): {test_frame.hex()}")
print(f"帧字节数: {len(test_frame)}")

# 解析帧
parsed = parse_frame(test_frame)
print(f"\n解析结果:")
for key, value in parsed.items():
    print(f"  {key:<12}: {value}")

# 测试篡改检测
print("\n--- 模拟数据篡改检测 ---")
tampered_frame = bytearray(test_frame)
tampered_frame[20] ^= 0xFF  # 篡改 payload 中的一个字节
try:
    parse_frame(bytes(tampered_frame))
except ValueError as e:
    print(f"✅ 篡改被成功检测: {e}")
```

------

### 练习 3: 高精度财务对账单 (综合: decimal)

**任务**: 使用 `decimal` 处理带小数金额的高精度累加和舍入。

> **参考实现**: 完整的财务对账单已在 [11.8 节](https://claude.ai/chat/fedcd5c7-ca37-48e3-97a5-55b217d44b76#118-decimal-高精度十进制浮点运算) 的演示 4 中提供, 包含折扣计算、税费计算和银行家舍入。

**扩展挑战**: 在此基础上增加以下功能:

```python
from decimal import Decimal, getcontext, localcontext, ROUND_HALF_EVEN

getcontext().prec = 28

def calculate_installment(
    principal: str,
    annual_rate: str,
    months: int,
) -> list[dict]:
    """
    等额还款 (EMI) 计算器: 使用 Decimal 确保每期金额精确。

    公式: EMI = P * r * (1+r)^n / ((1+r)^n - 1)
    其中: P = 本金, r = 月利率, n = 期数

    Args:
        principal:   贷款本金 (字符串, 如 "100000.00")
        annual_rate: 年利率 (字符串, 如 "0.048" 表示 4.8%)
        months:      还款期数

    Returns:
        每期还款明细列表
    """
    P = Decimal(principal)
    annual_r = Decimal(annual_rate)
    monthly_r = annual_r / 12   # 月利率
    n = Decimal(months)

    # 计算月供: EMI = P * r * (1+r)^n / ((1+r)^n - 1)
    factor = (1 + monthly_r) ** months  # (1+r)^n, 使用高精度 Decimal 幂运算
    emi = P * monthly_r * factor / (factor - 1)
    emi = emi.quantize(Decimal("0.01"), rounding=ROUND_HALF_EVEN)

    # 生成还款明细表
    schedule = []
    balance = P
    total_interest = Decimal("0")

    for month in range(1, months + 1):
        interest   = (balance * monthly_r).quantize(Decimal("0.01"), rounding=ROUND_HALF_EVEN)
        principal_part = emi - interest

        # 最后一期: 调整以消除累积舍入误差
        if month == months:
            principal_part = balance
            emi_actual = principal_part + interest
        else:
            emi_actual = emi

        balance -= principal_part
        total_interest += interest

        schedule.append({
            "month":       month,
            "emi":         emi_actual,
            "principal":   principal_part,
            "interest":    interest,
            "balance":     balance.quantize(Decimal("0.01"), rounding=ROUND_HALF_EVEN),
        })

    return schedule


# 演示: 10 万元贷款, 年利率 4.8%, 分 12 期
schedule = calculate_installment("100000.00", "0.048", 12)

print("=== 等额还款计划表 ===\n")
print(f"{'期次':>4} {'月供':>12} {'还本金':>12} {'还利息':>10} {'剩余本金':>14}")
print("-" * 56)
for row in schedule:
    print(
        f"{row['month']:>4} "
        f"¥{row['emi']:>10} "
        f"¥{row['principal']:>10} "
        f"¥{row['interest']:>8} "
        f"¥{row['balance']:>12}"
    )

total_payment  = sum(r["emi"]      for r in schedule)
total_interest = sum(r["interest"] for r in schedule)
print("-" * 56)
print(f"{'合计':>4} ¥{total_payment:>10}           ¥{total_interest:>8}")
print(f"\n贷款总利息: ¥{total_interest} (利息占本金比例: {total_interest / Decimal('100000') * 100:.2f}%)")
```

------

## 本章要点回顾

| 模块/工具   | 核心记忆点                            | 生产陷阱                                   |
| ----------- | ------------------------------------- | ------------------------------------------ |
| `reprlib`   | 大对象的安全截断显示                  | 调试时忘用导致终端卡死                     |
| `pprint`    | `depth` 参数快速了解结构              | 生产代码不用 pprint (慢)                   |
| `textwrap`  | `dedent` 清理代码字符串缩进           | `fill` 会破坏原有换行                      |
| `Template`  | **用户提供模板时必须用它**            | `format()` 有格式注入漏洞                  |
| `struct`    | 网络协议用 `!` (大端)                 | `Decimal(float)` 继承误差                  |
| `threading` | IO 密集型有效, CPU 密集型无效         | 用 `sleep` 替代同步是反模式                |
| `logging`   | 三层架构: Logger/Handler/Formatter    | 重复添加 Handler 导致重复日志              |
| `weakref`   | 弱引用不增加引用计数                  | `WeakValueDictionary` 中存临时对象立即消失 |
| `deque`     | `popleft()` 是 O(1)                   | `deque[i]` 随机访问是 O(n)                 |
| `bisect`    | 保持有序列表的高效插入                | 插入后仍是 O(n) 移动操作                   |
| `heapq`     | 最小堆, `nlargest/nsmallest` 求 Top-K | Python 无原生最大堆, 需存负值              |
| `Decimal`   | 从字符串初始化!                       | `Decimal(float)` 继承浮点误差              |