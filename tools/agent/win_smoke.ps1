<#
Проверка моста на настоящей Windows без ПК: исполняется в GitHub Actions (windows-latest).

Зачем: песочница разработки на Linux не умеет PowerShell, поэтому ошибки вида
звёздочка-доллар-sid-двоеточие (PowerShell читает двоеточие как имя диска) и BOM
в .bat доезжали до пользователя. Здесь всё это ловится до мержа.

Проверки:
  1. синтаксис bridge.ps1 и projects/*/project.ps1 через [Parser]::ParseFile;
  2. .bat: без BOM, CRLF, первая строка @echo off;
  3. проект грузится как модуль, отдаёт манифест, отвечает на неизвестное действие;
  4. запись/чтение файлов: скрытые и с урезанным ACL;
  5. Reply, Find-WorkingToken без сети;
  6. CLI status/plugins/stop реально запускаются и возвращают 0.

Любая неожиданная ошибка превращается в аннотацию GitHub (::error::), чтобы её
было видно даже когда лог job-а недоступен.

Запуск: powershell -File tools/agent/win_smoke.ps1  (5.1 или 7)
#>

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$BridgePath = Join-Path $RepoRoot 'bridge\bridge.ps1'
$script:Failed = 0
$script:Passed = 0

function Ok($t) {
    Write-Host "  [ok]   $t" -ForegroundColor Green
    $script:Passed++
}

function Bad($t) {
    Write-Host "  [FAIL] $t" -ForegroundColor Red
    # workflow-команда: текст попадёт в аннотацию check-run, её видно через API
    Write-Host ("::error title=win_smoke::{0}" -f (("$t" -replace "`r?`n", ' | ')))
    $script:Failed++
}

function Head($t) {
    Write-Host ''
    Write-Host "=== $t" -ForegroundColor Cyan
    # шаги видны в аннотации: отчёт доходит даже когда лог job-а недоступен
    Write-Host ("::notice title=smoke::{0}" -f $t)
}

function Invoke-Smoke {
    # --- 1. синтаксис -------------------------------------------------------
    Head 'синтаксис PowerShell'
    if (-not (Test-Path $BridgePath)) { throw "нет файла: $BridgePath" }
    $files = @($BridgePath)
    $projRoot = Join-Path $RepoRoot 'projects'
    if (Test-Path $projRoot) {
        $files += @(Get-ChildItem $projRoot -Recurse -Filter 'project.ps1' | ForEach-Object { $_.FullName })
    }
    foreach ($f in $files) {
        $tokens = $null
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$tokens, [ref]$errors)
        if ($errors -and $errors.Count -gt 0) {
            Bad ("{0}: {1}" -f (Split-Path $f -Leaf), $errors[0].Message)
            foreach ($e in $errors) {
                Write-Host ("         строка {0}: {1}" -f $e.Extent.StartLineNumber, $e.Message) -ForegroundColor DarkYellow
            }
        } else {
            Ok ("разбирается: " + (Split-Path $f -Leaf))
        }
    }

    # --- 2. .bat ------------------------------------------------------------
    Head 'bat-файлы'
    foreach ($b in @(Get-ChildItem $RepoRoot -Filter '*.bat')) {
        $bytes = [IO.File]::ReadAllBytes($b.FullName)
        $problems = @()
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
            $problems += 'BOM (cmd его не понимает)'
        }
        $text = [Text.Encoding]::UTF8.GetString($bytes)
        if ($text -notmatch "`r`n") { $problems += 'нет CRLF' }
        if (-not $text.StartsWith('@echo off')) { $problems += 'первая строка не @echo off' }
        if ($problems.Count -gt 0) { Bad ("{0}: {1}" -f $b.Name, ($problems -join ', ')) } else { Ok $b.Name }
    }

    # --- 3. функции моста ---------------------------------------------------
    Head 'функции моста'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($BridgePath, [ref]$null, [ref]$null)
    $defs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    if ($defs.Count -lt 20) { throw ("в мосте найдено только {0} функций - файл не разобран" -f $defs.Count) }

    $agentHome = Join-Path $env:RUNNER_TEMP 'bridge-smoke-home'
    $script:BridgeHome = $agentHome
    $script:ChannelToken = ''
    $script:RepoDir = $RepoRoot
    $script:HereDir = Join-Path $RepoRoot 'bridge'
    $script:BridgeRoot = $RepoRoot
    foreach ($d in $defs) {
        try { . ([scriptblock]::Create($d.Extent.Text)) } catch { }
    }
    if (Test-Path $agentHome) { Remove-Item $agentHome -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $agentHome -Force | Out-Null

    try {
        $r = Reply 'ok' 'готово' @{ extra = 1 }
        if ($r.status -eq 'ok' -and $r.extra -eq 1) { Ok 'Reply' } else { Bad 'Reply: неверная форма ответа' }
    } catch { Bad ('Reply: ' + $_.Exception.Message) }

    try {
        $tok = Find-WorkingToken $null
        if ([string]::IsNullOrEmpty($tok)) { Ok 'Find-WorkingToken без сервера не падает' }
        else { Bad 'Find-WorkingToken вернул токен без сервера' }
    } catch { Bad ('Find-WorkingToken: ' + $_.Exception.Message) }

    # --- 4. файлы и права ---------------------------------------------------
    Head 'файлы: скрытые и чужие права'
    $f1 = Join-Path $agentHome 'hidden.txt'
    try {
        Write-TextFile -Path $f1 -Text 'первый' -Hidden
        $attrs = [IO.File]::GetAttributes($f1)
        if (($attrs -band [IO.FileAttributes]::Hidden) -and ((Read-TextFile $f1) -eq 'первый')) {
            Ok 'скрытый файл пишется и читается'
        } else {
            Bad 'скрытый файл: атрибут или содержимое не те'
        }
        Write-TextFile -Path $f1 -Text 'второй' -Hidden
        if ((Read-TextFile $f1) -eq 'второй') { Ok 'перезапись скрытого файла' } else { Bad 'перезапись скрытого файла' }
    } catch { Bad ('скрытый файл: ' + $_.Exception.Message) }

    $f2 = Join-Path $agentHome 'acl.txt'
    try {
        Write-TextFile -Path $f2 -Text 'old'
        $sid = Get-CurrentUserSid
        if ($sid) {
            & icacls $f2 /inheritance:r /grant:r "*${sid}:(R)" 2>&1 | Out-Null
            Write-TextFile -Path $f2 -Text 'new'
            if ((Read-TextFile $f2) -eq 'new') { Ok 'файл только для чтения перезаписан (права починены)' }
            else { Bad 'файл только для чтения: содержимое не изменилось' }
        } else {
            Ok 'SID недоступен - проверка прав пропущена'
        }
    } catch { Bad ('права: ' + $_.Exception.Message) }

    try {
        $w = Test-BridgeHomeWritable
        if ($w) { Ok 'каталог моста доступен на запись' } else { Bad 'каталог моста недоступен на запись' }
    } catch { Bad ('проверка записи: ' + $_.Exception.Message) }

    # --- 5. проект как модуль ----------------------------------------------
    Head 'проект грузится модулем'
    $projectPath = Join-Path $RepoRoot 'projects\bfme\project.ps1'
    $mod = $null
    try {
        $mod = New-Module -Name 'smoke-project' -ArgumentList $projectPath -ScriptBlock { param($p) . $p } |
            Import-Module -PassThru -Force -DisableNameChecking
        $manifest = & $mod { Get-ProjectManifest }
        if ($manifest -and (@($manifest.actions) -contains 'map_read')) {
            Ok ('манифест: ' + (@($manifest.actions) -join ', '))
        } else {
            Bad 'манифест пуст или без действий'
        }
    } catch { Bad ('модуль не загрузился: ' + $_.Exception.Message) }

    if ($mod) {
        try {
            $ans = & $mod { param($s) Invoke-ProjectStep $s } @{ action = 'no-such-action' }
            if ($ans.status -eq 'error') { Ok 'неизвестное действие -> error' } else { Bad 'неизвестное действие не дало error' }
        } catch { Bad ('вызов действия: ' + $_.Exception.Message) }
    }

    # --- 6. CLI -------------------------------------------------------------
    Head 'CLI'
    foreach ($m in @('status', 'plugins', 'stop')) {
        try {
            $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $BridgePath $m 2>&1
            $code = $LASTEXITCODE
            if ($code -eq 0) {
                Ok ("${m} -> 0")
            } else {
                Bad ("${m} -> $code | " + (($out | Select-Object -Last 8) -join ' | '))
            }
        } catch { Bad ("${m}: " + $_.Exception.Message) }
    }
}

try {
    Invoke-Smoke
} catch {
    Write-Host ''
    Write-Host '  НЕОЖИДАННАЯ ОШИБКА ТЕСТА' -ForegroundColor Red
    Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkYellow
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkYellow
    $msg = (($_.Exception.Message + ' @ ' + ($_.InvocationInfo.PositionMessage -replace "`r?`n", ' ')) -replace "`r?`n", ' | ')
    Write-Host ("::error title=win_smoke-crash::{0}" -f $msg)
    exit 1
}

Write-Host ''
if ($script:Failed -gt 0) {
    Write-Host ("ПРОВАЛОВ: {0} из {1}" -f $script:Failed, ($script:Failed + $script:Passed)) -ForegroundColor Red
    exit 1
}
Write-Host ("всё чисто: {0} проверок" -f $script:Passed) -ForegroundColor Green
exit 0
