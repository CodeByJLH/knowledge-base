"""
注意：
    直接调用write，内容并未真正写入文件，而是会积攒在程序的内存中，称之为缓冲区
    当调用flush的时候，内容会真正写入文件, 或者关闭文件的时候才会写入
    这样做是避免频繁的操作硬盘，导致效率下降（攒一堆，一次性写磁盘）
"""
import time

# w模式如果文件不存在会创建新文件
# f = open("./test.txt", "w", encoding="UTF-8")
# f.write("Hello World")
# 继续写入会在后面追加
# f.write("拐拐")

# 打开文件已存在会先清空再写入, 如果打开的是前面打开或一次的文件, 写入多少会清空多少
f = open("./test.txt", "w", encoding="UTF-8")
f.write("11111")

# flush刷新, 将内存中积攒的内容，写入到硬盘的文件中
# f.flush()

# close关闭, close方法，内置了flush的功能的
f.close()

