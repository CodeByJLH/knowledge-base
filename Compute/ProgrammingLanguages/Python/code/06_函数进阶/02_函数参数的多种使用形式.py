"""
演示多种传参的形式
"""


def user_info(name, age, gender):
    print(f"姓名是:{name}, 年龄是:{age}, 性别是:{gender}")


# 位置参数 - 默认使用形式, 传递的参数和定义的参数的顺序及个数必须一致
user_info('小明', 20, '男')

# 关键字参数
user_info(name='小王', age=11, gender='女')
# 可以不按照参数的定义顺序传参
user_info(age=10, gender='女', name='潇潇')
# 函数调用时，如果有位置参数时，位置参数必须在关键字参数的前面，但关键字参数之间不存在先后顺序
user_info('甜甜', gender='女', age=9)


# 缺省参数（默认值）, 缺省参数要在位置参数后面
def user_info(age, name="拐拐", gender="女"):
    print(f"姓名是:{name}, 年龄是:{age}, 性别是:{gender}")


user_info(20)
user_info(13, '小天',)


# 不定长 - 位置不定长, *号
# 传进的所有参数都会被args变量收集，它会根据传进参数的位置合并为一个元组(tuple)，args是元组类型，这就是位置传递
# args是一个默认的惯例, 其他变量名也行
def user_info(*args):
    print(f"args参数的类型是：{type(args)}，内容是:{args}")


user_info(1, 2, 3, '小明', '男孩')


# 不定长 - 关键字不定长, **号
# 参数是“键=值”形式的形式的情况下, 所有的“键=值”都会被kwargs接受, 同时会根据“键=值”组成字典(dict).
# kwargs是一个默认的惯例, 其他变量名也行
def user_info(**kwargs):
    print(f"args参数的类型是：{type(kwargs)}，内容是:{kwargs}")


user_info(name='小王', age=11, gender='男孩')
