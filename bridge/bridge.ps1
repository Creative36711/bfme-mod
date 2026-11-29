#Requires -Version 5.1
<#
    bridge.ps1 — мост между человеком/ассистентом и этим компьютером.

    Мост ничего не знает о конкретных программах. Он умеет:
      * держать канал (Supabase RPC через коннектор, Supabase REST, GitHub);
      * выполнять шаги задачи: ps, python, exec, download, file, pull, update;
      * отдавать шаги проекту-расширению (projects/<name>/project.ps1).

    Проект знает о мосте, не наоборот. Проект подключается строкой в
    %USERPROFILE%\desktop-bridge\config.json:

        "projects": { "myapp": { "dir": "C:\\path\\to\\project" } }

    и получает от моста: Get-ProjectDir, Get-Settings, RepoDir, Reply,
    Write-StepLog, Invoke-GitHub.

    Сессия: мост работает, только пока открыто его окно. Закрыл окно
    (или stop.bat) — задачи больше не выполняются. Автозапуска нет.

    ВАЖНО про кодировку: файл в git хранится с UTF-8 BOM и CRLF, иначе
    PowerShell 5.1 читает кириллицу как ANSI и парсер падает.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'prepare', 'run', 'stop', 'status', 'selftest', 'update', 'ensure', 'plugins')]
    [string]$Mode = 'setup',

    [string]$BridgeDir = '',
    [string]$Ref = 'main',
    [string]$Token = '',
    [string]$RepoDir = '',
    [switch]$Once,
    [switch]$NoInstallTask,
    [switch]$Foreground
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$BridgeName    = 'Desktop Bridge'
$BridgeVersion = '2026-11-30.5'
$BridgeHome    = Join-Path $env:USERPROFILE 'desktop-bridge'
$ConfigPath    = Join-Path $BridgeHome 'config.json'
$LogPath       = Join-Path $BridgeHome 'logs\bridge.log'
$SessionFile   = Join-Path $BridgeHome 'session.json'
$WatchdogTag   = 'desktop-bridge-watchdog'
$ResultBranch  = 'bridge-results'
$MutexName     = 'desktop-bridge-agent'

$HereDir = $PSScriptRoot
if (-not $HereDir -and $MyInvocation -and $MyInvocation.MyCommand.Path) {
    $HereDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}
# каталог, из которого запущен мост: он же корень плагинов и рабочей копии
$BridgeRoot = if ($HereDir) { Split-Path -Parent $HereDir } else { $BridgeHome }

# состояние текущей сессии
$script:Channel = 'none'
$script:Repo    = ''
$script:GitHubToken = ''
$script:Plugins = @()
$script:RestartAfterTask = $false
$script:GitHubWarned = $false
$script:WindowDone = $true
$script:ChannelToken = ''
$script:Quiet = $false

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
    return $v.Trim()
}

function Write-TextFile {
    <# Запись файла в профиле. Два подводных камня Windows:
       1) файл с атрибутом Hidden нельзя открыть через WriteAllText - "отказано в доступе";
       2) если файл читает другой процесс, не открываем его эксклюзивно.
       Поэтому снимаем Hidden, пишем через FileStream с общей записью, ставим обратно. #>
    param([string]$Path, [string]$Text, [switch]$Hidden)
    $dir = Split-Path $Path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (-not $Text) { $Text = '' }
    # Test-Path и Get-Item не видят скрытые файлы без -Force; FileStream на скрытом
    # файле падает с "access denied". Поэтому работаем через [IO.File].
    if ([IO.File]::Exists($Path)) {
        try { [IO.File]::SetAttributes($Path, [IO.FileAttributes]::Normal) } catch { }
    }
    $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($Text)
    $attempt = {
        $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
        try { $fs.Write($bytes, 0, $bytes.Length) } finally { $fs.Dispose() }
    }
    try {
        & $attempt
    } catch {
        # файл остался от запуска с другими правами: возвращаем себе владение и доступ
        if ([IO.File]::Exists($Path)) {
            $null = Set-OwnerCurrentUser $Path
            Grant-CurrentUser $Path
        } else {
            $parent = Split-Path $Path -Parent
            if ($parent -and (Test-Path $parent)) {
                $null = Set-OwnerCurrentUser $parent
                Grant-CurrentUser $parent
            }
        }
        & $attempt
    }
    if ($Hidden) {
        try { [IO.File]::SetAttributes($Path, [IO.FileAttributes]::Hidden) } catch { }
    }
}

function Read-TextFile {
    <# Чтение, которое не ссорится с записью: общий доступ на чтение/запись. #>
    param([string]$Path)
    if (-not $Path) { return '' }
    if (-not [IO.File]::Exists($Path)) { return '' }
    try {
        $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $sr = New-Object IO.StreamReader($fs, (New-Object Text.UTF8Encoding($false)))
            return $sr.ReadToEnd()
        } finally { $fs.Dispose() }
    } catch { return '' }
}

function Get-LogPath {
    <# Лог лежит в профиле, а рядом с ним — файл с каталогом запуска:
       так видно, что именно стартовало. #>
    if (-not (Test-Path (Split-Path $LogPath -Parent))) {
        New-Item -ItemType Directory -Path (Split-Path $LogPath -Parent) -Force | Out-Null
    }
    $pin = Join-Path (Split-Path $LogPath -Parent) 'source.txt'
    try { Write-TextFile -Path $pin -Text ("$HereDir`r`n$BridgeVersion") } catch { }
    return $LogPath
}

function Get-SessionSource {
    $text = Read-TextFile $SessionFile
    if ($text) {
        try { return ($text | ConvertFrom-Json) } catch { }
    }
    return $null
}

function Log {
    param([string]$Message, [string]$Level = 'info')
    $line = "{0}  [{1}] {2}" -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($Level -eq 'warn' -or $Level -eq 'error') {
        if ($script:Quiet) { Write-Host $line -ForegroundColor $(if ($Level -eq 'error') { 'Red' } else { 'Yellow' }) }
        else { Say $line $(if ($Level -eq 'error') { 'Red' } else { 'Yellow' }) }
    }
    try { Add-Content -Path (Get-LogPath) -Value $line -Encoding UTF8 } catch { }
}

# ----------------------------------------------------------------- config ----
function Load-Config {
    $text = Read-TextFile $ConfigPath
    if (-not $text) { return $null }
    try { return $text | ConvertFrom-Json } catch { return $null }
}

function Save-Config($cfg) {
    Write-TextFile -Path $ConfigPath -Text ($cfg | ConvertTo-Json -Depth 8) -Hidden
    # права: не отбираем наследование (иначе файл «залипает» после запуска от админа),
    # просто убеждаемся, что текущий пользователь может его читать и писать
    try { Grant-CurrentUser $ConfigPath } catch { }
}

function Get-RepoDirOf {
    $dir = $RepoDir
    if ($dir) { return $dir }
    $c = Load-Config
    if ($c -and $c.repo_dir) { return $c.repo_dir }
    return $BridgeRoot
}

function Get-SupabaseCfg {
    $cfg = Load-Config
    if ($cfg -and $cfg.supabase -and $cfg.supabase.url -and $cfg.supabase.key) { return $cfg.supabase }
    $repoRoot = Get-RepoDirOf
    foreach ($name in @('config\supabase.public.json', 'config\supabase.json')) {
        $p = Join-Path $repoRoot $name
        $text = Read-TextFile $p
        if (-not $text) { continue }
        try {
            $c = $text | ConvertFrom-Json
            if ($c.url -and $c.key) { return $c }
        } catch { }
    }
    return $null
}

function Get-RepoPath { return (Get-RepoDirOf) }

function Get-RemoteRepo {
    <# owner/name из git remote рабочей копии: мост не привязан к конкретному репозиторию. #>
    param([string]$Dir)
    try {
        $url = & cmd.exe /c "git -C `"$Dir`" config --get remote.origin.url 2>&1"
        if ($url -match 'github\.com[:/]([\w.-]+/[\w.-]+?)(\.git)?$') { return $Matches[1] }
    } catch { }
    return ''
}

# ---------------------------------------------------------------- plugins ----
# функции, которые мост даёт проектам: внутри своего модуля проект их не видит,
# поэтому пробрасываем ссылки на них в область видимости модуля
$script:PluginApi = @{
    'Reply'         = { param($Status, $Output, $Extra) Reply $Status $Output $Extra }
    'Get-PluginDir' = { param($Plugin) Get-PluginDir $Plugin }
    'Write-StepLog' = { param($Id, $Message, $Dir) Write-StepLog $Id $Message $Dir }
    'Invoke-GitHub' = { param($Method, $Path, $Body) Invoke-GitHub -Method $Method -Path $Path -Body $Body }
    'Get-RepoDir'   = { Get-RepoDirOf }
    'Legacy-Config' = { Get-LegacyConfig }
}

function Import-Plugins {
    <# Проект-расширение: projects/<name>/project.ps1. Мост не знает, что внутри;
       проект сам объявляет, какие действия он обрабатывает. #>
    param([string]$Root = '')

    $script:Plugins = @()
    $cfg = Load-Config
    $list = @()
    if ($Root) { $Root = [string]$Root; $list = @('*') }
    else {
        if ($cfg -and $cfg.plugins) { $list += @($cfg.plugins) }
        if ($cfg -and $cfg.projects) { $list += @($cfg.projects.PSObject.Properties.Name) }
        if ($list.Count -eq 0 -or $list -contains '*') { $list = @('*') }
        else { $list = @($list | Select-Object -Unique) }
    }

    # id проекта: имя каталога; настройки - из config.json, раздел projects.<id>
    $base = if ($Root) { $Root } else { Get-RepoDirOf }
    $projectsRoot = Join-Path $base 'projects'
    $dirs = @()
    if (Test-Path $projectsRoot) {
        if ($list -contains '*') {
            $dirs = @(Get-ChildItem $projectsRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        } else {
            foreach ($name in $list) {
                $d = Join-Path $projectsRoot $name
                if (Test-Path $d) { $dirs += $d }
            }
        }
    }

    foreach ($d in $dirs) {
        $entry = Join-Path $d 'project.ps1'
        if (-not (Test-Path $entry)) { continue }
        $id = Split-Path $d -Leaf
        try {
            # проект грузится как динамический модуль: его функции живут вместе с ним
            # и не пропадают после чтения файла (иначе scriptblock не находит свои же
            # функции - ровно на этом падала первая версия плагина)
            $modName = 'bridge-project-' + $id
            $existing = Get-Module -Name $modName -ErrorAction SilentlyContinue
            if ($existing) { Remove-Module $existing -Force -ErrorAction SilentlyContinue }
            $mod = New-Module -Name $modName -ArgumentList $entry -ScriptBlock {
                param($Path)
                . $Path
            } | Import-Module -PassThru -Force -DisableNameChecking
            $manifest = & $mod { Get-ProjectManifest }
            if (-not $manifest) { throw 'Get-ProjectManifest вернул пусто' }

            $settings = @{}
            if ($cfg -and $cfg.projects -and $cfg.projects.$id) {
                $cfg.projects.$id.PSObject.Properties | ForEach-Object { $settings[$_.Name] = $_.Value }
            }
            # путь к каталогу проекта: относительный считается от корня рабочей копии
            if (-not $settings['dir']) { $settings['dir'] = $d }
            elseif (-not [IO.Path]::IsPathRooted([string]$settings['dir'])) {
                $settings['dir'] = [string](Join-Path $base ([string]$settings['dir']))
            }
            $mod | Add-Member -NotePropertyName 'bridgeSettings' -NotePropertyValue $settings -Force
            $mod | Add-Member -NotePropertyName 'bridgeId' -NotePropertyValue $id -Force
            $mod | Add-Member -NotePropertyName 'manifest' -NotePropertyValue $manifest -Force
            $api = $script:PluginApi
            & $mod { param($a) Bridge-UseApi $a } $api
            & $mod { param($s) Initialize-Project $s } $settings
            # то, что проект попросил взять из прошлого конфига, сохраняем в новый
            $after = & $mod { Get-ProjectSettings }
            if ($after) {
                foreach ($k in $after.Keys) {
                    if (-not $settings[$k] -and $after[$k]) { $settings[$k] = $after[$k] }
                }
            }
            $script:Plugins += $mod
        } catch {
            $why = $_.Exception.Message
            Log ("проект не загрузился: $entry : " + $why) 'warn'
            if (-not $script:Quiet) { Warn2 ("проект {0} не загрузился: {1}" -f $id, $why) }
        }
    }
    return $script:Plugins
}

function Get-PluginDir {
    param($Plugin)
    if ($Plugin -and $Plugin.bridgeSettings -and $Plugin.bridgeSettings['dir']) { return [string]$Plugin.bridgeSettings['dir'] }
    if ($Plugin -and $Plugin.ModuleBase) { return $Plugin.ModuleBase }
    return $BridgeRoot
}

function Invoke-PluginStep {
    <# Вызов проекта внутри его модуля: так доступны его собственные функции. #>
    param($Plugin, $Step)
    return (& $Plugin { param($s) Invoke-ProjectStep $s } $Step)
}

function Get-PluginById {
    param([string]$Id)
    foreach ($p in $script:Plugins) { if ($p.bridgeId -eq $Id) { return $p } }
    return $null
}

# ------------------------------------------------------------ шаг: ответ ----
function Reply {
    <# Единый формат ответа шага (им же пользуются плагины). #>
    param([string]$Status = 'ok', [string]$Output = '', $Extra = $null)
    $r = @{ status = $Status; output = $Output }
    if ($Extra) { foreach ($k in $Extra.Keys) { $r[$k] = $Extra[$k] } }
    return $r
}

function Write-StepLog {
    <# Логовая строка в файл проекта (по умолчанию - в каталог моста). #>
    param([string]$Id, [string]$Message, [string]$Dir = '')
    $where = if ($Dir) { $Dir } else { $BridgeHome }
    $path = Join-Path $where ('logs\' + $Id + '.log')
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Add-Content -Path $path -Value ("{0}  {1}" -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Message) -Encoding UTF8
}

# --------------------------------------------------------- транспорт: JSON --
function Get-JsonBody {
    <# Тело запроса собираем строкой. Content-Type обязательно с charset=utf-8:
       без него PowerShell 5.1 кодирует строку как ISO-8859-1 и кириллица
       превращается в '?'. Байты не отдаём: массив байтов PowerShell приводит
       к строке "System.Byte[]", и сервер отвечает 400. #>
    param($Object)
    if ($Object -is [string]) { return $Object }
    return ($Object | ConvertTo-Json -Depth 12 -Compress)
}

$JsonContentType = 'application/json; charset=utf-8'
# заголовок само-регистрации: с ним сервер разрешает создать токен для нового ПК
$EnrollHeader = 'desktop-bridge-2026'

function Invoke-SbRpc {
    <# POST /rest/v1/rpc/<fn> с публичным ключом. Права даёт токен внутри функции. #>
    param($Sb, [string]$Fn, $Body, [hashtable]$ExtraHeaders = @{})
    $headers = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)" }
    foreach ($k in $ExtraHeaders.Keys) { $headers[$k] = $ExtraHeaders[$k] }
    return Invoke-RestMethod -Method POST -Uri (($Sb.url.TrimEnd('/')) + '/rest/v1/rpc/' + $Fn) `
        -Headers $headers -ContentType $JsonContentType -Body (Get-JsonBody $Body)
}

function Invoke-GitHub {
    param([string]$Method = 'GET', [string]$Path = '', $Body)
    if ($script:Repo -notmatch '^[\w.-]+/[\w.-]+$') { throw "некорректное имя репозитория: '$($script:Repo)'" }
    $headers = @{
        Authorization = "Bearer $($script:GitHubToken)"; Accept = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'; 'User-Agent' = 'desktop-bridge'
    }
    $uri = "https://api.github.com/repos/$($script:Repo)"
    if ($Path) { $uri = "$uri/" + $Path.TrimStart('/') }
    $uri = $uri.TrimEnd('/')
    $p = @{ Method = $Method; Uri = $uri; Headers = $headers }
    if ($null -ne $Body) {
        $p.Body = Get-JsonBody $Body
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
    if (-not $script:Repo -or -not $script:GitHubToken) { return $false }
    $path = "bridge/results/$Name"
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

# --------------------------------------------------------- токен канала -----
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

function Get-LegacyDirs {
    <# Каталоги прошлых версий моста - из bridge/legacy.json (данные, не код). #>
    if (-not $HereDir) { return @() }
    $path = Join-Path $HereDir 'legacy.json'
    if (-not (Test-Path $path)) { return @() }
    try {
        $doc = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
        return @($doc.config_dirs | Where-Object { $_ } | ForEach-Object { Join-Path $env:USERPROFILE $_ })
    } catch { return @() }
}

function Get-LegacyConfig {
    <# Конфиг прошлой версии моста: чтобы токены и пути не спрашивать заново
       после переезда на новый каталог конфига. #>
    foreach ($dir in @(Get-LegacyDirs)) {
        $path = Join-Path $dir 'config.json'
        $text = Read-TextFile $path
        if (-not $text) { continue }
        try { return ($text | ConvertFrom-Json) } catch { }
    }
    return $null
}

function Find-WorkingToken {
    <# Перебрать все сохранённые токены и вернуть первый принятый сервером.
       Полезно, когда на ПК остался токен, а база знает другой. #>
    param($Sb)
    foreach ($t in @(Get-AllTokens)) {
        $script:ChannelToken = $t
        try {
            $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_hello' -Body (Get-HelloBody $t)
            if ($ok) {
                try { Write-TextFile -Path (Join-Path $BridgeHome 'channel.token') -Text $t -Hidden } catch { }
                return $t
            }
        } catch { }
    }
    $script:ChannelToken = ''
    return ''
}

function Get-AllTokens {
    <# Все известные токены: профиль, прошлые каталоги, общий файл в репозитории. #>
    $out = @()
    $paths = @((Join-Path $BridgeHome 'channel.token'))
    foreach ($dir in @(Get-LegacyDirs)) {
        $paths += (Join-Path $dir 'agent.token')
        $paths += (Join-Path $dir 'channel.token')
    }
    $repoRoot = Get-RepoDirOf
    if ($repoRoot) {
        $paths += (Join-Path $repoRoot 'config\channel.token')
        $paths += (Join-Path $repoRoot 'config\agent.token')
    }
    foreach ($p in $paths) {
        $t = (Read-TextFile $p).Trim()
        if ($t -and $t.Length -ge 32 -and -not ($out -contains $t)) { $out += $t }
    }
    $cfg = Load-Config
    if ($cfg -and $cfg.channel_token -and -not ($out -contains $cfg.channel_token)) { $out += $cfg.channel_token }
    return $out
}

function Get-AgentToken {
    <# Токен канала. Порядок: только что созданный в этой сессии -> конфиг ПК ->
       config/channel.token в рабочей копии (общий, его можно раздать) ->
       локальный channel.token в профиле -> токен прошлой версии моста. #>
    if ($script:ChannelToken) { return $script:ChannelToken }
    $c = Load-Config
    if ($c -and $c.channel_token) { return $c.channel_token }
    $shared = Join-Path (Get-RepoDirOf) 'config\channel.token'
    if (Test-Path $shared) {
        $t = (Get-Content $shared -Raw -ErrorAction SilentlyContinue)
        if ($t -and $t.Trim().Length -ge 32) { return $t.Trim() }
    }
    $t = Read-TextFile (Join-Path $BridgeHome 'channel.token')
    if ($t -and $t.Trim()) { return $t.Trim() }
    # токен прошлых версий моста и общий файл в рабочей копии
    foreach ($t in @(Get-AllTokens)) { return $t }
    $legacy = Get-LegacyConfig
    if ($legacy -and $legacy.agent_token) { return [string]$legacy.agent_token }
    return ''
}

function Test-Elevated {
    <# Запущено ли окно от администратора. Мосту это не нужно и даже вредно:
       файлы, созданные с повышенными правами, потом недоступны обычному запуску. #>
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-CurrentUserSid {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return $id.User.Translate([Security.Principal.SecurityIdentifier]).Value
    } catch { return '' }
}

function Grant-CurrentUser {
    <# Дать текущему пользователю полный доступ к файлу, не ломая наследование.
       Права выдаём по SID: у учётной записи Microsoft имя вида "DOMAIN\user"
       не совпадает с настоящим, и icacls молча пишет ACL на несуществующего. #>
    param([string]$Path)
    if (-not (Test-Path $Path)) { return }
    $sid = Get-CurrentUserSid
    if ($sid) {
        try { & icacls $Path /grant:r "*${sid}:(F)" 2>&1 | Out-Null; return } catch { }
    }
    $who = if ($env:USERDOMAIN) { "$($env:USERDOMAIN)\$($env:USERNAME)" } else { $env:USERNAME }
    try { & icacls $Path /grant:r "${who}:(F)" 2>&1 | Out-Null } catch { }
}

function Set-OwnerCurrentUser {
    <# Владелец файла может вернуть себе права даже когда ACL пуст. #>
    param([string]$Path)
    try {
        $sid = Get-CurrentUserSid
        if (-not $sid) { return $false }
        $acl = Get-Acl $Path
        $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier($sid)))
        Set-Acl -Path $Path -AclObject $acl
        return $true
    } catch { return $false }
}

function Repair-BridgeHome {
    <# Если setup когда-то запускали от администратора, файлы в профиле могут быть
       недоступны на запись. Возвращаем права текущему пользователю. #>
    if (-not (Test-Path $BridgeHome)) { return }
    try {
        $null = Set-OwnerCurrentUser $BridgeHome
        Grant-CurrentUser $BridgeHome
        $sid = Get-CurrentUserSid
        if ($sid) { & icacls $BridgeHome /grant:r "*${sid}:(OI)(CI)F" /T /C 2>&1 | Out-Null }
        foreach ($f in @(Get-ChildItem $BridgeHome -File -Force -Recurse -ErrorAction SilentlyContinue)) {
            try { [IO.File]::SetAttributes($f.FullName, [IO.FileAttributes]::Normal) } catch { }
            $null = Set-OwnerCurrentUser $f.FullName
            Grant-CurrentUser $f.FullName
        }
        Log 'права на каталог моста восстановлены для текущего пользователя'
    } catch { Log ("не смог починить права: " + $_.Exception.Message) 'warn' }
}

function Test-BridgeHomeWritable {
    if (-not $BridgeHome) { return $false }
    if (-not (Test-Path $BridgeHome)) {
        try { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null } catch { return $false }
    }
    $probe = Join-Path $BridgeHome '.write_test'
    try {
        Write-TextFile -Path $probe -Text 'ok'
        Remove-Item $probe -Force -ErrorAction SilentlyContinue
        return $true
    } catch { return $false }
}

function Install-AgentToken {
    <# Нет токена — создаём локальный и пробуем само-регистрацию (agent_enroll).
       Один токен на хост, чужой не перезаписывается. #>
    param($Sb)
    if (-not (Test-Path $BridgeHome)) { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null }
    $path = Join-Path $BridgeHome 'channel.token'
    $tok = Get-RandomHex 32
    try { Write-TextFile -Path $path -Text $tok -Hidden }
    catch {
        # файл занят или защищён: работаем с токеном в памяти, предупредив в лог
        Log ("не смог записать токен канала: {0} (работаю до перезапуска)" -f $_.Exception.Message) 'warn'
    }
    $script:ChannelToken = $tok
    if (-not $Sb) { return $tok }
    $sha = Get-Sha256Hex $tok
    try {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_enroll' -Body @{ p_token_sha = $sha; p_host = $env:COMPUTERNAME } `
            -ExtraHeaders @{ 'x-agent-enroll' = $EnrollHeader }
        if ($ok) { Log 'канал: локальный токен зарегистрирован' 'ok' }
        else { Log 'канал: само-регистрация отклонена (нужен общий токен в config/)' 'warn' }
    } catch { Log ("регистрация токена: " + $_.Exception.Message) 'warn' }
    return $tok
}

function Get-HelloBody {
    param([string]$Token)
    return @{
        p_token = $Token; p_host = $env:COMPUTERNAME; p_os = [Environment]::OSVersion.VersionString
        p_root = (Get-RepoDirOf); p_map_dir = ''; p_map_size = 0
        p_version = $BridgeVersion; p_mode = "run:$BridgeRoot"
    }
}

function Test-SbAgentChannel {
    param($Sb)
    $token = Get-AgentToken
    if (-not $token) { return @{ ok = $false; reason = 'нет токена канала' } }
    try {
        $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_hello' -Body (Get-HelloBody $token)
        if (-not $ok) { return @{ ok = $false; reason = 'токен не принят (agent_hello -> false)' } }
        return @{ ok = $true; reason = 'канал agent_* работает' }
    } catch {
        return @{ ok = $false; reason = $_.Exception.Message }
    }
}

# ------------------------------------------------- шаг: ps / python / exec ---
function Invoke-PsStep {
    <# Выполнить PowerShell-код и вернуть вывод в UTF-8.

       Почему так сложно: и `-Command`, и чтение stdout давали кириллицу как
       '?????' — кодировка консоли зависит от локали и от того, перенаправлен ли
       вывод. Поэтому результат пишется дочерним процессом в файл через
       Out-File -Encoding UTF8, а мы читаем уже готовый UTF-8. #>
    param($Step)
    if (-not (Test-Path $BridgeHome)) { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null }
    $tmp = Join-Path $BridgeHome '.tmp_step.ps1'
    $outFile = Join-Path $BridgeHome '.tmp_step.out'
    if (Test-Path $outFile) { Remove-Item $outFile -Force -ErrorAction SilentlyContinue }

    # одинарные кавычки: ничего не подставляется, `$OutputEncoding остаётся как есть
    $head = @'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = [Text.Encoding]::UTF8
'@
    # here-string НЕ отдаёт перевод строки перед закрывающим '@ — добавляем сами
    $head += "`n"
    $known = @{
        BridgeRoot = $BridgeRoot
        RepoRoot   = (Get-RepoDirOf)
        BridgeDir  = $HereDir
        BridgeHome = $BridgeHome
    }
    if ($Step.vars -and $Step.vars.PSObject) {
        foreach ($prop in $Step.vars.PSObject.Properties) { $known[$prop.Name] = [string]$prop.Value }
    }
    foreach ($k in $known.Keys) {
        $val = ([string]$known[$k]) -replace "'", "''"
        $head += "`$$k = '" + $val + "'`n"
    }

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
    return (Reply $(if ($p.ExitCode -eq 0) { 'ok' } else { 'error' }) $text.Trim() @{ exit_code = $p.ExitCode })
}

function Invoke-PythonStep {
    param($Step)
    $py = if (Get-Command python -ErrorAction SilentlyContinue) { 'python' } elseif (Get-Command py -ErrorAction SilentlyContinue) { 'py' } else { $null }
    if (-not $py) { return (Reply 'error' 'python не найден') }
    if (-not (Test-Path $BridgeHome)) { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null }
    $tmp = Join-Path $BridgeHome '.tmp.py'
    $prelude = "import os, sys`n" +
        "REPO = r'" + ((Get-RepoDirOf) -replace "'", "''") + "'`n" +
        "BRIDGE = r'$BridgeRoot'`n"
    if ($Step.sys_path) {
        foreach ($rel in @($Step.sys_path)) {
            $prelude += "sys.path.insert(0, os.path.join(REPO, r'" + ([string]$rel) + "'))`n"
        }
    }
    [IO.File]::WriteAllText($tmp, $prelude + $Step.code, [Text.Encoding]::UTF8)
    $out = (& $py $tmp 2>&1 | Out-String)
    $code = $LASTEXITCODE
    return (Reply $(if ($code -eq 0) { 'ok' } else { 'error' }) $out @{ exit_code = $code })
}

function Invoke-ExecStep {
    <# Любая программа: { action: exec, path: ..., args: [...], cwd: ..., timeout: 30 } #>
    param($Step)
    if (-not (Test-Path $Step.path)) { return (Reply 'error' "нет файла: $($Step.path)") }
    $args_ = @()
    if ($Step.args) { $args_ = @($Step.args | ForEach-Object { [string]$_ }) }
    $cwd = if ($Step.cwd) { $Step.cwd } else { Split-Path $Step.path -Parent }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Step.path
    foreach ($a in $args_) { $psi.Arguments += (if ($psi.Arguments) { ' ' } else { '' }) + '"' + $a + '"' }
    $psi.WorkingDirectory = $cwd
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $timeout = if ($Step.timeout) { [int]$Step.timeout } else { 60 }
    $exited = $p.WaitForExit($timeout * 1000)
    $text = $outTask.Result
    if ($errTask.Result) { $text += "`n[stderr]`n" + $errTask.Result }
    if (-not $exited) {
        return (Reply 'ok' ("процесс запущен (pid {0}), не дождались за {1} c`n{2}" -f $p.Id, $timeout, $text.Trim()) @{
            running = $true; pid = $p.Id; started = $true
        })
    }
    $status = if ($p.ExitCode -eq 0) { 'ok' } else { 'error' }
    return (Reply $status $text.Trim() @{ exit_code = $p.ExitCode; running = $false; pid = $p.Id })
}

function Invoke-DownloadStep {
    param($Step)
    $dir = Split-Path $Step.path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Invoke-WebRequest -Uri $Step.url -OutFile $Step.path -UseBasicParsing
    return (Reply 'ok' "скачано: $($Step.path)")
}

function Set-FileFromRepo {
    <# Записать файл из репозитория; без path — в первый каталог плагина (если он задал files_dir). #>
    param($Step)
    $target = $Step.path
    if (-not $target) {
        $plugin = Get-PluginById ([string]$Step.project)
        if ($plugin -and $Step.name) { $target = Join-Path (Get-PluginDir $plugin) $Step.name }
        else { $target = Join-Path (Get-RepoDirOf) $Step.name }
    }
    if ($Step.content) { $content = $Step.content }
    else {
        $r = Invoke-GitHub -Path "contents/$($Step.from)?ref=$($Step.ref)"
        $content = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($r.content -replace '\s', '')))
    }
    $parent = Split-Path $target -Parent
    if ($parent -and -not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $script:SavedTextEncoding = if ($Step.encoding -eq '1251') { '1251' } else { 'utf8' }
    if ($Step.encoding -eq '1251') {
        [IO.File]::WriteAllBytes($target, [Text.Encoding]::GetEncoding(1251).GetBytes($content))
    } else {
        [IO.File]::WriteAllBytes($target, (New-Object Text.UTF8Encoding($false)).GetBytes($content))
    }
    return (Reply 'ok' "записано: $target")
}

function Send-FileToRepo {
    param($Step)
    $path = $Step.path
    if (-not $path) {
        $plugin = Get-PluginById ([string]$Step.project)
        if ($plugin -and $Step.name) { $path = Join-Path (Get-PluginDir $plugin) $Step.name }
    }
    if (-not $path -or -not (Test-Path $path)) { return (Reply 'error' "нет файла $path") }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 900000) { return (Reply 'error' 'файл больше 900 КБ') }
    $name = if ($Step.as) { $Step.as } else { Split-Path $path -Leaf }
    $repoPath = "bridge/files/$name"
    $sha = $null
    try { $e = Invoke-GitHub -Path "contents/$repoPath`?ref=$ResultBranch"; if ($e -and -not ($e -is [array])) { $sha = $e.sha } } catch { }
    $body = @{ message = "file: $name"; content = [Convert]::ToBase64String($bytes); branch = $ResultBranch }
    if ($sha) { $body.sha = $sha }
    Invoke-GitHub -Method PUT -Path "contents/$repoPath" -Body $body | Out-Null
    return (Reply 'ok' "выгружено: $path")
}

function Invoke-SelfUpdate {
    <# Обновить рабочую копию из git, не трогая конфиг и данные проекта. #>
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
            if ($code -eq 0) {
                return (Reply 'ok' "обновлено из git:`n$out" @{ updated = ($out -notmatch 'Already up.to.date') })
            }
        }
        $ErrorActionPreference = $old
        Sync-RepoFiles -Target $dir -Repo $script:Repo -Ref $Ref
        return (Reply 'ok' "рабочая копия перезаписана из $($script:Repo)@$Ref")
    } catch {
        $ErrorActionPreference = $old
        return (Reply 'error' "обновление не удалось: $($_.Exception.Message)")
    }
}

# ----------------------------------------------------------- шаги задания ----
function Invoke-Step {
    param($Step)
    $kind = $Step.action

    # сначала проект: он знает свои действия, мост про них не знает
    foreach ($plugin in $script:Plugins) {
        if ($plugin.manifest.actions -and (@($plugin.manifest.actions) -contains $kind)) {
            try { return (Invoke-PluginStep -Plugin $plugin -Step $Step) }
            catch { return (Reply 'error' ("проект {0}: {1}" -f $plugin.bridgeId, $_.Exception.Message)) }
        }
    }

    switch ($kind) {
        'ps'       { Invoke-PsStep $Step }
        'python'   { Invoke-PythonStep $Step }
        'exec'     { Invoke-ExecStep $Step }
        'download' { Invoke-DownloadStep $Step }
        'file'     { Set-FileFromRepo $Step }
        'pull'     { Send-FileToRepo $Step }
        'update' {
            $u = Invoke-SelfUpdate $Step
            if ($u.status -eq 'ok' -and $u.updated) { $script:RestartAfterTask = $true }
            $u
        }
        default { Reply 'error' "неизвестное действие '$kind' (нет такого шага и ни один проект его не объявил)" }
    }
}

function Invoke-Task {
    param($Task, $Name)
    $result = [ordered]@{
        kind = 'bridge-result'; id = $Name; host = $env:COMPUTERNAME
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

# ---------------------------------------------------------------- каналы -----
function Send-Heartbeat {
    param($Sb)
    $token = Get-AgentToken
    $row = Get-HelloBody $token
    $row.p_map_dir = ''
    $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_hello' -Body $row
    if (-not $ok) { throw 'токен канала не принят' }
}

function Receive-RestTask {
    <# Задача из таблицы tasks без RPC: берём старейшую queued и снимаем её
       условным PATCH (фильтр status=eq.queued), поэтому две копии не возьмут одно и то же. #>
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
    $h2 = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'return=representation' }
    $patch = Get-JsonBody @{ status = 'claimed'; claimed_by = $env:COMPUTERNAME; claimed_at = (Get-Date).ToUniversalTime().ToString('o') }
    try {
        $got = @(Invoke-RestMethod -Uri ($base + '?id=eq.' + $task.id + '&status=eq.queued') -Headers $h2 -Method PATCH -ContentType $JsonContentType -Body $patch)
    } catch {
        Log "захват задачи: $($_.Exception.Message)" 'warn'
        return $null
    }
    if ($got.Count -eq 0) { return $null }
    return $task
}

function Send-TaskResultRest {
    param($Sb, $Task, $Result)
    $h = @{ apikey = $Sb.key; Authorization = "Bearer $($Sb.key)"; Prefer = 'return=representation' }
    $base = ($Sb.url.TrimEnd('/')) + '/rest/v1'
    Invoke-RestMethod -Method POST -Uri ($base + '/task_results') -Headers $h -ContentType $JsonContentType `
        -Body (Get-JsonBody @{ task_id = $Task.id; hostname = $env:COMPUTERNAME; status = $Result.status; steps = $Result.steps }) | Out-Null
    Invoke-RestMethod -Method PATCH -Uri ($base + "/tasks?id=eq.$($Task.id)") -Headers $h -ContentType $JsonContentType `
        -Body (Get-JsonBody @{ status = $Result.status; result = $Result }) | Out-Null
}

function Invoke-SupabasePoll {
    param($Sb)
    $task = $null
    $token = Get-AgentToken
    if ($token) {
        try {
            $rows = @(Invoke-SbRpc -Sb $Sb -Fn 'agent_claim' -Body @{ p_token = $token; p_host = $env:COMPUTERNAME })
            if ($rows.Count -gt 0 -and $null -ne $rows[0] -and $rows[0].id) { $task = $rows[0] }
        } catch { Log "claim: $($_.Exception.Message)" 'warn' }
    }
    if (-not $task) { $task = Receive-RestTask $Sb }
    if (-not $task) { return }
    Log "задача: $($task.kind) $($task.title)" 'ok'
    $res = Invoke-Task -Task $task -Name "task-$($task.id)"
    try {
        if ($token) {
            $ok = Invoke-SbRpc -Sb $Sb -Fn 'agent_report' -Body @{
                p_token = $token; p_task = $task.id; p_status = $res.status; p_result = $res; p_host = $env:COMPUTERNAME
            }
            if ($ok) { Log 'результат отправлен' 'ok' } else { Log 'результат не принят (токен?)' 'warn' }
        } else {
            Send-TaskResultRest -Sb $Sb -Task $task -Result $res
            Log 'результат отправлен (REST)' 'ok'
        }
    } catch { Log "результат не ушёл: $($_.Exception.Message)" 'error' }
    try { Publish-Result -Name "task-$($task.id).result.json" -Json ($res | ConvertTo-Json -Depth 12) | Out-Null } catch { }
}

function Invoke-GitHubPoll {
    $files = @()
    try { $files = Invoke-GitHub -Path 'contents/bridge/cmd' } catch { Log "список задач: $($_.Exception.Message)" 'warn'; return @() }
    if ($files -isnot [array]) { return @() }
    $seenPath = Join-Path $BridgeHome 'seen.json'
    $seen = @{}
    $seenText = Read-TextFile $seenPath
    if ($seenText) {
        try { ($seenText | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $seen[$_.Name] = $true } } catch { }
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
        if (-not (Test-Path $BridgeHome)) { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null }
        Write-TextFile -Path $seenPath -Text ($seen | ConvertTo-Json)
    }
}

function Send-LocalState {
    <# Локальная отметка: мост жив, канал какой, что за проекты. #>
    $info = [ordered]@{
        bridge = $BridgeName
        host = $env:COMPUTERNAME
        version = $BridgeVersion
        last_seen = (Get-Date).ToUniversalTime().ToString('o')
        channel = $script:Channel
        root = $BridgeRoot
        projects = @($script:Plugins | ForEach-Object { $_.bridgeId })
    }
    Write-TextFile -Path $SessionFile -Text ($info | ConvertTo-Json -Depth 5)
}

# --------------------------------------------------------- окно и процессы --
function Get-BridgeProcesses {
    <# Все живые копии моста, кроме текущего процесса. #>
    return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'bridge\.ps1' -and $_.ProcessId -ne $PID })
}

function Stop-BridgeProcesses {
    $killed = 0
    foreach ($proc in @(Get-BridgeProcesses)) {
        try { Stop-Process -Id $proc.ProcessId -Force; $killed++ } catch { }
    }
    return $killed
}

function Install-Watchdog {
    <# Сторожевая задача планировщика: если агент упал, пока окно открыто — поднять его.
       Задача живёт только при открытом окне: stop.bat и закрытие окна её снимают,
       поэтому после перезагрузки ничего не запускается само. #>
    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $self = Join-Path $HereDir 'bridge.ps1'
    $watchArg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$self`" ensure -BridgeDir `"$BridgeRoot`""
    $watchAction = New-ScheduledTaskAction -Execute $ps -Argument $watchArg -WorkingDirectory $HereDir
    $watchTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
        -RepetitionInterval (New-TimeSpan -Minutes 10)
    $watchSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $WatchdogTag -Action $watchAction -Trigger $watchTrigger `
        -Settings $watchSettings -Principal $principal -Description 'Desktop Bridge: restart the agent while the window is open' -Force | Out-Null
}

function Remove-Legacy {
    <# Уборка прошлых версий: проект (или сам мост) может объявить, что осталось
       снять - задачи планировщика по имени и процессы по шаблону командной строки.
       Мост не знает, чьи это имена: приходит списком. #>
    param([string[]]$Tasks = @(), [string[]]$ProcessPatterns = @())

    foreach ($name in $Tasks) {
        try {
            $t = Get-ScheduledTask -TaskName $name -ErrorAction Stop
            Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction Stop
            Log ("снята старая задача планировщика: " + $name) 'warn'
        } catch { }
    }
    $killed = 0
    foreach ($pattern in $ProcessPatterns) {
        if (-not $pattern) { continue }
        foreach ($proc in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -and $_.CommandLine -match $pattern })) {
            try { Stop-Process -Id $proc.ProcessId -Force; $killed++ } catch { }
        }
    }
    if ($killed -gt 0) { Log ("остановлено старых процессов: {0}" -f $killed) 'warn' }
    return $killed
}

function Uninstall-Watchdog {
    try {
        $t = Get-ScheduledTask -TaskName $WatchdogTag -ErrorAction Stop
        Unregister-ScheduledTask -TaskName $WatchdogTag -Confirm:$false -ErrorAction Stop
        return $true
    } catch { return $false }
}

# ----------------------------------------------------------------- режимы ----
function Mode-Prepare {
    <# setup без открытия окна: спросить и сохранить конфиг, чтобы им мог
       пользоваться другой setup (например, проекта). #>
    $NoInstallTask = $true
    $script:PrepareOnly = $true
    return (Mode-Setup)
}

function Mode-Setup {
    Clear-Host
    Say ''
    Say "  $BridgeName - setup" 'White'
    Say '  ====================' 'DarkGray'
    if (-not (Test-Path $BridgeHome)) { New-Item -ItemType Directory -Path $BridgeHome -Force | Out-Null }
    # прошлые версии/запуски могли оставить файлы без прав: починим до чтения конфига
    if (-not (Test-BridgeHomeWritable)) {
        Say '  каталог моста недоступен на запись - восстанавливаю права' 'Yellow'
        Repair-BridgeHome
    }

    $cfgOld = Load-Config
    $legacyCfg = Get-LegacyConfig
    $oldRepo = $null; $oldToken = $null; $oldProjects = $null
    if ($cfgOld) {
        $oldRepo = $cfgOld.repo; $oldToken = $cfgOld.github_token; $oldProjects = $cfgOld.projects
        if ($cfgOld.repo_dir) { $RepoDir = [string]$cfgOld.repo_dir }
    }
    # прошлая версия моста: берём из неё то, что уже было настроено
    if ($legacyCfg) {
        if (-not $oldToken -and $legacyCfg.github_token) { $oldToken = $legacyCfg.github_token }
        if (-not $oldRepo -and $legacyCfg.repo) { $oldRepo = $legacyCfg.repo }
    }
    if (-not $RepoDir) { $RepoDir = $BridgeRoot }
    if (-not $script:Repo -and -not $oldRepo) { $script:Repo = Get-RemoteRepo $RepoDir }

    Head '1/4 окружение'
    Ok ("PowerShell {0}" -f $PSVersionTable.PSVersion)
    if (Test-Elevated) {
        Warn2 'окно запущено от администратора - мосту это не нужно'
        Warn2 'закрой и запусти setup.bat обычным двойным щелчком (иначе права на файлы могут «залипнуть»)'
    }
    if (Get-Command python -ErrorAction SilentlyContinue) { Ok ("python: " + (& python --version 2>&1)) } else { Warn2 'python не найден (шаги python работать не будут)' }
    if (Get-Command git -ErrorAction SilentlyContinue) { Ok ("git: " + (& git --version)) } else { Warn2 'git не найден (обновления будут через архив)' }
    Ok ("мост: $BridgeRoot")

    Head '2/4 рабочая копия'
    Say ("  каталог: {0}" -f $RepoDir) 'DarkGray'
    try {
        if ($HereDir -and $BridgeRoot -eq $RepoDir) { Ok 'использую код, из которого запущен мост (обновление - update.bat)' }
        else { Sync-RepoFiles -Target $RepoDir -Repo $script:Repo -Ref $Ref; Ok "рабочая копия: $RepoDir" }
    } catch { Warn2 "не смог обновить код: $($_.Exception.Message) (работаю с тем, что есть)" }

    Head '3/4 канал и токен'
    $sb = Get-SupabaseCfg
    if ($sb) { Ok ("канал: {0}" -f $sb.url) } else { Warn2 'канал не настроен -> останется только GitHub' }
    $token = Get-AgentToken
    if ($token) { Ok 'токен канала есть на этом ПК (спрашивать не нужно)' }
    elseif ($sb) {
        $token = Install-AgentToken $sb
        if ($token) { Ok 'токен канала создан и сохранён локально' }
    }

    Say ''
    Say '  GitHub (резервный канал, необязательно).' 'DarkGray'
    if ($oldToken) {
        Ok ('токен GitHub уже сохранён на этом ПК (….{0}), Enter = оставить' -f $oldToken.Substring([Math]::Max(0, $oldToken.Length - 4)))
    } else {
        Say '  classic token со scope repo: https://github.com/settings/tokens' 'DarkGray'
    }
    $sec = Read-Host '  токен (Enter = оставить как есть)' -AsSecureString
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    if ([string]::IsNullOrWhiteSpace($plain)) { $plain = $oldToken }
    if (-not $plain) { Warn2 'токена нет: GitHub-канал выключен, работаем через Supabase' }
    $defaultRepo = if ($script:Repo) { $script:Repo } elseif ($oldRepo) { $oldRepo } else { '' }
    $ghRepo = Ask 'репозиторий owner/name (Enter = оставить как есть)' $defaultRepo
    if (-not $ghRepo) { $ghRepo = $defaultRepo }
    if ($plain) { $script:GitHubToken = $plain; $script:Repo = $ghRepo } 

    # проекты: каталоги projects/ в рабочей копии + их настройки из config.json
    $projects = @{}
    if ($oldProjects) { $oldProjects.PSObject.Properties | ForEach-Object { $projects[$_.Name] = $_.Value } }
    $found = @(Get-ChildItem (Join-Path $RepoDir 'projects') -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    foreach ($n in $found) {
        $keep = @{}
        if ($projects.ContainsKey($n) -and $projects[$n].PSObject) {
            $projects[$n].PSObject.Properties | ForEach-Object { $keep[$_.Name] = $_.Value }
        }
        $keep['dir'] = (Join-Path $RepoDir ('projects\' + $n))
        $projects[$n] = $keep
    }

    Head '4/4 сессия'
    Save-Config ([ordered]@{
        bridge       = $BridgeName
        version      = $BridgeVersion
        repo         = $ghRepo
        repo_dir     = $RepoDir
        github_token = $plain
        supabase     = $sb
        channel_token = $token
        plugins      = @($found)
        projects     = $projects
        poll_seconds = 5
        saved_at     = (Get-Date).ToUniversalTime().ToString('o')
    })
    Ok 'config.json сохранён (скрытый, только для этого пользователя)'

    # проекты спрашивают своё (например, папку карты); ответы кладём в тот же config.json
    if ($found.Count -gt 0) {
        Head 'проекты'
        foreach ($p in Import-Plugins -Root $RepoDir) {
            Say ("  {0} - {1}" -f $p.bridgeId, $p.manifest.name) 'White'
            try {
                $answer = & $p { param($s) Invoke-ProjectSetup $s } $projects[$p.bridgeId]
                if ($answer) {
                    if (-not $projects.ContainsKey($p.bridgeId)) { $projects[$p.bridgeId] = @{} }
                    foreach ($k in $answer.Keys) { $projects[$p.bridgeId][$k] = $answer[$k] }
                }
            } catch { Warn2 ("{0}: {1}" -f $p.bridgeId, $_.Exception.Message) }
        }
        Save-Config ([ordered]@{
            bridge = $BridgeName; version = $BridgeVersion; repo = $ghRepo; repo_dir = $RepoDir
            github_token = $plain; supabase = $sb; channel_token = $token
            plugins = @($found); projects = $projects; poll_seconds = 5
            saved_at = (Get-Date).ToUniversalTime().ToString('o')
        })
    }

    $killed = Stop-BridgeProcesses
    if ($killed -gt 0) { Say ("  прошлая сессия остановлена (процессов: {0})" -f $killed) 'DarkGray'; Start-Sleep -Milliseconds 800 }

    # прошлые версии моста: снимаем то, что объявили проекты и config.json
    $legacyTasks = @()
    $legacyProcs = @()
    if ($cfgOld -and $cfgOld.legacy) {
        if ($cfgOld.legacy.tasks) { $legacyTasks += @($cfgOld.legacy.tasks) }
        if ($cfgOld.legacy.processes) { $legacyProcs += @($cfgOld.legacy.processes) }
    }
    # legacy объявляют сами проекты - спрашиваем их напрямую
    foreach ($p in @(Import-Plugins -Root $RepoDir)) {
        if ($p.manifest.legacy) {
            if ($p.manifest.legacy.tasks) { $legacyTasks += @($p.manifest.legacy.tasks) }
            if ($p.manifest.legacy.processes) { $legacyProcs += @($p.manifest.legacy.processes) }
        }
    }
    if ($cfgOld -and $cfgOld.projects) {
        foreach ($pr in $cfgOld.projects.PSObject.Properties) {
            if ($pr.Value -and $pr.Value.legacy) {
                if ($pr.Value.legacy.tasks) { $legacyTasks += @($pr.Value.legacy.tasks) }
                if ($pr.Value.legacy.processes) { $legacyProcs += @($pr.Value.legacy.processes) }
            }
        }
    }
    if ($legacyTasks.Count -gt 0 -or $legacyProcs.Count -gt 0) {
        # задачи снимаем по именам, которые объявили проекты; процессы старой версии
        # гасим до того, как поднять новую (иначе два агента будут драться за канал)
        $gone = Remove-Legacy -Tasks $legacyTasks -ProcessPatterns $legacyProcs
        if ($gone -gt 0 -or $legacyTasks.Count -gt 0) { Ok 'прошлые версии сняты (задачи планировщика, процессы)' }
    }
    if ($cfgOld -and $cfgOld.projects) {
        # в конфиге старые ключи больше не нужны: уборка теперь объявляется проектом
        $clean = @{}
        foreach ($pr in $cfgOld.projects.PSObject.Properties) {
            $keep = @{}
            $pr.Value.PSObject.Properties | ForEach-Object { if ($_.Name -ne 'legacy') { $keep[$_.Name] = $_.Value } }
            $clean[$pr.Name] = $keep
        }
        $projects = $clean
    }

    if (-not $NoInstallTask) {
        try { Uninstall-Watchdog | Out-Null } catch { }
    }
    Mode-SelfTest | Out-Null

    if ($script:Repo -and -not $script:GitHubToken) {
        Warn2 'GitHub-канал выключен: нет токена (бот работает только на канале Supabase)'
    }
    if ($script:PrepareOnly) {
        Say ''
        Say '  конфигурация сохранена; мост откроется при запуске start.bat' 'Gray'
        return 0
    }

    Head 'готово'
    Say '  Мост работает, только пока открыто его окно.' 'White'
    Say '  Закрыл окно (или stop.bat) - задачи больше не выполняются.' 'Gray'
    Say ("  Лог: {0}" -f (Get-LogPath)) 'DarkGray'
    Start-Sleep -Milliseconds 300
    Start-BridgeWindow
    return 0
}

function Mode-SelfTest {
    $cfg = Load-Config
    if ($cfg) {
        if (-not $Token) { $script:GitHubToken = $cfg.github_token } else { $script:GitHubToken = $Token }
        if (-not $script:Repo) { $script:Repo = $cfg.repo }
        if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
    }
    Import-Plugins | Out-Null
    Say ("  версия  : {0}" -f $BridgeVersion)
    Say ("  проекты : {0}" -f $(if ($script:Plugins.Count) { ($script:Plugins | ForEach-Object { $_.manifest.name }) -join ', ' } else { 'нет' }))
    $sb = Get-SupabaseCfg
    Say ("  канал   : {0}" -f $(if ($sb) { $sb.url } else { 'GitHub' }))
    if ($sb) {
        $check = Test-SbAgentChannel $sb
        if ($check.ok) { Ok ('канал: ' + $check.reason) } else { Warn2 ('канал не отвечает: ' + $check.reason) }
    }
    if ($script:GitHubToken) {
        try {
            $me = Invoke-RestMethod -Uri 'https://api.github.com/user' -Headers @{ Authorization = "Bearer $($script:GitHubToken)"; 'User-Agent' = 'desktop-bridge' }
            Ok ("аккаунт GitHub: {0}" -f $me.login)
            $null = Invoke-GitHub -Path ''
            Ok ("репозиторий: {0}" -f $script:Repo)
            $payload = 'selftest ' + [guid]::NewGuid().ToString('N').Substring(0, 8)
            if (Publish-Result -Name 'selftest.json' -Json (@{ kind = 'selftest'; stamp = (Get-Date).ToUniversalTime().ToString('o'); host = $env:COMPUTERNAME; payload = $payload } | ConvertTo-Json)) {
                Ok "запись в $ResultBranch : $payload"
            } else { Warn2 'запись результата не удалась (права токена?)' }
        } catch { Warn2 "GitHub: $($_.Exception.Message)" }
    }
    return 0
}

function Mode-Run {
    $script:Quiet = $true
    # один экземпляр на пользователя
    $mutex = New-Object System.Threading.Mutex($false, $MutexName)
    $mine = $false
    try { $mine = $mutex.WaitOne(0) } catch { $mine = $false }
    if (-not $mine) {
        Log 'мост уже открыт (второй экземпляр не нужен)' 'warn'
        return 0
    }

    if (-not (Test-BridgeHomeWritable)) {
        Log 'каталог моста недоступен на запись - чиня права' 'warn'
        Repair-BridgeHome
    }
    $cfg = Load-Config
    if (-not $cfg) { Log 'нет config.json - запусти setup.bat' 'error'; return 1 }
    if (-not (Test-BridgeHomeWritable)) {
        Log 'каталог моста недоступен на запись - пытаюсь починить права' 'warn'
        Repair-BridgeHome
        if (-not (Test-BridgeHomeWritable)) {
            Log 'каталог моста всё ещё недоступен на запись: закрой мост и запусти setup.bat без прав администратора' 'error'
        }
    }
    if (-not $script:GitHubToken) { $script:GitHubToken = $cfg.github_token }
    if (-not $script:Repo) { $script:Repo = $cfg.repo }
    if (-not $RepoDir) { $RepoDir = $cfg.repo_dir }
    Import-Plugins | Out-Null

    $sb = Get-SupabaseCfg
    if ($sb) {
        # токен без проверки - источник молчаливых отказов: база могла потерять хост
        # (например, после переезда), и тогда каждые 5 c приходило бы "не принят".
        try {
            if (-not (Get-AgentToken)) { Install-AgentToken $sb | Out-Null }
            $check = Test-SbAgentChannel $sb
            if (-not $check.ok) {
                Log ('канал: ' + $check.reason + ' - регистрирую ПК заново') 'warn'
                $script:ChannelToken = ''
                Install-AgentToken $sb | Out-Null
                $check = Test-SbAgentChannel $sb
                if ($check.ok) { Log 'канал: токен принят после регистрации' 'ok' }
                else {
                    # последняя попытка: перебрать все сохранённые токены (свой, прошлый, общий)
                    $found = Find-WorkingToken $sb
                    if ($found) { Log 'канал: подошёл токен из сохранённых' 'ok' }
                    else { Log ('канал: ' + $check.reason + ' - пробую дальше через REST') 'warn' }
                }
            } else {
                Log 'канал: токен принят' 'ok'
            }
        } catch {
            # сбой регистрации не должен ронять сессию: ниже сработает REST-путь
            Log ('канал: подготовка токена не удалась: ' + $_.Exception.Message) 'warn'
        }
    }
    $script:Channel = if ($sb) { 'supabase' } else { 'github' }
    $interval = if ($sb) { 5 } elseif ($cfg.poll_seconds) { [Math]::Max(30, [int]$cfg.poll_seconds) } else { 30 }

    try { if (-not $NoInstallTask) { Install-Watchdog; Log 'сторож поставлен' } } catch { Log ("сторож не поставлен: " + $_.Exception.Message) 'warn' }

    Write-Host ''
    Say ("  {0} {1} - сессия открыта" -f $BridgeName, $BridgeVersion) 'White'
    Say ("  канал   : {0}" -f $script:Channel) 'DarkGray'
    Say ("  проекты : {0}" -f $(if ($script:Plugins.Count) { ($script:Plugins | ForEach-Object { $_.bridgeId }) -join ', ' } else { 'нет' })) 'DarkGray'
    Say ("  лог     : {0}" -f (Get-LogPath)) 'DarkGray'
    Say '  пока это окно открыто - задачи выполняются.' 'DarkGray'
    Say '  закрой окно (или stop.bat) - мост остановится.' 'DarkGray'
    Write-Host ''
    Log ("мост стартовал: хост {0}, канал {1}, интервал {2} c" -f $env:COMPUTERNAME, $script:Channel, $interval) 'ok'
    if (Test-Elevated) { Log 'внимание: мост запущен от администратора (это не требуется)' 'warn' }

    $script:WindowDone = $false
    $lastBeat = [DateTime]::MinValue
    try {
        do {
            Send-LocalState
            if ($sb) {
                if (((Get-Date) - $lastBeat).TotalSeconds -ge 25) {
                    try { Send-Heartbeat $sb; $lastBeat = Get-Date } catch { Log "heartbeat: $($_.Exception.Message)" 'warn' }
                }
                try { Invoke-SupabasePoll $sb } catch { Log "supabase: $($_.Exception.Message)" 'warn' }
            }
            if ($script:GitHubToken -and $script:Repo) {
                try { Invoke-GitHubPoll } catch { Log "github: $($_.Exception.Message)" 'warn' }
            } elseif ($script:Repo -and -not $script:GitHubWarned) {
                $script:GitHubWarned = $true
                Log 'GitHub-канал выключен: нет токена (setup.bat -> поле токена)' 'warn'
            }
            if ($Once) { break }
            if ($script:RestartAfterTask) {
                Log 'код обновился — перезапускаю мост, чтобы работала новая версия' 'ok'
                $script:RestartAfterTask = $false
$script:GitHubWarned = $false
$script:WindowDone = $true
$script:ChannelToken = ''
                if ($mine) { try { $mutex.ReleaseMutex() } catch { }; $mine = $false }
                Start-Sleep -Milliseconds 300
                Start-BridgeWindow
                return 0
            }
            Start-Sleep -Seconds $interval
        } while ($true)
    } finally {
        # окно закрыли (или остановили) — это и есть конец сессии
        if (Test-Path $SessionFile) { Remove-Item $SessionFile -Force -ErrorAction SilentlyContinue }
        $null = Uninstall-Watchdog
        Log 'сессия закрыта' 'warn'
        if (-not $script:WindowDone) {
            Write-Host ''
            Say '  мост остановлен. причина - выше в этом окне (и в логе).' 'Yellow'
        }
        if ($mine) { try { $mutex.ReleaseMutex() } catch { } }
    }
    return 0
}

function Start-BridgeWindow {
    <# Открыть мост видимым окном. Процесс не привязан к родителю. #>
    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $self = Join-Path $HereDir 'bridge.ps1'
    & cmd.exe /c "start `"$BridgeName`" `"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$self`" run -BridgeDir `"$BridgeRoot`""
}

function Mode-Stop {
    $killed = Stop-BridgeProcesses
    $null = Uninstall-Watchdog
    if (Test-Path $SessionFile) { Remove-Item $SessionFile -Force -ErrorAction SilentlyContinue }
    Say ("  мост остановлен (процессов завершено: {0})" -f $killed) 'White'
    return 0
}

function Mode-Status {
    $cfg = Load-Config
    $procs = @(Get-BridgeProcesses)
    $watch = $null
    try { $watch = (Get-ScheduledTask -TaskName $WatchdogTag -ErrorAction Stop).State } catch { }
    $state = Get-SessionSource
    Say ''
    Say "  $BridgeName $BridgeVersion" 'White'
    Say ("  настроен     : {0}" -f $(if ($cfg) { 'да' } else { 'нет' }))
    Say ("  рабочая копия: {0}" -f (Get-RepoDirOf))
    Say ("  канал        : {0}" -f $(if (Get-SupabaseCfg) { 'Supabase' } else { 'GitHub' }))
    Say ("  сессия       : {0}" -f $(if ($state -and $state.last_seen) { "открыта (был жив $($state.last_seen))" } else { 'закрыта' }))
    Say ("  процессы     : {0}" -f $procs.Count)
    Say ("  сторож       : {0}" -f $(if ($watch) { [string]$watch } else { 'нет' }))
    Say ("  лог          : {0}" -f (Get-LogPath))
    Say ''
    return 0
}

function Mode-Ensure {
    <# Сторожевая проверка: поднять мост, если он упал. #>
    $cfg = Load-Config
    if (-not $cfg) { return 1 }
    if (@(Get-BridgeProcesses).Count -gt 0) { return 0 }
    Log 'сторож: мост не работает, поднимаю' 'warn'
    $ps = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $ps)) { $ps = 'powershell.exe' }
    $self = Join-Path $HereDir 'bridge.ps1'
    & cmd.exe /c "start `"$BridgeName`" `"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$self`" run -BridgeDir `"$BridgeRoot`""
    return 0
}

function Mode-Update {
    $u = Invoke-SelfUpdate @{}
    Say $u.output
    return $(if ($u.status -eq 'ok') { 0 } else { 1 })
}

function Mode-Plugins {
    Import-Plugins | Out-Null
    if ($script:Plugins.Count -eq 0) { Say '  проектов не найдено (каталог projects/)' 'Yellow'; return 0 }
    foreach ($p in $script:Plugins) {
        Say ("  {0,-12} {1}" -f $p.bridgeId, $p.manifest.name) 'White'
        Say ("               действия: {0}" -f (@($p.manifest.actions) -join ', ')) 'DarkGray'
        Say ("               каталог : {0}" -f (Get-PluginDir $p)) 'DarkGray'
    }
    return 0
}

function Sync-RepoFiles {
    param([string]$Target, [string]$Repo, [string]$Ref)
    $zip = Join-Path $env:TEMP 'bridge-src.zip'
    $tmp = Join-Path $env:TEMP 'bridge-src'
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

# ------------------------------------------------------------------- main ----
try {
    switch ($Mode) {
        'setup'    { exit (Mode-Setup) }
        'prepare'  { exit (Mode-Prepare) }
        'run'      { exit (Mode-Run) }
        'stop'     { exit (Mode-Stop) }
        'status'   { exit (Mode-Status) }
        'selftest' { exit (Mode-SelfTest) }
        'update'   { exit (Mode-Update) }
        'ensure'   { exit (Mode-Ensure) }
        'plugins'  { exit (Mode-Plugins) }
    }
} catch {
    Log ("НЕОЖИДАННАЯ ОШИБКА: {0}" -f $_.Exception.Message) 'error'
    Log ($_.ScriptStackTrace) 'error'
    Write-Host ''
    Say ("  ошибка: {0}" -f $_.Exception.Message) 'Red'
    if ($_.ScriptStackTrace) {
        foreach ($ln in @($_.ScriptStackTrace -split "`r?`n" | Select-Object -First 4)) { Say ("    " + $ln) 'DarkGray' }
    }
    Say ("  лог: {0}" -f (Get-LogPath)) 'DarkGray'
    if ($Mode -ne 'run' -and -not $script:Quiet) { Read-Host '  Enter - закрыть' }
    exit 1
}
