"""
素数: 有无限个的自然数，除了1和它本身以外不能被其他自然数整除
"""

n = input("输入一个整数:")
n = int(n)
m = 2

while n > m:
    if n % m == 0:
        break
    m = m + 1

if m == n:
    print("%d是素数" % n)
else:
    print(n, "不是素数")
