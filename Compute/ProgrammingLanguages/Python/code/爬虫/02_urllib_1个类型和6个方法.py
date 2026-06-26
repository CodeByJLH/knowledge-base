import urllib.request

# 模拟浏览器向服务器发送请求
response = urllib.request.urlopen('http://www.baidu.com')
# 一个类型, 类型是HTTPResponse
print(type(response))

# 默认是按照一个字节一个字节的去读, 返回5个字节, b'内容',b表示二进制, 返回类型是bytes
content = response.read(5)
print(content)
print(type(content))

# 读取一行, 使用utf-8编码了, 返回的是字符串类型
content = response.readline().decode('utf-8')
print(content)
print(type(content))

# 一行一行的读取, 默认读完, 返回的是列表类型
content = response.readlines(1)
print(content)
print(type(content))

# 返回状态码  如果是200了 那么就证明我们的逻辑没有错
"""
常见的状态码
200（成功） - 服务器成功返回网页
201 （已创建） - 请求成功并且服务器创建了新的资源。
304 （未修改） - 自从上次请求后，请求的网页未修改过。服务器返回此响应时，不会返回网页内容。
400 （错误请求） - 服务器不理解请求的语法。
404（未找到） - 请求的网页不存在
500 （服务器内部错误） - 服务器遇到错误，无法完成请求。
503 （服务不可用）- 服务器目前无法使用（由于超载或停机维护）。通常，这只是暂时状态。
"""
print(response.getcode())

# 返回的是url地址
print(response.geturl())

# 获取是一个状态信息
print(response.getheaders())

# 一个类型 HTTPResponse
# 六个方法 read  readline  readlines  getcode geturl getheaders
