"""
判断输入的边长能否构成三角形: 任意两边之和大于第三边
如果能则计算出三角形的周长和面积,
周长: 三边之和, (a + b + c)
面积, 海伦公式:
假设在平面内，有一个三角形，边长分别为a、b、c，三角形的面积S可由以下公式求得：
S = p(p - a)(p - b)(p -c) , S开根号即是三角形面积.
而公式里的p为半周长（周长的一半）：
p = (a + b + c) / 2
"""
import math

a = float(input('a = '))
b = float(input('b = '))
c = float(input('c = '))
if a + b > c and a + c > b and b + c > a:
    print('周长: %f' % (a + b + c))
    p = (a + b + c) / 2
    area = math.sqrt(p * (p - a) * (p - b) * (p - c))
    print('面积: %f' % area)
else:
    print('不能构成三角形')
