@echo off
chcp 65001 >nul
title BFME map - sync
if not exist "%USERPROFILE%\bfme-agent\sync.ps1" (
    echo.
    echo   Сначала setup.bat
    echo.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\bfme-agent\sync.ps1" %*
