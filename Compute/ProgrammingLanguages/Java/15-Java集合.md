# Java 集合框架底层源码剖析与现代并发演进全景指南
## Java Collection Framework Deep Dive (基于 JDK 21 LTS)

> 本指南面向自学者与初中级开发人员, 目标是从零基础的"怎么用"平滑过渡到工业级的"底层原理". 文中所有源码分析均基于 **JDK 21 LTS** 规范.

---

## 1. 落地初体验: 核心集合的定义与基础增删改查

### 1.1 单列集合老大哥: List (以 ArrayList 为例)

**概念白话**: List 是一个存取有序、元素可重复的线性容器. 你放进去什么顺序, 取出来就是什么顺序, 且同一个元素可以出现多次. 这是它区别于 Set 的根本所在.

**标准泛型声明与四部曲操作**:

```java
// 标准泛型声明: 菱形推断由 Java 7 引入
List<String> names = new ArrayList<>();

// add(): 追加元素
names.add("Alice");
names.add("Bob");
names.add("Charlie");

// set(): 按索引修改 (0-based)
names.set(1, "Barbara");   // "Bob" → "Barbara"

// get(): 按索引读取
String first = names.get(0);  // "Alice"

// remove(): 按索引或按值删除
names.remove(2);              // 删除 "Charlie"
names.remove("Barbara");      // 按值删除

// 基础遍历: 增强 for 循环
for (String name : names) {
    System.out.println(name);
}
```

---

### 1.2 双列集合大管家: Map (以 HashMap 为例)

**概念白话**: Map 以键值对 (Key-Value) 的形式组织数据. **Key 必须唯一**, Value 可重复. 这天然适合做查找字典、计数器等一切"通过名字找东西"的场景.

**标准双泛型声明与核心操作**:

```java
// 标准双泛型声明
Map<String, Integer> scores = new HashMap<>();

// put(): 存入; 若 Key 已存在则覆盖旧 Value, 并返回旧值
scores.put("Alice", 95);
scores.put("Bob", 88);
Integer oldScore = scores.put("Alice", 99);  // oldScore == 95

// remove(): 按 Key 删除
scores.remove("Bob");

// get(): 按 Key 获取, Key 不存在时返回 null (危险!)
Integer score = scores.get("Alice");

// getOrDefault(): 安全获取, Key 不存在时返回指定默认值 (推荐)
Integer safe = scores.getOrDefault("Charlie", 0);
```

> **工程铁律**: 生产代码中几乎不应使用裸 `get()`, 而应用 `getOrDefault()` 或配合 `containsKey()` 防御式校验, 避免业务代码被空指针 (NullPointerException) 暗算.

---

## 2. 动态军火库: List 家族的源码级肉搏与扩容黑幕

### 2.1 ArrayList 源码级扩容真相

**底层存储结构** 就是一个普通的对象数组:

```java
// ArrayList.java 源码核心字段 (JDK 21)
transient Object[] elementData;  // 实际存储载体
private int size;                // 逻辑元素个数
```

**扩容生命周期完整链路**:

```
new ArrayList<>()
    → elementData = DEFAULTCAPACITY_EMPTY_ELEMENTDATA (长度为 0 的空数组)
    → 首次 add() 触发 grow()
    → 初始扩容至 DEFAULT_CAPACITY = 10
    → 后续每次容量不足时: newCapacity = oldCapacity + (oldCapacity >> 1)
      即 newCapacity ≈ oldCapacity × 1.5
    → Arrays.copyOf() 将旧数组全量复制到新数组
```

**一次扩容的真实代价**: `Arrays.copyOf()` 在底层调用 `System.arraycopy()`, 这是一次 **O(n) 的内存复制**. 如果你的 List 最终存了 100 万条数据, 而你用的是无参构造, 那么程序在运行期将经历约 **30 次以上的扩容与全量复制**, 这在高吞吐量场景下是彻底的性能自杀行为.

**工业级铁律**: 任何存储量可预估的场景, 必须显式指定初始容量:

```java
// 错误: 等待运行时频繁扩容
List<Order> orders = new ArrayList<>();

// 正确: 预估业务量, 一步到位消除扩容损耗
int estimatedSize = fetchTotalCount();
List<Order> orders = new ArrayList<>(estimatedSize);
```

---

### 2.2 LinkedList 的双向羁绊

LinkedList 的底层是一条由 **Node 节点对象**串起来的双向链表:

```java
// LinkedList.java 内部静态类 (JDK 21 简化结构)
private static class Node<E> {
    E item;
    Node<E> next;
    Node<E> prev;
}
```

**与 ArrayList 大厂面试级全面对比**:

| 维度 | ArrayList | LinkedList |
|---|---|---|
| **底层结构** | 连续内存数组 | 分散内存的双向链表 |
| **随机访问 get(i)** | **O(1)** - 直接下标寻址 | **O(n)** - 从头/尾遍历 |
| **头部插入/删除** | **O(n)** - 需整体位移 | **O(1)** - 只改指针 |
| **尾部追加 add()** | **O(1) 均摊** | **O(1)** |
| **CPU 缓存友好度** | **极高** - 连续内存, 预取命中率高 | **极低** - 节点散落堆中, 缓存不断失效 |
| **内存开销** | 仅存元素本身 | 每个节点额外承担两个指针 (prev/next) 开销 |

**核心结论**: 在现代 JVM 和 CPU 体系架构下, 由于 CPU 缓存行 (Cache Line) 的存在, LinkedList 的随机访问缓存命中率极差. **即便是以插入删除为主的场景, 经过基准测试, ArrayList 的整体吞吐量也往往优于 LinkedList.** 除非你的场景是纯粹的高频队列操作 (如 Deque 语义), 否则 LinkedList 在现代工程中基本已是废案.

---

## 3. 众神之巅: HashMap 的底层风暴与红黑树进化

### 3.1 哈希冲突与数据结构演进

**JDK 7 的原罪 - 数组 + 单链表 + 头插法**:

JDK 7 中 HashMap 的桶结构使用单向链表, 且新节点采用**头插法**. 这在多线程并发扩容时, 由于两个线程同时对链表进行逆序重排, 会导致链表成环 (Circular Linked List), 最终 `get()` 操作陷入**死循环, 将 CPU 打满至 100%**. 这是一个惊天大坑.

**JDK 8 至今的进化 - 数组 + 单链表 + 红黑树 + 尾插法**:

JDK 8 将链表的插入方式改为**尾插法**, 从根本上消灭了并发扩容死循环问题 (但 HashMap 本身依然非线程安全, 并发场景仍应使用 `ConcurrentHashMap`). 同时引入红黑树应对哈希冲突严重时的极端退化.

---

### 3.2 源码级核心参数全解

```java
// HashMap.java 核心常量 (JDK 21)
static final int DEFAULT_INITIAL_CAPACITY = 1 << 4;  // 16
static final float DEFAULT_LOAD_FACTOR = 0.75f;
static final int TREEIFY_THRESHOLD = 8;
static final int UNTREEIFY_THRESHOLD = 6;
static final int MIN_TREEIFY_CAPACITY = 64;
```

**初始容量为何必须是 2 的幂次方?**

HashMap 通过以下位运算定位桶下标:

```java
// 取模运算 (低效): index = hash % capacity
// 位运算等价替换 (高效): index = hash & (capacity - 1)
// 此等价成立的前提: capacity 必须是 2 的幂次方
```

当 capacity = 16 时, `capacity - 1 = 0b00001111`, 与任意 hash 值做 `&` 运算, 结果天然落在 `[0, 15]` 区间且分布均匀. 这是用一次位运算替代昂贵取模运算的精妙设计.

**负载因子 0.75 的数学博弈**:

- 扩容阈值 `threshold = capacity × loadFactor = 16 × 0.75 = 12`
- 当元素数量超过 12 时触发 `resize()`, 容量翻倍至 32
- 负载因子过高 (如 1.0): 空间利用率高, 但哈希冲突剧增, 链表/树退化严重
- 负载因子过低 (如 0.5): 冲突少性能好, 但内存浪费严重, 扩容频繁
- **0.75 是 JDK 团队基于泊松分布 (Poisson Distribution) 推导出的空间与时间的最优折中点**

---

### 3.3 红黑树触发的严格双重条件

**击碎谣言**: "链表长度大于 8 就树化" 这个说法是严重错误的片面理解. 翻开 JDK 源码, 树化 (`treeifyBin()`) 的真实逻辑如下:

```java
final void treeifyBin(Node<K,V>[] tab, int hash) {
    int n, index; Node<K,V> e;
    // 第一重条件: 数组总长度必须 >= MIN_TREEIFY_CAPACITY (64)
    // 不满足则只进行 resize() 扩容, 绝对不树化!
    if (tab == null || (n = tab.length) < MIN_TREEIFY_CAPACITY)
        resize();
    else if ((e = tab[index = (n - 1) & hash]) != null) {
        // 第二重条件: 链表长度 >= TREEIFY_THRESHOLD (8)
        // 两个条件同时满足, 才真正执行树化
        // ... 树化逻辑
    }
}
```

**树化的严格双重条件**:
1. **链表长度 >= 8** (TREEIFY_THRESHOLD)
2. **数组总长度 >= 64** (MIN_TREEIFY_CAPACITY)

若链表已达 8 但数组长度仍小于 64, JDK 会优先选择扩容. 这是因为数组较小时, 哈希冲突集中往往是容量不足引起的, 扩容后 hash 重分布可自然打散链表, 无需引入红黑树的额外空间和维护成本.

---

## 4. 物理边界的守护者: Set 家族的"借尸还魂"与三大门派底层肉搏

Set 家族的本质是: **将自己的去重语义, 完全寄生在对应的 Map 实现之上**. Set 的 add 操作, 本质是以该元素为 Key、以一个固定的哑对象 `PRESENT` 为 Value, 执行一次 Map 的 put.

```java
// HashSet.java 核心字段与 add 方法真相 (JDK 21)
private transient HashMap<E, Object> map;
private static final Object PRESENT = new Object();  // 哑值占位符

public boolean add(E e) {
    return map.put(e, PRESENT) == null;  // 去重语义完全委托给 HashMap
}
```

---

### 4.1 HashSet - "全盲的傀儡"

**底层**: 直接寄生在 **`HashMap`** 之上. add 的每个元素全部作为 HashMap 的 Key.

**去重原理**: HashMap 在 `put` 时会先用 `hash(key)` 定位桶, 再用 `equals()` 比对链表/树中的节点. 因此 HashSet 的去重能力 100% 依赖于元素类的 `hashCode()` 和 `equals()` 方法.

**自定义对象必须同时重写 `hashCode()` 和 `equals()` 的生死铁律**:

```java
// 危险案例: 只重写了 equals, 没有重写 hashCode
public class User {
    private String id;

    @Override
    public boolean equals(Object o) {
        if (this == o) return true;
        if (!(o instanceof User u)) return false;
        return Objects.equals(id, u.id);
    }
    // 致命缺失: 没有重写 hashCode()!
}

Set<User> users = new HashSet<>();
User u1 = new User("001");
User u2 = new User("001");

users.add(u1);
users.add(u2);  // u1.equals(u2) == true, 但两者 hashCode 不同!
System.out.println(users.size());  // 输出 2, 去重彻底失效!
```

**内存泄漏灾难**: 更严重的是, 当你将一个对象 put 进 HashMap 后, 若该对象字段被修改导致 hashCode 改变, 你将**永远无法通过新的 hashCode 找到它**, 但该对象依然占据着堆内存, 且无法被 GC 回收. 这是一场经典的内存泄漏.

> **`instanceof` 模式匹配** (`if (o instanceof User u)`) 在 **Java 14 Preview**, **Java 16 正式标准化 (Standardized)**.

---

### 4.2 LinkedHashSet - "空间换时间的老好人"

**底层数据结构**: LinkedHashSet 继承自 `HashSet`, 但其底层寄生的并非 `HashMap`, 而是一个 **`LinkedHashMap`**! 这一点在 `HashSet` 的包访问级构造器中有据可查:

```java
// HashSet.java 包访问级构造器 (供 LinkedHashSet 专用)
HashSet(int initialCapacity, float loadFactor, boolean dummy) {
    map = new LinkedHashMap<>(initialCapacity, loadFactor);
    //        ↑ 此处是 LinkedHashMap, 而非普通 HashMap!
}
```

**内存与秩序的博弈**: LinkedHashMap 在哈希表之上, **额外维护了一条贯穿所有节点的双向链表**. 每次插入新元素, 都将其追加至链表尾部; 每次删除, 都同步摘除链表节点并修复前后指针. 这意味着:

- **内存代价**: 每个节点比 HashMap 多承担 `before` 和 `after` 两个指针开销
- **顺序收益**: **插入顺序被永久锁定**, 遍历时严格按插入先后输出

```java
Set<String> tags = new LinkedHashSet<>();
tags.add("java");
tags.add("performance");
tags.add("jvm");
tags.add("java");   // 重复, 被去重

// 遍历输出: java → performance → jvm (严格保持插入顺序)
tags.forEach(System.out::println);
```

---

### 4.3 TreeSet - "冷酷的天然裁判"

**底层数据结构**: 彻底击碎哈希迷思. TreeSet 的底层**根本没有哈希表和桶数组**, 它寄生在 **`TreeMap`** 之上, 内部是一棵硬核的**红黑树 (Red-Black Tree)**:

```java
// TreeSet.java 核心字段 (JDK 21)
private transient NavigableMap<E, Object> m;

public TreeSet() {
    this(new TreeMap<>());  // 直接委托给 TreeMap
}
```

**去重与排序的合二为一**: TreeSet 既不依赖 `hashCode()`, 也不依赖 `equals()`. 它纯粹依赖**比较语义**来判断元素的唯一性与位置:

- 若元素类实现了 `Comparable<T>` 接口, 调用 `compareTo()` 进行**自然排序**
- 若构造 TreeSet 时传入了 `Comparator`, 则以 `Comparator` 为准进行**定制排序**
- **两个对象的比较结果为 0, 即判定为重复, 直接拒绝 add**

```java
// 自然排序: Integer 天然实现了 Comparable
Set<Integer> prices = new TreeSet<>();
prices.add(100);
prices.add(30);
prices.add(75);
prices.add(30);   // 重复, 被无情拒绝

// 遍历输出: 30 → 75 → 100 (自动升序)
prices.forEach(System.out::println);

// 定制排序: 按字符串长度从短到长
Set<String> words = new TreeSet<>(Comparator.comparingInt(String::length));
words.add("banana");
words.add("fig");
words.add("apple");

// 遍历输出: fig → apple → banana
```

**三大 Set 横向对比总览**:

| 维度 | HashSet | LinkedHashSet | TreeSet |
|---|---|---|---|
| **底层结构** | HashMap | LinkedHashMap (含双向链表) | TreeMap (红黑树) |
| **是否有序** | 无序 | **插入顺序** | **自然/定制排序** |
| **去重依据** | hashCode + equals | hashCode + equals | compareTo / Comparator |
| **add/remove 时间复杂度** | O(1) 均摊 | O(1) 均摊 | **O(log n)** |
| **额外内存开销** | 最低 | 中 (双向链表指针) | 中 (树节点指针) |
| **工业场景** | 通用去重 | 去重且保持顺序 | 去重且实时排序 |

**大厂工业场景**: TreeSet 天然适合**需要自动排重且实时高频排序**的场景. 例如: 电商平台热搜词 TopN 统计, 将 `(搜索词, 频次)` 封装为对象并以频次为比较维度放入 TreeSet, 即可实时维护一个自动排序的热词榜; 抢购场景中的限流滑动窗口, 以时间戳为 key 放入 TreeSet, 可高效进行区间统计.

---

## 5. 高并发绞肉机: 传统集合的线程死穴与现代并发容器

### 5.1 传统集合的多线程原罪

`ArrayList` 和 `HashMap` 均非线程安全. 在并发写操作下, 其内部状态会被多线程同时撕裂:

```java
// 并发写 ArrayList 的典型惨案
List<Integer> list = new ArrayList<>();

// 两个线程同时 add, 可能发生:
// 1. 两个线程同时判断数组未满, 写入同一个 index, 数据互相覆盖
// 2. size++ 非原子操作, 导致计数错乱
// 3. 并发触发 resize(), 引发数据丢失
Runnable task = () -> {
    for (int i = 0; i < 10000; i++) list.add(i);
};
new Thread(task).start();
new Thread(task).start();
// 预期 20000 条, 实际大概率更少, 且部分元素为 null
```

---

### 5.2 高并发真神: ConcurrentHashMap 与 CopyOnWriteArrayList

#### ConcurrentHashMap 的分段式免锁美学

**JDK 7 的分段锁 (Segment Lock)**: 将整个 HashMap 切分为 16 个 Segment, 每个 Segment 独立加 ReentrantLock. 最大支持 16 个线程并发写, 但 Segment 粒度仍然较粗.

**JDK 8 至今的 CAS + 局部 synchronized 桶锁**: 彻底抛弃了 Segment, 将锁粒度精细到**单个桶 (bin) 级别**:

```java
// ConcurrentHashMap.put() 核心逻辑 (JDK 21 简化版)
final V putVal(K key, V value, boolean onlyIfAbsent) {
    // ...
    for (Node<K,V>[] tab = table;;) {
        Node<K,V> f; int n, i, fh;
        if (tab == null || (n = tab.length) == 0)
            tab = initTable();  // CAS 无锁初始化
        else if ((f = tabAt(tab, i = (n - 1) & hash)) == null) {
            // 目标桶为空: 直接 CAS 写入, 完全无锁!
            if (casTabAt(tab, i, null, new Node<>(hash, key, value)))
                break;
        } else {
            // 目标桶非空: 仅锁住该桶的头节点, 不影响其他桶的并发
            synchronized (f) {
                // ... 链表或红黑树的插入逻辑
            }
        }
    }
}
```

**并发度本质**: 理论上支持与桶数量等同的并发写线程数 (默认初始 16, 可扩容至 N). 这就是它在高并发场景下碾压 `Hashtable` (全表锁) 的根本原因.

#### CopyOnWriteArrayList 的写时复制艺术

**核心机制**: 读操作完全无锁, 直接访问当前数组快照. 写操作 (add/set/remove) 则在 `ReentrantLock` 保护下, **将当前数组复制一份新数组**, 在新数组上完成修改后, 再原子性地替换引用:

```java
// CopyOnWriteArrayList.add() 核心逻辑 (JDK 21 简化版)
public boolean add(E e) {
    final ReentrantLock lock = this.lock;
    lock.lock();
    try {
        Object[] elements = getArray();
        int len = elements.length;
        // 写时复制: 每次写都分配一个 +1 容量的新数组
        Object[] newElements = Arrays.copyOf(elements, len + 1);
        newElements[len] = e;
        setArray(newElements);  // 原子替换引用
        return true;
    } finally {
        lock.unlock();
    }
}
```

**适用场景与痛点**:

| 维度 | ConcurrentHashMap | CopyOnWriteArrayList |
|---|---|---|
| **读并发** | 无锁高性能 | 无锁高性能 |
| **写并发** | CAS + 桶级 sync, 高吞吐 | 全局 Lock + 全量数组复制 |
| **内存消耗** | 正常 | **写时翻倍** (新旧两份数组共存) |
| **数据一致性** | 写后立即可见 | 弱一致性 (读操作可能读到旧快照) |
| **最佳场景** | 高并发读写 | **读多写极少** (如配置中心、白名单) |

**双倍内存痛点**: 每次写操作都会产生一份与当前 List 等大的新数组. 对于百万级 List 而言, 频繁写入将导致 GC 压力剧增, 甚至引发 OOM. **这是它最致命的工程限制, 务必牢记.**

---

## 6. 现代 Java 集合的范式革命 (基于 JDK 21 顶峰)

### 统一江湖: Sequenced Collections (顺序集合)

> **版本硬性标注**: **Sequenced Collections** 在 **Java 21 LTS 正式标准化 (Standardized)**, 对应 **JEP 431**. 该特性无 Preview 阶段, 直接在 Java 21 以正式 Feature 身份落地.

**历史痛点**: 在 Java 21 之前, 对于不同集合的"首尾元素操作"极其割裂:

- `List`: `list.get(0)`, `list.get(list.size() - 1)` — 冗长且容易越界
- `Deque`: `deque.peekFirst()`, `deque.peekLast()`
- `SortedSet`: `set.first()`, `set.last()`

三种容器, 三套 API, 没有任何统一性.

**Java 21 的解法**: 引入三个全新接口, 为所有有序集合建立统一契约:

```java
// 新增接口层次 (Java 21)
interface SequencedCollection<E> extends Collection<E> {
    SequencedCollection<E> reversed();
    void addFirst(E e);
    void addLast(E e);
    E getFirst();
    E getLast();
    E removeFirst();
    E removeLast();
}

interface SequencedSet<E> extends Set<E>, SequencedCollection<E> {
    SequencedSet<E> reversed();
}

interface SequencedMap<K, V> extends Map<K, V> {
    SequencedMap<K, V> reversed();
    Map.Entry<K, V> firstEntry();
    Map.Entry<K, V> lastEntry();
    // ... 等
}
```

**实战演示: 统一 API 优雅操控各类容器**:

```java
// --- List 的顺序操作 ---
List<String> list = new ArrayList<>(List.of("B", "C", "D"));

list.addFirst("A");          // 头部插入: [A, B, C, D]
list.addLast("E");           // 尾部追加: [A, B, C, D, E]
String first = list.getFirst();  // "A"
String last  = list.getLast();   // "E"

List<String> reversed = list.reversed();  // 返回视图: [E, D, C, B, A]


// --- LinkedHashSet 的顺序操作 (Java 21 之前完全做不到!) ---
SequencedSet<String> set = new LinkedHashSet<>(List.of("X", "Y", "Z"));

String firstElem = set.getFirst();   // "X" - 首个插入的元素
String lastElem  = set.getLast();    // "Z" - 最后插入的元素
set.addFirst("W");                   // 头部插入: [W, X, Y, Z]

SequencedSet<String> reversedSet = set.reversed();  // 倒序视图: [Z, Y, X, W]


// --- LinkedHashMap 的顺序操作 ---
SequencedMap<String, Integer> map = new LinkedHashMap<>();
map.put("one", 1);
map.put("two", 2);
map.put("three", 3);

Map.Entry<String, Integer> fe = map.firstEntry();  // one=1
Map.Entry<String, Integer> le = map.lastEntry();   // three=3

SequencedMap<String, Integer> reversedMap = map.reversed();
// reversedMap 遍历顺序: three → two → one
```

**Sequenced Collections 的工程价值**: 它不是语法糖, 而是一次**接口层面的架构统一**. 今后面向接口编程时, 只需声明 `SequencedCollection` 类型, 即可编写同时适用于 List、LinkedHashSet、Deque 的通用算法, 彻底消除集合类型碎片化带来的 API 心智负担.

---

## 7. 附录: 集合架构设计大厂 Code Review 红线重构

### 反面教材 1 (选错 Set 翻车)

**场景**: 业务需要对用户提交的敏感词进行去重, 并必须严格按照用户的输入先后顺序展示.

**错误代码 (HashSet 哈希打散顺序)**:

```java
// 反面: HashSet 会打散输入顺序
Set<String> sensitiveWords = new HashSet<>();
sensitiveWords.add("赌博");
sensitiveWords.add("诈骗");
sensitiveWords.add("洗钱");
sensitiveWords.add("赌博");  // 期望去重

// 遍历结果顺序不定, 可能是: 洗钱 → 赌博 → 诈骗
// 业务逻辑彻底崩塌!
```

**优雅重构 (LinkedHashSet 捍卫插入顺序)**:

```java
// 正确: LinkedHashSet 完美保持插入顺序 + 去重
Set<String> sensitiveWords = new LinkedHashSet<>();
sensitiveWords.add("赌博");
sensitiveWords.add("诈骗");
sensitiveWords.add("洗钱");
sensitiveWords.add("赌博");  // 重复, 被去重

// 遍历结果严格保持: 赌博 → 诈骗 → 洗钱
// 仅改一个类名, 业务语义完整还原
```

---

### 反面教材 2 (无参 ArrayList 扩容爆炸)

**场景**: 数据同步任务需批量写入 50 万条数据.

**错误代码 (无参构造, 疯狂扩容)**:

```java
// 反面: 无参构造, 初始容量 0
// 50 万条数据将触发约 30+ 次 Arrays.copyOf() 全量复制
List<DataRecord> records = new ArrayList<>();

for (DataRecord record : fetchAllRecords()) {
    records.add(record);
}
```

**优雅重构 (预估容量, 一次到位)**:

```java
// 正确: 先查总数, 一步到位消灭所有扩容
int totalCount = dataRepository.countAll();
List<DataRecord> records = new ArrayList<>(totalCount);

for (DataRecord record : fetchAllRecords()) {
    records.add(record);
}
// 零次扩容, 零次内存复制. 这就是专业与业余的分水岭.
```

---

### 反面教材 3 (遍历中删除引发 ConcurrentModificationException)

**场景**: 遍历订单列表, 剔除已取消的订单.

**错误代码 (遍历时直接 remove)**:

```java
// 反面: 增强 for 循环底层是 Iterator
// list.remove() 会修改 modCount, 导致 Iterator 检测到结构变更
// 下一次 next() 调用立即抛出 ConcurrentModificationException!
for (Order order : orders) {
    if (order.getStatus() == CANCELLED) {
        orders.remove(order);  // 线上定时炸弹!
    }
}
```

**优雅重构 (Java 8 标准化的 removeIf)**:

```java
// 正确: removeIf() 内部使用 Iterator 安全删除, 彻底规避并发修改
// Java 8 正式标准化 (Standardized) 于 Collection 接口
orders.removeIf(order -> order.getStatus() == CANCELLED);
// 一行声明式代码, 语义自文档化, 彻底根除异常隐患
```

---

### 反面教材 4 (只重写 equals 忘写 hashCode)

**场景**: 以自定义复合业务实体 `OrderKey` 作为 HashMap 的 Key.

**错误代码 (equals 孤儿)**:

```java
// 反面: 只重写了 equals, hashCode 仍是 Object 默认的 (基于对象地址)
public class OrderKey {
    private String bizId;
    private String regionCode;

    @Override
    public boolean equals(Object o) {
        if (!(o instanceof OrderKey k)) return false;
        return Objects.equals(bizId, k.bizId)
            && Objects.equals(regionCode, k.regionCode);
    }
    // 致命遗漏: 没有 hashCode()!
}

Map<OrderKey, Order> cache = new HashMap<>();
OrderKey key1 = new OrderKey("BIZ-001", "CN");
cache.put(key1, order);

OrderKey key2 = new OrderKey("BIZ-001", "CN");
// key1.equals(key2) == true, 但 key1.hashCode() != key2.hashCode()!
// HashMap 先用 hashCode 定位桶, 两者落入不同桶, get 永远返回 null!
Order result = cache.get(key2);  // null - 数据永久丢失
```

**优雅重构 (hashCode 与 equals 联合重写)**:

```java
// 正确: hashCode 与 equals 必须基于完全相同的字段集合联合重写
public class OrderKey {
    private String bizId;
    private String regionCode;

    @Override
    public boolean equals(Object o) {
        if (!(o instanceof OrderKey k)) return false;
        return Objects.equals(bizId, k.bizId)
            && Objects.equals(regionCode, k.regionCode);
    }

    @Override
    public int hashCode() {
        // Objects.hash() 内部调用 Arrays.hashCode(), 简洁且正确
        return Objects.hash(bizId, regionCode);
    }
}
// 现在 key1 和 key2 具有相同 hashCode, 落入同一桶,
// equals 进一步确认相等, get() 正确命中.
```

---

## 总结: 集合选型决策树

```java
需要存储一组元素?
├── 允许重复?
│   ├── 是 → List
│   │   ├── 随机访问为主?  → ArrayList (预估容量!)
│   │   └── 高频头部插入?  → LinkedList (谨慎评估缓存代价)
│   └── 否 → Set
│       ├── 需要排序?      → TreeSet (O(log n), 实现 Comparable)
│       ├── 需要保持插入顺序? → LinkedHashSet
│       └── 仅去重?        → HashSet (最快, 记得重写 hashCode+equals)
└── 需要键值对?
    ├── 需要排序?          → TreeMap
    ├── 需要保持插入顺序?   → LinkedHashMap
    ├── 高并发读写?        → ConcurrentHashMap
    └── 通用?              → HashMap (容量预估! 负载因子 0.75)
```

> **最后的架构师忠告**: 集合不只是"装数据的容器", 它是你对数据访问模式、并发语义、内存预算三者深度理解的外化表现. 每一次 `new HashMap<>()` 的背后, 都应是一次经过审视的工程决策, 而非随手而为的肌肉记忆.
