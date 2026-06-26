import builtins

print(dir(builtins))
# 别在生产代码里这么干！
print = "我是字符串，现在 print 没法打印了"
# print("Hello")  # 这会报错：TypeError: 'str' object is not callable
builtins.print("builtins.print")
