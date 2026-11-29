$script:BfmeSettings = $null

<#
    Модуль проекта BFME для моста (Desktop Bridge).

    Мост про BFME ничего не знает: он вызывает точки входа ниже. Проект, в свою
    очередь, получает от моста общие функции: Reply, Get-PluginDir, Invoke-GitHub,
    Write-StepLog.

    Настройки проекта лежат в config.json моста, раздел projects.bfme:

        "projects": {
          "bfme": {
            "dir":      "C:\\Projects\\bfme-mod\\projects\\bfme",
            "map_dir":  "C:\\Users\\...\\Maps\\helms deep ai",
            "game_exe": "C:\\RotWK\\lotrbfme2ep1.exe"
          }
        }

    map.ini/map.str читаются и пишутся в кодировке 1251 — так их понимает движок.
#>

# --- функции моста -----------------------------------------------------------
# Мост передаёт ссылки на свои функции при загрузке проекта: внутри своего модуля
# проект их не видит, а дублировать логику (например, формат ответа) не нужно.

$script:Api = @{}

function Bridge-UseApi {
    param($Api)
    $script:Api = $Api
}

function Reply {
    param([string]$Status = 'ok', [string]$Output = '', $Extra = $null)
    if (${script:Api}['Reply']) { return (& ${script:Api}['Reply'] $Status $Output $Extra) }
    return @{ status = $Status; output = $Output }
}

function Get-PluginDir {
    param($Plugin)
    if (${script:Api}['Get-PluginDir']) { return (& ${script:Api}['Get-PluginDir'] $Plugin) }
    return $script:BfmeSettings['dir']
}

function Write-StepLog {
    param([string]$Id, [string]$Message, [string]$Dir = '')
    if (${script:Api}['Write-StepLog']) { & ${script:Api}['Write-StepLog'] $Id $Message $Dir }
}

function Invoke-GitHub {
    param([string]$Method = 'GET', [string]$Path = '', $Body)
    if (${script:Api}['Invoke-GitHub']) { return (& ${script:Api}['Invoke-GitHub'] $Method $Path $Body) }
    throw 'мост не передал Invoke-GitHub'
}

function Get-RepoDir {
    if (${script:Api}['Get-RepoDir']) { return (& ${script:Api}['Get-RepoDir']) }
    return ''
}

function Set-ProjectSettings {
    param($Settings)
    $script:BfmeSettings = $Settings
}

function Get-ProjectSettings {
    # настройки проекта читает мост и отдаёт их плагину при загрузке
    return $script:BfmeSettings
}

function Get-MapDir {
    $s = Get-ProjectSettings
    if ($s -and $s.map_dir) { return [string]$s.map_dir }
    return (Join-Path $env:APPDATA 'My Rise of the Witch-king Files\Maps\helms deep ai')
}

function Get-GameExe {
    $s = Get-ProjectSettings
    if ($s -and $s.game_exe) { return [string]$s.game_exe }
    return 'C:\RotWK\lotrbfme2ep1.exe'
}

function Get-GameDir { return (Split-Path (Get-GameExe) -Parent) }

function Get-LocalStamp { return (Get-Date).ToString('yyyyMMdd-HHmmss') }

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
        return (Reply 'rejected' ($report -join "`n") + "`nПРАВКА УХУДШИЛА БАЛАНС, файл не тронут:`n" + ($after -join "`n") @{ changed = $false })
    }
    Write-IniText -Path $file -Text (@($lines) -join "`r`n") -Backup
    return (Reply 'ok' ($report -join "`n") + "`nзаписано: $file" @{ changed = $true })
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
        return (Reply 'rejected' ($report -join "`n") + "`nПРАВКА УХУДШИЛА БАЛАНС, файл не тронут" @{ changed = $false })
    }
    Write-IniText -Path $file -Text (@($lines) -join "`r`n") -Backup
    return (Reply 'ok' ($report -join "`n") + "`nзаписано: $file" @{ changed = $true })
}

function Get-MapContent {
    param($Step)
    $file = Join-Path (Get-MapDir) $(if ($Step.file) { $Step.file } else { 'map.ini' })
    if (-not (Test-Path $file)) { return @{ status = 'error'; output = "нет файла $file" } }
    $lines = @([regex]::Split((Read-IniText $file), "`r`n|`n|`r"))
    if ($Step.objects_only) {
        $names = @($lines | Where-Object { $_ -match '^(?i)Object\s+(\S+)\s*$' } | ForEach-Object { $Matches[1] })
        return (Reply 'ok' ("блоков Object: $($names.Count)`n" + ($names -join "`n")))
    }
    if ($Step.grep) {
        $out = @()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $Step.grep) { $out += ('{0,5}: {1}' -f ($i + 1), $lines[$i]) }
        }
        return (Reply 'ok' ($(if ($out.Count) { $out -join "`n" } else { "нет строк по шаблону $($Step.grep)" })))
    }
    if ($Step.block) {
        $span = Get-BlockSpan -Lines $lines -Name $Step.block -Type $(if ($Step.type) { $Step.type } else { 'Object' })
        if (-not $span) { return @{ status = 'ok'; output = "нет блока $($Step.block)" } }
        return (Reply 'ok' ($lines[$span.start..$span.end] -join "`n"))
    }
    $head = if ($Step.head) { [int]$Step.head } else { 250 }
    $upto = [Math]::Min($head, $lines.Count) - 1
    if ($upto -lt 0) { return @{ status = 'ok'; output = "$file пуст" } }
    return (Reply 'ok' ("== $file ($($lines.Count) строк) ==`n" + ($lines[0..$upto] -join "`n")))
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
    return (Reply 'ok' ($msg))
}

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
    $exe = if ($Step.exe) { $Step.exe } else { Get-GameExe }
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
                    return (Reply 'error' ($report) @{ crashed = $true; exit_code = $proc.ExitCode })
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
    $gameDir = Get-GameDir
    $logDirs = @((Join-Path $gameDir 'log'), (Join-Path $gameDir 'Logs'), (Join-Path $gameDir 'CrashLogs'))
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

function Invoke-ProjectStep {
    <# Диспетчер проекта. Мост вызывает его для объявленных ниже действий. #>
    param($Step)
    switch ($Step.action) {
        'map_set'   { return (Set-MapValue $Step) }
        'map_token' { return (Set-MapTokens $Step) }
        'map_read'  { return (Get-MapContent $Step) }
        'lint'      { return (Invoke-LintLocal $Step) }
        'build'     { return (Invoke-GameBuild $Step) }
        default     { return (Reply 'error' "проект bfme не знает действие '$($Step.action)'") }
    }
}

# --- точки входа, которые вызывает мост -------------------------------------

function Get-ProjectManifest {
    return @{
        name    = 'BFME map (helms deep ai)'
        actions = @('map_set', 'map_token', 'map_read', 'lint', 'build')
        # что осталось от прежней версии моста (до разделения на bridge/ + projects/)
        legacy  = @{
            tasks     = @('BFME map bridge agent', 'BFME map bridge agent watchdog')
            processes = @('bfme-agent\.ps1')
        }
        # наши настройки, которые можно взять из конфига прошлой версии моста:
        # имя у нас -> имя там
        legacy_config = @{
            map_dir  = 'map_dir'
            game_exe = 'game_exe'
        }
    }
}

function Initialize-Project {
    <# Мост отдаёт настройки; недостающее берём из конфига прошлой версии моста
       (мост сам находит его и подставляет значения по описанию legacy_config). #>
    param($Settings)
    $merged = @{}
    if ($Settings) { foreach ($k in $Settings.Keys) { $merged[$k] = $Settings[$k] } }
    $old = $script:Api['Legacy-Config']
    if ($old) {
        $map = (Get-ProjectManifest).legacy_config
        foreach ($mine in @($map.Keys)) {
            $theirs = $map[$mine]
            if (-not $merged[$mine] -and $old.$theirs) { $merged[$mine] = [string]$old.$theirs }
        }
    }
    Set-ProjectSettings $merged
}

function Invoke-ProjectSetup {
    <# setup проекта: спрашиваем папку карты, мост запишет её в свой config.json #>
    param($Settings)
    Set-ProjectSettings $Settings
    $mapDir = ''
    if ($Settings -and $Settings['map_dir']) { $mapDir = [string]$Settings['map_dir'] }
    if (-not $mapDir) { $mapDir = (Join-Path $env:APPDATA 'My Rise of the Witch-king Files\Maps\helms deep ai') }
    $answer = Read-Host "  папка карты (Enter = $mapDir)"
    if (-not [string]::IsNullOrWhiteSpace($answer)) { $mapDir = $answer.Trim() }
    foreach ($f in @('map.ini', 'map.str')) {
        if (Test-Path (Join-Path $mapDir $f)) { Write-Host "  [ok]  $f найден" -ForegroundColor Green }
        else { Write-Host "  [!]   нет $f в папке" -ForegroundColor Yellow }
    }
    $exe = 'C:\RotWK\lotrbfme2ep1.exe'
    if ($Settings -and $Settings['game_exe']) { $exe = [string]$Settings['game_exe'] }
    if (Test-Path $exe) { Write-Host "  [ok]  игра: $exe" -ForegroundColor Green }
    else { Write-Host "  [!]   нет $exe" -ForegroundColor Yellow }
    return @{ map_dir = $mapDir; game_exe = $exe }
}

Export-ModuleMember -Function @('Bridge-UseApi', 'Get-ProjectManifest', 'Get-ProjectSettings', 'Initialize-Project', 'Invoke-ProjectSetup', 'Invoke-ProjectStep')
