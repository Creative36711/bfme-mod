@echo off
chcp 65001 >nul
title BFME map (project setup)
echo.
echo   BFME map - setup
echo   ===============
echo.
echo   This is a project on top of Desktop Bridge.
echo   It will set up the bridge itself (once) and then pick the map folder.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $root=(Resolve-Path '%~dp0').Path; $bridge=Join-Path $root 'bridge\bridge.ps1'; if (-not (Test-Path (Join-Path $env:USERPROFILE 'desktop-bridge\config.json'))) { & powershell -NoProfile -ExecutionPolicy Bypass -File $bridge prepare; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; & powershell -NoProfile -ExecutionPolicy Bypass -File $bridge setup"
if errorlevel 1 pause
