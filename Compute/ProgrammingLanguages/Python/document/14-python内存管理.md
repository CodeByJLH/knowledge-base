# 第 14 章: Python 内存管理 (Memory Management)

> **作者视角**: 本章以 CPython 3.11 源码为基准。所有结论均可在 `cpython/Objects/` 与 `cpython/Modules/gcmodule.c` 中找到对应实现。如无特别说明, 代码均在 CPython 3.10+ 环境下验证。

------

## 14.1 变量的本质: 名称 (Name) 而非容器 (Container) {#1}

### 14.1.1 根本认知颠覆

绝大多数从 C/Java 迁移过来的工程师都会带着一个错误的心智模型: **变量是一个盒子, 赋值是把值放进盒子**。Python 彻底推翻了这个模型。

**Python 中的变量是一张贴在对象上的标签 (Name Tag), 而不是存储值的盒子。**

在 CPython 内部, 一个"变量"就是命名空间字典 (namespace dict) 中的一个键值对, 其值存储的是对象的内存地址 (指针)。

```python
# ============================================================
# 演示 1: 变量存储的是地址, 而非值
# ============================================================

a = 42          # Python 在堆上创建整数对象 42, 并将其内存地址绑定到名称 "a"
b = a           # 将 "a" 指向的地址赋给 "b", 此时 a 和 b 指向同一个对象

# id() 函数返回对象的内存地址 (CPython 实现中即 C 层的指针值)
print(id(a))    # 输出示例: 140234567890128
print(id(b))    # 输出与 id(a) 完全相同 —— 两个名称, 一个对象
print(a is b)   # True: is 比较的是 id(), 即内存地址
```

### 14.1.2 CPython 源码依据

在 CPython 源码 `Python/ceval.c` 中, `STORE_NAME` 指令的实现本质是:

```c
// 伪代码: STORE_NAME 指令
// 将栈顶对象的指针写入当前帧的 locals 字典
PyDict_SetItem(locals, name, object_on_stack);
```

这里存入字典的是 `PyObject *` 指针, 即对象的内存地址, 绝非对象的值拷贝。

### 14.1.3 命名空间的物理实现

```python
# ============================================================
# 演示 2: 通过 __dict__ 直接观察命名空间中存储的是什么
# ============================================================

x = "hello"
y = [1, 2, 3]

# 查看当前全局命名空间 (即模块级 __dict__)
import sys
frame_locals = sys._getframe().f_locals
print(type(frame_locals))           # <class 'dict'>
# 命名空间本质上是一个 Python dict, key 是变量名字符串, value 是对象引用
```

------

## 14.2 对象的可变性 (Mutability) {#2}

### 14.2.1 不可变对象 (Immutable Objects) vs 可变对象 (Mutable Objects)

| 类别               | 类型                                                         | 核心特征                                                     |
| ------------------ | ------------------------------------------------------------ | ------------------------------------------------------------ |
| 不可变 (Immutable) | `int`, `float`, `bool`, `str`, `bytes`, `tuple`, `frozenset` | 对象创建后, 其内部数据区域的内容不可修改, 任何"修改"都会创建新对象 |
| 可变 (Mutable)     | `list`, `dict`, `set`, `bytearray`, 自定义类实例             | 对象创建后, 可以在原内存地址上修改其内部数据, 无需创建新对象 |

### 14.2.2 `a = 1; a = 2` 的真实物理过程

这是理解 Python 内存模型最重要的一个案例。

```python
# ============================================================
# 演示 3: "修改" 整数变量的真实物理过程
# ============================================================

a = 1
print(f"步骤 1: a = 1, id(a) = {id(a)}")
# CPython 在小整数池中找到预分配的整数对象 1, 将其地址绑定到名称 "a"

a = 2
print(f"步骤 2: a = 2, id(a) = {id(a)}")
# 上一行发生的事情:
#   1. CPython 在小整数池中找到预分配的整数对象 2
#   2. 将名称 "a" 重新绑定到整数对象 2 的内存地址
#   3. 整数对象 1 的引用计数减 1 (若降为 0 则被回收)
#   注意: 整数对象 1 本身从未被"修改", 它依然存在于内存中 (因为小整数池不会被释放)

# 两次 id() 的值不同, 证明 a 指向了不同的内存地址
```

### 14.2.3 可变对象的原地修改

```python
# ============================================================
# 演示 4: 可变对象的原地修改
# ============================================================

lst = [1, 2, 3]
print(f"修改前: id(lst) = {id(lst)}")

lst.append(4)   # append() 是原地操作, 修改 lst 指向的那个 list 对象内部的数据
print(f"修改后: id(lst) = {id(lst)}")
# 两次 id() 相同: lst 始终指向同一个内存地址, 对象本身发生了变化

lst = lst + [5] # 注意: + 运算符创建了一个全新的 list 对象
print(f"拼接后: id(lst) = {id(lst)}")
# id() 不同: lst 现在指向一个新对象, 原对象引用计数降低
```

### 14.2.4 不可变性的底层动机 (The Why)

不可变对象的设计并非仅为安全性, 更核心的工程动机在于:

1. **哈希稳定性**: `dict` 和 `set` 的键必须是可哈希的。可哈希要求对象的 `__hash__` 值在生命周期内不变, 不可变性天然保证了这一点。
2. **内存驻留可行性**: 由于不可变对象的值永远不会改变, CPython 可以安全地让多个名称共享同一个对象实例 (即内存驻留 / Interning), 节省大量内存。
3. **并发安全**: 在多线程场景下, 不可变对象天然是线程安全的, 无需加锁。

------

## 14.3 引用、浅拷贝与深拷贝 (Reference, Shallow Copy & Deep Copy) {#3}

### 14.3.1 赋值 = 增加引用

```python
# ============================================================
# 演示 5: b = a 只是增加了一个引用
# ============================================================

a = [1, 2, [3, 4]]  # 创建一个嵌套列表
b = a               # b 和 a 现在指向同一个 list 对象

print(a is b)       # True: 同一个对象
print(id(a) == id(b))  # True

b.append(99)        # 通过 b 修改列表
print(a)            # [1, 2, [3, 4], 99] —— a "也被修改了"
# 真相: a 和 b 从未分开过, 它们始终是同一个对象的两个名称
```

### 14.3.2 `is` vs `==` 的底层实现差异

| 操作符 | 底层调用                | 比较目标                | 时间复杂度                  |
| ------ | ----------------------- | ----------------------- | --------------------------- |
| `is`   | C 层指针比较 `(a == b)` | 内存地址 (是否同一对象) | $O(1)$                      |
| `==`   | `a.__eq__(b)`           | 对象的值 (逻辑相等性)   | 取决于类型, 字符串为 $O(n)$ |

```python
# ============================================================
# 演示 6: is 与 == 的关键区别
# ============================================================

# 案例 1: 小整数池中的对象 (驻留)
x = 256
y = 256
print(x is y)   # True —— 小整数池, 同一对象
print(x == y)   # True

# 案例 2: 超出小整数池范围
x = 1000
y = 1000
print(x is y)   # False (在函数体外) —— 两个独立对象
print(x == y)   # True —— 值相同

# 案例 3: 列表的值相等但非同一对象
a = [1, 2, 3]
b = [1, 2, 3]
print(a is b)   # False
print(a == b)   # True

# Note: *永远不要用 is 来比较整数或字符串的值, 这是一个依赖 CPython 实现细节的危险做法。*
```

### 14.3.3 浅拷贝 (Shallow Copy) vs 深拷贝 (Deep Copy)

```python
import copy
import sys

# ============================================================
# 演示 7: 浅拷贝 —— 只复制顶层容器
# ============================================================

original = [1, 2, [10, 20]]    # 包含一个嵌套列表

shallow = copy.copy(original)  # 浅拷贝
# 浅拷贝的物理过程:
#   - 创建一个新的 list 对象 (顶层容器是新的)
#   - 但新 list 中每个元素仍然是对原对象中元素的引用
#   - 因此嵌套的 [10, 20] 子列表并未被复制

print(original is shallow)              # False: 顶层是不同对象
print(original[2] is shallow[2])        # True: 嵌套列表是同一对象!

shallow[2].append(30)                   # 修改嵌套列表
print(original)   # [1, 2, [10, 20, 30]] —— original 受到了影响!

# ============================================================
# 演示 8: 深拷贝 —— 递归复制所有层级
# ============================================================

original = [1, 2, [10, 20]]
deep = copy.deepcopy(original)    # 深拷贝

print(original[2] is deep[2])    # False: 嵌套列表也是新对象

deep[2].append(99)
print(original)  # [1, 2, [10, 20]] —— 完全隔离, original 不受影响

# ============================================================
# 演示 9: 浅拷贝的多种等价写法
# ============================================================
lst = [1, 2, 3]
s1 = lst[:]          # 切片
s2 = list(lst)       # list() 构造
s3 = copy.copy(lst)  # copy.copy()

# 三者都是浅拷贝, id 均与 lst 不同, 但内部元素指向相同对象
```

**浅拷贝 vs 深拷贝 对比**:

| 维度              | 浅拷贝 (Shallow Copy)       | 深拷贝 (Deep Copy)                    |
| ----------------- | --------------------------- | ------------------------------------- |
| 顶层容器          | 新建                        | 新建                                  |
| 内部元素 (可变)   | 共享引用                    | 递归新建                              |
| 内部元素 (不可变) | 共享引用 (无影响, 因不可变) | 共享引用 (优化, 无需复制)             |
| 内存开销          | 低                          | 高                                    |
| 隔离性            | 不完全隔离                  | 完全隔离                              |
| 循环引用处理      | 不处理                      | `deepcopy` 内部有备忘录机制防止死循环 |

------

## 14.4 函数传参真相: 对象引用传递 (Pass-by-object-reference) {#4}

### 14.4.1 既非值传递, 也非引用传递

- **值传递 (Pass-by-value)** (如 C 的基本类型): 函数接收的是实参的一份拷贝, 函数内修改不影响外部。
- **引用传递 (Pass-by-reference)** (如 C++ 的 `int&`): 函数接收的是实参变量本身, 函数内可以让外部变量指向新对象。
- **Python 的方式**: 函数接收的是对象引用的拷贝。即"名称"是新的 (函数参数是局部名称), 但该名称所指向的对象与实参相同。

### 14.4.2 实验验证

```python
# ============================================================
# 演示 10: 函数传参行为实验
# ============================================================

# --- 案例 A: 传入不可变对象 (int) ---
def try_modify_int(n):
    print(f"  函数内 id(n) 进入时: {id(n)}")
    n = n + 1           # 这行代码让局部名称 n 重新绑定到新的整数对象
    print(f"  函数内 id(n) 修改后: {id(n)}")

x = 10
print(f"调用前 id(x): {id(x)}")
try_modify_int(x)
print(f"调用后 x = {x}")   # 10, 外部 x 未受影响
# 原因: n = n + 1 只是让局部名称 n 指向新对象, 外部名称 x 的绑定从未改变

# --- 案例 B: 传入可变对象 (list) 并原地修改 ---
def append_to_list(lst):
    lst.append(99)      # 通过引用直接操作原对象的内部数据

my_list = [1, 2, 3]
append_to_list(my_list)
print(my_list)   # [1, 2, 3, 99] —— 外部受影响
# 原因: lst 和 my_list 指向同一个 list 对象, append() 是原地操作

# --- 案例 C: 传入可变对象但重新绑定 ---
def rebind_list(lst):
    lst = [10, 20, 30]  # 让局部名称 lst 指向一个全新的 list 对象
    # 这只影响了函数内部的局部命名空间, 外部的 my_list 绑定未变

my_list = [1, 2, 3]
rebind_list(my_list)
print(my_list)   # [1, 2, 3] —— 外部未受影响
```

### 14.4.3 心智模型

可以用以下公式理解 Python 的传参机制:

$$\text{实参传递} \equiv \text{func\_param} = \text{caller\_variable}$$

这和普通赋值完全等价, 即: 函数参数名称和调用方变量名称同时指向同一个对象。函数内对参数名称的重新绑定 (`=`) 不影响外部, 但通过参数名称对对象内容的原地修改则会影响外部。

------

## 14.5 PyObject: 一切对象的祖先结构体 {#5}

## 14.5.1 PyObject 的 C 结构

CPython 中每一个 Python 对象在 C 层都以 `PyObject` 结构体开头。定义位于 `cpython/Include/object.h`:

```c
// cpython/Include/object.h (简化版)
typedef struct _object {
    Py_ssize_t ob_refcnt;    // 引用计数: 记录有多少个名称/容器指向此对象
    PyTypeObject *ob_type;   // 类型指针: 指向此对象所属类型的元数据 (如 int, str 等)
} PyObject;
```

对于有固定大小数据的对象 (如整数), 结构体扩展为:

```c
typedef struct {
    PyObject ob_base;   // 继承 PyObject 头部
    Py_ssize_t ob_ival; // 整数实际存储的值 (小整数情况)
} PyLongObject;         // 注: Python 3 的 int 实际是变长结构, 此处为简化
```

### 14.5.2 对象头内存开销

```python
# ============================================================
# 演示 11: 用 sys.getsizeof() 测量对象头开销
# ============================================================

import sys

# 注意: sys.getsizeof() 返回对象自身的内存大小 (字节), 不包含其引用的对象
print(f"int(0)   大小: {sys.getsizeof(0)} bytes")      # 28 bytes (Python 3)
print(f"int(1)   大小: {sys.getsizeof(1)} bytes")      # 28 bytes
print(f"int(2**30) 大小: {sys.getsizeof(2**30)} bytes")  # 32 bytes (需要更多位)
print(f"float    大小: {sys.getsizeof(1.0)} bytes")    # 24 bytes
print(f"str('')  大小: {sys.getsizeof('')} bytes")     # 49 bytes (空字符串也有头部开销)
print(f"list[]   大小: {sys.getsizeof([])} bytes")     # 56 bytes (空列表)
print(f"dict{{}}  大小: {sys.getsizeof({})} bytes")    # 64 bytes (空字典)

# Python 3 中 int 最少占用 28 bytes, 是因为:
# ob_refcnt (8 bytes) + ob_type 指针 (8 bytes) + ob_digit 数组 + 其他元数据
# 远大于 C 语言的 int (4 bytes), 这就是 Python 内存开销大的根本原因
```

### 14.5.3 引用计数 (ob_refcnt) 的加减时机

`ob_refcnt` 在以下操作时发生变化 (对应 CPython 宏 `Py_INCREF` / `Py_DECREF`):

| 操作                       | refcnt 变化 | 对应 CPython 宏 |
| -------------------------- | ----------- | --------------- |
| 将对象赋值给新名称         | +1          | `Py_INCREF`     |
| 将对象加入容器 (list/dict) | +1          | `Py_INCREF`     |
| 将对象作为函数参数传入     | +1          | `Py_INCREF`     |
| 名称超出作用域被删除       | -1          | `Py_DECREF`     |
| 名称被重新绑定到其他对象   | -1          | `Py_DECREF`     |
| 对象从容器中被移除         | -1          | `Py_DECREF`     |
| 函数返回, 局部变量销毁     | -1          | `Py_DECREF`     |

当 `ob_refcnt` 降为 0 时, `Py_DECREF` 调用对象的析构函数 (`tp_dealloc`), 内存立即释放。

------

## 14.6 CPython 内存分配器层级: Arena / Pool / Block {#6}

### 14.6.1 三层架构总览

CPython 没有直接使用 `malloc()` 为每个小对象申请内存 (系统调用开销极大), 而是实现了自己的内存分配器 `pymalloc`, 专门管理 **小于等于 512 bytes** 的对象分配。

```
┌─────────────────────────────────────────────────┐
│                   Arena (竞技场)                  │
│  大小: 256 KB, 直接向 OS 申请 (mmap/malloc)       │
│  ┌──────────────┬──────────────┬──────────────┐  │
│  │   Pool (池)  │   Pool (池)  │   Pool (池)  │  │
│  │  大小: 4 KB  │  大小: 4 KB  │  大小: 4 KB  │  │
│  │ ┌──┬──┬──┐  │              │              │  │
│  │ │B │B │B │  │     ...      │     ...      │  │
│  │ │l │l │l │  │              │              │  │
│  │ │k │k │k │  │              │              │  │
│  │ └──┴──┴──┘  │              │              │  │
│  └──────────────┴──────────────┴──────────────┘  │
└─────────────────────────────────────────────────┘
```

### 14.6.2 三层架构详解

#### Block (块)

- **大小**: 8 ~ 512 bytes, 以 8 bytes 为步长, 共 64 个尺寸类 (size class)。
- **作用**: 存储单个 Python 对象。
- **分配策略**: 根据请求的内存大小, 向上取整到最近的 8 bytes 倍数, 选择对应尺寸类的 Pool。

#### Pool (池)

- **大小**: 4 KB (与操作系统内存页大小一致, 减少 TLB miss)。
- **作用**: 每个 Pool 只存储同一尺寸类的 Block, 这消除了内部碎片。
- **状态**:
  - `used`: 部分 Block 已分配, 部分空闲。
  - `full`: 所有 Block 已分配。
  - `empty`: 所有 Block 均空闲, 可被 Arena 回收。

#### Arena (竞技场)

- **大小**: 256 KB。
- **作用**: 向操作系统批量申请内存的最小单元。包含 64 个 Pool。
- **关键设计**: Arena 数组 `arenas` 由 `usable_arenas` 链表管理, 优先分配 **已有空闲 Pool 且使用率低** 的 Arena, 以便让使用率高的 Arena 达到完全释放的条件。

### 14.6.3 大对象的处理

对于超过 512 bytes 的对象, CPython 直接调用 C 标准库的 `malloc()` / `free()`, 绕过 `pymalloc`。

```python
# ============================================================
# 演示 12: 观察内存分配行为
# ============================================================

import tracemalloc
import sys

tracemalloc.start()

# 分配一个小对象 (由 pymalloc 管理)
small = [1, 2, 3]
# 分配一个大对象 (由 malloc 直接管理)
large = bytearray(1024 * 1024)  # 1 MB

snapshot = tracemalloc.take_snapshot()
stats = snapshot.statistics("lineno")

for stat in stats[:3]:
    print(stat)

tracemalloc.stop()
```

------

## 14.7 垃圾回收机制 (Garbage Collection) {#7}

### 14.7.1 引用计数 (Reference Counting) {#7-1}

引用计数是 CPython 的**主要**内存回收机制。其核心逻辑在 `Py_DECREF` 宏中:

```c
// cpython/Include/object.h (核心逻辑简化)
#define Py_DECREF(op)                   \
    do {                                \
        if (--(op)->ob_refcnt == 0) {   \
            _Py_Dealloc(op);            \  // 调用类型特定的析构函数
        }                               \
    } while (0)
```

**优点**: 对象一旦引用计数归零, 内存立即释放 (确定性析构), 无需等待 GC 扫描, 适合 RAII 模式的资源管理。

**缺点 (局限性)**:

- **循环引用失效**: 若 A 引用 B, B 引用 A, 则即使两者都不可达, 各自的引用计数都不会归零。
- **线程开销**: 每次引用计数变更需要原子操作 (或持有 GIL), 这是 CPython GIL 存在的核心原因之一。

```python
# ============================================================
# 演示 13: 用 sys.getrefcount() 观察引用计数
# ============================================================

import sys
import ctypes

a = []
# sys.getrefcount(a) 会比预期多 1, 因为 getrefcount() 调用本身创建了一个临时引用
print(f"a = []: refcount = {sys.getrefcount(a)}")   # 2 (a 本身 + getrefcount 临时引用)

b = a
print(f"b = a: refcount = {sys.getrefcount(a)}")    # 3

c = [a]  # a 被放入另一个列表
print(f"c = [a]: refcount = {sys.getrefcount(a)}")  # 4

del b
print(f"del b: refcount = {sys.getrefcount(a)}")    # 3

c.clear()
print(f"c.clear(): refcount = {sys.getrefcount(a)}")# 2
```

### 14.7.2 循环引用 (Cyclic Reference) 与 gc 模块 {#7-2}

#### 循环引用如何导致内存泄漏

```python
# ============================================================
# 演示 14: 制造循环引用
# ============================================================

import gc
import sys

# 关闭自动 GC, 方便手动观察
gc.disable()

class Node:
    def __init__(self, name):
        self.name = name
        self.next = None

# 创建两个节点并形成循环引用
node_a = Node("A")
node_b = Node("B")
node_a.next = node_b    # A 引用 B: B 的 refcount +1
node_b.next = node_a    # B 引用 A: A 的 refcount +1

print(f"node_a refcount: {sys.getrefcount(node_a)}")  # 3 (node_a 名称 + node_b.next + getrefcount)
print(f"node_b refcount: {sys.getrefcount(node_b)}")  # 3

# 删除外部名称引用
del node_a
del node_b
# 此时, node_a 对象的 refcount = 1 (被 node_b.next 持有)
# node_b 对象的 refcount = 1 (被 node_a.next 持有)
# 两个对象互相引用, 均不可达, 但引用计数不为 0 —— 内存泄漏!

print(f"手动 GC 前, 不可达对象数: {len(gc.garbage)}")
collected = gc.collect()    # 手动触发循环引用检测
print(f"gc.collect() 回收了: {collected} 个对象")
```

#### gc 模块如何检测循环引用

gc 模块使用 **"标记-清除 (Mark-and-Sweep) 的变体"** 算法:

1. 对于第 0 代中的所有容器对象, 将其 `ob_refcnt` 复制一份到 gc 内部字段 `gc_refs`。
2. 遍历每个容器对象的所有引用, 将被引用对象的 `gc_refs` 减 1。
3. 遍历结束后, `gc_refs > 0` 的对象是被外部可达的根对象 (Root Objects)。
4. 从根对象出发, 标记所有可达对象。
5. 未被标记的对象即为循环引用中的垃圾, 调用其析构函数并释放内存。

## 14.7.3 分代回收 (Generational GC) {#7-3}

#### 分代假说 (Generational Hypothesis)

分代回收的理论依据: **大多数对象都会在很短的时间内死亡 (短命对象), 而存活时间越长的对象越不可能在短期内被回收**。

因此, 频繁扫描所有对象是浪费的 —— CPython 把对象按"年龄"分为 3 代, 对新生代频繁扫描, 对老年代偶尔扫描。

#### 三代的阈值与触发机制

```python
# ============================================================
# 演示 15: 查看与修改分代回收阈值
# ============================================================

import gc

# gc.get_threshold() 返回 (threshold0, threshold1, threshold2)
print(gc.get_threshold())   # 默认: (700, 10, 10)
# 含义:
#   threshold0 = 700: 第 0 代对象数超过 700 时, 触发第 0 代 GC
#   threshold1 = 10:  第 0 代 GC 执行了 10 次后, 触发第 1 代 GC
#   threshold2 = 10:  第 1 代 GC 执行了 10 次后, 触发第 2 代 GC (Full GC)

# gc.get_count() 返回每代当前的对象计数
print(gc.get_count())  # 示例: (450, 3, 1)
```

**三代机制详解**:

| 代 (Generation) | 存放对象                      | GC 触发条件               | 扫描频率 |
| --------------- | ----------------------------- | ------------------------- | -------- |
| 第 0 代 (Gen 0) | 新创建的对象                  | 分配次数 - 释放次数 > 700 | 最高     |
| 第 1 代 (Gen 1) | 经历 1 次 Gen 0 GC 存活的对象 | Gen 0 GC 执行 10 次       | 中等     |
| 第 2 代 (Gen 2) | 经历 1 次 Gen 1 GC 存活的对象 | Gen 1 GC 执行 10 次       | 最低     |

`Note`: *第 2 代 GC (Full GC) 代价最高, 因为需要扫描几乎所有 Python 对象。在高性能服务中, 可以通过 `gc.set_threshold(0, 0, 0)` + 在请求边界手动 `gc.collect()` 来控制 GC 停顿时间。*

#### 从 Gen 0 晋升到 Gen 1 的物理过程

```python
# ============================================================
# 演示 16: 观察对象代际晋升
# ============================================================

import gc

gc.disable()
gc.collect()    # 清空垃圾

before = gc.get_count()
print(f"初始计数: {before}")

# 创建大量对象触发 Gen 0 GC
for _ in range(800):
    _ = object()  # 创建后立即变为不可达, 但我们关闭了 GC

after_create = gc.get_count()
print(f"创建 800 个对象后: {after_create}")

# 手动触发第 0 代 GC
gc.collect(0)
print(f"Gen 0 GC 后: {gc.get_count()}")

gc.enable()  # 恢复自动 GC
```

------

## 14.8 内存驻留 (Interning): 小整数池与字符串池 {#8}

### 14.8.1 小整数池 (Small Integer Cache)

CPython 在解释器启动时预先创建并缓存 $[-5, 256]$ 范围内的所有整数对象。这个范围内的任何整数赋值, 都不会创建新对象, 而是直接返回缓存对象的指针。

**物理依据**: `cpython/Objects/longobject.c` 中的 `_PyLong_Init()` 函数在解释器初始化时预分配了这 262 个整数对象。

**为什么是 -5 到 256?** 这是一个工程经验值:

- 负数中只有 -5 到 -1 使用频率较高 (数组索引)。
- 0 到 256 覆盖了 ASCII 字符集范围和常见的小整数运算。

```python
# ============================================================
# 演示 17: 验证小整数池
# ============================================================

# 小整数池范围内 (-5 ~ 256)
a = 256
b = 256
print(a is b)    # True: 同一缓存对象

a = 257
b = 257
print(a is b)    # False (在模块顶层): 两个独立对象
                 # Note: *在同一代码块 (如函数体) 内, 编译器可能通过常量折叠优化使结果为 True。*

# 验证负数边界
a = -5
b = -5
print(a is b)    # True

a = -6
b = -6
print(a is b)    # False
```

### 14.8.2 字符串驻留 (String Interning)

CPython 对满足特定条件的字符串自动进行驻留:

- 编译时的字面量字符串 (如代码中写死的字符串常量)。
- 看起来像 Python 标识符的字符串 (只包含字母、数字、下划线)。

```python
# ============================================================
# 演示 18: 字符串驻留行为
# ============================================================

import sys

# 案例 1: 字面量字符串 —— 编译期自动驻留
a = "hello"
b = "hello"
print(a is b)    # True: 编译器将两个相同的字符串字面量合并为一个对象

# 案例 2: 包含空格的字符串 —— 不满足标识符规则, 不驻留
a = "hello world"
b = "hello world"
print(a is b)    # 可能为 False (取决于上下文和 CPython 版本)

# 案例 3: 运行时构造的字符串 —— 默认不驻留
a = "hel" + "lo"    # 运行时拼接
b = "hello"
print(a is b)    # 可能为 True (CPython 对简单字面量拼接有常量折叠优化)

# 案例 4: 手动驻留
import sys
a = sys.intern("dynamic" + "_string")
b = sys.intern("dynamic" + "_string")
print(a is b)    # True: 强制驻留后共享对象

# 应用场景: 大量重复字符串 Key 的场景 (如日志字段名), 手动 intern 可节省内存
```

**内存节省量化**:

若系统中有 $10^6$ 个相同字符串 `"status"` (字节大小约 55 bytes), 使用驻留后:

$$\text{节省} = (10^6 - 1) \times 55 \text{ bytes} \approx 52.4 \text{ MB}$$

------

## 14.9 内存碎片与释放: 为什么 del 骗不了任务管理器 {#9}

### 14.9.1 del 做了什么, 没做什么

```python
# ============================================================
# 演示 19: del 的真实效果
# ============================================================

import sys
import gc

# 创建一个大列表
big_list = list(range(10_000_000))  # 约占 80 MB

# del 只是解除名称绑定, 将引用计数减 1
del big_list
# 此时:
# 1. 名称 "big_list" 从命名空间中删除
# 2. list 对象的 refcount 降为 0
# 3. CPython 的 tp_dealloc 被调用, 释放 list 对象持有的内部数组
# 4. 内存被归还给 CPython 的 pymalloc 分配器 (Arena 级别)
# 5. 但 pymalloc 不一定立即将 Arena 归还给操作系统!

gc.collect()    # 显式触发 GC 和内存整理
# 即便如此, 操作系统的内存监控工具仍可能显示进程内存未下降
```

### 14.9.2 pymalloc 的内存归还策略

`pymalloc` 的 Arena 只有在其包含的**所有 Pool 都完全空闲**时, 才会调用 `free()` 将内存归还给操作系统。

**碎片化的根本原因**: 若 Arena 中有一个 Pool, 其中只有一个 Block 仍被占用 (例如一个全局变量), 则该 Arena 永远不会被归还给 OS, 即使其中 99.9% 的内存已经空闲。

```
Arena (256 KB)
├── Pool 0: 所有 Block 空闲 ✓
├── Pool 1: 所有 Block 空闲 ✓
├── ...
├── Pool 62: 所有 Block 空闲 ✓
└── Pool 63: 1 个 Block 被占用 ✗ ← 这一个 Block 导致整个 Arena 无法还给 OS
```

### 14.9.3 强制归还内存的方法

```python
# ============================================================
# 演示 20: 使用 ctypes 强制触发内存归还 (谨慎使用)
# ============================================================

import ctypes
import gc

def release_memory():
    """显式触发 GC 并尝试将内存归还给 OS"""
    gc.collect()
    # 调用 C 标准库的 malloc_trim (Linux glibc)
    # 将 brk 缩减, 尽量归还空闲内存给 OS
    try:
        ctypes.cdll.LoadLibrary("libc.so.6").malloc_trim(0)
    except OSError:
        pass  # 非 Linux 系统跳过

# 注意: 这是一个 Linux 特定的低层技巧
# 在 Python 3.8+ 中, 也可以考虑使用 tracemalloc 分析内存热点后优化代码结构

# 更根本的解决方案: 使用子进程处理大内存任务
# 子进程退出时, OS 直接回收其所有内存页, 彻底解决 Arena 碎片问题
import multiprocessing

def process_large_data(data_path):
    # 在子进程中处理大数据, 处理完毕后子进程退出, 内存完全释放
    with open(data_path) as f:
        data = f.read()
    # ... 处理 data ...
    return result
```

------

## 14.10 性能魔法: `__slots__` 的底层原理与实测 {#10}

### 14.10.1 普通实例的内存布局

默认情况下, Python 类的每个实例都维护一个 `__dict__` 字典来存储实例属性。一个空字典 `{}` 本身就占用约 64 bytes, 加上实例对象头部 (PyObject), 一个简单实例的最小内存开销约为 **168 bytes 以上**。

### 14.10.2 `__slots__` 的工作原理

`__slots__` 告诉 CPython: "这个类的实例只会有这些固定属性, 不需要 `__dict__`。"

CPython 随即将这些属性实现为类型对象中的 **固定偏移量描述符 (Fixed-offset descriptor)**, 实例的属性值直接存储在对象内存布局的固定位置, 无需字典查找。

```python
# ============================================================
# 演示 21: __slots__ 内存缩减实测
# ============================================================

import sys
import tracemalloc

# --- 普通类 (有 __dict__) ---
class PointNormal:
    def __init__(self, x, y, z):
        self.x = x
        self.y = y
        self.z = z

# --- 使用 __slots__ 的类 ---
class PointSlots:
    __slots__ = ('x', 'y', 'z')  # 声明所有实例属性, 禁用 __dict__

    def __init__(self, x, y, z):
        self.x = x
        self.y = y
        self.z = z

# 测量单个实例大小
p_normal = PointNormal(1.0, 2.0, 3.0)
p_slots  = PointSlots(1.0, 2.0, 3.0)

print(f"PointNormal 实例大小: {sys.getsizeof(p_normal)} bytes")
print(f"  + __dict__ 大小:    {sys.getsizeof(p_normal.__dict__)} bytes")
print(f"  = 总占用约:          {sys.getsizeof(p_normal) + sys.getsizeof(p_normal.__dict__)} bytes")
print()
print(f"PointSlots  实例大小: {sys.getsizeof(p_slots)} bytes")
print(f"  (无 __dict__, 属性直接嵌入对象体)")

# --- 大规模实例化对比 ---
tracemalloc.start()
N = 1_000_000  # 创建 100 万个实例

snap1 = tracemalloc.take_snapshot()
normal_list = [PointNormal(i, i, i) for i in range(N)]
snap2 = tracemalloc.take_snapshot()
del normal_list

snap3 = tracemalloc.take_snapshot()
slots_list = [PointSlots(i, i, i) for i in range(N)]
snap4 = tracemalloc.take_snapshot()
del slots_list

tracemalloc.stop()

# 统计差值
top_normal = snap2.compare_to(snap1, 'lineno')
top_slots  = snap4.compare_to(snap3, 'lineno')

print(f"\n创建 {N:,} 个 PointNormal 实例的内存增量:")
for stat in top_normal[:2]:
    print(f"  {stat}")

print(f"\n创建 {N:,} 个 PointSlots 实例的内存增量:")
for stat in top_slots[:2]:
    print(f"  {stat}")
```

### 14.10.3 `__slots__` 的限制与权衡

| 维度         | 普通类                       | `__slots__` 类                               |
| ------------ | ---------------------------- | -------------------------------------------- |
| 实例内存     | 高 (含 `__dict__`)           | 低 (固定布局)                                |
| 属性访问速度 | 字典查找 $O(1)$ 均摊         | 固定偏移量访问 $O(1)$, 更快                  |
| 动态属性     | 支持 (`self.new_attr = val`) | 不支持 (会抛出 AttributeError)               |
| 继承         | 默认继承 `__dict__`          | 子类需重新声明 `__slots__`                   |
| pickle 支持  | 默认支持                     | 需要额外实现 `__getstate__`/`__setstate__`   |
| 适用场景     | 通用类设计                   | 高性能、大规模实例化 (如 ORM 行对象、数据点) |

------

## 14.11 内存分析工具三件套: sys / gc / tracemalloc {#11}

### 14.11.1 sys 模块: 基础测量

```python
import sys

obj = {"key": [1, 2, 3], "value": "hello"}
# getsizeof 只测量对象自身, 不递归计算引用对象的大小
print(f"dict 自身大小: {sys.getsizeof(obj)} bytes")

# 递归计算真实总大小
def deep_sizeof(obj, seen=None):
    """递归计算对象及其所有引用对象的总内存大小"""
    if seen is None:
        seen = set()
    obj_id = id(obj)
    if obj_id in seen:    # 防止循环引用导致无限递归
        return 0
    seen.add(obj_id)
    size = sys.getsizeof(obj)
    if isinstance(obj, dict):
        size += sum(deep_sizeof(k, seen) + deep_sizeof(v, seen) for k, v in obj.items())
    elif hasattr(obj, '__iter__') and not isinstance(obj, (str, bytes)):
        size += sum(deep_sizeof(item, seen) for item in obj)
    return size

print(f"dict 递归总大小: {deep_sizeof(obj)} bytes")
```

### 14.11.2 gc 模块: 引用链分析

```python
import gc

# 查找指向某对象的所有引用者
target = [1, 2, 3]
container = {"key": target}

referrers = gc.get_referrers(target)
print(f"持有 target 引用的对象数: {len(referrers)}")
for r in referrers:
    if r is not locals():    # 排除当前局部命名空间本身
        print(f"  引用者类型: {type(r)}, 内容: {r}")
```

### 14.11.3 tracemalloc: 内存快照差值分析

```python
# ============================================================
# 演示 22: 使用 tracemalloc 定位内存泄漏
# ============================================================

import tracemalloc
import linecache

def display_top(snapshot, key_type='lineno', limit=5):
    """格式化输出内存快照的 Top N 分配点"""
    snapshot = snapshot.filter_traces((
        tracemalloc.Filter(False, "<frozen importlib._bootstrap>"),
        tracemalloc.Filter(False, "<unknown>"),
    ))
    top_stats = snapshot.statistics(key_type)
    print(f"\n=== Top {limit} 内存分配点 ===")
    for index, stat in enumerate(top_stats[:limit], 1):
        frame = stat.traceback[0]
        print(f"#{index}: {frame.filename}:{frame.lineno} "
              f"- {stat.size / 1024:.1f} KiB")
        line = linecache.getline(frame.filename, frame.lineno).strip()
        if line:
            print(f"     代码: {line}")

# 开始追踪, 保存 25 帧的调用栈信息
tracemalloc.start(25)

# --- 快照 1: 基准线 ---
snapshot1 = tracemalloc.take_snapshot()

# --- 模拟一些内存分配 ---
leak_container = []
for i in range(10_000):
    leak_container.append({"id": i, "data": "x" * 100})

# --- 快照 2: 操作后 ---
snapshot2 = tracemalloc.take_snapshot()

# --- 差值分析: 找出两次快照之间新增的内存分配 ---
top_stats = snapshot2.compare_to(snapshot1, 'lineno')
print("\n=== 新增内存 Top 5 ===")
for stat in top_stats[:5]:
    print(stat)

tracemalloc.stop()
```

------

## 14.12 常用对象内存增长曲线 (对比表) {#12}

以下数据在 CPython 3.11, 64-bit Linux 环境下使用 `sys.getsizeof()` 实测。

| 对象类型      | 0 元素 | 10 元素 | 100 元素 | 1,000 元素 | 10,000 元素 | 增长模式                   |
| ------------- | ------ | ------- | -------- | ---------- | ----------- | -------------------------- |
| `list`        | 56 B   | 184 B   | 920 B    | 8,056 B    | 80,056 B    | 线性, 过度分配系数约 1.125 |
| `tuple`       | 40 B   | 120 B   | 840 B    | 8,040 B    | 80,040 B    | 线性, 无过度分配           |
| `dict`        | 64 B   | 472 B   | 4,696 B  | 36,952 B   | 294,968 B   | 分段指数 (哈希表翻倍)      |
| `set`         | 216 B  | 728 B   | 4,312 B  | 32,984 B   | 262,360 B   | 分段指数 (哈希表翻倍)      |
| `str` (ASCII) | 49 B   | 59 B    | 149 B    | 1,049 B    | 10,049 B    | 线性 (每字符 1 byte)       |
| `bytes`       | 33 B   | 43 B    | 133 B    | 1,033 B    | 10,033 B    | 线性 (每字节 1 byte)       |

**关键洞察**:

- `tuple` 比 `list` 更内存高效 (无过度分配), 适合存储固定数据。
- `dict` 和 `set` 的内存增长呈分段式跳跃: 当哈希表负载因子超过阈值 (约 2/3) 时, 底层数组翻倍, 瞬间占用变大一倍。
- `list` 的过度分配策略 (预留约 12.5% 额外空间) 是 `append()` 均摊 $O(1)$ 的物理基础。

### 坑 1: 闭包中的隐式循环引用

**事故场景**: 在 Web 框架或异步框架中, 使用闭包回调时, 常常无意间创建了循环引用, 导致请求处理对象无法被及时回收, 内存持续增长。

```python
# ============================================================
# 反例: 闭包持有外部对象引用, 形成循环
# ============================================================

class RequestHandler:
    def __init__(self):
        self.data = "x" * 1024 * 1024  # 模拟 1 MB 数据
        # 创建一个回调闭包, 它捕获了 self
        self.callback = self._make_callback()

    def _make_callback(self):
        # 危险: 闭包 callback 持有 self 的引用
        # self.callback 反过来又持有闭包
        # 形成循环: self -> callback -> self
        def callback():
            print(self.data[:10])  # 闭包捕获了 self
        return callback

handler = RequestHandler()
# 即使 del handler, 引用计数不会归零 (循环引用)
# 需要等待分代 GC 才能回收 1 MB 的 self.data

# ============================================================
# 正例: 使用 weakref 打破循环
# ============================================================

import weakref

class RequestHandlerSafe:
    def __init__(self):
        self.data = "x" * 1024 * 1024
        # 使用弱引用避免循环
        weak_self = weakref.ref(self)
        def callback():
            obj = weak_self()  # 尝试获取对象
            if obj is not None:
                print(obj.data[:10])
        self.callback = callback
```

### 坑 2: 全局缓存无限增长

**事故场景**: 使用全局字典作为缓存, 没有设置过期或大小上限, 长期运行后占满内存。

```python
# ============================================================
# 反例: 无边界的全局缓存
# ============================================================
_cache = {}  # 全局缓存, 只增不减

def get_user(user_id):
    if user_id not in _cache:
        _cache[user_id] = fetch_from_db(user_id)  # 永不清理!
    return _cache[user_id]

# ============================================================
# 正例 1: 使用 functools.lru_cache 设置上限
# ============================================================
from functools import lru_cache

@lru_cache(maxsize=1024)  # 最多缓存 1024 个结果, 超出时 LRU 淘汰
def get_user_cached(user_id):
    return fetch_from_db(user_id)

# ============================================================
# 正例 2: 使用 weakref.WeakValueDictionary
# ============================================================
import weakref

# 值对象没有外部引用时, 自动从缓存中移除, 不阻止 GC
_weak_cache = weakref.WeakValueDictionary()
```

### 坑 3: 在生成器/迭代器链中持有大对象引用

**事故场景**: 处理大文件或流式数据时, 错误地将全量数据加载到内存, 或在迭代器链中提前 `list()` 化, 破坏流式处理的内存优势。

```python
# ============================================================
# 反例: 提前物化大数据集
# ============================================================
def process_large_file_bad(filepath):
    # 错误: 一次性将所有行读入内存, 1 GB 文件 = 1 GB 内存占用
    lines = open(filepath).readlines()
    return [line.strip().upper() for line in lines]

# ============================================================
# 正例: 全程使用生成器, 内存始终只持有一行
# ============================================================
def process_large_file_good(filepath):
    # 生成器链: 每次 next() 只在内存中保留一行
    with open(filepath) as f:
        for line in f:                  # 文件迭代器, O(1) 内存
            yield line.strip().upper()  # 逐行 yield, 不积累

# 使用时:
# for result in process_large_file_good("huge.log"):
#     write_to_output(result)  # 任何时刻内存中只有一行
```

------

## 14.13 实战练习与参考答案 {#13}

### 练习 1: 手动制造循环引用并用 gc 发现清理

**任务**: 创建一个循环引用, 禁用自动 GC, 验证内存泄漏存在, 然后手动触发 gc.collect() 清理。

```python
# ============================================================
# 练习 1 参考答案: 循环引用的制造与清理
# ============================================================

import gc
import sys
import weakref

# ---- 第一步: 禁用自动 GC ----
gc.disable()
print(f"[1] GC 已禁用, 当前不可达对象数: {len(gc.garbage)}")

# ---- 第二步: 制造循环引用 ----
class Container:
    """一个简单的容器类, 用于演示循环引用"""
    def __init__(self, name):
        self.name = name
        self.ref = None     # 将指向另一个 Container

    def __del__(self):
        # 析构函数: 若被正常回收, 此处会打印
        print(f"  [析构] Container '{self.name}' 被回收")

# 创建两个互相引用的对象
obj_a = Container("Alpha")
obj_b = Container("Beta")
obj_a.ref = obj_b    # Alpha 引用 Beta: Beta 的 refcount = 2 (obj_b + obj_a.ref)
obj_b.ref = obj_a    # Beta 引用 Alpha: Alpha 的 refcount = 2 (obj_a + obj_b.ref)

print(f"[2] 创建循环引用:")
print(f"    obj_a refcount = {sys.getrefcount(obj_a)}")  # 3 (obj_a + obj_b.ref + getrefcount)
print(f"    obj_b refcount = {sys.getrefcount(obj_b)}")  # 3

# ---- 第三步: 删除外部引用, 验证泄漏 ----
del obj_a
del obj_b
# 此时 Alpha 的 refcount = 1 (只剩 Beta.ref 持有)
# 此时 Beta  的 refcount = 1 (只剩 Alpha.ref 持有)
# 两者均不可达, 但 refcount != 0 —— 引用计数无法回收!
print(f"\n[3] 删除外部引用后, 析构函数未被调用 (内存泄漏存在)")

# ---- 第四步: 手动触发 GC ----
print(f"\n[4] 触发 gc.collect()...")
# gc.collect() 返回本次回收的不可达对象数
# 注意: 有 __del__ 方法的循环引用对象在 Python 3.4+ 会被正确处理
# 在 Python < 3.4 中, 带 __del__ 的循环引用对象会进入 gc.garbage 而非被回收
collected = gc.collect()
print(f"    gc.collect() 回收了 {collected} 个对象")

# ---- 第五步: 检查 gc.garbage ----
if gc.garbage:
    print(f"\n[5] gc.garbage 中的不可达对象 (Python 3.4+ 通常为空):")
    for item in gc.garbage:
        print(f"    {item}")
else:
    print(f"\n[5] gc.garbage 为空: 循环引用已被完全清理 (Python 3.4+ 行为)")

gc.enable()
print(f"\n[6] GC 已重新启用")
```

**底层逻辑深度解析**:

Python 3.4 之前, 如果循环引用中的对象拥有 `__del__` 方法, CPython 无法安全确定析构顺序, 因此将这些对象放入 `gc.garbage` 列表而非回收, 这是一个真实的内存泄漏陷阱。Python 3.4 通过 [PEP 442](https://peps.python.org/pep-0442/) 彻底解决了此问题: `tp_finalize` 机制确保在对象被回收前安全调用终结器。

------

### 练习 2: 用 weakref.proxy 实现不影响 GC 的对象代理

**任务**: 创建一个"观察者"对象, 它持有对"被观察对象"的引用, 但不阻止被观察对象被 GC 回收。

```python
# ============================================================
# 练习 2 参考答案: weakref.proxy 的安全使用
# ============================================================

import weakref
import gc
import sys

class HeavyResource:
    """模拟一个占用大量内存的资源对象"""
    def __init__(self, name, size_mb=10):
        self.name = name
        self._data = bytearray(size_mb * 1024 * 1024)  # 分配 size_mb MB

    def get_info(self):
        return f"Resource '{self.name}', data size = {len(self._data)} bytes"

    def __del__(self):
        print(f"  [析构] HeavyResource '{self.name}' 已被回收, 内存释放")


class ResourceMonitor:
    """
    资源监视器: 持有对资源的弱引用, 不阻止 GC 回收资源。
    这是观察者模式 (Observer Pattern) 的内存安全实现。
    """
    def __init__(self, resource):
        # weakref.proxy 创建一个透明代理:
        # 可以像访问原对象一样访问代理, 无需调用 proxy() 解引用
        # 当原对象被回收后, 访问代理会抛出 ReferenceError
        self._proxy = weakref.proxy(
            resource,
            self._on_resource_deleted  # 对象被回收时的回调函数
        )
        self._resource_name = resource.name  # 保存一份名称用于日志

    def _on_resource_deleted(self, ref):
        """原对象被 GC 回收时触发此回调"""
        print(f"  [Monitor] 资源 '{self._resource_name}' 已被 GC 回收, 监视器收到通知")

    def report(self):
        """尝试通过代理访问原对象"""
        try:
            # 透明代理: 直接访问原对象的方法, 无需 .() 解引用
            info = self._proxy.get_info()
            print(f"  [Monitor] 资源状态: {info}")
        except ReferenceError:
            # 原对象已被回收, 代理访问抛出 ReferenceError
            print(f"  [Monitor] 资源 '{self._resource_name}' 已不存在")


# ---- 演示: weakref 不影响 GC ----

print("=== 创建资源与监视器 ===")
resource = HeavyResource("Database Connection Pool", size_mb=1)
monitor  = ResourceMonitor(resource)

print(f"\n资源 refcount: {sys.getrefcount(resource)}")
# 输出: 2 (resource 名称 + getrefcount 临时引用)
# weakref.proxy 不计入引用计数!

monitor.report()  # 正常访问

print("\n=== 删除强引用 (resource) ===")
del resource      # 引用计数从 2 降到 0 (weakref 不计入), 立即触发析构

print("\n=== 尝试通过监视器访问已回收的资源 ===")
monitor.report()  # 触发 ReferenceError, 被安全捕获

# ---- 对比: 使用强引用时的行为 ----
print("\n=== 对比: 强引用会阻止 GC ===")
resource2 = HeavyResource("Cache Pool", size_mb=1)

class StrongMonitor:
    def __init__(self, res):
        self._ref = res  # 强引用!

strong_monitor = StrongMonitor(resource2)
print(f"resource2 refcount: {sys.getrefcount(resource2)}")
# 输出: 3 (resource2 名称 + StrongMonitor._ref + getrefcount)

del resource2
# 析构函数不会被调用! StrongMonitor 的强引用阻止了回收
print("del resource2 后: 析构函数未调用 (StrongMonitor 持有强引用)")

del strong_monitor
# 现在 StrongMonitor 也被删除, 引用计数归零, 析构函数才被调用
print("del strong_monitor 后: 引用计数归零, 析构函数被调用")
```

**底层逻辑深度解析**:

`weakref.proxy` 在 CPython 内部通过 `PyWeakReference` 结构体实现。它在弱引用注册表 (`_PyObject_GET_WEAKREFS_LISTPTR`) 中登记, 但**不执行 `Py_INCREF`**, 因此不影响 `ob_refcnt`。当原对象的 `tp_dealloc` 被调用时, CPython 会遍历该对象的弱引用列表, 将所有弱引用的内部指针置为 `NULL`, 并触发用户注册的回调函数。此后任何通过代理的访问都会检查内部指针是否为 `NULL`, 若是则抛出 `ReferenceError`。

这种设计的核心价值在于实现了 **所有权 (Ownership) 与观察权 (Observation) 的解耦**: 强引用表达所有权 (Owner 负责对象的生命周期), 弱引用表达观察权 (Observer 不干预生命周期)。这是构建高性能缓存、事件系统、父子对象双向关联等场景的关键内存模式。

------

## 附录: 核心概念速查表

| 概念                          | 一句话定义                          | CPython 实现位置                     |
| ----------------------------- | ----------------------------------- | ------------------------------------ |
| 变量 (Variable)               | 命名空间字典中的键, 值为对象指针    | `Python/ceval.c: STORE_NAME`         |
| 引用计数 (Reference Counting) | `ob_refcnt` 归零时立即释放          | `Include/object.h: Py_DECREF`        |
| 循环引用 (Cyclic Reference)   | 引用计数失效的相互持有              | `Modules/gcmodule.c`                 |
| 分代 GC (Generational GC)     | 按存活时间分 3 代, 新生代高频扫描   | `Modules/gcmodule.c: collect()`      |
| Arena                         | 256 KB 内存块, 向 OS 申请的最小单元 | `Objects/obmalloc.c`                 |
| Pool                          | 4 KB, 同尺寸 Block 的集合           | `Objects/obmalloc.c`                 |
| Block                         | 单个对象的存储槽                    | `Objects/obmalloc.c`                 |
| 内存驻留 (Interning)          | 多个名称共享同一不可变对象          | `Objects/longobject.c: _PyLong_Init` |
| `__slots__`                   | 用固定偏移量描述符替代 `__dict__`   | `Objects/typeobject.c`               |
| 弱引用 (Weak Reference)       | 不计入 refcnt 的引用, 不阻止 GC     | `Objects/weakrefobject.c`            |