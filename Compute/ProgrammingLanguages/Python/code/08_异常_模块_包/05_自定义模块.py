"""
演示自定义模块
"""

# 导入自定义模块使用
# import my_module1
# from my_module1 import add
# from my_module1 import sub
# add(1, 2)
# sub(4, 2)

# 导入不同模块的同名功能, 后面覆盖前面的
from my_module1 import test
from my_module2 import test

test(1, 2)
# __main__变量, 导入模块会执行模块里的代码, 但是我们不想执行模块的测试代码
# __name__是Python中一个隐含的变量它代表了模块的名字
# 只有被Python解释器直接执行的模块的名字才是__main__
from my_module1 import test

print("-----------------")

# __all__变量, 如果一个模块文件中有`__all__`变量，当使用`from xxx import *`导入时，只能导入这个列表中的元素
from my_module1 import *

add(1, 2)
# sub(2, 1)
