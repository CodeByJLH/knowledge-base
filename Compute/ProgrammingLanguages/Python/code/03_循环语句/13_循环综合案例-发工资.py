"""
某公司，账户余额有1W元，给20名员工发工资。
员工编号从1到20，从编号1开始，依次领取工资，每人可领取1000元
领工资时，财务判断员工的绩效分（1-10）（随机生成），如果低于5，不发工资，换下一位
如果工资发完了，结束发工资
"""
import random

money = 5000
for i in range(1, 21):
    score = random.randint(1, 10)
    if score < 5:
        print(f"{i}号员工绩效分{score}，低于5分，不发工资")
        continue
    else:
        money -= 1000
        print(f"向{i}号员工发放工资1000元,公司账户余额:{money}")
        if money == 0:
            print("工资发完了，不发工资")
            break
