# 第十八章: Python 测试体系

## 从零筑基、断言本质与自动化测试工程实战

---

## 18.1 筑基: 为什么优秀工程师离不开测试？

### 18.1.1 一场深夜的线上灾难

故事从一位初级工程师小王开始。他负责重构一个底层字符串处理工具函数 `normalize_text()`。这个函数的原始职责是去除字符串首尾空白、统一转换为小写。小王优化了它的内部实现, 让它"更灵活"——遇到 `None` 输入时返回空字符串而非抛出异常。

重构完成后, 小王打开浏览器, 手工点击了模块 A 的几个页面, 一切正常。他满意地提交了代码, 上线了。

凌晨两点, 报警短信炸响。模块 B 的订单校验逻辑、模块 C 的用户搜索服务同时崩溃, 线上大面积抛出 `ValueError: expected non-empty string, got ''`。原来, 模块 B 和模块 C 在内部断言 `normalize_text()` 的返回值**不能为空字符串**, 它们的业务合同依赖的是旧版函数在 `None` 输入时抛出异常这一"特性"。而小王用手工点击测试时, 根本不知道这个函数被上百个业务模块间接调用。

**这就是"纯手工点点点测试"的物理极限**: 它的覆盖面永远受制于人类记忆的广度, 无法追踪跨模块的隐式依赖链。

### 18.1.2 根本认知确立

打破初学者脑海中"写测试是浪费时间"这个危险的错误信念。

> **自动化测试不是负担, 而是代码重构的物理安全网, 是定义代码"行为边界"的显式契约。**

当你写下一个测试用例, 你实际上在做三件事: 

1. **定义契约**: 你在明确声明"这个函数在这种输入下, 必须产生这种输出"。
2. **构筑安全网**: 未来任何人修改这个函数, 测试套件会在 0.01 秒内告诉他是否撕毁了这份契约。
3. **积累信心**: 持续集成(CI)流水线每次跑绿灯, 就是整个团队可以安心上线的物理凭证。

### 18.1.3 大白话拆解测试分层

用乐高积木工厂做类比: 

| 测试类型 | 乐高类比 | 核心目标 |
|---|---|---|
| **单元测试** (Unit Test) | 检验单块积木的卡扣尺寸是否标准 | 隔离一个函数/类, 验证其内部逻辑 |
| **集成测试** (Integration Test) | 把两块积木拼在一起, 看是否咬合 | 验证多个模块协同工作时的交互正确性 |
| **端到端测试** (E2E Test) | 把整座乐高城堡组装完, 看是否能立住 | 模拟真实用户场景, 验证完整业务流程 |

单元测试必须具备两个物理属性: 

- **独立性**: 每个测试用例的运行结果不依赖于其他测试用例的执行顺序。
- **无副作用性**: 测试执行完毕后, 不得在磁盘、数据库、全局变量中留下任何痕迹。

---

## 18.2 原生基石: 标准库 unittest 的生命周期

### 18.2.1 unittest 核心矩阵

Python 标准库内置的 `unittest` 框架由三个核心组件构成: 

| 组件 | 职责 |
|---|---|
| `TestCase` | 测试用例的基类, 所有测试类必须继承它 |
| `TestSuite` | 测试套件容器, 将多个 `TestCase` 聚合在一起 |
| `TestRunner` | 测试运行器, 驱动套件执行并输出报告 |

### 18.2.2 物理生命周期的严密性

`unittest` 为每个测试方法提供了四个生命周期钩子, 执行顺序如下: 

```
setUpClass()        ← 类级别, 整个测试类开始前执行一次
│
├── setUp()         ← 方法级别, 每个测试方法执行前重建一次上下文
│   test_case_1()
│   tearDown()      ← 方法级别, 每个测试方法执行后清理一次
│
├── setUp()
│   test_case_2()
│   tearDown()
│
tearDownClass()     ← 类级别, 整个测试类结束后执行一次
```

**为什么每个测试方法执行前都必须重建上下文？**

这是测试物理隔离的核心原则。假设 `test_case_1` 向一个共享列表中写入了数据 `[1, 2, 3]`, 如果不在执行 `test_case_2` 之前清空这个列表, `test_case_2` 就会在被"污染"的环境中运行, 它所发现的 bug 也许根本不属于它自己负责的代码逻辑。

`setUp` / `tearDown` 的本质就是**在每次测试前后构建和摧毁一个干净的沙盒环境**。

### 18.2.3 生命周期演示

```python
import unittest


class TestLifecycleDemo(unittest.TestCase):
    """通过 id() 观察 unittest 如何为每个测试方法重建独立的对象实例。"""

    # setUpClass: 整个测试类初始化一次, 适合创建代价昂贵的共享资源(如数据库连接池)
    @classmethod
    def setUpClass(cls):
        cls.shared_log = []  # 类级别共享状态, 生命周期跨越所有测试方法
        print(f"\n[setUpClass] 共享日志容器已创建, id={id(cls.shared_log)}")

    # tearDownClass: 整个测试类结束后释放共享资源(如关闭数据库连接)
    @classmethod
    def tearDownClass(cls):
        print(f"[tearDownClass] 共享资源已释放, 最终日志: {cls.shared_log}")

    # setUp: 每个测试方法执行前重建一个干净的局部状态
    def setUp(self):
        # 每次调用 setUp 都会产生一个全新的列表对象, id() 不同即可证明物理隔离
        self.local_data = []
        print(f"\n  [setUp] 为 {self._testMethodName} 创建干净上下文, "
              f"local_data id={id(self.local_data)}")

    # tearDown: 每个测试方法结束后清理局部残留
    def tearDown(self):
        # 主动清空局部数据, 防止跨测试污染(即使 Python 的 GC 最终会回收)
        self.local_data.clear()
        print(f"  [tearDown] {self._testMethodName} 上下文已清理")

    def test_first(self):
        self.local_data.append("from_test_first")
        self.shared_log.append("first_ran")
        # 断言触发时机: 此刻 local_data 中只有本测试写入的数据, 完全隔离
        self.assertEqual(self.local_data, ["from_test_first"])

    def test_second(self):
        # setUp 已为本方法重建了空列表, 永远看不到 test_first 写入的数据
        self.local_data.append("from_test_second")
        self.shared_log.append("second_ran")
        self.assertEqual(len(self.local_data), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
```

**预期输出片段:**

```
[setUpClass] 共享日志容器已创建, id=140234567890
  [setUp] 为 test_first 创建干净上下文, local_data id=140234567912
  [tearDown] test_first 上下文已清理
  [setUp] 为 test_second 创建干净上下文, local_data id=140234567984  ← id 不同, 证明是全新对象
  [tearDown] test_second 上下文已清理
[tearDownClass] 共享资源已释放, 最终日志: ['first_ran', 'second_ran']
```

两次 `setUp` 产生的 `local_data` 的 `id()` 不同, 物理证明了测试之间完全隔离。

---

## 18.3 现代主流: pytest 的降维打击

### 18.3.1 为什么要从 unittest 迁移到 pytest？

对比相同的测试逻辑在两个框架下的写法: 

**unittest 写法(冗余的仪式感):**

```python
import unittest

class TestAdd(unittest.TestCase):
    def test_positive(self):
        self.assertEqual(1 + 1, 2)
    def test_negative(self):
        self.assertNotEqual(1 + 1, 3)
```

**pytest 写法(极简的原生表达):**

```python
def test_positive():
    assert 1 + 1 == 2

def test_negative():
    assert 1 + 1 != 3
```

`pytest` 的核心优势: 

- **无继承负担**: 普通函数即测试, 无需继承 `TestCase`。
- **原生 `assert`**: 使用 Python 原生断言, pytest 在失败时会通过字节码分析自动展开详细的错误信息, 无需记忆 `assertEqual` / `assertIn` 等十几个方法。
- **生态强大**: 插件体系覆盖覆盖率报告、并发执行、Mock 增强等全链路需求。

### 18.3.2 核心魔法: Fixture 依赖注入系统

#### 什么是"依赖注入"？

用餐厅打比方: 厨师(测试函数)不需要自己去农场采购食材(构建测试依赖), 而是由配送系统(pytest)根据菜单(函数参数名)在厨师开工前把食材**自动送到工作台**。这就是依赖注入——调用方只声明"我需要什么", 不关心"它怎么来的"。

```python
import pytest


# @pytest.fixture 将这个函数声明为一个"食材供应商"
# pytest 会在测试函数参数中发现同名参数时自动调用它
@pytest.fixture
def sample_list():
    data = [10, 20, 30]  # Setup: 准备干净的测试数据
    yield data           # 将数据交给测试函数使用
    data.clear()         # Teardown: yield 之后的代码在测试结束后自动执行


def test_sum(sample_list):
    # pytest 发现参数名 sample_list 与 fixture 同名, 自动注入
    assert sum(sample_list) == 60

def test_length(sample_list):
    # 每个测试函数都得到一个全新的 [10, 20, 30], 物理隔离
    assert len(sample_list) == 3
```

#### yield fixture 的双阶段原理

```
测试函数被调用
     ↓
执行 fixture 中 yield 之前的代码  ← Setup 阶段(构建沙盒)
     ↓
yield data  →  data 被注入到测试函数参数中
     ↓
测试函数体执行(断言在此时触发)
     ↓
执行 fixture 中 yield 之后的代码  ← Teardown 阶段(销毁沙盒)
```

`Note`: *`yield` 将一个普通函数变成了拥有"前置 + 后置"双阶段生命周期的上下文管理器, 这是 pytest 实现测试环境自动清理的物理机制。*

#### Fixture 作用域横向对比

| `scope` 值 | 初始化时机 | 销毁时机 | 典型用途 | 内存/时间开销 |
|---|---|---|---|---|
| `function` (默认) | 每个测试函数前 | 每个测试函数后 | 普通业务对象, 临时文件 | 最高(最安全) |
| `module` | 当前模块第一个测试前 | 当前模块最后一个测试后 | 模块级共享配置 | 中等 |
| `session` | 整个测试会话开始前 | 整个测试会话结束后 | 数据库连接, HTTP 客户端 | 最低(需谨慎共享状态) |

```python
import pytest


# scope='module': 同一个测试文件内所有测试共享同一个数据库连接
# 避免每个测试方法都反复创建/销毁连接带来的时间开销
@pytest.fixture(scope="module")
def db_connection():
    conn = {"host": "localhost", "status": "connected"}  # 模拟建立连接
    print("\n[fixture:module] 数据库连接已建立")
    yield conn
    conn["status"] = "closed"  # 模拟关闭连接
    print("[fixture:module] 数据库连接已关闭")


def test_query_user(db_connection):
    assert db_connection["status"] == "connected"

def test_query_order(db_connection):
    # 与 test_query_user 共享同一个 conn 对象(module 级别)
    assert db_connection["host"] == "localhost"
```

### 18.3.3 参数化测试

用一份代码覆盖多组边界条件——这是消灭重复测试代码的终极武器。

```python
import pytest


def is_palindrome(s: str) -> bool:
    """判断字符串是否为回文。"""
    cleaned = s.lower().replace(" ", "")
    return cleaned == cleaned[::-1]


# @pytest.mark.parametrize 接受两个参数:
# 1. 参数名字符串(逗号分隔)
# 2. 测试数据列表, 每个元组对应一次独立的测试运行
@pytest.mark.parametrize("text, expected", [
    ("racecar", True),   # 经典回文
    ("hello",   False),  # 普通单词
    ("A man a plan a canal Panama", True),  # 含空格的回文
    ("",        True),   # 边界: 空字符串视为回文
    ("a",       True),   # 边界: 单字符
])
def test_is_palindrome(text, expected):
    # pytest 会将上方列表展开为 5 个独立测试用例分别运行
    assert is_palindrome(text) == expected
```

运行 `pytest -v` 时, 输出如下: 

```
test_palindrome.py::test_is_palindrome[racecar-True]   PASSED
test_palindrome.py::test_is_palindrome[hello-False]    PASSED
test_palindrome.py::test_is_palindrome[A man...-True]  PASSED
test_palindrome.py::test_is_palindrome[-True]          PASSED
test_palindrome.py::test_is_palindrome[a-True]         PASSED
```

每组输入都是一个独立的测试实体, 任一失败都精确定位到是哪组数据出了问题。

---

## 18.4 边界斩断: unittest.mock 的影子拦截术

### 18.4.1 为什么要用 Mock？

想象一下汽车碰撞测试: 工程师不会把真人坐进去撞墙, 而是使用专门设计的假人(Dummy)来承受冲击, 收集数据。

在软件测试中, 当你的业务代码依赖以下**不可控的外部环境**时, 真实调用它们会带来灾难: 

| 外部依赖 | 真实调用的物理伤害 |
|---|---|
| `requests.get(url)` | 消耗网络带宽, 依赖第三方服务可用性, 测试速度慢 |
| 银行转账 API | 真实扣款, 无法回滚 |
| `os.remove(path)` | 永久删除真实文件, 无法恢复 |
| 数据库写入 | 污染测试库甚至生产库 |

Mock 对象(傀儡对象)的本质就是: **在测试期间, 将真实的、有副作用的依赖替换为一个由测试完全控制的假冒品, 它只模拟行为, 不产生真实的物理后果。**

### 18.4.2 mock.patch 的物理本质

`mock.patch` 的工作原理是**运行时命名空间篡改**。

Python 的模块导入系统本质上是一个字典(`sys.modules`)。当你执行 `import requests`, Python 就在当前模块的命名空间中创建了一个名为 `requests` 的键, 指向真实的 `requests` 模块对象。

`mock.patch('myapp.requests.get')` 做的事情是: 

1. 定位到 `myapp` 模块命名空间中的 `requests.get` 属性指针。
2. 在测试期间, 将该指针临时替换为一个 `MagicMock` 傀儡对象。
3. 测试结束后, 自动将指针恢复为原始的真实对象。

```
测试开始前:  myapp.requests.get  →  真实的 requests.get 函数
─────────────────────────────────────────────────────────────
patch 激活:  myapp.requests.get  →  MagicMock 傀儡对象(你可以控制它的返回值)
─────────────────────────────────────────────────────────────
测试结束后:  myapp.requests.get  →  真实的 requests.get 函数(自动恢复)
```

### 18.4.3 基础 patch 演示

```python
# weather.py —— 被测业务模块
import requests

def get_weather(city: str) -> str:
    """调用外部 API 获取天气, 解析并返回天气描述。"""
    response = requests.get(f"https://api.example.com/weather?city={city}")
    # 业务逻辑: 从响应 JSON 中提取天气字段
    return response.json()["weather"]
```

```python
# test_weather.py —— 测试文件
from unittest.mock import patch, MagicMock
from weather import get_weather


def test_get_weather_sunny():
    # patch 的目标路径是"被测模块中使用 requests.get 的那个命名空间"
    # weather.py 已执行 import requests, 所以拦截路径是 weather.requests.get
    # 如果写成 requests.get 则无效! (见 18.4.4 节的路径陷阱说明)
    with patch("weather.requests.get") as mock_get:
        # 构造一个傀儡响应对象, 控制其 json() 方法的返回值
        mock_response = MagicMock()
        mock_response.json.return_value = {"weather": "晴朗"}
        mock_get.return_value = mock_response  # 让傀儡 get 返回傀儡响应

        result = get_weather("北京")

        # 断言业务逻辑正确解析了 Mock 返回的数据
        assert result == "晴朗"
        # 断言 requests.get 确实被调用了一次, 且参数正确
        mock_get.assert_called_once_with(
            "https://api.example.com/weather?city=北京"
        )
    # with 块结束后, weather.requests.get 已自动恢复为真实函数
```

### 18.4.4 【高危避坑】Mock 路径的位置悬案

这是初学者必踩的最深陷阱, 深刻理解它能省去无数小时的调试时间。

**核心原则: Mock 拦截的是"使用者(消费者)命名空间"中的名称, 而不是"定义者(生产者)命名空间"中的名称。**

```python
# service.py
from utils import process_data  # 此刻 process_data 这个名字已经存在于 service 模块自己的命名空间中
                                  # service.process_data 是一个独立的引用

def run():
    return process_data("input")
```

```python
# 错误写法: patch utils 模块中的 process_data
# 此时 service.py 中的 process_data 引用早已固化, patch 打草惊蛇, 无法拦截
with patch("utils.process_data") as mock_fn:
    result = run()  # 依然调用真实的 process_data！

# 正确写法: patch service 模块命名空间中的 process_data 引用
# 顺藤摸瓜, 直接替换消费者手中的那个指针
with patch("service.process_data") as mock_fn:
    mock_fn.return_value = "mocked_result"
    result = run()  # 成功拦截！result == "mocked_result"
```

**记忆口诀**: *Mock 拦截的是"谁在用它", 而不是"它定义在哪"。*

### 18.4.5 避坑: Mock 污染与 pytest-mock

当手动调用 `patcher.start()` 而忘记调用 `patcher.stop()` 时, 这个 Mock 会在整个 Python 进程中持续存活, 将后续所有真实的业务调用统统替换为傀儡。这种全局环境污染极难排查。

```python
# 危险写法: 手动管理 patcher 生命周期
patcher = patch("weather.requests.get")
mock_get = patcher.start()
mock_get.return_value.json.return_value = {"weather": "雨"}

# ... 如果此处抛出异常, patcher.stop() 永远不会执行
# weather.requests.get 在进程生命周期内将永久指向傀儡对象！
patcher.stop()
```

**工程范式: 使用 pytest-mock 的 `mocker` fixture 实现自动安全管理。**

安装插件: `pip install pytest-mock`

```python
# test_weather_safe.py
# mocker 是 pytest-mock 注入的内置 fixture, 它的生命周期与测试函数严格绑定
# 测试函数结束后, mocker 自动调用所有 patcher.stop(), 无需手动管理
def test_get_weather_safe(mocker):
    # mocker.patch 的语义与 unittest.mock.patch 完全相同
    # 但其生命周期由 pytest fixture 机制全权托管, 永远不会泄漏
    mock_get = mocker.patch("weather.requests.get")
    mock_get.return_value.json.return_value = {"weather": "多云"}

    result = get_weather("上海")
    assert result == "多云"
    # 无需任何 stop() 调用, 测试函数结束时 mocker 自动清理所有注册的 patch
```

---

## 18.5 指标迷思: 覆盖率的真相

在讨论测试质量时, 有一个被严重误解的指标需要特别澄清——**代码覆盖率(Code Coverage)**。

**严肃警告: 绝对不要盲目追求 100% 的代码覆盖率。**

覆盖率工具(如 `pytest-cov`)所统计的, 仅仅是"哪些代码行在测试运行期间被 Python 解释器执行过"。它衡量的是**代码被踩过的痕迹**, 而不是**逻辑的正确性**。

看这个反例: 

```python
def divide(a, b):
    return a / b

# 这个测试可以让 divide 函数的覆盖率达到 100%
def test_divide():
    result = divide(10, 2)
    # 只是执行了这行, 但没有断言任何东西！
    # 覆盖率: 100%
    # 测试价值: 0%
```

`divide(10, 2)` 这行代码被执行了, 覆盖率报告上显示绿色。但 `divide(0, 0)` 会抛出 `ZeroDivisionError`、`divide(10, 0)` 同样如此——这些 bug 全部逃脱了。

**真正优秀的测试关注的是"极端边界值的断言质量":**

```python
import pytest

def test_divide_normal():
    assert divide(10, 2) == 5.0          # 正常路径

def test_divide_by_zero():
    with pytest.raises(ZeroDivisionError):  # 断言异常路径
        divide(1, 0)

def test_divide_float():
    assert abs(divide(1, 3) - 0.333) < 0.001  # 浮点精度边界
```

**覆盖率是起点, 不是终点。** 覆盖率 80% 但断言精准, 远优于覆盖率 100% 但断言空洞。

---

## 18.6 课后练习与参考答案

### 题目 1: 带有文件 I/O 的 pytest 实战

**要求**: 实现一个统计日志文件行数的函数 `count_log_lines(path)`。如果文件不存在则返回 `0`。使用 pytest 的内置 `tmp_path` fixture 进行测试, 确保不在磁盘上留下任何垃圾文件。

#### 参考答案

```python
# log_counter.py —— 被测业务模块
from pathlib import Path


def count_log_lines(path: str) -> int:
    """
    统计指定路径日志文件的行数。
    文件不存在时返回 0, 而非抛出异常(业务容错约定)。
    """
    p = Path(path)
    if not p.exists():
        return 0
    # 逐行读取, 统计非空行数(过滤文件末尾的空行)
    return sum(1 for line in p.read_text(encoding="utf-8").splitlines() if line)
```

```python
# test_log_counter.py —— 测试文件
from log_counter import count_log_lines


# tmp_path 是 pytest 内置 fixture, 它在系统临时目录中为每个测试函数
# 创建一个独立的临时目录, 测试结束后由 pytest 自动删除该目录及其中所有文件
# 无需手动创建或清理任何磁盘文件


def test_file_with_three_lines(tmp_path):
    # tmp_path 是 pathlib.Path 对象, 指向当前测试专属的临时目录
    log_file = tmp_path / "app.log"       # 在临时目录中构造文件路径(尚未创建)
    log_file.write_text("INFO start\nWARN retry\nERROR fail\n", encoding="utf-8")
    # 断言触发时机: 文件已写入磁盘, count_log_lines 读取并返回行数
    assert count_log_lines(str(log_file)) == 3


def test_empty_file(tmp_path):
    # 创建一个零字节文件, 验证函数处理空文件的边界行为
    empty_file = tmp_path / "empty.log"
    empty_file.write_text("", encoding="utf-8")
    assert count_log_lines(str(empty_file)) == 0


def test_nonexistent_file(tmp_path):
    # 文件根本不创建, 直接传入不存在的路径
    ghost_path = str(tmp_path / "ghost.log")
    # 验证业务容错约定: 文件不存在返回 0 而非抛出 FileNotFoundError
    assert count_log_lines(ghost_path) == 0


# 运行: pytest test_log_counter.py -v
# 预期输出:
# test_log_counter.py::test_file_with_three_lines  PASSED
# test_log_counter.py::test_empty_file             PASSED
# test_log_counter.py::test_nonexistent_file       PASSED
#
# 测试结束后, tmp_path 下的所有临时文件由 pytest 自动清理, 磁盘无残留。
```

---

### 题目 2: 第三方 API 路径拦截器

**要求**: 设计一个天气预报函数, 内部调用 `requests.get` 请求高德 API。使用 `unittest.mock.patch` 编写单元测试, 在不发生真实网络连接的前提下, 断言业务逻辑正确解析天气数据。

#### 参考答案

```python
# amap_weather.py —— 被测业务模块
import requests


# 高德天气 API 的真实返回结构(简化版)
# {"status": "1", "lives": [{"city": "北京", "weather": "晴朗", "temperature": "25"}]}
AMAP_API_URL = "https://restapi.amap.com/v3/weather/weatherInfo"


def get_city_weather(city_code: str, api_key: str) -> dict:
    """
    调用高德地图 API 查询城市实时天气。

    返回包含 weather(天气描述)和 temperature(温度)的字典。
    当 API 返回非成功状态时抛出 ValueError。
    """
    response = requests.get(
        AMAP_API_URL,
        params={"city": city_code, "key": api_key, "extensions": "base"},
        timeout=5,
    )
    data = response.json()

    # 高德 API 约定: status == "1" 表示请求成功
    if data.get("status") != "1":
        raise ValueError(f"API 返回错误: {data.get('info', 'unknown')}")

    live = data["lives"][0]
    return {"weather": live["weather"], "temperature": live["temperature"]}
```

```python
# test_amap_weather.py —— 测试文件
from unittest.mock import patch, MagicMock
import pytest
from amap_weather import get_city_weather


def test_sunny_weather():
    """验证: API 返回成功时, 业务函数正确解析天气数据。"""

    # patch 拦截路径为 amap_weather.requests.get
    # 因为 amap_weather.py 中执行了 import requests
    # requests 这个名字已被固化在 amap_weather 模块的命名空间里
    # 必须顺藤摸瓜拦截消费者命名空间, 而不是 requests.get 本身
    with patch("amap_weather.requests.get") as mock_get:
        # Step 1: 构造一个伪造的 Response 对象
        # MagicMock 自动支持属性访问和方法调用, 无需真实的 Response 类
        mock_response = MagicMock()

        # Step 2: 控制 response.json() 的返回值
        # 模拟高德 API 返回"晴朗"天气的完整响应结构
        mock_response.json.return_value = {
            "status": "1",
            "lives": [{"city": "110000", "weather": "晴朗", "temperature": "28"}],
        }

        # Step 3: 让被拦截的 requests.get 返回我们的伪造响应
        mock_get.return_value = mock_response

        # Step 4: 调用被测函数, 此时 requests.get 实际执行的是傀儡对象
        result = get_city_weather("110000", "fake_api_key")

        # 断言触发时机: get_city_weather 内部已完成 JSON 解析
        assert result["weather"] == "晴朗"
        assert result["temperature"] == "28"

        # 额外断言: 验证 requests.get 确实被调用, 且传入了正确的参数
        mock_get.assert_called_once()
        call_kwargs = mock_get.call_args.kwargs
        assert call_kwargs["params"]["city"] == "110000"


def test_api_error_raises_value_error():
    """验证: API 返回失败状态时, 业务函数抛出 ValueError。"""
    with patch("amap_weather.requests.get") as mock_get:
        mock_response = MagicMock()
        # 模拟高德 API 返回错误状态(如 key 无效)
        mock_response.json.return_value = {
            "status": "0",
            "info": "INVALID_USER_KEY",
        }
        mock_get.return_value = mock_response

        # 断言触发时机: pytest.raises 上下文管理器捕获业务层抛出的 ValueError
        with pytest.raises(ValueError, match="INVALID_USER_KEY"):
            get_city_weather("110000", "invalid_key")
    # with patch 块结束: amap_weather.requests.get 已自动恢复为真实函数
    # 整个测试过程中零真实网络请求, 零外部依赖


# 运行: pytest test_amap_weather.py -v
# 预期输出:
# test_amap_weather.py::test_sunny_weather             PASSED
# test_amap_weather.py::test_api_error_raises_value_error  PASSED
```

---

## 本章小结

| 知识点 | 核心要点 |
|---|---|
| 测试的本质 | 自动化测试是行为契约, 是重构的物理安全网 |
| `unittest` 生命周期 | `setUpClass` → `setUp` → 测试 → `tearDown` → `tearDownClass` |
| `pytest` fixture | `yield` 实现 Setup/Teardown 双阶段, 依赖注入自动管理 |
| fixture 作用域 | `function` 最安全, `session` 最高效, 按需选择 |
| `@pytest.mark.parametrize` | 一份代码覆盖多组边界条件, 消灭重复测试 |
| Mock 本质 | 运行时命名空间替换, 切断真实外部副作用 |
| Mock 路径原则 | 拦截消费者命名空间(`A.func`), 而非生产者命名空间(`B.func`) |
| Mock 安全管理 | 优先使用 `with patch(...)` 或 `pytest-mock` 的 `mocker`, 杜绝 patch 泄漏 |
| 覆盖率迷思 | 覆盖率是起点不是终点, 断言质量比覆盖数字更重要 |
