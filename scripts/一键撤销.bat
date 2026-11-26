@echo off
chcp 65001 >nul
title 冒险岛 - 撤销转发
net session >nul 2>&1
if errorlevel 1 (
    echo 请右键 - 以管理员身份运行
    pause
    exit /b 1
)
netsh interface portproxy delete v4tov4 listenaddress=127.0.0.1 listenport=8484
echo [√] 已撤销
pause
