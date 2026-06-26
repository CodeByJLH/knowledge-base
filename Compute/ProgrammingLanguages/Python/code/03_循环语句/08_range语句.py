"""
演示Python中的range()语句的基本使用

range的用途很多，多数用在for循环场景
"""

# range语法1 range(num)
# 获取一个从0开始，到num结束的数字序列（不含num本身）
# 如range(5)取得的数据是：[0, 1, 2, 3, 4]
# for x in range(10):
#     print(x)


# range 语法2 range(num1, num2)
# 获得一个从num1开始，到num2结束的数字序列（不含num2本身）
# 如，range(5, 10)取得的数据是：[5, 6, 7, 8, 9]
# for x in range(5, 10):
#     从5开始，到10结束（不包含10本身）的一个数字序列，数字之间间隔是1
#     print(x)

# range 语法3 range(num1, num2, step)
# 获得一个从num1开始，到num2结束的数字序列（不含num2本身）
# 数字之间的步长，以step为准（step默认为1）
# 如，range(5, 10, 2)取得的数据是：[5, 7, 9]
# for x in range(5, 10, 2):
#     从5开始，到10结束（不包含10本身）的一个数字序列，数字之间的间隔是2
#     print(x)

for x in range(10):
    print(f"送{x + 1}玫瑰花")

