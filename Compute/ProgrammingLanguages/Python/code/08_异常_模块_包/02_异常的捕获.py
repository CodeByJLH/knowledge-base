"""
演示捕获异常

语法:
try:
    可能发生错误的代码
except:
    如果出现异常执行的代码
"""

# 基本捕获语法
try:
    open("./abc.txt", "r", encoding="UTF-8")
except:
    print("出现异常了，因为文件不存在，我将open的模式，改为w模式去打开")
    open("./abc.txt", "w", encoding="UTF-8")

print("-------------------------------------------")

# 捕获指定的异常
try:
    print(name)
    # 1 / 0
except NameError as e:
    print("出现了变量未定义的异常")
    print(e)

print("-------------------------------------------")

# 捕获多个异常, 未正确设置捕获异常类型，将无法捕获异常
try:
    # print(abc)
    1 / 0
except (NameError, ZeroDivisionError) as e:
    print("出现了变量未定义 或者 除以0的异常错误")
    print(e)

print("-------------------------------------------")

# 捕获所有异常, 没有异常时, try 和 else 里的代码都会执行
try:
    1 / 0
except Exception as e:
    print("出现异常了")
    print(e)
else:
    print("好高兴，没有异常。")
finally:
    print("我是finally，有没有异常我都要执行")

