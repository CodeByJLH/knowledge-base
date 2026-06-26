@echo off

:: 定义一个变量叫 userinput, 让用户输入内容, 用 set /p。这个 /p 代表 Prompt(提示)。
set /p userinput=请输入你的名字：

:: 取变量使用方法 %变量名%
echo 欢迎你，%userinput%！

pause