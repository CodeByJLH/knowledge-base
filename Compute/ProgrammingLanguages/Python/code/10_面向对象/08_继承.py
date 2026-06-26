"""
继承表示：将从父类那里继承（复制）来成员变量和成员方法（不含私有）
多个父类中，如果有同名的成员，那么默认以继承顺序（从左到右）为优先级。
即：先继承的保留，后继承的被覆盖


单继承语法:
class 类名(父类):
    类内容体

多继承语法:
class 类名(父类1, 父类2, ..., 父类N):
    类内容体
"""

class Phone:
    # 编号
    IMEI = None
    # 厂商
    producer = "GG"

    def call_by_4g(self):
        print("4G通话")


# 单继承
class Phone2023(Phone):
    face_id = "001"

    def call_by_5g(self):
        print("2022年新功能：5g通话")


phone = Phone2023()
print(phone.producer)
phone.call_by_4g()
phone.call_by_5g()

class NFCReader:
    nfc_type = "第五代"
    producer = "HM"

    def read_card(self):
        print("NFC读卡")

    def write_card(self):
        print("NFC写卡")


class RemoteControl:
    rc_type = "红外遥控"

    def control(self):
        print("红外遥控开启了")


class MyPhone(Phone, NFCReader, RemoteControl):
    # pass关键字, 用于语法补齐
    pass


phone = MyPhone()
phone.call_by_4g()
phone.read_card()
phone.write_card()
phone.control()

# 先继承的保留，后继承的被覆盖, 所以producer继承的是第一个
print(phone.IMEI, phone.producer, phone.nfc_type, phone.rc_type)
