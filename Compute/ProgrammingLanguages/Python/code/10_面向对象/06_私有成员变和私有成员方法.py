"""
演示面向对象封装思想中私有成员的使用

定义私有成员的方式非常简单，只需要：
私有成员变量：变量名以__开头（2个下划线）
私有成员方法：方法名以__开头（2个下划线）

私有成员方法和私有成员变量不能在类外面被调用, 但是可以通过类内部的方法调用
"""


# 定义一个类，内含私有成员变量和私有成员方法
class Phone:
    __current_voltage = 0.5  # 当前手机运行电压

    def __keep_single_core(self):
        print("让CPU以单核模式运行")

    def call_by_5g(self):
        if self.__current_voltage >= 1:
            print("5g通话已开启")
        else:
            self.__keep_single_core()
            print("电量不足，无法使用5g通话，并已设置为单核运行进行省电。")


phone = Phone()

# 私有成员变量不能调用, 会报错
# phone.__keep_single_core()

# 私有变量赋值不会报错, 但是无效
# phone.__current_voltage = 2

phone.call_by_5g()
