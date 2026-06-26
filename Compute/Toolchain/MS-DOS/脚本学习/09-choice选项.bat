@echo off
cls
echo ===========================================
echo            高级系统维护工具
echo ===========================================
echo.
echo     [1] 检测磁盘 (CHKDSK)
echo     [2] 扫描文件 (SFC)
echo     [3] 退出程序
echo.

:: 使用 CHOICE 限制只能输入 1, 2, 3, 按 1 返回 1, 按 2 返回 2, 按 3 返回 3
choice /c 123 /m "请选择您的操作: "

:: 这里的判断顺序：建议从大往小写，或者用 ==
:: 如果从小往大写, 无论按1, 2, 3，这句都会执行，因为都 >= 1
if errorlevel 3 goto exit_program
if errorlevel 2 goto sfc_scan
if errorlevel 1 goto chkdsk_run

:: 使用 == (全等于) 语法, 不需要考虑顺序
:: if "%errorlevel%"=="1" goto op1
:: if "%errorlevel%"=="3" goto op3
:: if "%errorlevel%"=="2" goto op2


:chkdsk_run
echo 正在启动磁盘检查...
:: 这里放实际命令
pause
goto exit_program

:sfc_scan
echo 正在启动系统文件扫描...
:: 这里放实际命令
pause
goto exit_program

:exit_program
echo 感谢使用，再见！
pause
exit