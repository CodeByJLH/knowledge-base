"""
演示特殊字面量：None
"""


# 无return语句的函数返回值是None
def a():
    print("你好")


result = a()
print(f"无返回值函数，返回的内容是：{result}")
print(f"无返回值函数，返回的内容类型是：{type(result)}")


# None可以主动使用return返回，效果等同于不写return语句
def b():
    print("你好呀")
    return None


result = b()
print(f"无返回值函数，返回的内容是：{result}")
print(f"无返回值函数，返回的内容类型是：{type(result)}")


# None用于if判断, 在if判断中，None等同于False
# 一般用于在函数中主动返回None，配合if判断做相关处理
def check_age(age):
    if age >= 18:
        return "SUCCESS"
    else:
        return None


result = check_age(17)
if result:
    print("成年了，玩去吧")
else:
    print("未成年，也玩去吧")


# None用于声明无初始内容的变量
name = None
