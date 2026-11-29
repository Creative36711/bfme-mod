@echo off
chcp 65001 >nul
title BFME map bridge - update
set "AGENT="
for %%D in ("%USERPROFILE%\bfme-mod" "C:\Projects\bfme-mod" "%~dp0") do if not defined AGENT if exist "%%~D\agent\bfme-agent.ps1" set "AGENT=%%~D\agent\bfme-agent.ps1"
if not defined AGENT (
    echo   Agent files not found. Run install.bat first.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%AGENT%" update
echo.
pause
