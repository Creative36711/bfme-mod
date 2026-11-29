#Requires -Version 5.1
<#
    bfme-agent.ps1 — постоянный агент на ПК (запускается один раз из setup.bat).

    Режимы работы:
      setup  — установка: токен, папка карты, рабочая копия, self test,
               регистрация автозапуска через планировщик задач Windows,
               старт агента в фоне. После этого ПК живёт сам.
      run    — цикл агента: тянет задачи, выполняет, публикует результат.
      stop   — остановить агент.

    Транспорт:
      1) Supabase (config/supabase.json) — быстрый канал, опрос ~5 с.
      2) GitHub agent/cmd — резервный канал, если Supabase не настроен.

    Действия над картой: map_set, map_token, map_read, lint,
    build (запуск игры с проверкой на вылет), file, pull, ps, python, download.

    ВАЖНО про кодировку: файл в git хранится с UTF-8 BOM, иначе PowerShell 5.1
    читает кириллицу как ANSI и парсер падает. Не пересохраняй без BOM.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'run', 'stop', 'status', 'selftest', 'update', 'ensure')]
    [string]$Mode = 'setup',

    [string]$Repo = 'Creative36711/bfme-mod',
    [string]$Ref = 'main',
    [string]$Token = '',
    [string]$MapDir = '',
    [string]$RepoDir = '',
    [string]$MapName = 'helms-deep',
    [switch]$Once,
    [switch]$NoInstallTask,
    [switch]$Foreground
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$AgentHome   = Join-Path $env:USERPROFILE 'bfme-agent'
$ConfigPath  = Join-Path $AgentHome 'config.json'
$LogPath     = Join-Path $AgentHome 'logs\agent.log'
$DefaultRepo = Join-Path $env:USERPROFILE 'bfme-mod'
$DefaultMap  = Join-Path $env:APPDATA 'My Rise of the Witch-king Files\Maps\helms deep ai'
$GameDir     = 'C:\RotWK'
$GameExe     = 'C:\RotWK\lotrbfme2ep1.exe'
$ResultBranch = 'agent-results'
$TaskName    = 'BFME map bridge agent'
$AgentVersion = '2026-11-30.7'
$HereDir     = $PSScriptRoot
if (-not $HereDir -and $MyInvocation -and $MyInvocation.MyCommand.Path) {
    $HereDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}

# ---------------------------------------------------------------- console ----
function Say {
    param([string]$Text, [string]$Color = 'Gray')
    Write-Host $Text -ForegroundColor $Color
}
function Ok($t)    { Say "  [ok]  $t" 'Green' }
function Warn2($t) { Say "  [!]   $t" 'Yellow' }
function Err($t)   { Say "  [x]   $t" 'Red' }
function Head($t)  { Write-Host ''; Say "=== $t" 'Cyan' }
function Ask($prompt, $default) {
    $v = Read-Host "  $prompt"
    if ([string]::IsNullOrWhiteSpace($v)) { return $default }
    return $v.Trim().Trim('"')
}

function Get-LogPath {
    <# Лог рядом со скриптом, если папка доступна на запись, иначе в профиле.
       Так видно, что именно запустилось: \"из C:\Projects\bfme-mod\agent\" или
       из копии в %USERPROFILE%\bfme-mod\agent. #>
    if ($HereDir) {
        try {
            $p = Join-Path $HereDir 'logs\agent.log'
            $parent = Split-Path $p -Parent
            if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            return $p
        } catch { }
    }
    return $LogPath
}

function Log {
    param([string]$Message, [string]$Level = 'info')
    $line = '{0}  [{1}] {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($Host.Name -eq 'ConsoleHost' -and -not $script:Quiet) {
        $color = 'Gray'
        if ($Level -eq 'error') { $color = 'Red' }
        elseif ($Level -eq 'ok') { $color = 'Green' }
        elseif ($Level -eq 'warn') { $color = 'Yellow' }
        Say $line $color
    }
    $out = Get-LogPath
    try {
        $dir = Split-Path $out -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -Path $out -Value $line -Encoding UTF8
    } catch { }
}

# ----------------------------------------------------------------- config ----
function Load-Config {
    if (-not (Test-Path $ConfigPath)) { return $null }
    try { return Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $null }
}

function Save-Config($cfg) {
    $cfg | ConvertTo-Json -Depth 6 | Set-Content -Path $ConfigPath -Encoding UTF8
    try { (Get-Item $ConfigPath).Attributes = 'Hidden' } catch { }
    try {
        $who = if ($env:USERDOMAIN) { "$($env:USERDOMAIN)\$($env:USERNAME)" } else { $env:USERNAME }
        & icacls $ConfigPath /inheritance:r /grant:r "${who}:(R,W)" 2>&1 | Out-Null
    } catch { }
}

function Get-MapDir { if ($MapDir) { return $MapDir }; $c = Load-Config; if ($c -and $c.map_dir) { return $c.map_dir }; return $DefaultMap }
function Get-RepoDirOf {
    $dir = $RepoDir
    if ($dir) { return $dir }
    $c = Load-Config
    if ($c -and $c.repo_dir) { return $c.repo_dir }
    # скрипт лежит в <repo>\agent, значит репозиторий рядом с ним
    $here = $PSScriptRoot
    if ($here) {
        $parent = Split-Path -Parent $here
        if (Test-Path (Join-Path $parent 'agent\bfme-agent.ps1')) { return $parent }
    }
    return $DefaultRepo
}

# --------------------------------------------------------------- map utils ---
function Read-IniText {
    param([string]$Path)
    [Text.Encoding]::GetEncoding(1251).GetString([IO.File]::ReadAllBytes($Path))
}

function Write-IniText {
    param([string]$Path, [string]$Text, [switch]$Backup)
    if ($Backup -and (Test-Path $Path)) {
        $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
        Copy-Item $Path "$Path.$stamp.bak" -Force
        $olds = @(Get-ChildItem "$Path.*.bak" | Sort-Object LastWriteTime -Descending)
        if ($olds.Count -gt 10) { $olds[10..($olds.Count - 1)] | Remove-Item -Force -ErrorAction SilentlyContinue }
    }
    [IO.File]::WriteAllBytes($Path, [Text.Encoding]::GetEncoding(1251).GetBytes($Text))
}

function Test-BlockHeader {
    param([string]$Line)
    $t = $Line.Trim()
    if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { return $false }
    if ($t -match '^(?i)End\b') { return $false }
    if ($t -match '=(?!=)') {
        return ($t -match '^(?i)(Behavior|Draw|ClientBehavior|Weapon|Body|Module)\s*=\s*\S+\s+ModuleTag\S*')
    }
    if ($t -match '^(?i)(RemoveModule|AddModule|ReplaceModule|AddUpgrade|RemoveUpgrade|RemoveAllUpgrades|AddScience|RemoveScience|AddBehavior|RemoveBehavior|ReplaceBehavior|RemoveWeapon|RemoveAllWeapons)\s') { return $false }
    $words = @($t -split '\s+' | Where-Object { $_ -ne '' })
    return ($words.Count -ge 2)
}

function Get-BalanceReport {
    param([string[]]$Lines)
    $depth = 0; $problems = @()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { continue }
        if ($t -match '^(?i)End\b') {
            $depth--
            if ($depth -lt 0) { $problems += "line $($i + 1): лишний End"; $depth = 0 }
            continue
        }
        if (Test-BlockHeader $t) { $depth++ }
    }
    if ($depth -ne 0) { $problems += "незакрытых блоков: $depth" }
    return $problems
}

function Get-BlockSpan {
    param([string[]]$Lines, [string]$Name, [string]$Type = 'Object', [int]$Occurrence = 0)
    $spans = @(); $depth = 0; $open = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { continue }
        if ($depth -eq 0) {
            $parts = @($t -split '\s+')
            if ($parts.Count -eq 2 -and $parts[0] -eq $Type -and $parts[1] -eq $Name) { $open = $i; $depth = 1; continue }
            if ($parts.Count -eq 2 -and (Test-BlockHeader $t)) { $depth = 1; continue }
        } else {
            if ($t -match '^(?i)End\b') {
                $depth--
                if ($depth -eq 0 -and $open -ge 0) { $spans += @{ start = $open; end = $i }; $open = -1 }
                continue
            }
            if (Test-BlockHeader $t) { $depth++ }
        }
    }
    if ($spans.Count -eq 0) { return $null }
    return $spans[[Math]::Min($Occurrence, $spans.Count - 1)]
}

function Get-BodyIndexes {
    param([string[]]$Lines, $Span)
    $out = @(); $depth = 1
    for ($i = $Span.start + 1; $i -lt $Span.end; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) {
            if ($depth -eq 1) { $out += $i }
            continue
        }
        if ($t -match '^(?i)End\b') { $depth--; continue }
        if (Test-BlockHeader $t) { $depth++; continue }
        if ($depth -eq 1) { $out += $i }
    }
    return $out
}

# ------------------------------------------------------------- map actions ---
function Set-MapValue {
    param($Step)
    $file = Join-Path (Get-MapDir) $(if ($Step.file) { $Step.file } else { 'map.ini' })
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $text = Read-IniText $file
    $lines = [System.Collections.ArrayList]@([regex]::Split($text, "`r`n|`n|`r"))
    $report = @(); $changed = $false

    foreach ($op in @($Step.ops)) {
        $btype = if ($op.type) { $op.type } else { 'Object' }
        $span = Get-BlockSpan -Lines $lines -Name $op.object -Type $btype -Occurrence ([int]$op.occurrence)
        if (-not $span) {
            if ($op.create) {
                while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
                [void]$lines.Add(''); [void]$lines.Add("$btype $($op.object)")
                [void]$lines.Add("    $($op.key) = $($op.value)"); [void]$lines.Add('End')
                $report += "ADD $btype $($op.object) + $($op.key) = $($op.value)"; $changed = $true
                continue
            }
            $report += "SKIP $btype $($op.object): блока нет в map.ini"
            continue
        }
        $hit = -1
        foreach ($bi in (Get-BodyIndexes -Lines $lines -Span $span)) {
            if ($lines[$bi].Trim() -match "^(?i)$([regex]::Escape($op.key))\s*=") { $hit = $bi }
        }
        if ($hit -ge 0) {
            $indent = [regex]::Match($lines[$hit], '^\s*').Value
            $old = $lines[$hit].Trim()
            $new = "$indent$($op.key) = $($op.value)"
            if ($old -eq $new.Trim()) { $report += "NOOP $btype $($op.object): $($op.key) уже $($op.value)" }
            else { $lines[$hit] = $new; $report += "SET $btype $($op.object): $old -> $($op.key) = $($op.value)"; $changed = $true }
        } else {
            $lines.Insert($span.end, "    $($op.key) = $($op.value)")
            $report += "ADD $btype $($op.object): $($op.key) = $($op.value)"; $changed = $true
        }
    }

    if (-not $changed) { return @{ status = 'ok'; changed = $false; output = ($report -join "`n") } }
    $before = Get-BalanceReport @([regex]::Split($text, "`r`n|`n|`r"))
    $after = Get-BalanceReport @($lines)
    if ($after.Count -gt $before.Count) {
        return @{ status = 'rejected'; changed = $false; output = ($report -join "`n") + "`nПРАВКА УХУДШИЛА БАЛАНС, файл не тронут:`n" + ($after -join "`n") }
    }
    Write-IniText -Path $file -Text (@($lines) -join "`r`n") -Backup
    return @{ status = 'ok'; changed = $true; output = ($report -join "`n") + "`nзаписано: $file" }
}

function Set-MapTokens {
    param($Step)
    $file = Join-Path (Get-MapDir) $(if ($Step.file) { $Step.file } else { 'map.ini' })
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $text = Read-IniText $file
    $lines = [System.Collections.ArrayList]@([regex]::Split($text, "`r`n|`n|`r"))
    $report = @(); $changed = $false

    foreach ($op in @($Step.ops)) {
        $btype = if ($op.type) { $op.type } else { 'Object' }
        $span = Get-BlockSpan -Lines $lines -Name $op.object -Type $btype
        if (-not $span) { $report += "SKIP $btype $($op.object): блока нет"; continue }
        $hit = -1
        foreach ($bi in (Get-BodyIndexes -Lines $lines -Span $span)) {
            if ($lines[$bi].Trim() -match "^$([regex]::Escape($op.key))\s*=") { $hit = $bi }
        }
        if ($hit -lt 0) { $report += "SKIP $btype $($op.object): нет ключа $($op.key)"; continue }
        $indent = [regex]::Match($lines[$hit], '^\s*').Value
        $head = $lines[$hit].Substring(0, $lines[$hit].IndexOf('=') + 1)
        $value = $lines[$hit].Substring($lines[$hit].IndexOf('=') + 1).Trim()
        $kept = @(); $removed = @()
        foreach ($tok in @($value -split '\s+' | Where-Object { $_ -ne '' })) {
            $drop = $false
            foreach ($r in @($op.remove)) { if ($tok -ceq $r) { $drop = $true } }
            if ($drop) { $removed += $tok } else { $kept += $tok }
        }
        if ($removed.Count -eq 0) {
            $report += "NOOP $btype $($op.object) > $($op.key): нет слов ($($op.remove -join ', '))"
            $report += "     сейчас: $value"
            continue
        }
        $lines[$hit] = "$indent$($op.key) = $($kept -join ' ')"
        $report += "EDIT $btype $($op.object) > $($op.key): убрано [$($removed -join ' ')]"
        $report += "     осталось: $($kept -join ' ')"
        $changed = $true
    }

    if (-not $changed) { return @{ status = 'ok'; changed = $false; output = ($report -join "`n") } }
    $before = Get-BalanceReport @([regex]::Split($text, "`r`n|`n|`r"))
    $after = Get-BalanceReport @($lines)
    if ($after.Count -gt $before.Count) {
        return @{ status = 'rejected'; changed = $false; output = ($report -join "`n") + "`nПРАВКА УХУДШИЛА БАЛАНС, файл не тронут" }
    }
    Write-IniText -Path $file -Text (@($lines) -join "`r`n") -Backup
    return @{ status = 'ok'; changed = $true; output = ($report -join "`n") + "`nзаписано: $file" }
}

function Get-MapContent {
    param($Step)
    $file = Join-Path (Get-MapDir) $(if ($Step.file) { $Step.file } else { 'map.ini' })
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $lines = @([regex]::Split((Read-IniText $file), "`r`n|`n|`r"))
    if ($Step.objects_only) {
        $names = @($lines | Where-Object { $_ -match '^(?i)Object\s+(\S+)\s*$' } | ForEach-Object { $Matches[1] })
        return @{ status = 'ok'; output = "блоков Object: $($names.Count)`n" + ($names -join "`n") }
    }
    if ($Step.grep) {
        $out = @()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $Step.grep) { $out += ('{0,5}: {1}' -f ($i + 1), $lines[$i]) }
        }
        return @{ status = 'ok'; output = $(if ($out.Count) { $out -join "`n" } else { "нет строк по шаблону $($Step.grep)" }) }
    }
    if ($Step.block) {
        $span = Get-BlockSpan -Lines $lines -Name $Step.block -Type $(if ($Step.type) { $Step.type } else { 'Object' })
        if (-not $span) { return @{ status = 'ok'; output = "нет блока $($Step.block)" } }
        return @{ status = 'ok'; output = ($lines[$span.start..$span.end] -join "`n") }
    }
    $head = if ($Step.head) { [int]$Step.head } else { 250 }
    $upto = [Math]::Min($head, $lines.Count) - 1
    if ($upto -lt 0) { return @{ status = 'ok'; output = "$file пуст" } }
    return @{ status = 'ok'; output = "== $file ($($lines.Count) строк) ==`n" + ($lines[0..$upto] -join "`n") }
}

function Invoke-LintLocal {
    param($Step)
    $dir = Get-MapDir
    $ini = Join-Path $dir 'map.ini'
    if (-not (Test-Path $ini)) { return @{ status = 'error'; output = "нет $ini" } }
    $lines = @([regex]::Split((Read-IniText $ini), "`r`n|`n|`r"))
    $problems = Get-BalanceReport $lines
    $objects = @($lines | Where-Object { $_ -match '^(?i)Object\s+\S+\s*$' }).Count
    $labels = 0
    $str = Join-Path $dir 'map.str'
    if (Test-Path $str) { $labels = @((Read-IniText $str) -split "`r`n|`n|`r" | Where-Object { $_ -match '^\s*[A-Za-z0-9_]+\s*:' }).Count }
    $msg = "map.ini: $($lines.Count) строк, блоков Object $objects`nmap.str: меток $labels`n"
    $msg += if ($problems.Count -eq 0) { 'баланс блоков: ок' } else { 'замечаний: ' + ($problems -join '; ') + ' (правку не блокируют)' }
    return @{ status = 'ok'; output = $msg }
}

# -------------------------------------------------------------- build/run ---
function Test-GameRunning {
    param([string]$Exe)
    $name = [IO.Path]::GetFileNameWithoutExtension($Exe)
    return [bool](Get-Process -Name $name -ErrorAction SilentlyContinue)
}

function Invoke-GameBuild {
    <# Запуск игры с проверкой «не вылетела ли».

       Как определяется успех:
         1) exe запускается, процесс живёт дольше MinSeconds -> не мгновенный краш;
         2) если WaitSeconds > 0 — ждём всё окно и смотрим, дожил ли процесс;
         3) если окно закрылось раньше — смотрим код выхода процесса.

       Задача считается выполненной, когда игра стартовала и не вылетела. #>
    param($Step)
    $exe = if ($Step.exe) { $Step.exe } else { $GameExe }
    $minSeconds = if ($Step.min_seconds) { [int]$Step.min_seconds } else { 25 }
    $waitSeconds = if ($null -ne $Step.wait_seconds) { [int]$Step.wait_seconds } else { 0 }
    $killAfter = [bool]$Step.kill_after

    if (-not (Test-Path $exe)) { return @{ status = 'error'; output = "нет exe: $exe" } }

    $running = Test-GameRunning $exe
    $startedByUs = $false
    if ($running) {
        $report = "игра уже запущена ($exe) — новый экземпляр не стартую"
    } else {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $proc = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe -Parent) -PassThru -ErrorAction Stop
        $startedByUs = $true
        Start-Sleep -Seconds ([Math]::Max(3, $minSeconds))
        $alive = -not $proc.HasExited
        $sw.Stop()
        $report = "запущен pid $($proc.Id), проверка через $($sw.Elapsed.TotalSeconds.ToString('0')) c -> $(if ($alive) { 'работает' } else { 'процесс завершился' })"
        if (-not $alive) {
            return @{
                status = 'error'
                output = $report + "`nкод выхода: $($proc.ExitCode) — похоже на мгновенный вылет; смотри log\*_crash или Data\debug"
                crashed = $true
                exit_code = $proc.ExitCode
            }
        }
        if ($waitSeconds -gt 0) {
            try {
                $proc.WaitForExit($waitSeconds * 1000) | Out-Null
            } catch { }
            if ($proc.HasExited) {
                $report += "`nчерез $waitSeconds c процесс завершился, код выхода: $($proc.ExitCode)"
                if ($proc.ExitCode -ne 0) {
                    return @{ status = 'error'; output = $report; crashed = $true; exit_code = $proc.ExitCode }
                }
            } else {
                $report += "`nчерез $waitSeconds c процесс ещё работает"
            }
        }
        if ($killAfter -and -not $proc.HasExited) {
            try { $proc.Kill(); $report += "`nпроцесс остановлен по kill_after" } catch { }
        }
    }

    # следы запуска: свежие логи игры (по ним видно, дошла ли она до карты)
    $logDirs = @((Join-Path $GameDir 'log'), (Join-Path $GameDir 'Logs'), (Join-Path $GameDir 'CrashLogs'))
    $fresh = @()
    foreach ($dir in $logDirs) {
        if (Test-Path $dir) {
            $fresh += Get-ChildItem $dir -File -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-5) } |
                Sort-Object LastWriteTime -Descending | Select-Object -First 2
        }
    }
    $logText = ''
    if ($fresh.Count -gt 0) {
        $report += "`n--- свежие логи ---"
        foreach ($f in $fresh) {
            $report += "`n[{0}] {1}" -f $f.FullName, $f.LastWriteTime.ToString('HH:mm:ss')
            try {
                $tail = Get-Content $f.FullName -Tail 40 -ErrorAction Stop
                $logText += ($tail -join "`n") + "`n"
                $report += "`n" + (($tail | Select-Object -Last 12) -join "`n")
            } catch { $report += "`n(не смог прочитать)" }
        }
    } else {
        $report += "`nлогов в $($logDirs -join ', ') нет (игра могла писать в другое место)"
    }

    # что игра сказала про карту и про INI: это и есть доказательство «не вылетела»
    $mapHint = if ($Step.map_hint) { [string]$Step.map_hint } else { 'helms deep' }
    $mapSeen = $logText -match [regex]::Escape($mapHint)
    $iniProblems = @()
    foreach ($line in ($logText -split "`n")) {
        if ($line -match '(?i)\b(error|unknown|unable)\b.*\bini\b|\bini\b.*\b(error|unknown|unable)\b') {
            $iniProblems += $line.Trim()
        }
    }
    $verdict = 'игра работает, следов разбора INI в логах нет'
    if ($mapSeen -and $iniProblems.Count -eq 0) { $verdict = 'карта загружена, ошибок разбора INI нет' }
    elseif ($iniProblems.Count -gt 0) { $verdict = 'в логах есть жалобы на INI - смотри строки ниже' }
    $report += "`n--- вердикт ---`n$verdict"
    if ($mapSeen) { $report += "`nв логах упоминается '$mapHint'" }
    foreach ($line in ($iniProblems | Select-Object -First 8)) { $report += "`n  ! $line" }

    return @{
        status = 'ok'; output = $report
        running = (Test-GameRunning $exe); started = $startedByUs
        map_seen = [bool]$mapSeen; ini_problems = $iniProblems.Count
    }
}

# ---------------------------------------------------------------- transports --
function Test-RepoName {
    param([string]$Value)
    return ($Value -match '^[\w.-]+/[\w.-]+$')
}

function Invoke-GitHub {
    param([string]$Method = 'GET', [string]$Path = '', $Body)
    if (-not (Test-RepoName $Repo)) { throw "некорректное имя репозитория: '$Repo'" }
    $headers = @{
        Authorization = "Bearer $Token"; Accept = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'; 'User-Agent' = 'bfme-agent'
    }
    $uri = "https://api.github.com/repos/$Repo"
    if ($Path) { $uri = "$uri/" + $Path.TrimStart('/') }
    $uri = $uri.TrimEnd('/')
    $p = @{ Method = $Method; Uri = $uri; Headers = $headers }
    if ($null -ne $Body) {
        $p.Body = (Get-Utf8Json $Body)
        $p.ContentType = $JsonContentType
    }
    try { Invoke-RestMethod @p } catch {
        $code = $null
        try { $code = [int]$_.Exception.Response.StatusCode } catch { }
        $hint = switch ($code) {
            401 { 'токен не принят GitHub' }
            403 { 'не хватает прав токена или лимит API' }
            404 { 'репозиторий не найден или не виден токену' }
            default { '' }
        }
        if ($hint) { throw "$hint [$code $Method $uri]" }
        throw
    }
}

function Publish-Result {
    param([string]$Name, [string]$Json)
    $path = "agent/results/$Name"
    $sha = $null
    try {
        $e = Invoke-GitHub -Path "contents/$path`?ref=$ResultBranch"
        if ($e -and -not ($e -is [array])) { $sha = $e.sha }
    } catch { }
    $b = @{ message = "result: $Name"; content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Json)); branch = $ResultBranch }
    if ($sha) { $b.sha = $sha }
    try { Invoke-GitHub -Method PUT -Path "contents/$path" -Body $b | Out-Null; return $true }
    catch { Log "не смог опубликовать $path : $($_.Exception.Message)" 'error'; return $false }
}

function Get-RandomHex {
    param([int]$Bytes = 32)
    $buf = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($buf) } finally { $rng.Dispose() }
    return (-join ($buf | ForEach-Object { $_.ToString('x2') }))
}

function Get-Sha256Hex {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)) } finally { $sha.Dispose() }
    return (-join ($bytes | ForEach-Object { $_.ToString('x2') }))
}

function Get-SharedToken {
    <# Токен, одинаковый на всех ПК: 32 hex-символа в config/agent.token (публичный репозиторий).
       Нужен, потому что само-регистрация некачественная: если хост уже зарегистрирован
       с другим токеном, agent_enroll отказывает — и ПК молча остаётся без канала.
       Читается прямо из файла (не из git pull): так правка токена доезжает без обновления. #>
    $repoRoot = Get-RepoDirOf
    $p = Join-Path $repoRoot 'config\agent.token'
    if (Test-Path $p) {
        $t = (Get-Content $p -Raw -ErrorAction SilentlyContinue)
        if ($t -and $t.Trim().Length -ge 32) { return $t.Trim() }
    }
    return ''
}

function Get-AgentToken {
    <# Токен канала Supabase. Лежит только на этом ПК; в базе — его sha256.
       Первый запуск: генерируем, сохраняем рядом с config.json и регистрируем (agent_enroll). #>
    $shared = Get-SharedToken
    if ($shared) { return $shared }
    $c = Load-Config
    if ($c -and $c.agent_token) { return $c.agent_token }
    $path = Join-Path $AgentHome 'agent.token'
    if (Test-Path $path) {
        $t = (Get-Content $path -Raw -ErrorAction SilentlyContinue)
        if ($t) { return $t.Trim() }
    }
    return ''
}

function Install-AgentToken {
    <# Токен канала. Сначала общий из репозитория (config/agent.token) — его достаточно:
       он уже прописан в базе. Если файла нет, генерируем локальный и пробуем
       само-регистрацию (agent_enroll): один токен на хост, чужой не перезаписывается. #>
    param($Sb)
    $shared = Get-SharedToken
    if ($shared) { return $shared }
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
    $path = Join-Path $AgentHome 'agent.token'
    $tok = Get-RandomHex 32
    [IO.File]::WriteAllText($path, $tok, [Text.Encoding]::UTF8)
    try { (Get-Item $path).Attributes = 'Hidden' } catch { }
    if (-not $Sb) { return $tok }
    $sha = Get-Sha256Hex $tok
    try {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_enroll' -Body @{ p_token_sha = $sha; p_host = $env:COMPUTERNAME } `
            -ExtraHeaders @{ 'x-agent-enroll' = 'bfme-2026' }
        if ($ok) { Log 'канал Supabase: локальный токен зарегистрирован' 'ok' }
        else {
            Log 'канал Supabase: само-регистрация отклонена (есть config/agent.token? нужен update)' 'warn'
            return $tok
        }
    } catch { Log ("регистрация токена: " + $_.Exception.Message) 'warn' }
    return $tok
}

function Get-Utf8Json {
    <# PowerShell 5.1 кодирует строковое тело как ISO-8859-1, если в Content-Type
       не указан charset: кириллица превращается в '?' ещё до отправки. Поэтому тело
       всегда отдаём байтами UTF-8, а в заголовке пишем charset=utf-8. #>
    param($Object)
    $json = if ($Object -is [string]) { $Object } else { $Object | ConvertTo-Json -Depth 12 -Compress }
    return [Text.Encoding]::UTF8.GetBytes($json)
}

$JsonContentType = 'application/json; charset=utf-8'

function Invoke-SbRpc {
    <# POST /rest/v1/rpc/<fn> с публичным ключом. Права даёт agent_token внутри функции. #>
    param($Sb, [string]$Fn, [hashtable]$Body, [hashtable]$ExtraHeaders = @{})
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)" }
    foreach ($k in $ExtraHeaders.Keys) { $headers[$k] = $ExtraHeaders[$k] }
    $bytes = Get-Utf8Json $Body
    return Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/rpc/' + $Fn) `
        -Headers $headers -ContentType $JsonContentType -Body $bytes
}

function Test-SbAgentChannel {
    <# Проверка канала без записи в карту: hello + claim (claim берёт задачу, если она есть). #>
    param($Sb)
    $token = Get-AgentToken
    if (-not $token) { return @{ ok = $false; reason = 'нет agent_token' } }
    try {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_hello' -Body (Get-HelloBody $token)
        if (-not $ok) { return @{ ok = $false; reason = 'токен не принят (agent_hello -> false)' } }
        return @{ ok = $true; reason = 'канал agent_* работает' }
    } catch {
        return @{ ok = $false; reason = $_.Exception.Message }
    }
}

function Get-HelloBody {
    param([string]$Token)
    $dir = Get-MapDir
    $ini = Join-Path $dir 'map.ini'
    return @{
        p_token = $Token; p_host = $env:COMPUTERNAME; p_os = [Environment]::OSVersion.VersionString
        p_root = $GameDir; p_map_dir = $dir
        p_map_size = $(if (Test-Path $ini) { [int64](Get-Item $ini).Length } else { 0 })
        p_version = $AgentVersion; p_mode = "run:$HereDir"
    }
}

function Get-SupabaseCfg {
    $cfg = Load-Config
    if ($cfg -and $cfg.supabase -and $cfg.supabase.url -and $cfg.supabase.key) { return $cfg.supabase }
    $repoRoot = Get-RepoDirOf
    foreach ($name in @('supabase.public.json', 'supabase.json')) {
        $p = Join-Path $repoRoot ('config\' + $name)
        if (-not (Test-Path $p)) { continue }
        try {
            $c = Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($c.url -and $c.key) { return $c }
        } catch { }
    }
    return $null
}

function Invoke-Supabase {
    param($Sb, [string]$Method = 'GET', [string]$Path, $Body)
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)" }
    $uri = ($Sb.url.TrimEnd('/')) + '/rest/v1/' + $Path.TrimStart('/')
    $p = @{ Method = $Method; Uri = $uri; Headers = $headers; ContentType = $JsonContentType }
    if ($null -ne $Body) { $p.Body = (Get-Utf8Json $Body) }
    Invoke-RestMethod @p
}

function Send-Heartbeat {
    param($Sb)
    $dir = Get-MapDir
    $ini = Join-Path $dir 'map.ini'
    $token = Get-AgentToken
    if ($token) {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_hello' -Body (Get-HelloBody $token)
        if (-not $ok) { throw 'agent_token не принят' }
        return
    }
    $row = @{
        hostname = $env:COMPUTERNAME; os = [Environment]::OSVersion.VersionString
        installed = $true; bfme_root = $GameDir; map_dir = $dir
        map_size = $(if (Test-Path $ini) { [int64](Get-Item $ini).Length } else { 0 })
        agent_version = $AgentVersion
        agent_mode = "run:$HereDir"
        last_seen = (Get-Date).ToUniversalTime().ToString('o')
    }
    $bytes = Get-Utf8Json $row
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'resolution=merge-duplicates' }
    Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/agent_hosts') `
        -Headers $headers -ContentType $JsonContentType -Body $bytes | Out-Null
}

function Get-CurrentTaskSupabase {
    <# Забирает queued-задачу атомарно (RPC claim_task), чтобы не выполнить дважды. #>
    param($Sb)
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'return=representation' }
    $body = @{ p_host = $env:COMPUTERNAME } | ConvertTo-Json -Compress
    $res = Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/rpc/claim_task') `
        -Headers $headers -ContentType 'application/json' -Body $body
    if ($res -is [array]) { if ($res.Count -gt 0) { return $res[0] } return $null }
    return $res
}

function Send-TaskResultSupabase {
    param($Sb, $Task, $Result)
    $token = Get-AgentToken
    if ($token) {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_report' -Body @{
            p_token = $token; p_task = $Task.id; p_status = $Result.status
            p_result = $Result; p_host = $env:COMPUTERNAME
        }
        if (-not $ok) { throw 'agent_report отверг результат (токен?)' }
        return
    }
    $row = @{
        task_id = $Task.id; hostname = $env:COMPUTERNAME
        status = $Result.status; steps = $Result.steps
    }
    $bytes = Get-Utf8Json $row
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'return=representation' }
    Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/task_results') `
        -Headers $headers -ContentType $JsonContentType -Body $bytes | Out-Null
    # статус задачи = ok|error|rejected (в схеме tasks эти значения разрешены),
    # сам отчёт кладём в tasks.result, чтобы его было видно без второй таблицы
    $patch = Get-Utf8Json @{ status = $Result.status; result = $Result }
    Invoke-RestMethod -Method PATCH -Uri (($Sb.url.TrimEnd('/')) + "/rest/v1/tasks?id=eq.$($Task.id)") `
        -Headers $headers -ContentType $JsonContentType -Body $patch | Out-Null
}

# ---------------------------------------------------------------- execution ---
function Get-RepoPath {
    <# Рабочая копия для python-шагов: сначала repo_dir из config, потом профиль,
       потом C:\Projects (там репозиторий у пользователя), иначе папка этого скрипта. #>
    $candidates = @()
    $candidates += (Get-RepoDirOf)
    $candidates += (Join-Path $env:USERPROFILE 'bfme-mod')
    $candidates += 'C:\Projects\bfme-mod'
    if ($HereDir) { $candidates += (Split-Path -Parent $HereDir) }
    foreach ($p in $candidates) {
        if (-not $p) { continue }
        if (Test-Path (Join-Path $p 'tools\mapini\faction_patch.py')) { return $p }
    }
    return (Get-RepoDirOf)
}

function Invoke-Step {
    param($Step)
    $kind = $Step.action
    switch ($kind) {
        'map_set'   { Set-MapValue $Step }
        'map_token' { Set-MapTokens $Step }
        'map_read'  { Get-MapContent $Step }
        'lint'      { Invoke-LintLocal $Step }
        'build'     { Invoke-GameBuild $Step }
        'file'      { Set-FileFromRepo $Step }
        'pull'      { Send-FileToRepo $Step }
        'ps'        { Invoke-PsStep $Step }
        'python'    { Invoke-PythonStep $Step }
        'download'  { Invoke-DownloadStep $Step }
        'update'    {
            $u = Invoke-SelfUpdate $Step
            if ($u.status -eq 'ok' -and $u.updated) { $script:RestartAfterTask = $true }
            $u
        }
        default     { @{ status = 'error'; output = "неизвестное действие '$kind'" } }
    }
}

function Invoke-SelfUpdate {
    <# Обновить рабочую копию из main, не трогая конфиг и папку карты.
       Задача с 'update' позволяет править агент без ручного запуска setup.bat. #>
    param($Step)
    $dir = Get-RepoDirOf
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if (Test-Path (Join-Path $dir '.git')) {
            # через cmd, а не напрямую: git пишет прогресс в stderr, а PowerShell 5.1
            # при ErrorActionPreference=Stop превращает это в исключение
            $line = & cmd.exe /c "git -C `"$dir`" pull --ff-only 2>&1"
            $code = $LASTEXITCODE
            $out = ($line | Out-String)
            $ErrorActionPreference = $old
            if ($code -eq 0) { return @{ status = 'ok'; output = "обновлено из git:`n$out"; updated = ($out -notmatch 'Already up.to.date') } }
        }
        $ErrorActionPreference = $old
        Sync-RepoFiles -Target $dir -Repo $Repo -Ref $Ref
        return @{ status = 'ok'; output = "рабочая копия перезаписана из $Repo@$Ref" }
    } catch {
        $ErrorActionPreference = $old
        return @{ status = 'error'; output = "обновление не удалось: $($_.Exception.Message)" }
    }
}

function Invoke-PsStep {
    <# Выполнить PowerShell-код и вернуть вывод в UTF-8.

       Почему так сложно: и `-Command`, и чтение stdout давали кириллицу как
       '?????' — кодировка консоли зависит от локали и от того, перенаправлен ли
       вывод. Поэтому результат пишется дочерним процессом в файл через
       Out-File -Encoding UTF8, а мы читаем уже готовый UTF-8. #>
    param($Step)
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
    $tmp = Join-Path $AgentHome '.tmp_step.ps1'
    $outFile = Join-Path $AgentHome '.tmp_step.out'
    if (Test-Path $outFile) { Remove-Item $outFile -Force -ErrorAction SilentlyContinue }

    $repoPath = (Get-RepoDirOf) -replace "'", "''"
    $mapPath = (Get-MapDir) -replace "'", "''"
    # одинарные кавычки: ничего не подставляется, `$OutputEncoding остаётся как есть
    $head = @'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = [Text.Encoding]::UTF8
'@
    # here-string НЕ отдаёт перевод строки перед закрывающим '@ — добавляем сами
    $head += "`n`$RepoRoot = '" + $repoPath + "'`n"
    $head += "`$MapDirPath = '" + $mapPath + "'`n"
    $head += "`$GameDir = '" + $GameDir + "'`n"

    # весь вывод шага (включая stderr) уходит в файл, а не в консоль
    $body = $head + "& {`n" + [string]$Step.code + "`n} *>&1 | Out-File -FilePath '" + ($outFile -replace "'", "''") +
            "' -Encoding UTF8`n"
    [IO.File]::WriteAllText($tmp, $body, (New-Object Text.UTF8Encoding($true)))

    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $ps
    $psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$tmp`""
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $rawOut = $p.StandardOutput.ReadToEnd()
    $rawErr = $p.StandardError.ReadToEnd()
    $p.WaitForExit(900000) | Out-Null

    $text = ''
    if (Test-Path $outFile) {
        $text = (Get-Content $outFile -Raw -Encoding UTF8)
        if ($null -eq $text) { $text = '' }
    }
    if ($rawOut) { $text = $text + $rawOut }
    if ($rawErr) { $text = $text + "`n[stderr]`n" + $rawErr }
    return @{ status = $(if ($p.ExitCode -eq 0) { 'ok' } else { 'error' }); output = $text.Trim(); exit_code = $p.ExitCode }
}

function Invoke-PythonStep {
    param($Step)
    $py = if (Get-Command python -ErrorAction SilentlyContinue) { 'python' } elseif (Get-Command py -ErrorAction SilentlyContinue) { 'py' } else { $null }
    if (-not $py) { return @{ status = 'error'; output = 'python не найден' } }
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
    $tmp = Join-Path $AgentHome '.tmp.py'
    $repoPath = (Get-RepoPath) -replace "'", "''"
    $prelude = "import os, sys`n" +
        "REPO = r'$repoPath'`n" +
        "MAP_DIR = r'$(Get-MapDir)'`n" +
        "GAME_DIR = r'$GameDir'`n" +
        "sys.path[:0] = [os.path.join(REPO, 'tools', 'mapini'), os.path.join(REPO, 'tools', 'big')]`n"
    [IO.File]::WriteAllText($tmp, $prelude + $Step.code, [Text.Encoding]::UTF8)
    $out = (& $py $tmp 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $status = if ($code -eq 0) { 'ok' } else { 'error' }
    return @{ status = $status; output = $out; exit_code = $code }
}

function Invoke-DownloadStep {
    param($Step)
    $dir = Split-Path $Step.path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Invoke-WebRequest -Uri $Step.url -OutFile $Step.path -UseBasicParsing
    return @{ status = 'ok'; output = "скачано: $($Step.path)" }
}

function Set-FileFromRepo {
    param($Step)
    $target = if ($Step.path) { $Step.path } else { Join-Path (Get-MapDir) $Step.name }
    if ($Step.content) { $content = $Step.content } else {
        $r = Invoke-GitHub -Path "contents/$($Step.from)?ref=$($Step.ref)"
        $content = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($r.content -replace '\s', '')))
    }
    $parent = Split-Path $target -Parent
    if ($parent -and -not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Write-IniText -Path $target -Text $content -Backup
    return @{ status = 'ok'; output = "записано: $target" }
}

function Send-FileToRepo {
    param($Step)
    $path = if ($Step.path) { $Step.path } else { Join-Path (Get-MapDir) $Step.name }
    if (-not (Test-Path $path)) { return @{ status = 'error'; output = "нет файла $path" } }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 900000) { return @{ status = 'error'; output = "файл больше 900 КБ" } }
    $name = if ($Step.as) { $Step.as } else { Split-Path $path -Leaf }
    $repoPath = "agent/files/$name"
    $sha = $null
    try { $e = Invoke-GitHub -Path "contents/$repoPath`?ref=$ResultBranch"; if ($e -and -not ($e -is [array])) { $sha = $e.sha } } catch { }
    $body = @{ message = "file: $name"; content = [Convert]::ToBase64String($bytes); branch = $ResultBranch }
    if ($sha) { $body.sha = $sha }
    Invoke-GitHub -Method PUT -Path "contents/$repoPath" -Body $body | Out-Null
    return @{ status = 'ok'; output = "выгружено: $path" }
}

function Invoke-Task {
    param($Task, $Name)
    $result = [ordered]@{
        kind = 'bfme-agent-result'; id = $Name; host = $env:COMPUTERNAME
        received_utc = (Get-Date).ToUniversalTime().ToString('o')
        status = 'ok'; steps = @()
    }
    foreach ($step in @($Task.steps)) {
        try {
            $r = Invoke-Step $step
            $text = [string]$r.output
            if ($text.Length -gt 12000) { $text = $text.Substring(0, 12000) + "`n...[обрезано]" }
            $result.steps += [ordered]@{ action = $step.action; status = $r.status; output = $text }
            if ($r.status -eq 'rejected') { $result.status = 'rejected' }
            elseif ($r.status -eq 'error') { $result.status = 'error' }
        } catch {
            $result.steps += [ordered]@{ action = $step.action; status = 'error'; output = "ERR: $($_.Exception.Message)" }
            $result.status = 'error'
        }
    }
    return $result
}

# ------------------------------------------------------------------- loops ---
function Send-LocalHeartbeat {
    <# Мини-статус: жив ли агент, какая карта, когда последний раз просыпался. #>
    $info = [ordered]@{
        host = $env:COMPUTERNAME
        last_seen = (Get-Date).ToUniversalTime().ToString('o')
        map_dir = (Get-MapDir)
        channel = $(if (Get-SupabaseCfg) { 'supabase' } else { 'github' })
    }
    ($info | ConvertTo-Json) | Set-Content -Path (Join-Path $AgentHome 'last_seen.json') -Encoding UTF8
}

function Receive-SupabaseTask {
    <# Задача из 'tasks' без RPC claim_task: агент работает и с anon-ключом.
       Берём новейшую queued-задачу и снимаем её с очереди условным PATCH
       (фильтр status=eq.queued), поэтому две копии агента не возьмут одно и то же. #>
    param($Sb)
    $h = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)" }
    $base = ($Sb.url.TrimEnd('/')) + '/rest/v1/tasks'
    $q = '?select=*&status=eq.queued&order=created_at.asc&limit=1'
    $rows = @()
    try { $rows = @(Invoke-RestMethod -Uri ($base + $q) -Headers $h -Method GET) } catch {
        Log "tasks: $($_.Exception.Message)" 'warn'
        return $null
    }
    if ($rows.Count -eq 0 -or $null -eq $rows[0]) { return $null }
    $task = $rows[0]
    # условный захват: PATCH пройдёт, только если статус всё ещё queued
    $h2 = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'return=representation' }
    $patch = Get-Utf8Json @{ status = 'claimed'; claimed_by = $env:COMPUTERNAME; claimed_at = (Get-Date).ToUniversalTime().ToString('o') }
    try {
        $got = @(Invoke-RestMethod -Uri ($base + '?id=eq.' + $task.id + '&status=eq.queued') -Headers $h2 -Method PATCH -ContentType $JsonContentType -Body $patch)
    } catch {
        Log "захват задачи: $($_.Exception.Message)" 'warn'
        return $null
    }
    if ($got.Count -eq 0) { return $null }   # кто-то успел раньше
    return $task
}

function Get-AgentStatus {
    $cfg = Load-Config
    $task = $null
    try { $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop } catch { }
    $proc = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'bfme-agent\.ps1' -and $_.ProcessId -ne $PID })
    $sb = Get-SupabaseCfg
    return [ordered]@{
        configured = [bool]$cfg
        map_dir = (Get-MapDir)
        repo_dir = (Get-RepoDirOf)
        channel = $(if (-not $sb) { 'только GitHub' } elseif (Get-AgentToken) { 'Supabase (токен канала есть)' } else { 'Supabase (нужен setup)' })
        supabase = $(if ($sb) { $sb.url } else { 'нет' })
        autostart = $(if ($task) { [string]$task.State } else { 'нет' })
        processes = $proc.Count
        seen = $(if (Test-Path (Join-Path $AgentHome 'last_seen.json')) { (Get-Content (Join-Path $AgentHome 'last_seen.json') -Raw).Trim() } else { '' })
    }
}

function Invoke-GitHubPoll {
    $files = @()
    try { $files = Invoke-GitHub -Path 'contents/agent/cmd' } catch { Log "список задач: $($_.Exception.Message)" 'warn'; return @() }
    if ($files -isnot [array]) { return @() }
    $seenPath = Join-Path $AgentHome 'seen.json'
    $seen = @{}
    if (Test-Path $seenPath) {
        try { (Get-Content $seenPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $seen[$_.Name] = $true } } catch { }
    }
    $pending = @($files | Where-Object { $_.name -like '*.json' -and -not $seen[$_.name] })
    foreach ($f in $pending) {
        $raw = (Invoke-WebRequest -Uri $f.download_url -UseBasicParsing).Content
        try { $doc = $raw | ConvertFrom-Json } catch { Log "битый JSON: $($f.name)" 'error'; $seen[$f.name] = $true; continue }
        if ($doc.enabled -eq $false) { $seen[$f.name] = $true; continue }
        Log "задача из GitHub: $($f.name)"
        $res = Invoke-Task -Task $doc -Name $f.name
        $stem = [IO.Path]::GetFileNameWithoutExtension($f.name)
        if (Publish-Result -Name "$stem.result.json" -Json ($res | ConvertTo-Json -Depth 12)) {
            Log "результат: $stem.result.json" 'ok'
            $seen[$f.name] = $true
        }
    }
    if ($pending.Count -gt 0) {
        if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
        ($seen | ConvertTo-Json) | Set-Content -Path $seenPath -Encoding UTF8
    }
}

function Invoke-SupabasePoll {
    param($Sb)
    $task = $null
    $token = Get-AgentToken
    if ($token) {
        $rows = @(Invoke-SbRpc -Sb $Sb -Fn 'agent_claim' -Body @{ p_token = $token; p_host = $env:COMPUTERNAME })
        if ($rows.Count -gt 0 -and $null -ne $rows[0] -and $rows[0].id) { $task = $rows[0] }
    }
    if (-not $task) { $task = Get-CurrentTaskSupabase $Sb }
    if (-not $task) { $task = Receive-SupabaseTask $Sb }
    if (-not $task) { return }
    Log "задача из Supabase: $($task.kind) $($task.title)" 'ok'
    $res = Invoke-Task -Task $task -Name "task-$($task.id)"
    try { Send-TaskResultSupabase -Sb $Sb -Task $task -Result $res; Log "результат отправлен в Supabase" 'ok' }
    catch { Log "результат не ушёл: $($_.Exception.Message)" 'error' }
    try {
        $name = "task-$($task.id).result.json"
        Publish-Result -Name $name -Json ($res | ConvertTo-Json -Depth 12) | Out-Null
    } catch { }
}

# -------------------------------------------------------------------- modes --
function Mode-Setup {
    Clear-Host
    Say ''
    Say '  BFME map bridge - setup' 'White'
    Say '  =======================' 'DarkGray'
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }

    $cfgOld = Load-Config
    $old = $null; $oldMap = $null; $oldRepo = $null
    if ($cfgOld) { $old = $cfgOld.github_token; $oldMap = $cfgOld.map_dir; $oldRepo = $cfgOld.repo_dir }

    Head '1/6 окружение'
    Ok ("PowerShell {0}" -f $PSVersionTable.PSVersion)
    if (Get-Command python -ErrorAction SilentlyContinue) { Ok ("python: " + (& python --version 2>&1)) } else { Warn2 'python не найден' }
    if (Get-Command git -ErrorAction SilentlyContinue) { Ok ("git: " + (& git --version)) } else { Warn2 'git не найден' }
    if (Test-Path $GameExe) { Ok ("игра: $GameExe") } else { Warn2 ("нет $GameExe") }

    Head '2/6 папка карты'
    if (-not $MapDir -and $oldMap) { $MapDir = $oldMap }
    if (-not $MapDir) { $MapDir = $DefaultMap }
    $MapDir = Ask "папка карты (Enter = $MapDir)" $MapDir
    foreach ($f in @('map.ini', 'map.str')) {
        if (Test-Path (Join-Path $MapDir $f)) { Ok "$f найден" } else { Warn2 "нет $f в папке" }
    }

    Head '3/6 GitHub'
    if ($old) { Ok 'токен уже сохранён (Enter = оставить)' }
    Say '  classic token со scope repo: https://github.com/settings/tokens' 'DarkGray'
    $sec = Read-Host '  токен' -AsSecureString
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    if ([string]::IsNullOrWhiteSpace($plain)) { $plain = $old }
    if (-not $plain) { Err 'токен обязателен'; Read-Host 'Enter'; return 1 }
    $Token = $plain

    Head '4/6 код моста'
    # если скрипт запущен из скачанного репозитория (например C:\Projects\bfme-mod),
    # рабочая копия должна быть именно там: иначе git pull и update тянут разные папки
    if ($HereDir -and (Test-Path (Join-Path (Split-Path -Parent $HereDir) 'agent\bfme-agent.ps1'))) {
        $fromRepo = Split-Path -Parent $HereDir
        if (-not $RepoDir -or $RepoDir -ne $fromRepo) {
            if ($RepoDir) { Say ("  скрипт запущен из {0}; беру эту папку вместо {1}" -f $fromRepo, $RepoDir) 'DarkGray' }
            $RepoDir = $fromRepo
        }
    }
    if (-not $RepoDir) { if ($oldRepo) { $RepoDir = $oldRepo } else { $RepoDir = $DefaultRepo } }
    try { Sync-RepoFiles -Target $RepoDir -Repo $Repo -Ref $Ref; Ok "рабочая копия: $RepoDir" }
    catch { Err "не смог скачать код: $($_.Exception.Message)"; Read-Host 'Enter'; return 1 }

    Head '5/6 конфигурация'
    $sb = $null
    $sbFile = Join-Path $RepoDir 'config\supabase.json'
    if (Test-Path $sbFile) {
        try { $sb = Get-Content $sbFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        if ($sb -and $sb.url) { Ok 'быстрый канал Supabase: локальный ключ' }
    }
    if (-not $sb) {
        $pubFile = Join-Path $RepoDir 'config\supabase.public.json'
        if (Test-Path $pubFile) {
            try { $sb = Get-Content $pubFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
            if ($sb -and $sb.url) { Ok 'быстрый канал Supabase: публичный ключ + токен агента' }
        }
    }
    if (-not $sb) { Warn2 'Supabase не настроен -> агент будет работать через GitHub (медленнее: до 60 c на задачу)' }

    $agentToken = Get-AgentToken
    if ($agentToken) {
        Ok 'токен канала Supabase уже есть на этом ПК'
    } elseif ($sb) {
        try {
            $agentToken = Install-AgentToken $sb
            Ok 'токен канала Supabase создан и зарегистрирован'
        } catch { Warn2 ("токен канала не создан: " + $_.Exception.Message) }
    }

    Save-Config ([ordered]@{
        repo = $Repo; github_token = $Token; map_dir = $MapDir; repo_dir = $RepoDir
        map_name = $MapName; game_exe = $GameExe; supabase = $sb; agent_token = $agentToken
        poll_seconds = 5; saved_at = (Get-Date).ToUniversalTime().ToString('o')
    })
    Ok 'config.json сохранён (скрытый)'

    # агент мог уже работать со старой версией/старым конфигом — гасим его
    $killed = Stop-AgentProcesses
    if ($killed -gt 0) {
        Say ("  старый агент остановлен (процессов: {0})" -f $killed) 'DarkGray'
        Start-Sleep -Milliseconds 800
    }

    Head '6/6 автозапуск и self test'
    if (-not $NoInstallTask) {
        try {
            Install-AgentTask
            Ok "автозапуск зарегистрирован: планировщик, задача '$TaskName'"
        } catch {
            Warn2 "автозапуск не зарегистрирован: $($_.Exception.Message)"
            Warn2 'агент можно запускать вручную: bfme-agent.ps1 run'
        }
    }
    Mode-SelfTest

    if (-not $NoInstallTask) {
        try {
            Start-AgentBackground
            Start-Sleep -Seconds 2
            $alive = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -and $_.CommandLine -match 'bfme-agent\.ps1' }).Count
            if ($alive -gt 0) { Ok ("агент работает в фоне (процессов: {0})" -f $alive) }
            else { Warn2 'процесс агента не виден; проверь status.bat и лог' }
        } catch { Warn2 "не смог запустить агент: $($_.Exception.Message)" }
    }

    Head 'готово'
    Say '  Больше ничего запускать не нужно: агент работает в фоне и стартует при входе в Windows.' 'White'
    Say ("  Логи: {0}" -f (Get-LogPath)) 'DarkGray'
    Say ("  Код:  {0}" -f $HereDir) 'DarkGray'
    Say '  Проверить:  status.bat' 'DarkGray'
    Say '  Остановить: stop.bat' 'DarkGray'
    Say ''
    Read-Host '  Enter - закрыть'
    return 0
}

function Mode-SelfTest {
    $cfg = Load-Config
    if ($cfg) {
        if (-not $Token) { $Token = $cfg.github_token }
        if (-not $MapDir) { $MapDir = $cfg.map_dir }
        if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
    }
    $dir = Get-MapDir
    $ini = Join-Path $dir 'map.ini'
    Say ("  карта   : {0} ({1} строк)" -f $dir, $(if (Test-Path $ini) { @([regex]::Split((Read-IniText $ini), "`r`n|`n|`r")).Count } else { 0 }))
    Say ("  игра    : {0} -> {1}" -f $GameExe, $(if (Test-Path $GameExe) { 'есть' } else { 'НЕТ' }))
    $sb = Get-SupabaseCfg
    Say ("  Supabase: {0}" -f $(if ($sb) { 'настроен' } else { 'нет' }))
    if ($sb) {
        $check = Test-SbAgentChannel $sb
        if ($check.ok) { Ok ('канал Supabase: ' + $check.reason) }
        else {
            Warn2 ('канал Supabase не отвечает: ' + $check.reason)
            Warn2 'агент продолжит через GitHub; канал можно починить позже (update.bat)'
        }
    }
    if (-not $Token) { Err 'нет токена'; return 1 }
    try {
        $me = Invoke-RestMethod -Uri 'https://api.github.com/user' -Headers @{ Authorization = "Bearer $Token"; 'User-Agent' = 'bfme-agent' }
        Ok ("аккаунт GitHub: {0}" -f $me.login)
    } catch { Err "токен не принят: $($_.Exception.Message)"; return 1 }
    try { $null = Invoke-GitHub -Path ''; Ok ("репозиторий: {0}" -f $Repo) }
    catch { Err $_.Exception.Message; return 1 }
    $payload = 'selftest ' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    if (Publish-Result -Name 'selftest.json' -Json (@{ kind = 'selftest'; stamp = (Get-Date).ToUniversalTime().ToString('o'); host = $env:COMPUTERNAME; payload = $payload } | ConvertTo-Json)) {
        Ok "запись в $ResultBranch : $payload"
    } else { Err 'запись результата не удалась (права токена?)' }
    $sb = Get-SupabaseCfg
    if ($sb) {
        try { Send-Heartbeat $sb; Ok 'heartbeat в Supabase: ok' }
        catch { Warn2 "heartbeat не ушёл: $($_.Exception.Message)" }
    }
    return 0
}

function Mode-Run {
    $script:Quiet = $true
    # один экземпляр на пользователя: setup может стартовать агент, а планировщик
    # в этот же момент поднять второй. Две копии дрались бы за seen.json и лог.
    $mutex = New-Object System.Threading.Mutex($false, 'bfme-agent-bridge')
    $mine = $false
    try { $mine = $mutex.WaitOne(0) } catch { $mine = $false }
    if (-not $mine) {
        Log 'агент уже запущен (второй экземпляр не нужен)' 'warn'
        return 0
    }
    $cfg = Load-Config
    if (-not $cfg) { Log 'нет config.json - запусти setup.bat' 'error'; return 1 }
    if (-not $Token) { $Token = $cfg.github_token }
    $MapDir = Get-MapDir
    $RepoDir = Get-RepoDirOf
    Log ("карта: {0}" -f $MapDir)
    Log ("код:   {0}" -f $RepoDir)
    $sb = Get-SupabaseCfg
    if ($sb -and -not (Get-AgentToken)) { Install-AgentToken $sb | Out-Null }
    $interval = if ($sb) { 5 } elseif ($cfg.poll_seconds) { [Math]::Max(30, [int]$cfg.poll_seconds) } else { 30 }

    # свежий код при старте: агент живёт в фоне неделями, а правки идут в main
    try {
        $u = Invoke-SelfUpdate @{}
        Log ("обновление при старте: " + (($u.output -replace "`r`n", ' / ')).Trim()) 'info'
        if ($u.output -match 'обновлено из git') {
            $MapDir = Get-MapDir
            $RepoDir = Get-RepoDirOf
        }
    } catch { Log ("обновление не прошло: " + $_.Exception.Message) 'warn' }

    Log ("агент стартовал: хост {0}, канал {1}, интервал {2} c" -f $env:COMPUTERNAME, $(if ($sb) { 'Supabase' } else { 'GitHub' }), $interval) 'ok'
    $lastBeat = [DateTime]::MinValue
    do {
        if ($sb) {
            if (((Get-Date) - $lastBeat).TotalSeconds -ge 25) {
                try { Send-Heartbeat $sb; $lastBeat = Get-Date } catch { Log "heartbeat: $($_.Exception.Message)" 'warn' }
            }
            try { Invoke-SupabasePoll $sb } catch { Log "supabase: $($_.Exception.Message)" 'warn' }
        }
        if (-not $sb) { try { Send-LocalHeartbeat } catch { } }
        try { Invoke-GitHubPoll } catch { Log "github: $($_.Exception.Message)" 'warn' }
        if ($Once) { break }
        if ($script:RestartAfterTask) {
            Log 'код обновился — перезапускаю агент, чтобы работала новая версия' 'ok'
            $script:RestartAfterTask = $false
            if ($mine) { try { $mutex.ReleaseMutex() } catch { } }
            Start-Sleep -Milliseconds 300
            try { Start-AgentBackground } catch { Log ("перезапуск не удался: " + $_.Exception.Message) 'error' }
            return 0
        }
        Start-Sleep -Seconds $interval
    } while ($true)
    if ($mine) { try { $mutex.ReleaseMutex() } catch { } }
    return 0
}

# ----------------------------------------------------------- windows glue ----
function Install-AgentTask {
    <# Автозапуск при входе в систему, без прав администратора.
       Задача запускает агент скрыто и перезапускает его при падении. #>
    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { Join-Path $AgentHome 'bfme-agent.ps1' }
    $arg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$scriptPath`" run"

    $workDir = if ($scriptPath -match '\\agent\\') { Split-Path -Parent $scriptPath } else { $AgentHome }
    $action = New-ScheduledTaskAction -Execute $ps -Argument $arg -WorkingDirectory $workDir
    # два триггера: вход в систему и каждые 15 минут (если процесс упал или его убили)
    # Основная задача: автозапуск при входе (внутри — бесконечный цикл).
    # ВНИМАНИЕ: в ней не должно быть ожидания ввода; повторяющаяся задача с циклом
    # не запустится, пока жива предыдущая.
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -StartWhenAvailable -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings `
        -Principal $principal -Description 'BFME map bridge agent' -Force | Out-Null

    # Сторож: каждые 10 минут проверяет, жив ли агент, и поднимает его. Он короткий
    # (без цикла и без ввода), поэтому повторение не блокируется.
    $watchArg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$scriptPath`" ensure"
    $watchAction = New-ScheduledTaskAction -Execute $ps -Argument $watchArg -WorkingDirectory $workDir
    $watchTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
        -RepetitionInterval (New-TimeSpan -Minutes 10)
    $watchSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName "$TaskName watchdog" -Action $watchAction -Trigger $watchTrigger `
        -Settings $watchSettings -Principal $principal -Description 'BFME map bridge agent watchdog' -Force | Out-Null
}

function Uninstall-AgentTask {
    $ok = $false
    foreach ($n in @($TaskName, "$TaskName watchdog")) {
        try { Unregister-ScheduledTask -TaskName $n -Confirm:$false -ErrorAction Stop; $ok = $true } catch { }
    }
    return $ok
}

function Start-AgentBackground {
    <# Запустить агент отдельным процессом, не связанным с текущим.

       Через cmd /c start: процесс переживает выход родителя (иначе самоперезапуск
       после update убивал агента вместе со старым процессом). #>
    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { Join-Path $AgentHome 'bfme-agent.ps1' }
    $line = 'start "" "' + $ps + '" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $scriptPath + '" run'
    Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $line) -WindowStyle Hidden | Out-Null
}

function Get-AgentProcesses {
    <# Все живые копии агента, кроме текущего процесса. #>
    return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'bfme-agent\.ps1' -and $_.ProcessId -ne $PID })
}

function Mode-Ensure {
    <# Сторожевая проверка для планировщика: если агент не работает - поднять.
       Ничего не печатает и не ждёт ввода, чтобы задача могла идти по расписанию. #>
    $cfg = Load-Config
    if (-not $cfg) { return 1 }
    $alive = @(Get-AgentProcesses)
    if ($alive.Count -gt 0) { return 0 }
    Log 'сторож: агент не работает, поднимаю' 'warn'
    Start-AgentBackground
    return 0
}

function Sync-RepoFiles {
    param([string]$Target, [string]$Repo, [string]$Ref)
    $zip = Join-Path $env:TEMP 'bfme-src.zip'
    $tmp = Join-Path $env:TEMP 'bfme-src'
    Invoke-WebRequest "https://codeload.github.com/$Repo/zip/refs/heads/$Ref" -OutFile $zip -UseBasicParsing
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $zip $tmp -Force
    $root = (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName
    if (Test-Path (Join-Path $Target '.git')) {
        $old = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & git -C $Target pull --ff-only 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { return }
        } catch { } finally { $ErrorActionPreference = $old }
    }
    if (Test-Path $Target) { Copy-Item (Join-Path $root '*') $Target -Recurse -Force }
    else { Move-Item $root $Target }
}

function Stop-AgentProcesses {
    <# Погасить все копии агента, кроме текущего процесса. #>
    $killed = 0
    foreach ($proc in @(Get-AgentProcesses)) {
        try { Stop-Process -Id $proc.ProcessId -Force; $killed++ } catch { }
    }
    return $killed
}

function Mode-Stop {
    $killed = Stop-AgentProcesses
    $found = $killed -gt 0
    $t = Uninstall-AgentTask
    Say ("  агент остановлен: {0}" -f $(if ($found) { "да, процессов: $killed" } else { 'процесс не найден' }))
    Say ("  автозапуск снят: {0}" -f $(if ($t) { 'да' } else { 'задачи не было' }))
    Read-Host '  Enter - закрыть'
    return 0
}

function Mode-Status {
    $st = Get-AgentStatus
    Head 'состояние агента'
    Say ("  настроен:      {0}" -f $(if ($st.configured) { 'да' } else { 'НЕТ - запусти setup.bat' }))
    Say ("  папка карты:   {0}" -f $st.map_dir)
    Say ("  код:           {0}" -f $st.repo_dir)
    Say ("  автозапуск:    {0}" -f $st.autostart)
    Say ("  процессов:     {0}" -f $st.processes)
    Say ("  канал:         {0}" -f $st.channel)
    Say ("  Supabase:      {0}" -f $st.supabase)
    if ($st.seen) { Say ("  последний раз: {0}" -f $st.seen) }
    Say ''
    return 0
}

function Mode-Update {
    Head 'обновление кода агента'
    $r = Invoke-SelfUpdate @{}
    Say ('  ' + $r.output)
    Say ''
    Say ("  файл агента: {0}" -f (Join-Path (Get-RepoDirOf) 'agent\bfme-agent.ps1')) 'DarkGray'
    Say ''
    Say '  если файл агента обновился, автозапуск подхватит его при следующем входе;' 'DarkGray'
    Say '  чтобы применить сразу: stop.bat, затем setup.bat' 'DarkGray'
    Say ''
    return 0
}

# --------------------------------------------------------------------- main --
try {
switch ($Mode) {
    'setup' { exit (Mode-Setup) }
    'run'   { exit (Mode-Run) }
    'stop'  { exit (Mode-Stop) }
    'status' { exit (Mode-Status) }
    'selftest' { exit (Mode-SelfTest) }
    'update' { exit (Mode-Update) }
    'ensure' { exit (Mode-Ensure) }
}
} catch {
    Log ("НЕОЖИДАННАЯ ОШИБКА: {0}" -f $_.Exception.Message) 'error'
    Log ($_.ScriptStackTrace) 'error'
    Write-Host ''
    Say ("  ошибка: {0}" -f $_.Exception.Message) 'Red'
    Say ("  лог: {0}" -f (Get-LogPath)) 'DarkGray'
    if ($Mode -ne 'run') { Read-Host '  Enter - закрыть' }
    exit 1
}
