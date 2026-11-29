#Requires -Version 5.1
<#
    build-agent.ps1 — единый скрипт для ПК: setup / run / sync / lint / import.
    Вызывается bat-файлами, аргумент = режим.

    ВАЖНО (почему один файл и почему с BOM):
    PowerShell 5.1 читает .ps1 без BOM в системной ANSI-кодировке, и любая
    кириллица в тексте ломает парсер («Missing closing '}'»). Поэтому здесь
    только ASCII-вывод, а сам файл в git лежит с UTF-8 BOM.

    Режимы:
      setup   — проверки, токен, папка карты, скачивание кода, self test
      run     — агент: опрос команд из репозитория
      sync    — применить манифест к карте ([--check] [--dry-run] [--import])
      lint    — проверить карту
      selftest— диагностика без изменений
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'run', 'sync', 'lint', 'selftest')]
    [string]$Mode = 'setup',

    [string]$Repo = 'Creative36711/bfme-mod',
    [string]$Ref = 'main',
    [string]$Token = '',
    [string]$MapDir = '',
    [string]$RepoDir = '',
    [string]$MapName = 'helms-deep',
    [int]$PollSeconds = 30,
    [switch]$Check,
    [switch]$DryRun,
    [switch]$Import,
    [switch]$Once,
    [switch]$NoBackup
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$AgentHome = Join-Path $env:USERPROFILE 'bfme-agent'
$ConfigPath = Join-Path $AgentHome 'config.json'
$DefaultRepoDir = Join-Path $env:USERPROFILE 'bfme-mod'
$DefaultMapDir = Join-Path $env:APPDATA 'My Rise of the Witch-king Files\Maps\helms deep ai'
$GameDir = 'C:\RotWK'
$ResultBranch = 'agent-results'

# ------------------------------------------------------------------ helpers --
function Say {
    param([string]$Text, [string]$Color = 'Gray')
    Write-Host $Text -ForegroundColor $Color
}
function Ok($t)   { Say "  [ok]  $t" 'Green' }
function Warn2($t) { Say "  [!]   $t" 'Yellow' }
function Err($t)  { Say "  [x]   $t" 'Red' }
function Head($t) { Write-Host ''; Say "=== $t" 'Cyan' }
function Ask($prompt, $default) {
    $v = Read-Host "  $prompt"
    if ([string]::IsNullOrWhiteSpace($v)) { return $default }
    return $v.Trim().Trim('"')
}
function Log {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date).ToString('HH:mm:ss'), $Message
    Say $line
    try {
        $dir = Join-Path $AgentHome 'logs'
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -Path (Join-Path $dir 'agent.log') -Value $line
    } catch { }
}
function Read-IniText {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    return [Text.Encoding]::GetEncoding(1251).GetString($bytes)
}
function Write-IniText {
    param([string]$Path, [string]$Text, [switch]$Backup)
    if ($Backup -and -not $NoBackup -and (Test-Path $Path)) {
        $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
        Copy-Item $Path "$Path.$stamp.bak" -Force
    }
    [IO.File]::WriteAllBytes($Path, [Text.Encoding]::GetEncoding(1251).GetBytes($Text))
}
function Load-Config {
    if (-not (Test-Path $ConfigPath)) { return $null }
    try { return Get-Content $ConfigPath -Raw | ConvertFrom-Json } catch { return $null }
}
function Find-Python {
    foreach ($cand in @('python', 'py')) {
        try {
            $v = & cmd /c "$cand --version 2>&1"
            if ("$v" -match 'Python (\d)\.(\d+)') {
                return @{ exe = $cand; major = [int]$Matches[1]; minor = [int]$Matches[2]; version = "$v" }
            }
        } catch { }
    }
    return $null
}
function Test-RepoName {
    <# owner/name — никаких дисков и слэшей в начале. #>
    param([string]$Value)
    return ($Value -match '^[\w.-]+/[\w.-]+$')
}

function Invoke-GitHub {
    param([string]$Method = 'GET', [string]$Path = '', $Body)
    if (-not (Test-RepoName $Repo)) {
        throw "некорректное имя репозитория: '$Repo' (ожидается owner/name, например Creative36711/bfme-mod)"
    }
    $headers = @{
        Authorization          = "Bearer $Token"
        Accept                 = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
        'User-Agent'           = 'bfme-agent'
    }
    # пустой Path = сам репозиторий. Без слэша на конце: GitHub на
    # `/repos/owner/repo/` отвечает 404 (проверено).
    $uri = "https://api.github.com/repos/$Repo"
    if ($Path) { $uri = "$uri/" + $Path.TrimStart('/') }
    $uri = $uri.TrimEnd('/')
    $p = @{ Method = $Method; Uri = $uri; Headers = $headers }
    if ($null -ne $Body) {
        $p.Body = ($Body | ConvertTo-Json -Depth 10 -Compress)
        $p.ContentType = 'application/json; charset=utf-8'
    }
    try {
        Invoke-RestMethod @p
    } catch {
        $code = $null
        try { $code = [int]$_.Exception.Response.StatusCode } catch { }
        $hint = switch ($code) {
            401 { 'токен не принят GitHub (истёк или отозван)' }
            403 { 'токена не хватает прав (нужен scope repo) или превышен лимит запросов' }
            404 { 'репозиторий не найден или токен его не видит (классический токен должен иметь scope repo)' }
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
    $b = @{
        message = "result: $Name"
        content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Json))
        branch  = $ResultBranch
    }
    if ($sha) { $b.sha = $sha }
    try { Invoke-GitHub -Method PUT -Path "contents/$path" -Body $b | Out-Null; return $true }
    catch { Log "publish failed: $($_.Exception.Message)"; return $false }
}
function Get-RepoDirOf {
    param($Step)
    $v = Get-StepProp $Step 'repo_dir'
    if ($v) { return $v }
    if ($RepoDir) { return $RepoDir }
    return $DefaultRepoDir
}
function Get-StepProp {
    param($Step, [string]$Name)
    if ($null -eq $Step) { return $null }
    if ($Step -is [hashtable]) { return $Step[$Name] }
    return $Step.$Name
}

function Get-MapDirOf {
    param($Step)
    $v = Get-StepProp $Step 'map_dir'
    if ($v) { return [Environment]::ExpandEnvironmentVariables($v) }
    if ($MapDir) { return $MapDir }
    return $DefaultMapDir
}

# --------------------------------------------------------------- map.ini ops --
function Get-BlockSpan {
    <# Возвращает @{start=;end=} для блока `<Type> <Name> ... End` верхнего уровня. #>
    param([string[]]$Lines, [string]$Name, [string]$Type = 'Object', [int]$Occurrence = 0)
    $spans = @()
    $depth = 0
    $open = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { continue }
        if ($depth -eq 0) {
            $parts = @($t -split '\s+')
            if ($parts.Count -eq 2 -and $parts[0] -eq $Type -and $parts[1] -eq $Name) {
                $open = $i; $depth = 1; continue
            }
            if ($parts.Count -eq 2 -and $parts[0] -match '^(Object|Weapon|CommandSet|Upgrade|ModifierList|Armor|Science|SpecialPower|CommandButton|Locomotor|FXList|OCL|PlayerTemplate|MappedImage|WeaponBonus|AIBudget)$') {
                $depth = 1; continue
            }
        } else {
            if ($t -match '^(?i)End\b') {
                $depth--
                if ($depth -eq 0 -and $open -ge 0) { $spans += @{ start = $open; end = $i }; $open = -1 }
                continue
            }
            if ($t -match '^(?i)(Object|Module|Behavior|Draw|Body|Armor|ExperienceLevel|LocomotorSet|WeaponSet|ClientBehavior|Weapon)\s+\S+' -or
                $t -match '^(?i)(Behavior|Draw|ClientBehavior|Weapon)\s*=') {
                $depth++
            }
        }
    }
    if ($spans.Count -eq 0) { return $null }
    return $spans[[Math]::Min($Occurrence, $spans.Count - 1)]
}

function Get-BodyIndexes {
    <# Индексы строк, лежащих прямо в блоке (не во вложенных модулях). #>
    param([string[]]$Lines, $Span)
    $out = @()
    $depth = 1
    for ($i = $Span.start + 1; $i -lt $Span.end; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) {
            if ($depth -eq 1) { $out += $i }
            continue
        }
        if ($t -match '^(?i)End\b') { $depth--; continue }
        if ($t -match '^(?i)(Object|Module|Behavior|Draw|Body|Armor|ExperienceLevel|LocomotorSet|WeaponSet|ClientBehavior|Weapon)\s+\S+' -or
            $t -match '^(?i)(Behavior|Draw|ClientBehavior|Weapon)\s*=') { $depth++; continue }
        if ($depth -eq 1) { $out += $i }
    }
    return $out
}

function Test-BlockHeader {
    <# Строка открывает блок?

       Заголовки: `Object Foo`, `Object Foo 2`, `Behavior = Body ModuleTag_X`,
                  `Upgrade Upgrade_Foo`, `DialogEvent Foo`.
       Не заголовки: `RemoveModule ModuleTag_X` и прочие директивы map.ini,
                     `Key = Value`, одиночные слова. #>
    param([string]$Line)
    $t = $Line.Trim()
    if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { return $false }
    if ($t -match '^(?i)End\b') { return $false }

    if ($t -match '=(?!=)') {
        # заголовок модуля: справа от '=' два слова, второе — ModuleTag_*
        return ($t -match '^(?i)(Behavior|Draw|ClientBehavior|Weapon|Body|Module)\s*=\s*\S+\s+ModuleTag\S*')
    }

    $words = @($t -split '\s+' | Where-Object { $_ -ne '' })
    if ($words.Count -lt 2) { return $false }
    # директивы правки объектов: первое слово глаголом, второе — именем тега
    if ($words[0] -match '^(?i)(RemoveModule|AddModule|ReplaceModule|AddUpgrade|RemoveUpgrade|RemoveAllUpgrades|AddScience|RemoveScience|AddBehavior|RemoveBehavior|ReplaceBehavior|RemoveWeapon|RemoveAllWeapons)$') { return $false }
    return $true
}

function Get-BalanceReport {
    <# Возвращает список проблем баланса End-блоков. Это эвристика:
       используется только для сравнения «до/после», а не как приговор файлу. #>
    param([string[]]$Lines)
    $depth = 0; $problems = @()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $t = $Lines[$i].Trim()
        if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('//')) { continue }
        if ($t -match '^(?i)End\b') {
            $depth--
            if ($depth -lt 0) { $problems += "line $($i+1): лишний End"; $depth = 0 }
            continue
        }
        if (Test-BlockHeader $t) { $depth++ }
    }
    if ($depth -ne 0) { $problems += "незакрытых блоков: $depth" }
    return $problems
}

# ------------------------------------------------------------- map actions --
function Set-MapValue {
    <# set поля в блоке: находит блок, ставит/добавляет Key = Value. #>
    param($Step)
    $file = if ($Step.file) { Join-Path (Get-MapDirOf $Step) $Step.file } else { Join-Path (Get-MapDirOf $Step) 'map.ini' }
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $text = Read-IniText $file
    $lines = [System.Collections.ArrayList]@([regex]::Split($text, "`r`n|`n|`r"))
    $report = @()
    foreach ($op in @($Step.ops)) {
        $span = Get-ObjectSpan -Lines $lines -Name $op.object -Occurrence ([int]$op.occurrence)
        if (-not $span) {
            if ($op.create) {
                while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
                [void]$lines.Add('')
                [void]$lines.Add("$btype $($op.object)")
                [void]$lines.Add("    $($op.key) = $($op.value)")
                [void]$lines.Add('End')
                $report += "ADD $btype $($op.object) + $($op.key) = $($op.value)"
                continue
            }
            $report += "SKIP $btype $($op.object): блока нет в map.ini"
            continue
        }
        $hit = -1
        foreach ($bi in (Get-BodyIndexes -Lines $lines -Span $span)) {
            $t = $lines[$i].Trim()
            if ($t -match "^(?i)$([regex]::Escape($op.key))\s*=" -or $t -match "^(?i)$([regex]::Escape($op.key))\s+\S") { $hit = $bi }
        }
        if ($hit -ge 0) {
            $indent = [regex]::Match($lines[$hit], '^\s*').Value
            $old = $lines[$hit].Trim()
            $lines[$hit] = "$indent$($op.key) = $($op.value)"
            $report += "SET $btype $($op.object): $old -> $($op.key) = $($op.value)"
        } else {
            $lines.Insert($span.end, "    $($op.key) = $($op.value)")
            $report += "ADD $btype $($op.object): $($op.key) = $($op.value)"
        }
    }
    $newLines = @($lines)
    $before = Get-BalanceReport @([regex]::Split($text, "`r`n|`n|`r"))
    $after = Get-BalanceReport $newLines
    # важно: если в файле уже были проблемы (карты их часто имеют), это не повод
    # отказывать в правке — сравниваем «стало хуже?»
    if ($after.Count -gt $before.Count) {
        return @{ status = 'rejected'; output = ($report -join "`n") + "`nПРАВКА УХУДШИЛА БАЛАНС БЛОКОВ, файл не тронут:`n" + ($after -join "`n") }
    }
    Write-IniText -Path $file -Text ($newLines -join "`r`n") -Backup
    $note = if ($before.Count -gt 0) { "`n(в файле уже было замечаний: $($before.Count) — это нормально для карт)" } else { '' }
    return @{ status = 'ok'; output = ($report -join "`n") + "`nзаписано: $file$note" }
}

function Set-MapTokens {
    <# Убирает перечисленные слова из значения ключа, остальное не трогает.

       Пример: PlayerTemplate FactionIsengard / BuildableHeroesMP
               remove IsengardSaruman - остальные герои (в т.ч. из Ennorath) остаются. #>
    param($Step)
    $file = if ($Step.file) { Join-Path (Get-MapDirOf $Step) $Step.file } else { Join-Path (Get-MapDirOf $Step) 'map.ini' }
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $text = Read-IniText $file
    $lines = [System.Collections.ArrayList]@([regex]::Split($text, "`r`n|`n|`r"))
    $report = @()
    $changed = $false

    foreach ($op in @($Step.ops)) {
        $btype = if ($op.type) { $op.type } else { 'Object' }
        $span = Get-BlockSpan -Lines $lines -Name $op.object -Type $btype
        if (-not $span) { $report += "SKIP $btype $($op.object): блока нет"; continue }

        $hit = -1
        foreach ($i in (Get-BodyIndexes -Lines $lines -Span $span)) {
            if ($lines[$i].Trim() -match "^$([regex]::Escape($op.key))\s*=") { $hit = $i }
        }
        if ($hit -lt 0) {
            $report += "SKIP $btype $($op.object): нет ключа $($op.key)"
            continue
        }

        $indent = [regex]::Match($lines[$hit], '^\s*').Value
        $eqPos = $lines[$hit].IndexOf('=')
        $before = $lines[$hit].Substring(0, $eqPos + 1)
        $value = $lines[$hit].Substring($eqPos + 1).Trim()
        $tokens = @($value -split '\s+' | Where-Object { $_ -ne '' })
        $remove = @($op.remove)
        $kept = @()
        $removed = @()
        foreach ($tok in $tokens) {
            $isRemoved = $false
            foreach ($r in $remove) { if ($tok -eq $r) { $isRemoved = $true } }
            if ($isRemoved) { $removed += $tok } else { $kept += $tok }
        }
        if ($removed.Count -eq 0) {
            $report += "NOOP $btype $($op.object) > $($op.key): нет таких слов ($($remove -join ', '))"
            $report += "     сейчас: $value"
            continue
        }
        $lines[$hit] = "$indent$($op.key) = $($kept -join ' ')"
        $report += "EDIT $btype $($op.object) > $($op.key)"
        $report += "     убрано : $($removed -join ' ')"
        $report += "     осталось: $($kept -join ' ')"
        $changed = $true
    }

    if (-not $changed) { return @{ status = 'ok'; output = ($report -join "`n") } }
    $newLines = @($lines)
    $problems = Get-BalanceReport $newLines
    if ($problems.Count -gt 0) {
        return @{ status = 'rejected'; output = ($report -join "`n") + "`nПРОВЕРКА НЕ ПРОЙДЕНА:`n" + ($problems -join "`n") }
    }
    Write-IniText -Path $file -Text ($newLines -join "`r`n") -Backup
    return @{ status = 'ok'; output = ($report -join "`n") + "`nзаписано: $file" }
}

function Get-MapContent {
    param($Step)
    $file = if ($Step.file) { Join-Path (Get-MapDirOf $Step) $Step.file } else { Join-Path (Get-MapDirOf $Step) 'map.ini' }
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $lines = @([regex]::Split((Read-IniText $file), "`r`n|`n|`r"))
    if ($Step.objects_only) {
        $names = @()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^(?i)Object\s+(\S+)\s*$') { $names += $Matches[1] }
        }
        return @{ status = 'ok'; output = "блоков Object: $($names.Count)`n" + ($names -join "`n") }
    }
    if ($Step.grep) {
        $out = @()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $Step.grep) { $out += ('{0,5}: {1}' -f ($i + 1), $lines[$i]) }
        }
        return @{ status = 'ok'; output = ($out -join "`n") }
    }
    if ($Step.block) {
        $span = Get-BlockSpan -Lines $lines -Name $Step.block -Type $(if ($Step.type) { $Step.type } else { 'Object' })
        if (-not $span) { return @{ status = 'ok'; output = "нет блока Object $($Step.block)" } }
        return @{ status = 'ok'; output = ($lines[$span.start..$span.end] -join "`n") }
    }
    if ($lines.Count -eq 0) { return @{ status = 'ok'; output = "== $file пуст ==" } }
    $head = if ($Step.head) { [int]$Step.head } else { 200 }
    $upto = [Math]::Min($head, $lines.Count) - 1
    return @{ status = 'ok'; output = "== $file ($($lines.Count) строк) ==`n" + ($lines[0..$upto] -join "`n") }
}

function Invoke-LintLocal {
    param($Step)
    $dir = Get-MapDirOf $Step
    $ini = Join-Path $dir 'map.ini'
    if (-not (Test-Path $ini)) { return @{ status = 'error'; output = "нет $ini" } }
    $text = Read-IniText $ini
    $lines = @([regex]::Split($text, "`r`n|`n|`r"))
    $problems = Get-BalanceReport $lines
    $objects = @($lines | Where-Object { $_ -match '^(?i)Object\s+\S+\s*$' }).Count
    $strPath = Join-Path $dir 'map.str'
    $labels = 0
    if (Test-Path $strPath) { $labels = @((Read-IniText $strPath) -split "`r`n|`n|`r" | Where-Object { $_ -match '^\s*[A-Za-z0-9_]+\s*:' }).Count }
    $msg = "map.ini: строк $($lines.Count), блоков Object $objects`nmap.str: меток $labels`n"
    if ($problems.Count -eq 0) { $msg += 'баланс блоков: ок' } else { $msg += ($problems -join "`n") }
    return @{ status = $(if ($problems.Count -eq 0) { 'ok' } else { 'error' }); output = $msg }
}

# --------------------------------------------------------------- transports --
function Sync-RepoFiles {
    <# Кладёт свежий код репозитория в $Target и не падает, если это не git-репозиторий.

       Ситуации: папки нет; папка есть, но без .git (осталась от zip);
       папка есть и это git-репозиторий (пытаемся pull, при неудаче — zip поверх). #>
    param([string]$Target, [string]$Repo, [string]$Ref)
    $zip = Join-Path $env:TEMP 'bfme-src.zip'
    $tmp = Join-Path $env:TEMP 'bfme-src'
    Invoke-WebRequest "https://codeload.github.com/$Repo/zip/refs/heads/$Ref" -OutFile $zip -UseBasicParsing
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $zip $tmp -Force
    $root = (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName

    if (Test-Path (Join-Path $Target '.git')) {
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & git -C $Target pull --ff-only 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { return }
        } catch { }
        finally { $ErrorActionPreference = $oldEap }
        Warn2 'git pull не удался, обновляю файлы из zip'
    }

    if (Test-Path $Target) {
        Copy-Item (Join-Path $root '*') $Target -Recurse -Force
    } else {
        Move-Item $root $Target
    }
}

function Send-Heartbeat {
    <# Отметка «я жив» + состояние карты. Нужна, чтобы песочница видела ПК без коммитов. #>
    param($Sb)
    $dir = Get-MapDir
    $ini = Join-Path $dir 'map.ini'
    $size = 0
    if (Test-Path $ini) { $size = (Get-Item $ini).Length }
    $row = @(@{
        hostname   = $env:COMPUTERNAME
        os         = [Environment]::OSVersion.VersionString
        installed  = $true
        bfme_root  = $GameDir
        map_dir    = $dir
        map_size   = [int]$size
        agent_mode = $(if ($DryRun) { 'dry-run' } else { 'execute' })
        last_seen  = (Get-Date).ToUniversalTime().ToString('o')
    })
    $json = ($row | ConvertTo-Json -Depth 5 -Compress)
    if ($json.StartsWith('[')) { $json = $json.Substring(1, $json.Length - 2) }
    $headers = @{
        apikey        = $Sb.key
        Authorization = "Bearer $($Sb.key)"
        Prefer        = 'resolution=merge-duplicates'
    }
    Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/agent_hosts') `
        -Headers $headers -ContentType 'application/json' -Body $json | Out-Null
}

function Invoke-PollOnce {
    $files = @()
    try { $files = Invoke-GitHub -Path "contents/agent/cmd" } catch { Log "ERR list agent/cmd: $($_.Exception.Message)"; return }
    if ($files -isnot [array]) { return }
    $seenPath = Join-Path $AgentHome 'seen.json'
    $seen = @{}
    if (Test-Path $seenPath) {
        try { (Get-Content $seenPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $seen[$_.Name] = $true } } catch { }
    }
    $pending = @($files | Where-Object { $_.name -like '*.json' -and -not $seen[$_.name] })
    foreach ($f in $pending) {
        Log "команда: $($f.name)"
        $res = Invoke-CommandFile -Name $f.name -Url $f.download_url
        $stem = [IO.Path]::GetFileNameWithoutExtension($f.name)
        if (Publish-Result -Name "$stem.result.json" -Json ($res | ConvertTo-Json -Depth 10)) {
            $seen[$f.name] = $true
            Log "OK результат: $stem.result.json"
        }
    }
    if ($pending.Count -gt 0) {
        if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
        ($seen | ConvertTo-Json) | Set-Content -Path $seenPath -Encoding UTF8
    }
}

function Invoke-CommandFile {
    param([string]$Name, [string]$Url)
    $result = [ordered]@{
        kind = 'bfme-agent-result'; id = $Name
        received_utc = (Get-Date).ToUniversalTime().ToString('o')
        host = $env:COMPUTERNAME
        mode = $(if ($DryRun) { 'dry-run' } else { 'execute' })
        status = 'ok'; steps = @()
    }
    $raw = (Invoke-WebRequest -Uri $Url -UseBasicParsing).Content
    try { $doc = $raw | ConvertFrom-Json } catch {
        $result.status = 'rejected'; $result.error = "битый JSON: $($_.Exception.Message)"; return $result
    }

    foreach ($step in @($doc.steps)) {
        if ($DryRun) {
            $result.steps += [ordered]@{ action = $step.action; status = 'dry-run'; output = 'не выполнялось' }
            continue
        }
        try {
            $r = switch ($step.action) {
                'map_set'   { Set-MapValue $step }
                'map_token' { Set-MapTokens $step }
                'map_read'  { Get-MapContent $step }
                'lint'      { Invoke-LintLocal $step }
                'file'      { Set-FileFromRepo $step }
                'pull'      { Send-FileToRepo $step }
                'ps'        { Invoke-Ps $step }
                'python'    { Invoke-Python $step }
                'download'  { Invoke-Download $step }
                default     { @{ status = 'error'; output = "неизвестное действие '$($step.action)'" } }
            }
            $text = [string]$r.output
            if ($text.Length -gt 15000) { $text = $text.Substring(0, 15000) + "`n...[обрезано]" }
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

function Invoke-Ps {
    param($Step)
    $out = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Step.code 2>&1 | Out-String
    return @{ status = 'ok'; output = $out }
}
function Invoke-Python {
    param($Step)
    $py = Find-Python
    if (-not $py) { return @{ status = 'error'; output = 'python не найден' } }
    $tmp = Join-Path $AgentHome '.tmp.py'
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }
    [IO.File]::WriteAllText($tmp, $Step.code, [Text.Encoding]::UTF8)
    $out = & $py.exe $tmp 2>&1 | Out-String
    return @{ status = 'ok'; output = $out }
}
function Invoke-Download {
    param($Step)
    $dir = Split-Path $Step.path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Invoke-WebRequest -Uri $Step.url -OutFile $Step.path -UseBasicParsing
    return @{ status = 'ok'; output = "скачано: $($Step.path)" }
}

function Set-FileFromRepo {
    param($Step)
    $target = if ($Step.path) { $Step.path } else { Join-Path (Get-MapDirOf $Step) $Step.name }
    if ($Step.content) { $content = $Step.content }
    else {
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
    $path = if ($Step.path) { $Step.path } else { Join-Path (Get-MapDirOf $Step) $Step.name }
    if (-not (Test-Path $path)) { return @{ status = 'error'; output = "нет файла $path" } }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 900000) { return @{ status = 'error'; output = "файл $($bytes.Length) байт > лимита API" } }
    $name = if ($Step.as) { $Step.as } else { Split-Path $path -Leaf }
    $repoPath = "agent/files/$name"
    $sha = $null
    try { $e = Invoke-GitHub -Path "contents/$repoPath`?ref=$ResultBranch"; if ($e -and -not ($e -is [array])) { $sha = $e.sha } } catch { }
    $body = @{ message = "file: $name"; content = [Convert]::ToBase64String($bytes); branch = $ResultBranch }
    if ($sha) { $body.sha = $sha }
    Invoke-GitHub -Method PUT -Path "contents/$repoPath" -Body $body | Out-Null
    return @{ status = 'ok'; output = "выгружено: $path -> $ResultBranch : $repoPath" }
}

# ------------------------------------------------------------------- modes --
function Test-Environment {
    Head 'окружение'
    Ok ("PowerShell {0}" -f $PSVersionTable.PSVersion)
    Ok ([Environment]::OSVersion.VersionString)
    $py = Find-Python
    if ($py) { Ok ("python: {0}" -f $py.version) } else { Err 'python не найден (для правки файлов не обязателен)' }
    $git = $null
    try { $git = (& git --version) } catch { }
    if ($git) { Ok "git: $git" } else { Warn2 'git не найден' }
    if (Test-Path $GameDir) { Ok "игра: $GameDir" } else { Warn2 "нет $GameDir" }
    foreach ($f in @('map.ini', 'map.str')) {
        $p = Join-Path (Get-MapDir) $f
        if (Test-Path $p) { Ok ("{0}: {1:N0} байт" -f $f, (Get-Item $p).Length) } else { Warn2 "нет $f" }
    }
}
function Get-MapDir { if ($MapDir) { return $MapDir }; $cfg = Load-Config; if ($cfg -and $cfg.map_dir) { return $cfg.map_dir }; return $DefaultMapDir }

function Mode-Setup {
    Clear-Host
    Say ''
    Say '  BFME map bridge - setup' 'White'
    Say '  ======================' 'DarkGray'
    if (-not (Test-Path $AgentHome)) { New-Item -ItemType Directory -Path $AgentHome -Force | Out-Null }

    # запуск из старой копии (например C:\Projects\bfme-mod) — не ошибка,
    # код всё равно обновится в рабочей папке ниже
    $selfDir = if ($PSCommandPath) { Split-Path $PSCommandPath -Parent } else { '' }
    $selfRepo = if ($selfDir) { Split-Path $selfDir -Parent } else { '' }
    if ($selfRepo) {
        Say ("  запуск из: {0}" -f $selfRepo) 'DarkGray'
    }

    $cfgOld = Load-Config
    $oldMap = $null
    $oldRepo = $null
    $old = $null
    if ($cfgOld) {
        $old = $cfgOld.github_token
        $oldMap = $cfgOld.map_dir
        $oldRepo = $cfgOld.repo_dir
    }

    Test-Environment

    Head 'папка карты'
    if (-not $MapDir -and $cfgOld -and $cfgOld.map_dir) { $MapDir = $cfgOld.map_dir }
    if (-not $MapDir) { $MapDir = $DefaultMapDir }
    $MapDir = Ask "папка карты (Enter = $MapDir)" $MapDir
    if (-not (Test-Path $MapDir)) { Err "нет папки: $MapDir"; $MapDir = Ask 'путь ещё раз' $DefaultMapDir }

    Head 'репозиторий и токен'
    if (-not (Test-RepoName $Repo)) {
        Err "имя репозитория некорректно: '$Repo'"
        $Repo = Ask 'owner/name репозитория' 'Creative36711/bfme-mod'
        if (-not (Test-RepoName $Repo)) { Err 'снова некорректно'; Read-Host 'Enter'; return 1 }
    }
    Ok ("репозиторий: {0}" -f $Repo)
    if ($old) { Ok 'токен уже сохранён (Enter = оставить)' }
    Say '  classic token со scope repo: https://github.com/settings/tokens' 'DarkGray'
    Say '  ввод не отображается' 'DarkGray'
    $sec = Read-Host '  токен' -AsSecureString
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    if ([string]::IsNullOrWhiteSpace($plain)) { $plain = $old }
    if (-not $plain) { Err 'токен обязателен'; Read-Host 'Enter'; return 1 }
    $Token = $plain
    Ok 'токен принят'

    Head 'код моста'
    if (-not $RepoDir) {
        if ($oldRepo) { $RepoDir = $oldRepo } else { $RepoDir = $DefaultRepoDir }
    }
    try {
        Sync-RepoFiles -Target $RepoDir -Repo $Repo -Ref $Ref
        Ok "рабочая копия готова: $RepoDir"
    } catch {
        Err "не смог скачать код: $($_.Exception.Message)"
        Warn2 'проверь интернет / VPN и запусти setup.bat ещё раз'
        Read-Host 'Enter'
        return 1
    }

    Head 'конфигурация'
    $config = [ordered]@{
        repo = $Repo; github_token = $Token; map_dir = $MapDir; repo_dir = $RepoDir
        map_name = $MapName; game_dir = $GameDir; poll_seconds = 30
        # канал быстрых задач: заполнится, если в репозитории появится supabase.json
        supabase = $null
        saved_at = (Get-Date).ToUniversalTime().ToString('o')
    }
    if (-not $config.supabase -and (Test-Path (Join-Path $RepoDir 'config\supabase.json'))) {
        try { $config.supabase = Get-Content (Join-Path $RepoDir 'config\supabase.json') -Raw | ConvertFrom-Json } catch { }
    }
    $config | ConvertTo-Json -Depth 4 | Set-Content -Path $ConfigPath -Encoding UTF8
    try { (Get-Item $ConfigPath).Attributes = 'Hidden' } catch { }
    try {
        $who = if ($env:USERDOMAIN) { "$($env:USERDOMAIN)\$($env:USERNAME)" } else { $env:USERNAME }
        $out = & icacls $ConfigPath /inheritance:r /grant:r "${who}:(R,W)" 2>&1
        if ($LASTEXITCODE -eq 0) { Ok 'config.json сохранён (скрытый, права только у тебя)' }
        else {
            Warn2 'права на config.json не ограничены (файл скрыт, доступ есть только у тебя физически)'
        }
    } catch {
        Warn2 'права на config.json не ограничены (не критично: файл скрыт)'
    }

    Head 'self test'
    Mode-SelfTest

    Head 'готово'
    Say '  Теперь: run.bat (агент в фоне) или sync.bat (применить правки к карте)' 'White'
    Say '  Токен, папка карты и путь к репозиторию спрашивать больше не будет.' 'DarkGray'
    Say ''
    Read-Host '  Enter - закрыть'
    return 0
}

function Mode-SelfTest {
    $cfg = Load-Config
    if ($cfg) {
        if (-not $Token) { $Token = $cfg.github_token }
        if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
        if (-not $MapDir) { $MapDir = $cfg.map_dir }
    }
    $dir = Get-MapDir
    Say ("  карта      : {0} -> {1}" -f $dir, $(if (Test-Path $dir) { 'есть' } else { 'НЕТ' }))
    foreach ($f in @('map.ini', 'map.str')) {
        $p = Join-Path $dir $f
        if (Test-Path $p) {
            $t = Read-IniText $p
            $lines = @([regex]::Split($t, "`r`n|`n|`r"))
            Say ("  {0,-10} : {1} строк, {2:N0} байт" -f $f, $lines.Count, (Get-Item $p).Length)
            if ($f -eq 'map.ini') {
                $p2 = Get-BalanceReport $lines
                if ($p2.Count -eq 0) {
                    Say '  баланс     : ок' 'Green'
                } else {
                    Say ("  баланс     : замечаний {0} (правку не блокируют)" -f $p2.Count) 'Yellow'
                }
            }
        } else { Say "  $f : нет" 'Yellow' }
    }
    $localCopy = if ($RepoDir) { $RepoDir } else { $DefaultRepoDir }
    Say ("  рабочая копия: {0} -> {1}" -f $localCopy, $(if (Test-Path (Join-Path $localCopy 'agent')) { 'есть' } else { 'НЕТ' }))
    Say ("  репозиторий  : {0}" -f $Repo)
    if (-not $Token) { Err 'нет токена'; return 1 }
    try {
        $me = Invoke-RestMethod -Uri 'https://api.github.com/user' -Headers @{
            Authorization = "Bearer $Token"; 'User-Agent' = 'bfme-agent'
        }
        Ok ("аккаунт GitHub: {0}" -f $me.login)
    } catch {
        Err "токен не принят GitHub: $($_.Exception.Message)"
        Warn2 'проверь: https://github.com/settings/tokens (scope repo, не истёк)'
        return 1
    }
    try {
        $r = Invoke-GitHub -Path ''
        Ok ("репозиторий: {0} (приватный: {1})" -f $r.full_name, $r.private)
    } catch {
        Err "репозиторий недоступен: $($_.Exception.Message)"
        return 1
    }
    $payload = "selftest " + [guid]::NewGuid().ToString('N').Substring(0, 8)
    if (Publish-Result -Name 'selftest.json' -Json (@{
                kind = 'selftest'; stamp = (Get-Date).ToUniversalTime().ToString('o')
                host = $env:COMPUTERNAME; map_dir = $dir; payload = $payload
            } | ConvertTo-Json)) {
        Ok "запись в $ResultBranch : $payload"
    } else { Err 'запись результата не удалась' }
    return 0
}

function Mode-Run {
    $cfg = Load-Config
    if (-not $cfg) { Err 'нет config.json — запусти setup.bat'; Read-Host 'Enter'; return 1 }
    if (-not $Token) { $Token = $cfg.github_token }
    if (-not $MapDir) { $MapDir = $cfg.map_dir }
    if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
    if ($cfg.poll_seconds) { $PollSeconds = [int]$cfg.poll_seconds }

    Say ''
    Say '  BFME agent' 'White'
    Say ("  карта : {0}" -f (Get-MapDir)) 'DarkGray'
    Say ("  режим : {0}" -f $(if ($DryRun) { 'DRY-RUN' } else { 'EXECUTE' })) 'DarkGray'
    Say '  Ctrl+C - остановить' 'DarkGray'
    Say ''
    $sb = $cfg.supabase
    if ($sb -and $sb.url) { Log ("канал Supabase: {0}" -f $sb.url) } else { Log 'канал: GitHub (Supabase не настроен)' }
    $lastBeat = [DateTime]::MinValue
    do {
        try { Invoke-PollOnce } catch { Log "ERR poll: $($_.Exception.Message)" }
        if ($sb -and $sb.url -and ((Get-Date) - $lastBeat).TotalSeconds -ge 25) {
            try { Send-Heartbeat $sb; $lastBeat = Get-Date } catch { Log "ERR heartbeat: $($_.Exception.Message)" }
        }
        if ($Once) { break }
        Start-Sleep -Seconds ([Math]::Max(30, $PollSeconds))
    } while ($true)
    return 0
}

function Mode-Sync {
    $cfg = Load-Config
    if ($cfg) {
        if (-not $MapDir) { $MapDir = $cfg.map_dir }
        if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
    }
    $map = Get-MapDir
    if ($Import) {
        $py = Find-Python
        if (-not $py) { Err 'для import нужен python'; Read-Host 'Enter'; return 1 }
        $cli = Join-Path $RepoDir 'tools\mapini\cli.py'
        & $py.exe $cli import --map-dir $map --out (Join-Path $RepoDir "maps\$MapName") --map-name $MapName
        Read-Host 'Enter'; return 0
    }
    $ini = Join-Path $map 'map.ini'
    if (-not (Test-Path $ini)) { Err "нет $ini"; Read-Host 'Enter'; return 1 }
    $text = Read-IniText $ini
    $lines = @([regex]::Split($text, "`r`n|`n|`r"))
    $problems = Get-BalanceReport $lines
    Say ''
    Say ("  карта: {0}" -f $map) 'White'
    Say ("  map.ini: {0} строк" -f $lines.Count)
    if ($problems.Count -eq 0) { Ok 'баланс блоков: ок' } else { $problems | ForEach-Object { Err $_ } }
    $strPath = Join-Path $map 'map.str'
    if (Test-Path $strPath) { Ok ("map.str: {0:N0} байт" -f (Get-Item $strPath).Length) } else { Warn2 'map.str нет' }
    Say ''
    Say '  Правки приезжают через run.bat (агент). Здесь только проверка файлов.' 'DarkGray'
    Read-Host 'Enter'; return 0
}

function Mode-Lint {
    $r = Invoke-LintLocal ([pscustomobject]@{})
    Say ''
    Say ("  карта: {0}" -f (Get-MapDir)) 'White'
    ($r.output -split "`n") | ForEach-Object { Say "  $_" }
    if ($r.status -ne 'ok') { Say ''; Err 'есть проблемы' }
    Read-Host 'Enter'; return 0
}

# --------------------------------------------------------------------- main --
switch ($Mode) {
    'setup'    { exit (Mode-Setup) }
    'selftest' { Mode-SelfTest | Out-Null; if (-not $Once) { Read-Host 'Enter' }; exit 0 }
    'run'      { exit (Mode-Run) }
    'sync'     { exit (Mode-Sync) }
    'lint'     { exit (Mode-Lint) }
}
