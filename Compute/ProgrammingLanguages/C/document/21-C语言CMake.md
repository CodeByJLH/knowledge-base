# CMake 从零到实战: 完整实践教程

------

## 1. 为什么你需要 CMake

假设你写了一个 C 程序, 只有一个文件 `main.c`。你打开终端, 输入: 

```bash
gcc main.c -o my_program
```

这完全没问题。但当你的项目变成 50 个 `.c` 文件、分散在多个目录里、还要链接第三方库、还要在 Windows 和 Linux 上都能编译时, 这一行命令就崩溃了。

手写编译命令有几个致命问题: 

- **命令极长且脆弱**: 加一个文件就要改命令, 改错了就编译失败
- **跨平台噩梦**: Windows 用 `cl.exe`, Linux 用 `gcc`, 路径分隔符都不同
- **依赖关系混乱**: 你不知道哪些文件依赖哪些文件, 每次全量编译浪费时间
- **没有结构**: 项目越大越乱, 没有人知道该如何构建它

CMake 解决的正是这个问题。它不是编译器, 它是一个**构建系统生成器**。你用 CMake 的语言描述你的项目结构和依赖关系, CMake 负责生成适合当前平台的构建文件(比如 Linux 上的 `Makefile`, Windows 上的 Visual Studio 工程), 然后再用那些构建文件去实际编译。

```
你写的 CMakeLists.txt
        ↓
      cmake(配置 + 生成)
        ↓
  Makefile / .sln / build.ninja ...
        ↓
   make / ninja / msbuild(实际编译)
        ↓
     可执行文件 / 库
```

CMake 与编译器的关系: CMake **调用**编译器, 它自己不编译任何东西。CMake 的工作是生成正确的指令, 告诉编译器该编译哪些文件、用什么参数、链接什么库。

------

## 2. 第一个 CMake 项目: Hello World

### 项目结构

从最小的例子开始。创建如下目录结构: 

```
hello/
├── CMakeLists.txt
└── main.c
```

### `main.c`

```c
// 这是我们的程序入口, 功能非常简单
#include <stdio.h>

int main(void) {
    printf("Hello, CMake!\n");
    return 0;
}
```

### `CMakeLists.txt`

```cmake
# cmake_minimum_required 是每个 CMakeLists.txt 的第一行，必须写
# 它告诉 CMake: 运行这个文件至少需要 3.15 版本的 CMake
# 如果用户的 CMake 版本低于这个，CMake 会报错并停止，保护你的构建脚本不在旧版本上出奇怪的问题
cmake_minimum_required(VERSION 3.15)

# project() 声明这是一个项目，给它起个名字叫 Hello
# 这个名字会用于生成的构建文件里，也可以被其他 CMake 脚本引用
# LANGUAGES C 告诉 CMake: 这个项目使用 C 语言（CMake 会去找 C 编译器）
project(Hello LANGUAGES C)

# add_executable 是最核心的命令之一
# 第一个参数 hello 是"目标"（target）的名字，这个名字你自己起
# 后面的 main.c 是构成这个可执行文件的源文件列表
# CMake 会生成指令: 用 C 编译器编译 main.c，链接成名为 hello 的可执行文件
add_executable(hello main.c)
```

### 构建过程: 三步走

CMake 的构建流程分为三个阶段, 理解这三步非常重要: 

**第一步: 配置(Configure)** CMake 读取你的 `CMakeLists.txt`, 理解项目结构, 检测系统环境(编译器在哪、库在哪), 把结果写入 `CMakeCache.txt`。

**第二步: 生成(Generate)** 根据配置结果, CMake 生成适合当前平台的构建文件(如 `Makefile`)。

**第三步: 构建(Build)** 调用底层构建工具(`make`、`ninja` 等)来实际编译代码。

### 为什么要用 `build/` 目录

**永远不要在源代码目录里直接运行 CMake。** 这是初学者最常犯的错误。

如果你在 `hello/` 目录里直接运行 `cmake .`, CMake 会把生成的 `Makefile`、`CMakeCache.txt`、各种临时文件全部扔进你的源代码目录, 和你的 `.c`、`.h` 文件混在一起。后果是: 

- `git status` 会显示几十个你不想追踪的文件
- 你搞不清哪些是你写的, 哪些是 CMake 生成的
- 清理项目变成噩梦

正确做法是**源外构建(out-of-source build)**: 在一个独立的 `build/` 目录里运行 CMake。

```bash
# 进入项目根目录
cd hello/

# 创建并进入 build 目录
mkdir build
cd build

# 运行 CMake 配置: .. 表示 CMakeLists.txt 在上一级目录
cmake ..

# 编译
cmake --build .
```

`cmake --build .` 是一种跨平台的构建命令, 等价于在 Linux 上运行 `make`, 在 Windows 上运行对应的构建工具。推荐使用这种写法, 而不是直接写 `make`。

### 期望输出

```
-- The C compiler identification is GNU 12.3.0
-- Detecting C compiler ABI info
-- Check for working C compiler: /usr/bin/gcc
-- Detecting C compiler ABI info - done
-- Configuring done
-- Build files have been written to: /path/to/hello/build
```

编译后运行: 

```bash
./hello        # Linux/macOS
hello.exe      # Windows
```

输出: 

```
Hello, CMake!
```

### `CMakeCache.txt` 是什么

配置完成后, `build/` 目录里会出现一个 `CMakeCache.txt` 文件。这是 CMake 的**缓存文件**, 存储了第一次配置时检测到的所有信息: 编译器路径、系统信息、你设置的选项等。

下次运行 `cmake ..`, CMake 不会重新检测所有东西, 而是读取缓存, 速度更快。

**缓存污染问题**: 如果你切换了编译器或修改了某些重要设置, 旧的缓存可能导致奇怪的构建错误。解决方法是删除整个 `build/` 目录重新开始: 

```bash
rm -rf build/
mkdir build && cd build
cmake ..
```

这是遇到莫名其妙的 CMake 错误时, 最有效的"重置"手段。

------

## 3. 变量、列表和控制流

### `set()` 与变量

CMake 有自己的变量系统。用 `set()` 定义变量, 用 `${}` 引用变量: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(VarDemo LANGUAGES C)

# set(变量名 值) 定义一个变量
# 变量名习惯上用大写, 但不是强制的
set(MY_SOURCE_FILE main.c)

# ${MY_SOURCE_FILE} 展开为变量的值, 也就是 main.c
# 这行等价于 add_executable(demo main.c)
add_executable(demo ${MY_SOURCE_FILE})
```

### 列表

CMake 的列表就是用**分号**分隔的字符串, 或者用多个参数表示: 

```cmake
# 方式一: 分号分隔的字符串
set(SOURCES "main.c;utils.c;math_ops.c")

# 方式二: 多个参数(更常见, 更易读)
set(SOURCES
    main.c        # 主文件
    utils.c       # 工具函数
    math_ops.c    # 数学操作
)

# 两种方式完全等价, 用 ${SOURCES} 引用时都展开为多个文件名
add_executable(demo ${SOURCES})
```

> `Note`: *`file(GLOB SOURCES "\*.c")` 看起来很方便, 能自动收集所有 `.c` 文件, 但强烈不推荐使用。原因是: 新增文件后, CMake 不会自动重新配置, 导致新文件被忽略, 产生难以追踪的构建问题。始终显式列出源文件。*

### `option()`: 用户可配置的开关

`option()` 定义一个布尔开关, 用户可以在构建时开启或关闭某个功能: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(OptDemo LANGUAGES C)

# option(变量名 "描述" 默认值)
# 默认值是 OFF(关闭), 用户可以用 -DENABLE_LOGGING=ON 来开启
option(ENABLE_LOGGING "Enable debug logging output" OFF)

add_executable(myapp main.c)

# if() 检查条件, 和大多数编程语言类似
if(ENABLE_LOGGING)
    # target_compile_definitions 给目标添加编译期宏定义
    # PRIVATE 表示这个定义只对 myapp 自己有效(后面会深入解释)
    target_compile_definitions(myapp PRIVATE ENABLE_LOGGING)
    message(STATUS "Logging is ENABLED")   # STATUS 级别的消息, 会显示在配置输出里
else()
    message(STATUS "Logging is DISABLED")
endif()
```

用法: 

```bash
# 默认构建(ENABLE_LOGGING=OFF)
cmake ..

# 开启日志的构建
cmake .. -DENABLE_LOGGING=ON
```

### `message()`: 调试输出

`message()` 是 CMake 里的"print", 用于输出信息: 

```cmake
message(STATUS "这是一条状态消息, 前面有 --")
message(WARNING "这是警告, 不会停止构建")
message(FATAL_ERROR "这是致命错误, CMake 会立即停止")
message("这条没有级别, 直接输出")
```

调试 CMake 脚本时, `message()` 是你最好的朋友: 

```cmake
set(MY_VAR "hello")
message(STATUS "MY_VAR 的值是: ${MY_VAR}")   # 输出: -- MY_VAR 的值是: hello
```

### `if()`、`foreach()` 控制流

```cmake
cmake_minimum_required(VERSION 3.15)
project(ControlDemo LANGUAGES C)

set(BUILD_TYPE "release")

# if / elseif / else / endif 结构
if(BUILD_TYPE STREQUAL "debug")
    # STREQUAL 是字符串相等比较
    message(STATUS "构建类型: 调试")
    set(COMPILE_FLAGS "-g -O0")      # 调试符号, 不优化
elseif(BUILD_TYPE STREQUAL "release")
    message(STATUS "构建类型: 发布")
    set(COMPILE_FLAGS "-O2")         # 开启优化
else()
    message(FATAL_ERROR "未知的构建类型: ${BUILD_TYPE}")
endif()

# foreach 遍历列表
set(MY_MODULES "net" "io" "ui" "db")

foreach(module IN LISTS MY_MODULES)
    # 每次迭代, module 变量持有当前元素
    message(STATUS "发现模块: ${module}")
endforeach()
```

### `function()` vs `macro()`

当你发现自己在 CMakeLists.txt 里重复写同样的逻辑时, 应该把它提取成函数或宏: 

```cmake
# function() 有自己独立的变量作用域
# 函数内部修改的变量不会影响调用者的变量
function(add_my_executable target_name source_file)
    # target_name 和 source_file 是形参, 调用时传入实际值
    add_executable(${target_name} ${source_file})

    # 给每个可执行目标统一设置编译选项
    target_compile_options(${target_name} PRIVATE -Wall -Wextra)

    message(STATUS "已创建目标: ${target_name}")
endfunction()

# macro() 类似函数, 但没有独立作用域
# 宏里的变量修改会直接影响调用者的作用域
# 建议优先使用 function, 除非你明确需要宏的作用域特性
macro(print_var var_name)
    message(STATUS "${var_name} = ${${var_name}}")
endmacro()

# 使用我们定义的函数
add_my_executable(app1 main1.c)
add_my_executable(app2 main2.c)

set(PROJECT_VERSION "1.0.0")
print_var(PROJECT_VERSION)   # 输出: -- PROJECT_VERSION = 1.0.0
```

**变量作用域规则**: 

| 类型                    | 作用域                     | 推荐场景             |
| ----------------------- | -------------------------- | -------------------- |
| `function()`            | 独立作用域, 内部变量不泄漏 | 绝大多数情况         |
| `macro()`               | 与调用者共享作用域         | 需要修改调用者变量时 |
| `set(... PARENT_SCOPE)` | 向父作用域写入变量         | 函数需要"返回值"时   |

------

## 4. 理解"目标": 现代 CMake 的核心哲学

这是整个 CMake 教程里最重要的一节。理解了目标(target), 你就理解了现代 CMake。

### 什么是目标

目标(target)是 CMake 对"构建产物"的抽象。每个 `add_executable()` 或 `add_library()` 都创建一个目标。目标不只是"一个文件名", 它是一个**携带了完整构建信息的对象**, 包含: 

- 它的源文件是什么
- 编译它需要哪些头文件路径
- 编译它需要哪些编译选项
- 它依赖哪些其他目标或库
- 这些信息哪些需要传递给使用它的人

### 为什么目标是核心

老式 CMake(2.x 时代)的写法是这样的: 

```cmake
# ❌ 旧式写法: 全局设置, 污染整个构建
include_directories(/usr/include/mylib)   # 给所有目标都加上这个头文件路径
link_directories(/usr/lib)               # 全局链接目录
add_definitions(-DSOME_MACRO)            # 给所有目标都加上这个宏

add_executable(app main.c)
add_executable(tests test.c)             # tests 也被迫拥有了上面的所有设置
```

这种写法的问题是: 所有设置都是全局的, 互相污染, 项目一大就失控。

现代 CMake(3.x)的核心理念是: **描述目标之间的关系, 而不是写全局命令**。

```cmake
# ✅ 现代写法: 每个目标管理自己的信息
add_executable(app main.c)
target_include_directories(app PRIVATE include/)   # 只对 app 有效
target_compile_options(app PRIVATE -Wall)          # 只对 app 有效

add_executable(tests test.c)
# tests 不受 app 的设置影响
```

现代 CMake 的核心思维方式: **我有一个目标, 它需要什么, 它提供什么, 它和谁有关系。**

------

## 5. 库: 静态库与共享库

当你的代码可以被多个程序复用, 或者你想组织成模块时, 就需要创建库(library)。

### 什么是静态库和共享库

**静态库(static library)**: 编译时被完整地复制进可执行文件。产物是 `.a`(Linux)或 `.lib`(Windows)文件。优点: 发布可执行文件时不需要附带库文件；缺点: 多个程序使用同一个库时, 内存里会有多份副本。

**共享库(shared library)**: 运行时被操作系统加载, 多个程序共享同一份。产物是 `.so`(Linux)或 `.dll`(Windows)。优点: 节省内存, 库更新后程序不需要重新编译；缺点: 分发程序时必须带上库文件。

### 实践: 提取静态库

项目需求: 写一个数学工具库, 供主程序使用。

目录结构: 

```
math_project/
├── CMakeLists.txt
├── main.c
├── mathlib/
│   ├── mathlib.h
│   └── mathlib.c
```

`mathlib/mathlib.h`: 

```c
// 数学工具库的头文件, 声明对外提供的函数接口
#ifndef MATHLIB_H
#define MATHLIB_H

// 计算两个整数的和
int add(int a, int b);

// 计算两个整数的差
int subtract(int a, int b);

// 计算整数的阶乘(n >= 0)
long long factorial(int n);

#endif // MATHLIB_H
```

`mathlib/mathlib.c`: 

```c
// 数学工具库的实现文件
#include "mathlib.h"

// 加法实现
int add(int a, int b) {
    return a + b;
}

// 减法实现
int subtract(int a, int b) {
    return a - b;
}

// 阶乘实现, 使用递归
long long factorial(int n) {
    if (n <= 1) return 1;        // 边界条件: 0! = 1! = 1
    return n * factorial(n - 1); // 递归: n! = n * (n-1)!
}
```

`main.c`: 

```c
// 主程序, 使用数学工具库
#include <stdio.h>
#include "mathlib.h"   // 引入库的头文件

int main(void) {
    printf("3 + 4 = %d\n", add(3, 4));
    printf("10 - 3 = %d\n", subtract(10, 3));
    printf("5! = %lld\n", factorial(5));
    return 0;
}
```

`CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(MathProject LANGUAGES C)

# add_library 创建一个库目标
# 第一个参数 mathlib 是目标名
# STATIC 表示创建静态库(.a / .lib)
# 如果写 SHARED, 就是共享库(.so / .dll)
add_library(mathlib STATIC
    mathlib/mathlib.c   # 库的源文件
)

# target_include_directories 告诉 CMake: 编译 mathlib 时, 在哪里找头文件
# mathlib 是目标名
# PUBLIC 是关键字, 意思见下面的深入解释
# ${CMAKE_CURRENT_SOURCE_DIR}/mathlib 是头文件所在目录
# CMAKE_CURRENT_SOURCE_DIR 是内置变量, 代表当前 CMakeLists.txt 所在目录
target_include_directories(mathlib PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/mathlib
)

# add_executable 创建可执行文件目标
add_executable(calc main.c)

# target_link_libraries 建立目标之间的依赖关系
# 意思是: calc 这个可执行文件需要链接 mathlib 这个库
# PRIVATE 表示这个链接关系只在 calc 内部有效(见下面解释)
target_link_libraries(calc PRIVATE mathlib)
```

构建: 

```bash
mkdir build && cd build
cmake ..
cmake --build .
./calc
```

输出: 

```
3 + 4 = 7
10 - 3 = 7
5! = 120
```

------

## 6. PUBLIC / PRIVATE / INTERFACE 深度解析

这是 CMake 里最容易让初学者困惑的概念, 但也是最重要的概念。理解了它, 你就掌握了现代 CMake 的精髓。

### 核心问题

当你写 `target_include_directories(mathlib PUBLIC include/)` 时, 这个 `PUBLIC` 意味着什么？

要理解这个, 需要先理解**依赖传播**的问题。

假设你有三个目标: 

```
app  →  依赖  →  mathlib  →  依赖  →  algebra(底层代数库)
```

当 `app` 链接 `mathlib` 时, `app` 的 `.c` 文件里写了 `#include "mathlib.h"`, 编译器需要找到这个头文件。这没问题, 你已经通过 `target_include_directories(mathlib ...)` 指定了。

但如果 `mathlib.h` 里写了 `#include "algebra.h"`, 那么编译 `app` 时, 编译器也需要找到 `algebra.h`。这个头文件的路径, 是在 `algebra` 目标上设置的, 需要**传播**到 `app` 才能使用。

这就是 `PUBLIC` / `PRIVATE` / `INTERFACE` 要解决的问题。

### 三个关键字的含义

对于 `target_include_directories(T KEYWORD dir)`、`target_link_libraries(T KEYWORD lib)`、`target_compile_definitions(T KEYWORD DEF)` 这类命令: 

| 关键字      | 对目标 T 自身有效？ | 传播给依赖 T 的目标？ | 使用场景                                 |
| ----------- | ------------------- | --------------------- | ---------------------------------------- |
| `PRIVATE`   | ✅ 有效              | ❌ 不传播              | 这个信息只是实现细节, 外部不需要知道     |
| `PUBLIC`    | ✅ 有效              | ✅ 传播                | 这个信息既是实现需要的, 也需要暴露给外部 |
| `INTERFACE` | ❌ 不对自身有效      | ✅ 传播                | 只对外部有意义, 自身不需要               |

### 直觉化理解

用一个真实的工程比喻: 

你是 **mathlib 库的作者**。你的库的头文件在 `include/mathlib/` 目录下。

- `mathlib.c` 需要包含这个头文件路径来编译 → **mathlib 自己需要**
- 用户写 `#include <mathlib/mathlib.h>` 也需要这个路径 → **调用者也需要**
- 所以, 应该用 `PUBLIC`

但你的库内部用了一个私有的调试工具 `debug_utils.h`, 放在 `src/internal/` 下: 

- `mathlib.c` 编译时需要这个路径 → **mathlib 自己需要**
- 但你不想让用户知道这个内部路径(实现细节应该隐藏)→ **调用者不需要**
- 所以, 应该用 `PRIVATE`

如果你在写一个**纯头文件库(header-only library)**, 库本身没有 `.c` 文件, 所以编译库本身时不需要头文件路径, 但使用这个库的人需要: 

- 库本身不需要编译(没有 `.c` 文件)→ **自身不需要**
- 使用者需要头文件路径 → **调用者需要**
- 所以, 应该用 `INTERFACE`

### 实战示例: 依赖传播

```
my_app  →  logger  →  fmt_lib(格式化库, 纯头文件)
```

目录结构: 

```
propagation_demo/
├── CMakeLists.txt
├── main.c
├── logger/
│   ├── logger.h
│   ├── logger.c
│   └── logger_internal.h    ← 内部头文件, 外部不应知道
└── fmt_lib/
    └── fmt.h                ← 纯头文件格式化库
```

`CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(PropDemo LANGUAGES C)

# ─── 纯头文件库 fmt_lib ───
# INTERFACE 库: 没有源文件, 只有头文件
# 使用 INTERFACE 关键字创建的库, 不会生成实际的 .a 文件
# 它只是一个"信息载体", 记录了"使用这个库需要什么"
add_library(fmt_lib INTERFACE)

# INTERFACE: fmt_lib 自身不需要编译(没有 .c), 
# 但所有链接了 fmt_lib 的目标都需要这个头文件路径
target_include_directories(fmt_lib INTERFACE
    ${CMAKE_CURRENT_SOURCE_DIR}/fmt_lib
)

# ─── logger 库 ───
add_library(logger STATIC
    logger/logger.c
)

# PUBLIC: logger.h 是公开接口, logger.c 需要它, logger 的使用者也需要它
# 所以用 PUBLIC, 这个路径会传播给所有链接 logger 的目标
target_include_directories(logger PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/logger
)

# PRIVATE: logger_internal.h 是实现细节, 只有 logger.c 自己需要
# 不应该暴露给 logger 的使用者
# 假设有另一个内部目录 logger/internal/
# target_include_directories(logger PRIVATE logger/internal)

# PUBLIC: logger 依赖 fmt_lib, 而且 logger.h 里也用到了 fmt_lib 的类型
# 所以 fmt_lib 需要传播给 logger 的使用者(比如 my_app)
target_link_libraries(logger PUBLIC fmt_lib)

# ─── 主程序 ───
add_executable(my_app main.c)

# PRIVATE: my_app 链接 logger, 但这只是 my_app 的内部实现
# 不需要向外传播(my_app 不是库, 没有"外部")
# 注意: 因为 logger 用 PUBLIC 链接了 fmt_lib, 
# my_app 会自动获得 fmt_lib 的头文件路径, 无需手动添加！
target_link_libraries(my_app PRIVATE logger)
```

这就是依赖传播的价值: 你不需要手动为每个目标设置所有依赖, 只需要正确描述直接依赖, CMake 会自动传播必要的信息。

------

## 7. 多目录项目: 真实项目的组织方式

真实项目不会把所有文件堆在一个目录里。标准的项目结构如下: 

```
my_project/
├── CMakeLists.txt          ← 根 CMakeLists, 统筹全局
├── src/                    ← 主程序源代码
│   ├── CMakeLists.txt
│   └── main.c
├── lib/                    ← 自己写的库
│   ├── CMakeLists.txt
│   ├── include/
│   │   └── mylib/
│   │       └── mylib.h
│   └── src/
│       └── mylib.c
├── tests/                  ← 测试代码
│   ├── CMakeLists.txt
│   └── test_mylib.c
├── cmake/                  ← 自定义 CMake 模块
│   └── MyHelpers.cmake
└── build/                  ← 构建输出(不进入版本控制)
```

### `add_subdirectory()`

`add_subdirectory()` 是多目录项目的关键命令。它告诉 CMake: 去那个子目录, 读取那里的 `CMakeLists.txt`, 并把那里定义的目标纳入当前构建系统。

根 `CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(MyProject LANGUAGES C VERSION 1.0.0)

# 先添加库子目录(因为 src 依赖 lib, 要先定义 lib 的目标)
# add_subdirectory 会立即执行 lib/CMakeLists.txt
add_subdirectory(lib)

# 再添加主程序子目录
add_subdirectory(src)

# 最后添加测试(通常放最后)
add_subdirectory(tests)
```

`lib/CMakeLists.txt`: 

```cmake
# 这个文件只负责定义 lib 目录下的目标
# 不需要再写 cmake_minimum_required, 根目录已经设置了

# 创建库目标
add_library(mylib STATIC
    src/mylib.c   # 相对于本文件所在目录的路径
)

# 设置头文件路径
# PUBLIC: 让使用 mylib 的目标也能找到这个头文件目录
target_include_directories(mylib PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
)
```

`lib/include/mylib/mylib.h`: 

```c
// 库的公开头文件, 放在有库名的子目录里是良好实践
// 这样用户 #include <mylib/mylib.h>, 路径清晰, 不容易和其他库冲突
#ifndef MYLIB_MYLIB_H
#define MYLIB_MYLIB_H

// 字符串转大写(原地修改)
void str_to_upper(char *str);

// 字符串反转(原地修改)
void str_reverse(char *str);

#endif
```

`lib/src/mylib.c`: 

```c
#include "mylib/mylib.h"  // 使用完整的包含路径
#include <ctype.h>        // toupper()
#include <string.h>       // strlen()

void str_to_upper(char *str) {
    // 遍历字符串中的每个字符, 转换为大写
    for (int i = 0; str[i] != '\0'; i++) {
        str[i] = toupper((unsigned char)str[i]);
    }
}

void str_reverse(char *str) {
    int len = strlen(str);
    // 双指针法: 头尾指针向中间靠拢, 交换字符
    for (int i = 0, j = len - 1; i < j; i++, j--) {
        char tmp = str[i];
        str[i] = str[j];
        str[j] = tmp;
    }
}
```

`src/CMakeLists.txt`: 

```cmake
# 创建主程序目标
add_executable(myapp main.c)

# 链接 mylib
# mylib 在 lib/CMakeLists.txt 里定义, 因为根目录先用 add_subdirectory(lib) 加载了它
# 所以这里可以直接引用 mylib 这个目标名
# 由于 mylib 用 PUBLIC 设置了头文件路径, myapp 会自动继承, 不需要单独设置
target_link_libraries(myapp PRIVATE mylib)
```

`src/main.c`: 

```c
#include <stdio.h>
#include "mylib/mylib.h"   // 路径是 include/mylib/mylib.h, 但包含路径指向 include/

int main(void) {
    char s1[] = "hello, world";
    char s2[] = "cmake";

    str_to_upper(s1);
    printf("转大写: %s\n", s1);   // 输出: HELLO, WORLD

    str_reverse(s2);
    printf("反转: %s\n", s2);     // 输出: ekami

    return 0;
}
```

构建: 

```bash
# 在项目根目录
mkdir build && cd build
cmake ..
cmake --build .
./src/myapp      # Linux: 可执行文件在子目录里
```

------

## 8. 自定义模块与 `include()`

当你的 CMake 逻辑变得复杂时, 可以把通用逻辑提取到 `.cmake` 文件里, 再用 `include()` 引入。

### 创建自定义模块

`cmake/CompilerWarnings.cmake`: 

```cmake
# 这个模块提供一个函数, 用于给目标设置严格的编译警告
# 对不同编译器使用不同的警告标志

function(enable_strict_warnings target)
    # CMAKE_C_COMPILER_ID 是内置变量, 存储编译器类型
    # 常见值: GNU (GCC), Clang, MSVC, AppleClang
    if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
        # GCC 和 Clang 使用相同的警告标志风格
        target_compile_options(${target} PRIVATE
            -Wall        # 开启大多数常见警告
            -Wextra      # 开启额外警告
            -Wpedantic   # 严格遵守 C 标准
            -Werror      # 把所有警告当作错误(强迫修复所有警告)
        )
    elseif(CMAKE_C_COMPILER_ID STREQUAL "MSVC")
        # MSVC 使用不同的标志风格
        target_compile_options(${target} PRIVATE
            /W4          # 警告级别 4(最高级别的实用级别)
            /WX          # 把警告当错误
        )
    else()
        message(WARNING "未知编译器 ${CMAKE_C_COMPILER_ID}, 跳过严格警告设置")
    endif()
endfunction()
```

在根 `CMakeLists.txt` 中使用: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(MyProject LANGUAGES C)

# CMAKE_MODULE_PATH 告诉 CMake 在哪里寻找自定义模块
# 把项目的 cmake/ 目录加入搜索路径
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")

# include() 加载并执行指定的 .cmake 文件
# CMake 会在 CMAKE_MODULE_PATH 里搜索 CompilerWarnings.cmake
include(CompilerWarnings)

add_subdirectory(lib)
add_subdirectory(src)

# 在 src/CMakeLists.txt 里, 可以这样使用: 
# enable_strict_warnings(myapp)
```

------

## 9. 使用第三方库: `find_package()`

真实项目几乎都会用到第三方库, 比如 zlib(压缩)、OpenSSL(加密)、SQLite(数据库)。`find_package()` 是 CMake 寻找这些库的标准方式。

### `find_package()` 的工作原理

`find_package(SomeLib)` 会在系统预定义的路径里搜索 `SomeLibConfig.cmake` 或 `FindSomeLib.cmake` 文件。找到后, 执行该文件, 该文件会设置一系列变量或创建导入目标(imported target), 告诉你这个库在哪、头文件在哪。

```cmake
cmake_minimum_required(VERSION 3.15)
project(ZlibDemo LANGUAGES C)

# REQUIRED 表示: 如果找不到这个库, CMake 立即报错停止
# 不加 REQUIRED 时, 找不到也不报错, 你需要自己用 if(ZLIB_FOUND) 检查
find_package(ZLIB REQUIRED)

add_executable(compress_demo main.c)

# 现代 CMake 里, find_package 成功后通常会创建一个"导入目标"
# 比如 ZLIB::ZLIB, 直接链接这个目标即可
# 它会自动设置好头文件路径和链接参数, 无需手动处理
target_link_libraries(compress_demo PRIVATE ZLIB::ZLIB)
```

`main.c`(使用 zlib 压缩): 

```c
#include <stdio.h>
#include <string.h>
#include <zlib.h>    // zlib 的头文件

int main(void) {
    // 要压缩的原始数据
    const char *original = "Hello, CMake and zlib! This is a compression test.";
    uLong orig_len = strlen(original) + 1;

    // 为压缩结果分配足够大的缓冲区
    uLong compressed_len = compressBound(orig_len);
    Bytef compressed_data[1024];

    // 执行压缩
    int result = compress(compressed_data, &compressed_len,
                          (const Bytef *)original, orig_len);

    if (result == Z_OK) {
        printf("原始大小: %lu 字节\n", orig_len);
        printf("压缩后大小: %lu 字节\n", compressed_len);
        printf("压缩率: %.1f%%\n", (1.0 - (double)compressed_len / orig_len) * 100);
    } else {
        printf("压缩失败, 错误码: %d\n", result);
    }

    return 0;
}
```

### 常见的第三方库和对应的 `find_package` 名称

| 库      | `find_package` 名称 | 导入目标                          |
| ------- | ------------------- | --------------------------------- |
| zlib    | `ZLIB`              | `ZLIB::ZLIB`                      |
| OpenSSL | `OpenSSL`           | `OpenSSL::SSL`, `OpenSSL::Crypto` |
| SQLite3 | `SQLite3`           | `SQLite::SQLite3`                 |
| Threads | `Threads`           | `Threads::Threads`                |
| CURL    | `CURL`              | `CURL::libcurl`                   |

### 处理找不到库的情况

```cmake
# 不加 REQUIRED, 改为手动检查
find_package(OpenSSL)

if(OpenSSL_FOUND)
    message(STATUS "找到 OpenSSL ${OPENSSL_VERSION}")
    target_link_libraries(myapp PRIVATE OpenSSL::SSL)
    target_compile_definitions(myapp PRIVATE HAVE_OPENSSL)
else()
    message(STATUS "未找到 OpenSSL, 将构建不含加密功能的版本")
endif()
```

------

## 10. `configure_file()`: 生成配置头文件

项目经常需要把版本号、编译时选项等信息嵌入到 C 代码里。手动维护这些信息容易出错(改了 CMake 忘改 C 头文件)。`configure_file()` 可以自动从 CMake 变量生成 C 头文件。

项目结构: 

```
config_demo/
├── CMakeLists.txt
├── config.h.in      ← 模板文件
└── main.c
```

`config.h.in`(模板文件): 

```c
// 这是一个模板文件, CMake 会把 @变量名@ 替换为实际值
// 生成的文件叫 config.h, 不要手动编辑生成的文件

// 项目版本号, 来自 CMakeLists.txt 中 project() 的 VERSION 参数
#define PROJECT_VERSION_MAJOR @PROJECT_VERSION_MAJOR@
#define PROJECT_VERSION_MINOR @PROJECT_VERSION_MINOR@
#define PROJECT_VERSION_PATCH @PROJECT_VERSION_PATCH@
#define PROJECT_VERSION "@PROJECT_VERSION@"

// 编译平台检测结果
// #cmakedefine 的特殊语法: 如果 CMake 变量为真, 生成 #define；否则生成 /* #undef */
#cmakedefine HAVE_OPENSSL
#cmakedefine ENABLE_LOGGING

// 构建类型
#define BUILD_TYPE "@CMAKE_BUILD_TYPE@"
```

`CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)

# project() 的 VERSION 参数自动设置
# PROJECT_VERSION_MAJOR=1, PROJECT_VERSION_MINOR=2, PROJECT_VERSION_PATCH=3
# PROJECT_VERSION="1.2.3"
project(ConfigDemo VERSION 1.2.3 LANGUAGES C)

option(ENABLE_LOGGING "Enable logging" ON)

find_package(OpenSSL QUIET)   # QUIET: 找不到时不输出警告
if(OpenSSL_FOUND)
    set(HAVE_OPENSSL TRUE)    # 给 configure_file 使用
endif()

# configure_file(输入模板, 输出文件)
# CMake 会读取 config.h.in, 把所有 @变量名@ 替换为变量值
# 生成的 config.h 放在 ${CMAKE_CURRENT_BINARY_DIR}(即 build/ 目录对应的子目录)
configure_file(
    config.h.in                              # 模板路径(相对于当前 CMakeLists.txt)
    ${CMAKE_CURRENT_BINARY_DIR}/config.h     # 输出路径(在 build/ 里)
)

add_executable(myapp main.c)

# 让编译器能找到生成的 config.h(它在 build/ 目录里, 不在源代码目录)
target_include_directories(myapp PRIVATE
    ${CMAKE_CURRENT_BINARY_DIR}   # 这里包含了生成的 config.h
)
```

`main.c`: 

```c
#include <stdio.h>
#include "config.h"   // 引入生成的配置头文件

int main(void) {
    // 使用配置文件里的宏
    printf("版本: %s\n", PROJECT_VERSION);
    printf("主版本号: %d\n", PROJECT_VERSION_MAJOR);

#ifdef ENABLE_LOGGING
    printf("日志功能: 已启用\n");
#else
    printf("日志功能: 已禁用\n");
#endif

#ifdef HAVE_OPENSSL
    printf("OpenSSL: 已链接\n");
#else
    printf("OpenSSL: 未找到\n");
#endif

    printf("构建类型: %s\n", BUILD_TYPE);
    return 0;
}
```

构建并运行: 

```bash
mkdir build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
cmake --build .
./myapp
```

输出(示例): 

```
版本: 1.2.3
主版本号: 1
日志功能: 已启用
OpenSSL: 未找到
构建类型: Release
```

------

## 11. 跨平台处理

CMake 的强大之处在于写一份 `CMakeLists.txt`, 在各平台生成正确的构建文件。

### 平台检测

```cmake
cmake_minimum_required(VERSION 3.15)
project(CrossPlatform LANGUAGES C)

add_executable(sysinfo main.c)

# CMake 内置变量用于平台检测
if(WIN32)
    # WIN32 在所有 Windows 平台上为真(包括 64 位)
    message(STATUS "目标平台: Windows")
    target_compile_definitions(sysinfo PRIVATE PLATFORM_WINDOWS)
    # Windows 特有: 链接 Windows 套接字库
    target_link_libraries(sysinfo PRIVATE ws2_32)

elseif(APPLE)
    # APPLE 在 macOS 和 iOS 上为真
    message(STATUS "目标平台: macOS/Apple")
    target_compile_definitions(sysinfo PRIVATE PLATFORM_APPLE)

elseif(UNIX)
    # UNIX 在所有 Unix-like 系统(Linux, macOS, BSD 等)上为真
    # 注意: APPLE 也是 UNIX, 所以 Apple 的检测要放在 UNIX 之前
    message(STATUS "目标平台: Linux/Unix")
    target_compile_definitions(sysinfo PRIVATE PLATFORM_LINUX)
    # Linux 上, 线程库需要显式链接
    find_package(Threads REQUIRED)
    target_link_libraries(sysinfo PRIVATE Threads::Threads)
endif()
```

`main.c`(跨平台的平台信息输出): 

```c
#include <stdio.h>

int main(void) {
#if defined(PLATFORM_WINDOWS)
    printf("运行在 Windows 上\n");
#elif defined(PLATFORM_APPLE)
    printf("运行在 macOS 上\n");
#elif defined(PLATFORM_LINUX)
    printf("运行在 Linux 上\n");
#else
    printf("未知平台\n");
#endif
    return 0;
}
```

### 常用跨平台模式

```cmake
# 处理路径分隔符差异(CMake 内部统一用 /, 不要用 \)
set(DATA_DIR "${CMAKE_INSTALL_PREFIX}/share/myapp")

# 处理可执行文件后缀差异
# Windows 上 add_executable 自动加 .exe, 不需要手动处理
# 但如果你要手动构造路径, 可以用 CMAKE_EXECUTABLE_SUFFIX 变量

# 处理共享库后缀差异(.so vs .dll vs .dylib)
# add_library(SHARED) 会自动使用正确的后缀

# 检测 64 位 vs 32 位
if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(STATUS "64 位构建")
else()
    message(STATUS "32 位构建")
endif()
```

------

## 12. 自定义命令与代码生成

有时候构建过程中需要运行脚本生成代码(比如从协议描述文件生成 C 代码)。`add_custom_command()` 和 `add_custom_target()` 用于此目的。

```cmake
cmake_minimum_required(VERSION 3.15)
project(CodeGen LANGUAGES C)

# add_custom_command: 定义一条自定义构建命令
# OUTPUT: 这条命令会生成的文件, CMake 用它来判断是否需要重新运行
# COMMAND: 实际运行的命令
# DEPENDS: 这条命令依赖的文件, 这些文件变化时, 命令会重新运行
# COMMENT: 构建时显示的提示信息
add_custom_command(
    OUTPUT  ${CMAKE_CURRENT_BINARY_DIR}/generated_table.c   # 生成的源文件
    COMMAND python3
            ${CMAKE_CURRENT_SOURCE_DIR}/gen_table.py        # 运行这个 Python 脚本
            ${CMAKE_CURRENT_BINARY_DIR}/generated_table.c   # 把输出路径传给脚本
    DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/gen_table.py        # 脚本变化时重新生成
    COMMENT "正在生成查找表..."
)

# add_custom_target: 创建一个代表"运行某件事"的目标
# ALL 表示: 默认构建(cmake --build .)时也会执行这个目标
# DEPENDS 告诉 CMake: 这个目标依赖上面 custom_command 的输出
add_custom_target(generate_code ALL
    DEPENDS ${CMAKE_CURRENT_BINARY_DIR}/generated_table.c
)

add_executable(myapp
    main.c
    ${CMAKE_CURRENT_BINARY_DIR}/generated_table.c   # 把生成的文件加入编译
)

# 确保代码生成步骤在编译 myapp 之前完成
add_dependencies(myapp generate_code)
```

------

## 13. 测试: `enable_testing()`、`add_test()`、CTest

自动化测试是专业项目不可缺少的部分。CMake 通过 CTest 工具管理测试。

### 完整测试示例

项目结构: 

```
tested_project/
├── CMakeLists.txt
├── lib/
│   ├── CMakeLists.txt
│   ├── include/strlib/strlib.h
│   └── src/strlib.c
└── tests/
    ├── CMakeLists.txt
    └── test_strlib.c
```

根 `CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(TestedProject LANGUAGES C)

# enable_testing() 必须在根 CMakeLists.txt 里调用
# 它会创建一个名为 test 的构建目标, 并激活 CTest 功能
# 如果在子目录里调用, ctest 可能找不到测试
enable_testing()

add_subdirectory(lib)
add_subdirectory(tests)
```

`lib/CMakeLists.txt`: 

```cmake
add_library(strlib STATIC src/strlib.c)
target_include_directories(strlib PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
)
```

`lib/include/strlib/strlib.h`: 

```c
#ifndef STRLIB_STRLIB_H
#define STRLIB_STRLIB_H

#include <stddef.h>   // size_t

// 统计字符串中某个字符出现的次数
int count_char(const char *str, char c);

// 检查字符串是否是回文(正反读一样)
// 返回 1 表示是回文, 0 表示不是
int is_palindrome(const char *str);

// 安全的字符串复制(总是以 '\0' 结尾)
// 返回复制的字符数(不含终止符)
size_t safe_strcpy(char *dst, const char *src, size_t dst_size);

#endif
```

`lib/src/strlib.c`: 

```c
#include "strlib/strlib.h"
#include <string.h>
#include <ctype.h>

int count_char(const char *str, char c) {
    int count = 0;
    // 遍历字符串, 统计目标字符出现次数
    for (int i = 0; str[i] != '\0'; i++) {
        if (str[i] == c) count++;
    }
    return count;
}

int is_palindrome(const char *str) {
    int len = strlen(str);
    // 双指针: 头尾向中间靠拢比较
    for (int i = 0, j = len - 1; i < j; i++, j--) {
        // 忽略大小写的比较
        if (tolower((unsigned char)str[i]) != tolower((unsigned char)str[j])) {
            return 0;   // 发现不匹配, 不是回文
        }
    }
    return 1;   // 所有字符都匹配, 是回文
}

size_t safe_strcpy(char *dst, const char *src, size_t dst_size) {
    if (dst_size == 0) return 0;
    size_t i;
    // 复制字符, 但不超过 dst_size-1 个(留一个位置给终止符)
    for (i = 0; i < dst_size - 1 && src[i] != '\0'; i++) {
        dst[i] = src[i];
    }
    dst[i] = '\0';   // 确保终止符
    return i;        // 返回实际复制的字符数
}
```

`tests/test_strlib.c`: 

```c
// 简单的测试框架: 用断言来验证函数行为
// 如果断言失败, 程序以非零退出码退出
// CTest 通过检测退出码来判断测试是否通过
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "strlib/strlib.h"

// 测试宏: 如果条件为假, 打印错误信息并退出
#define ASSERT(condition, message)          \
    do {                                    \
        if (!(condition)) {                 \
            fprintf(stderr, "测试失败 [%s:%d]: %s\n", \
                    __FILE__, __LINE__, message);     \
            exit(1);  /* 非零退出 = 测试失败 */      \
        } else {                            \
            printf("✓ %s\n", message);      \
        }                                   \
    } while(0)

void test_count_char(void) {
    printf("\n--- 测试 count_char ---\n");
    ASSERT(count_char("hello", 'l') == 2, "hello 中有 2 个 l");
    ASSERT(count_char("hello", 'z') == 0, "hello 中没有 z");
    ASSERT(count_char("", 'a')     == 0, "空字符串中没有任何字符");
    ASSERT(count_char("aaa", 'a') == 3, "aaa 中有 3 个 a");
}

void test_is_palindrome(void) {
    printf("\n--- 测试 is_palindrome ---\n");
    ASSERT(is_palindrome("racecar") == 1, "racecar 是回文");
    ASSERT(is_palindrome("hello")   == 0, "hello 不是回文");
    ASSERT(is_palindrome("A")       == 1, "单字符是回文");
    ASSERT(is_palindrome("")        == 1, "空字符串是回文");
    ASSERT(is_palindrome("Madam")   == 1, "Madam 忽略大小写是回文");
}

void test_safe_strcpy(void) {
    printf("\n--- 测试 safe_strcpy ---\n");
    char dst[10];

    // 正常复制
    size_t n = safe_strcpy(dst, "hello", sizeof(dst));
    ASSERT(strcmp(dst, "hello") == 0, "正常复制 hello");
    ASSERT(n == 5,                    "复制了 5 个字符");

    // 截断: 目标缓冲区比源字符串小
    n = safe_strcpy(dst, "hello, world!", sizeof(dst));
    ASSERT(dst[9] == '\0',  "截断后最后一位是终止符");
    ASSERT(strlen(dst) < 10, "截断后长度小于缓冲区大小");
    printf("✓ 截断测试: '%s' (长度 %zu)\n", dst, strlen(dst));
}

int main(void) {
    printf("开始运行 strlib 测试套件...\n");

    test_count_char();
    test_is_palindrome();
    test_safe_strcpy();

    printf("\n所有测试通过！\n");
    return 0;   // 返回 0 = CTest 认为测试通过
}
```

`tests/CMakeLists.txt`: 

```cmake
# 创建测试可执行文件
add_executable(test_strlib test_strlib.c)

# 测试程序也需要链接被测试的库
target_link_libraries(test_strlib PRIVATE strlib)

# add_test 向 CTest 注册一个测试
# NAME: 测试的名字(在 ctest 输出中显示)
# COMMAND: 运行哪个程序来执行测试
# CTest 会运行这个命令, 检查退出码: 0 = 通过, 非 0 = 失败
add_test(NAME StringLibTests COMMAND test_strlib)

# 可以注册多个测试, 每个对应不同的测试程序或测试参数
# add_test(NAME AnotherTest COMMAND another_test_program --flag)
```

### 运行测试

```bash
mkdir build && cd build
cmake ..
cmake --build .

# 运行所有测试
ctest

# 详细输出(显示每个测试的完整输出)
ctest --verbose

# 只运行名字匹配 "String" 的测试
ctest -R String

# 并行运行测试(4 个线程)
ctest -j4
```

CTest 输出示例: 

```
Test project /path/to/tested_project/build
    Start 1: StringLibTests
1/1 Test #1: StringLibTests ...............   Passed    0.01 sec

100% tests passed, 0 tests failed out of 1

Total Test time (real) =   0.01 sec
```

------

## 14. 安装与导出: 让别人能用你的库

写完一个库之后, 你可能希望: 

1. 把它安装到系统里(`/usr/local/`)
2. 让其他 CMake 项目通过 `find_package()` 找到它

这需要 `install()` 命令和导出(export)机制。

### 基本安装

```cmake
cmake_minimum_required(VERSION 3.15)
project(MyLib VERSION 1.0.0 LANGUAGES C)

# include(GNUInstallDirs) 提供标准的安装目录变量
# CMAKE_INSTALL_LIBDIR   → lib/ 或 lib64/
# CMAKE_INSTALL_INCLUDEDIR → include/
# CMAKE_INSTALL_BINDIR   → bin/
# 使用这些变量而不是硬编码路径, 确保跨平台正确
include(GNUInstallDirs)

add_library(mylib STATIC src/mylib.c)
target_include_directories(mylib
    PUBLIC
        # 构建时的头文件路径(在源代码目录)
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
        # 安装后的头文件路径(被 find_package 使用)
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)

# install(TARGETS ...) 安装目标文件
install(TARGETS mylib
    EXPORT  MyLibTargets          # 把安装信息导出到 MyLibTargets 组
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}      # 静态库 (.a) 安装位置
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}      # 共享库 (.so) 安装位置
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}      # 可执行文件安装位置(Windows DLL 也在这)
)

# install(FILES ...) 安装头文件
install(
    DIRECTORY include/            # 把整个 include 目录安装到...
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}   # ...安装前缀的 include/ 下
)

# 安装导出文件(让 find_package 能找到目标定义)
install(EXPORT MyLibTargets
    FILE        MyLibTargets.cmake     # 生成的文件名
    NAMESPACE   MyLib::               # 导入目标的命名空间前缀
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/MyLib   # 安装位置
)

# 生成 Config 文件(这是 find_package 真正需要的入口文件)
include(CMakePackageConfigHelpers)

# write_basic_package_version_file 生成版本检测文件
# SameMajorVersion: 要求主版本号匹配(1.x 兼容 1.0, 但不兼容 2.0)
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/MyLibConfigVersion.cmake"
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
)

# configure_package_config_file 生成 Config 文件
configure_package_config_file(
    "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MyLibConfig.cmake.in"
    "${CMAKE_CURRENT_BINARY_DIR}/MyLibConfig.cmake"
    INSTALL_DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/MyLib"
)

# 安装生成的 Config 文件
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/MyLibConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/MyLibConfigVersion.cmake"
    DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/MyLib"
)
```

`cmake/MyLibConfig.cmake.in`(Config 文件模板): 

```cmake
# 这个文件是 find_package(MyLib) 的入口
# @PACKAGE_INIT@ 是 configure_package_config_file 插入的标准初始化代码
@PACKAGE_INIT@

# 引入实际的目标定义文件
include("${CMAKE_CURRENT_LIST_DIR}/MyLibTargets.cmake")

# check_required_components 验证用户请求的组件都存在
check_required_components(MyLib)
```

安装: 

```bash
mkdir build && cd build
cmake .. -DCMAKE_INSTALL_PREFIX=/usr/local   # 或其他你想安装的位置
cmake --build .
cmake --install .     # 执行安装(可能需要 sudo)
```

在另一个项目中使用安装好的库: 

```cmake
cmake_minimum_required(VERSION 3.15)
project(UserProject LANGUAGES C)

# 现在可以用 find_package 找到刚才安装的库了！
find_package(MyLib 1.0 REQUIRED)

add_executable(user_app main.c)

# 使用带命名空间的导入目标
target_link_libraries(user_app PRIVATE MyLib::mylib)
```

------

## 15. 打包: CPack

CPack 是 CMake 附带的打包工具, 可以生成安装包(.deb、.rpm、.zip、Windows 安装程序等)。

```cmake
cmake_minimum_required(VERSION 3.15)
project(PackageDemo VERSION 2.1.0 LANGUAGES C)

# ... 定义目标、安装规则 ...

# CPack 配置必须放在所有 install() 命令之后
set(CPACK_PACKAGE_NAME "MyApp")                    # 包名
set(CPACK_PACKAGE_VERSION ${PROJECT_VERSION})       # 版本, 从 project() 获取
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "My Application - A demo app")
set(CPACK_PACKAGE_VENDOR "My Company")             # 厂商名

# 指定要生成哪些格式的包
# Linux 常用: DEB(Debian/Ubuntu)、RPM(Fedora/RHEL)、TGZ(通用压缩包)
# Windows 常用: NSIS(安装向导)、ZIP
set(CPACK_GENERATOR "TGZ;ZIP")   # 同时生成 .tar.gz 和 .zip

# 生成的包文件名格式: 包名-版本-系统-架构
set(CPACK_PACKAGE_FILE_NAME
    "${CPACK_PACKAGE_NAME}-${CPACK_PACKAGE_VERSION}-${CMAKE_SYSTEM_NAME}")

# 这行必须在所有 CPack 变量设置之后
# 它会引入 CPack 的实际功能
include(CPack)
```

生成安装包: 

```bash
mkdir build && cd build
cmake ..
cmake --build .
# cpack 命令打包已安装的文件
cpack
# 输出: MyApp-2.1.0-Linux.tar.gz 和 MyApp-2.1.0-Linux.zip
```

------

## 16. 常见错误与调试指南

### 1. 在源目录构建(最常见)

**症状**: `git status` 显示大量 CMake 生成的文件, 或者源目录乱成一团。

**原因**: 在项目根目录直接运行了 `cmake .`。

**修复**: 

```bash
# 清理被污染的源目录(删除 CMake 生成的文件)
rm -f CMakeCache.txt CMakeFiles/ cmake_install.cmake Makefile

# 正确做法: 永远在 build/ 目录下运行
mkdir build && cd build && cmake ..
```

**预防**: 在根 CMakeLists.txt 开头加入保护: 

```cmake
# 如果在源目录运行 CMake, 直接报错
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_BINARY_DIR)
    message(FATAL_ERROR
        "不允许在源目录中构建！\n"
        "请先运行: rm -rf CMakeCache.txt CMakeFiles/\n"
        "然后运行: mkdir build && cd build && cmake ..")
endif()
```

### 2. 缓存污染

**症状**: 修改了 `CMakeLists.txt` 但行为没有变化, 或者出现莫名其妙的错误。

**原因**: 旧的 `CMakeCache.txt` 保存了过时的值。

**修复**: 删除整个 `build/` 目录重新配置: 

```bash
rm -rf build/
mkdir build && cd build && cmake ..
```

### 3. 头文件找不到(`No such file or directory`)

**常见原因和修复**: 

```cmake
# ❌ 错误: 用了全局命令
include_directories(${CMAKE_SOURCE_DIR}/include)

# ✅ 正确: 用目标命令
target_include_directories(myapp PRIVATE ${CMAKE_SOURCE_DIR}/include)
```

还要检查 `PUBLIC`/`PRIVATE` 是否正确设置了传播。

### 4. `find_package` 找不到库

```bash
# 用 --debug-find 选项查看 CMake 在哪些路径搜索
cmake .. --debug-find 2>&1 | grep -A5 "MyLib"

# 或者手动指定库的位置
cmake .. -DMyLib_DIR=/path/to/mylib/cmake
```

### 5. 链接错误(`undefined reference`)

**症状**: 编译通过但链接失败, 提示某个函数未定义。

**常见原因**: 

```cmake
# ❌ 可能导致问题: 依赖顺序错误
target_link_libraries(app PRIVATE libB libA)  # A 依赖 B, 但 B 在前
# 静态库链接时, 被依赖的库应该在后面

# ✅ 正确: 被依赖的放后面(但用现代 CMake 目标方式通常不需要担心这个)
target_link_libraries(app PRIVATE libA libB)
```

如果 `libA` 目标已经正确声明了 `target_link_libraries(libA PUBLIC libB)`, CMake 会自动处理顺序。

### 6. 滥用 `file(GLOB)`

```cmake
# ❌ 危险: file(GLOB) 不会追踪新文件
file(GLOB SOURCES "src/*.c")
add_executable(myapp ${SOURCES})
# 新增 src/new_file.c 后, CMake 不知道需要重新配置, new_file.c 不会被编译

# ✅ 正确: 显式列出每个文件
add_executable(myapp
    src/main.c
    src/utils.c
    src/new_file.c   # 新增文件时手动添加, CMake 会检测到变化并重新配置
)
```

### 7. 如何读懂 CMake 错误信息

```
CMake Error at CMakeLists.txt:15 (target_link_libraries):
  Cannot specify link libraries for target "myapp" which is not built by
  this project.
```

分解读法: 

- `CMake Error`: 错误类型(Error = 致命, Warning = 警告)
- `at CMakeLists.txt:15`: 错误发生在哪个文件的哪一行
- `(target_link_libraries)`: 是哪个 CMake 命令报的错
- 后面是具体原因

这个错误说明 `myapp` 这个目标在当前项目里没有被定义, 可能是 `add_executable(myapp ...)` 写错了名字, 或者该文件没有被 `add_subdirectory()` 包含进来。

------

## 综合实战: 一个完整的项目

下面是一个整合了所有概念的完整项目骨架: 

```
complete_project/
├── CMakeLists.txt              ← 根配置
├── cmake/
│   ├── CompilerWarnings.cmake  ← 编译警告模块
│   └── ProjectConfig.cmake.in ← 安装配置模板
├── include/
│   └── myproject/
│       └── api.h               ← 公开头文件
├── src/
│   ├── CMakeLists.txt
│   ├── api.c
│   └── internal/
│       └── impl.c
├── tests/
│   ├── CMakeLists.txt
│   └── test_api.c
└── config.h.in                 ← 配置头文件模板
```

根 `CMakeLists.txt`: 

```cmake
cmake_minimum_required(VERSION 3.15)

# 在源目录构建保护(第一件事)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_BINARY_DIR)
    message(FATAL_ERROR "请在 build/ 目录下构建！")
endif()

project(MyProject
    VERSION   1.0.0
    LANGUAGES C
    DESCRIPTION "A complete CMake project example"
)

# 加载自定义模块
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(CompilerWarnings)

# 全局选项
option(BUILD_SHARED_LIBS  "构建共享库而非静态库" OFF)
option(BUILD_TESTING      "构建测试"              ON)
option(ENABLE_INSTALL     "生成安装规则"           ON)

# 生成配置头文件
configure_file(config.h.in "${CMAKE_CURRENT_BINARY_DIR}/config.h")

# 子目录
add_subdirectory(src)

if(BUILD_TESTING)
    enable_testing()
    add_subdirectory(tests)
endif()

if(ENABLE_INSTALL)
    include(GNUInstallDirs)
    include(CMakePackageConfigHelpers)
    # ... 安装规则 ...
endif()

# 打包
include(CPack)
set(CPACK_PACKAGE_VERSION ${PROJECT_VERSION})
set(CPACK_GENERATOR "TGZ")
```

------

## 学习路线总结

完成本教程后, 你已经掌握了: 

| 技能            | 核心命令/概念                                                |
| --------------- | ------------------------------------------------------------ |
| 最小项目        | `cmake_minimum_required`, `project`, `add_executable`        |
| 变量和控制流    | `set`, `option`, `if`, `foreach`, `function`                 |
| 现代 CMake 核心 | 目标(target), `PUBLIC`/`PRIVATE`/`INTERFACE`                 |
| 库的创建与使用  | `add_library`, `target_link_libraries`, `target_include_directories` |
| 多目录项目      | `add_subdirectory`, 模块化组织                               |
| 第三方库        | `find_package`, 导入目标                                     |
| 配置头文件      | `configure_file`                                             |
| 跨平台          | `WIN32`, `UNIX`, `APPLE`, `CMAKE_C_COMPILER_ID`              |
| 测试            | `enable_testing`, `add_test`, `ctest`                        |
| 安装与导出      | `install`, `export`, `find_package` 支持                     |
| 打包            | `CPack`                                                      |
| 调试            | 常见错误模式与修复方法                                       |

下一步可以深入研究: 

- **CMake Presets**(`CMakePresets.json`): 现代化的构建配置管理
- **FetchContent**: 在构建时自动下载第三方依赖
- **交叉编译工具链**(Toolchain files): 为嵌入式目标编译
- **生成器表达式**(Generator expressions, `$<...>`): 条件性的构建信息
- **CTest 高级特性**: 测试超时、并发、覆盖率报告

------

*Security/Safety Note*: 在 CMake 脚本中运行外部命令时(`execute_process()`、`add_custom_command()`), 应避免将用户输入直接插入命令字符串, 防止命令注入。对于构建系统本身, 确保只从可信来源获取 CMake 模块(`CMAKE_MODULE_PATH` 里的文件), 因为恶意的 `.cmake` 文件有执行任意命令的能力。