@echo off
chcp 65001 >nul
title BFME map bridge - agent
if not exist "%USERPROFILE%\bfme-agent\run.ps1" (
    echo.
    echo   Сначала запусти setup.bat
    echo.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\bfme-agent\run.ps1" %*
pause
