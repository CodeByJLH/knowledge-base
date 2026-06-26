"""
函数类型注解语法:
def 函数名(形参: 形参类型) -> 返回值类型:
    函数体
"""


# 形参类型注解
def add(x: int, y: int):
    return x + y


add(1, 2)


# 返回值类型注解
def func(data: list) -> list:
    return data


my_list = [0, 1, 2, 3, 4, 5]
func(my_list)
