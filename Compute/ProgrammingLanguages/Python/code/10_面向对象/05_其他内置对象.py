class Student:
    def __init__(self, name, age):
        self.name = name
        self.age = age

    def __str__(self):
        return f"Student类对象, name: {self.name}, age: {self.age}"

    # __lt__ 小于符号比较方法, 方法内必须是self < other 或者 other > self, 否则结果会相反。(大于比较方法是gt)
    def __lt__(self, other):
        return self.age < other.age

    # __le__ 小于等于比较符号方法, 方法内必须写 self <= other 或者 other >= self, 否则结果会相反。(大于等于比较方法是ge)
    def __le__(self, other):
        return self.age <= other.age

    # __le__ 比较运算符实现方法
    def __eq__(self, other):
        return self.age == other.age

    # __ne__ 不等于符号方法
    def __ne__(self, other):
        return self.age != other.age


stu1 = Student("拐拐", 20)
stu2 = Student("布呐", 18)
# __str__方法控制打印内容, 返回值必须是字符串
print(stu1)
print(str(stu1))
# __lt__, 直接对2个对象进行比较是不可以的，但是在类中实现__lt__方法，即可同时完成：小于符号 和 大于符号 2种比较
print(stu1 < stu2)
print(stu1 > stu2)
# __le__, __le__可用于：<=、>=两种比较运算符上
print(stu1 <= stu2)
print(stu1 >= stu2)
# __eq__, 没有eq方法的时候默认比较两个对象的地址值
print(stu1 == stu2)
# __ne__, 没有ne方法的时候默认比较两个对象的地址值
print(stu1 != stu2)

