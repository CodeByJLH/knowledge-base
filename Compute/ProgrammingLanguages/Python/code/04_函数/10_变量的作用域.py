"""
演示在函数使用的时候，定义的变量作用域

变量作用域指的是变量的作用范围（变量在哪里可用，在哪里不可用）,主要分为两类：局部变量和全局变量
局部变量是定义在函数体内部的变量，即只在函数体内部生效,临时保存数据，即当函数调用完成后，则销毁局部变量
全局变量，指的是在函数体内、外都能生效的变量

"""

# 演示局部变量
"""
def test_a():
    num = 100
    print(num)


test_a()
# 出了函数体，局部变量就无法使用了
print(num)
"""


# 演示全局变量
"""
num = 200

def test_a():
    print(f"test_a: {num}")

def test_b():
    print(f"test_b: {num}")

test_a()
test_b()
print(num)
"""

# global关键字，在函数内声明变量为全局变量
num = 200


def test_a():
    print(f"test_a: {num}")


def test_b():
    # 设置内部定义的变量为全局变量,不能写成一行global num = 500
    global num
    num = 500
    print(f"test_b: {num}")


test_a()
test_b()
print(num)
