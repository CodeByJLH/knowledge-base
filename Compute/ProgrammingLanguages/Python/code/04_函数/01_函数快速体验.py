"""
计算字符串长度
"""


str1 = "abcdsfg"
str2 = "hijklmn"
str3 = "opqrstuvwxyz"


def my_len(data):
    count = 0
    for i in data:
        count += 1
    print(f"字符串{data}的长度位{count}")


my_len(str1)
my_len(str2)
my_len(str3)
