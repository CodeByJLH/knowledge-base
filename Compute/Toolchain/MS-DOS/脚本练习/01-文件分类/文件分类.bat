@echo off
setlocal enabledelayedexpansion

:: 创建文件夹（加了 2>nul 是为了如果文件夹已存在不报错）
md Images Docs Others 2>nul

echo 正在分类处理文件...

:: 处理图片
if exist *.jpg move *.jpg Images\
if exist *.png move *.png Images\

:: 处理文档
if exist *.txt move *.txt Docs\
if exist *.docx move *.docx Docs\

:: 处理其他（排除脚本本身 .bat）
for %%f in (*.*) do (
    if not "%%~xf"==".bat" (
        if not "%%~af"=="d" (
            move "%%f" Others\
        )
    )
)

echo 分类完成！
pause