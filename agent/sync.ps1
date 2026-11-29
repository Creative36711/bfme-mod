#Requires -Version 5.1
<#
    sync.ps1 — применить правки из git к своей карте, без ожидания агента.
    Это то же самое, что делает команда `sync` из песочницы.

    sync.bat            — применить
    sync.bat -Check     — только показать расхождения (ничего не пишет)
    sync.bat -DryRun    — показать дифф
    sync.bat -Import    — снять манифест с текущих map.ini/map.str и предложить коммит
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$DryRun,
    [switch]$Import
)

$ErrorActionPreference = 'Stop'
$AgentDir = Join-Path $env:USERPROFILE 'bfme-agent'
$ConfigPath = Join-Path $AgentDir 'config.json'

if (-not (Test-Path $ConfigPath)) {
    Write-Host '  Нет конфигурации. Запусти setup.bat' -ForegroundColor Yellow
    Read-Host 'Enter'; exit 1
}
$cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json

$py = if (Get-Command python -ErrorAction SilentlyContinue) { 'python' } else { 'py' }
$cli = Join-Path $cfg.repo_dir 'tools\mapini\cli.py'
if (-not (Test-Path $cli)) { Write-Host "  нет $cli — запусти setup.bat" -ForegroundColor Red; Read-Host 'Enter'; exit 1 }

if (Get-Command git -ErrorAction SilentlyContinue) {
    Write-Host '  обновляю репозиторий...' -ForegroundColor DarkGray
    & git -C $cfg.repo_dir pull --ff-only 2>&1 | Out-Null
}

if ($Import) {
    $out = Join-Path $cfg.repo_dir ("maps\" + $cfg.map_name)
    & $py $cli import --map-dir $cfg.map_dir --out $out --map-name $cfg.map_name
} else {
    $a = @('sync', '--map-dir', $cfg.map_dir, '--src', $cfg.repo_dir, '--map-name', $cfg.map_name)
    if ($Check) { $a += '--check' }
    if ($DryRun) { $a += '--dry-run' }
    & $py $cli @a
}

Write-Host ''
Read-Host '  Enter — закрыть'
