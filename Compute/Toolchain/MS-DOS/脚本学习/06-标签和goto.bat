@echo off

:: 定义标签: 用 冒号+名字（例如 :menu）。它不占用执行时间，只是一个路标。
:start
cls
echo ======= 简易加法器 =======
set /p num1=请输入第一个数字: 
set /p num2=请输入第二个数字: 

set /a result=%num1% + %num2%
echo 计算结果是: %result%
echo.

set /p choice=想再算一次吗? (Y/N): 

:: 执行跳转：用 goto 标签名字, /i 表示不区分大小写
if /i "%choice%"=="Y" goto start
if /i "%choice%"=="N" goto end

:end
echo 谢谢使用，再见！
pause