"""
演示Python for循环临时变量的作用域
"""


for i in range(5):
    print(i)

# 循环外访问循环内定义的变量。规范上：不允许。实际上：可以
print(i)

