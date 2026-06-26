# 第十章: Python 标准库概览

> **阅读须知**: 本章定位于"知其然, 更知其所以然"。每一个模块的引入, 都将从**工程问题出发**, 解释其存在的必要性, 并揭示生产环境中的隐性陷阱。

---

## 10.1 os 模块: 操作系统接口

### 为什么需要 os 模块?

**工程背景**: 当你的 Python 脚本需要在 Windows 服务器和 Linux 容器中同时运行时, 一个低级错误就足以让整个系统崩溃——路径分隔符。

```
Windows:  C:\Users\admin\data\file.txt   (使用反斜杠 \)
Linux:    /home/admin/data/file.txt      (使用正斜杠 /)
```

硬编码路径字符串是初学者最常见的跨平台缺陷来源。`os` 模块是 Python 与底层操作系统之间的**抽象屏障**。

---

### 10.1.1 路径管理: os.path 深度解析

#### 核心对比: 手动拼接 vs os.path.join

| 方式 | 代码示例 | Windows 结果 | Linux 结果 | 是否推荐 |
|------|----------|--------------|------------|----------|
| 手动字符串拼接 | `"data" + "/" + "file.txt"` | `data/file.txt` (错误) | `data/file.txt` (正确) | ❌ 禁止 |
| `os.path.join` | `os.path.join("data", "file.txt")` | `data\file.txt` (正确) | `data/file.txt` (正确) | ✅ 推荐 |
| `pathlib.Path` (现代写法) | `Path("data") / "file.txt"` | `data\file.txt` (正确) | `data/file.txt` (正确) | ✅ 首选 |

> `Note`: *`pathlib` 是 Python 3.4+ 引入的面向对象路径库, 是 `os.path` 的现代替代品。两者在生产代码中都很常见, 本章均会覆盖。*

```python
import os

# ============================================================
# 演示 1: os.path 核心函数全景图
# ============================================================

# --- 路径构建 ---
# os.path.join 会根据当前操作系统自动选择正确的分隔符
# 这是跨平台脚本编写的第一守则
base_dir = "/var/log"
app_name = "my_app"
filename = "error.log"

full_path = os.path.join(base_dir, app_name, filename)
# 预期输出 (Linux): /var/log/my_app/error.log
# 预期输出 (Windows): \var\log\my_app\error.log
print(f"完整路径: {full_path}")

# --- 路径解析 ---
example_path = "/home/user/projects/app/main.py"

# os.path.dirname: 提取路径中的目录部分 (去掉文件名)
directory = os.path.dirname(example_path)
print(f"目录部分: {directory}")          # 输出: /home/user/projects/app

# os.path.basename: 提取路径中的文件名部分 (去掉目录)
filename_only = os.path.basename(example_path)
print(f"文件名: {filename_only}")        # 输出: main.py

# os.path.split: 同时返回目录和文件名的元组, 等价于上面两步合并
dir_part, file_part = os.path.split(example_path)
print(f"分割结果: 目录={dir_part}, 文件={file_part}")

# os.path.splitext: 分离文件名和扩展名
name_without_ext, extension = os.path.splitext(filename_only)
print(f"文件主名: {name_without_ext}, 扩展名: {extension}")  # main, .py

# --- 路径状态查询 ---
current_script = __file__  # __file__ 是 Python 内置变量, 代表当前脚本的路径

# os.path.exists: 检查路径是否存在 (文件或目录均可)
print(f"当前脚本是否存在: {os.path.exists(current_script)}")  # True

# os.path.isfile vs os.path.isdir: 区分文件和目录
# 在自动化脚本中, 必须先判断类型再执行操作, 否则会引发异常
print(f"是否为文件: {os.path.isfile(current_script)}")  # True
print(f"是否为目录: {os.path.isdir(current_script)}")   # False

# os.path.getsize: 获取文件大小 (单位: 字节)
file_size_bytes = os.path.getsize(current_script)
print(f"文件大小: {file_size_bytes} 字节")

# --- 绝对路径处理 ---
# os.path.abspath: 将相对路径转换为绝对路径
# 这在日志记录和错误报告中至关重要, 因为相对路径依赖于工作目录 (CWD)
relative = "./config/settings.json"
absolute = os.path.abspath(relative)
print(f"绝对路径: {absolute}")

# os.getcwd(): 获取当前工作目录 (Current Working Directory)
# 注意: CWD 是执行脚本时所在的目录, 不是脚本文件所在的目录!
# 这是初学者最常见的混淆点之一
cwd = os.getcwd()
print(f"当前工作目录: {cwd}")
```

### 10.1.2 目录操作与环境变量

```python
import os

# ============================================================
# 演示 2: 目录创建与环境变量读取
# ============================================================

# --- 目录操作 ---
# os.makedirs: 递归创建多级目录
# exist_ok=True 的设计意图: 保证"幂等性" (idempotency)
# 即: 无论目录是否已存在, 脚本都能安全地继续运行
# 如果不加 exist_ok=True, 目录已存在时会抛出 FileExistsError
output_dir = os.path.join("output", "2024", "reports")
os.makedirs(output_dir, exist_ok=True)
print(f"目录已就绪: {output_dir}")

# os.listdir: 列出目录下的所有条目 (文件 + 子目录), 返回字符串列表
# 注意: 返回顺序不保证, 不适合需要排序的场景
entries = os.listdir(".")
print(f"当前目录内容 (前 5 项): {entries[:5]}")

# os.walk: 递归遍历目录树, 这是处理嵌套目录结构的核心工具
# 返回一个三元组生成器: (当前目录路径, 子目录列表, 文件列表)
# 设计上采用生成器模式, 对大型目录树友好 (内存按需加载)
print("\n--- 目录树遍历 ---")
for dirpath, dirnames, filenames in os.walk("."):
    # 控制遍历深度: 通过计算路径分隔符数量来估算层级
    depth = dirpath.count(os.sep)
    indent = "  " * depth  # 用缩进可视化层级关系
    print(f"{indent}[目录] {os.path.basename(dirpath)}/")
    for filename in filenames:
        print(f"{indent}  [文件] {filename}")
    if depth >= 1:  # 演示用: 只遍历 2 层, 避免输出过多
        break

# --- 环境变量 ---
# os.environ 是一个字典式对象, 存储了当前进程继承的所有环境变量
# 正确读取方式: 使用 .get() 并提供默认值, 避免 KeyError
# 这是 12-Factor App 原则中"配置外置"的核心实践
db_host = os.environ.get("DATABASE_HOST", "localhost")
db_port = os.environ.get("DATABASE_PORT", "5432")
secret_key = os.environ.get("SECRET_KEY", "dev-insecure-default-key")

print(f"\n数据库主机: {db_host}")
print(f"数据库端口: {db_port}")
# 安全警告: secret_key 在生产环境中绝不能使用默认值
# 下面的代码演示了如何在生产环境中强制要求环境变量存在
if secret_key == "dev-insecure-default-key":
    import warnings
    warnings.warn("SECRET_KEY 使用了不安全的默认值, 请在生产环境中设置该变量!", stacklevel=2)
```

> `Security Note`: *永远不要将密钥、密码、API Token 硬编码在源代码中。使用 `os.environ` 读取环境变量是最基础的安全实践。对于更复杂的配置管理, 可考虑 `python-dotenv` 或 HashiCorp Vault。*

---

## 10.2 shutil 与 glob: 高级文件系统工程

### 10.2.1 shutil: 高级文件操作

`shutil` (shell utilities) 提供了 `os` 模块所不具备的**高层文件操作**, 例如复制目录树、移动文件、创建归档包等。

| 函数 | 功能描述 | 是否递归 | 典型场景 |
|------|----------|----------|----------|
| `shutil.copy(src, dst)` | 复制文件内容和权限位 | 否 | 单文件备份 |
| `shutil.copy2(src, dst)` | 复制文件内容, 权限位和元数据 (时间戳) | 否 | 需保留时间戳的备份 |
| `shutil.copytree(src, dst)` | 递归复制整个目录树 | 是 | 项目目录备份 |
| `shutil.rmtree(path)` | 递归删除整个目录树 | 是 | 清理临时构建目录 |
| `shutil.move(src, dst)` | 移动文件或目录 | 是 | 文件归档整理 |
| `shutil.make_archive(...)` | 创建 zip/tar 归档文件 | 是 | 发布包打包 |
| `shutil.disk_usage(path)` | 查询磁盘使用情况 | - | 磁盘空间监控 |

```python
import shutil
import os

# ============================================================
# 演示 1: 目录递归复制与归档
# ============================================================

# --- 准备演示数据 ---
# 创建一个模拟的项目结构用于演示
demo_src = "demo_project_src"
os.makedirs(os.path.join(demo_src, "src"), exist_ok=True)
os.makedirs(os.path.join(demo_src, "tests"), exist_ok=True)
# 创建几个示例文件
for fname in ["main.py", "utils.py", "README.md"]:
    open(os.path.join(demo_src, fname), "w").close()

# --- copytree: 递归复制目录 ---
demo_dst = "demo_project_backup"
if os.path.exists(demo_dst):
    shutil.rmtree(demo_dst)  # 先清理旧备份, 因为 copytree 要求目标不存在

# Python 3.8+ 的 copytree 支持 dirs_exist_ok=True, 允许目标已存在
# ignore 参数: 使用 shutil.ignore_patterns 过滤不需要复制的文件
# 这在备份时排除 __pycache__, .git, *.pyc 等无关文件时非常有用
shutil.copytree(
    src=demo_src,
    dst=demo_dst,
    ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".git", "*.egg-info"),
    # dirs_exist_ok=True  # Python 3.8+ 取消注释使用
)
print(f"目录已备份至: {demo_dst}")

# --- make_archive: 创建归档压缩包 ---
# 参数说明:
#   base_name: 归档文件的名字 (不含扩展名)
#   format: 'zip', 'tar', 'gztar' (tar.gz), 'bztar' (tar.bz2), 'xztar'
#   root_dir: 作为归档根目录的路径
# 返回值: 最终创建的归档文件完整路径
archive_path = shutil.make_archive(
    base_name="demo_project_release_v1.0",  # 输出文件名前缀
    format="gztar",                          # 生产环境常用 .tar.gz 格式
    root_dir=".",                            # 以当前目录为根
    base_dir=demo_dst                        # 将 demo_dst 目录打包
)
print(f"归档文件已创建: {archive_path}")

# --- disk_usage: 磁盘使用量监控 ---
# 返回一个命名元组: (total, used, free), 单位均为字节
usage = shutil.disk_usage(".")
print(f"\n磁盘使用情况:")
print(f"  总容量: {usage.total / (1024**3):.2f} GB")
print(f"  已使用: {usage.used  / (1024**3):.2f} GB")
print(f"  可用:   {usage.free  / (1024**3):.2f} GB")
print(f"  使用率: {usage.used / usage.total * 100:.1f}%")

# --- 清理演示文件 ---
shutil.rmtree(demo_src, ignore_errors=True)   # ignore_errors=True: 即使出错也不抛异常
shutil.rmtree(demo_dst, ignore_errors=True)
if os.path.exists(archive_path):
    os.remove(archive_path)
print("\n演示文件已清理完毕.")
```

### 10.2.2 glob: 通配符文件批处理

`glob` 模块实现了 Unix shell 的通配符展开语义, 是进行批量文件处理的首选工具。

```python
import glob
import os

# ============================================================
# 演示: glob 通配符模式详解
# ============================================================

# 通配符规则速查:
# *     匹配任意数量的字符 (不含路径分隔符)
# ?     匹配单个任意字符
# [seq] 匹配 seq 中的任意一个字符
# **    匹配任意层级的目录 (需配合 recursive=True 使用)

# --- 场景 1: 获取当前目录下的所有 Python 文件 ---
py_files = glob.glob("*.py")
print(f"当前目录的 .py 文件: {py_files}")

# --- 场景 2: 递归搜索所有子目录中的日志文件 (生产运维场景) ---
# ** 配合 recursive=True 是处理嵌套目录最简洁的方式
# 等价于手动 os.walk + 文件名过滤
log_files = glob.glob("**/*.log", recursive=True)
print(f"\n所有子目录中的 .log 文件: {log_files}")

# --- 场景 3: 批量处理日志文件 (计算总大小) ---
# 这是一个完整的运维场景: 扫描日志, 汇报占用空间
total_log_size = 0
log_report = []

for log_path in glob.glob("/var/log/**/*.log", recursive=True):
    try:
        size = os.path.getsize(log_path)
        total_log_size += size
        log_report.append((log_path, size))
    except (OSError, PermissionError):
        # 跳过无权限访问的文件, 这在生产环境中非常重要
        # 不应因权限问题让整个脚本崩溃
        continue

# 按文件大小降序排列, 快速定位"大户"
log_report.sort(key=lambda x: x[1], reverse=True)

print(f"\n日志文件汇总报告:")
print(f"{'路径':<60} {'大小':>10}")
print("-" * 72)
for path, size in log_report[:10]:  # 只显示最大的 10 个
    print(f"{path:<60} {size/1024:>8.2f} KB")
print(f"\n日志文件总大小: {total_log_size / (1024**2):.2f} MB")

# --- 场景 4: 字符类通配符 ---
# 匹配 data1.csv, data2.csv, data3.csv 但不匹配 data10.csv
specific_files = glob.glob("data[1-3].csv")
print(f"\n特定编号的数据文件: {specific_files}")
```

> `Note`: *`glob.glob()` 返回的路径列表顺序取决于底层文件系统, 不保证有序。若需要确定性顺序, 始终在使用前调用 `sorted()`。*

---

## 10.3 sys 模块: 解释器内省与标准流

### 为什么 sys 不可或缺?

`sys` 模块提供了对 **Python 解释器运行时状态**的访问能力。理解 `sys` 是编写健壮的命令行工具、调试内存问题以及管理 Python 导入机制的基础。

### 10.3.1 sys.argv: 命令行参数解析基础

```python
import sys

# ============================================================
# 演示: sys.argv 的结构与索引逻辑
# ============================================================

# sys.argv 是一个字符串列表, 其结构如下:
#
#   命令行执行: python my_script.py input.txt --verbose
#
#   sys.argv[0] = "my_script.py"    <- 永远是脚本名 (或完整路径)
#   sys.argv[1] = "input.txt"       <- 第一个用户传入的参数
#   sys.argv[2] = "--verbose"       <- 第二个用户传入的参数
#
# 为什么 [0] 是脚本名?
# 这源于 C 语言的 main(int argc, char *argv[]) 约定:
# argv[0] 是程序名, 用于允许同一个二进制程序根据调用名称执行不同逻辑 (如 busybox)
# Python 继承了这一约定

print(f"脚本名 (argv[0]): {sys.argv[0]}")
print(f"参数总数 (含脚本名): {len(sys.argv)}")
print(f"用户传入的参数数量: {len(sys.argv) - 1}")

# 健壮的参数检查模式
if len(sys.argv) < 2:
    # 将错误信息输出到 stderr, 而非 stdout
    # 设计意图: 错误信息不应污染标准输出流, 使管道处理 (piping) 更干净
    print("用法: python script.py <input_file> [output_file]", file=sys.stderr)
    sys.exit(1)  # 退出码 1 表示"参数错误", 方便 Shell 脚本检测
```

### 10.3.2 标准流重定向

```python
import sys

# ============================================================
# 演示: stdin, stdout, stderr 的重定向技术
# ============================================================

# Python 的三个标准流对应操作系统的文件描述符:
#   sys.stdin  -> fd 0 (标准输入)
#   sys.stdout -> fd 1 (标准输出)
#   sys.stderr -> fd 2 (标准错误)

# --- 场景: 将所有 print 输出重定向到日志文件 ---
import io

original_stdout = sys.stdout  # 保存原始的 stdout 引用

# 创建一个内存缓冲区, 捕获所有输出
captured_output = io.StringIO()
sys.stdout = captured_output  # 将 stdout 替换为内存缓冲区

# 以下所有 print 调用都会写入 captured_output, 而非终端
print("这条消息被重定向到内存缓冲区")
print("不会显示在终端上")

sys.stdout = original_stdout  # 务必恢复原始 stdout, 否则终端会沉默

# 获取捕获的内容
captured_text = captured_output.getvalue()
print(f"捕获到的输出内容:\n---\n{captured_text}---")

# --- 正确的错误输出实践 ---
def process_file(filepath: str) -> None:
    """演示正确区分 stdout 和 stderr 的函数."""
    if not __import__("os").path.exists(filepath):
        # 错误信息必须写入 stderr
        # 这样在 Shell 中可以用 2>/dev/null 静默错误, 或 2>error.log 单独记录
        print(f"[ERROR] 文件不存在: {filepath}", file=sys.stderr)
        sys.exit(1)
    # 正常输出写入 stdout
    print(f"[INFO] 正在处理文件: {filepath}")
```

### 10.3.3 sys 其他关键属性

```python
import sys

# ============================================================
# 演示: sys 模块其他生产级常用属性
# ============================================================

# sys.version: 当前 Python 版本的完整字符串
print(f"Python 版本: {sys.version}")

# sys.version_info: 结构化的版本信息, 用于版本检测
# 这比解析字符串更可靠
if sys.version_info < (3, 8):
    print("警告: 本脚本需要 Python 3.8 或更高版本!", file=sys.stderr)
    sys.exit(1)
print(f"版本检测通过: Python {sys.version_info.major}.{sys.version_info.minor}")

# sys.platform: 当前操作系统标识符
# 'linux', 'darwin' (macOS), 'win32' (Windows, 包括 64 位)
print(f"操作系统平台: {sys.platform}")

# sys.path: Python 的模块搜索路径列表
# Python 在导入模块时按此列表顺序搜索
# 可以在运行时动态追加路径, 实现动态模块加载
print(f"\n模块搜索路径 (前 3 条):")
for p in sys.path[:3]:
    print(f"  {p}")

# sys.getsizeof: 获取对象在内存中的占用字节数 (仅直接大小, 不含引用对象)
# 注意: 对于容器类型 (list, dict), 这只是容器本身的大小, 不含元素
data_list = list(range(1000))
print(f"\n1000 元素列表的直接内存占用: {sys.getsizeof(data_list)} 字节")
print(f"整数 42 的内存占用: {sys.getsizeof(42)} 字节")
```

### 10.3.4 sys.exit() 的退出码机制

```
退出码 (Exit Code) 约定:
┌──────────┬────────────────────────────────────────┐
│ 退出码   │ 含义                                   │
├──────────┼────────────────────────────────────────┤
│    0     │ 正常退出 (成功)                        │
│    1     │ 通用错误 (参数错误, 文件不存在等)      │
│    2     │ 命令行用法错误 (argparse 默认使用)     │
│   126    │ 命令找到但无法执行 (权限问题)          │
│   127    │ 命令未找到                             │
│  128+N   │ 被信号 N 终止 (如: 130 = Ctrl+C)      │
└──────────┴────────────────────────────────────────┘
```

**工程意义**: 在 Shell 脚本或 CI/CD 流水线中, 通过 `$?` 检查退出码是判断上一步是否成功的标准方式。若 Python 脚本总是以 0 退出, 自动化系统将无法感知错误。

---

## 10.4 argparse: 专业命令行接口设计

### 为什么放弃手动解析 sys.argv?

手动解析 `sys.argv` 对于超过 2 个参数的程序迅速变得脆弱且难以维护。`argparse` 提供了声明式的参数定义, 并**自动生成帮助文档**。

```python
import argparse
import sys
import os

# ============================================================
# 演示: 构建一个专业的文件处理命令行工具
# ============================================================

def build_parser() -> argparse.ArgumentParser:
    """
    工厂函数模式: 将 parser 构建逻辑封装为独立函数。
    设计意图: 使 main() 函数更简洁, 同时便于单元测试参数解析逻辑。
    """
    # description: 显示在 --help 输出的顶部, 说明程序用途
    # epilog: 显示在 --help 输出的底部, 通常放示例用法
    parser = argparse.ArgumentParser(
        prog="file_processor",
        description="一个演示 argparse 的专业文件处理工具",
        epilog="示例: python script.py input.txt -o output.txt -v --format json",
        formatter_class=argparse.RawDescriptionHelpFormatter  # 保留 epilog 中的换行
    )

    # --- 位置参数 (Positional Arguments) ---
    # 位置参数是必须的, 不需要 -- 前缀
    # metavar: 在 --help 中显示的参数占位符名称
    parser.add_argument(
        "input_file",
        metavar="INPUT",
        help="要处理的输入文件路径"
    )

    # --- 可选参数 (Optional Arguments) ---
    # 短选项 (-o) 和长选项 (--output) 是同义的
    parser.add_argument(
        "-o", "--output",
        metavar="FILE",
        default=None,   # default: 当参数未提供时的默认值
        help="输出文件路径 (默认: 打印到 stdout)"
    )

    # type 参数: argparse 会自动进行类型转换和错误处理
    # 若用户输入无法转换为 int, argparse 会自动打印错误并退出
    parser.add_argument(
        "-n", "--lines",
        type=int,
        default=10,
        metavar="N",
        help="处理的最大行数 (默认: %(default)s)"  # %(default)s 自动插入默认值
    )

    # choices: 限制参数的合法值范围
    parser.add_argument(
        "--format",
        choices=["json", "csv", "plain"],
        default="plain",
        help="输出格式 (可选: json, csv, plain; 默认: %(default)s)"
    )

    # store_true: 布尔开关标志, 存在则为 True, 不存在则为 False
    # 这是 --verbose, --debug 等标志的标准实现方式
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="启用详细输出模式"
    )

    # append: 允许多次使用同一参数, 结果会累积成列表
    # 用法: --exclude *.pyc --exclude __pycache__
    parser.add_argument(
        "--exclude",
        action="append",
        metavar="PATTERN",
        default=[],
        help="排除匹配此模式的文件 (可多次使用)"
    )

    return parser


def main():
    parser = build_parser()

    # parse_args(): 解析 sys.argv[1:], 遇到未知参数会自动打印错误并以退出码 2 退出
    # 传入自定义列表用于测试: parser.parse_args(["test.txt", "-v", "--format", "json"])
    args = parser.parse_args()

    # 访问参数: 长选项名会被转换为属性名 (--output -> args.output)
    if args.verbose:
        print(f"[VERBOSE] 输入文件: {args.input_file}", file=sys.stderr)
        print(f"[VERBOSE] 输出格式: {args.format}", file=sys.stderr)
        print(f"[VERBOSE] 最大行数: {args.lines}", file=sys.stderr)
        print(f"[VERBOSE] 排除模式: {args.exclude}", file=sys.stderr)

    # 参数验证: argparse 负责类型和 choices 检查, 业务规则验证由我们自己处理
    if not os.path.exists(args.input_file):
        print(f"[ERROR] 输入文件不存在: {args.input_file}", file=sys.stderr)
        sys.exit(1)  # 以非 0 退出码通知调用方发生了错误

    # 实际处理逻辑 (简化演示)
    print(f"正在以 {args.format} 格式处理 {args.input_file} 的前 {args.lines} 行...")


if __name__ == "__main__":
    main()
```

执行 `python script.py --help` 将自动生成如下帮助文档:

```
usage: file_processor [-h] [-o FILE] [-n N] [--format {json,csv,plain}] [-v]
                      [--exclude PATTERN] INPUT

一个演示 argparse 的专业文件处理工具

positional arguments:
  INPUT                 要处理的输入文件路径

options:
  -h, --help            show this help message and exit
  -o FILE, --output FILE
                        输出文件路径 (默认: 打印到 stdout)
  -n N, --lines N       处理的最大行数 (默认: 10)
  --format {json,csv,plain}
                        输出格式 (可选: json, csv, plain; 默认: plain)
  -v, --verbose         启用详细输出模式
  --exclude PATTERN     排除匹配此模式的文件 (可多次使用)

示例: python script.py input.txt -o output.txt -v --format json
```

---

## 10.5 re 模块: 正则表达式与文本工程

### 正则表达式: 模式匹配的语言

正则表达式 (Regular Expression) 是一种用于描述字符串模式的**微型语言**, 由 Ken Thompson 在 1968 年基于形式语言理论实现。Python 的 `re` 模块实现了 Perl 兼容的正则语法。

### 10.5.1 核心 API 与速查表

| 函数 | 功能 | 返回值 | 典型场景 |
|------|------|--------|----------|
| `re.match(p, s)` | 仅在字符串**开头**匹配 | Match 对象或 None | 验证格式 (如 IP 地址) |
| `re.search(p, s)` | 搜索字符串中**任意位置**的第一个匹配 | Match 对象或 None | 查找第一个出现 |
| `re.findall(p, s)` | 返回所有非重叠匹配的**列表** | 字符串列表 | 提取所有匹配项 |
| `re.finditer(p, s)` | 返回所有匹配的**迭代器** | 迭代器 (惰性求值) | 大文本, 内存友好 |
| `re.sub(p, r, s)` | 替换所有匹配为 `r` | 新字符串 | 文本清洗, 格式转换 |
| `re.split(p, s)` | 按匹配分割字符串 | 字符串列表 | 按多种分隔符分割 |
| `re.compile(p)` | 预编译正则表达式 | 正则对象 | 同一模式多次使用 |

### 10.5.2 正则语法速查

```
元字符:
  .      匹配除换行符外的任意字符
  ^      字符串开始 (或多行模式下的行首)
  $      字符串结束 (或多行模式下的行尾)
  *      前一元素重复 0 次或多次 (贪婪)
  +      前一元素重复 1 次或多次 (贪婪)
  ?      前一元素重复 0 次或 1 次 (或使量词变为非贪婪)
  {m,n}  前一元素重复 m 到 n 次

字符类:
  \d     数字 [0-9]
  \D     非数字
  \w     单词字符 [a-zA-Z0-9_]
  \W     非单词字符
  \s     空白字符 (空格, Tab, 换行)
  \S     非空白字符
  [abc]  字符集合: a, b, 或 c
  [^abc] 排除字符集

分组与引用:
  (...)    捕获组: 在 findall 中只返回括号内的内容
  (?:...)  非捕获组: 分组但不捕获
  (?P<name>...)  命名捕获组

标志位:
  re.IGNORECASE (re.I)  大小写不敏感
  re.MULTILINE  (re.M)  ^ 和 $ 匹配每行
  re.DOTALL     (re.S)  . 匹配包括换行符
```

```python
import re

# ============================================================
# 演示 1: findall 与 sub - 文本数据清洗
# ============================================================

# 场景: 从一段杂乱的服务器日志中提取关键信息
raw_log = """
[2024-01-15 08:23:11] ERROR: Connection refused from 192.168.1.101
[2024-01-15 08:23:15] INFO:  Request processed in 42ms
[2024-01-16 14:05:33] WARN:  Disk usage at 87% on /dev/sda1
[2024-01-16 14:05:35] ERROR: Database timeout after 5000ms, host=db-prod-01
[2024-01-17 09:00:01] INFO:  Service started, version=2.3.1
"""

# --- re.findall: 提取所有日期 ---
# 模式解析: \d{4} 匹配4位年份, - 匹配字面连字符, \d{2} 匹配2位月/日
date_pattern = r"\d{4}-\d{2}-\d{2}"
dates = re.findall(date_pattern, raw_log)
print(f"提取到的日期: {dates}")
# 输出: ['2024-01-15', '2024-01-15', '2024-01-16', '2024-01-16', '2024-01-17']

# --- 使用命名捕获组提取结构化数据 ---
# (?P<name>...) 语法允许我们通过名称而非索引访问捕获组
# 这大大提升了正则表达式的可读性和可维护性
log_pattern = re.compile(
    r"\[(?P<timestamp>\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\] "
    r"(?P<level>\w+):\s+"
    r"(?P<message>.+)"
)

print("\n结构化日志解析:")
for match in re.finditer(log_pattern, raw_log):
    # match.groupdict() 返回所有命名组的字典
    data = match.groupdict()
    print(f"  时间: {data['timestamp']} | 级别: {data['level']:<5} | 消息: {data['message']}")

# ============================================================
# 演示 2: re.sub - 文本清洗与格式转换
# ============================================================

messy_data = """
  用户姓名:   张    三  
  手机号码: 138 - 0013 - 8000
  身份证: 110101 1990 0101 001X
  注册时间: 2024/01/15
"""

# --- 清洗 1: 合并多余空白字符 ---
# \s+ 匹配一个或多个连续空白字符 (包括 Tab 和换行)
# 替换为单个空格, 实现空白规范化
cleaned = re.sub(r"\s+", " ", messy_data.strip())
print(f"\n空白清洗结果: {cleaned}")

# --- 清洗 2: 从手机号中移除所有分隔符 ---
phone_raw = "138 - 0013 - 8000"
# [\s\-] 字符类: 匹配空格或连字符
phone_clean = re.sub(r"[\s\-]", "", phone_raw)
print(f"手机号清洗: {phone_raw} -> {phone_clean}")  # 13800138000

# --- 清洗 3: 统一日期格式 (将 / 分隔符改为 -) ---
date_raw = "2024/01/15"
# 捕获组 \1, \2, \3 在替换字符串中用 \1, \2, \3 回引
date_clean = re.sub(r"(\d{4})/(\d{2})/(\d{2})", r"\1-\2-\3", date_raw)
print(f"日期格式统一: {date_raw} -> {date_clean}")  # 2024-01-15

# ============================================================
# 演示 3: re.compile 预编译 - 性能优化
# ============================================================

# 关键原则: 若同一个正则模式需要在循环中多次使用,
# 应先用 re.compile() 编译, 避免每次循环都重复解析模式字符串
# 预编译可将重复匹配的性能提升约 20%-50%

email_pattern = re.compile(
    r"\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Z|a-z]{2,}\b",
    re.IGNORECASE  # 邮箱大小写不敏感
)

emails_to_validate = [
    "user@example.com",
    "invalid-email",
    "another.user@sub.domain.org",
    "bad@",
    "test+tag@gmail.com",
]

print("\n邮箱验证结果:")
for email in emails_to_validate:
    is_valid = bool(email_pattern.match(email))
    status = "✓ 合法" if is_valid else "✗ 非法"
    print(f"  {email:<35} -> {status}")
```

> `Note`: *正则表达式的"灾难性回溯"(Catastrophic Backtracking) 是一个重要的安全漏洞 (ReDoS)。对用户输入构建的正则表达式要格外小心, 避免使用 `(a+)+` 这类嵌套量词模式。*

---

## 10.6 math, random 与 statistics: 数学与概率工具箱

### 10.6.1 math: 精确数学运算

```python
import math

# ============================================================
# 演示: math 模块核心功能
# ============================================================

# --- 浮点数精度问题 ---
# Python 的 float 遵循 IEEE 754 双精度标准 (64 位)
# 这导致了著名的浮点精度问题
print("=== 浮点精度问题演示 ===")
print(f"0.1 + 0.2 = {0.1 + 0.2}")           # 0.30000000000000004 (不精确!)
print(f"0.1 + 0.2 == 0.3: {0.1 + 0.2 == 0.3}")  # False

# math.isclose: 浮点数的正确比较方式
# rel_tol: 相对容差; abs_tol: 绝对容差
# 不要用 == 比较浮点数, 要用 math.isclose!
print(f"math.isclose(0.1+0.2, 0.3): {math.isclose(0.1 + 0.2, 0.3, rel_tol=1e-9)}")  # True

# --- 数学常量 ---
print(f"\n数学常量:")
print(f"  π (pi)    = {math.pi}")     # 3.141592653589793
print(f"  e         = {math.e}")      # 2.718281828459045
print(f"  τ (tau)   = {math.tau}")    # 2π = 6.283185307179586
print(f"  正无穷    = {math.inf}")
print(f"  非数字    = {math.nan}")

# --- 常用数学函数 ---
print(f"\n常用数学函数:")
print(f"  ceil(2.3)     = {math.ceil(2.3)}")      # 向上取整: 3
print(f"  floor(2.9)    = {math.floor(2.9)}")     # 向下取整: 2
print(f"  trunc(2.9)    = {math.trunc(2.9)}")     # 截断小数: 2
print(f"  fabs(-3.14)   = {math.fabs(-3.14)}")   # 浮点绝对值: 3.14
print(f"  sqrt(16)      = {math.sqrt(16)}")       # 平方根: 4.0
print(f"  log(100, 10)  = {math.log(100, 10)}")  # 以 10 为底的对数: 2.0
print(f"  log2(1024)    = {math.log2(1024)}")    # 以 2 为底的对数: 10.0
print(f"  log(e)        = {math.log(math.e)}")   # 自然对数: 1.0
print(f"  pow(2, 10)    = {math.pow(2, 10)}")    # 幂运算 (返回 float): 1024.0
print(f"  factorial(10) = {math.factorial(10)}") # 阶乘: 3628800

# --- math.comb 和 math.perm: 组合数学 (Python 3.8+) ---
# C(n, k) = n! / (k! * (n-k)!) 组合数
# P(n, k) = n! / (n-k)!         排列数
n, k = 10, 3
print(f"\n组合数学 C({n},{k}) = {math.comb(n, k)}")   # 120
print(f"排列数   P({n},{k}) = {math.perm(n, k)}")    # 720
```

### 10.6.2 random: 伪随机数生成

```python
import random

# ============================================================
# 演示: random 模块与可复现性
# ============================================================

# 核心概念: random 模块使用梅森旋转算法 (Mersenne Twister) 生成伪随机数
# "伪" 的含义: 所有数列都由初始"种子"(seed) 决定性地推导出来
# 相同的 seed 永远产生相同的数列 -> 这是科学实验可复现性的基础!

print("=== 种子 (seed) 的可复现性演示 ===")

# 第一次: 使用种子 42 生成数列
random.seed(42)
sequence_1 = [random.randint(1, 100) for _ in range(5)]
print(f"seed=42, 数列 1: {sequence_1}")

# 重置为相同种子, 数列完全相同!
random.seed(42)
sequence_2 = [random.randint(1, 100) for _ in range(5)]
print(f"seed=42, 数列 2: {sequence_2}")
print(f"两次结果完全相同: {sequence_1 == sequence_2}")

print("\n=== random 模块核心函数演示 ===")

# random.random(): 生成 [0.0, 1.0) 区间的随机浮点数
# 常用于概率模拟 (如: 30% 概率触发某事件)
print(f"random(): {random.random():.4f}")

# random.uniform(a, b): 生成 [a, b] 区间的随机浮点数
print(f"uniform(1.5, 9.5): {random.uniform(1.5, 9.5):.4f}")

# random.randint(a, b): 生成 [a, b] 之间的随机整数 (含两端)
print(f"randint(1, 6): {random.randint(1, 6)}")  # 模拟骰子

# random.choice(seq): 从序列中随机选取一个元素
colors = ["红", "橙", "黄", "绿", "蓝", "紫"]
print(f"choice(colors): {random.choice(colors)}")

# random.choices(seq, k=n, weights=...): 带权重的有放回抽样
# 应用场景: A/B 测试流量分配、加权随机选择
weighted_choice = random.choices(
    population=["A组", "B组", "C组"],
    weights=[70, 20, 10],  # 70% A组, 20% B组, 10% C组
    k=10
)
print(f"weighted_choices (10次): {weighted_choice}")

# random.sample(seq, k): 无放回随机抽样 (抽出的元素不重复)
# 关键区别: choices 有放回 (同一元素可被多次选中)
#           sample  无放回 (每个元素最多被选一次)
# 应用场景: 抽奖、数据集划分、随机不重复抽样
lottery_pool = list(range(1, 37))  # 模拟 36 选 6 彩票
winning_numbers = sorted(random.sample(lottery_pool, k=6))
print(f"彩票中奖号码 (无放回): {winning_numbers}")

# random.shuffle(seq): 原地打乱序列 (就地操作, 无返回值!)
# 注意: 修改的是原列表, 不创建新列表
deck = list(range(1, 53))  # 52 张牌
random.shuffle(deck)
print(f"洗牌后前 10 张: {deck[:10]}")
```

> `Security Note`: *`random` 模块**不具备密码学安全性**。其伪随机数列在理论上是可以被预测的。对于密码、令牌、验证码等安全敏感场景, 必须使用 `secrets` 模块:*
>
> ```python
> import secrets
> # 生成 32 字节的加密安全随机令牌 (十六进制格式)
> token = secrets.token_hex(32)      # 用于 API Key, Session Token
> pin   = secrets.randbelow(1000000) # 用于 6 位数验证码
> ```
>
> *`secrets` 底层调用操作系统的 `/dev/urandom` (Linux) 或 `CryptGenRandom` (Windows), 保证不可预测性。*

### 10.6.3 statistics: 描述性统计

```python
import statistics

# ============================================================
# 演示: statistics 模块快速统计分析
# ============================================================

# 数据集: 模拟某系统的 API 响应时间 (毫秒)
response_times = [23, 45, 12, 67, 89, 34, 56, 23, 78, 45, 12, 90, 34, 56, 23]

print("=== API 响应时间统计分析 ===")

# mean: 算术平均数 - 对异常值敏感
mean = statistics.mean(response_times)

# median: 中位数 - 对异常值鲁棒 (健壮)
# 当数据集存在极端值时, 中位数比平均数更能反映"典型"值
median = statistics.median(response_times)

# mode: 众数 - 出现频率最高的值
mode = statistics.mode(response_times)

# stdev: 样本标准差 (用于样本, 分母为 n-1)
# pstdev: 总体标准差 (用于总体, 分母为 n)
# 标准差反映数据的离散程度
stdev = statistics.stdev(response_times)

# variance: 方差 (标准差的平方)
variance = statistics.variance(response_times)

print(f"  数据点数量: {len(response_times)}")
print(f"  平均响应时间 (mean):    {mean:.2f} ms")
print(f"  中位响应时间 (median):  {median:.2f} ms")
print(f"  众数 (mode):           {mode} ms")
print(f"  标准差 (stdev):        {stdev:.2f} ms")
print(f"  方差 (variance):       {variance:.2f}")

# quantiles: 分位数 (Python 3.8+)
# n=4 表示四分位数: Q1(25%), Q2(50%), Q3(75%)
# 这是性能分析中 P25/P50/P75 指标的实现基础
quartiles = statistics.quantiles(response_times, n=4)
print(f"\n四分位数:")
print(f"  Q1 (P25): {quartiles[0]:.1f} ms")  # 25% 的请求快于此值
print(f"  Q2 (P50): {quartiles[1]:.1f} ms")  # 中位数
print(f"  Q3 (P75): {quartiles[2]:.1f} ms")  # 75% 的请求快于此值

# 为什么 mean 和 median 不同? 解释分布特征
if mean > median:
    print(f"\n分析: mean ({mean:.1f}) > median ({median:.1f}), 数据呈右偏分布 (存在较大的异常值)")
```

---

## 10.7 urllib: 网络资源获取

### 架构说明

```
urllib 包结构:
┌─────────────────────────────────────────────────┐
│ urllib                                          │
│  ├── urllib.request   - 打开 URL, 发送 HTTP 请求 │
│  ├── urllib.parse     - URL 解析与编码           │
│  ├── urllib.error     - 异常类型定义             │
│  └── urllib.robotparser - robots.txt 解析       │
└─────────────────────────────────────────────────┘
```

```python
import urllib.request
import urllib.parse
import urllib.error
import json

# ============================================================
# 演示: urllib 抓取网页与 API
# ============================================================

# --- 场景 1: 抓取网页源码 ---
def fetch_url(url: str, timeout: int = 10) -> str | None:
    """
    健壮的 URL 获取函数, 包含完整的异常处理和编码处理。

    Args:
        url: 要获取的 URL 地址
        timeout: 超时秒数 (必须设置, 防止脚本永久阻塞!)

    Returns:
        页面内容字符串, 失败时返回 None
    """
    # 设置自定义请求头, 模拟浏览器行为
    # 某些网站会屏蔽 Python 默认的 User-Agent: "Python-urllib/3.x"
    headers = {
        "User-Agent": "Mozilla/5.0 (compatible; PythonLearner/1.0)",
        "Accept": "text/html,application/xhtml+xml,*/*",
        "Accept-Encoding": "gzip, deflate",
    }

    req = urllib.request.Request(url, headers=headers)

    try:
        # timeout 参数至关重要: 没有超时的网络请求会导致程序无限等待
        with urllib.request.urlopen(req, timeout=timeout) as response:
            # 处理编码: 优先读取响应头中的 charset 声明
            content_type = response.headers.get_content_charset()
            encoding = content_type if content_type else "utf-8"

            # 读取响应体字节数据并以正确编码解码
            raw_bytes = response.read()
            html_content = raw_bytes.decode(encoding, errors="replace")

            # 输出响应元信息用于调试
            print(f"URL:      {response.url}")
            print(f"状态码:   {response.status}")
            print(f"编码:     {encoding}")
            print(f"内容长度: {len(raw_bytes)} 字节")

            return html_content

    except urllib.error.HTTPError as e:
        # HTTPError: 服务器返回了 4xx 或 5xx 状态码
        print(f"HTTP 错误: {e.code} {e.reason} for URL: {url}", file=__import__("sys").stderr)
    except urllib.error.URLError as e:
        # URLError: 网络连接失败 (DNS 解析失败, 连接被拒绝等)
        print(f"URL 错误: {e.reason}", file=__import__("sys").stderr)
    except TimeoutError:
        print(f"连接超时 (>{timeout}s): {url}", file=__import__("sys").stderr)
    return None


# --- 场景 2: URL 编码与解析 ---
print("=== URL 编码演示 ===")

# 用户输入中可能含有特殊字符, 必须进行 URL 编码才能安全传递
search_query = "Python 教程 & 实战 案例"

# quote: 编码路径部分 (/ 不编码)
# quote_plus: 编码查询字符串 (空格转为 +, 常用于表单提交)
encoded_query = urllib.parse.quote_plus(search_query)
print(f"原始查询: {search_query}")
print(f"URL 编码: {encoded_query}")
# 输出: Python+%E6%95%99%E7%A8%8B+%26+%E5%AE%9E%E6%88%98+%E6%A1%88%E4%BE%8B

# urlencode: 将字典转为查询字符串
params = {
    "q": search_query,
    "page": 1,
    "lang": "zh-CN",
    "safe": "on",
}
query_string = urllib.parse.urlencode(params)
full_url = f"https://search.example.com/search?{query_string}"
print(f"完整 URL: {full_url}")

# urlparse: 解析 URL 的各个组成部分
parsed = urllib.parse.urlparse(full_url)
print(f"\nURL 解析结果:")
print(f"  scheme (协议): {parsed.scheme}")   # https
print(f"  netloc (主机): {parsed.netloc}")   # search.example.com
print(f"  path   (路径): {parsed.path}")     # /search
print(f"  query  (参数): {parsed.query[:50]}...")  # q=...
```

> `Note`: *在生产项目中, 建议使用第三方库 `requests` 代替 `urllib`, 它提供了更友好的 API、自动处理重定向、会话管理、连接池等功能。但理解 `urllib` 有助于掌握 HTTP 通信的底层机制。*

---

## 10.8 datetime 与 sqlite3: 时间处理与本地数据持久化

### 10.8.1 datetime: 时间处理深度教学

**时区问题是生产系统中最常见的 Bug 来源之一**。在学习 `datetime` 前, 必须理解一个关键区分:

```
Naive datetime  (无时区): datetime 对象不包含时区信息
                          无法安全地跨时区比较或转换
                          适用于本地化的、不跨时区的应用

Aware datetime  (有时区): datetime 对象附带时区信息 (tzinfo)
                          可以安全地跨时区比较和转换
                          生产系统的标准做法
```

```python
from datetime import datetime, date, time, timedelta, timezone

# ============================================================
# 演示 1: datetime 基础操作
# ============================================================

print("=== 创建 datetime 对象 ===")

# datetime.now(): 返回当地时间的 Naive datetime (无时区)
now_naive = datetime.now()
print(f"本地时间 (Naive): {now_naive}")

# datetime.now(tz=timezone.utc): 返回 UTC 时间的 Aware datetime (推荐!)
now_utc = datetime.now(tz=timezone.utc)
print(f"UTC 时间  (Aware): {now_utc}")

# datetime.utcnow(): 已废弃! 返回 UTC 时间但不带时区标记 (Naive)
# 这个函数是 Bug 的温床, 在 Python 3.12 中已被标记为废弃
# 永远不要使用 datetime.utcnow()!

# date.today(): 仅获取当前日期
today = date.today()
print(f"今天日期: {today}")

# 手动构造 datetime
birthday = datetime(1990, 7, 20, 14, 30, 0)
print(f"指定日期: {birthday}")

# ============================================================
# 演示 2: timedelta - 时间加减法
# ============================================================

print("\n=== timedelta 时间运算 ===")

# timedelta 可以表示天、秒、微秒等时间间隔
# 内部存储为: days, seconds, microseconds 三个字段
one_week   = timedelta(weeks=1)
one_day    = timedelta(days=1)
two_hours  = timedelta(hours=2)
thirty_min = timedelta(minutes=30)

# 时间加减: datetime + timedelta = 新的 datetime
deadline = now_naive + timedelta(days=30)
yesterday = now_naive - one_day
next_week = now_naive + one_week

print(f"当前时间:       {now_naive.strftime('%Y-%m-%d %H:%M:%S')}")
print(f"30 天后截止:    {deadline.strftime('%Y-%m-%d %H:%M:%S')}")
print(f"昨天:           {yesterday.strftime('%Y-%m-%d')}")
print(f"下周:           {next_week.strftime('%Y-%m-%d')}")

# 两个 datetime 相减, 得到 timedelta
project_start = datetime(2024, 1, 1)
project_end   = datetime(2024, 3, 31)
duration = project_end - project_start

print(f"\n项目周期: {duration.days} 天 ({duration.days / 7:.1f} 周)")

# ============================================================
# 演示 3: strftime 与 strptime 对应关系
# ============================================================

print("\n=== strftime (格式化输出) vs strptime (解析输入) ===")
```

**strftime / strptime 格式符速查表**:

| 格式符 | 含义 | 示例值 |
|--------|------|--------|
| `%Y` | 4 位年份 | 2024 |
| `%m` | 2 位月份 (01-12) | 01 |
| `%d` | 2 位日期 (01-31) | 15 |
| `%H` | 24 小时制小时 (00-23) | 14 |
| `%M` | 分钟 (00-59) | 30 |
| `%S` | 秒 (00-59) | 05 |
| `%I` | 12 小时制小时 | 02 |
| `%p` | AM/PM | PM |
| `%A` | 完整星期名 | Monday |
| `%a` | 缩写星期名 | Mon |
| `%B` | 完整月份名 | January |
| `%b` | 缩写月份名 | Jan |
| `%j` | 年中第几天 (001-366) | 015 |
| `%W` | 年中第几周 (周一为首) | 02 |
| `%f` | 微秒 (000000-999999) | 123456 |
| `%Z` | 时区名称 | UTC |
| `%z` | UTC 偏移量 | +0800 |
| `%c` | 本地化日期时间字符串 | Mon Jan 15 14:30:05 2024 |

```python
from datetime import datetime

# strftime: 将 datetime 对象格式化为字符串 (str + f = string format)
now = datetime(2024, 1, 15, 14, 30, 5)

# 常见格式化场景
formats = {
    "ISO 8601 标准 (推荐)": "%Y-%m-%dT%H:%M:%S",
    "中文日期时间":         "%Y年%m月%d日 %H:%M:%S",
    "日志文件名":           "%Y%m%d_%H%M%S",
    "报告日期":             "%Y年第%W周",
    "12 小时制":           "%I:%M:%S %p",
}

print("strftime 格式化输出:")
for label, fmt in formats.items():
    print(f"  {label:<25}: {now.strftime(fmt)}")

# strptime: 将字符串解析为 datetime 对象 (str + p = string parse)
# 格式字符串必须与输入字符串完全对应!
print("\nstrptime 字符串解析:")
date_strings = [
    ("2024-01-15 14:30:05", "%Y-%m-%d %H:%M:%S"),
    ("15/01/2024",          "%d/%m/%Y"),
    ("Jan 15, 2024",        "%b %d, %Y"),
    ("20240115",            "%Y%m%d"),
]

for date_str, fmt in date_strings:
    parsed_dt = datetime.strptime(date_str, fmt)
    print(f"  '{date_str}' -> datetime{parsed_dt.timetuple()[:3]}")

# isoformat() 和 fromisoformat(): Python 3.7+ 推荐的 ISO 8601 互转方式
iso_str = now.isoformat()
print(f"\nisoformat(): {iso_str}")
back_to_dt = datetime.fromisoformat(iso_str)
print(f"fromisoformat(): {back_to_dt}")
```

### 10.8.2 sqlite3: 零配置本地数据库

`sqlite3` 是一个**无服务器、零配置**的关系型数据库, 整个数据库存储在单个 `.db` 文件中。它是 Python 标准库中唯一内置的持久化结构化数据存储方案。

```
数据流示意图:

Python 程序
    │
    │ sqlite3.connect("data.db")
    ▼
Connection 对象 ─── 负责事务管理 (commit/rollback)
    │
    │ conn.cursor()
    ▼
Cursor 对象 ─────── 负责执行 SQL 语句
    │
    │ cursor.execute(sql, params)
    ▼
SQLite 引擎 ──────── 解析 SQL, 操作 B-tree 数据结构
    │
    ▼
data.db 文件 ──────── 磁盘上的 SQLite 数据库文件
```

```python
import sqlite3
import os
from datetime import datetime

# ============================================================
# 演示: 完整的 sqlite3 应用 - 任务管理器
# ============================================================

DB_FILE = "task_manager.db"

def get_connection() -> sqlite3.Connection:
    """
    数据库连接工厂函数。
    使用 check_same_thread=False 允许多线程访问 (需自行处理并发)。
    返回的连接设置 row_factory 以便像字典一样访问列数据。
    """
    conn = sqlite3.connect(DB_FILE)
    # row_factory: 让查询结果可以通过列名访问
    # 如: row["title"] 而非 row[1] (更可读, 更安全)
    conn.row_factory = sqlite3.Row
    # 启用外键约束 (SQLite 默认关闭!)
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_database():
    """初始化数据库表结构。使用 IF NOT EXISTS 保证幂等性。"""
    with get_connection() as conn:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS tasks (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                title       TEXT    NOT NULL,
                description TEXT    DEFAULT '',
                priority    INTEGER DEFAULT 1 CHECK(priority BETWEEN 1 AND 5),
                status      TEXT    DEFAULT 'pending' CHECK(status IN ('pending', 'done', 'cancelled')),
                created_at  TEXT    NOT NULL,
                due_date    TEXT
            )
        """)
        # 为常用查询条件创建索引, 提升大数据量时的查询性能
        conn.execute("CREATE INDEX IF NOT EXISTS idx_status ON tasks(status)")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_priority ON tasks(priority)")
        print("数据库初始化完成.")


def add_task(title: str, description: str = "", priority: int = 1, due_date: str | None = None) -> int:
    """
    插入新任务。
    关键: 使用参数化查询 (? 占位符) 而非字符串拼接!
    字符串拼接是 SQL 注入攻击的根源。
    """
    # 使用上下文管理器 (with 语句): 成功自动 commit, 异常自动 rollback
    with get_connection() as conn:
        cursor = conn.execute(
            """
            INSERT INTO tasks (title, description, priority, created_at, due_date)
            VALUES (?, ?, ?, ?, ?)
            """,
            # 参数以元组传入, 与 SQL 中的 ? 一一对应
            # SQLite 原生存储 datetime 为 ISO 8601 字符串
            (title, description, priority, datetime.now().isoformat(), due_date)
        )
        return cursor.lastrowid  # 返回新插入记录的自增 ID


def get_tasks(status: str = "pending", priority_min: int = 1) -> list:
    """按状态和优先级查询任务。"""
    with get_connection() as conn:
        # fetchall(): 返回所有结果行的列表
        rows = conn.execute(
            """
            SELECT id, title, priority, status, created_at, due_date
            FROM tasks
            WHERE status = ? AND priority >= ?
            ORDER BY priority DESC, created_at ASC
            """,
            (status, priority_min)
        ).fetchall()
        return [dict(row) for row in rows]  # 转换为普通字典列表


def update_task_status(task_id: int, new_status: str) -> bool:
    """更新任务状态, 返回是否成功影响了记录。"""
    with get_connection() as conn:
        cursor = conn.execute(
            "UPDATE tasks SET status = ? WHERE id = ?",
            (new_status, task_id)
        )
        # rowcount: 实际被修改的行数
        # 若为 0 说明 task_id 不存在
        return cursor.rowcount > 0


# --- 主程序演示 ---
if __name__ == "__main__":
    init_database()

    # 批量插入测试数据
    tasks_data = [
        ("修复登录 Bug",      "用户报告无法登录",         5, "2024-02-01"),
        ("编写 API 文档",      "为 v2 接口编写文档",       3, "2024-02-15"),
        ("优化数据库查询",     "慢查询日志分析",            4, None),
        ("设计新 UI",          "参考竞品分析报告",          2, "2024-03-01"),
        ("代码 Review",        "本周 PR 列表",              1, None),
    ]

    print("\n插入测试任务:")
    for title, desc, pri, due in tasks_data:
        task_id = add_task(title, desc, pri, due)
        print(f"  [ID: {task_id}] {title} (优先级: {pri})")

    # 查询高优先级待办任务
    print("\n高优先级待办任务 (优先级 >= 3):")
    high_priority = get_tasks(status="pending", priority_min=3)
    for task in high_priority:
        print(f"  [{task['id']}] P{task['priority']} | {task['title']}")

    # 完成一个任务
    update_task_status(1, "done")
    print("\n任务 ID=1 已标记为完成.")

    # 使用 executemany 批量操作 (性能远优于循环调用 execute)
    with get_connection() as conn:
        row_count = conn.execute("SELECT COUNT(*) FROM tasks").fetchone()[0]
        print(f"\n数据库中共有 {row_count} 条任务记录.")

    # 清理演示文件
    os.remove(DB_FILE)
    print("演示数据库已删除.")
```

> `Security Note`: *永远使用参数化查询 (`?` 占位符或 `%(name)s` 命名占位符), **绝不**用字符串格式化或拼接来构建 SQL 语句。SQL 注入 (SQL Injection) 是 OWASP 长期榜首的 Web 漏洞, 参数化查询是防御它的唯一正确方式。*

---

## 10.9 zlib: 数据压缩

### 为什么需要压缩?

在网络传输和磁盘存储中, 大型文本数据 (如 JSON 日志、HTML 页面、重复性强的配置文件) 的压缩率通常可以达到 60%-90%。

```python
import zlib
import json
import sys

# ============================================================
# 演示: zlib 压缩效果对比
# ============================================================

# --- 准备测试数据: 模拟大型 JSON 日志 ---
# 真实日志具有大量重复字段 (时间戳格式、日志级别、主机名), 压缩效果非常好
log_entry = {
    "timestamp": "2024-01-15T14:30:05.123456",
    "level": "INFO",
    "host": "web-server-prod-01",
    "service": "api-gateway",
    "request_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
    "method": "GET",
    "path": "/api/v2/users/profile",
    "status": 200,
    "duration_ms": 42,
    "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
}

# 生成 1000 条日志数据 (模拟真实日志文件片段)
logs = json.dumps([log_entry] * 1000, ensure_ascii=False).encode("utf-8")

print("=== zlib 压缩效果演示 ===")
print(f"原始数据大小: {len(logs):>10,} 字节 ({sys.getsizeof(logs):,} 含 Python 对象头)")

# --- zlib.compress: 压缩数据 ---
# level 参数: 0 (不压缩) 到 9 (最大压缩)
# 默认: -1 (等同于 level 6, 在压缩率和速度之间取得平衡)
# level 越高, CPU 消耗越大, 但压缩率提升边际递减

results = {}
for level in [1, 6, 9]:
    compressed = zlib.compress(logs, level=level)
    ratio = (1 - len(compressed) / len(logs)) * 100
    results[level] = (len(compressed), ratio)
    print(f"  level={level}: {len(compressed):>8,} 字节  压缩率: {ratio:.1f}%")

# --- zlib.decompress: 解压数据 ---
# 解压是确定性的: 相同的压缩数据总是还原为相同的原始数据
compressed_data = zlib.compress(logs)
decompressed = zlib.decompress(compressed_data)

# 验证数据完整性
assert decompressed == logs, "解压后数据与原始数据不一致!"
print(f"\n数据完整性验证: {'通过' if decompressed == logs else '失败'}")

# --- zlib.crc32: 循环冗余校验 ---
# CRC32 用于快速验证数据在传输或存储过程中是否发生了损坏
# 不具备密码学安全性, 仅用于数据完整性校验
checksum = zlib.crc32(logs) & 0xFFFFFFFF  # & 0xFFFFFFFF 确保得到无符号整数
print(f"\n原始数据 CRC32 校验码: {checksum:#010x}")  # 以十六进制格式输出

# 模拟传输后校验
received_data = decompressed  # 假设这是接收到的数据
received_checksum = zlib.crc32(received_data) & 0xFFFFFFFF
print(f"接收数据 CRC32 校验码: {received_checksum:#010x}")
print(f"数据传输完整性: {'✓ 无损' if checksum == received_checksum else '✗ 已损坏'}")
```

---

## 10.10 timeit 与 profile: 性能分析工程

### 性能分析的两个层次

```
层次 1: 微基准测试 (Micro-benchmark)
  工具: timeit
  场景: 比较两种实现方式哪种更快 (如: 列表推导 vs 循环)
  精度: 纳秒到微秒级别

层次 2: 全程序性能分析 (Profiling)
  工具: cProfile / profile
  场景: 找出程序中真正的性能瓶颈 ("80/20 定律: 80%的时间花在 20%的代码上")
  输出: 每个函数的调用次数和累计耗时
```

### 10.10.1 timeit: 精确的微基准测试

```python
import timeit

# ============================================================
# 演示: 对比不同字符串拼接方式的性能
# ============================================================

# 测试代码 (以字符串形式传入, 在独立命名空间中执行)
# number: 执行次数, 越大结果越精确

# 方式 1: + 运算符拼接 (每次创建新字符串对象, 内存开销大)
time_plus = timeit.timeit(
    stmt="result = '' + ''.join(['a'] * 100)",  # 被测试的代码
    number=100_000  # 执行 10 万次取平均, 消除随机波动
)

# 方式 2: join 方法 (先收集所有部分, 一次性分配内存, 最优)
time_join = timeit.timeit(
    stmt="result = ''.join(['hello', ' ', 'world', '!'] * 25)",
    number=100_000
)

# 方式 3: f-string (Python 3.6+, 语法最简洁, 性能优秀)
time_fstring = timeit.timeit(
    stmt="name='world'; result = f'hello {name}!'",
    number=100_000
)

# 方式 4: % 格式化 (旧式风格)
time_percent = timeit.timeit(
    stmt="name='world'; result = 'hello %s!' % name",
    number=100_000
)

print("=== 字符串拼接方式性能对比 (执行 10 万次) ===")
results = {
    "% 格式化":    time_percent,
    "f-string":    time_fstring,
    "join 方法":   time_join,
    "+ 运算符":    time_plus,
}
# 按耗时排序
for method, t in sorted(results.items(), key=lambda x: x[1]):
    print(f"  {method:<15}: {t:.4f} 秒  ({t/min(results.values()):.2f}x 最快)")

# --- timeit.repeat: 多次运行取最小值 (更可靠的测量方式) ---
# 为什么取最小值而非平均值?
# 最小值代表了"最佳情况", 消除了 GC 暂停、系统调度等随机干扰
# 这是 CPython 官方推荐的 timeit 使用方式
repeats = timeit.repeat(
    stmt="[x**2 for x in range(1000)]",
    repeat=5,      # 重复 5 次
    number=10_000  # 每次执行 1 万次
)
print(f"\n列表推导计算 1000 个平方数 (5组 x 1万次):")
print(f"  各组耗时: {[f'{t:.4f}s' for t in repeats]}")
print(f"  最优时间: {min(repeats):.4f} 秒")
```

### 10.10.2 cProfile: 全程序性能分析

```python
import cProfile
import pstats
import io

# ============================================================
# 演示: cProfile 定位性能瓶颈
# ============================================================

# 模拟一个有性能问题的程序: 包含不必要的重复计算
def slow_fibonacci(n: int) -> int:
    """低效的递归斐波那契, 故意制造性能问题用于演示。"""
    if n <= 1:
        return n
    return slow_fibonacci(n - 1) + slow_fibonacci(n - 2)


def process_data(items: list) -> list:
    """数据处理函数, 内部调用了低效算法。"""
    return [slow_fibonacci(item % 20) for item in items]


def main_workload():
    """模拟主工作负载。"""
    data = list(range(100))
    result = process_data(data)
    return sum(result)


# --- 方式 1: 命令行分析 (最常用) ---
# 在终端执行: python -m cProfile -s cumulative your_script.py
# -s: 排序字段 (cumulative=按累计时间, time=按函数内部时间, calls=按调用次数)

# --- 方式 2: 程序内分析 (可集成到代码中) ---
profiler = cProfile.Profile()
profiler.enable()      # 开始记录

main_workload()        # 执行被分析的代码

profiler.disable()     # 停止记录

# 将统计结果输出到 StringIO 缓冲区而非直接打印
output_buffer = io.StringIO()
stats = pstats.Stats(profiler, stream=output_buffer)
stats.sort_stats("cumulative")   # 按累计时间排序 (最先看到最耗时的函数)
stats.print_stats(15)            # 只显示前 15 个最耗时的函数

print("=== cProfile 性能分析报告 ===")
print(output_buffer.getvalue())
```

**如何阅读 cProfile 报告**:

```
输出字段解析:
ncalls     - 函数被调用的总次数
tottime    - 函数本身执行时间 (不含子函数调用)
percall    - tottime / ncalls
cumtime    - 累计时间 (含子函数调用) <- 通常先看这列找瓶颈
percall    - cumtime / ncalls
filename:lineno(function) - 函数位置
```

---

## 10.11 unittest: 自动化测试与质量保障

### 测试驱动的工程哲学

**没有测试的代码是遗留代码** (Working Without a Safety Net)。`unittest` 是 Python 标准库内置的测试框架, 基于 Java 的 JUnit 设计。

### 10.11.1 核心断言方法速查表

| 方法 | 等价条件 | 典型用途 |
|------|----------|----------|
| `assertEqual(a, b)` | `a == b` | 验证返回值 |
| `assertNotEqual(a, b)` | `a != b` | 验证状态改变 |
| `assertTrue(x)` | `bool(x) is True` | 验证条件成立 |
| `assertFalse(x)` | `bool(x) is False` | 验证条件不成立 |
| `assertIsNone(x)` | `x is None` | 验证 None 返回 |
| `assertIsNotNone(x)` | `x is not None` | 验证非 None |
| `assertIn(a, b)` | `a in b` | 验证成员关系 |
| `assertRaises(Exc, fn)` | `fn()` 抛出 `Exc` | 验证异常行为 |
| `assertAlmostEqual(a, b)` | `round(a-b, 7) == 0` | 验证浮点数 |
| `assertListEqual(a, b)` | 两列表相等 | 对比列表 |
| `assertDictEqual(a, b)` | 两字典相等 | 对比字典 |

### 10.11.2 完整测试类演示

```python
import unittest
from typing import Optional

# ============================================================
# 被测试模块: 温度转换工具
# (在实际项目中, 这会是一个独立的 temperature.py 文件)
# ============================================================

class TemperatureConverter:
    """温度单位转换器。支持摄氏度、华氏度和开尔文之间的互转。"""

    @staticmethod
    def celsius_to_fahrenheit(celsius: float) -> float:
        """摄氏度转华氏度: F = C * 9/5 + 32"""
        if not isinstance(celsius, (int, float)):
            raise TypeError(f"温度必须为数值类型, 而非 {type(celsius).__name__}")
        return celsius * 9 / 5 + 32

    @staticmethod
    def fahrenheit_to_celsius(fahrenheit: float) -> float:
        """华氏度转摄氏度: C = (F - 32) * 5/9"""
        return (fahrenheit - 32) * 5 / 9

    @staticmethod
    def celsius_to_kelvin(celsius: float) -> float:
        """摄氏度转开尔文: K = C + 273.15"""
        result = celsius + 273.15
        if result < 0:
            raise ValueError(f"开尔文温度不能为负数, 计算结果: {result}")
        return result

    @staticmethod
    def kelvin_to_celsius(kelvin: float) -> float:
        """开尔文转摄氏度。"""
        if kelvin < 0:
            raise ValueError(f"开尔文温度不能为负数: {kelvin}")
        return kelvin - 273.15

    @staticmethod
    def convert(value: float, from_unit: str, to_unit: str) -> Optional[float]:
        """通用转换接口, 支持 'C', 'F', 'K' 三种单位。"""
        from_unit = from_unit.upper()
        to_unit   = to_unit.upper()
        supported = {"C", "F", "K"}

        if from_unit not in supported or to_unit not in supported:
            raise ValueError(f"不支持的温度单位。支持: {supported}")

        if from_unit == to_unit:
            return value

        # 统一转换为摄氏度作为中间单位
        celsius_value: float
        if from_unit == "F":
            celsius_value = TemperatureConverter.fahrenheit_to_celsius(value)
        elif from_unit == "K":
            celsius_value = TemperatureConverter.kelvin_to_celsius(value)
        else:
            celsius_value = value

        # 从摄氏度转换为目标单位
        if to_unit == "F":
            return TemperatureConverter.celsius_to_fahrenheit(celsius_value)
        elif to_unit == "K":
            return TemperatureConverter.celsius_to_kelvin(celsius_value)
        else:
            return celsius_value


# ============================================================
# 测试模块: test_temperature_converter.py
# (命名约定: 测试文件以 test_ 开头, 测试方法以 test_ 开头)
# ============================================================

class TestTemperatureConverter(unittest.TestCase):
    """
    TemperatureConverter 的完整测试套件。

    测试设计原则 (FIRST):
    - Fast:       测试执行要快 (毫秒级)
    - Independent: 测试之间相互独立, 不依赖执行顺序
    - Repeatable: 在任何环境下结果一致
    - Self-validating: 测试结果是明确的 Pass 或 Fail
    - Timely:     测试应与生产代码同步编写
    """

    # --- setUp: 每个测试方法执行前调用 ---
    # 设计意图: 准备测试所需的共享资源/对象
    # 避免在每个 test_ 方法中重复初始化
    def setUp(self):
        """初始化测试环境。在每个 test_ 方法运行前自动调用。"""
        self.converter = TemperatureConverter()
        # 预定义已知的测试数据 (基准值来自物理常数, 可信度高)
        self.known_values = [
            # (celsius, fahrenheit, kelvin)
            (-273.15, -459.67, 0.0),    # 绝对零度
            (0,       32.0,   273.15),  # 水的冰点
            (100,     212.0,  373.15),  # 水的沸点
            (37,      98.6,   310.15),  # 人体体温
        ]

    # --- tearDown: 每个测试方法执行后调用 ---
    # 设计意图: 清理测试产生的副作用 (关闭文件, 删除临时数据库, 还原 Mock 等)
    def tearDown(self):
        """清理测试环境。在每个 test_ 方法运行后自动调用。"""
        # 本例中 TemperatureConverter 是无状态的, 无需清理
        # 在涉及数据库/文件/网络的测试中, 这里非常重要
        pass

    # --- 正向测试: 验证正确输入的正确输出 ---

    def test_celsius_to_fahrenheit_known_values(self):
        """测试摄氏度转华氏度的已知基准值。"""
        for celsius, fahrenheit, _ in self.known_values:
            with self.subTest(celsius=celsius):  # subTest: 多个子用例, 单个失败不影响其他
                result = self.converter.celsius_to_fahrenheit(celsius)
                self.assertAlmostEqual(
                    result, fahrenheit,
                    places=2,  # 精确到小数点后 2 位 (0.01 度的误差可接受)
                    msg=f"celsius_to_fahrenheit({celsius}) 应为 {fahrenheit}, 实际得到 {result}"
                )

    def test_fahrenheit_to_celsius_known_values(self):
        """测试华氏度转摄氏度的已知基准值。"""
        for celsius, fahrenheit, _ in self.known_values:
            with self.subTest(fahrenheit=fahrenheit):
                result = self.converter.fahrenheit_to_celsius(fahrenheit)
                self.assertAlmostEqual(result, celsius, places=2)

    def test_celsius_to_kelvin_known_values(self):
        """测试摄氏度转开尔文的已知基准值。"""
        for celsius, _, kelvin in self.known_values:
            with self.subTest(celsius=celsius):
                result = self.converter.celsius_to_kelvin(celsius)
                self.assertAlmostEqual(result, kelvin, places=2)

    def test_round_trip_conversion(self):
        """往返转换测试: C->F->C 应还原为原始值。"""
        for original_celsius in [-100, -40, 0, 20, 37, 100, 1000]:
            fahrenheit = self.converter.celsius_to_fahrenheit(original_celsius)
            back_to_celsius = self.converter.fahrenheit_to_celsius(fahrenheit)
            self.assertAlmostEqual(
                back_to_celsius, original_celsius, places=10,
                msg=f"往返转换损失精度: {original_celsius} -> {fahrenheit} -> {back_to_celsius}"
            )

    def test_convert_universal_interface(self):
        """测试通用转换接口。"""
        self.assertAlmostEqual(self.converter.convert(100, "C", "F"), 212.0, places=2)
        self.assertAlmostEqual(self.converter.convert(32,  "F", "C"), 0.0,   places=2)
        self.assertAlmostEqual(self.converter.convert(0,   "C", "K"), 273.15, places=2)

    def test_convert_same_unit_returns_same_value(self):
        """同单位转换应返回原始值。"""
        self.assertEqual(self.converter.convert(100, "C", "C"), 100)
        self.assertEqual(self.converter.convert(32,  "F", "F"), 32)

    # --- 边界测试: 验证极端值和边界条件 ---

    def test_absolute_zero_celsius_to_kelvin(self):
        """绝对零度 (-273.15°C) 转开尔文应为 0.0K。"""
        result = self.converter.celsius_to_kelvin(-273.15)
        self.assertAlmostEqual(result, 0.0, places=5)

    # --- 负向测试: 验证错误输入时的正确异常行为 ---

    def test_celsius_to_fahrenheit_type_error(self):
        """非数值输入应抛出 TypeError。"""
        with self.assertRaises(TypeError):
            self.converter.celsius_to_fahrenheit("very hot")

        with self.assertRaises(TypeError):
            self.converter.celsius_to_fahrenheit(None)

    def test_celsius_to_kelvin_below_absolute_zero(self):
        """低于绝对零度的摄氏度应抛出 ValueError。"""
        with self.assertRaises(ValueError) as context:
            self.converter.celsius_to_kelvin(-274)
        # 还可以验证异常消息内容
        self.assertIn("负数", str(context.exception))

    def test_convert_unsupported_unit_raises_error(self):
        """不支持的温度单位应抛出 ValueError。"""
        with self.assertRaises(ValueError):
            self.converter.convert(100, "X", "C")  # X 不是合法单位

        with self.assertRaises(ValueError):
            self.converter.convert(100, "C", "KELVIN")  # 应使用 K 而非全称


# --- 测试套件运行入口 ---
if __name__ == "__main__":
    # verbosity=2: 输出每个测试方法的名称和结果
    # 默认 verbosity=1 只输出 . (通过) 和 F (失败)
    unittest.main(verbosity=2)
```

**执行测试**:

```bash
# 运行单个测试文件
python -m unittest test_temperature.py -v

# 自动发现并运行当前目录下所有 test_*.py 文件
python -m unittest discover -v

# 运行单个测试类
python -m unittest test_temperature.TestTemperatureConverter -v

# 运行单个测试方法
python -m unittest test_temperature.TestTemperatureConverter.test_round_trip_conversion -v
```

---

## 10.12 附录: Python 标准库生存查询指南

### 10.12.1 终端自省工具三件套

```python
# ============================================================
# 终端内快速查询模块用法的三种方式
# ============================================================

import os

# --- 工具 1: dir() - 列出对象的所有属性和方法 ---
# 用途: "这个模块/对象有什么功能?"
# 过滤掉以 _ 开头的私有属性, 只看公共 API
public_attrs = [name for name in dir(os) if not name.startswith("_")]
print(f"os 模块公共属性数量: {len(public_attrs)}")
print(f"os 模块公共属性 (前 15 个):\n  {public_attrs[:15]}")

# --- 工具 2: help() - 显示详细文档字符串 ---
# 用途: "这个函数/类/模块的签名和说明是什么?"
# help(os.path.join)  # 在终端中查看 os.path.join 的完整文档
# help(os)            # 查看整个 os 模块的文档 (非常长)
# help("os.path")     # 也可以传入字符串

# 在代码中以编程方式获取帮助文本
import io, pydoc
help_text = pydoc.render_doc(os.path.join, renderer=pydoc.plaintext)
print(f"\nhelp(os.path.join) 的前 5 行:")
for line in help_text.split("\n")[:5]:
    print(f"  {line}")

# --- 工具 3: __doc__ - 直接读取文档字符串 ---
# 用途: 程序化地获取文档, 比 help() 更简洁
# __doc__ 是函数/类/模块定义时的第一个字符串字面量
print(f"\nos.path.join 文档字符串:")
if os.path.join.__doc__:
    print(f"  {os.path.join.__doc__.strip()[:200]}...")

# 查看模块级别的 __doc__
import json
print(f"\njson 模块简介:")
if json.__doc__:
    print(f"  {json.__doc__.strip()[:300]}")

# --- 扩展工具: inspect 模块 ---
# 用途: 获取函数签名、源代码、所在文件等元信息
import inspect

# inspect.signature: 获取函数的参数签名
sig = inspect.signature(os.makedirs)
print(f"\nos.makedirs 签名: os.makedirs{sig}")

# inspect.getfile: 获取模块或函数的源文件路径
try:
    source_file = inspect.getfile(os.path)
    print(f"os.path 实现文件: {source_file}")
except TypeError:
    print("os.path 是内置模块, 无法获取源文件")
```

### 10.12.2 官方文档阅读方法论

```
docs.python.org 高效导航指南:

1. 模块索引页 (最常用入口):
   URL: https://docs.python.org/3/py-modindex.html
   用途: 按字母顺序列出所有标准库模块, 快速定位

2. 全局搜索:
   URL: https://docs.python.org/3/search.html
   技巧: 搜索 "os.path.join" 比搜索 "join" 更精确

3. 如何阅读一个模块的文档页:
   ┌──────────────────────────────────────────────┐
   │ 步骤 1: 阅读模块顶部的概述段落              │
   │         了解: 这个模块解决什么问题           │
   │                                              │
   │ 步骤 2: 查看 "Deprecated since version X"   │
   │         了解: 哪些 API 不应再使用            │
   │                                              │
   │ 步骤 3: 关注函数签名中的参数默认值           │
   │         了解: 最常用的调用方式               │
   │                                              │
   │ 步骤 4: 阅读 "See also" 部分                │
   │         了解: 相关模块和替代方案             │
   │                                              │
   │ 步骤 5: 查看 "Exceptions" 或 "Raises" 部分  │
   │         了解: 需要捕获哪些异常               │
   └──────────────────────────────────────────────┘

4. "What's New" 页面:
   URL: https://docs.python.org/3/whatsnew/
   用途: 快速了解各 Python 版本的新增和变更 API

5. REPL 中快速实验:
   $ python3
   >>> import datetime
   >>> dir(datetime)
   >>> help(datetime.timedelta)
```

### 10.12.3 标准库能力全景导图 (速查)

| 领域 | 核心模块 | 备选/现代替代 |
|------|----------|---------------|
| 文件系统 | `os`, `shutil`, `glob` | `pathlib` (现代首选) |
| 命令行 | `sys`, `argparse` | `click` (第三方) |
| 文本处理 | `re`, `string` | - |
| 数学统计 | `math`, `random`, `statistics` | `numpy`, `scipy` (第三方) |
| 网络请求 | `urllib` | `requests`, `httpx` (第三方) |
| 时间处理 | `datetime`, `time` | `arrow`, `pendulum` (第三方) |
| 数据格式 | `json`, `csv`, `xml`, `configparser` | - |
| 数据库 | `sqlite3` | `SQLAlchemy` (第三方 ORM) |
| 压缩 | `zlib`, `gzip`, `bz2`, `lzma`, `zipfile`, `tarfile` | - |
| 性能 | `timeit`, `cProfile`, `tracemalloc` | `line_profiler` (第三方) |
| 测试 | `unittest`, `doctest` | `pytest` (第三方首选) |
| 并发 | `threading`, `multiprocessing`, `asyncio` | `concurrent.futures` |
| 日志 | `logging` | - |
| 类型注解 | `typing` | - |
| 安全 | `secrets`, `hashlib`, `hmac` | `cryptography` (第三方) |
| 数据类 | `dataclasses`, `collections` | `pydantic` (第三方) |
| 函数工具 | `functools`, `itertools`, `operator` | - |
| 上下文 | `contextlib` | - |
| 调试 | `pdb`, `traceback`, `warnings` | `ipdb` (第三方) |
| 序列化 | `pickle`, `json`, `shelve` | `msgpack` (第三方) |

---

## 课后练习题

### 练习 1: 自动化运维脚本 (综合: os + shutil + glob + argparse)

**任务**: 编写一个专业的文件统计脚本, 扫描指定目录下的所有 `.csv` 文件, 计算总大小, 并在控制台输出结构化报告。

```python
#!/usr/bin/env python3
"""
csv_scanner.py - CSV 文件扫描与统计工具

用法:
    python csv_scanner.py /data/exports --recursive -v
    python csv_scanner.py . --min-size 1024
"""

import argparse
import glob
import os
import sys
from datetime import datetime


def parse_args() -> argparse.Namespace:
    """构建命令行参数解析器。"""
    parser = argparse.ArgumentParser(
        prog="csv_scanner",
        description="扫描目录中的 CSV 文件并生成统计报告",
        epilog="示例: python csv_scanner.py /data --recursive --min-size 1024"
    )
    parser.add_argument(
        "directory",
        metavar="DIR",
        help="要扫描的目标目录"
    )
    parser.add_argument(
        "-r", "--recursive",
        action="store_true",
        help="递归扫描所有子目录"
    )
    parser.add_argument(
        "--min-size",
        type=int,
        default=0,
        metavar="BYTES",
        help="只统计大于此字节数的文件 (默认: 0, 统计所有)"
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="显示每个文件的详细信息"
    )
    return parser.parse_args()


def scan_csv_files(directory: str, recursive: bool = False, min_size: int = 0) -> list[dict]:
    """
    扫描目录中的所有 CSV 文件。

    Args:
        directory: 要扫描的目录路径
        recursive: 是否递归扫描子目录
        min_size:  文件大小过滤阈值 (字节)

    Returns:
        包含文件信息字典的列表
    """
    # 验证目录存在
    if not os.path.isdir(directory):
        print(f"[ERROR] 目录不存在: {directory}", file=sys.stderr)
        sys.exit(1)

    # 根据是否递归构建 glob 模式
    # ** 需要配合 recursive=True 才能匹配多级目录
    pattern = os.path.join(directory, "**/*.csv" if recursive else "*.csv")
    csv_files = glob.glob(pattern, recursive=recursive)

    result = []
    for filepath in sorted(csv_files):  # sorted 保证确定性顺序
        try:
            stat = os.stat(filepath)  # stat() 比 getsize() 更高效 (只需一次系统调用)
            file_size = stat.st_size

            # 应用文件大小过滤器
            if file_size < min_size:
                continue

            result.append({
                "path":     filepath,
                "name":     os.path.basename(filepath),
                "size":     file_size,
                # os.path.getmtime 返回 UNIX 时间戳, 需转换为可读格式
                "modified": datetime.fromtimestamp(stat.st_mtime).strftime("%Y-%m-%d %H:%M"),
            })
        except (OSError, PermissionError) as e:
            # 跳过无权访问的文件, 记录警告但不中断
            print(f"[WARN] 无法访问文件: {filepath} ({e})", file=sys.stderr)
            continue

    return result


def print_report(files: list[dict], verbose: bool = False) -> None:
    """格式化输出统计报告。"""
    if not files:
        print("未找到符合条件的 CSV 文件.")
        return

    total_size = sum(f["size"] for f in files)
    total_count = len(files)
    avg_size = total_size / total_count if total_count > 0 else 0
    largest = max(files, key=lambda x: x["size"])
    smallest = min(files, key=lambda x: x["size"])

    print("=" * 60)
    print("  CSV 文件扫描报告")
    print(f"  生成时间: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 60)

    if verbose:
        print(f"\n{'文件名':<40} {'大小':>10} {'修改时间'}")
        print("-" * 65)
        for f in files:
            size_str = _format_size(f["size"])
            print(f"  {f['name']:<38} {size_str:>10} {f['modified']}")

    print(f"\n文件总数:  {total_count} 个")
    print(f"总占用空间: {_format_size(total_size)}")
    print(f"平均文件大小: {_format_size(int(avg_size))}")
    print(f"最大文件: {largest['name']} ({_format_size(largest['size'])})")
    print(f"最小文件: {smallest['name']} ({_format_size(smallest['size'])})")
    print("=" * 60)


def _format_size(size_bytes: int) -> str:
    """将字节数格式化为人类可读的字符串。"""
    for unit in ["B", "KB", "MB", "GB", "TB"]:
        if size_bytes < 1024.0:
            return f"{size_bytes:.2f} {unit}"
        size_bytes /= 1024.0
    return f"{size_bytes:.2f} PB"


def main():
    args = parse_args()
    files = scan_csv_files(args.directory, args.recursive, args.min_size)
    print_report(files, args.verbose)
    # 退出码: 找到文件返回 0, 未找到文件返回 1 (便于 Shell 脚本判断)
    sys.exit(0 if files else 1)


if __name__ == "__main__":
    main()
```

---

### 练习 2: 日志日期提取与时间差计算 (综合: re + datetime)

**任务**: 从杂乱的日志文本中提取所有日期, 计算与今天的差值。

```python
"""
log_date_analyzer.py - 从日志字符串中提取日期并计算时间差
"""

import re
from datetime import datetime, date


def extract_dates_from_log(log_text: str) -> list[date]:
    """
    从非结构化日志文本中提取所有日期。

    支持的日期格式:
    - YYYY-MM-DD  (ISO 标准, 如: 2024-01-15)
    - YYYY/MM/DD  (斜杠格式, 如: 2024/01/15)
    - DD-Mon-YYYY (英文月份缩写, 如: 15-Jan-2024)
    - MM/DD/YYYY  (美式格式, 如: 01/15/2024)

    Returns:
        去重且排序后的 date 对象列表
    """
    # 定义多种日期格式的正则模式
    date_patterns = [
        # ISO 格式: 2024-01-15 或 2024/01/15
        (r"\b(\d{4})[-/](0[1-9]|1[0-2])[-/](0[1-9]|[12]\d|3[01])\b",
         lambda m: f"{m.group(1)}-{m.group(2)}-{m.group(3)}",
         "%Y-%m-%d"),

        # 英文月份缩写: 15-Jan-2024
        (r"\b(\d{1,2})-(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-(\d{4})\b",
         lambda m: f"{m.group(1)}-{m.group(2)}-{m.group(3)}",
         "%d-%b-%Y"),

        # 美式格式: 01/15/2024
        (r"\b(0[1-9]|1[0-2])/(0[1-9]|[12]\d|3[01])/(\d{4})\b",
         lambda m: f"{m.group(1)}/{m.group(2)}/{m.group(3)}",
         "%m/%d/%Y"),
    ]

    extracted_dates = set()  # 使用集合自动去重

    for pattern, formatter, date_format in date_patterns:
        for match in re.finditer(pattern, log_text, re.IGNORECASE):
            date_str = formatter(match)
            try:
                parsed_date = datetime.strptime(date_str, date_format).date()
                extracted_dates.add(parsed_date)
            except ValueError:
                # 忽略无效日期 (如: 2024-02-30)
                continue

    return sorted(extracted_dates)  # 按日期升序排列


def calculate_date_differences(dates: list[date]) -> list[dict]:
    """
    计算日期列表中每个日期与今天的时间差。

    Returns:
        包含日期、差值天数和描述的字典列表
    """
    today = date.today()
    results = []

    for d in dates:
        delta = today - d  # 今天 - 历史日期 = 正值 (过去); 历史日期 - 今天 = 负值 (未来)
        days_diff = delta.days

        # 生成人性化的时间描述
        abs_days = abs(days_diff)
        if days_diff == 0:
            description = "今天"
        elif days_diff > 0:
            if abs_days < 7:
                description = f"{abs_days} 天前"
            elif abs_days < 30:
                description = f"约 {abs_days // 7} 周前"
            elif abs_days < 365:
                description = f"约 {abs_days // 30} 个月前"
            else:
                description = f"约 {abs_days // 365} 年前"
        else:
            if abs_days < 7:
                description = f"{abs_days} 天后"
            elif abs_days < 30:
                description = f"约 {abs_days // 7} 周后"
            else:
                description = f"约 {abs_days // 30} 个月后"

        results.append({
            "date":        d.isoformat(),
            "days_diff":   days_diff,
            "description": description,
        })

    return results


# 演示主程序
if __name__ == "__main__":
    # 模拟一段真实的杂乱日志文本
    sample_log = """
    System startup log - generated on 2024-01-15
    [ERROR] Database connection failed at 15-Jan-2024 14:23:01
    [INFO]  Backup completed successfully on 2024/02/20
    [WARN]  Certificate expires on 2025-06-30
    [DEBUG] Last sync: 01/05/2024
    User report submitted: 2024-03-10
    NOTE: Review scheduled for 15-Mar-2024
    """

    print("=== 日志日期分析器 ===")
    print(f"原始日志文本:\n{sample_log}")

    dates = extract_dates_from_log(sample_log)
    print(f"提取到的日期: {[str(d) for d in dates]}")

    print(f"\n日期与今天的差值分析:")
    print(f"{'日期':<15} {'差值 (天)':>12} {'描述'}")
    print("-" * 40)
    for item in calculate_date_differences(dates):
        sign = "+" if item["days_diff"] >= 0 else ""
        print(f"  {item['date']:<13} {sign}{item['days_diff']:>10} 天   {item['description']}")
```

---

### 练习 3: 温度转换模块单元测试 (综合: unittest)

**任务**: 为课程内第 10.11 节实现的 `TemperatureConverter` 编写完整测试套件。

> **参考实现**: 完整的测试类已在 [10.11 节](#1011-unittest-自动化测试与质量保障) 中提供, 包含正向测试、边界测试和负向测试。

**扩展挑战**: 在此基础上增加以下测试用例:

```python
class TestTemperatureConverterAdvanced(unittest.TestCase):
    """高级测试用例: 覆盖性能和并发场景。"""

    def setUp(self):
        self.converter = TemperatureConverter()

    def test_large_batch_conversion_performance(self):
        """大批量转换不应超过合理时间限制。"""
        import time

        # 测试 10 万次转换的总耗时
        start = time.perf_counter()
        for i in range(100_000):
            self.converter.celsius_to_fahrenheit(float(i % 1000))
        elapsed = time.perf_counter() - start

        # 性能断言: 10 万次简单计算应在 1 秒内完成
        self.assertLess(elapsed, 1.0,
            f"性能测试失败: 10 万次转换耗时 {elapsed:.2f}s, 超过 1.0s 限制")

    def test_float_precision_consistency(self):
        """浮点数精度: 多次往返转换不应累积误差超过阈值。"""
        import math

        original = 36.6  # 人体体温
        value = original
        for _ in range(100):  # 往返转换 100 次
            value = self.converter.celsius_to_fahrenheit(value)
            value = self.converter.fahrenheit_to_celsius(value)

        # 100 次往返后, 误差应小于 1e-10 度
        self.assertTrue(
            math.isclose(value, original, rel_tol=1e-10),
            f"精度累积误差过大: {original} -> {value} (差值: {abs(value - original):.2e})"
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
```

---

## 本章要点回顾

| 模块/工具 | 核心记忆点 | 生产陷阱 |
|-----------|-----------|----------|
| `os.path` | 用 `join` 而非字符串拼接 | `CWD` ≠ 脚本目录 |
| `shutil` | `copytree` 需目标不存在 | `rmtree` 不可撤销 |
| `glob` | 返回顺序不保证 | 先 `sorted()` 再使用 |
| `sys.exit` | 0=成功, 非0=失败 | 遗忘退出码导致 CI 误判 |
| `argparse` | `--help` 自动生成 | 参数验证逻辑需自己写 |
| `re` | 重复使用先 `compile()` | 嵌套量词引发 ReDoS |
| `random` | `seed()` 保证可复现 | **不可用于密码学!** 用 `secrets` |
| `datetime` | 用 `Aware datetime` (带时区) | `utcnow()` 已废弃 |
| `sqlite3` | 参数化查询防 SQL 注入 | 外键约束默认关闭 |
| `timeit` | 取 `min()` 而非 `mean()` | 测试环境与生产环境差异 |
| `cProfile` | 先看 `cumtime` 列 | 分析器本身有开销 |
| `unittest` | `setUp/tearDown` 隔离副作用 | 生产推荐迁移到 `pytest` |
