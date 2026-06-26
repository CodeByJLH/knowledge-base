@echo off
echo 准备执行任务...

call :MyFunction "Hello" "World"

echo 任务完成！
pause
exit /b


:: 你可以把复杂的脚本拆分成不同的"函数"段落，通过 call :标签 来调用。注意标签前必须有冒号。
:: 定义子程序
:MyFunction
echo 我收到的参数 1 是：%~1
echo 我收到的参数 2 是：%~2
goto :eof