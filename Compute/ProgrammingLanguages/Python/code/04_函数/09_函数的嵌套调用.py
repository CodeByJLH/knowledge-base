"""
演示嵌套调用函数
"""


# 定义函数func_b
def func_b():
    print("---b---")


# 定义函数func_a，并在内部调用func_b
def func_a():
    print("---a---")

    # 嵌套调用func_b
    func_b()

    print("---a---")


# 调用函数func_a
func_a()
