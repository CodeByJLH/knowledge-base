"""
输入半径计算圆的周长和面积

周长 = 2πr(2 * 圆周率 * 半径)
面积 = πr²(圆周率 * 半径的平方)
"""
import math

radius = float(input('请输入圆的半径: '))
perimeter = 2 * math.pi * radius
area = math.pi * radius * radius
print('周长: %.2f' % perimeter)
print('面积: %.2f' % area)
