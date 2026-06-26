"""
演示列表推导式、字典推导式、集合推导式

因为字符串和元组不可更改,所以没有
"""

print("列表推导式------------------------------------")
# 1. 列表推导式
list1 = [i for i in range(0, 11, 2)]
print(list1)
# 带if判断的列表推导式
list2 = [i for i in range(11) if i % 2 == 0]
print(list2)

# 带for循环的列表推导式, [i, j], (i, j), {i, j}, 写成什么类型,列表里面就嵌套什么类型
list3 = [(i, j) for i in range(1, 3) for j in range(3)]
print(list3)

print("字典推导式------------------------------------")


# 2. 字典推导式
dict1 = {i: i**2 for i in range(1, 10)}
print(dict1)

# 合并两个字典为列表
list4 = ["name", "age", "gender"]
list5 = ["拐拐", 20, "女"]
# 如果两个列表长度不相等,使用长度短的列表做len()的参数就不会报错
dict2 = {list4[i]: list5[i] for i in range(len(list4))}
print(dict2)

# 提取字典目标数据
dict3 = {"a": 199, "b": 200, "c": 256, "d": 100, "e": 320, "f": 400}
# 提取字典中value大于200的
dict4 = {key: value for key, value in dict3.items() if value > 200}
print(dict4)

print("集合推导式------------------------------------")


# 3. 集合推导式
set1 = {1, 1, 2, 3}
set2 = {i ** 2 for i in set1}
# 因为字典有去重功能,所以消失了1一个
print(set2)

