@echo off
chcp 65001 >nul
title 冒险岛 - 连接到服务器
echo ========================================
echo   把 127.0.0.1:8484 指向远程服务器
echo ========================================
echo.

net session >nul 2>&1
if errorlevel 1 (
    echo [!] 需要管理员权限
    echo     右键这个文件 - 以管理员身份运行
    echo.
    pause
    exit /b 1
)

set SERVER_IP=CHANGE_ME
set SERVER_PORT=8484

netsh interface portproxy delete v4tov4 listenaddress=127.0.0.1 listenport=%SERVER_PORT% >nul 2>&1
netsh interface portproxy add v4tov4 listenaddress=127.0.0.1 listenport=%SERVER_PORT% connectaddress=%SERVER_IP% connectport=%SERVER_PORT%

if errorlevel 1 (
    echo [x] 配置失败
) else (
    echo [√] 配置成功 -^> %SERVER_IP%:%SERVER_PORT%
    echo.
    netsh interface portproxy show all
    echo.
    echo 现在可以启动客户端了
)
echo.
pause
