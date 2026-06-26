def list_while_func():
    """
    使用while循环遍历列表的演示函数
    :return: None
    """
    mylist = [0, 1, 2, 3, 4]
    i = 0
    while i < len(mylist):
        print(f"列表第{i + 1}个元素为{mylist[i]}")
        i += 1


def list_for_func():
    """
    使用for循环遍历列表的演示函数
    :return: None
    """
    mylist = ["一", "二", "三", "四"]
    for i in mylist:
        print(i)


def list_for_range_func():
    """
    使用for循环遍历列表的演示函数
    :return: None
    """
    mylist = ["壹", "贰", "叁", "肆"]
    for i in range(len(mylist)):
        print(mylist[i])


list_while_func()
list_for_func()
list_for_range_func()
