# 通过占位的形式，完成拼接
name = "黑马程序员"
# 其中%s,%表示：我要占位,s表示：将变量变成字符串放入要占位的地方
message = "学IT来：%s" % name
print(message)

# 通过占位的形式，完成数字和字符串的拼接
class_num = 57
avg_salary = 16781
# 多个变量占位,变量要用括号括起来,并按照占位的顺序填入
message = "Python大数据学科，北京%s期，毕业平均工资：%s" % (class_num, avg_salary)
print(message)

name = "传智播客"
setup_year = 2006
stock_price = 19.99
# %s 把变量转成字符串，放入占位的地方。
# %d 把变量转成整数，放入占位的地方。
# %f 把变量转成浮点型，放入占位的地方。
message = "%s，成立于：%d，我今天的股价是：%f" % (name, setup_year, stock_price)
print(message)


# 字符串精度控制
# 我们可以使用辅助符号"m.n"来控制数据的宽度和精度
# m，控制宽度，要求是数字（很少使用）,设置的宽度小于数字自身，不生效
# .n，控制小数点精度，要求是数字，会进行小数的四舍五入

num1 = 11
num2 = 11.345
print("数字11宽度限制5，结果是：%5d" % num1)
print("数字11宽度限制1，结果是：%1d" % num1)
print("数字11.345宽度限制7，小数精度2，结果是：%7.2f" % num2)
print("数字11.345不限制，小数精度2，结果是：%.2f" % num2)






