# 第九章: 类与面向对象

> **适用读者**: 已掌握 Python 基础语法, 希望深入理解对象模型、内存机制与工程级 OOP 设计的开发者. **环境要求**: Python 3.10+

---

## 9.1 名称、对象、作用域与命名空间

### 9.1.1 万物皆对象: 名称是"标签"而非"容器"

在 C/C++ 中, 变量是一块内存区域, 赋值意味着将数据写入该区域. Python 的模型与之根本不同.

**Python 的核心哲学**: 内存中存在的每一个实体 (整数、字符串、函数、类本身) 都是一个**对象 (Object)**. 变量名只是贴在对象上的一个**标签 (Label/Name)**, 而非对象本身.

```python
# ============================================================
# 示范: 名称是标签, 而非容器
# ============================================================

x = 42
# 内存中发生的事:
# 1. Python 在堆上创建一个整数对象, 值为 42, 引用计数 refcount = 1
# 2. 在当前命名空间 (namespace) 的字典中, 创建键值对: {"x": <int object at 0x...>}
# x 本身不存储 42, 它只是一个指向该对象的"引用"

y = x
# 1. 不创建新对象! 只是将 y 这个标签也指向同一个整数对象
# 2. 该对象的 refcount 变为 2
# 使用 id() 可以验证两个标签指向同一内存地址

print(id(x) == id(y))  # 输出: True -> 同一对象

x = 100
# 1. 在堆上创建一个新的整数对象, 值为 100
# 2. 将 x 这个标签重新指向新对象
# 3. 原来值为 42 的对象 refcount 减 1 (变为 1, 因为 y 仍然指向它)
# 4. y 仍然指向 42, 不受影响

print(y)  # 输出: 42
print(id(x) == id(y))  # 输出: False -> 现在是两个不同的对象
```

> `Note`: *Python 使用引用计数 (Reference Counting) 配合循环垃圾回收器 (Cyclic GC) 来管理对象的生命周期. 当一个对象的 `refcount` 降为 0, 其内存立即被释放.*

------

### 9.1.2 命名空间 (Namespace): 名称的"注册表"

命名空间本质上是一个**字典 (dict)**, 负责将名称映射到对象. Python 中有四类命名空间:

| 命名空间类型                  | 创建时机            | 销毁时机         | 访问方式          |
| ----------------------------- | ------------------- | ---------------- | ----------------- |
| **Built-in (内置)**           | Python 解释器启动时 | 解释器退出时     | 始终可访问        |
| **Global (全局)**             | 模块被加载时        | 模块被卸载时     | `globals()`       |
| **Enclosing (闭包/外层函数)** | 外层函数被调用时    | 外层函数执行完毕 | `nonlocal` 关键字 |
| **Local (局部)**              | 函数/方法被调用时   | 函数/方法返回时  | `locals()`        |

------

### 9.1.3 作用域与 LEGB 规则

当 Python 解释器遇到一个名称时, 它按照固定顺序在各命名空间中查找, 这就是 **LEGB 规则**:

$$\text{查找顺序}: \underbrace{L}*{\text{Local}} \rightarrow \underbrace{E}*{\text{Enclosing}} \rightarrow \underbrace{G}*{\text{Global}} \rightarrow \underbrace{B}*{\text{Built-in}}$$

一旦在某一层找到该名称, 立即停止查找. 若全部未找到, 抛出 `NameError`.

------

### 9.1.4 实战: `local`, `nonlocal`, `global` 关键字对比

```python
# ============================================================
# LEGB 规则与三个关键字的完整对比示例
# ============================================================

# --- 全局命名空间 (Global Namespace) ---
counter = 0          # 全局变量, 存储在模块级字典 globals() 中
message = "global"   # 同上

def outer():
    """外层函数: 创建 Enclosing (闭包) 作用域"""

    # --- 闭包命名空间 (Enclosing Namespace) ---
    # outer() 被调用时创建, 返回时销毁
    enclosing_var = "I am in enclosing scope"

    def inner_local():
        """演示: 局部变量 (Local) 遮蔽 (Shadow) 同名的全局变量"""
        # 此处 message 是局部变量 (因为有赋值语句), 与全局 message 无关
        # Python 在编译函数时就已决定: 有赋值 -> 局部变量
        message = "local"     # 在 inner_local 的 Local 命名空间中创建新标签
        print(f"[inner_local] message = {message}")  # 输出: local
        # 注意: 全局的 message 毫发无损, 未被修改

    def inner_nonlocal():
        """演示: 使用 nonlocal 修改 Enclosing 作用域中的变量"""
        nonlocal enclosing_var
        # nonlocal 声明: 告诉解释器 enclosing_var 不是局部变量
        # 而是向外一层 (outer) 的 Enclosing 命名空间中查找并绑定
        enclosing_var = "MODIFIED by inner_nonlocal"  # 直接修改外层变量
        print(f"[inner_nonlocal] enclosing_var = {enclosing_var}")

    def inner_global():
        """演示: 使用 global 修改 Global 作用域中的变量"""
        global counter
        # global 声明: 告诉解释器 counter 不是局部变量
        # 跳过 Local 和 Enclosing, 直接在 Global 命名空间中操作
        counter += 1  # 修改全局变量 counter
        print(f"[inner_global] counter = {counter}")

    # 按顺序调用三个内部函数
    print(f"[outer] enclosing_var before = {enclosing_var}")
    inner_local()
    print(f"[outer] message (global, unchanged) = {message}")  # 全局 message 未变

    inner_nonlocal()
    print(f"[outer] enclosing_var after = {enclosing_var}")    # 已被修改

    inner_global()

# --- 执行 ---
outer()
print(f"[global] counter after outer() = {counter}")  # 验证全局 counter 已变

# 预期输出:
# [outer] enclosing_var before = I am in enclosing scope
# [inner_local] message = local
# [outer] message (global, unchanged) = global
# [inner_nonlocal] enclosing_var = MODIFIED by inner_nonlocal
# [outer] enclosing_var after = MODIFIED by inner_nonlocal
# [inner_global] counter = 1
# [global] counter after outer() = 1
```

> `Note`: *过度使用 `global` 是反模式 (Anti-pattern). 全局可变状态使代码难以测试和维护. 优先考虑将状态封装在类中.*

------

## 9.2 初探类与对象模型

### 9.2.1 类定义语法

```python
# ============================================================
# 最简类定义
# ============================================================

class Dog:
    """Dog 类的文档字符串 (docstring). 存储在 Dog.__doc__ 中."""

    # 类体 (Class Body) 在 class 语句执行时立即被求值
    species = "Canis lupus familiaris"  # 类变量: 所有 Dog 实例共享

    def __init__(self, name: str, age: int):
        """
        __init__ 是实例初始化方法 (注意: 不是构造函数, 真正的构造是 __new__).
        当执行 Dog("Rex", 3) 时:
          1. Python 先调用 Dog.__new__(Dog) 在堆上分配内存, 返回一个空实例
          2. 然后调用 Dog.__init__(instance, "Rex", 3) 填充该实例的属性
          3. 最终将已初始化的实例返回给调用者
        """
        # self 是对刚被 __new__ 创建的那个实例的引用
        # 以下两行在实例的 __dict__ 中创建条目, 属于实例属性
        self.name = name  # 实例属性: 每个实例独有
        self.age = age    # 实例属性: 每个实例独有

    def bark(self) -> str:
        """实例方法 (Instance Method). self 自动绑定到调用该方法的实例."""
        return f"{self.name} says: Woof!"
```

------

### 9.2.2 类对象 vs 实例对象: 深度对比

```python
# ============================================================
# 验证类对象与实例对象的属性查找机制
# ============================================================

rex = Dog("Rex", 3)
buddy = Dog("Buddy", 5)

# --- 类属性访问 ---
# Python 先在实例的 __dict__ 中查找, 找不到则去类的 __dict__ 查找
print(rex.species)    # -> 先查 rex.__dict__ (无), 再查 Dog.__dict__ (有) -> "Canis..."
print(Dog.species)    # -> 直接查 Dog.__dict__ -> "Canis..."

# --- 实例属性访问 ---
print(rex.name)       # -> 直接在 rex.__dict__ 找到 -> "Rex"
print(buddy.name)     # -> 直接在 buddy.__dict__ 找到 -> "Buddy"

# --- 查看各自的命名空间 ---
print(rex.__dict__)   # -> {'name': 'Rex', 'age': 3}  (只有实例属性)
print(Dog.__dict__)   # -> {'species': '...', '__init__': <func>, 'bark': <func>, ...}

# --- 动态添加实例属性: 只影响当前实例 ---
rex.trick = "roll over"  # 在 rex.__dict__ 中添加新键
print(rex.__dict__)      # -> {'name': 'Rex', 'age': 3, 'trick': 'roll over'}
print(buddy.__dict__)    # -> {'name': 'Buddy', 'age': 5}  (buddy 不受影响)
```

------

### 9.2.3 `self` 的本质: 描述符协议与方法绑定

`self` 不是关键字, 它是**约定俗成的第一个参数名**. 真正的魔法在于 Python 如何将函数自动变成**绑定方法 (Bound Method)**.

```python
# ============================================================
# 揭秘 self: 描述符协议与方法绑定的底层逻辑
# ============================================================

class Cat:
    def meow(self):
        return f"I am {self.name}"

whiskers = Cat()
whiskers.name = "Whiskers"

# --- 方法调用的完整等价形式 ---
# 当你写 whiskers.meow() 时, Python 内部做了以下事情:
# 1. 在 whiskers.__dict__ 中找不到 meow
# 2. 在 Cat.__dict__ 中找到 meow, 它是一个普通函数对象 (function object)
# 3. 由于函数实现了描述符协议 (__get__ 方法),
#    Python 调用 Cat.__dict__['meow'].__get__(whiskers, Cat)
# 4. 这会返回一个"绑定方法"对象, 它将 whiskers 作为第一个参数固化
# 5. 最终调用这个绑定方法

# 以下两种调用方式完全等价:
result1 = whiskers.meow()           # 高级语法: Python 自动完成绑定
result2 = Cat.meow(whiskers)        # 低级语法: 手动传入实例作为 self

print(result1 == result2)  # True

# 验证: 通过类访问得到"非绑定函数", 通过实例访问得到"绑定方法"
print(type(Cat.meow))       # <class 'function'>
print(type(whiskers.meow))  # <class 'method'>
```

------

### 9.2.4 【⚠️ 高危避坑】类变量为可变对象时的数据污染陷阱

这是 Python OOP 中最常见、最隐蔽的 Bug 来源之一.

```python
# ============================================================
# 危险示例: 类变量为可变对象 (list) 导致的数据污染
# ============================================================

class BadStudent:
    """错误示范: 在类级别定义可变默认容器"""
    grades = []  # ❌ 危险! 这是所有实例共享的同一个列表对象

    def __init__(self, name: str):
        self.name = name

    def add_grade(self, grade: int):
        # self.grades -> 在 self.__dict__ 中找不到 grades
        #             -> 去 BadStudent.__dict__ 中找到共享列表
        #             -> .append() 修改的是那个共享列表!
        self.grades.append(grade)

# --- 演示数据污染 ---
alice = BadStudent("Alice")
bob   = BadStudent("Bob")

alice.add_grade(90)
print(alice.grades)  # [90]  <- 看起来正常
bob.add_grade(80)
print(bob.grades)    # [90, 80]  ← ❌ Bob 的成绩里混入了 Alice 的 90!
print(alice.grades)  # [90, 80]  ← ❌ Alice 也被污染了!

# 验证: alice.grades 和 bob.grades 指向同一对象
print(id(alice.grades) == id(bob.grades))  # True -> 这就是污染的根源


# ============================================================
# 正确示范: 在 __init__ 中为每个实例创建独立的容器
# ============================================================

class GoodStudent:
    """正确示范: 实例属性在 __init__ 中初始化"""
    school = "Python Academy"  # ✅ 这是不可变字符串, 共享安全

    def __init__(self, name: str):
        self.name = name
        self.grades = []  # ✅ 每次实例化都创建一个全新的列表对象

    def add_grade(self, grade: int):
        self.grades.append(grade)  # 现在修改的是实例自己的列表

carol = GoodStudent("Carol")
dave  = GoodStudent("Dave")

carol.add_grade(95)
dave.add_grade(70)
print(carol.grades)  # [95]  ✅ 隔离
print(dave.grades)   # [70]  ✅ 隔离
```

> `Note`: *黄金法则: 永远不要将 `list`, `dict`, `set` 等可变对象作为类变量的默认值, 除非你明确需要所有实例共享同一状态 (例如: 全局缓存、连接池). 即便如此, 也应配以显式的文档说明和线程安全机制.*

------

## 9.3 继承、多重继承与私有变量

### 9.3.1 单继承基本用法

```python
# ============================================================
# 单继承: Animal -> Dog
# ============================================================

class Animal:
    """基类 (Base Class / Parent Class)"""

    def __init__(self, name: str, sound: str):
        self.name = name
        self.sound = sound
        print(f"[Animal.__init__] 正在初始化 Animal: {name}")

    def speak(self) -> str:
        """基类方法: 子类可以覆写 (Override)"""
        return f"{self.name} says {self.sound}!"

    def describe(self) -> str:
        return f"I am an animal named {self.name}."


class Dog(Animal):
    """派生类 (Derived Class / Child Class / Subclass)"""

    def __init__(self, name: str, breed: str):
        # super() 返回当前类的父类的代理对象
        # 在单继承中, super().__init__() 等价于 Animal.__init__(self, ...)
        # 但 super() 是动态的, 在多重继承时能正确处理 MRO (见 3.2 节)
        super().__init__(name, sound="Woof")
        self.breed = breed  # Dog 特有的实例属性
        print(f"[Dog.__init__] 正在初始化 Dog: {name}, 品种: {breed}")

    def speak(self) -> str:
        """覆写父类方法: 保留父类行为并扩展"""
        base_speak = super().speak()  # 调用父类的 speak()
        return f"{base_speak} (Tail wagging!)"

    def fetch(self) -> str:
        """Dog 独有的方法"""
        return f"{self.name} fetches the ball!"


# --- 使用示例 ---
rex = Dog("Rex", "German Shepherd")
print(rex.speak())       # Rex says Woof! (Tail wagging!)
print(rex.describe())    # 继承自 Animal, 未覆写 -> I am an animal named Rex.
print(rex.fetch())       # Rex fetches the ball!

# 类型检查
print(isinstance(rex, Dog))     # True
print(isinstance(rex, Animal))  # True  <- 继承使得 is-a 关系成立
print(issubclass(Dog, Animal))  # True
```

------

### 9.3.2 多重继承与 MRO (C3 线性化算法)

Python 支持多重继承, 即一个类可以同时继承多个父类. 这引入了一个经典问题: **菱形继承 (Diamond Problem)** — 当多个父类拥有同名方法时, 应该调用哪一个?

Python 通过 **C3 线性化算法**解决此问题, 其结果存储在类的 `__mro__` 属性中.

**C3 算法的核心公式**:

$$L[C] = C + \text{merge}(L[B_1], L[B_2], \ldots, [B_1, B_2, \ldots])$$

其中 $\text{merge}$ 操作规则: 取每个列表的第一个元素, 检查它是否出现在任何其他列表的**尾部** (非第一个位置). 若不在尾部, 则将其加入结果并从所有列表中删除, 然后重复.

```python
# ============================================================
# 菱形继承与 MRO 的完整演示
#
#       Base
#      /    \
#   Left    Right
#      \    /
#       Child
# ============================================================

class Base:
    def greet(self):
        print("[Base] Hello from Base")


class Left(Base):
    def greet(self):
        print("[Left] Hello from Left")
        super().greet()  # super() 沿 MRO 链调用下一个类的 greet()
                         # 注意: 这里的"下一个"由 Child 的 MRO 决定, 而非 Left 的继承关系!


class Right(Base):
    def greet(self):
        print("[Right] Hello from Right")
        super().greet()  # 同理, 沿 MRO 链继续向上


class Child(Left, Right):
    """多重继承: 同时继承 Left 和 Right"""
    def greet(self):
        print("[Child] Hello from Child")
        super().greet()  # super() 根据 Child.__mro__ 决定下一个调用目标


# --- 查看 MRO ---
# C3 算法计算 Child 的 MRO:
# L[Child] = Child + merge(L[Left], L[Right], [Left, Right])
#          = Child + merge([Left, Base, object], [Right, Base, object], [Left, Right])
# 第1步: Left 不在任何列表的尾部 -> 取出 Left
#          = Child, Left + merge([Base, object], [Right, Base, object], [Right])
# 第2步: Base 在第二个列表的尾部 -> 跳过. Right 不在任何尾部 -> 取出 Right
#          = Child, Left, Right + merge([Base, object], [Base, object], [])
# 第3步: Base -> 取出 Base
#          = Child, Left, Right, Base + merge([object], [object], [])
# 第4步: object -> 取出
# 最终 MRO: [Child, Left, Right, Base, object]

print(Child.__mro__)
# (<class 'Child'>, <class 'Left'>, <class 'Right'>, <class 'Base'>, <class 'object'>)

child = Child()
child.greet()
# 输出 (展示了 super() 沿 MRO 链的协作调用):
# [Child] Hello from Child
# [Left]  Hello from Left
# [Right] Hello from Right
# [Base]  Hello from Base
```

> `Note`: *每个类的 `super().greet()` 调用的目标不是"自己的父类", 而是"在调用该方法的实例所属类的 MRO 中, 当前类的下一个". 这就是为什么 `Left.super().greet()` 最终调用了 `Right.greet()` 而非 `Base.greet()`. 这种机制确保了菱形继承中 `Base` 只被调用一次.*

------

### 9.3.3 私有变量与名称修饰 (Name Mangling)

Python 没有真正的访问控制, 但提供了**名称修饰 (Name Mangling)** 机制来实现"软性私有":

| 命名约定 | 语义                   | 修饰规则           | 可被外部访问?       |
| -------- | ---------------------- | ------------------ | ------------------- |
| `name`   | 公开属性               | 无修饰             | 是                  |
| `_name`  | 约定私有 (Convention)  | 无修饰             | 是 (但请勿随意访问) |
| `__name` | 名称修饰私有 (Mangled) | `_ClassName__name` | 是 (但名称被改变)   |

```python
# ============================================================
# 名称修饰 (Name Mangling) 原理演示
# ============================================================

class BankAccount:
    def __init__(self, owner: str, balance: float):
        self.owner = owner        # 公开属性
        self._ledger = []         # 约定私有: 内部使用, 请勿直接修改
        self.__balance = balance  # 名称修饰: Python 自动将其重命名为 _BankAccount__balance

    def deposit(self, amount: float):
        if amount <= 0:
            raise ValueError("存款金额必须为正数")
        self.__balance += amount  # 类内部可以正常访问 __balance
        self._ledger.append(f"Deposit: +{amount}")

    def get_balance(self) -> float:
        """通过公共接口访问私有属性"""
        return self.__balance


class FraudAccount(BankAccount):
    """子类尝试访问父类的双下划线属性"""
    def steal(self):
        # 在子类中访问 self.__balance 会被修饰为 _FraudAccount__balance
        # 而父类存储的是 _BankAccount__balance, 所以会报 AttributeError
        # 这正是名称修饰的保护效果!
        try:
            return self.__balance  # -> 查找 _FraudAccount__balance, 不存在 -> AttributeError
        except AttributeError as e:
            return f"访问失败: {e}"


acc = BankAccount("Alice", 1000.0)
acc.deposit(500.0)

# 正常访问
print(acc.get_balance())  # 1500.0

# 直接访问会失败 (名称被修饰)
try:
    print(acc.__balance)  # AttributeError: 'BankAccount' object has no attribute '__balance'
except AttributeError as e:
    print(f"直接访问失败: {e}")

# 但通过修饰后的名称仍可访问 (这证明了"保护而非严格限制")
print(acc._BankAccount__balance)  # 1500.0 <- 可以绕过, 但这是不道德的操作

# 验证子类的保护效果
fraud = FraudAccount("Hacker", 0.0)
print(fraud.steal())  # 访问失败: 'FraudAccount' object has no attribute '_FraudAccount__balance'
```

> `Note`: *Python 的哲学是 "We are all consenting adults here" (我们都是成年人). 名称修饰提供的是防止意外覆盖 (特别是在多层继承中), 而非安全壁垒. 对于真正需要保密的数据 (如密码), 请使用加密, 而非依赖语言的访问控制.*

------

## 9.4 高级语法糖与性能魔法

### 9.4.1 装饰器三人组: `@property`, `@classmethod`, `@staticmethod`

```python
# ============================================================
# 装饰器三人组完整示例: 温度转换类
# ============================================================

class Temperature:
    """
    演示三种方法装饰器:
    - @property      : 将方法伪装成只读/可写属性, 实现受控访问
    - @classmethod   : 第一个参数是类本身 (cls), 用于操作类级别状态或提供工厂方法
    - @staticmethod  : 无隐式参数, 是归属于类命名空间的普通工具函数
    """
    # 类变量: 记录所有创建过的温度实例数量
    _instance_count: int = 0

    def __init__(self, celsius: float):
        # 注意: 这里调用 self.celsius = celsius (setter), 而非 self._celsius = celsius
        # 这样可以触发 @property setter 中的验证逻辑
        self.celsius = celsius  # 触发 @celsius.setter

    # ----------------------------------------------------------------
    # @property: 将 celsius 方法变成一个"属性"
    # 访问 obj.celsius 时调用 getter, 不需要加括号
    # ----------------------------------------------------------------
    @property
    def celsius(self) -> float:
        """Getter: 读取摄氏温度"""
        return self._celsius  # 返回私有的存储值

    @celsius.setter
    def celsius(self, value: float):
        """Setter: 写入摄氏温度, 附带验证逻辑"""
        # 绝对零度: -273.15°C, 低于此值在物理上无意义
        if value < -273.15:
            raise ValueError(f"温度 {value}°C 低于绝对零度 (-273.15°C), 不合法!")
        self._celsius = value  # 将验证后的值存储在 "真正的" 私有属性中

    @property
    def fahrenheit(self) -> float:
        """Getter (只读): 动态计算华氏温度, 无需单独存储"""
        # F = C * (9/5) + 32
        return self._celsius * 9 / 5 + 32

    @fahrenheit.setter
    def fahrenheit(self, value: float):
        """Setter: 允许通过华氏温度间接修改摄氏温度"""
        self.celsius = (value - 32) * 5 / 9  # 触发 celsius setter 的验证

    # ----------------------------------------------------------------
    # @classmethod: 类方法, 第一个参数 cls 是类本身
    # 常用于: 工厂方法 (Factory Method) 和操作类变量
    # ----------------------------------------------------------------
    @classmethod
    def from_fahrenheit(cls, fahrenheit: float) -> "Temperature":
        """
        工厂方法: 通过华氏温度创建 Temperature 实例.
        cls 指向 Temperature 类 (或其子类, 支持继承).
        不需要先创建实例, 直接通过类调用: Temperature.from_fahrenheit(98.6)
        """
        celsius = (fahrenheit - 32) * 5 / 9
        return cls(celsius)  # 使用 cls() 而非 Temperature() 以支持子类

    @classmethod
    def get_instance_count(cls) -> int:
        """通过类方法访问类变量"""
        return cls._instance_count

    # ----------------------------------------------------------------
    # @staticmethod: 静态方法, 无隐式参数 (无 self 也无 cls)
    # 本质上是普通函数, 逻辑上与类相关但不依赖类或实例的状态
    # ----------------------------------------------------------------
    @staticmethod
    def is_valid_celsius(value: float) -> bool:
        """
        工具函数: 检查温度值是否合法.
        不需要访问任何类或实例状态, 因此用 @staticmethod.
        可以通过类或实例调用: Temperature.is_valid_celsius(-300)
        """
        return value >= -273.15

    def __repr__(self) -> str:
        return f"Temperature({self._celsius:.2f}°C / {self.fahrenheit:.2f}°F)"


# --- 使用演示 ---
t1 = Temperature(100.0)
print(t1)                   # Temperature(100.00°C / 212.00°F)
print(t1.celsius)           # 100.0  <- @property getter, 像属性一样访问
print(t1.fahrenheit)        # 212.0  <- @property getter

t1.fahrenheit = 32.0        # <- @fahrenheit.setter, 间接修改 celsius
print(t1.celsius)           # 0.0

# 工厂方法: 不需要先实例化
t2 = Temperature.from_fahrenheit(98.6)
print(t2)                   # Temperature(37.00°C / 98.60°F)

# 静态方法: 可通过类或实例调用
print(Temperature.is_valid_celsius(-300))  # False
print(t1.is_valid_celsius(25))             # True

# 验证保护: 尝试设置非法温度
try:
    t3 = Temperature(-999)
except ValueError as e:
    print(e)  # 温度 -999°C 低于绝对零度 (-273.15°C), 不合法!
```

------

### 9.4.2 性能核武器: `__slots__`

当需要创建**数百万个**小型对象时, 默认的 `__dict__` 会带来巨大的内存开销. `__slots__` 通过预先声明属性名称来禁用 `__dict__`, 转而使用更紧凑的内部数组.

```python
# ============================================================
# __slots__ 内存优化对比
# ============================================================
import sys
import tracemalloc

class PointDict:
    """普通类: 每个实例拥有一个 __dict__ (动态字典)"""
    def __init__(self, x: float, y: float, z: float):
        self.x = x
        self.y = y
        self.z = z

class PointSlots:
    """
    使用 __slots__ 的类:
    Python 不再为实例创建 __dict__,
    而是在类内部为每个声明的属性创建固定位置的"槽 (slot)",
    类似 C 语言结构体的内存布局.
    """
    __slots__ = ('x', 'y', 'z')  # 声明所有允许存在的实例属性名称

    def __init__(self, x: float, y: float, z: float):
        self.x = x
        self.y = y
        self.z = z

# --- 单实例内存对比 ---
p_dict  = PointDict(1.0, 2.0, 3.0)
p_slots = PointSlots(1.0, 2.0, 3.0)

print(f"PointDict  实例大小: {sys.getsizeof(p_dict)} bytes")   # 约 48 bytes (不含 __dict__)
print(f"PointSlots 实例大小: {sys.getsizeof(p_slots)} bytes")  # 约 56 bytes (slots 本身)
# 注意: sys.getsizeof 不含 __dict__ 的内容, 需要用 tracemalloc 看总量

# --- 百万实例内存对比 ---
N = 1_000_000

tracemalloc.start()
points_dict = [PointDict(float(i), float(i), float(i)) for i in range(N)]
snapshot1 = tracemalloc.take_snapshot()
del points_dict
tracemalloc.stop()

tracemalloc.start()
points_slots = [PointSlots(float(i), float(i), float(i)) for i in range(N)]
snapshot2 = tracemalloc.take_snapshot()
del points_slots
tracemalloc.stop()

stats1 = snapshot1.statistics('lineno')
stats2 = snapshot2.statistics('lineno')
total1 = sum(s.size for s in stats1) / 1024 / 1024
total2 = sum(s.size for s in stats2) / 1024 / 1024
print(f"\n{N:,} 个实例的总内存占用:")
print(f"  PointDict  (有 __dict__): {total1:.1f} MB")
print(f"  PointSlots (有 __slots__): {total2:.1f} MB")
print(f"  节省比例: {(1 - total2/total1)*100:.1f}%")
# 典型结果: __slots__ 可节省约 40-60% 内存

# --- __slots__ 的限制 ---
try:
    p_slots.color = "red"  # AttributeError: 不能动态添加未声明的属性
except AttributeError as e:
    print(f"\n限制验证: {e}")

# 验证 __dict__ 不存在
print(hasattr(p_slots, '__dict__'))  # False
```

> `Note`: *`__slots__` 的适用场景: 游戏中的粒子系统、数值计算中的向量/矩阵节点、网络包解析中的大量小对象. 不适用于需要动态添加属性的通用对象. 在继承链中使用 `__slots__` 时须谨慎: 子类若不声明 `__slots__`, 仍会有 `__dict__`.*

------

### 9.4.3 现代数据类: `@dataclass`

Python 3.7+ 引入的 `@dataclass` 装饰器可以自动生成样板代码 (boilerplate), 大幅减少冗余.

```python
# ============================================================
# @dataclass 与手动实现的对比
# ============================================================
from dataclasses import dataclass, field
from typing import List

# --- 旧方式: 需要手动编写大量样板代码 ---
class OldProduct:
    def __init__(self, name: str, price: float, tags: List[str]):
        self.name = name
        self.price = price
        self.tags = tags  # ⚠️ 注意: 这里如果用默认值 [] 会有前述的可变对象陷阱

    def __repr__(self):
        return f"OldProduct(name={self.name!r}, price={self.price!r}, tags={self.tags!r})"

    def __eq__(self, other):
        if not isinstance(other, OldProduct):
            return NotImplemented
        return (self.name, self.price, self.tags) == (other.name, other.price, other.tags)


# --- 新方式: @dataclass 自动生成 __init__, __repr__, __eq__ 等 ---
@dataclass
class Product:
    """
    @dataclass 自动生成:
      - __init__(self, name, price, tags)
      - __repr__(self) -> 友好的字符串表示
      - __eq__(self, other) -> 基于字段值的相等比较
    可选生成 (通过参数控制):
      - __lt__, __le__, __gt__, __ge__ (order=True)
      - 使实例不可变 (frozen=True) -> 同时生成 __hash__
    """
    name:  str
    price: float
    # field(default_factory=list) 是处理可变默认值的标准方式
    # 每次实例化时调用 list() 创建新列表, 避免共享陷阱
    tags:  List[str] = field(default_factory=list)

    # 可以添加自定义方法
    def apply_discount(self, percent: float) -> "Product":
        """返回打折后的新实例 (不修改原实例)"""
        return Product(
            name=f"{self.name} (Sale)",
            price=self.price * (1 - percent / 100),
            tags=self.tags + ["sale"]
        )


@dataclass(frozen=True)  # frozen=True -> 所有字段不可修改 -> 自动生成 __hash__
class Coordinate:
    """不可变数据类: 可以作为字典的键或集合的元素"""
    x: float
    y: float


# --- 使用演示 ---
p1 = Product("Laptop", 999.99, ["electronics", "computers"])
p2 = Product("Laptop", 999.99, ["electronics", "computers"])

print(p1)         # Product(name='Laptop', price=999.99, tags=['electronics', 'computers'])
print(p1 == p2)   # True  <- @dataclass 自动生成了基于字段的 __eq__

sale = p1.apply_discount(10)
print(sale)       # Product(name='Laptop (Sale)', price=899.991, tags=['electronics', 'computers', 'sale'])

coord = Coordinate(3.14, 2.71)
print(coord)      # Coordinate(x=3.14, y=2.71)
coords_set = {coord, Coordinate(1.0, 2.0)}  # 可哈希, 可用于集合
```

------

### 9.4.4 鸭子类型 (Duck Typing): Python OOP 的哲学核心

> *"If it walks like a duck and quacks like a duck, then it must be a duck."* (如果它走路像鸭子, 叫声像鸭子, 那它就是鸭子.)

Python 不依赖类型层级 (继承关系) 来判断对象是否可用, 而是检查对象是否拥有所需的**行为 (方法和属性)**.

```python
# ============================================================
# 鸭子类型: 无需继承共同基类, 只需实现相同接口
# ============================================================

class Duck:
    def quack(self): return "Quack!"
    def walk(self):  return "Waddle waddle"

class Person:
    """一个能模仿鸭子的人类, 不继承 Duck"""
    def __init__(self, name): self.name = name
    def quack(self): return f"{self.name} says: Quack quack!"
    def walk(self):  return f"{self.name} walks funny"

class Robot:
    """一个机器人, 也实现了鸭子接口"""
    def quack(self): return "BEEP-QUACK"
    def walk(self):  return "Mechanical waddle"

def make_it_quack(duck_like_object):
    """
    此函数不关心参数的类型 (isinstance 检查),
    只要对象拥有 quack() 方法, 就可以正常工作.
    这就是鸭子类型的核心: 接口 > 继承.
    """
    print(duck_like_object.quack())
    print(duck_like_object.walk())
    print("---")

# 三种完全不同类型的对象, 都可以传入同一个函数
make_it_quack(Duck())
make_it_quack(Person("Alice"))
make_it_quack(Robot())
```

> `Note`: *鸭子类型配合 `abc.ABC` (抽象基类) 可以在保持灵活性的同时提供接口约束. `Protocol` (Python 3.8+) 则进一步提供了静态类型检查层面的鸭子类型支持, 无需继承即可进行类型提示.*

------

## 9.5 迭代器与生成器

### 9.5.1 迭代器协议: `__iter__` 与 `__next__`

Python 的 `for` 循环、`list()`、`sum()` 等内置函数都依赖**迭代器协议 (Iterator Protocol)**.

```python
# ============================================================
# 手动实现迭代器: 反向遍历序列
# ============================================================

class ReverseIterator:
    """
    手动实现一个反向迭代器.
    迭代器协议要求实现两个方法:
      1. __iter__(self): 返回迭代器对象自身 (通常是 self)
                        当对象被用于 for 循环或 iter() 时触发
      2. __next__(self): 返回下一个元素
                        当 for 循环需要下一个值时触发
                        当序列耗尽时, 必须抛出 StopIteration 异常
                        这个异常是 for 循环结束的信号
    """

    def __init__(self, data: list):
        self._data = data      # 保存对原列表的引用 (不复制数据)
        self._index = len(data) - 1  # 指针: 从最后一个元素开始

    def __iter__(self):
        """
        返回迭代器自身.
        这使得 ReverseIterator 既是"可迭代对象 (Iterable)"
        又是"迭代器 (Iterator)".
        区别:
          - Iterable: 实现了 __iter__, 可以被迭代 (如 list, tuple, str)
          - Iterator: 实现了 __iter__ 和 __next__, 是迭代的"执行者"
        """
        return self

    def __next__(self):
        """
        返回下一个元素 (此处为反向遍历, 即从尾到头).
        触发时机: 每次 for 循环迭代, 或手动调用 next(iterator) 时.
        """
        if self._index < 0:
            # 所有元素已遍历完毕, 抛出 StopIteration 通知 for 循环停止
            # StopIteration 是正常的流控制信号, 不是错误
            raise StopIteration
        value = self._data[self._index]  # 取出当前索引的元素
        self._index -= 1                 # 指针向前移动
        return value


# --- 使用示例 ---
data = [10, 20, 30, 40, 50]
rev_iter = ReverseIterator(data)

# for 循环的本质是:
# 1. 调用 iter(rev_iter) -> 触发 rev_iter.__iter__() -> 返回 rev_iter 本身
# 2. 循环调用 next(rev_iter) -> 触发 rev_iter.__next__()
# 3. 直到 __next__ 抛出 StopIteration
for value in rev_iter:
    print(value, end=" ")  # 输出: 50 40 30 20 10
print()

# 手动控制迭代
rev_iter2 = ReverseIterator([1, 2, 3])
print(next(rev_iter2))  # 3
print(next(rev_iter2))  # 2
print(next(rev_iter2))  # 1
try:
    print(next(rev_iter2))  # 抛出 StopIteration
except StopIteration:
    print("迭代完毕!")
```

------

### 9.5.2 生成器: `yield` 的底层逻辑

生成器是一种特殊的迭代器, 通过 `yield` 关键字实现. 它的核心优势是**惰性计算 (Lazy Evaluation)**: 只在需要时才计算下一个值, 而非一次性生成所有数据.

```python
# ============================================================
# yield 的底层逻辑: 函数状态的挂起与恢复
# ============================================================

def fibonacci_generator(limit: int):
    """
    斐波那契数列生成器.

    当 Python 解析器看到函数体中包含 yield 关键字时,
    它不会创建普通的函数对象, 而是创建一个"生成器函数 (Generator Function)".

    调用生成器函数 (如 gen = fibonacci_generator(10)) 时:
      - 不执行任何函数体代码!
      - 返回一个"生成器对象 (Generator Object)"
      - 生成器对象内部保存了函数的完整执行上下文 (局部变量、指令指针等)
      - 类似于 CPU 的上下文切换: 函数状态被"冻结"在内存中

    每次调用 next(gen) 时:
      - 从上次 yield 语句之后恢复执行 (解冻函数上下文)
      - 运行到下一个 yield 语句
      - 将 yield 后的表达式值返回给调用者
      - 再次"冻结"函数状态, 等待下一次 next() 调用
    """
    a, b = 0, 1  # 局部变量, 被保存在生成器的帧对象 (frame object) 中

    while a <= limit:
        yield a  # 挂起点: 将 a 的值返回给调用者, 暂停执行, 保留 a, b 的当前值
        # ↑ 执行流在此处"暂停", 直到下一次 next() 被调用才从这里继续
        a, b = b, a + b  # 恢复后继续执行这一行, 然后循环回 while


# 创建生成器对象 (此时函数体完全没有执行!)
gen = fibonacci_generator(100)
print(type(gen))  # <class 'generator'>

# 逐个获取值
print(next(gen))  # 0  <- 第一次执行到 yield a, a=0
print(next(gen))  # 1  <- 恢复, a,b=1,1; 循环; yield a, a=1
print(next(gen))  # 1  <- 恢复, a,b=1,2; 循环; yield a, a=1

# 用 for 循环消耗剩余值
for n in gen:
    print(n, end=" ")  # 2 3 5 8 13 21 34 55 89
print()
```

**生成器 vs 普通列表函数的性能对比**:

```python
# ============================================================
# 内存对比: list 实现 vs generator 实现
# ============================================================
import sys

def fib_list(limit: int) -> list:
    """一次性计算所有结果, 存入列表"""
    result = []
    a, b = 0, 1
    while a <= limit:
        result.append(a)
        a, b = b, a + b
    return result

def fib_gen(limit: int):
    """生成器: 惰性计算, 不存储任何中间结果"""
    a, b = 0, 1
    while a <= limit:
        yield a
        a, b = b, a + b

LIMIT = 10_000_000

# list 实现: 所有元素立即存入内存
fib_l = fib_list(LIMIT)
print(f"list 内存占用: {sys.getsizeof(fib_l):,} bytes")  # 约 数百 KB

# generator 实现: 只存储当前执行帧, 与 LIMIT 无关
fib_g = fib_gen(LIMIT)
print(f"generator 内存占用: {sys.getsizeof(fib_g)} bytes")  # 约 112 bytes (固定!)

# 结论: 对于 PB 级数据流, 生成器用 O(1) 空间换取了 O(n) 的时间遍历
# 这就是"时间换空间"哲学在 Python 中的体现
```

> `Note`: *生成器处理 PB 级数据的原理: 生成器对象的内存大小是**常量** (约 112 bytes), 与数据集大小无关. 它通过时间换空间 — 每次只计算并持有一个元素, 前一个元素在被 `next()` 取走后即可被垃圾回收, 从而使内存峰值维持在 $O(1)$ 水平. 日志流分析、数据库游标、网络包处理等场景均依赖此机制.*

------

### 9.5.3 生成器表达式与惰性计算

```python
# ============================================================
# 生成器表达式 vs 列表推导式: 语法与内存对比
# ============================================================

# 列表推导式: 立即计算, 所有结果存入内存
squares_list = [x**2 for x in range(10_000_000)]   # 约 80 MB
print(f"list comprehension 内存: {sys.getsizeof(squares_list):,} bytes")

# 生成器表达式: 惰性计算, 仅创建生成器对象
# 语法差异: 将 [] 换成 () 即可
squares_gen = (x**2 for x in range(10_000_000))    # 约 112 bytes
print(f"generator expression 内存: {sys.getsizeof(squares_gen)} bytes")

# 使用场景: 当只需要遍历一次且不需要随机访问时, 优先使用生成器表达式
total = sum(x**2 for x in range(10_000_000))  # sum() 直接消费生成器, 无需中间列表
print(f"0~9999999 的平方和: {total}")

# 链式生成器: 多级惰性处理管道, 全程 O(1) 内存
lines = ("  Hello World  ", "  Python  ", "  Generator  ")
pipeline = (
    word
    for line in lines           # 第一级: 逐行处理
    for word in line.split()    # 第二级: 拆分单词
    if len(word) > 4            # 第三级: 过滤短词
)
# 以上三行代码没有执行任何实际计算!
# 所有操作被"延迟"到 for 循环消费时才逐步执行
print(list(pipeline))  # ['Hello', 'World', 'Python', 'Generator']
```

------

### 9.5.4 资源管理: 上下文管理器与 `contextlib`

OOP 代码中经常需要管理文件、网络连接、数据库事务等需要显式释放的资源. 上下文管理器通过 `with` 语句提供了安全的资源生命周期管理.

```python
# ============================================================
# 方法一: 手动实现上下文管理器协议
# 需要实现 __enter__ 和 __exit__ 两个魔术方法
# ============================================================

class DatabaseConnection:
    """
    模拟数据库连接的上下文管理器.
    确保无论是否发生异常, 连接都会被正确关闭.
    """

    def __init__(self, db_url: str):
        self.db_url = db_url
        self.connection = None

    def __enter__(self):
        """
        进入 with 块时触发.
        with DatabaseConnection("...") as conn: 中的 conn
        就是 __enter__ 的返回值.
        """
        print(f"[__enter__] 正在建立数据库连接: {self.db_url}")
        self.connection = f"<Connection to {self.db_url}>"  # 模拟连接对象
        return self.connection  # 将连接对象绑定到 as 后的变量

    def __exit__(self, exc_type, exc_val, exc_tb):
        """
        离开 with 块时触发 (无论正常退出还是发生异常).
        参数:
          exc_type : 异常类型 (无异常时为 None)
          exc_val  : 异常实例 (无异常时为 None)
          exc_tb   : 异常回溯 (Traceback) 对象 (无异常时为 None)
        返回值:
          True  -> 吞掉异常 (异常不再向上传播)
          False/None -> 异常继续向上传播
        """
        if exc_type:
            print(f"[__exit__] 检测到异常: {exc_type.__name__}: {exc_val}")
            print("[__exit__] 正在回滚事务...")
        else:
            print("[__exit__] 操作成功, 正在提交事务...")

        print(f"[__exit__] 正在关闭连接: {self.connection}")
        self.connection = None
        return False  # 不吞掉异常, 让异常继续传播


# --- 正常使用 ---
with DatabaseConnection("postgresql://localhost/mydb") as conn:
    print(f"[with block] 使用连接: {conn}")
    # 正常执行操作...

print()  # 分隔线

# --- 异常情况: __exit__ 仍然被调用 ---
try:
    with DatabaseConnection("postgresql://localhost/mydb") as conn:
        print(f"[with block] 正在执行危险操作...")
        raise ValueError("SQL 语法错误!")  # 模拟异常
        print("这行不会执行")
except ValueError as e:
    print(f"[外部] 捕获到异常: {e}")


# ============================================================
# 方法二: 使用 contextlib.contextmanager 装饰器
# 用生成器语法简化上下文管理器的实现
# ============================================================
from contextlib import contextmanager

@contextmanager
def timer(label: str):
    """
    计时上下文管理器.
    yield 之前的代码对应 __enter__,
    yield 之后的代码对应 __exit__.
    yield 的值对应 as 后的变量.
    """
    import time
    start = time.perf_counter()
    print(f"[{label}] 开始计时...")
    try:
        yield  # 控制权转交给 with 块内的代码
    finally:
        # finally 确保无论是否发生异常都会计算耗时
        elapsed = time.perf_counter() - start
        print(f"[{label}] 耗时: {elapsed:.6f} 秒")


with timer("列表推导式") as t:
    result = [x**2 for x in range(100_000)]

with timer("生成器求和") as t:
    result = sum(x**2 for x in range(100_000))
```

> `Note`: *安全第一. 任何涉及外部资源 (文件 I/O, 网络套接字, 数据库连接, 互斥锁) 的代码都应通过 `with` 语句管理. 裸露的 `try/finally` 块虽然等价, 但可读性更差且更容易出错.*

------

## 9.6 课后练习题与全量参考答案

### 题目 1: 变量作用域

**要求**: 编写一个包含三层嵌套的函数结构, 分别展示:

1. 修改局部变量 (不影响外层)
2. 使用 `nonlocal` 修改闭包变量
3. 使用 `global` 修改全局变量

------

**参考答案**:

```python
# ============================================================
# 题目 1 参考答案: 三层嵌套函数演示三种变量作用域控制
# ============================================================

# 全局命名空间
global_state = {"count": 0, "log": []}  # 全局可变对象


def scope_demo():
    """外层函数: 提供 Enclosing 作用域"""
    enclosing_total = 0  # 闭包变量

    def modifier():
        """中层函数: 修改闭包变量"""
        nonlocal enclosing_total  # 声明: enclosing_total 来自 Enclosing 作用域
        enclosing_total += 10
        print(f"[modifier] enclosing_total 已修改为: {enclosing_total}")

        def inner():
            """内层函数: 同时演示三种场景"""
            # --- 场景 1: 局部变量 (不影响任何外层) ---
            local_var = "I am purely local"
            print(f"[inner] local_var = {local_var}")

            # --- 场景 2: nonlocal (修改 modifier 的局部变量, 即 Enclosing 作用域) ---
            # 注意: nonlocal 会沿 LEGB 向外搜索, 直到找到该名称的第一个绑定
            nonlocal enclosing_total
            enclosing_total += 100
            print(f"[inner] enclosing_total 修改为: {enclosing_total}")

            # --- 场景 3: global (直接操作全局命名空间) ---
            global global_state
            global_state["count"] += 1
            global_state["log"].append(f"Call #{global_state['count']}")
            print(f"[inner] global_state = {global_state}")

        inner()

    modifier()
    modifier()  # 第二次调用, 验证 enclosing_total 的状态在调用间持久保持
    print(f"[scope_demo] 最终 enclosing_total = {enclosing_total}")


scope_demo()
print(f"\n[global] 最终 global_state = {global_state}")

# 预期输出:
# [modifier] enclosing_total 已修改为: 10
# [inner] local_var = I am purely local
# [inner] enclosing_total 修改为: 110
# [inner] global_state = {'count': 1, 'log': ['Call #1']}
# [modifier] enclosing_total 已修改为: 120
# [inner] local_var = I am purely local
# [inner] enclosing_total 修改为: 220
# [inner] global_state = {'count': 2, 'log': ['Call #1', 'Call #2']}
# [scope_demo] 最终 enclosing_total = 220
# [global] 最终 global_state = {'count': 2, 'log': ['Call #1', 'Call #2']}
```

------

### 题目 2: OOP 设计 — 电商库存系统

**要求**: 设计一个电商库存系统, 包含:

- 基类 `Product` (商品)
- 派生类 `PhysicalProduct` (实体商品) 和 `DigitalProduct` (数字商品)
- 正确使用类变量 (仓库地址) 与实例变量 (商品数量)
- 实现库存检查、入库、出库逻辑

------

**参考答案**:

```python
# ============================================================
# 题目 2 参考答案: 电商库存系统
# ============================================================
from dataclasses import dataclass, field
from abc import ABC, abstractmethod
from typing import List, Dict


class Product(ABC):
    """
    商品基类 (抽象基类, 不可直接实例化).
    类变量: 仓库信息 (所有商品共享)
    实例变量: 商品 ID, 名称, 价格, 库存量
    """
    # 类变量: 全局仓库配置, 所有 Product 子类实例共享
    # ✅ 使用不可变类型 (str) 作为类变量是安全的
    warehouse_address: str = "上海市浦东新区张江高科技园区"
    _registry: Dict[str, "Product"] = {}  # 商品注册表 (类级别的单例字典)

    def __init__(self, product_id: str, name: str, price: float, initial_stock: int = 0):
        if price < 0:
            raise ValueError(f"价格不能为负数: {price}")
        if initial_stock < 0:
            raise ValueError(f"初始库存不能为负数: {initial_stock}")

        self.product_id = product_id
        self.name = name
        self.price = price
        self._stock = initial_stock  # 私有: 通过 property 访问
        self._transaction_log: List[str] = []  # ✅ 实例变量: 每个商品有独立的交易日志

        # 注册到类级别的注册表
        Product._registry[product_id] = self

    @property
    def stock(self) -> int:
        return self._stock

    def restock(self, quantity: int):
        """入库"""
        if quantity <= 0:
            raise ValueError("入库数量必须为正整数")
        self._stock += quantity
        self._transaction_log.append(f"入库 +{quantity}, 当前库存: {self._stock}")
        print(f"[{self.name}] 入库 {quantity} 件, 当前库存: {self._stock}")

    def sell(self, quantity: int):
        """出库 (抽象逻辑, 子类可扩展)"""
        if quantity <= 0:
            raise ValueError("销售数量必须为正整数")
        if quantity > self._stock:
            raise ValueError(f"库存不足! 请求 {quantity}, 实际库存 {self._stock}")
        self._stock -= quantity
        self._transaction_log.append(f"出库 -{quantity}, 当前库存: {self._stock}")

    @abstractmethod
    def get_shipping_info(self) -> str:
        """抽象方法: 子类必须实现各自的配送信息"""
        ...

    @classmethod
    def find_by_id(cls, product_id: str) -> "Product":
        """类方法: 从注册表中查找商品"""
        product = cls._registry.get(product_id)
        if not product:
            raise KeyError(f"商品 {product_id} 不存在")
        return product

    @staticmethod
    def is_valid_price(price: float) -> bool:
        """静态工具方法: 验证价格合法性"""
        return isinstance(price, (int, float)) and price >= 0

    def __repr__(self) -> str:
        return (f"{type(self).__name__}(id={self.product_id!r}, "
                f"name={self.name!r}, price={self.price}, stock={self._stock})")


class PhysicalProduct(Product):
    """实体商品: 需要物流, 有重量"""

    def __init__(self, product_id: str, name: str, price: float,
                 weight_kg: float, initial_stock: int = 0):
        super().__init__(product_id, name, price, initial_stock)
        self.weight_kg = weight_kg

    def get_shipping_info(self) -> str:
        return (f"实体商品 [{self.name}], 重量: {self.weight_kg}kg, "
                f"发货仓库: {Product.warehouse_address}")

    def sell(self, quantity: int):
        """覆写 sell: 添加物理库存扣减前的额外检查"""
        super().sell(quantity)
        print(f"[实体] {self.name} 已出库 {quantity} 件, 准备从 {Product.warehouse_address} 发货")


class DigitalProduct(Product):
    """数字商品: 无需物流, 库存可设为无限"""

    UNLIMITED_STOCK = -1  # 类常量: 标识无限库存

    def __init__(self, product_id: str, name: str, price: float,
                 download_url: str, unlimited: bool = True):
        # 数字商品通常库存无限, 用 -1 表示
        initial_stock = self.UNLIMITED_STOCK if unlimited else 0
        super().__init__(product_id, name, price, initial_stock)
        self.download_url = download_url

    @property
    def stock(self) -> int:
        """覆写 stock getter: 无限库存显示为 ∞"""
        return self._stock

    def sell(self, quantity: int):
        """数字商品出库: 若无限库存则不扣减"""
        if self._stock == self.UNLIMITED_STOCK:
            self._transaction_log.append(f"数字下载 x{quantity} (无限库存)")
            print(f"[数字] {self.name} 下载链接已发送: {self.download_url}")
        else:
            super().sell(quantity)

    def get_shipping_info(self) -> str:
        return f"数字商品 [{self.name}], 下载链接: {self.download_url} (无需物流)"


# --- 使用演示 ---
if __name__ == "__main__":
    # 创建商品
    laptop = PhysicalProduct("P001", "MacBook Pro", 12999.0, weight_kg=1.4, initial_stock=5)
    ebook  = DigitalProduct("D001", "Python 深度实战", 69.0, "https://example.com/dl/python")

    print("=== 库存系统初始状态 ===")
    print(laptop)
    print(ebook)

    print("\n=== 执行入库操作 ===")
    laptop.restock(10)

    print("\n=== 执行出库操作 ===")
    laptop.sell(3)
    ebook.sell(100)  # 数字商品: 不扣减库存

    print(f"\n=== 配送信息 ===")
    print(laptop.get_shipping_info())
    print(ebook.get_shipping_info())

    print(f"\n=== 仓库地址 (类变量, 所有商品共享) ===")
    print(f"laptop.warehouse_address: {laptop.warehouse_address}")
    print(f"ebook.warehouse_address:  {ebook.warehouse_address}")
    print(f"两者是同一对象: {laptop.warehouse_address is ebook.warehouse_address}")

    print(f"\n=== 通过类方法查找商品 ===")
    found = Product.find_by_id("P001")
    print(found)

    print(f"\n=== 交易日志 (实例变量, 各自独立) ===")
    print(f"laptop 日志: {laptop._transaction_log}")
    print(f"ebook  日志: {ebook._transaction_log}")
```

------

### 题目 3: 迭代器实战 — 斐波那契数列生成器

**要求**: 实现斐波那契数列的两种版本:

1. `list` 版本: 预先生成所有值
2. `yield` 生成器版本: 惰性计算

对比两者在处理前 100 万项时的内存开销.

------

**参考答案**:

```python
# ============================================================
# 题目 3 参考答案: 斐波那契数列 — list vs generator 内存对比
# ============================================================
import sys
import tracemalloc
import time


# --- 实现一: list 版本 ---
def fibonacci_list(n: int) -> list:
    """
    预先计算前 n 项斐波那契数列, 存储在列表中.
    时间复杂度: O(n)
    空间复杂度: O(n) — 所有 n 个数都存在内存中
    """
    if n <= 0:
        return []
    fibs = [0, 1]
    for _ in range(2, n):
        fibs.append(fibs[-1] + fibs[-2])
    return fibs[:n]


# --- 实现二: generator 版本 (类方式实现迭代器协议) ---
class FibonacciIterator:
    """
    通过类实现斐波那契迭代器 (演示迭代器协议).
    时间复杂度: O(1) per next() call
    空间复杂度: O(1) — 只存储 a, b, count 三个变量
    """
    def __init__(self, n: int):
        self._n = n      # 最多生成 n 项
        self._a = 0      # 当前项
        self._b = 1      # 下一项
        self._count = 0  # 已生成项数

    def __iter__(self):
        return self  # 迭代器返回自身

    def __next__(self):
        if self._count >= self._n:
            raise StopIteration  # 已生成足够多的项, 通知 for 循环停止
        value = self._a
        self._a, self._b = self._b, self._a + self._b  # 状态推进
        self._count += 1
        return value


# --- 实现三: generator 函数版本 (最简洁) ---
def fibonacci_generator(n: int):
    """
    使用 yield 实现的生成器版本.
    本质与 FibonacciIterator 相同, 但代码更简洁.
    Python 自动将 yield 函数转换为实现迭代器协议的对象.
    """
    a, b = 0, 1
    for _ in range(n):
        yield a          # 挂起: 将 a 的值返回, 保存 a, b, _ 的当前状态
        a, b = b, a + b  # 恢复: 下次 next() 时从这里继续执行


# --- 性能与内存对比 ---
N = 1_000_000
print(f"对比前 {N:,} 项斐波那契数列的内存与时间开销\n")
print(f"{'方式':<25} {'耗时(ms)':<15} {'内存(MB)':<15} {'最后三项'}")
print("-" * 75)


def benchmark(label: str, factory):
    tracemalloc.start()
    t0 = time.perf_counter()

    result = factory()
    # 消费生成器/列表 (取最后三项验证正确性)
    last_three = []
    for val in result:
        last_three = last_three[-2:] + [val]

    elapsed = (time.perf_counter() - t0) * 1000
    snapshot = tracemalloc.take_snapshot()
    tracemalloc.stop()

    total_mb = sum(s.size for s in snapshot.statistics('lineno')) / 1024 / 1024
    print(f"{label:<25} {elapsed:<15.1f} {total_mb:<15.2f} {last_three}")


benchmark("list 版本",              lambda: fibonacci_list(N))
benchmark("类迭代器版本",            lambda: FibonacciIterator(N))
benchmark("generator 函数版本",      lambda: fibonacci_generator(N))

# 预期输出 (数值因机器而异, 规律一致):
# 方式                      耗时(ms)        内存(MB)        最后三项
# ---------------------------------------------------------------------------
# list 版本                 ~800           ~120.00        [...]  (存储所有值)
# 类迭代器版本              ~600           ~0.05          [...]  (O(1) 空间)
# generator 函数版本        ~550           ~0.05          [...]  (O(1) 空间)

# --- 单项内存验证 ---
print(f"\n--- 对象大小验证 ---")
fib_l = fibonacci_list(100)
fib_g = fibonacci_generator(100)
fib_i = FibonacciIterator(100)
print(f"list(100 items) 大小:      {sys.getsizeof(fib_l)} bytes")
print(f"generator 对象大小:        {sys.getsizeof(fib_g)} bytes")
print(f"FibonacciIterator 大小:    {sys.getsizeof(fib_i)} bytes")
```

**预期运行结果预测**:

| 方式                 | 内存峰值 | 说明                            |
| -------------------- | -------- | ------------------------------- |
| `list` 版本          | ~120 MB  | 所有 $10^6$ 个大整数驻留内存    |
| 类迭代器版本         | ~0.05 MB | 只存 `a`, `b`, `count` 三个变量 |
| `generator` 函数版本 | ~0.05 MB | 只存执行帧 (frame object)       |

> `Note`: *斐波那契数增长速率约为 $\varphi^n / \sqrt{5}$ (其中 $\varphi \approx 1.618$ 为黄金比例). 到第 100 万项时, 数值将超过 20 万位数字, 这使得 `list` 版本的内存占用远超直觉上的预期. 生成器版本的内存占用始终保持常数级别, 这正是其在大数据处理中的核心价值.*

------

## 附录: `is` 与 `==` 的本质区别

这是 Python 中另一个常见的认知陷阱:

```python
# ============================================================
# is (身份运算符) vs == (相等运算符)
# ============================================================

# is: 比较两个名称是否指向"同一个对象" (比较内存地址, 即 id())
# ==: 比较两个对象的"值是否相等" (调用 __eq__ 方法)

a = [1, 2, 3]
b = [1, 2, 3]  # 创建了一个与 a 内容相同但完全独立的新列表
c = a           # c 是 a 的另一个标签, 指向同一对象

print(a == b)   # True  <- 值相同
print(a is b)   # False <- 不同对象 (不同内存地址)
print(a is c)   # True  <- 同一对象

# Python 的整数缓存机制 (小整数池: -5 ~ 256)
x = 256
y = 256
print(x is y)   # True  <- CPython 缓存了小整数, 同一对象

x = 257
y = 257
print(x is y)   # False (在某些环境) <- 超出缓存范围, 创建了两个不同对象
print(x == y)   # True  <- 值仍然相等

# 最佳实践:
# ✅ 使用 is 比较: None, True, False (它们是单例)
# ✅ 使用 == 比较: 任何其他值的相等性
value = None
if value is None:      # 正确: None 是单例, is 更精确且更快
    print("value is None")

if value == None:      # 可行, 但语义上不如 is 准确
    print("value equals None")
```
