@echo off
chcp 65001 >nul
title BFME map bridge - setup
if not exist "%~dp0agent\build-agent.ps1" (
    echo   Agent files not found next to this bat. Run install.bat first.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0agent\build-agent.ps1" setup %*
echo.
if errorlevel 1 pause
