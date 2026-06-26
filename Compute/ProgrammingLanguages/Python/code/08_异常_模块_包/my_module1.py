def add(a, b):
    print(a + b)


def sub(a, b):
    print(a - b)


def test(a, b):
    print(a / b)


# __name__是Python中一个隐含的变量它代表了模块的名字
# 只有被Python解释器直接执行的模块的名字才是__main__
if __name__ == '__main__':
    test(4, 2)


__all__ = ['add']
