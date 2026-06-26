"""
open()

文件路径" / // \\ ", \不能单独使用

r 以只读方式打开文件。文件的指针将会放在文件的开头。这是默认模式。
a 打开一个文件用于追加。如果该文件已存在，新的内容将会被写入到已有内容之后。如果该文件不存在，创建新文件进行写入。
w 打开一个文件只用于写入。如果该文件已存在则打开文件，并从开头开始编辑，原有内容会被删除。如果该文件不存在，创建新文件。

open函数的 encoding 在第四的位置,所以写encoding参数时,如果不是在第四的位置,必须以关键字参数方式写
"""
import time

f = open(file="..\\python函数.txt", mode="r", encoding="UTF-8")
print(type(f))


"""
read()

语法: 文件对象.read(num)
num表示要从文件中读取的数据的长度（单位是字节），如果没有传入num，那么就表示读取文件中所有的数据。
多次使用会继续读取上次读取位置后面的内容, 而不是重新读取, 而且使用readlines()和readline函数也算
"""
print(f"read方法读取10个字节内容:{f.read(10)}")
print(f"read方法读取10个字节内容:{f.read(10)}")
print("-----------------------------------1111111")


"""
readlines()

语法: 文件对象.readlines(num)
num表示要从文件中读取的数据的长度（单位是字节），如果没有传入num，那么就表示读取文件中所有的数据。
readlines可以按照行的方式把整个文件中的内容进行一次性读取，并且返回的是一个列表，其中每一行的数据为一个元素。
多次使用会继续读取上次读取位置后面的内容, 而不是重新读取, 而且使用read()和readline函数也算
"""
lines = f.readlines(10)
print(type(lines))
print(f"lines对象的内容是：{lines}")


"""
readline()

readline()方法：一次读取一行内容
文件对象.readline(num)
num表示要从文件中读取的数据的长度（单位是字节），如果没有传入num，那么就表示读取一行。
多次使用会继续读取上次读取位置后面的内容, 而不是重新读取, 而且使用read()和readlines函数也算
"""

line1 = f.readline()
line2 = f.readline()
line3 = f.readline()
print(line1)
print(line2)
print(line3)
print(type(line3))
print("-----------------------------------2222222")

# for循环读取文件行
for line in f:
    print(f"每一行数据是:{line}")
# 文件的关闭 最后通过close，关闭文件对象，也就是关闭对文件的占用
# 如果不调用close,同时程序没有停止运行，那么这个文件将一直被Python程序占用
f.close()
# time.sleep(500000)
print("------------------------------------3333333")


# with as 语法操作文件, f是文件对象的名称
with open("..\\python函数.txt", "r", encoding="UTF-8") as f:
    for line in f:
        print(f"每一行数据是：{line}")




