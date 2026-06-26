import urllib.request

# 下载网页
url_page = 'http://www.baidu.com'

# url代表的是下载的路径  filename文件的名字
urllib.request.urlretrieve(url_page,'baidu.html')

# 下载图片
url_img = 'https://wx3.sinaimg.cn/mw690/002vb8pHly1hilng5017qj622o340e8502.jpg'
urllib.request.urlretrieve(url=url_img, filename='fbb.jpg')

# 下载视频
url_video = 'http://mtw.so/6gU5L8'
urllib.request.urlretrieve(url_video, '1.mp4')
