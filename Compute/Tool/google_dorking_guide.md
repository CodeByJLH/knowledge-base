# 搜索引擎情报挖掘：从基础语法到深度系统渗透

> **免责声明 / Legal Notice**
>
> 本文档仅供授权渗透测试、漏洞赏金研究、以及企业安全自查使用。
> 对**任何未经授权的目标**使用本文所述技术，在大多数司法管辖区均构成违法行为（包括但不限于《计算机欺诈和滥用法》CFAA、《网络安全法》等）。
> **在使用任何主动探测手段前，请确保持有书面授权。**

---

## 目录

1. [全量操作符语法手册](#1-全量操作符语法手册)
2. [深度渗透逻辑与场景](#2-深度渗透逻辑与场景)
3. [授权测试中的自动化方法](#3-授权测试中的自动化方法)
4. [纵深防御实战](#4-纵深防御实战)
5. [参考资源](#5-参考资源)

---

## 1. 全量操作符语法手册

### 1.1 核心操作符一览

| 操作符 | 作用域 | 描述 |
|--------|--------|------|
| `site:` | 域名/IP | 限定搜索结果在指定站点范围内 |
| `inurl:` | URL 路径 | URL 中必须包含指定字符串 |
| `intitle:` | 页面标题 | `<title>` 标签中包含指定字符串 |
| `filetype:` / `ext:` | 文件扩展名 | 限定文件类型（两者等效） |
| `intext:` | 页面正文 | 页面可见文本中包含字符串 |
| `allinurl:` | URL 路径 | URL 中必须包含**所有**指定词 |
| `allintitle:` | 页面标题 | 标题中必须包含**所有**指定词 |
| `allintext:` | 页面正文 | 正文中必须包含**所有**指定词 |
| `related:` | 域名 | 查找与指定网站内容相似的站点 |
| `cache:` | 域名/URL | 查看 Google 的缓存快照 |
| `link:` | 域名 | 查找链接到指定 URL 的页面（已大幅限制） |
| `*` | 通配符 | 匹配任意单词 |
| `-` | 排除符 | 从结果中排除包含该词的页面 |
| `OR` / `\|` | 逻辑或 | 匹配两个条件之一 |
| `"..."` | 精确匹配 | 强制精确短语匹配 |

---

### 1.2 `site:` — 域名限定

```
# 基础：搜索某组织所有可索引页面
site:example.com

# 进阶：子域名枚举（通配符）
site:*.example.com -www

# 深度：限定子域名 + 排除已知公开资产，挖掘非预期暴露页面
site:*.example.com -site:www.example.com -site:mail.example.com
```

> **原理**：`-site:` 可逐步剥离已知资产，剩余结果往往是被遗忘的测试环境或第三方托管页面。

---

### 1.3 `inurl:` — URL 路径探测

```
# 基础：查找 URL 中含 admin 的页面
inurl:admin site:example.com

# 进阶：查找特定路径组合
inurl:/wp-admin/admin-ajax.php

# 深度：精准定位管理后台登录页（组合 intitle）
inurl:"/admin/login" intitle:"Login" site:example.com
```

---

### 1.4 `intitle:` — 页面标题匹配

```
# 基础：查找默认 Apache 测试页
intitle:"Apache2 Ubuntu Default Page"

# 进阶：查找开放目录列表
intitle:"Index of /" intext:"Parent Directory"

# 深度：特定版本指纹识别
intitle:"phpMyAdmin" intext:"Welcome to phpMyAdmin" inurl:phpmyadmin
```

---

### 1.5 `filetype:` / `ext:` — 文件类型筛选

```
# 基础：定位 PDF 文档
filetype:pdf site:example.com

# 进阶：搜索配置文件
filetype:env OR filetype:cfg OR filetype:ini site:example.com

# 深度：数据库备份文件
filetype:sql intext:"INSERT INTO" intext:"password"
```

---

### 1.6 `intext:` — 正文内容匹配

```
# 基础：查找包含特定错误信息的页面（框架指纹）
intext:"Warning: mysql_connect()" filetype:php

# 进阶：查找暴露凭据的配置文件
intext:"DB_PASSWORD" filetype:env

# 深度：精准定位 AWS 密钥泄露
intext:"AKIA" filetype:txt OR filetype:log OR filetype:cfg
```

---

### 1.7 `allinurl:` — 多词 URL 匹配

```
# 基础
allinurl: admin login

# 进阶：查找包含路径层级的特定端点
allinurl: /api/v1/users admin

# 深度：开放重定向探测
allinurl: redirect= http site:example.com
```

---

### 1.8 通配符 `*` 与逻辑符

```
# 通配符：匹配标题中任意格式的版本号
intitle:"Apache * Server at *"

# OR 逻辑：同时搜索多种管理面板路径
inurl:"/manager/html" OR inurl:"/admin/console" OR inurl:"/jmx-console"

# 组合逻辑：多类型配置文件泄露
filetype:xml OR filetype:conf OR filetype:cnf intext:"password"
```

---

## 2. 深度渗透逻辑与场景

> **前置条件**：以下所有 Dork 示例均应仅在**持有书面授权**的目标范围内使用，或在公开漏洞赏金计划（如 HackerOne、Bugcrowd）的 scope 内使用。

---

### 2.1 基础设施与中间件控制台

#### 2.1.1 JBoss / WildFly

```
# JMX Console（JBoss 4.x 默认未授权）
inurl:"/jmx-console" intitle:"JBoss Management Console"

# 部署管理接口
inurl:"/admin-console" intitle:"Administration Console - JBoss"
```

**漏洞点**：老版本 JBoss 的 `/jmx-console` 无需认证，攻击者可直接调用 `MainDeployer` 部署恶意 WAR 包（CVE-2007-1036、CVE-2010-0738）。

---

#### 2.1.2 Jenkins

```
# 查找暴露 Script Console 的 Jenkins 实例
intitle:"Dashboard [Jenkins]" inurl:"/jenkins"

# 查找允许匿名脚本执行的端点
inurl:"/jenkins/script" intitle:"Script Console"
```

**漏洞点**：`/script` 路径提供 Groovy 执行环境，若 Jenkins 未启用认证，可直接执行操作系统命令（实际等同于 RCE）。

---

#### 2.1.3 Docker Registry

```
# 查找开放的 Docker Registry API
inurl:"/v2/_catalog" intitle:"" -site:docker.com

# 或通过 JSON 响应特征
intext:"{\"repositories\":[" inurl:"/v2/_catalog"
```

**漏洞点**：Docker Registry v2 API 若未配置认证，`/v2/_catalog` 直接列出所有镜像仓库，`/v2/{name}/tags/list` 可枚举 tag，进而拉取含源码或凭据的镜像层。

---

#### 2.1.4 Kubernetes Dashboard

```
# 暴露的 K8s Dashboard
intitle:"Kubernetes Dashboard" inurl:"/api/v1/namespaces"

# 通过默认端口特征
inurl:":8001/api" intitle:"Kubernetes"
```

**漏洞点**：K8s Dashboard 若未启用 RBAC 或以 `cluster-admin` 运行，可直接通过 Web UI 创建特权 Pod，实现节点逃逸（参考 Tesla 2018 K8s 攻击事件）。

---

### 2.2 数据库与敏感配置文件

#### 2.2.1 SQL 数据库备份

```
# 公开可访问的 SQL 转储文件
filetype:sql intext:"CREATE TABLE" intext:"INSERT INTO"

# 含用户表的备份（高价值）
filetype:sql intext:"INSERT INTO `users`" intext:"password"

# 限定目标
filetype:sql site:example.com
```

---

#### 2.2.2 phpMyAdmin

```
# 默认路径 + 版本标题指纹
intitle:"phpMyAdmin" inurl:"/phpmyadmin" "Welcome to phpMyAdmin"

# 查找具体版本（配合 CVE 查询）
intitle:"phpMyAdmin" intext:"phpMyAdmin 4.6" OR intext:"phpMyAdmin 4.7"
```

---

#### 2.2.3 .env 环境配置文件

```
# 直接暴露在 Web 根目录的 .env 文件
filetype:env intext:"APP_KEY" OR intext:"DB_PASSWORD"

# Laravel 框架特征
filetype:env intext:"APP_KEY=base64:"

# 含云服务凭据
filetype:env intext:"AWS_SECRET_ACCESS_KEY" OR intext:"STRIPE_SECRET"
```

**典型内容**：数据库连接字符串、API 密钥、JWT 签名密钥、邮件服务 SMTP 凭据。

---

#### 2.2.4 .git 目录泄露

```
# Git 配置文件直接暴露
inurl:"/.git/config" intext:"[core]"

# HEAD 文件特征（确认目录可列）
inurl:"/.git/HEAD" intext:"ref: refs/heads/"
```

**危害链**：通过 `/.git/config` → `/.git/FETCH_HEAD` → `/.git/refs/` → `/.git/objects/` 可完整重建源代码仓库（工具：`git-dumper`）。

---

#### 2.2.5 SSH 私钥文件

```
# id_rsa 私钥
filetype:pem intext:"BEGIN RSA PRIVATE KEY"

# 通用私钥（包含 EC、OpenSSH 格式）
intext:"BEGIN OPENSSH PRIVATE KEY" filetype:txt OR filetype:pem OR filetype:key

# 限定目标
intext:"BEGIN RSA PRIVATE KEY" site:example.com
```

---

### 2.3 指纹识别与版本漏洞定位

#### 2.3.1 框架错误信息指纹

```
# PHP 错误暴露路径
intext:"Fatal error: Uncaught" filetype:php

# Django 调试模式（DEBUG=True）
intext:"Django Version" intext:"Traceback" intitle:"Page not found"

# Spring Boot Whitelabel Error
intitle:"Whitelabel Error Page" intext:"This application has no explicit mapping"

# Ruby on Rails
intext:"RuntimeError" intext:"app/controllers" intext:"Ruby on Rails"
```

---

#### 2.3.2 默认凭据页面（版本指纹）

```
# Tomcat Manager（含版本号）
intitle:"Apache Tomcat" intext:"Apache Tomcat/8" OR intext:"Apache Tomcat/7"

# Grafana 默认登录（早期版本未授权读取漏洞 CVE-2021-43798）
intitle:"Grafana" inurl:"/login" intext:"Grafana v8"

# Elasticsearch（无认证节点）
inurl:":9200/_cat/indices" intext:"green"
```

---

#### 2.3.3 服务器响应头指纹（间接定位）

由于 Google 不直接索引 HTTP 响应头，可通过以下方式间接利用：

```
# Nginx 版本泄露于错误页
intitle:"404 Not Found" intext:"nginx/1.14" OR intext:"nginx/1.16"

# OpenSSL 版本暴露
intext:"SSL_ERROR_RX_RECORD_TOO_LONG" site:example.com

# IIS 版本
intitle:"IIS Windows Server" intext:"Microsoft-IIS/8.5"
```

---

### 2.4 影子资产挖掘

"影子资产"（Shadow Assets）指企业遗忘的测试站点、第三方外包站点、过期活动页面等。

#### 策略一：子域名剥离法

```
# 先锁定已知域
site:*.example.com

# 逐步排除已知主资产，保留尾部异常子域
site:*.example.com
  -site:www.example.com
  -site:mail.example.com
  -site:api.example.com
  -site:cdn.example.com
```

残余结果通常包含：`dev.example.com`、`staging.example.com`、`test-2019.example.com`。

---

#### 策略二：品牌关键词 + 非官方域

```
# 外包或代建站点往往有独立域名但含品牌信息
intext:"Copyright 2023 ExampleCorp" -site:example.com

# 活动专题站
intitle:"ExampleCorp Annual Event" -site:example.com

# 老旧营销活动页（含版权年份过滤）
intext:"© 2018 Example Inc" OR intext:"© 2019 Example Inc" -site:example.com
```

---

#### 策略三：第三方 SaaS 集成暴露

```
# Atlassian / Jira 公开实例
site:*.atlassian.net intext:"example.com"

# GitHub 仓库中的内部信息泄露
site:github.com intext:"example.com" intext:"password" OR intext:"token" OR intext:"secret"

# 公开的 Postman Collections（含 API 端点和凭据）
site:postman.com intext:"example.com" intext:"Authorization"
```

---

## 3. 授权测试中的自动化方法

> **重要声明**：本节内容仅适用于对自有资产或持有书面授权目标进行的安全评估。
> 绕过搜索引擎的速率限制措施违反服务条款（ToS），不在本指南讨论范围内。

---

### 3.1 合规自动化框架

在**授权范围内**进行批量 Dork 查询时，推荐使用以下合规途径：

#### Google Custom Search API（官方途径）

```python
# 通过 Google Custom Search JSON API 进行授权查询
# 申请地址：https://developers.google.com/custom-search/v1/overview
# 限制：每日 100 次免费查询，商业配额可扩展

import requests

API_KEY = "YOUR_GOOGLE_API_KEY"  # 需在 Google Cloud Console 申请
CSE_ID  = "YOUR_CSE_ID"          # 自定义搜索引擎 ID

def google_dork(query: str, num: int = 10) -> list:
    url = "https://www.googleapis.com/customsearch/v1"
    params = {
        "key": API_KEY,
        "cx":  CSE_ID,
        "q":   query,
        "num": num,
    }
    resp = requests.get(url, params=params, timeout=10)
    resp.raise_for_status()
    return [item["link"] for item in resp.json().get("items", [])]

# 示例：查找自有目标的 .env 暴露
results = google_dork('filetype:env site:example.com')
for url in results:
    print(url)
```

---

#### 集成现有授权渗透测试工具链

| 工具 | 用途 | 授权查询来源 |
|------|------|-------------|
| [theHarvester](https://github.com/laramies/theHarvester) | 被动信息收集，支持多搜索引擎 | Bing API、SecurityTrails |
| [ReconFTW](https://github.com/six2dez/reconftw) | 全流程侦察自动化框架 | 使用官方 API |
| [Shodan CLI](https://cli.shodan.io/) | 互联网设备搜索（非 Google） | 官方 Shodan API |
| [FOFA](https://fofa.info/) | 网络空间测绘（非 Google） | 官方 FOFA API |
| [gau](https://github.com/lc/gau) | 从多源获取已知 URL | Wayback Machine、OTX |

---

### 3.2 Dork 批量管理最佳实践

```bash
# 将 Dork 库存储为文本文件，配合 API 脚本批量执行
# dorks_infra.txt 示例
intitle:"Jenkins" inurl:"/script"
inurl:"/jmx-console" intitle:"JBoss"
inurl:"/.git/config" intext:"[core]"
filetype:env intext:"DB_PASSWORD"

# 配合 theHarvester（示例，需替换为真实目标）
theHarvester -d example.com -b google -l 200
```

---

## 4. 纵深防御实战

### 4.1 Web 服务器层配置加固

#### 4.1.1 Nginx — 彻底清除版本指纹

```nginx
# /etc/nginx/nginx.conf

http {
    # 1. 隐藏版本号（最基础）
    server_tokens off;

    # 2. 自定义 Server 响应头（需 nginx-headers-more 模块）
    # more_set_headers "Server: ";          # 置空
    # more_set_headers "Server: Apache";   # 或设为误导值

    # 3. 禁止目录列表（防 "Index of /" Dork）
    autoindex off;

    # 4. 保护敏感文件路径（.git、.env、备份文件）
    location ~ /\.(git|svn|hg|env|htpasswd|htaccess) {
        deny all;
        return 404;
    }

    location ~ \.(sql|bak|backup|old|orig|swp|log)$ {
        deny all;
        return 404;
    }

    # 5. 禁止暴露 PHP 错误信息（需配合 php.ini）
    fastcgi_hide_header X-Powered-By;
    proxy_hide_header X-Powered-By;
}
```

#### 4.1.2 Apache — 版本与模块指纹清除

```apache
# /etc/apache2/conf-enabled/security.conf

# 隐藏版本号和 OS 信息
ServerTokens Prod
ServerSignature Off

# 禁止目录浏览
Options -Indexes

# 通过 .htaccess 保护敏感路径（或在主配置中设置）
<FilesMatch "^(\.env|\.git|\.htpasswd|.*\.sql|.*\.bak|.*\.log)">
    Require all denied
</FilesMatch>

# 隐藏 X-Powered-By（PHP 框架）
Header unset X-Powered-By
Header always unset X-Powered-By
```

#### 4.1.3 IIS — 响应头管理

```xml
<!-- web.config -->
<configuration>
  <system.webServer>
    <httpProtocol>
      <customHeaders>
        <remove name="X-Powered-By" />
        <remove name="Server" />
      </customHeaders>
    </httpProtocol>
    <security>
      <requestFiltering>
        <!-- 阻止访问敏感扩展名 -->
        <fileExtensions>
          <add fileExtension=".env" allowed="false" />
          <add fileExtension=".sql" allowed="false" />
          <add fileExtension=".bak" allowed="false" />
          <add fileExtension=".log" allowed="false" />
        </fileExtensions>
        <!-- 阻止访问 .git 目录 -->
        <hiddenSegments>
          <add segment=".git" />
          <add segment=".svn" />
        </hiddenSegments>
      </requestFiltering>
    </security>
  </system.webServer>
</configuration>
```

---

### 4.2 Robots.txt 的防御局限性与正确配置

#### 核心认知：Robots.txt 不是访问控制机制

```
# Robots.txt 的本质是"礼貌性协议"（robots exclusion protocol）
# 恶意爬虫或攻击者完全无视此文件
# 更危险的是：Robots.txt 的 Disallow 条目会明确告知攻击者哪些路径存在
```

**典型的反模式（避免这样写）：**

```
# 错误示范：这等于告诉攻击者你有 /admin 和 /backup
User-agent: *
Disallow: /admin/
Disallow: /backup/
Disallow: /internal-api/
```

**正确策略：**

```
# 正确示范：仅公开非敏感路径，或完全不在 Robots.txt 中透露敏感路径
User-agent: *
Disallow: /          # 完全不索引（适合内网工具）

# 或：仅允许索引公开内容
User-agent: *
Allow: /public/
Allow: /blog/
Disallow: /          # 其余全部禁止，但不列举具体路径
```

> **结论**：真正的敏感路径保护依赖服务器级访问控制（见 4.1），而非 Robots.txt。

---

### 4.3 Meta Tags 的防御作用与局限

```html
<!-- 在公开内容中阻止 Google 索引和缓存 -->
<meta name="robots" content="noindex, nofollow, noarchive, nosnippet">

<!--
    noindex    - 不索引此页面
    nofollow   - 不追踪页面内的链接
    noarchive  - 不存储缓存快照（防 cache: Dork）
    nosnippet  - 不显示摘要片段
-->
```

**局限性分析：**

| 机制 | 有效场景 | 无效场景 |
|------|---------|---------|
| `noindex` | 阻止主流搜索引擎索引 | 页面已被缓存后添加；第三方存档（Wayback Machine） |
| `noarchive` | 防止 `cache:` Dork 命中 | 已存在的历史快照 |
| Robots.txt | 引导合规爬虫 | 恶意爬虫、漏洞扫描器 |
| 服务器 `deny` | **唯一真正的访问控制** | 需正确配置，无绕过 |

---

### 4.4 主动防御：Google Search Console 监控

```
# 使用 Google Search Console 定期自查
# 路径：Search Console → 索引 → 已编入索引的网页

# 检查点：
# 1. 是否有非预期的子域名出现在索引中
# 2. 是否有 /admin、/api、/.git 路径被索引
# 3. 是否有 .env、.sql、.log 等文件被索引

# 发现后操作：
# 1. 立即在服务器层面封锁（deny all）
# 2. 使用 Search Console 的"移除 URL"工具请求紧急去索引
# 3. 修复根本原因（文件权限、Nginx/Apache 配置）
```

---

### 4.5 防御检查清单

```
安全配置 Checklist
==================
服务器配置
  ☐ 关闭 server_tokens / ServerTokens（不暴露版本号）
  ☐ 关闭目录列表（autoindex off / Options -Indexes）
  ☐ 服务器层面 deny 所有 .git、.env、.sql、.bak 路径
  ☐ 移除 X-Powered-By、X-Generator 等信息泄露响应头

应用层
  ☐ 关闭生产环境的调试模式（DEBUG=False）
  ☐ 自定义错误页（不暴露框架栈信息）
  ☐ 数据库备份文件不存放在 Web 根目录
  ☐ 源码仓库（.git）不部署到 Web 服务器根目录

索引控制
  ☐ 敏感子域名/路径通过服务器 IP 或 VPN 访问，不暴露公网
  ☐ 使用 noindex + 服务器 deny 双重保护管理界面
  ☐ 定期使用 Google Search Console 审计已索引页面

凭据管理
  ☐ 私钥文件（id_rsa、*.pem）永远不进入代码仓库
  ☐ 使用 .gitignore 明确排除 .env、配置文件
  ☐ 旧版本凭据定期轮换（即使未确认泄露）
```

---

## 5. 参考资源

| 资源 | 类型 | 说明 |
|------|------|------|
| [Exploit-DB Google Hacking Database (GHDB)](https://www.exploit-db.com/google-hacking-database) | 公开数据库 | 社区维护的 Dork 数据库，分类完善 |
| [OWASP Testing Guide - OTG-INFO-001](https://owasp.org/www-project-web-security-testing-guide/) | 标准文档 | 信息收集测试标准方法论 |
| [Google Search Operators 官方文档](https://support.google.com/websearch/answer/2466433) | 官方文档 | Google 官方支持的操作符列表 |
| [Shodan.io](https://www.shodan.io) | 工具平台 | 互联网设备搜索引擎（补充 Google Dorking） |
| [FOFA](https://fofa.info) | 工具平台 | 中文网络空间测绘平台 |
| [Have I Been Pwned](https://haveibeenpwned.com) | 检查工具 | 凭据泄露验证 |
| [gitallsecrets](https://github.com/anshumanbh/git-all-secrets) | 工具 | Git 仓库密钥扫描（自有代码审计） |
| [truffleHog](https://github.com/trufflesecurity/trufflehog) | 工具 | 高熵字符串/密钥检测（自有代码审计） |

---

*文档版本：v1.0 | 最后更新：2025 | 仅供授权安全研究使用*
