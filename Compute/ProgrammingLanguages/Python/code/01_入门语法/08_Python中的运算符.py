"""
演示Python中的各类运算符
"""
# 算术（数学）运算符
print("1 + 1 = ", 1 + 1)
print("2 - 1 = ", 2 - 1)
print("3 * 3 = ", 3 * 3)
print("11 / 2 = ", 11 / 2)
print("9 % 2 = ", 9 % 2)
# 整除,取整
print("11 // 2 = ", 11 // 2)
# 平方
print("2 ** 3 = ", 2 ** 3)

# 赋值运算符 =
# 复合赋值运算符 +=
num = 1
num += 1  # num = num + 1
print("num += 1: ", num)
num -= 1
print("num -= 1: ", num)
num *= 4
print("num *= 4: ", num)
num /= 2
print("num /= 2: ", num)
num = 3
num %= 2
print("num %= 2: ", num)

num **= 2
print("num **=2: ", num)

num = 9
num //= 2
print("num //= 2:", num)

# 字符串乘数字可以输出多个字符串
print("-" * 10)
