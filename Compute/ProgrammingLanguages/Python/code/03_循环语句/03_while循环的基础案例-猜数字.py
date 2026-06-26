
import random
num = random.randint(1, 10)

flag = True
count = 0
while flag:
    guess_number = int(input("输入你猜的数字"))
    count += 1
    if guess_number != num:
        print("猜错了")
        if guess_number > num:
            print("你猜的大了")
        else:
            print("你猜的小了")
    else:
        flag = False
        
print(f"猜对了,一共猜了{count}次")