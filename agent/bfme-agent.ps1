#Requires -Version 5.1
<#
    bfme-agent.ps1 — мост между песочницей и твоим ПК.

    Транспорт: GitHub Contents API.
      agent/cmd/*.json       <- команды (пишет агент в песочнице)
      ветка agent-results    <- результаты (пишет этот скрипт)

    Режимы:
      по умолчанию      dry-run: команды читаются, ничего не меняется
      -AllowExecution   реальное выполнение
      -NoBackup         не делать резервную копию файлов карты перед правкой

    Команды: patch / ini / file / str / ps / python / download.
    Правка файлов карты всегда пишет .bak рядом и проверяет round-trip.
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Creative36711/bfme-mod',
    [string]$Token = $env:BFME_GITHUB_TOKEN,
    [string]$CmdDir = 'agent/cmd',
    [string]$ResultBranch = 'agent-results',
    [string]$WorkDir = (Join-Path $env:USERPROFILE 'bfme-agent'),
    [string]$MapDir = '',
    [string]$RepoDir = '',
    [string]$MapName = 'helms-deep',
    [int]$PollSeconds = 30,
    [switch]$AllowExecution,
    [switch]$NoBackup,
    [switch]$Once,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$script:ApiRoot = 'https://api.github.com'
$script:MaxOutputChars = 15000
$DefaultMapDir = 'C:\Users\Creative\AppData\Roaming\My Rise of the Witch-king Files\Maps\helms deep ai'

# ---------------------------------------------------------------- infrastructure
function Write-Log {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date).ToUniversalTime().ToString('HH:mm:ss'), $Message
    $color = 'Gray'
    if ($Message -match '^ERR') { $color = 'Red' }
    elseif ($Message -match '^OK') { $color = 'Green' }
    elseif ($Message -match '^WARN') { $color = 'Yellow' }
    Write-Host $line -ForegroundColor $color
    try {
        $logDir = Join-Path $WorkDir 'logs'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        Add-Content -Path (Join-Path $logDir 'agent.log') -Value $line
    } catch { }
}

function Invoke-GitHub {
    param([string]$Method = 'GET', [string]$Path, $Body)
    if (-not $script:Token) { throw 'нет токена GitHub: запусти setup.bat' }
    $headers = @{
        Authorization          = "Bearer $script:Token"
        Accept                 = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
        'User-Agent'           = 'bfme-agent'
    }
    $params = @{ Method = $Method; Uri = "$($script:ApiRoot)/repos/$Repo/$Path"; Headers = $headers }
    if ($null -ne $Body) {
        $params.Body = ($Body | ConvertTo-Json -Depth 10 -Compress)
        $params.ContentType = 'application/json; charset=utf-8'
    }
    Invoke-RestMethod @params
}

function Publish-Result {
    param([string]$Name, [string]$Json)
    $path = "agent/results/$Name"
    $sha = $null
    try {
        $existing = Invoke-GitHub -Path "contents/$path`?ref=$ResultBranch"
        if ($existing -and -not ($existing -is [array])) { $sha = $existing.sha }
    } catch { }
    $body = @{
        message = "result: $Name"
        content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Json))
        branch  = $ResultBranch
    }
    if ($sha) { $body.sha = $sha }
    try {
        Invoke-GitHub -Method PUT -Path "contents/$path" -Body $body | Out-Null
        return $true
    } catch {
        Write-Log "ERR не смог опубликовать $path : $($_.Exception.Message)"
        return $false
    }
}

# ---------------------------------------------------------------------- helpers
function Get-MapDir {
    param($Step)
    if ($Step.map_dir) { return [Environment]::ExpandEnvironmentVariables($Step.map_dir) }
    if ($MapDir) { return $MapDir }
    return $DefaultMapDir
}

function Read-TextFile {
    param([string]$Path)
    if (-not (Test-Path $Path)) { throw "файл не найден: $Path" }
    $bytes = [IO.File]::ReadAllBytes($Path)
    $enc = [Text.Encoding]::GetEncoding(1251)   # cp1251: кириллица в map.str не ломается
    return $enc.GetString($bytes)
}

function Write-TextFile {
    param([string]$Path, [string]$Text, [switch]$Backup)
    if ($Backup -and -not $NoBackup -and (Test-Path $Path)) {
        $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
        Copy-Item $Path "$Path.$stamp.bak" -Force
    }
    $enc = [Text.Encoding]::GetEncoding(1251)
    $bytes = $enc.GetBytes($Text)
    [IO.File]::WriteAllBytes($Path, $bytes)
    return $bytes.Length
}

function Split-IniLines {
    param([string]$Text)
    return [regex]::Split($Text, "`r`n|`n|`r")
}

function Find-BlockRange {
    <#
        Возвращает @{start=;end=} — индексы строк блока `Object NAME ... End`
        с учётом вложенности. Поддерживает `Object NAME` / `Object NAME 2` (дубликаты).
    #>
    param([string[]]$Lines, [string]$Type, [string]$Name, [int]$Occurrence = 0)
    $typeL = $Type.ToLower()
    $hits = New-Object System.Collections.ArrayList
    $depth = 0
    $open = -1

    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        $trim = $line.Trim()
        if ($trim -cmatch '^\s*(?:;|//)') { continue }

        if ($depth -eq 0) {
            if ($trim -match "^(?i)($([regex]::Escape($Type)))\s+(\S+)\s*$" -and $Matches[2] -eq $Name) {
                $open = $i
                $depth = 1
                continue
            }
            if ($trim -match '^(?i)(Object|Weapon|CommandSet|Upgrade|FXList|OCL|ModifierList|Armor|Science|SpecialPower|CommandButton|Locomotor|ParticleSystem|PlayerTemplate|MappedImage|WeaponBonus|ObjectCreationList|AIData)\s+\S+') {
                $depth = 1
                continue
            }
        } else {
            if ($trim -match '^(?i)End\b') {
                $depth--
                if ($depth -eq 0 -and $open -ge 0) {
                    [void]$hits.Add(@{ start = $open; end = $i })
                    $open = -1
                }
                continue
            }
            if ($trim -match '^(?i)(Object|Weapon|CommandSet|Module|Behavior|Draw|Body|Armor|ExperienceLevel|LocomotorSet|WeaponSet|ClientBehavior|Weapon)$' -or
                $trim -match '^(?i)(Object|Module|Behavior|Draw|Body|Armor|ExperienceLevel|LocomotorSet|WeaponSet|ClientBehavior|Weapon)\s+\S+') {
                $depth++
            }
        }
    }
    if ($hits.Count -eq 0) { return $null }
    if ($Occurrence -ge $hits.Count) { $Occurrence = $hits.Count - 1 }
    return $hits[$Occurrence]
}

function Test-IniSanity {
    <# Проверяем баланс End и что каждая строка внутри блока выглядит как Key = Value / Key Value. #>
    param([string[]]$Lines)
    $problem = @()
    $openBlocks = 0
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $trim = $Lines[$i].Trim()
        if ($trim -eq '' -or $trim -cmatch '^(?:;|//)') { continue }
        if ($trim -match '^(?i)End\b') { $openBlocks--; if ($openBlocks -lt 0) { $problem += "line $($i+1): лишний End" }; continue }
        if ($trim -match '^(?i)(Object|Weapon|CommandSet|Upgrade|ModifierList|Armor|Science|SpecialPower|CommandButton|Locomotor|FXList|OCL)\s+\S+\s*$') { $openBlocks++; continue }
        if ($trim -notmatch '=' -and $trim -notmatch '^(?i)(RemoveModule|AddModule|ReplaceModule|RemoveUpgrade|AddUpgrade|RemoveScience|AddScience|AddBehavior|RemoveBehavior|ReplaceBehavior|RemoveAllUpgrades)\b' -and $trim -notmatch '^\d+$') {
            $problem += "line $($i+1): не похоже на Key = Value -> $trim"
        }
    }
    return @{ problems = $problem; unclosed = $openBlocks }
}

# ---------------------------------------------------------------- file actions
function Invoke-IniRead {
    param($Step)
    $dir = Get-MapDir $Step
    $file = if ($Step.file) { Join-Path $dir $Step.file } else { Join-Path $dir 'map.ini' }
    $text = Read-TextFile $file
    $lines = @(Split-IniLines $text)
    if ($Step.block) {
        $range = Find-BlockRange -Lines $lines -Type $Step.block.type -Name $Step.block.name -Occurrence ([int]$Step.block.occurrence)
        if (-not $range) { return @{ status = 'ok'; output = "блок $($Step.block.type) $($Step.block.name) не найден в $file" } }
        return @{ status = 'ok'; output = ($lines[$range.start..$range.end] -join "`n") }
    }
    if ($Step.grep) {
        $out = @()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $Step.grep) { $out += ('{0,5}: {1}' -f ($i + 1), $lines[$i]) }
        }
        return @{ status = 'ok'; output = ($out -join "`n") }
    }
    $head = if ($Step.head) { [int]$Step.head } else { 120 }
    return @{ status = 'ok'; output = "== $file ($($lines.Count) строк) ==`n" + (($lines[0..([Math]::Min($head, $lines.Count) - 1)]) -join "`n") }
}

function Invoke-FilePull {
    <# Забрать файл карты с ПК в песочницу: кладём в ветку agent-results. #>
    param($Step)
    $path = if ($Step.path) { $Step.path } else { Join-Path (Get-MapDir $Step) $Step.name }
    if (-not (Test-Path $path)) { return @{ status = 'error'; output = "нет файла $path" } }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 900000) {
        return @{ status = 'error'; output = "файл $($bytes.Length) байт — больше лимита Contents API (900 КБ)" }
    }
    $name = if ($Step.as) { $Step.as } else { Split-Path $path -Leaf }
    $repoPath = "agent/files/$name"
    $sha = $null
    try { $e = Invoke-GitHub -Path "contents/$repoPath`?ref=$ResultBranch"; if ($e -and -not ($e -is [array])) { $sha = $e.sha } } catch { }
    $body = @{
        message = "file: $name"
        content = [Convert]::ToBase64String($bytes)
        branch  = $ResultBranch
    }
    if ($sha) { $body.sha = $sha }
    Invoke-GitHub -Method PUT -Path "contents/$repoPath" -Body $body | Out-Null
    return @{ status = 'ok'; output = "выгружено: $path -> $ResultBranch : $repoPath ($($bytes.Length) байт)" }
}

function Invoke-FilePut {
    <# Положить файл из репозитория на ПК (ассет, ini, скрипт). #>
    param($Step)
    $dir = Get-MapDir $Step
    $target = if ($Step.path) { $Step.path } else { Join-Path $dir $Step.name }
    $content = $null
    if ($Step.content) {
        $content = $Step.content
    } else {
        $r = Invoke-GitHub -Path "contents/$($Step.from)?ref=$($Step.ref)"
        $content = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($r.content -replace '\s', '')))
    }
    $parent = Split-Path $target -Parent
    if ($parent -and -not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Write-TextFile -Path $target -Text $content -Backup | Out-Null
    return @{ status = 'ok'; output = "записано: $target" }
}

function Get-PythonCmd {
    if (Get-Command python -ErrorAction SilentlyContinue) { return @('python') }
    if (Get-Command py -ErrorAction SilentlyContinue) { return @('py', '-3') }
    return $null
}

function Invoke-MapKit {
    <# Вызов tools/mapini/cli.py: единая логика правки/сверки. #>
    param([string[]]$CliArgs)
    $py = Get-PythonCmd
    if (-not $py) { return @{ status = 'error'; output = 'python не найден на PATH' } }
    $tools = if ($RepoDir) { Join-Path $RepoDir 'tools\mapini\cli.py' } else { Join-Path $WorkDir 'repo\tools\mapini\cli.py' }
    if (-not (Test-Path $tools)) { return @{ status = 'error'; output = "нет mapkit: $tools" } }
    $exe = $py[0]
    $pre = @()
    if ($py.Count -gt 1) { $pre = $py[1..($py.Count - 1)] }
    $all = $pre + @($tools) + $CliArgs
    $out = & $exe @all 2>&1 | Out-String
    $code = $LASTEXITCODE
    $status = switch ($code) { 0 { 'ok' } 2 { 'diverged' } default { 'error' } }
    return @{ status = $status; output = $out }
}

function Get-RepoDir {
    param($Step)
    if ($Step.repo_dir) { return $Step.repo_dir }
    if ($RepoDir) { return $RepoDir }
    return (Join-Path $WorkDir 'repo')
}

function Invoke-Sync {
    <# Привести map.ini/map.str на диске к манифестам из репозитория. #>
    param($Step)
    $repo = Get-RepoDir $Step
    $mapName = if ($Step.map_name) { $Step.map_name } else { $MapName }
    $dir = Get-MapDir $Step
    if ($Step.pull) {
        try { & git -C $repo pull --ff-only 2>&1 | Out-Null } catch { }
    }
    $cli = @('sync', '--map-dir', $dir, '--src', $repo, '--map-name', $mapName)
    if ($Step.check) { $cli += '--check' }
    if ($Step.dry_run) { $cli += '--dry-run' }
    return (Invoke-MapKit $cli)
}

function Invoke-Import {
    <# Снять манифесты с текущих файлов карты в папку репозитория. #>
    param($Step)
    $repo = Get-RepoDir $Step
    $mapName = if ($Step.map_name) { $Step.map_name } else { $MapName }
    $dir = Get-MapDir $Step
    $out = if ($Step.out) { $Step.out } else { Join-Path $repo "maps\$mapName" }
    $cli = @('import', '--map-dir', $dir, '--out', $out, '--map-name', $mapName)
    if ($Step.objects) { $cli += @('--objects', $Step.objects) }
    if ($Step.copy_raw) { $cli += '--copy-raw' }
    $res = Invoke-MapKit $cli
    if ($Step.commit -and $RepoDir) {
        try {
            & git -C $repo add "maps/$mapName" 2>&1 | Out-Null
            & git -C $repo -c user.name="bfme-agent" -c user.email="agent@bfme.local" commit -m "import: $mapName" 2>&1 | Out-Null
            & git -C $repo push 2>&1 | Out-Null
            $res.output += "`nзакоммичено и запушено"
        } catch { $res.output += "`ngit: $($_.Exception.Message)" }
    }
    return $res
}

function Invoke-Lint {
    param($Step)
    $dir = Get-MapDir $Step
    return (Invoke-MapKit @('lint', '--map-dir', $dir))
}

function Invoke-ShellScript {
    param($Step)
    if ($Step.action -eq 'ps') {
        $out = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Step.code 2>&1 | Out-String
        return @{ status = 'ok'; output = $out }
    }
    $tmp = Join-Path $WorkDir '.tmp-script.py'
    if (-not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }
    [IO.File]::WriteAllText($tmp, $Step.code, [Text.Encoding]::UTF8)
    $out = & python $tmp 2>&1 | Out-String
    return @{ status = 'ok'; output = $out }
}

function Invoke-Download {
    param($Step)
    if (-not $Step.url -or -not $Step.path) { throw 'download требует url и path' }
    $dir = Split-Path $Step.path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Invoke-WebRequest -Uri $Step.url -OutFile $Step.path -UseBasicParsing
    return @{ status = 'ok'; output = "скачано: $($Step.path) ($((Get-Item $Step.path).Length) байт)" }
}

# ------------------------------------------------------------------ execution
function Invoke-CommandFile {
    param([string]$Name, [string]$Raw)
    $result = [ordered]@{
        kind         = 'bfme-agent-result'
        id           = $Name
        received_utc = (Get-Date).ToUniversalTime().ToString('o')
        host         = $env:COMPUTERNAME
        mode         = $(if ($AllowExecution) { 'execute' } else { 'dry-run' })
        status       = 'ok'
        steps        = @()
    }
    try { $doc = $Raw | ConvertFrom-Json } catch {
        $result.status = 'rejected'; $result.error = "битый JSON: $($_.Exception.Message)"; return $result
    }

    # страховка: снимок файлов карты перед любой командой, пишущей на диск
    $writes = @($doc.steps | Where-Object { $_.action -in @('sync', 'import', 'file', 'ps', 'python') })
    if ($AllowExecution -and -not $NoBackup -and $writes.Count -gt 0) {
        $safetyDir = Join-Path (Get-MapDir @{}) '_agent-backup'
        try {
            New-Item -ItemType Directory -Path $safetyDir -Force | Out-Null
            $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
            foreach ($f in @('map.ini', 'map.str')) {
                $src = Join-Path (Get-MapDir @{}) $f
                if (Test-Path $src) { Copy-Item $src (Join-Path $safetyDir "$stamp.$f") -Force }
            }
            Get-ChildItem $safetyDir | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 |
                Remove-Item -Force -ErrorAction SilentlyContinue
            Write-Log "страховочный снимок: $stamp"
        } catch { Write-Log "WARN снимок не сделан: $($_.Exception.Message)" }
    }

    foreach ($step in @($doc.steps)) {
        if (-not $AllowExecution) {
            $result.steps += [ordered]@{ action = $step.action; status = 'dry-run'; output = '[dry-run] не выполнялось' }
            continue
        }
        try {
            $r = switch ($step.action) {
                'sync'     { Invoke-Sync $step }
                'import'   { Invoke-Import $step }
                'lint'     { Invoke-Lint $step }
                'ini_read' { Invoke-IniRead $step }
                'file'     { Invoke-FilePut $step }
                'pull'     { Invoke-FilePull $step }
                'ps'       { Invoke-ShellScript $step }
                'python'   { Invoke-ShellScript $step }
                'download' { Invoke-Download $step }
                default    { @{ status = 'error'; output = "неизвестное действие '$($step.action)'" } }
            }
            $text = [string]$r.output
            if ($text.Length -gt $script:MaxOutputChars) { $text = $text.Substring(0, $script:MaxOutputChars) + "`n...[обрезано]" }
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

function Invoke-PollOnce {
    $files = @()
    try { $files = Invoke-GitHub -Path "contents/$CmdDir" } catch {
        Write-Log "ERR список $CmdDir : $($_.Exception.Message)"; return
    }
    if ($files -isnot [array]) { return }

    $seenPath = Join-Path $WorkDir 'seen.json'
    $seen = @{}
    if (Test-Path $seenPath) {
        try { (Get-Content $seenPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $seen[$_.Name] = $true } } catch { }
    }

    $pending = $files | Where-Object { $_.name -like '*.json' -and -not $seen[$_.name] }
    foreach ($f in $pending) {
        Write-Log "команда: $($f.name)"
        $raw = (Invoke-WebRequest -Uri $f.download_url -UseBasicParsing).Content
        $result = Invoke-CommandFile -Name $f.name -Raw $raw
        $stem = [IO.Path]::GetFileNameWithoutExtension($f.name)
        $json = $result | ConvertTo-Json -Depth 10
        if (Publish-Result -Name "$stem.result.json" -Json $json) {
            $seen[$f.name] = $true
            Write-Log "OK результат: $stem.result.json"
        }
    }
    if ($pending -and $pending.Count -gt 0) {
        if (-not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }
        ($seen | ConvertTo-Json) | Set-Content -Path $seenPath -Encoding UTF8
    }
}

function Invoke-SelfTest {
    Write-Host ''
    Write-Host '=== self test ===' -ForegroundColor Cyan
    Write-Host ("powershell : {0}" -f $PSVersionTable.PSVersion)
    Write-Host ("python     : {0}" -f $(try { (& python --version 2>&1) } catch { 'нет' }))
    Write-Host ("токен      : {0}" -f $(if ($Token) { 'есть' } else { 'НЕТ' }))
    $dir = if ($MapDir) { $MapDir } else { $DefaultMapDir }
    Write-Host ("папка карты: {0} -> {1}" -f $dir, $(if (Test-Path $dir) { 'найдена' } else { 'НЕ НАЙДЕНА' }))
    foreach ($f in @('map.ini', 'map.str')) {
        $p = Join-Path $dir $f
        if (Test-Path $p) {
            $t = Read-TextFile $p
            $lines = Split-IniLines $t
            Write-Host ("  {0}: {1} строк, {2} байт" -f $f, $lines.Count, (Get-Item $p).Length)
            if ($f -eq 'map.ini') {
                $s = Test-IniSanity $lines
                Write-Host ("    баланс: unclosed={0}, проблем={1}" -f $s.unclosed, $s.problems.Count) -ForegroundColor $(if ($s.unclosed -eq 0 -and $s.problems.Count -eq 0) { 'Green' } else { 'Yellow' })
            }
        } else { Write-Host "  $f : нет" -ForegroundColor Yellow }
    }
    $repo = if ($RepoDir) { $RepoDir } else { Join-Path $WorkDir 'repo' }
    Write-Host ("репозиторий: {0} -> {1}" -f $repo, $(if (Test-Path (Join-Path $repo 'tools\mapini\cli.py')) { 'есть' } else { 'НЕТ (запусти setup.bat)' }))
    Write-Host ("манифест   : {0}" -f $(if (Test-Path (Join-Path $repo "maps\$MapName\map.manifest.json")) { 'есть' } else { 'нет' }))
    if (-not $Token) { Write-Host 'FAIL: нет токена' -ForegroundColor Red; return $false }
    try {
        $repo = Invoke-GitHub -Path ''
        Write-Host ("repo       : OK ({0})" -f $repo.full_name) -ForegroundColor Green
    } catch { Write-Host "repo       : FAIL $($_.Exception.Message)" -ForegroundColor Red; return $false }
    $payload = "bfme-selftest $([guid]::NewGuid().ToString('N').Substring(0,8))"
    $ok = Publish-Result -Name 'selftest.json' -Json (@{ kind = 'selftest'; stamp = (Get-Date).ToUniversalTime().ToString('o'); host = $env:COMPUTERNAME; map_dir = $dir; payload = $payload } | ConvertTo-Json)
    if ($ok) { Write-Host ("запись     : OK, payload {0}" -f $payload) -ForegroundColor Green } else { Write-Host 'запись     : FAIL' -ForegroundColor Red }
    return $ok
}

# ----------------------------------------------------------------------- main
Write-Log "agent start repo=$Repo mode=$(if ($AllowExecution) { 'EXECUTE' } else { 'DRY-RUN' })"

if ($SelfTest) { $r = Invoke-SelfTest; if ($Once) { exit 0 } ; return }

if (-not $AllowExecution) { Write-Log 'WARN dry-run: команды не выполняются (флаг -AllowExecution)' }

do {
    try { Invoke-PollOnce } catch { Write-Log "ERR poll: $($_.Exception.Message)" }
    if ($Once) { break }
    Start-Sleep -Seconds ([Math]::Max(30, $PollSeconds))
} while ($true)
