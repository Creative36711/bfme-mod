@echo off
chcp 65001 >nul
title BFME map bridge - setup
if not exist "%~dp0agent\setup.ps1" (
    echo   Запусти install.bat
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0agent\setup.ps1" %*
if errorlevel 1 pause
