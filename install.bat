@echo off
chcp 65001 >nul
title BFME map bridge - install
echo.
echo   Installing BFME map bridge
echo   =========================
echo.
echo   Downloading repository to %%USERPROFILE%%\bfme-mod
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$z=Join-Path $env:TEMP 'bfme-src.zip';" ^
  "$d=Join-Path $env:TEMP 'bfme-boot';" ^
  "$t=Join-Path $env:USERPROFILE 'bfme-mod';" ^
  "Invoke-WebRequest 'https://codeload.github.com/Creative36711/bfme-mod/zip/refs/heads/main' -OutFile $z -UseBasicParsing;" ^
  "if(Test-Path $d){Remove-Item $d -Recurse -Force};" ^
  "Expand-Archive $z $d -Force;" ^
  "$root=(Get-ChildItem $d -Directory | Select-Object -First 1).FullName;" ^
  "if(Test-Path $t){ Copy-Item (Join-Path $root '*') $t -Recurse -Force } else { Move-Item $root $t };" ^
  "if(-not (Test-Path (Join-Path $t 'agent\build-agent.ps1'))){ throw 'download incomplete' };" ^
  "Write-Host ''; Write-Host ('  OK: ' + $t) -ForegroundColor Green; Write-Host '';" ^
  "& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $t 'agent\build-agent.ps1') setup"

if errorlevel 1 (
    echo.
    echo   Something went wrong. See the text above.
    echo.
    pause
)
