"""
模块在使用前需要先导入 导入的语法如下:
[from 模块名] import [模块 | 类 | 变量 | 函数 | *] [as 别名]

常用的组合形式如:
import 模块名
from 模块名 import 类、变量、方法等
from 模块名 import *
import 模块名 as 别名
from 模块名 import 功能名 as 别名
"""

"""
1. import模块名, 导入模块所有的方法
语法:
import 模块名
import 模块名1,模块名2
模块名.功能名()
"""
import time

print("开始1")
time.sleep(3)
print("结束1")

"""
2. 模块导入的方法只能直接写方法名, 未导入的方法不能使用
语法:
from 模块名 import 功能名
功能名()
"""
from time import sleep
print("开始2")
sleep(3)
print("结束2")

"""
3. 导入模块的所有方法都可以直接写方法名
语法:
from 模块名 import *
功能名()
"""
from time import *
print("开始3")
sleep(3)
print("结束3")

"""
4. 定义别名
# 模块定义别名
import 模块名 as 别名

# 功能定义别名
from 模块名 import 功能 as 别名
"""
import time as tm
print("开始4")
tm.sleep(3)
from time import sleep as sl
sl(3)
print("结束4")
