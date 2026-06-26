"""
演示Python的包
"""

# 导入自定义的包中的模块，并使用
import my_package.my_module1
import my_package.my_module2
my_package.my_module1.info_print1()
my_package.my_module2.info_print2()

# 导入自定义的包中的模块，并使用
from my_package import my_module1
from my_package import my_module2
my_module1.info_print1()
my_module2.info_print2()

# 导入包中模块的方法
from my_package.my_module1 import info_print1
from my_package.my_module2 import info_print2
info_print1()
info_print2()

# 通过__all__变量，控制import *
# 只不过不是写在模块里, 而是写在 __init__.py 文件里
from my_package import *
my_module3.info_print3()
# my_module4.info_print4()
