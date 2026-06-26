# 第 8 章: 错误和异常 (Errors and Exceptions)

> **架构师寄语**: 一个系统的健壮性, 不取决于它在"一切正常"时的表现, 而取决于它在"出错时"能否优雅地自救。异常处理不是补丁, 而是系统设计的核心骨架。

---

## 8.1 语法错误 vs. 异常: 两种截然不同的"错"

在 Python 的世界里, "错误"并非铁板一块。你必须首先分清楚两类本质不同的错误, 否则你对异常的理解将永远停留在表面。

### 8.1.1 语法错误 (Syntax Errors): 代码甚至没有机会运行

语法错误发生在 **解析阶段 (Parse Time)**, 即 Python 解释器读取你的源代码、将其转化为可执行字节码的过程中。此时程序根本还没有开始运行。解释器发现你的代码违反了 Python 的语法规则, 直接拒绝执行。

```python
# 示例: 语法错误 —— if 语句缺少冒号
# 这段代码在被"执行"之前就已经失败了
if True
    print("Hello")
```

运行上述代码, 解释器立即报告:

```
  File "demo.py", line 1
    if True
           ^
SyntaxError: expected ':'
```

`Note`: *语法错误是你作为程序员的"拼写错误", 是静态的、确定性的。任何现代 IDE 或 linter (如 flake8, ruff) 都能在你运行代码之前就发现它们。在生产代码中出现语法错误, 是不可接受的低级失误。*

### 8.1.2 异常 (Exceptions): 运行时的意外

异常发生在 **运行阶段 (Runtime)**。代码语法完全正确, Python 解释器成功启动了程序, 但在执行过程中遭遇了"意外情况" —— 比如除以了零, 访问了不存在的键, 或者打开了一个不存在的文件。

```python
# 示例: 运行时异常 —— 除以零
# 这行代码语法上完全正确, 但执行时会爆炸
result = 10 / 0
```

运行时报告:

```
Traceback (most recent call last):
  File "demo.py", line 2, in <module>
    result = 10 / 0
             ~~~^~~
ZeroDivisionError: division by zero
```

这里出现了一个关键词: **Traceback (回溯)**。它是 Python 送给你的"事故现场勘查报告", 从内到外列出了引发异常的完整调用链。学会阅读 Traceback 是 Python 开发者最重要的基础技能之一。

`Note`: *异常是动态的、依赖于运行时数据的。你无法通过静态分析完全预测所有可能的异常 —— 这正是异常处理机制存在的根本原因。*

---

## 8.2 异常继承体系: 知其然, 更知其所以然

Python 的所有异常都是**类 (class)**, 它们构成了一棵清晰的继承树。理解这棵树, 是精确捕获异常、避免"误伤"的理论基础。

### 8.2.1 BaseException 与 Exception 的层级关系

```
BaseException
├── SystemExit              # sys.exit() 触发, 用于正常退出程序
├── KeyboardInterrupt       # 用户按下 Ctrl+C 时触发
├── GeneratorExit           # 生成器或协程被关闭时触发
└── Exception               # ← 所有"常规"运行时异常的根
    ├── ArithmeticError
    │   ├── ZeroDivisionError
    │   ├── OverflowError
    │   └── FloatingPointError
    ├── LookupError
    │   ├── IndexError
    │   └── KeyError
    ├── ValueError
    ├── TypeError
    ├── NameError
    │   └── UnboundLocalError
    ├── OSError
    │   ├── FileNotFoundError
    │   ├── PermissionError
    │   └── TimeoutError
    ├── RuntimeError
    │   └── RecursionError
    ├── StopIteration
    ├── AttributeError
    └── ... (更多)
```

**核心设计哲学**:

- `BaseException` 是所有异常的最顶层基类。`SystemExit`, `KeyboardInterrupt`, `GeneratorExit` 直接继承自它。这三类异常代表的是"程序生命周期事件", **不应该**被普通的业务逻辑捕获。
- `Exception` 是所有**普通运行时异常**的基类。你在业务代码中自定义异常, **必须**继承自 `Exception` 而非 `BaseException`。

`Note`: *如果你使用裸 `except:` (不指定异常类型), 它会捕获包括 `KeyboardInterrupt` 和 `SystemExit` 在内的一切, 这意味着用户无法用 Ctrl+C 终止你的程序。这是一个极其危险的反模式。*

### 8.2.2 内置异常全家桶: 高频异常的触发场景

掌握这六类高频异常的触发场景, 能让你在看到报错的瞬间就知道问题出在哪里。

```python
# ============================================================
# 内置异常触发场景完整演示
# ============================================================

# --- 1. ZeroDivisionError: 整数或浮点数除以零 ---
print("--- ZeroDivisionError ---")
try:
    result = 100 / 0          # 除法运算中除数为零
except ZeroDivisionError as e:
    print(f"捕获到除零错误: {e}")  # 输出: division by zero

# --- 2. NameError: 使用了未定义的变量名 ---
print("\n--- NameError ---")
try:
    print(undefined_variable)  # 这个变量从未被赋值
except NameError as e:
    print(f"捕获到名称错误: {e}")  # 输出: name 'undefined_variable' is not defined

# --- 3. TypeError: 操作或函数作用于不支持的类型 ---
print("\n--- TypeError ---")
try:
    result = "hello" + 42     # 字符串与整数不能直接相加
except TypeError as e:
    print(f"捕获到类型错误: {e}")  # 输出: can only concatenate str (not "int") to str

# --- 4. IndexError: 序列的下标超出范围 ---
print("\n--- IndexError ---")
try:
    my_list = [1, 2, 3]
    item = my_list[10]        # 列表只有 3 个元素, 下标 10 越界
except IndexError as e:
    print(f"捕获到索引错误: {e}")  # 输出: list index out of range

# --- 5. KeyError: 字典中访问了不存在的键 ---
print("\n--- KeyError ---")
try:
    my_dict = {"name": "Alice"}
    value = my_dict["age"]    # 字典中没有 "age" 这个键
except KeyError as e:
    print(f"捕获到键错误: {e}")  # 输出: 'age'

# --- 6. ValueError: 类型正确, 但值不合法 ---
print("\n--- ValueError ---")
try:
    number = int("abc")       # int() 函数接受字符串, 但 "abc" 无法转换为整数
except ValueError as e:
    print(f"捕获到值错误: {e}")  # 输出: invalid literal for int() with base 10: 'abc'
```

---

## 8.3 异常的处理与精细化控制

### 8.3.1 try-except: 精确捕获而非一网打尽

`try-except` 结构是异常处理的核心骨架。其基本逻辑是: **"尝试执行这段代码, 如果出了特定的问题, 就用特定的方式处理。"**

**反模式警告 ⚠️**: 以下写法是工程界的"原罪", 请永远不要这样做:

```python
# ❌ 极度危险的反模式: 裸 except, 吞噬一切异常
try:
    do_something()
except:          # 这里没有指定任何异常类型!
    pass         # 用 pass 将所有错误静默吞掉 —— 这是"静默失效"的典型
```

"静默失效"是系统中最难排查的 Bug 来源。一个异常被吞掉, 意味着系统在错误的状态下继续运行, 后续可能产生更诡异、更难以定位的错误, 而你完全不知道问题从哪里开始。

**正确模式: 精确捕获**

```python
# ============================================================
# 精确捕获示例: 一个 try 块对应多个特定的 except 子句
# 场景: 从字典中读取配置, 并进行数值计算
# ============================================================

def calculate_ratio(config: dict, key: str) -> float:
    """
    从配置字典中读取一个键, 并计算其与 100 的比值。
    演示多个精确 except 子句的捕获顺序与逻辑。
    """
    try:
        # 第一个风险点: 键可能不存在, 触发 KeyError
        raw_value = config[key]

        # 第二个风险点: 值可能不是数字, int() 会触发 ValueError
        numeric_value = int(raw_value)

        # 第三个风险点: 如果 numeric_value 为 0, 触发 ZeroDivisionError
        ratio = 100 / numeric_value

    except KeyError:
        # 专门处理键不存在的情况
        # 此时我们知道是配置缺失, 返回一个安全的默认值
        print(f"[警告] 配置中不存在键 '{key}', 使用默认值 0.0")
        return 0.0

    except ValueError:
        # 专门处理值无法转换为整数的情况
        # 此时我们知道是配置值格式错误, 需要通知调用方
        print(f"[错误] 键 '{key}' 的值 '{config.get(key)}' 无法转换为整数")
        return 0.0

    except ZeroDivisionError:
        # 专门处理值为零导致除法失败的情况
        print(f"[错误] 键 '{key}' 的值为 0, 无法计算比值")
        return 0.0

    # 如果以上异常均未发生, 走到这里正常返回结果
    return ratio


# 测试各种场景
config_data = {"timeout": "50", "retries": "abc", "pool_size": "0"}

print(calculate_ratio(config_data, "timeout"))    # 正常: 100 / 50 = 2.0
print(calculate_ratio(config_data, "retries"))    # ValueError: "abc" 无法转整数
print(calculate_ratio(config_data, "pool_size"))  # ZeroDivisionError: 值为 0
print(calculate_ratio(config_data, "missing"))    # KeyError: 键不存在
```

`Note`: *多个 `except` 子句的匹配顺序是从上到下的, 第一个匹配到的子句会被执行。由于子类异常先于父类异常匹配, 应将更具体的异常类型放在前面, 更通用的放在后面。*

### 8.3.2 as e: 提取异常对象, 获取详细信息

使用 `as e` 语法, 可以将捕获到的异常对象绑定到变量 `e`, 从而访问其内部的错误信息。

```python
# ============================================================
# as e 语法演示: 提取异常对象并记录详细错误信息
# ============================================================

import traceback  # 用于格式化完整的堆栈回溯信息

def load_user_data(user_id: int) -> dict:
    """模拟从数据库加载用户数据, 演示 as e 的实用价值。"""
    fake_db = {1: {"name": "Alice", "score": "95"}, 2: {"name": "Bob"}}

    try:
        user = fake_db[user_id]           # 可能触发 KeyError
        score = int(user["score"])        # 可能触发 KeyError (无 score 键) 或 ValueError
        return {"name": user["name"], "score": score}

    except KeyError as e:
        # e.args[0] 包含了缺失的键名, 非常有价值的调试信息
        print(f"[KeyError] 缺失的字段: {e.args[0]}")
        # str(e) 会输出带引号的键名, 如 "'score'"
        print(f"[KeyError] 异常消息: {e}")
        return {}

    except ValueError as e:
        # str(e) 包含了完整的错误描述
        print(f"[ValueError] 值转换失败: {e}")
        # 也可以用 repr(e) 获得更详细的类型+消息格式
        print(f"[ValueError] repr: {repr(e)}")
        return {}


load_user_data(1)   # 正常返回
load_user_data(2)   # 触发 KeyError: 'score'
load_user_data(99)  # 触发 KeyError: 99
```

### 8.3.3 try-except-else: else 子句的工程价值

`else` 子句是 `try-except` 结构中最被低估的组件。它只有在 `try` 块**没有抛出任何异常**时才会执行。

**为什么需要 else?** 考虑以下场景: 你需要在数据库操作成功后执行 commit。如果你把 commit 放在 `try` 块内部, 那么 commit 本身抛出的异常也会被同一个 `except` 捕获, 导致你无法区分是"查询失败"还是"提交失败"。`else` 完美解决了这个监控精度问题。

```python
# ============================================================
# try-except-else 结构演示
# 场景: 数据库查询 + 条件提交, 精确分离各阶段的异常监控范围
# ============================================================

class DatabaseError(Exception):
    """模拟数据库异常。"""
    pass

class CommitError(Exception):
    """模拟提交异常。"""
    pass

def simulate_db_query(user_id: int) -> dict:
    """模拟数据库查询, user_id=0 时模拟查询失败。"""
    if user_id == 0:
        raise DatabaseError("查询超时: 连接池耗尽")
    return {"id": user_id, "name": "Alice", "balance": 1000}

def simulate_db_commit():
    """模拟提交操作。"""
    print("[DB] 事务提交成功")

def fetch_and_process_user(user_id: int):
    """
    演示 try-except-else 的精确监控价值:
    - try 块:   只放"可能失败的主操作" —— 数据库查询
    - except 块: 只处理"主操作失败"的情况
    - else 块:   只放"主操作成功后的后续操作" —— 提交事务
    这样可以精确知道是"查询阶段"还是"提交阶段"出了问题。
    """
    try:
        # [try 块] 只放核心风险操作: 查询数据库
        # 如果这里失败, 直接跳到 except, 绝不执行 else
        user = simulate_db_query(user_id)
        print(f"[查询成功] 获取到用户: {user['name']}")

    except DatabaseError as e:
        # [except 块] 只有 try 块抛出异常时才进入
        # 此时可以确定: 是"查询阶段"出了问题
        print(f"[查询失败] 数据库错误: {e}")
        # 查询失败, 无需提交, 直接返回
        return None

    else:
        # [else 块] 只有 try 块【完全没有异常】时才进入
        # 此时可以确定: 查询成功了, 可以安全地进行后续操作
        # 如果 commit 在这里失败, 抛出的异常不会被上面的 except 捕获
        # 调用方可以清楚地知道: 是"提交阶段"出了问题
        simulate_db_commit()
        return user


print("=== 场景 1: 正常查询 ===")
fetch_and_process_user(1)

print("\n=== 场景 2: 查询失败 ===")
fetch_and_process_user(0)
```

---

## 8.4 异常的抛出与传递

### 8.4.1 raise: 主动引发异常

有时候你需要主动抛出一个异常 —— 当你检测到一个非法状态, 或者需要将捕获到的异常向上层传递时。

```python
# ============================================================
# raise 的三种用法
# ============================================================

# --- 用法 1: 直接抛出一个新异常 ---
def set_age(age: int):
    """年龄校验: 值必须在合理范围内。"""
    if not isinstance(age, int):
        # 主动抛出 TypeError, 因为类型不对
        raise TypeError(f"年龄必须是整数, 而非 {type(age).__name__}")
    if age < 0 or age > 150:
        # 主动抛出 ValueError, 因为值域不合法
        raise ValueError(f"年龄 {age} 超出合理范围 [0, 150]")
    print(f"年龄设置成功: {age}")

try:
    set_age("twenty")
except TypeError as e:
    print(f"类型错误: {e}")

try:
    set_age(200)
except ValueError as e:
    print(f"值错误: {e}")

# --- 用法 2: 在 except 块中重新抛出当前异常 (bare raise) ---
def process_data(data):
    """处理数据, 记录日志后重新抛出, 让上层决定如何处置。"""
    try:
        result = 100 / data
    except ZeroDivisionError:
        # 记录日志 (此处用 print 模拟)
        print("[日志] process_data: 检测到除零错误, 记录后重新抛出")
        raise  # 不带参数的 raise: 重新抛出当前正在处理的异常, 保留原始堆栈

try:
    process_data(0)
except ZeroDivisionError as e:
    print(f"上层捕获到: {e}")
```

### 8.4.2 raise ... from ...: 异常链与根因追踪 (核心重点)

这是 Python 异常处理中最强大、最被忽视的特性之一。在真实的分层架构中, 底层抛出的异常 (如 `sqlite3.OperationalError`) 对上层业务逻辑毫无意义。你需要将其转化为有业务语义的异常 (如 `UserSignupError`), **同时又不能丢失底层的原始堆栈信息**。`raise ... from ...` 就是为此而生的。

```python
# ============================================================
# raise ... from ... 异常链演示
# 场景: 用户注册服务, 底层 DB 错误 → 上层业务错误, 完整保留根因
# ============================================================

# --- 模拟底层数据库层 ---
class DatabaseConnectionError(Exception):
    """模拟底层数据库连接错误。"""
    pass

def db_insert_user(username: str):
    """模拟数据库插入操作, 强制触发连接错误。"""
    # 假设此时数据库连接中断
    raise DatabaseConnectionError(
        f"无法连接到主库: host=db-primary:5432, 连接超时 (30s)"
    )

# --- 业务服务层 ---
class UserSignupError(Exception):
    """用户注册失败的业务异常。"""
    pass

def signup_user(username: str, email: str):
    """
    用户注册服务。
    使用 raise ... from ... 将底层 DB 错误转化为业务错误,
    同时通过异常链 (__cause__) 完整保留底层堆栈信息。
    """
    print(f"[注册服务] 开始注册用户: {username}")
    try:
        db_insert_user(username)  # 尝试写入数据库
    except DatabaseConnectionError as db_err:
        # 关键: raise BusinessError from original_error
        # Python 会将 db_err 保存在 UserSignupError.__cause__ 中
        # 当打印 Traceback 时, 两个异常的堆栈都会显示
        # 运维/开发人员能同时看到"业务层出错"和"根本原因"
        raise UserSignupError(
            f"用户 '{username}' 注册失败: 存储服务不可用, 请稍后重试"
        ) from db_err  # ← 这里建立了异常链

# --- 调用方 ---
try:
    signup_user("alice", "alice@example.com")
except UserSignupError as e:
    print(f"\n[业务层错误] {e}")
    # 通过 __cause__ 属性访问原始的底层异常
    if e.__cause__:
        print(f"[根本原因] {type(e.__cause__).__name__}: {e.__cause__}")
```

运行上述代码, Traceback 会显示两段信息, 中间夹着:

```
The above exception was the direct cause of the following exception:
```

这正是 `raise ... from ...` 的魔法 —— **它在两个异常之间建立了一条因果链, 解决了分层架构中的"报错断层"问题**。

`Note`: *与 `raise ... from ...` 相对的是隐式异常链: 在 `except` 块内直接 `raise` 一个新异常时, Python 会自动将原始异常保存在 `__context__` 属性中 (而非 `__cause__`), Traceback 会显示 "During handling of the above exception, another exception occurred:"。显式链 (`from`) 比隐式链 (`__context__`) 语义更清晰。*

---

## 8.5 自定义异常与业务语义化

### 8.5.1 为什么需要自定义异常?

当你使用 `ValueError` 或 `RuntimeError` 来表达业务错误时, 捕获方无法通过异常类型判断发生了什么业务事件。自定义异常让异常本身成为一种**自描述的业务文档**。

### 8.5.2 设计自定义异常层级

```python
# ============================================================
# 自定义异常设计实战
# 场景: 银行账户操作系统
# ============================================================

# --- 异常基类: 所有账户业务异常的父类 ---
class AccountError(Exception):
    """账户操作异常的基类。继承自 Exception 而非 BaseException。"""
    pass

# --- 具体业务异常 1: 余额不足 ---
class InsufficientFundsError(AccountError):
    """
    账户余额不足异常。
    携带结构化的业务上下文: 当前余额、尝试金额、缺口金额。
    """
    def __init__(self, balance: float, amount: float):
        self.balance = balance          # 当前余额
        self.amount = amount            # 尝试操作的金额
        self.shortfall = amount - balance  # 资金缺口
        # 调用父类构造器, 传入人类可读的错误消息
        super().__init__(
            f"余额不足: 当前余额 ¥{balance:.2f}, "
            f"尝试转账 ¥{amount:.2f}, "
            f"缺口 ¥{self.shortfall:.2f}"
        )

# --- 具体业务异常 2: 权限拒绝 ---
class PermissionDeniedError(AccountError):
    """
    账户操作权限不足异常。
    携带操作名称和所需权限级别。
    """
    def __init__(self, operation: str, required_level: str, current_level: str):
        self.operation = operation
        self.required_level = required_level
        self.current_level = current_level
        super().__init__(
            f"操作 '{operation}' 被拒绝: "
            f"需要权限级别 '{required_level}', "
            f"当前级别 '{current_level}'"
        )

# --- 账户类 ---
class BankAccount:
    def __init__(self, owner: str, balance: float, permission_level: str = "user"):
        self.owner = owner
        self.balance = balance
        self.permission_level = permission_level  # "user" 或 "admin"

    def transfer(self, amount: float, target_account: "BankAccount"):
        """
        账户转账操作。
        演示自定义异常如何让错误处理代码"自我描述"。
        """
        # 权限检查: 大额转账需要 admin 权限
        if amount > 10000 and self.permission_level != "admin":
            raise PermissionDeniedError(
                operation=f"大额转账 ¥{amount:.2f}",
                required_level="admin",
                current_level=self.permission_level
            )
        # 余额检查
        if amount > self.balance:
            raise InsufficientFundsError(
                balance=self.balance,
                amount=amount
            )
        # 执行转账
        self.balance -= amount
        target_account.balance += amount
        print(f"[转账成功] {self.owner} → {target_account.owner}: ¥{amount:.2f}")

# --- 测试各种场景 ---
alice = BankAccount("Alice", balance=500.0, permission_level="user")
bob = BankAccount("Bob", balance=200.0, permission_level="admin")

print("=== 场景 1: 正常转账 ===")
try:
    alice.transfer(100.0, bob)
except AccountError as e:
    print(f"错误: {e}")

print("\n=== 场景 2: 余额不足 ===")
try:
    alice.transfer(800.0, bob)
except InsufficientFundsError as e:
    # 可以直接访问结构化的业务属性
    print(f"业务错误: {e}")
    print(f"  → 资金缺口: ¥{e.shortfall:.2f}, 建议先充值")

print("\n=== 场景 3: 权限不足 ===")
try:
    alice.transfer(50000.0, bob)
except PermissionDeniedError as e:
    print(f"权限错误: {e}")
    print(f"  → 当前权限: {e.current_level}, 请联系管理员升级")
```

---

## 8.6 finally: 清理操作的绝对铁律

### 8.6.1 finally 的执行保证

`finally` 子句是 Python 给你的**最强承诺**: 无论 `try` 块是正常结束、抛出了异常、还是执行了 `return/break/continue`, `finally` **一定会执行**。

```python
# ============================================================
# finally 执行场景完整演示
# ============================================================

import threading

def demonstrate_finally(scenario: int) -> str:
    """
    演示四种场景下 finally 的行为:
    1. try 正常完成
    2. try 抛出异常并被 except 捕获
    3. try 抛出异常且未被捕获 (异常向上传播)
    4. try 中执行了 return
    """
    lock = threading.Lock()  # 模拟需要释放的锁
    lock.acquire()
    print(f"[场景 {scenario}] 获取锁成功, 开始执行...")

    try:
        if scenario == 1:
            print(f"[场景 {scenario}] try 块正常执行完毕")
        elif scenario == 2:
            raise ValueError("模拟一个被捕获的异常")
        elif scenario == 3:
            raise RuntimeError("模拟一个未被捕获的异常")
        elif scenario == 4:
            print(f"[场景 {scenario}] try 块中执行 return")
            return "提前返回的值"  # 即使 return 在这里, finally 也会先执行

    except ValueError as e:
        # 只捕获 ValueError, RuntimeError 会穿透到上层
        print(f"[场景 {scenario}] except 捕获到: {e}")

    finally:
        # 这里永远会执行 —— 这是释放资源的正确位置
        lock.release()
        print(f"[场景 {scenario}] finally 执行: 锁已释放 ✓")

    return "正常返回"


# 测试场景 1, 2, 4
for s in [1, 2, 4]:
    result = demonstrate_finally(s)
    print(f"[场景 {s}] 函数返回: {result}\n")

# 测试场景 3 (会抛出未捕获异常)
print("=== 场景 3: 异常穿透 ===")
try:
    demonstrate_finally(3)
except RuntimeError as e:
    print(f"上层捕获到穿透异常: {e}")
```

### 8.6.2 致命陷阱: 在 finally 中使用 return ⚠️

```python
# ============================================================
# 警告: finally 中的 return 会"吃掉"异常 —— 这是致命的反模式!
# ============================================================

def dangerous_function():
    """演示在 finally 中使用 return 的危险性。"""
    try:
        raise RuntimeError("我是一个很严重的错误!")
    finally:
        # ⚠️ 这个 return 会导致上面的 RuntimeError 被静默吞掉!
        # 调用方完全不会知道发生了异常
        return "看起来一切正常"  # ← 绝对不要这样做!

result = dangerous_function()
print(f"返回值: {result}")     # 输出: 看起来一切正常
# RuntimeError 彻底消失了 —— 这比"静默失效"更可怕

# ✅ 正确做法: finally 只做资源清理, 绝不使用 return/break/continue
def safe_function():
    """finally 只负责清理, 不影响控制流。"""
    resource = None
    try:
        resource = "已分配的资源"
        raise RuntimeError("真实的错误")
    finally:
        if resource:
            resource = None  # 清理资源
            print("[清理] 资源已释放")
        # 没有 return —— 让异常正常向上传播
```

### 8.6.3 网络套接字清理场景

```python
# ============================================================
# finally 实战: 确保网络套接字在任何情况下都被关闭
# ============================================================

import socket
import contextlib

def fetch_data_from_server(host: str, port: int, request: bytes) -> bytes:
    """
    向服务器发送请求并获取响应。
    使用 finally 确保套接字在任何情况下都会被关闭,
    避免文件描述符泄漏 (fd leak)。
    """
    sock = None  # 在 try 外部初始化为 None, 防止 finally 中引用未定义的变量

    try:
        # 创建套接字 —— 从这里开始, 我们持有了一个系统资源
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.settimeout(5.0)

        print(f"[网络] 正在连接 {host}:{port}...")
        sock.connect((host, port))      # 可能触发 ConnectionRefusedError

        sock.sendall(request)           # 可能触发 OSError
        response = sock.recv(4096)      # 可能触发 socket.timeout

        print(f"[网络] 接收到 {len(response)} 字节的响应")
        return response

    except ConnectionRefusedError:
        print(f"[网络错误] 连接被拒绝: {host}:{port} 未在监听")
        return b""

    except socket.timeout:
        print(f"[网络错误] 连接或读取超时")
        return b""

    finally:
        # 无论上面发生什么 —— 成功, 超时, 报错 ——
        # 这里的套接字关闭代码都会执行, 防止资源泄漏
        if sock is not None:
            sock.close()
            print("[网络] 套接字已安全关闭 ✓")
```

---

## 8.7 with 语句: 异常安全清理的黄金准则

`finally` 虽然强大, 但每次都要手动写 `resource = None` + `if resource is not None: resource.close()` 是繁琐且容易出错的。`with` 语句 (上下文管理器) 将这套模式**封装**起来, 成为 Python 异常安全资源管理的最优解。

### 8.7.1 with 语句 vs. 手动 try-finally

```python
# ============================================================
# with 语句 vs. 手动 try-finally 对比
# ============================================================

# ❌ 不推荐: 手动管理文件资源, 代码繁琐且易遗漏
def read_file_manual(filepath: str) -> str:
    f = None
    try:
        f = open(filepath, "r", encoding="utf-8")
        return f.read()
    except FileNotFoundError:
        print(f"文件不存在: {filepath}")
        return ""
    finally:
        if f is not None:
            f.close()  # 必须手动关闭, 容易被遗忘

# ✅ 推荐: 使用 with 语句, 自动保证文件关闭
def read_file_with(filepath: str) -> str:
    """
    with 语句背后的魔法:
    1. 进入 with 块时, 调用 __enter__() 获取资源
    2. 退出 with 块时 (无论正常还是异常), 调用 __exit__() 释放资源
    这与 try-finally 等价, 但更简洁、更不易出错。
    """
    try:
        with open(filepath, "r", encoding="utf-8") as f:
            # f 在这个块内有效, 退出块后自动关闭
            return f.read()
    except FileNotFoundError:
        print(f"文件不存在: {filepath}")
        return ""
    # 无需 finally! with 已经保证了 f.close() 的调用
```

### 8.7.2 使用 contextmanager 创建自定义上下文管理器

```python
# ============================================================
# contextmanager 装饰器: 创建临时目录的上下文管理器
# ============================================================

import os
import shutil
import tempfile
from contextlib import contextmanager

@contextmanager
def temporary_directory(prefix: str = "tmp_"):
    """
    创建一个临时目录, 并在退出 with 块时自动清理。
    使用 contextmanager 装饰器将生成器函数转为上下文管理器。

    yield 之前的代码 = __enter__() 逻辑 (资源分配)
    yield 之后的代码 = __exit__() 逻辑 (资源清理)
    try-finally 确保即使 with 块内抛出异常, 清理也会执行。
    """
    # --- __enter__ 阶段: 创建临时目录 ---
    tmpdir = tempfile.mkdtemp(prefix=prefix)
    print(f"[临时目录] 已创建: {tmpdir}")

    try:
        yield tmpdir  # 将目录路径暴露给 with 块内的代码

    finally:
        # --- __exit__ 阶段: 无论 with 块内发生什么都清理目录 ---
        shutil.rmtree(tmpdir, ignore_errors=True)
        print(f"[临时目录] 已清理: {tmpdir}")


# 使用示例
print("=== 正常场景 ===")
with temporary_directory(prefix="build_") as tmpdir:
    # 在这里可以安全地在 tmpdir 中创建文件
    test_file = os.path.join(tmpdir, "output.txt")
    with open(test_file, "w") as f:
        f.write("临时数据")
    print(f"[任务] 写入文件: {test_file}")
# with 块结束, 临时目录自动删除

print("\n=== 异常场景 ===")
try:
    with temporary_directory(prefix="crash_") as tmpdir:
        print(f"[任务] 在 {tmpdir} 中工作...")
        raise RuntimeError("任务执行过程中发生了错误!")
        # 即使抛出异常, 临时目录也会被清理
except RuntimeError as e:
    print(f"[捕获异常] {e}")
```

---

## 8.8 Python 3.11+ 前沿特性

### 8.8.1 ExceptionGroup: 并发任务的多异常管理

在并发编程中 (如 `asyncio.gather`, `concurrent.futures`), 多个任务可能**同时**失败, 产生多个不相关的异常。Python 3.11 引入的 `ExceptionGroup` 允许将多个异常打包成一个"异常组"一起抛出。

```python
# ============================================================
# ExceptionGroup 演示 (需要 Python 3.11+)
# 场景: 模拟并发执行多个任务, 收集所有失败并一次性上报
# ============================================================

def run_task(task_id: int):
    """
    模拟一个可能失败的任务。
    奇数 task_id 触发 ValueError, 偶数且非零触发 ConnectionError。
    """
    if task_id % 2 != 0:
        raise ValueError(f"任务 {task_id}: 数据格式校验失败")
    if task_id != 0:
        raise ConnectionError(f"任务 {task_id}: 网络连接中断")
    print(f"任务 {task_id}: 执行成功")

def run_all_tasks(task_ids: list[int]):
    """
    执行所有任务, 收集所有异常, 最后用 ExceptionGroup 一次性抛出。
    这避免了"第一个失败就停止"的问题, 让调用方看到所有失败。
    """
    exceptions = []  # 收集所有任务失败的异常

    for task_id in task_ids:
        try:
            run_task(task_id)
        except (ValueError, ConnectionError) as e:
            # 不立即处理, 先收集起来
            exceptions.append(e)

    # 如果有任何失败, 打包成 ExceptionGroup 一次性抛出
    if exceptions:
        raise ExceptionGroup(
            "并发任务批量失败报告",  # ExceptionGroup 的描述消息
            exceptions              # 包含的异常列表
        )

# --- 使用 except* 处理 ExceptionGroup ---
try:
    run_all_tasks([0, 1, 2, 3, 4])

except* ValueError as eg:
    # except* 语法: 从 ExceptionGroup 中提取所有 ValueError 类型的异常
    # eg.exceptions 是一个包含所有匹配异常的元组
    print(f"\n[批量处理 ValueError] 共 {len(eg.exceptions)} 个数据校验错误:")
    for e in eg.exceptions:
        print(f"  - {e}")

except* ConnectionError as eg:
    # 同时, 提取所有 ConnectionError 类型的异常
    print(f"\n[批量处理 ConnectionError] 共 {len(eg.exceptions)} 个网络错误:")
    for e in eg.exceptions:
        print(f"  - {e}")
```

`Note`: *`except*` (注意星号) 是专门为 `ExceptionGroup` 设计的新语法。与普通 `except` 不同, 多个 `except*` 子句可以**同时**匹配并执行 —— 因为一个 `ExceptionGroup` 中可能同时包含多种类型的异常。*

### 8.8.2 Exception.add_note(): 动态附加调试上下文

`add_note()` 是 Python 3.11 引入的实用方法, 允许在不改变异常类型的情况下, 向异常**动态附加**额外的注释信息。这对于在异常传播过程中逐层添加上下文信息非常有价值。

```python
# ============================================================
# Exception.add_note() 演示 (需要 Python 3.11+)
# 场景: 在异常传播的各个层级添加调试上下文
# ============================================================

import datetime

def validate_config(config: dict):
    """底层配置校验函数。"""
    if "api_key" not in config:
        raise KeyError("缺少必要的配置项: api_key")

def initialize_service(service_name: str, config: dict):
    """中间层服务初始化函数。"""
    try:
        validate_config(config)
    except KeyError as e:
        # 在异常向上传播之前, 附加当前层级的上下文信息
        e.add_note(f"发生在服务初始化阶段: service='{service_name}'")
        e.add_note(f"当前配置键列表: {list(config.keys())}")
        raise  # 重新抛出, 携带了新的 note 信息

def start_application(app_name: str):
    """顶层应用启动函数。"""
    config = {"host": "localhost", "port": 8080}  # 故意缺少 api_key
    try:
        initialize_service("payment-gateway", config)
    except KeyError as e:
        # 在最顶层再附加一条运维相关的排查提示
        e.add_note(f"排查建议: 请检查 .env 文件或环境变量 API_KEY 是否已设置")
        e.add_note(f"发生时间: {datetime.datetime.now().isoformat()}")
        raise

# 捕获并打印完整信息
try:
    start_application("MyApp")
except KeyError as e:
    print(f"异常类型: {type(e).__name__}")
    print(f"异常消息: {e}")
    print(f"\n附加注释 (__notes__):")
    # e.__notes__ 是一个列表, 包含所有通过 add_note() 添加的字符串
    for note in e.__notes__:
        print(f"  📝 {note}")
```

输出结果:

```
异常类型: KeyError
异常消息: '缺少必要的配置项: api_key'

附加注释 (__notes__):
  📝 发生在服务初始化阶段: service='payment-gateway'
  📝 当前配置键列表: ['host', 'port']
  📝 排查建议: 请检查 .env 文件或环境变量 API_KEY 是否已设置
  📝 发生时间: 2024-01-15T10:30:45.123456
```

`Note`: *`add_note()` 的优势在于它不改变异常的类型和原始消息, 也不需要创建新的异常对象。它就像给异常"贴便利贴", 非常适合在异常穿越多个调用层时逐层积累调试信息。*

---

## 8.9 编程哲学: EAFP vs. LBYL

Python 社区有一个重要的编程风格原则: **EAFP** (Easier to Ask for Forgiveness than Permission, 宁求原谅, 勿求许可)。

### 8.9.1 LBYL: 先检查, 后执行 (Look Before You Leap)

```python
# LBYL 风格: 在执行操作之前进行大量的 if 检查
# 这是许多从 C/Java 转来的开发者的本能反应

import os

def read_config_lbyl(filepath: str) -> str:
    # 检查文件是否存在
    if not os.path.exists(filepath):
        return ""
    # 检查是否是文件 (而非目录)
    if not os.path.isfile(filepath):
        return ""
    # 检查是否有读权限
    if not os.access(filepath, os.R_OK):
        return ""
    # 经过层层检查后, 才执行操作
    with open(filepath, "r") as f:
        return f.read()
    # ⚠️ 问题: 在 os.access() 和 open() 之间, 文件可能被删除!
    # 这是一个经典的 TOCTOU (Time-of-Check-Time-of-Use) 竞态条件
```

### 8.9.2 EAFP: 先执行, 后处理 (Python 的推荐风格)

```python
# EAFP 风格: 直接尝试操作, 用 try-except 处理意外
# 这是 Python 的惯用风格 (Pythonic)

def read_config_eafp(filepath: str) -> str:
    """
    EAFP 风格的优势:
    1. 代码更简洁, 主逻辑更突出
    2. 天然消除了 TOCTOU 竞态条件
    3. 对于"成功是常态"的场景, 性能更好 (无需预检查)
    """
    try:
        with open(filepath, "r", encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""       # 文件不存在, 返回默认值
    except PermissionError:
        return ""       # 无权限, 返回默认值
    except OSError as e:
        print(f"读取文件时发生 OS 错误: {e}")
        return ""
```

`Note`: *EAFP 并不是说"永远不要检查"。对于成本极高的操作 (如建立数据库连接), 提前做一次轻量级的合法性验证是合理的。原则是: **不要用一堆 `if` 来预防所有可能的异常**, 而是 **信任操作会成功, 然后优雅地处理例外**。*

### 8.9.3 异常的性能: 廉价但非免费

```python
# ============================================================
# 异常性能说明
# ============================================================

# Python 的异常机制本身是相对廉价的 —— 创建和抛出一个异常
# 的开销远小于许多人的预期。

# ✅ 合理使用: StopIteration 是 Python 迭代协议的核心机制
# for 循环内部依赖 StopIteration 来终止, 这是设计上的例外
class CountDown:
    def __init__(self, n):
        self.n = n
    def __iter__(self):
        return self
    def __next__(self):
        if self.n <= 0:
            raise StopIteration  # 这是迭代协议, 不是"错误"
        self.n -= 1
        return self.n

# ❌ 不合理使用: 用异常替代 if 进行常规流程控制
def check_positive_bad(n: int) -> bool:
    """用异常做流程控制 —— 错误示范。"""
    try:
        assert n > 0
        return True
    except AssertionError:
        return False  # 完全可以用 return n > 0 代替

# ✅ 正确做法
def check_positive_good(n: int) -> bool:
    return n > 0  # 简洁, 清晰, 无性能损耗
```

---

## 8.10 课后练习题与参考答案

### 题目 1: 健壮文件读取器

**要求**: 编写一个 `robust_file_reader(filepath)` 函数, 处理以下三种异常: 文件不存在 (`FileNotFoundError`), 权限缺失 (`PermissionError`), 以及读取中途被中断 (模拟 `OSError`)。使用 `try-except-else-finally` 完整结构。

**参考答案**:

```python
# ============================================================
# 题目 1 参考答案: 健壮文件读取器
# ============================================================

import os

def robust_file_reader(filepath: str) -> str | None:
    """
    健壮的文件读取器。
    演示 try-except-else-finally 的完整四段式结构。

    返回:
        成功时返回文件内容字符串;
        任何错误时返回 None, 并打印错误原因。
    """
    file_handle = None  # 在 try 外初始化, 防止 finally 中 NameError

    print(f"[读取器] 尝试读取文件: {filepath}")

    try:
        # [try 块] 只放核心风险操作: 打开文件
        # 可能触发: FileNotFoundError, PermissionError, OSError
        file_handle = open(filepath, "r", encoding="utf-8")

        # 读取内容 (模拟读取中断: 用一个检查模拟 OSError)
        content = file_handle.read()

        # 模拟: 如果文件内容包含特定标记, 模拟读取中断
        if "##CORRUPT##" in content:
            raise OSError("文件数据损坏, 读取中断 (I/O Error)")

    except FileNotFoundError:
        # 文件路径不存在 —— 这是最常见的情况
        print(f"  [错误] 文件不存在: '{filepath}'")
        print(f"  [建议] 请确认路径是否正确, 或文件是否已被删除")
        return None

    except PermissionError:
        # 当前用户无读取权限
        print(f"  [错误] 权限不足, 无法读取: '{filepath}'")
        print(f"  [建议] 请检查文件权限 (chmod) 或以管理员身份运行")
        return None

    except OSError as e:
        # 其他 I/O 错误: 磁盘故障, 读取中断等
        print(f"  [错误] 读取过程中发生 I/O 错误: {e}")
        return None

    else:
        # [else 块] 只有 try 块完全成功时才进入
        # 此处处理"读取成功后"的逻辑, 如统计行数
        line_count = content.count("\n") + 1
        print(f"  [成功] 读取完毕, 共 {line_count} 行, {len(content)} 字节")
        return content

    finally:
        # [finally 块] 无论成功还是失败, 都确保文件被关闭
        # 防止文件描述符泄漏
        if file_handle is not None and not file_handle.closed:
            file_handle.close()
            print(f"  [清理] 文件句柄已安全关闭 ✓")


# --- 测试 ---
import tempfile

# 场景 1: 正常读取
with tempfile.NamedTemporaryFile(mode="w", suffix=".txt",
                                  delete=False, encoding="utf-8") as f:
    f.write("第一行\n第二行\n第三行")
    tmp_path = f.name

print("=== 场景 1: 正常读取 ===")
result = robust_file_reader(tmp_path)
if result:
    print(f"  内容预览: {result[:20]}")
os.unlink(tmp_path)

# 场景 2: 文件不存在
print("\n=== 场景 2: 文件不存在 ===")
robust_file_reader("/nonexistent/path/file.txt")

# 场景 3: 文件内容损坏 (模拟读取中断)
with tempfile.NamedTemporaryFile(mode="w", suffix=".txt",
                                  delete=False, encoding="utf-8") as f:
    f.write("正常内容\n##CORRUPT##\n损坏数据")
    corrupt_path = f.name

print("\n=== 场景 3: 读取中断 ===")
robust_file_reader(corrupt_path)
os.unlink(corrupt_path)
```

**运行结果预测**:

```
=== 场景 1: 正常读取 ===
[读取器] 尝试读取文件: /tmp/tmpXXXXXX.txt
  [成功] 读取完毕, 共 3 行, 15 字节
  [清理] 文件句柄已安全关闭 ✓
  内容预览: 第一行
第二行
第三行

=== 场景 2: 文件不存在 ===
[读取器] 尝试读取文件: /nonexistent/path/file.txt
  [错误] 文件不存在: '/nonexistent/path/file.txt'
  [建议] 请确认路径是否正确, 或文件是否已被删除

=== 场景 3: 读取中断 ===
[读取器] 尝试读取文件: /tmp/tmpYYYYYY.txt
  [错误] 读取过程中发生 I/O 错误: 文件数据损坏, 读取中断 (I/O Error)
  [清理] 文件句柄已安全关闭 ✓
```

---

### 题目 2: 带自定义异常的账户转账函数

**要求**: 实现 `transfer(from_account, to_account, amount)` 函数, 包含: 自定义异常 (`InsufficientFundsError`, `InvalidAmountError`), `else` 子句 (只在转账成功后记录日志), `finally` 子句 (释放账户锁)。

**参考答案**:

```python
# ============================================================
# 题目 2 参考答案: 带完整异常处理的账户转账函数
# ============================================================

import threading
from dataclasses import dataclass, field
from typing import List

# --- 自定义异常体系 ---
class TransferError(Exception):
    """转账操作相关异常的基类。"""
    pass

class InsufficientFundsError(TransferError):
    """余额不足异常, 携带结构化的业务数据。"""
    def __init__(self, account_id: str, balance: float, amount: float):
        self.account_id = account_id
        self.balance = balance
        self.amount = amount
        self.shortfall = amount - balance
        super().__init__(
            f"账户 {account_id} 余额不足: "
            f"现有 ¥{balance:.2f}, 尝试转出 ¥{amount:.2f}, "
            f"缺口 ¥{self.shortfall:.2f}"
        )

class InvalidAmountError(TransferError):
    """无效转账金额异常。"""
    def __init__(self, amount: float, reason: str):
        self.amount = amount
        super().__init__(f"无效转账金额 ¥{amount:.2f}: {reason}")

# --- 账户数据模型 ---
@dataclass
class Account:
    account_id: str
    owner: str
    balance: float
    transaction_log: List[str] = field(default_factory=list)
    _lock: threading.Lock = field(default_factory=threading.Lock, repr=False)

    def log(self, message: str):
        """记录账户操作日志。"""
        self.transaction_log.append(message)

# --- 核心转账函数 ---
def transfer(from_account: Account, to_account: Account, amount: float) -> bool:
    """
    账户转账函数, 演示自定义异常 + else + finally 的完整协作。

    执行流程:
    1. [try]    参数校验 → 获取锁 → 余额检查 → 执行转账
    2. [except] 分别处理 InvalidAmountError 和 InsufficientFundsError
    3. [else]   只有转账成功时, 才记录交易日志 (确保日志的准确性)
    4. [finally] 无论成功失败, 都释放已获取的账户锁
    """
    # 记录哪些锁被获取了, 用于 finally 中的精确释放
    acquired_locks = []

    try:
        # --- 第一步: 参数合法性校验 (主动防御) ---
        if amount <= 0:
            raise InvalidAmountError(amount, "转账金额必须大于零")
        if amount > 1_000_000:
            raise InvalidAmountError(amount, "单笔转账不得超过 ¥1,000,000")

        # --- 第二步: 获取账户锁 (防止并发竞争) ---
        # 按固定顺序获取锁, 防止死锁 (lock ordering)
        first_lock = from_account._lock
        second_lock = to_account._lock

        first_lock.acquire()
        acquired_locks.append(first_lock)   # 记录已获取, 确保 finally 能释放

        second_lock.acquire()
        acquired_locks.append(second_lock)

        print(f"[转账] 已获取双账户锁")

        # --- 第三步: 业务逻辑校验 (在持有锁的状态下) ---
        if from_account.balance < amount:
            raise InsufficientFundsError(
                account_id=from_account.account_id,
                balance=from_account.balance,
                amount=amount
            )

        # --- 第四步: 执行实际转账 ---
        from_account.balance -= amount
        to_account.balance += amount

        print(f"[转账] 操作完成: {from_account.owner} → {to_account.owner}: ¥{amount:.2f}")

    except InvalidAmountError as e:
        # 金额不合法, 属于调用方错误, 记录并向上传递
        print(f"[转账失败] 参数错误: {e}")
        return False

    except InsufficientFundsError as e:
        # 余额不足, 属于业务错误, 记录并向上传递
        print(f"[转账失败] 余额不足: {e}")
        print(f"  → 建议: 请先充值至少 ¥{e.shortfall:.2f}")
        return False

    else:
        # [else 块]: 只有 try 完全成功 (无异常) 时才进入
        # 此处记录交易日志 —— 如果放在 try 内, 日志记录本身的错误
        # 可能被误认为是转账操作的错误, 导致监控混乱
        log_entry = (
            f"转账成功: ¥{amount:.2f} "
            f"[{from_account.owner}({from_account.account_id})] → "
            f"[{to_account.owner}({to_account.account_id})] | "
            f"余额: ¥{from_account.balance:.2f} / ¥{to_account.balance:.2f}"
        )
        from_account.log(log_entry)
        to_account.log(log_entry)
        print(f"[日志] 交易记录已写入 ✓")
        return True

    finally:
        # [finally 块]: 无论何种结果, 都释放所有已获取的锁
        # 按获取的逆序释放是良好实践 (LIFO)
        for lock in reversed(acquired_locks):
            lock.release()
        if acquired_locks:
            print(f"[清理] 已释放 {len(acquired_locks)} 个账户锁 ✓")


# --- 测试 ---
alice = Account("ACC001", "Alice", 1000.0)
bob = Account("ACC002", "Bob", 500.0)

print("=== 场景 1: 正常转账 ===")
transfer(alice, bob, 300.0)
print(f"  Alice 余额: ¥{alice.balance:.2f}, Bob 余额: ¥{bob.balance:.2f}")

print("\n=== 场景 2: 余额不足 ===")
transfer(alice, bob, 800.0)
print(f"  Alice 余额: ¥{alice.balance:.2f} (未变化)")

print("\n=== 场景 3: 无效金额 ===")
transfer(alice, bob, -100.0)

print("\n=== 交易日志 ===")
for log in alice.transaction_log:
    print(f"  {log}")
```

**运行结果预测**:

```
=== 场景 1: 正常转账 ===
[转账] 已获取双账户锁
[转账] 操作完成: Alice → Bob: ¥300.00
[日志] 交易记录已写入 ✓
[清理] 已释放 2 个账户锁 ✓
  Alice 余额: ¥700.00, Bob 余额: ¥800.00

=== 场景 2: 余额不足 ===
[转账] 已获取双账户锁
[转账失败] 余额不足: 账户 ACC001 余额不足: 现有 ¥700.00, 尝试转出 ¥800.00, 缺口 ¥100.00
  → 建议: 请先充值至少 ¥100.00
[清理] 已释放 2 个账户锁 ✓
  Alice 余额: ¥700.00 (未变化)

=== 场景 3: 无效金额 ===
[转账失败] 参数错误: 无效转账金额 ¥-100.00: 转账金额必须大于零
```

---

### 题目 3: ExceptionGroup 与 except* (Python 3.11+)

**要求**: 模拟一个"批量数据处理管道", 同时处理多条数据记录。使用 `ExceptionGroup` 收集所有失败, 并用 `except*` 分类处理 `ValueError` 和 `TypeError`。

**参考答案**:

```python
# ============================================================
# 题目 3 参考答案: ExceptionGroup + except* 批量异常处理
# 需要 Python 3.11+
# ============================================================

from dataclasses import dataclass
from typing import Any

@dataclass
class DataRecord:
    """模拟一条数据记录。"""
    record_id: str
    payload: Any

def process_record(record: DataRecord) -> dict:
    """
    处理单条数据记录。
    根据 payload 的值模拟不同类型的失败。
    """
    # 类型检查: payload 必须是字典
    if not isinstance(record.payload, dict):
        raise TypeError(
            f"记录 {record.record_id}: payload 类型错误, "
            f"期望 dict, 实际 {type(record.payload).__name__}"
        )

    # 值检查: 必须包含 'value' 字段且为正数
    if "value" not in record.payload:
        raise ValueError(
            f"记录 {record.record_id}: 缺少必要字段 'value'"
        )

    value = record.payload["value"]
    if not isinstance(value, (int, float)) or value < 0:
        raise ValueError(
            f"记录 {record.record_id}: 'value' 必须为非负数, 实际为 {value!r}"
        )

    # 处理成功
    return {"id": record.record_id, "result": value * 2, "status": "ok"}

def batch_process(records: list[DataRecord]) -> list[dict]:
    """
    批量处理所有记录。
    【关键设计】: 不因为单条记录失败而中断整个批次。
    收集所有失败, 最终用 ExceptionGroup 一次性上报, 让调用方统一处理。
    """
    results = []
    failures = []  # 收集所有处理失败的异常

    print(f"[批量处理] 开始处理 {len(records)} 条记录...")

    for record in records:
        try:
            result = process_record(record)
            results.append(result)
            print(f"  ✓ 记录 {record.record_id} 处理成功")
        except (ValueError, TypeError) as e:
            # 不立即中断, 先收集异常
            failures.append(e)
            print(f"  ✗ 记录 {record.record_id} 处理失败: {type(e).__name__}")

    # 如果有任何失败, 打包成 ExceptionGroup
    if failures:
        raise ExceptionGroup(
            f"批量处理失败: {len(failures)}/{len(records)} 条记录出错",
            failures
        )

    print(f"[批量处理] 全部成功!")
    return results


# --- 准备测试数据 ---
test_records = [
    DataRecord("R001", {"value": 10}),           # ✓ 正常
    DataRecord("R002", {"value": 25.5}),          # ✓ 正常
    DataRecord("R003", "not_a_dict"),             # ✗ TypeError: 非字典
    DataRecord("R004", {"value": -5}),            # ✗ ValueError: 负数
    DataRecord("R005", {"name": "missing_value"}),# ✗ ValueError: 缺少字段
    DataRecord("R006", [1, 2, 3]),                # ✗ TypeError: 列表类型
    DataRecord("R007", {"value": 42}),            # ✓ 正常
]

# --- 使用 except* 分类处理 ExceptionGroup ---
print("=" * 50)
successful_results = []

try:
    successful_results = batch_process(test_records)

except* TypeError as type_errors:
    # 专门处理所有类型错误
    # type_errors.exceptions 是一个包含所有 TypeError 的元组
    print(f"\n[类型错误处理器] 发现 {len(type_errors.exceptions)} 个类型错误:")
    for e in type_errors.exceptions:
        print(f"  ⚠️  {e}")
    print(f"  → 处理方案: 这些记录将被路由到人工审核队列")

except* ValueError as value_errors:
    # 专门处理所有值错误
    # 注意: except* 的多个子句可以同时匹配和执行!
    print(f"\n[值错误处理器] 发现 {len(value_errors.exceptions)} 个值错误:")
    for e in value_errors.exceptions:
        print(f"  ⚠️  {e}")
    print(f"  → 处理方案: 这些记录将被写入错误重试队列")

# 打印成功处理的结果 (注意: 即使有异常, 成功处理的结果也被保留)
print(f"\n[最终结果] 成功处理的记录: {len(successful_results)} 条")
# 注意: 由于 ExceptionGroup 被抛出, successful_results 在这里为空
# 在实际工程中, 可以用返回值之外的方式 (如队列) 传递部分成功结果
```

**运行结果预测**:

```
==================================================
[批量处理] 开始处理 7 条记录...
  ✓ 记录 R001 处理成功
  ✓ 记录 R002 处理成功
  ✗ 记录 R003 处理失败: TypeError
  ✗ 记录 R004 处理失败: ValueError
  ✗ 记录 R005 处理失败: ValueError
  ✗ 记录 R006 处理失败: TypeError
  ✓ 记录 R007 处理成功

[类型错误处理器] 发现 2 个类型错误:
  ⚠️  记录 R003: payload 类型错误, 期望 dict, 实际 str
  ⚠️  记录 R006: payload 类型错误, 期望 dict, 实际 list
  → 处理方案: 这些记录将被路由到人工审核队列

[值错误处理器] 发现 2 个值错误:
  ⚠️  记录 R004: 'value' 必须为非负数, 实际为 -5
  ⚠️  记录 R005: 缺少必要字段 'value'
  → 处理方案: 这些记录将被写入错误重试队列

[最终结果] 成功处理的记录: 0 条
```

---

## 本章总结

| 特性 | 核心要点 | 工程价值 |
|------|----------|----------|
| `try-except` 精确捕获 | 永远指定具体异常类型, 禁止裸 `except:` | 避免误捕获 `SystemExit`, `KeyboardInterrupt` |
| `raise ... from ...` | 显式建立异常链, 保留根因堆栈 | 解决分层架构中的"报错断层"问题 |
| `try-except-else` | `else` 只在无异常时执行 | 精确分离各阶段的异常监控范围 |
| `finally` | 无条件执行, 禁止其中使用 `return` | 确保锁, 连接, 文件句柄的可靠释放 |
| `with` 语句 | 上下文管理器自动调用 `__exit__` | 异常安全资源管理的黄金准则 |
| 自定义异常 | 继承 `Exception`, 携带结构化属性 | 让异常成为自描述的业务文档 |
| `ExceptionGroup` + `except*` | Python 3.11+, 并发多异常管理 | 批量任务的故障全量收集与分类处理 |
| `add_note()` | Python 3.11+, 动态附加调试注释 | 无损地在传播链中积累上下文信息 |
| EAFP 哲学 | 先做后处理, 优于频繁的 `if` 检查 | 代码更简洁, 消除 TOCTOU 竞态条件 |

> **最后的架构师箴言**: 异常处理代码是系统最真实的"说明书" —— 它清晰地记录了你的系统在什么情况下会出错, 以及出错后应该做什么。写好异常处理, 就是在为未来凌晨三点排查 Bug 的自己 (或你的同事) 留下一盏明灯。
