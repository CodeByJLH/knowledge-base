@echo off
setlocal enabledelayedexpansion

set sum=0
:: (1,1,10) 的意思是：从 1 开始，每次加 1，直到 10
for /L %%n in (1,1,100) do (
    set /a sum=!sum! + %%n
    echo 正在累加 %%n，当前总和: !sum!
)

echo.
echo 最终总和是: !sum!
pause