@echo off
:: 如果你想让脚本算账, 必须加一个 /a 参数(a 代表 Arithmetic, 算术)
:: 在设置变量时就需要加 /a , 否则会被当字符串处理
set /a a=10
set /a b=20

set /a add=%a% + %b%

set /a sub=%a% - %b%

set /a mul=%a% * %b%

:: 如果被除数比除数大会等于0
set /a div=%a% / %b%

echo 10 + 20 的结果是: %add%
echo 10 - 20 的结果是: %sub%
echo 10 * 20 的结果是: %mul%
echo 10 / 20 的结果是: %div%
pause