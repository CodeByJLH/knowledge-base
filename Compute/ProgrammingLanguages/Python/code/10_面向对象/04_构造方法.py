"""
演示类的构造方法, 演示使用构造方法对成员变量进行赋值

构造方法的名称：__init__
"""


class Student:
    """
    可以省略, 直接在构造方法里面声明并赋值
    name = None
    age = None
    tel = None
    """

    def __init__(self, name, age, tel):
        self.name = name
        self.age = age
        self.tel = tel
        print("创建了一个Student类")


stu = Student("拐拐", 20, "1234567890")
print(stu.name)
print(stu.age)
print(stu.tel)
