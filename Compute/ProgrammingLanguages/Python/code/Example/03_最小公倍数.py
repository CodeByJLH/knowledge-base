a = input("a=")
b = input("b=")
a = int(a)
b = int(b)
if a > b:
    c = a
else:
    c = b
m = a * b
while c <= m:
    if c % a == 0 and c % b == 0:
        break
    c = c + 1
print("%d是整数%d和%d的最小公倍数" % (c, a, b))
