"""
a = int(input("请输入第一个数："))
b = int(input("请输入第二个数："))
a1, b1 = a, b
t = 1
for i in range(2, min(a, b)):
    while a % i == 0 and b % i == 0:
        t = t * i
        a = a / i
        b = b / i
print("%d和%s的最大公约数为：%d" % (a1, b1, t))
print(min(a, b))

"""

a = int(input("请输入第一个数："))
b = int(input("请输入第二个数："))

if a > b:
    c = b
else:
    c = a
while c > 0:
    if a % c == 0 and b % c == 0:
        break
    c = c - 1
print("%d是%d和%d的最大公约数" % (c, a, b))
