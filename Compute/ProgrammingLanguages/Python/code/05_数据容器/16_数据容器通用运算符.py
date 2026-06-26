"""
演示 +合并, *复制, in和not in
"""

list1 = [1, "a", True]
list2 = [2, "b", False]

str1 = "abc"
str2 = "def"

t1 = (1, "a", True)
t2 = (2, "b", False)

set1 = {1, "a", True}
set2 = {2, "b", False}

dict1 = {"name": "拐拐", "age": 20, "gender": "女"}
dict2 = {"name": "布呐", "age": 22, "gender": "男"}

# + 合并, 列表、字符串1、元组支持
print(list2 + list1)
print(str2 + str1)
print(t2 + t1)
# 集合不支持合并
# print(set2 + set1)
# 字典不支持合并
# print(dict2 + dict1)

print("--------------------------------------------")

# * 复制, 列表、字符串1、元组支持
print(list1 * 5)
print(str1 * 5)
print(t1 * 5)
# 集合不支持复制
# print(set1 * 5)
# 字典不支持复制
# print(dict1 * 5)

print("列表判断--------------------------------------------")

# in 和 not in
# 列表判断, 内容只能写前面
print("a" in list1)
print("a" not in list1)

print("字符串判断--------------------------------------------")

# 字符串判断, str1是否包含a
print("a" in str1)
# "a"不包含str1, 所以是True
print(str1 not in "a")

print("元组判断--------------------------------------------")

# 元组判断, 内容只能写前面
print(1 in t1)
print(1 not in t1)

print("集合判断--------------------------------------------")

# 集合判断, 内容只能写前面
print(1 in set1)
print(1 not in set1)
