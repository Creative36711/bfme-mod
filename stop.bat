@echo off
chcp 65001 >nul
title BFME map bridge - stop
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\bfme-mod\agent\bfme-agent.ps1" stop
