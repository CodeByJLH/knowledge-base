"""
使用math模块求平方根
"""

import math
num = input("请输入一个非负数:")
num = float(num)
num >= 0 and print(f"{num}的平方根是{math.sqrt(num)}")
num < 0 and print(f"负数不能开平方，请输入正确数字")
