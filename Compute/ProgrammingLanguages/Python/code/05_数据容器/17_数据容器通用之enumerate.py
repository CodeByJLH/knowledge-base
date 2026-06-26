"""
演示enumerate()
返回值类型是元组,(下标, "下标对应的值")
"""

list1 = [1, "a", True]
str1 = "abc"
t1 = (1, "a", True)
set1 = {1, "a", True, 3, 2, 4, 5, 6, "c", "b"}
dict1 = {"name": "拐拐", "age": 20, "gender": "女"}

print("列表----------------------")
for i in enumerate(list1):
    print(i)

print("字符串----------------------")
for i in enumerate(str1):
    print(i)

print("元组----------------------")
for i in enumerate(t1):
    print(i)

# 集合内的数字回进行排序, 字符乱序, bool类型会缺失
print("集合----------------------")
for i in enumerate(set1):
    print(i)

# 字典返回的是key
print("字典----------------------")
for i in enumerate(dict1, start=1):
    print(i)


