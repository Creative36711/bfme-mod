@echo off
chcp 65001 >nul
title BFME map bridge - setup
if not exist "%~dp0agent\bfme-agent.ps1" (
    echo   Agent files not found here. Run install.bat instead.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0agent\bfme-agent.ps1" setup
if errorlevel 1 pause
