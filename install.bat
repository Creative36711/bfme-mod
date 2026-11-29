@echo off
chcp 65001 >nul
title BFME map bridge - install
echo.
echo   Установка моста BFME
echo   ====================
echo.
where powershell >nul 2>nul
if errorlevel 1 (
    echo   Не найден PowerShell — что-то не так с системой.
    pause
    exit /b 1
)
echo   Скачиваю и запускаю setup...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$z=Join-Path $env:TEMP 'bfme-src.zip';" ^
  "$d=Join-Path $env:TEMP 'bfme-boot';" ^
  "Invoke-WebRequest 'https://codeload.github.com/Creative36711/bfme-mod/zip/refs/heads/main' -OutFile $z -UseBasicParsing;" ^
  "if(Test-Path $d){Remove-Item $d -Recurse -Force};" ^
  "Expand-Archive $z $d -Force;" ^
  "$root=(Get-ChildItem $d -Directory | Select-Object -First 1).FullName;" ^
  "$s=Join-Path $root 'agent\setup.ps1';" ^
  "& powershell -NoProfile -ExecutionPolicy Bypass -File $s"

if errorlevel 1 (
    echo.
    echo   Что-то пошло не так. Смотри текст выше.
    echo.
    pause
)
