# 第五章: 数据结构 (Data Structures)

> **本章导读**: 数据结构是程序的骨架。掌握 Python 内置的四大容器——列表、元组、字典、集合——不仅意味着学会调用 API, 更意味着理解它们背后的内存模型与时间复杂度。在大脑中构建一张清晰的物理图像: **列表是一段连续的内存格子**, **字典和集合是一张哈希表**。这两种截然不同的底层结构, 决定了它们在不同场景下天差地别的性能表现。

---

## 5.1 列表 (List) 与线性结构应用

列表是 Python 中最常用的容器。它本质上是一个**动态数组 (Dynamic Array)**: 在内存中维护一段连续的空间, 存储指向各元素对象的指针。随机访问 `list[i]` 的时间复杂度为 $O(1)$, 而在中间插入或删除则需要移动后续所有指针, 时间复杂度为 $O(n)$。

### 5.1.1 常用方法详解

```python
fruits = ["apple", "banana", "cherry"]

# append(x): 在末尾追加单个元素, O(1) 均摊复杂度
fruits.append("date")
print(fruits)  # ['apple', 'banana', 'cherry', 'date']

# extend(iterable): 将另一个可迭代对象的所有元素追加到末尾
fruits.extend(["elderberry", "fig"])
print(fruits)  # ['apple', 'banana', 'cherry', 'date', 'elderberry', 'fig']

# insert(i, x): 在索引 i 处插入元素 x
# 注意: 这是 O(n) 操作, 因为需要移动 i 之后的所有元素
fruits.insert(1, "avocado")
print(fruits)  # ['apple', 'avocado', 'banana', ...]

# remove(x): 删除列表中第一个值为 x 的元素
# 若 x 不存在则抛出 ValueError
fruits.remove("avocado")
print(fruits)  # ['apple', 'banana', 'cherry', 'date', 'elderberry', 'fig']

# pop(i=-1): 删除并返回索引 i 处的元素, 默认弹出末尾元素
last = fruits.pop()       # 弹出末尾: O(1)
second = fruits.pop(1)    # 弹出索引 1: O(n), 需要移动后续元素
print(last, second)       # fig banana

# clear(): 清空列表中的所有元素, 列表对象本身仍然存在
fruits.clear()
print(fruits)  # []

# 重新初始化用于演示后续方法
scores = [3, 1, 4, 1, 5, 9, 2, 6, 5, 3]

# index(x, start, end): 返回第一个值为 x 的元素的索引
# 可指定搜索范围 [start, end)
idx = scores.index(5)          # 返回 4 (第一次出现的位置)
idx_range = scores.index(5, 5) # 从索引 5 开始搜索, 返回 8
print(idx, idx_range)          # 4 8

# count(x): 统计 x 在列表中出现的次数
print(scores.count(1))  # 2
print(scores.count(5))  # 2

# sort(key=None, reverse=False): 原地排序 (in-place), 返回 None
# 使用 Timsort 算法, 时间复杂度 O(n log n)
scores.sort()
print(scores)  # [1, 1, 2, 3, 3, 4, 5, 5, 6, 9]

scores.sort(reverse=True)
print(scores)  # [9, 6, 5, 5, 4, 3, 3, 2, 1, 1]

# reverse(): 原地反转列表顺序, O(n)
scores.reverse()
print(scores)  # [1, 1, 2, 3, 3, 4, 5, 5, 6, 9]
```

### 5.1.2 工程应用: 用列表实现堆栈 (Stack)

堆栈遵循**后进先出 (LIFO, Last-In-First-Out)** 原则。由于 `append()` 和 `pop()` 均在末尾操作, 时间复杂度皆为 $O(1)$, 列表天然适合实现堆栈。

```python
# 用列表模拟函数调用栈 (Call Stack)
call_stack = []

# 入栈 (push): 使用 append()
call_stack.append("main()")
call_stack.append("read_file()")
call_stack.append("parse_line()")
print(f"当前调用栈: {call_stack}")
# 当前调用栈: ['main()', 'read_file()', 'parse_line()']

# 出栈 (pop): 使用 pop(), 弹出栈顶元素
returned = call_stack.pop()
print(f"函数 {returned} 执行完毕, 返回上层")
print(f"当前调用栈: {call_stack}")
# 函数 parse_line() 执行完毕, 返回上层
# 当前调用栈: ['main()', 'read_file()']

# 查看栈顶 (peek): 访问最后一个元素而不弹出
top = call_stack[-1]
print(f"栈顶 (当前执行帧): {top}")  # 栈顶 (当前执行帧): read_file()
```

### 5.1.3 技术点拨: `pop(0)` 的性能陷阱与 `deque`

> **⚠️ 避坑警告**: 在列表的**队首**执行 `pop(0)` 是一个 $O(n)$ 操作！因为删除第一个元素后, Python 需要将剩余的 $n-1$ 个指针全部向前移动一位。在需要频繁从两端增删元素的场景下（如队列、广度优先搜索）, 应改用 `collections.deque`。

```python
from collections import deque
import time

# --- 性能对比演示 ---
n = 100_000

# 方案一: 用列表模拟队列 (低效)
lst = list(range(n))
start = time.perf_counter()
while lst:
    lst.pop(0)  # O(n) 每次操作! 总复杂度 O(n^2)
list_time = time.perf_counter() - start

# 方案二: 使用 deque (高效)
dq = deque(range(n))
start = time.perf_counter()
while dq:
    dq.popleft()  # O(1) 每次操作! 总复杂度 O(n)
deque_time = time.perf_counter() - start

print(f"列表 pop(0) 耗时: {list_time:.4f}s")
print(f"deque popleft() 耗时: {deque_time:.4f}s")
# 典型输出: 列表耗时约 1.5s, deque 耗时约 0.01s, 相差百倍以上

# deque 的典型用法: 双端队列 (BFS 场景)
bfs_queue = deque(["root"])
bfs_queue.append("right_child")    # 从右端入队
bfs_queue.appendleft("left_child") # 从左端入队
node = bfs_queue.popleft()         # 从左端出队: O(1)
print(f"处理节点: {node}")  # 处理节点: left_child
```

### 5.1.4 语法糖: 列表推导式 (List Comprehensions)

推导式将"循环 + 条件过滤"压缩为一行富有表现力的代码。

```python
# 传统写法
even_squares_traditional = []
for x in range(10):
    if x % 2 == 0:
        even_squares_traditional.append(x ** 2)

# 推导式写法: [表达式 for 变量 in 可迭代对象 if 条件]
even_squares = [x ** 2 for x in range(10) if x % 2 == 0]
print(even_squares)  # [0, 4, 16, 36, 64]

# 字符串处理: 提取并大写所有以 'a' 开头的单词
words = ["apple", "banana", "avocado", "cherry", "apricot"]
a_words = [w.upper() for w in words if w.startswith("a")]
print(a_words)  # ['APPLE', 'AVOCADO', 'APRICOT']

# --- 嵌套推导式: 矩阵扁平化 ---
matrix = [
    [1, 2, 3],
    [4, 5, 6],
    [7, 8, 9],
]

# 将二维矩阵展开为一维列表
# 等价于: for row in matrix: for val in row: flat.append(val)
flat = [val for row in matrix for val in row]
print(flat)  # [1, 2, 3, 4, 5, 6, 7, 8, 9]

# 矩阵转置: 行列互换
transposed = [[row[i] for row in matrix] for i in range(3)]
print(transposed)  # [[1, 4, 7], [2, 5, 8], [3, 6, 9]]
```

> **💡 可读性准则**: 当推导式嵌套**超过两层**时, 可读性会急剧下降。此时应果断回归传统的 `for` 循环, 用清晰的代码替代"炫技式"的单行代码。可读性是专业代码最重要的品质之一。

---

## 5.2 序列的基石: 元组 (Tuple) 与解包语法糖

列表、元组、字符串都属于**序列 (Sequence)** 类型, 支持索引、切片和迭代。元组与列表最核心的区别在于**不可变性 (Immutability)**。

### 5.2.1 不可变性与 Hash 存储

元组一旦创建, 其内容便无法修改。这一特性使其成为**可哈希的 (Hashable)** 对象, 可以作为字典的键或集合的元素——而列表则不行。

```python
# 元组可以作为字典的键 (因为它是可哈希的)
coordinates = {}
coordinates[(39.9, 116.4)] = "北京"
coordinates[(31.2, 121.5)] = "上海"
print(coordinates[(39.9, 116.4)])  # 北京

# 元组可以放入集合中
visited_points = {(0, 0), (1, 0), (0, 1)}
print((1, 0) in visited_points)  # True

# 列表是不可哈希的, 以下代码会抛出 TypeError
try:
    d = {[1, 2]: "value"}
except TypeError as e:
    print(f"错误: {e}")
    # 错误: unhashable type: 'list'
```

### 5.2.2 序列通用函数

以下函数适用于所有序列类型 (列表、元组、字符串)。

```python
nums = [3, 1, 4, 1, 5, 9, 2, 6]
tup = (10, 20, 30, 40, 50)
text = "hello"

# len(s): 返回序列长度
print(len(nums), len(tup), len(text))  # 8 5 5

# max(s) / min(s): 返回最大/最小值
print(max(nums), min(nums))  # 9 1
print(max(text))              # 'o' (按字典序比较字符)

# sum(s): 对数值序列求和 (字符串不适用)
print(sum(nums))  # 31
print(sum(tup))   # 150

# any(s): 若序列中至少有一个元素为真值, 则返回 True
# all(s): 若序列中所有元素均为真值, 则返回 True
flags = [True, False, True]
print(any(flags))  # True
print(all(flags))  # False

# 实用技巧: 检查列表中是否存在满足条件的元素
scores = [55, 72, 88, 49, 91]
print(any(s >= 90 for s in scores))   # True  (至少一人优秀)
print(all(s >= 60 for s in scores))   # False (并非所有人及格)

# sorted(s): 返回一个新的已排序列表, 原序列不变
# 注意与 list.sort() 的区别: sorted() 适用于任意可迭代对象
original_tuple = (3, 1, 4, 1, 5)
sorted_list = sorted(original_tuple)           # 升序
sorted_desc = sorted(original_tuple, reverse=True)  # 降序
print(sorted_list)   # [1, 1, 3, 4, 5]
print(sorted_desc)   # [5, 4, 3, 1, 1]
print(original_tuple)  # (3, 1, 4, 1, 5) — 原元组未被修改!

# reversed(s): 返回一个反向迭代器 (iterator), 而非列表
# 需要用 list() 或 tuple() 将其物化
rev_iter = reversed([1, 2, 3, 4])
print(list(rev_iter))   # [4, 3, 2, 1]
print(type(reversed([1, 2, 3])))  # <class 'list_reverseiterator'>
```

> **📌 Note**: `sorted()` 总是返回**列表**, 而 `reversed()` 返回的是一个**惰性迭代器**。后者更节省内存, 因为它不会立即创建一个新的反转序列, 而是在遍历时按需生成元素。

### 5.2.3 解包魔法 (Unpacking)

Python 的解包语法是最优雅的特性之一, 它让赋值语句变得极具表现力。

```python
# 基础解包: 将序列的元素一一赋给变量
point = (10, 20, 30)
x, y, z = point
print(x, y, z)  # 10 20 30

# 经典技巧: 不使用临时变量交换两个变量的值
# Python 先计算右侧的元组 (b, a), 再将其解包赋给左侧
a, b = 5, 10
a, b = b, a
print(a, b)  # 10 5

# 星号解包 (*): 将剩余元素收集为列表
first, *rest = [1, 2, 3, 4, 5]
print(first)  # 1
print(rest)   # [2, 3, 4, 5]

*head, last = [1, 2, 3, 4, 5]
print(head)   # [1, 2, 3, 4]
print(last)   # 5

first, *middle, last = [1, 2, 3, 4, 5]
print(first, middle, last)  # 1 [2, 3, 4] 5

# 函数返回多个值时, 本质上是返回一个元组
def get_min_max(lst):
    return min(lst), max(lst)  # 返回元组 (min, max)

lo, hi = get_min_max([3, 1, 4, 1, 5, 9])
print(f"最小值: {lo}, 最大值: {hi}")  # 最小值: 1, 最大值: 9

# 在 for 循环中解包: 遍历坐标点列表
points = [(1, 2), (3, 4), (5, 6)]
for x, y in points:
    print(f"点 ({x}, {y}) 到原点的距离: {(x**2 + y**2)**0.5:.2f}")
```

---

## 5.3 字典 (Dictionary) 深度详解

字典是 Python 中最强大的数据结构之一。在大脑中建立它的物理模型: **字典是一张哈希表**。当你执行 `d["key"]` 时, Python 并不是从头到尾扫描, 而是对 `"key"` 计算哈希值, 直接定位到对应的内存槽 (bucket)。这就是为什么字典的键查找复杂度是 $O(1)$, 而不是列表的 $O(n)$。

### 5.3.1 核心逻辑与键的约束

```python
# 键必须是不可变 (Hashable) 类型: str, int, float, tuple 等
# 值可以是任意类型

# 合法的字典
person = {
    "name": "Alice",          # 字符串键
    "age": 30,                # 整数值
    "scores": [95, 87, 92],   # 列表值 (值可以是可变类型)
    (0, 0): "origin",         # 元组键
}

# 非法示例: 使用列表作为键会抛出 TypeError
try:
    bad_dict = {[1, 2]: "value"}
except TypeError as e:
    print(f"错误: {e}")  # 错误: unhashable type: 'list'
```

> **📌 Note**: Python 3.7+ 的字典已保证**有序性**, 即遍历字典时元素的顺序与**插入顺序**一致。这一行为在 CPython 3.6 中作为实现细节出现, 并在 Python 3.7 中成为正式语言规范。在更早的版本中, 字典的遍历顺序是不确定的。

### 5.3.2 常用方法详解

```python
inventory = {"apple": 5, "banana": 3, "cherry": 8}

# get(key, default=None): 安全取值, 键不存在时返回默认值而非抛出 KeyError
# 这是生产代码中访问字典的首选方式
count = inventory.get("apple")        # 5
missing = inventory.get("mango")      # None (键不存在)
missing_with_default = inventory.get("mango", 0)  # 0 (指定默认值)
print(count, missing, missing_with_default)  # 5 None 0

# setdefault(key, default=None): 若键不存在则插入并返回默认值; 若已存在则直接返回其值
# 常用于初始化嵌套结构 (如分组统计)
inventory.setdefault("mango", 0)     # "mango" 不存在, 插入 "mango": 0
inventory.setdefault("apple", 100)   # "apple" 已存在, 不修改, 返回 5
print(inventory)
# {'apple': 5, 'banana': 3, 'cherry': 8, 'mango': 0}

# update(other): 用另一个字典或键值对序列更新当前字典
# 若键已存在则覆盖, 若不存在则新增
new_stock = {"banana": 10, "elderberry": 4}
inventory.update(new_stock)
print(inventory)
# {'apple': 5, 'banana': 10, 'cherry': 8, 'mango': 0, 'elderberry': 4}

# pop(key, default): 删除指定键并返回其值
# 若键不存在且未提供 default, 则抛出 KeyError
removed_val = inventory.pop("mango")
print(f"移除了 mango, 数量为: {removed_val}")  # 移除了 mango, 数量为: 0

safe_remove = inventory.pop("durian", None)  # 键不存在, 安全返回 None
print(safe_remove)  # None

# popitem(): 删除并返回最后插入的键值对 (Python 3.7+ 遵循 LIFO 顺序)
# 可用于逐项处理字典
last_item = inventory.popitem()
print(f"最后插入的项: {last_item}")  # 最后插入的项: ('elderberry', 4)

# items() / keys() / values(): 返回字典视图对象 (View Object)
# 视图是动态的——字典变化时, 视图也随之更新
print(list(inventory.keys()))    # ['apple', 'banana', 'cherry']
print(list(inventory.values()))  # [5, 10, 8]
print(list(inventory.items()))   # [('apple', 5), ('banana', 10), ('cherry', 8)]

# 遍历字典是最常见的操作
for fruit, qty in inventory.items():
    print(f"  {fruit}: {qty} 个")
```

### 5.3.3 语法糖: 字典推导式

```python
# 基础字典推导式: {key表达式: value表达式 for 变量 in 可迭代对象}
words = ["hello", "world", "python"]

# 构建 单词 -> 长度 的映射
word_lengths = {w: len(w) for w in words}
print(word_lengths)  # {'hello': 5, 'world': 5, 'python': 6}

# 带条件过滤: 只保留长度大于 5 的单词
long_words = {w: len(w) for w in words if len(w) > 5}
print(long_words)  # {'python': 6}

# 实用技巧: 反转字典 (交换键和值)
# 前提: 原字典的值必须是唯一的且可哈希的
original = {"a": 1, "b": 2, "c": 3}
inverted = {v: k for k, v in original.items()}
print(inverted)  # {1: 'a', 2: 'b', 3: 'c'}

# 高级应用: 从两个列表构建字典 (配合 zip)
keys = ["name", "age", "city"]
values = ["Bob", 25, "Shanghai"]
profile = {k: v for k, v in zip(keys, values)}
print(profile)  # {'name': 'Bob', 'age': 25, 'city': 'Shanghai'}

# 使用 setdefault 的分组统计 (字典推导式的经典应用场景)
fruits_list = ["apple", "banana", "avocado", "blueberry", "cherry", "apricot"]
grouped = {}
for fruit in fruits_list:
    grouped.setdefault(fruit[0], []).append(fruit)  # 按首字母分组
print(grouped)
# {'a': ['apple', 'avocado', 'apricot'], 'b': ['banana', 'blueberry'], 'c': ['cherry']}
```

---

## 5.4 集合 (Set) 的哈希艺术

集合是一个**无序、不重复**的元素容器。与字典一样, 它的底层也是哈希表——但集合只存储键, 不存储值。在大脑中构建它的物理图像: **集合是一张只有槽位、没有对应值的哈希表**。

### 5.4.1 常用方法详解

```python
# 创建集合: 用 {} 或 set() 函数
# 注意: {} 创建的是空字典, 空集合必须用 set()
colors = {"red", "green", "blue"}
empty_set = set()  # 正确的空集合创建方式

# add(elem): 添加单个元素, 若已存在则无效果
colors.add("yellow")
colors.add("red")   # "red" 已存在, 集合不变
print(colors)  # {'red', 'green', 'blue', 'yellow'} (顺序不固定)

# update(iterable): 批量添加多个元素 (类似列表的 extend)
colors.update(["purple", "orange", "red"])  # "red" 已存在, 被忽略
print(colors)

# remove(elem): 删除指定元素, 若不存在则抛出 KeyError
colors.remove("orange")

# discard(elem): 删除指定元素, 若不存在则静默忽略 (不抛出异常)
# 生产代码中更安全的删除方式
colors.discard("nonexistent_color")  # 不会报错
colors.discard("purple")

# pop(): 随机删除并返回一个元素 (因为集合无序, 无法预测弹出哪个)
removed = colors.pop()
print(f"随机移除了: {removed}")

# clear(): 清空集合
backup = colors.copy()  # 先备份
colors.clear()
print(colors)  # set()
colors = backup  # 恢复
```

### 5.4.2 集合的数学运算

集合运算是其最强大的特性, Python 提供了既可读又高效的运算符语法。

```python
python_devs = {"Alice", "Bob", "Charlie", "Diana"}
java_devs   = {"Bob", "Eve", "Frank", "Charlie"}

# 并集 (|) / union(): 所有出现过的成员
all_devs = python_devs | java_devs
# 等价于: python_devs.union(java_devs)
print(f"并集: {all_devs}")
# 并集: {'Alice', 'Bob', 'Charlie', 'Diana', 'Eve', 'Frank'}

# 交集 (&) / intersection(): 同时掌握两种语言的成员
bilingual = python_devs & java_devs
# 等价于: python_devs.intersection(java_devs)
print(f"交集 (双语开发者): {bilingual}")
# 交集 (双语开发者): {'Bob', 'Charlie'}

# 差集 (-) / difference(): 只掌握 Python 的成员
python_only = python_devs - java_devs
# 等价于: python_devs.difference(java_devs)
print(f"差集 (纯 Python 开发者): {python_only}")
# 差集 (纯 Python 开发者): {'Alice', 'Diana'}

# 对称差集 (^) / symmetric_difference(): 只属于其中一个集合的成员
exclusive = python_devs ^ java_devs
# 等价于: python_devs.symmetric_difference(java_devs)
print(f"对称差集 (单语言开发者): {exclusive}")
# 对称差集 (单语言开发者): {'Alice', 'Diana', 'Eve', 'Frank'}
```

### 5.4.3 效率说明: $O(1)$ 的成员检查

集合最大的价值在于其**极快的成员检查**。当你需要反复检查某个元素是否存在时, 集合比列表快几个数量级。

```python
import time

large_data = list(range(1_000_000))
large_set = set(large_data)

target = 999_999

# 列表的 in 操作: O(n) — 需要从头到尾扫描每个元素
start = time.perf_counter()
_ = target in large_data
list_time = time.perf_counter() - start

# 集合的 in 操作: O(1) — 直接哈希定位
start = time.perf_counter()
_ = target in large_set
set_time = time.perf_counter() - start

print(f"列表 in 耗时: {list_time:.6f}s")
print(f"集合 in 耗时: {set_time:.6f}s")
# 典型输出: 列表约 0.01s, 集合约 0.00001s, 差距约 1000 倍

# 实用技巧: 列表去重 (利用集合的唯一性)
duplicated = [1, 2, 2, 3, 3, 3, 4, 5, 5]
unique = list(set(duplicated))
print(unique)  # [1, 2, 3, 4, 5] (顺序可能改变)

# 若要保留原始顺序, 使用 dict.fromkeys() (Python 3.7+)
unique_ordered = list(dict.fromkeys(duplicated))
print(unique_ordered)  # [1, 2, 3, 4, 5]
```

### 5.4.4 语法糖: 集合推导式

```python
# 集合推导式: {表达式 for 变量 in 可迭代对象 if 条件}
# 与列表推导式几乎相同, 区别是外层使用 {} 且结果自动去重

sentences = ["the cat sat", "the dog ran", "a cat ran"]

# 提取所有唯一单词
unique_words = {word for sentence in sentences for word in sentence.split()}
print(unique_words)
# {'the', 'cat', 'sat', 'dog', 'ran', 'a'} (无重复, 无序)

# 生成所有偶数的平方 (自动去重演示)
data = [1, 2, 2, 3, 4, 4, 5, 6]
even_squares = {x**2 for x in data if x % 2 == 0}
print(even_squares)  # {4, 16, 36} (2 和 4 的平方虽然出现两次, 但集合去重)
```

---

## 5.5 数据删除与序列比较

### 5.5.1 `del` 语句的底层逻辑

`del` 语句的作用是**删除对象的引用 (Reference)**, 而非直接销毁内存中的对象本身。Python 的内存管理依赖**引用计数 (Reference Counting)**: 只有当一个对象的引用计数降为 0 时, 垃圾回收器才会真正释放其内存。

```python
# 删除变量 (解除名称到对象的绑定)
x = [1, 2, 3]
y = x       # y 和 x 指向同一个列表对象, 引用计数为 2
del x       # 删除 x 的引用, 引用计数降为 1
print(y)    # [1, 2, 3] — 列表对象仍然存在, 因为 y 还持有引用

# del 之后, x 不再存在于当前命名空间
try:
    print(x)
except NameError as e:
    print(f"错误: {e}")  # 错误: name 'x' is not defined

# 删除列表的某个元素 (通过索引)
lst = [10, 20, 30, 40, 50]
del lst[2]      # 删除索引 2 的元素 (30)
print(lst)      # [10, 20, 40, 50]

# 删除列表的切片
del lst[1:3]    # 删除索引 1 和 2 的元素 (20, 40)
print(lst)      # [10, 50]

# 删除字典中的某个键值对
config = {"host": "localhost", "port": 8080, "debug": True}
del config["debug"]
print(config)  # {'host': 'localhost', 'port': 8080}
```

### 5.5.2 序列比较与短路逻辑

序列之间的比较遵循**字典序 (Lexicographic Order)**: 逐个比较对应位置的元素, 遇到**第一个不相等的元素**即停止并返回结果。

```python
# 列表的字典序比较
print([1, 2, 3] < [1, 2, 4])   # True  — 比较到第三位: 3 < 4
print([1, 2] < [1, 2, 3])      # True  — 前两位相等, 但 [1, 2] 更短
print([1, 3] > [1, 2, 9, 9])   # True  — 比较到第二位: 3 > 2, 后面不再看

# 字符串也是序列, 按字符的 Unicode 码点比较
print("abc" < "abd")    # True  — 比较到第三位: 'c' < 'd'
print("apple" < "app")  # False — 前三位相等, 但 "apple" 更长

# 元组比较同理
print((1, 2) < (1, 3))  # True
print((2,) > (1, 9, 9)) # True  — 第一位 2 > 1, 立即返回

# 短路逻辑的实际意义: 比较长字符串或列表时, 不必担心性能
# Python 找到第一个差异后立即停止, 不会扫描整个序列
big_list_a = list(range(1_000_000)) + [0]
big_list_b = list(range(1_000_000)) + [1]
# 以下比较虽然列表有 100 万个元素, 但只有最后一个不同
# Python 会扫描到末尾才得出结论 (最坏情况)
# 但若第一个元素不同, 则立即返回, 近乎 O(1)
print(big_list_a < big_list_b)  # True
```

> **⚠️ 避坑警告**: **严禁在遍历容器的同时直接修改其长度！** 在 `for` 循环中对正在迭代的列表执行 `append()` 或 `remove()` 等改变长度的操作会导致元素被跳过或产生无限循环等难以调试的错误。**正确做法是遍历副本**:

```python
numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

# ❌ 错误示范: 遍历时修改长度, 会跳过元素
# for n in numbers:
#     if n % 2 == 0:
#         numbers.remove(n)  # 危险! 迭代器位置错乱

# ✅ 正确做法一: 遍历切片副本 list[:] 相当于 list.copy()
for n in numbers[:]:          # numbers[:] 创建了一个浅拷贝
    if n % 2 == 0:
        numbers.remove(n)     # 修改原列表, 但迭代的是副本
print(numbers)  # [1, 3, 5, 7, 9]

# ✅ 正确做法二 (更 Pythonic): 使用列表推导式重建列表
numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
numbers = [n for n in numbers if n % 2 != 0]
print(numbers)  # [1, 3, 5, 7, 9]

# ✅ 正确做法三: 对字典, 先收集要删除的键, 再删除
config = {"a": 1, "b": -1, "c": 3, "d": -2}
keys_to_delete = [k for k, v in config.items() if v < 0]
for k in keys_to_delete:
    del config[k]
print(config)  # {'a': 1, 'c': 3}
```

---

## 5.6 全维度容器对比 (核心总结与性能分析)

### 5.6.1 综合对比表

| 特性 | 列表 `list` | 元组 `tuple` | 集合 `set` | 字典 `dict` |
|:---:|:---:|:---:|:---:|:---:|
| **有序性** | ✅ 有序 | ✅ 有序 | ❌ 无序 | ✅ 有序 (3.7+) |
| **可变性** | ✅ 可变 | ❌ 不可变 | ✅ 可变 | ✅ 可变 |
| **元素唯一性** | ❌ 可重复 | ❌ 可重复 | ✅ 唯一 | ✅ 键唯一 |
| **`in` 运算复杂度** | $O(n)$ | $O(n)$ | $O(1)$ | $O(1)$ |
| **可哈希 (作为键)** | ❌ | ✅ | ❌ | ❌ |
| **内存占用** | 中等 | 最小 | 较大 | 最大 |
| **创建语法** | `[1, 2]` | `(1, 2)` | `{1, 2}` | `{"k": v}` |

### 5.6.2 深度对比: 动态数组 vs 哈希表

理解以下性能差异是写出高性能 Python 代码的关键。

```python
import time

# 准备测试数据
n = 1_000_000
data_list = list(range(n))
data_set  = set(range(n))
data_dict = {i: i for i in range(n)}

target = n - 1  # 查找最后一个元素 (列表最坏情况)

# --- 场景一: 成员检查 (in 运算符) ---
# 列表: O(n) — 遍历整个数组, 直到找到目标
start = time.perf_counter()
_ = target in data_list
t_list = time.perf_counter() - start

# 集合: O(1) — 哈希定位
start = time.perf_counter()
_ = target in data_set
t_set = time.perf_counter() - start

# 字典: O(1) — 哈希定位键
start = time.perf_counter()
_ = target in data_dict
t_dict = time.perf_counter() - start

print("=== 成员检查性能对比 ===")
print(f"  列表 (O(n)): {t_list:.6f}s")
print(f"  集合 (O(1)): {t_set:.6f}s")
print(f"  字典 (O(1)): {t_dict:.6f}s")

# --- 场景二: 随机访问 (索引取值) ---
# 列表: O(1) — 通过索引直接计算内存偏移量
start = time.perf_counter()
_ = data_list[500_000]
t_list_access = time.perf_counter() - start

# 字典: O(1) — 通过键哈希定位
start = time.perf_counter()
_ = data_dict[500_000]
t_dict_access = time.perf_counter() - start

print("\n=== 随机访问性能对比 ===")
print(f"  列表 (索引): {t_list_access:.8f}s")
print(f"  字典 (键查找): {t_dict_access:.8f}s")
# 两者都是 O(1), 但列表的常数系数更小 (无需计算哈希)
```

### 5.6.3 选择指南: 什么场景用什么容器?

```
需要存储有序元素且允许重复?
    → 主要从末尾增删?  → 列表 list  (或 deque 若需从两端操作)
    → 内容固定不变?    → 元组 tuple (更省内存, 可作为字典键)

需要快速判断某元素是否存在 (in)?
    → 不需要关联值?  → 集合 set   (O(1) 查找 + 自动去重)
    → 需要关联值?    → 字典 dict  (O(1) 键查找 + 键值映射)
```

| 操作场景 | 推荐容器 | 原因 |
|:---|:---:|:---|
| 频繁从末尾增删 | `list` | `append`/`pop` 均为 $O(1)$ |
| 频繁从头部增删 | `deque` | `appendleft`/`popleft` 为 $O(1)$ |
| 海量数据成员检查 | `set` / `dict` | $O(1)$ vs 列表的 $O(n)$ |
| 函数返回多值 | `tuple` | 语义清晰, 不可变, 内存最优 |
| 按名称访问字段 | `dict` | 可读性远优于 `list[0]`, `list[1]` |
| 去除重复元素 | `set` | 天然保证唯一性 |
| 需要有序且唯一 | `dict` (3.7+) | 利用键唯一 + 插入有序 |

---

## 本章小结

本章从**内存模型**的角度深入剖析了 Python 的四大核心容器:

- **列表**: 连续内存的动态数组。随机访问 $O(1)$, 中间插入/删除 $O(n)$。优先从末尾操作。
- **元组**: 不可变列表。语义上代表固定结构, 可哈希, 内存最优。
- **字典**: 键值对哈希表。键查找 $O(1)$, Python 3.7+ 保持插入顺序。
- **集合**: 只存键的哈希表。成员检查 $O(1)$, 天然去重, 支持数学集合运算。

> **核心法则**: **当你在列表中使用 `in` 进行频繁查找时, 请停下来思考: 能否将其替换为集合或字典?** 这一个改变, 往往能将算法从 $O(n^2)$ 优化到 $O(n)$, 让程序在百万级数据下依然流畅运行。
