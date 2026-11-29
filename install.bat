@echo off
chcp 65001 >nul
title Desktop Bridge - install
echo.
echo   Desktop Bridge - one time install
echo   ================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $c=@((Join-Path $env:USERPROFILE 'bfme-mod'), 'C:\Projects\bfme-mod'); $t=$null; foreach ($p in $c) { if ((Test-Path (Join-Path $p 'bridge\bridge.ps1'))) { $t=$p; break } }; if (-not $t) { $t=Join-Path $env:USERPROFILE 'bfme-mod' }; $z=Join-Path $env:TEMP 'bfme-src.zip'; $d=Join-Path $env:TEMP 'bfme-boot'; Invoke-WebRequest 'https://codeload.github.com/Creative36711/bfme-mod/zip/refs/heads/main' -OutFile $z -UseBasicParsing; if (Test-Path $d) { Remove-Item $d -Recurse -Force }; Expand-Archive $z $d -Force; $root=(Get-ChildItem $d -Directory | Select-Object -First 1).FullName; if (-not (Test-Path $t)) { New-Item -ItemType Directory -Path $t -Force | Out-Null }; if (Test-Path (Join-Path $t '.git')) { git -C $t pull --ff-only 2>$null } else { Copy-Item (Join-Path $root '*') $t -Recurse -Force }; if (-not (Test-Path (Join-Path $t 'bridge\bridge.ps1'))) { throw 'download incomplete' }; Write-Host ''; Write-Host ('  code: ' + $t) -ForegroundColor Green"
if errorlevel 1 (
    echo.
    echo   Download failed. Check the internet connection and try again.
    pause
    exit /b 1
)
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c=@((Join-Path $env:USERPROFILE 'bfme-mod'), 'C:\Projects\bfme-mod'); foreach ($p in $c) { if (Test-Path (Join-Path $p 'bridge\bridge.ps1')) { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $p 'bridge\bridge.ps1') setup; exit $LASTEXITCODE } }"
if errorlevel 1 pause
