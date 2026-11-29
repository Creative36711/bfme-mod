@echo off
chcp 65001 >nul
title BFME map bridge - status
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\bfme-mod\agent\bfme-agent.ps1" status
echo.
pause
