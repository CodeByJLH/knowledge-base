# 1. 登录

## 1.1 登录语法格式

```sql
-- 语法
mysql -h 主机名 -P 端口号 -u 用户名 -p密码
/*
注意事项: 
-p与密码之间不能有空格, 其他参数名与参数值之间可以有空格也可以没有空格。
密码建议在下一行输入, 保证安全。
客户端和服务器在同一台机器上, 所以输入localhost或者IP地址127.0.0.1。同时, 因为是连接本机: -hlocalhost就可以省略, 如果端口号没有修改: -P3306也可以省略。简写成: mysql -u root -p
*/
```



## 1.2 版本信息

```sql
-- 连接成功后, 有关于MySQL Server服务版本的信息, 还有第几次连接的id标识。

-- 也可以在命令行通过以下方式获取MySQL Server服务版本的信息
mysql -V 或  mysql --version

-- 或登录后, 通过以下方式查看当前版本信息
select version();
```



## 1.3 修改密码

```sql
ALTER USER 'root'@'localhost' IDENTIFIED BY '新密码';
```



## 1.4 退出登录

```sql
exit
或
quit
```



# 2. 编码设置

## 2.1 MySQL5.7版

### 2.1.1 查看编码

```sql
-- 查看MySQL支持哪些编码
show character set;

-- 查看编码命令, 默认字符集为latin1
show variables like 'character_%';
show variables like 'collation_%';
```



### 2.1.2 设置编码

```sql 
-- 修改完编码需要重启服务

[mysql] #大概在63行左右, 在其下添加
...
default-character-set=utf8 #默认字符集
[mysqld] # 大概在76行左右, 在其下添加
...
character-set-server=utf8
collation-server=utf8_general_ci
```

> 注意: 建议修改配置文件使用notepad++等高级文本编辑器, 使用记事本等软件打开修改后可能会 导致文件编码修改为"含BOM头"的编码, 从而服务重启失败。



## 2.2 MySQL8.0版

```sql
在MySQL 8.0版本之前, 默认字符集为latin1, utf8字符集指向的是utf8mb3。网站开发人员在数据库设计的时候往往会将编码修改为utf8字符集。如果遗忘修改默认的编码, 就会出现乱码的问题。从MySQL 8.0开始, 数据库的默认编码改为 utf8mb4 , 从而避免了上述的乱码问题。
```



# 3. MySQL目录结构和源码获取

## 3.1 目录结构

| MySQL的目录结构                             |                                      |
| ------------------------------------------- | ------------------------------------ |
| bin目录                                     | 所有MySQL的可执行文件。如: mysql.exe |
| MySQLInstanceConfig.exe                     | 数据库的配置向导, 在安装时出现的内容 |
| data目录                                    | 统数据库所在的目录                   |
| my.ini文件                                  | MySQL的主要配置文件                  |
| c:\ProgramData\MySQL\MySQL Server 8.0\data\ | 用户创建的数据库所在的目录           |



## 3.2 源码获取

首先, 你要进入 MySQL下载界面。 这里你不要选择用默认的"Microsoft Windows", 而是要通过下拉栏,  找到"Source Code", 在下面的操作系统版本里面,  选择 Windows(Architecture Independent), 然后点 击下载。 接下来, 把下载下来的压缩文件解压, 我们就得到了 MySQL 的源代码。 MySQL 是用 C++ 开发而成的, 简单介绍一下源代码的组成。 mysql-8.0.22 目录下的各个子录, 包含了 MySQL 各部分组件的源代码: 

- sql 子目录是 MySQL 核心代码
- libmysql 子目录是客户端程序 API
- mysql-test 子目录是测试工具
- mysys 子目录是操作系统相关函数和辅助函数



# 4. 常见问题

## 4.1 图形化工具连接问题

概述: 有些图形界面工具, 特别是旧版本的图形界面工具, 在连接MySQL8时出现"Authentication plugin 'caching_sha2_password' cannot be loaded"错误。

原因: 出现这个原因是MySQL8之前的版本中加密规则是mysql_native_password, 而在MySQL8之后, 加密规则是caching_sha2_password。

解决方法: 

- 第1种是升级图形界面工具版本
- 第2种是把MySQL8 用户登录密码加密规则还原成mysql_native_password

```sql
-- 第2种解决方法演示
-- 用命令行登录MySQL数据库之后, 执行如下命令修改用户密码加密规则并更新用户密码, 这里修改用户名为"root@localhost"的用户密码规则为"mysql_native_password", 密码值为"1234"

# 使用mysql数据库
USE mysql;
# 修改'root'@'localhost'用户的密码规则和密码
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '1234';
# 刷新权限
FLUSH PRIVILEGES;
```



## 4.2 重置root密码

```sql
-- 1. 通过任务管理器或者服务管理, 关掉mysqld(服务进程) 

-- 2. 通过命令行+特殊参数开启
mysqld mysqld -- defaults-file="my.ini文件路径" --skip-grant-tables 

-- 3. 此时, mysqld服务进程已经打开。并且不需要权限检查 

-- 4. mysql -uroot 无密码登陆服务器。另启动一个客户端进行 

-- 5. 修改权限表
(1)use mysql;
(2)update user set authentication_string=password('新密码') where user='root' and Host='localhost';
(3)flush privileges; 

-- 6. 通过任务管理器, 关掉mysqld服务进程。 

-- 7. 再次通过服务管理, 打开mysql服务。 

-- 8. 即可用修改后的新密码登陆。
```

