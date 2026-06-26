"""
演示异常的传递性

利用异常具有传递性的特点, 当我们想要保证程序不会因为异常崩溃的时候,
就可以在main函数中设置异常捕获, 由于无论在整个程序哪里发生异常, 最终都
会传递到main函数中, 这样就可以确保所有的异常都会被捕获
"""

# 定义一个出现异常的方法
def function1():
    print("function1开始执行")
    1 / 0
    print("function1结束执行")


# 定义一个无异常的方法，调用上面的方法
def function2():
    print("function2开始执行")
    function1()
    print("function2结束执行")


# 定义一个方法，调用上面的方法
def main():
    print("main开始执行")
    try:
        function2()
    except Exception as e:
        print(f"异常的信息是:{e}")
    print("main结束执行")


main()
