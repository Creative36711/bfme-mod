#Requires -Version 5.1
<#
    run.ps1 — агент с настройками из config.json (вызывается run.bat).
    -DryRun  : показать, что бы сделал, но не менять файлы
    -Once    : один опрос и выход
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Once
)

$ErrorActionPreference = 'Stop'
$AgentDir = Join-Path $env:USERPROFILE 'bfme-agent'
$ConfigPath = Join-Path $AgentDir 'config.json'
$AgentPs1 = Join-Path $AgentDir 'bfme-agent.ps1'

if (-not (Test-Path $ConfigPath)) {
    Write-Host ''
    Write-Host '  Нет конфигурации. Запусти setup.bat' -ForegroundColor Yellow
    Write-Host ''
    Read-Host '  Enter — закрыть'
    exit 1
}

$cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json

$params = @{
    Repo        = $(if ($cfg.repo) { $cfg.repo } else { 'Creative36711/bfme-mod' })
    Token       = $cfg.github_token
    MapDir      = $cfg.map_dir
    RepoDir     = $cfg.repo_dir
    MapName     = $(if ($cfg.map_name) { $cfg.map_name } else { 'helms-deep' })
    PollSeconds = $(if ($cfg.poll_seconds) { [int]$cfg.poll_seconds } else { 30 })
}
if ($Once) { $params.Once = $true }
if (-not $DryRun -and $cfg.allow_execution) { $params.AllowExecution = $true }

Write-Host ''
Write-Host '  BFME agent' -ForegroundColor White
Write-Host ("  карта : {0}" -f $params.MapDir) -ForegroundColor DarkGray
Write-Host ("  манифест: {0}\maps\{1}" -f $params.RepoDir, $params.MapName) -ForegroundColor DarkGray
Write-Host ("  режим : {0}" -f $(if ($params.AllowExecution) { 'EXECUTE' } else { 'DRY-RUN' })) -ForegroundColor DarkGray
Write-Host '  Ctrl+C — остановить' -ForegroundColor DarkGray
Write-Host ''

& $AgentPs1 @params
