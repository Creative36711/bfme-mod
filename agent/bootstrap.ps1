# BFME build bridge — one-line bootstrap
# =====================================
# Run this from an ordinary PowerShell window (no admin needed).
#
#   irm https://raw.githubusercontent.com/Creative36711/bfme-mod/arena/2c72f09e-bfme-mod/agent/bootstrap.ps1 -OutFile "$env:TEMP\bfme-bootstrap.ps1"
#   powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\bfme-bootstrap.ps1"
#
# Steps performed:
#   1. probe the local toolchain (PowerShell, python, git, BFME folder)
#   2. ask for a GitHub token if $env:BFME_GITHUB_TOKEN is empty
#   3. download the bridge agent into %USERPROFILE%\bfme-agent
#   4. run a self test (repo read + write to agent-results)
#
# No tool is installed, nothing is written to the registry.

[CmdletBinding()]
param(
    [string]$Repo    = 'Creative36711/bfme-mod',
    [string]$Ref     = 'arena/2c72f09e-bfme-mod',
    [string]$Token   = $env:BFME_GITHUB_TOKEN,
    [switch]$Install,
    [switch]$Run,
    [switch]$AllowExecution
)

$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'BFME bridge'
$AgentDir = Join-Path $env:USERPROFILE 'bfme-agent'
$AgentPs1 = Join-Path $AgentDir 'bfme-agent.ps1'

function Section($t) { Write-Host ''; Write-Host "== $t ==" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok]   $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [warn] $t" -ForegroundColor Yellow }
function Bad($t)     { Write-Host "  [fail] $t" -ForegroundColor Red }

Write-Host ''
Write-Host '  BFME map toolchain / build bridge' -ForegroundColor White
Write-Host '  ---------------------------------' -ForegroundColor DarkGray

Section 'step 1: local environment'
Ok ("Windows  : {0}" -f [Environment]::OSVersion.VersionString)
Ok ("PowerShell: {0}" -f $PSVersionTable.PSVersion)

$py = $null
foreach ($c in @('python', 'py -3')) {
    try {
        $v = & cmd /c "$c --version 2>&1"
        if ($v -match 'Python (\d+)\.(\d+)') { $py = $v; break }
    } catch { }
}
if ($py) { Ok ("python   : {0}" -f $py) } else { Warn 'python   : not found on PATH' }

try { Ok ("git      : {0}" -f (& git --version)) } catch { Warn 'git      : not found on PATH' }

$bfmeRoots = @(
    'C:\Program Files (x86)\Electronic Arts\The Battle for Middle-earth(tm) II',
    'C:\Program Files (x86)\EA GAMES\The Battle for Middle-earth(tm) II',
    'D:\Games\BFME2',
    'C:\Games\BFME2'
)
$found = $bfmeRoots | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($found) { Ok ("BFME2    : {0}" -f $found) }
else { Warn 'BFME2    : install folder not detected (we will ask you for it later)' }

Section 'step 2: GitHub token'
if (-not $Token) {
    Write-Host '  The agent needs a fine-grained GitHub token for this repo only.' -ForegroundColor Gray
    Write-Host '  Create it here: https://github.com/settings/personal-access-tokens/new' -ForegroundColor Gray
    Write-Host '    Repository access : only Creative36711/bfme-mod' -ForegroundColor Gray
    Write-Host '    Permissions       : Contents -> Read and write' -ForegroundColor Gray
    Write-Host '    Expiration        : 7 days is plenty' -ForegroundColor Gray
    Write-Host ''
    $sec = Read-Host '  Paste token (input hidden) ' -AsSecureString
    $Token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}
if ($Token) { Ok 'token received (kept in this session only)' } else { Bad 'no token, cannot continue'; return }

Section 'step 3: fetch the agent'
New-Item -ItemType Directory -Path $AgentDir -Force | Out-Null
$raw = "https://raw.githubusercontent.com/$Repo/$Ref/agent/bfme-agent.ps1"
Invoke-WebRequest -Uri $raw -OutFile $AgentPs1 -UseBasicParsing
Ok ("agent saved: {0}" -f $AgentPs1)

Section 'step 4: self test'
& $AgentPs1 -Repo $Repo -Token $Token -SelfTest -Once

Section 'done'
Write-Host '  Next commands:' -ForegroundColor Gray
Write-Host ("    # one poll, dry run :  & `"{0}`" -Repo {1} -Once" -f $AgentPs1, $Repo)
Write-Host ("    # execute for real  :  & `"{0}`" -Repo {1} -AllowExecution" -f $AgentPs1, $Repo)
Write-Host ''
