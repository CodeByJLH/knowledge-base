:: 基本语法, if %变量% 比较符 目标值 ( 执行的操作 ) else ( 否则执行的操作 )

:: 比较符
:: EQU: 等于 (Equal)
:: NEQ: 不等于 (Not Equal)
:: LSS: 小于 (Less Than)
:: LEQ: 小于或等于 (Less or Equal)
:: GTR: 大于 (Greater Than)
:: GEQ: 大于或等于 (Greater or Equal)

:: 注意:  为什么不用 > 或 < 因为在 CMD 里, 
:: 这两个符号是用来导出文件(重定向)的。如果你写 if %a% > 10, 
:: 电脑会以为你想把 if %a% 的结果存进一个名为 10 的文件里, 直接报错。

:: ( 必须和 if 在同一行。else 必须被两个括号夹在中间。") else ("

:: --- 数字判断练习 ---
@echo off

:: 在读括号里的代码时, 先别急着替换变量的值。等真正执行到那一行时, 再去查这个变量现在是多少
setlocal enabledelayedexpansion

set /p age=请输入你的年龄: 

:: 变量加引号, "%age%" 比写成 %age% 稳健得多。如果变量是空的(用户啥也没填就回车了), 没引号会导致脚本直接崩溃。
:: 你可以加上 not 来表达"如果不...", (if not "%age%" GEQ 18)
if "%age%" GEQ 18 (
    echo [权限] 你已成年, 可以运行高级指令。
) else (
    echo [权限] 未成年人, 部分敏感操作已锁定。
    set /a yearsToWait=18-%age%

    :: 使用 !变量名! 的两个前提条件
    :: 脚本开头必须有这一行: setlocal enabledelayedexpansion
    :: 身处代码块内部: 通常是在 IF 的括号 ( ) 或者 FOR 循环的括号里
    echo 你还需要等待 !yearsToWait! 年。
)

pause