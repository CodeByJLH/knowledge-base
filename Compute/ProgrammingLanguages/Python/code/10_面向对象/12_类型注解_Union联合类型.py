"""
演示Union联合类型注解

使用Union[类型, ......, 类型]
可以定义联合类型注解
"""
# 使用Union类型，必须先导包
from typing import Union

# 表示列表类型, 列表内既有字符串, 也有数字
my_list: list[Union[str, int]] = [1, 2, "itheima", "itcast"]
# 表示字典类型, 字典的key是字符串类型, 字典的值既有字符串又有数字
my_dict: dict[str, Union[str, int]] = {"name": "拐拐", "age": 20}


# Union联合类型注解，在变量注解、函数（方法）形参和返回值注解中，均可使用
def func(data: Union[int, str]) -> Union[int, str]:
    pass
