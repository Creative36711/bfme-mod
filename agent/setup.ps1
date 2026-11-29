#Requires -Version 5.1
<#
    setup.ps1 — настройка моста за один запуск (вызывается из setup.bat).

    1. проверяет python / git
    2. спрашивает токен GitHub (ввод скрыт) и папку карты
    3. качает свежий код моста (zip из основного репозитория)
    4. сохраняет config.json (скрытый, права только на твоего пользователя)
    5. делает self test + первый снимок текущих map.ini / map.str в git
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Creative36711/bfme-mod',
    [string]$Ref = 'main'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$AgentDir = Join-Path $env:USERPROFILE 'bfme-agent'
$RepoDir = Join-Path $env:USERPROFILE 'bfme-mod'
$ConfigPath = Join-Path $AgentDir 'config.json'
$DefaultMapDir = 'C:\Users\Creative\AppData\Roaming\My Rise of the Witch-king Files\Maps\helms deep ai'

function Line($t, $c = 'Gray') { Write-Host $t -ForegroundColor $c }
function Ok($t)   { Line "  [ok]  $t" 'Green' }
function Warn($t) { Line "  [!]   $t" 'Yellow' }
function Bad($t)  { Line "  [x]   $t" 'Red' }
function Head($t) { Write-Host ''; Line "=== $t" 'Cyan' }
function Ask($prompt, $default) {
    $v = Read-Host "  $prompt" 
    if ([string]::IsNullOrWhiteSpace($v)) { return $default }
    return $v.Trim('"').Trim()
}

Clear-Host
Line ''
Line '  BFME map bridge — setup' 'White'
Line '  ======================' 'DarkGray'

if (-not (Test-Path $AgentDir)) { New-Item -ItemType Directory -Path $AgentDir -Force | Out-Null }

# ---------------------------------------------------------------- 1 tools ---
Head '1/6 инструменты'
Ok ("PowerShell {0}" -f $PSVersionTable.PSVersion)

$python = $null
foreach ($cand in @('python', 'py')) {
    try {
        $v = & cmd /c "$cand --version 2>&1"
        if ("$v" -match 'Python (\d)\.(\d+)') {
            $python = @{ exe = $cand; version = "$v"; major = [int]$Matches[1]; minor = [int]$Matches[2] }
            break
        }
    } catch { }
}
if ($python) {
    Ok ("python: {0}" -f $python.version)
    if ($python.major -lt 3 -or ($python.major -eq 3 -and $python.minor -lt 8)) {
        Bad "нужен Python 3.8+, найден $($python.version)"
        Line '  поставь с https://www.python.org/downloads/ (галочка "Add python.exe to PATH")' 'Yellow'
    }
} else {
    Bad 'python не найден'
    Line '  скачай https://www.python.org/downloads/ , при установке отметь' 'Yellow'
    Line '  "Add python.exe to PATH", потом запусти setup.bat ещё раз.' 'Yellow'
    Read-Host '  Enter — закрыть'
    exit 1
}

$git = $null
try { $git = (& git --version) } catch { }
if ($git) { Ok "git: $git" } else { Warn 'git не найден — снимки в git работать не будут (правка карты работает)' }

if (-not (Test-Path 'C:\RotWK')) { Warn 'C:\RotWK не найдена (нужна позже для каталога объектов)' } else { Ok 'папка игры: C:\RotWK' }

# ---------------------------------------------------------------- 2 paths ---
Head '2/6 папка карты'
$mapDir = Ask "папка карты [$DefaultMapDir]" $DefaultMapDir
if (-not (Test-Path $mapDir)) {
    Bad "папки нет: $mapDir"
    $mapDir = Ask 'вставь путь ещё раз' $DefaultMapDir
}
foreach ($f in @('map.ini', 'map.str')) {
    if (Test-Path (Join-Path $mapDir $f)) { Ok "$f найден" } else { Warn "$f не найден в папке" }
}

# ---------------------------------------------------------------- 3 token ---
Head '3/6 токен GitHub'
$existing = $null
if (Test-Path $ConfigPath) {
    try { $existing = (Get-Content $ConfigPath -Raw | ConvertFrom-Json).github_token } catch { }
}
if ($existing) { Ok 'токен уже сохранён — Enter, чтобы оставить его' }
Line '  classic token со scope repo (или fine-grained: этот репозиторий + Contents: RW)' 'DarkGray'
Line '  https://github.com/settings/tokens  — ввод не отображается' 'DarkGray'
$sec = Read-Host '  токен' -AsSecureString
$token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
if ([string]::IsNullOrWhiteSpace($token)) { $token = $existing }
if (-not $token) { Bad 'без токена нельзя — выходим'; Read-Host 'Enter'; exit 1 }
Ok 'токен принят'

# -------------------------------------------------------- 4 download code ---
Head '4/6 код моста'
$zip = Join-Path $env:TEMP 'bfme-src.zip'
$tmp = Join-Path $env:TEMP 'bfme-src'
try {
    Invoke-WebRequest "https://codeload.github.com/$Repo/zip/refs/heads/$Ref" -OutFile $zip -UseBasicParsing
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $zip $tmp -Force
    $root = (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName
    foreach ($f in @('bfme-agent.ps1', 'run.ps1', 'sync.ps1')) {
        $src = Join-Path $root "agent\$f"
        if (Test-Path $src) { Copy-Item $src (Join-Path $AgentDir $f) -Force }
    }
    # рабочая копия репозитория: манифесты и инструменты
    if (Test-Path (Join-Path $RepoDir '.git')) {
        & git -C $RepoDir pull --ff-only 2>&1 | Out-Null
        Ok "рабочая копия обновлена: $RepoDir"
    } elseif (Test-Path $RepoDir) {
        Copy-Item (Join-Path $root '*') $RepoDir -Recurse -Force
        Ok "рабочая копия: $RepoDir"
    } else {
        Move-Item $root $RepoDir
        Ok "рабочая копия: $RepoDir"
    }
} catch {
    Bad "не смог скачать код: $($_.Exception.Message)"
    Read-Host 'Enter — закрыть'; exit 1
}

# -------------------------------------------------------------- 5 config ---
Head '5/6 конфигурация'
$config = [ordered]@{
    repo            = $Repo
    github_token    = $token
    map_dir         = $mapDir
    repo_dir        = $RepoDir
    map_name        = 'helms-deep'
    game_dir        = 'C:\RotWK'
    allow_execution = $true
    poll_seconds    = 30
    saved_at        = (Get-Date).ToUniversalTime().ToString('o')
}
$config | ConvertTo-Json -Depth 4 | Set-Content -Path $ConfigPath -Encoding UTF8
try {
    & icacls $ConfigPath /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null
    Ok 'config.json: права только у тебя'
} catch { Warn 'не смог ограничить права config.json' }
try { (Get-Item $ConfigPath).Attributes = 'Hidden' } catch { }

# ------------------------------------------------------------ 6 selftest ---
Head '6/6 self test'
& (Join-Path $AgentDir 'bfme-agent.ps1') -Repo $Repo -Token $token -MapDir $mapDir `
    -RepoDir $RepoDir -MapName $config.map_name -SelfTest -Once

Head 'готово'
Line '  Дальше:' 'White'
Line '    1) двойной клик по run.bat  — агент ждёт команды из песочницы' 'Gray'
Line '    2) sync.bat                 — применить правки из git к своей карте' 'Gray'
Line '  Лог: %USERPROFILE%\bfme-agent\logs\agent.log' 'DarkGray'
Line ''
Read-Host '  Enter — закрыть'
