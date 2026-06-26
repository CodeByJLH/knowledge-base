"""
演示读取文件，课后练习题
"""

# 第一种方法
f = open("word.txt", "r", encoding="UTF-8")
count = f.read().count("itheima")
print(f"itheima出现的次数为:{count}")

# 第二种方法
with open("word.txt", "r", encoding="UTF-8") as f:
    count = 0
    for line in f:
        # 去除开头和结尾的空格以及换行符
        line = line.strip()
        words = line.split(" ")
        for word in words:
            if word == "itheima":
                count += 1

# 判断单词出现次数并累计
print(f"itheima出现的次数是：{count}")
# 关闭文件
f.close()

