class Clock:
    id = None
    price = None

    def ring(self, frequency, duration):
        import winsound
        # 第一个参数是频率, 第二个参数是持续时间
        winsound.Beep(frequency, duration)


# 构建两个闹钟对象, 让其工作
clock1 = Clock()
clock1.id = "001"
clock1.price = 1000
print(f"闹钟的编号为{clock1.id}, 闹钟的价格为{clock1.price}。")
clock1.ring(2000, 3000)

clock2 = Clock()
clock2.id = "002"
clock2.price = 2000
print(f"闹钟的编号为{clock2.id}, 闹钟的价格为{clock2.price}。")
clock2.ring(1000, 2000)
