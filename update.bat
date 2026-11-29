@echo off
chcp 65001 >nul
title Desktop Bridge - update
set "BRIDGE="
for %%D in ("%~dp0" "%USERPROFILE%\bfme-mod" "C:\Projects\bfme-mod") do if not defined BRIDGE if exist "%%~D\bridge\bridge.ps1" set "BRIDGE=%%~D\bridge\bridge.ps1"
if not defined BRIDGE (
    echo   Bridge files not found. Run install.bat first.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%BRIDGE%" update
echo.
pause
