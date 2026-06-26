"""
Python在3.5版本的时候引入了类型注解，以方便静态类型检查工具，IDE等第三方工具。
类型注解：在代码中涉及数据交互的地方，提供数据类型的注解（显式的说明）。
主要功能：
帮助第三方IDE工具（如PyCharm）对代码进行类型推断，协助做代码提示
帮助开发者自身对变量进行类型注释


为变量设置类型注解
基础语法：  变量: 类型
"""

# 基础数据类型注解
var1: int = 20
var2: float = 3.1415926
var3: bool = True


# 类对象类型注解
class Student:
    pass


stu: Student = Student()

# 基础容器类型注解
my_list: list = [1, 2, 3, 4, 5]
my_tuple: tuple = (1, 2, 3)
my_set: set = {1, "str", True}
my_dict: dict = {"name": "拐拐", "age": 20, "gender": "女"}
my_str: str = "abcdefg"

# 容器类型详细注解
"""
注意：
元组类型设置类型详细注解，需要将每一个元素都标记出来
字典类型设置类型详细注解，需要2个类型，第一个是key第二个是value
"""
mylist: list[int] = [1, 2, 3]
mytuple: tuple[int, str, bool] = (1, "itheima", True)
myset: set[int] = {1, 2, 3, 4}
mydict: dict[str, int] = {"itheima": 666}

# 在注释中进行类型注解
import random
import json

var_1 = random.randint(1, 10)  # type: int
var_2 = json.loads('{"name": "zhangsan"}')  # type: dict[str, str]


def func():
    return 10


var_3 = func()  # type: int


# 类型注解的限制, 类型注解仅仅是提示性的，不是决定性的
var_4: int = "itheima"
var_5: str = 123
