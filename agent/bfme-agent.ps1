#Requires -Version 5.1
<#
.SYNOPSIS
    BFME map toolchain bridge agent.

.DESCRIPTION
    Runs on the operator's Windows PC. Polls this GitHub repository for command
    files dropped by the remote agent, executes them locally, and posts the
    output back through the GitHub Contents API on a dedicated `agent-results`
    branch (so result commits never mix with source branches).

    Default mode is dry-run: commands are acknowledged but not executed.
    Real execution requires -AllowExecution.

.PARAMETER Repo
    owner/name of the repository used as the transport.

.PARAMETER Token
    GitHub token. Defaults to env BFME_GITHUB_TOKEN. Recommended: fine-grained
    PAT, this repo only, Contents: Read and write.

.PARAMETER CmdDir
    Folder in the repo where command files are dropped (default: agent/cmd).

.PARAMETER ResultBranch
    Branch used to publish results (default: agent-results).

.PARAMETER PollSeconds
    Poll interval, minimum 30 (GitHub CDN caching makes shorter polling useless).

.PARAMETER BridgeKey
    Optional passphrase. When set, only command files whose HMAC-SHA256 matches
    are executed; everything else is ignored and reported as rejected.

.EXAMPLE
    $env:BFME_GITHUB_TOKEN = 'github_pat_...'   # not stored, session only
    .\bfme-agent.ps1 -Repo Creative36711/bfme-mod -Once
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Creative36711/bfme-mod',
    [string]$Token = $env:BFME_GITHUB_TOKEN,
    [string]$CmdDir = 'agent/cmd',
    [string]$ResultBranch = 'agent-results',
    [string]$WorkDir = "$env:USERPROFILE\bfme-agent",
    [int]$PollSeconds = 30,
    [string]$BridgeKey = $env:BFME_BRIDGE_KEY,
    [switch]$AllowExecution,
    [switch]$Once,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$script:ApiRoot = 'https://api.github.com'
$script:MaxInlineBytes = 60000
$script:MaxOutputChars = 18000

# ----------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------
function Write-Log {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ssZ'), $Message
    Write-Host $line
    try {
        $logDir = Join-Path $WorkDir 'logs'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        Add-Content -Path (Join-Path $logDir 'agent.log') -Value $line
    } catch { }
}

function Invoke-GitHub {
    param(
        [string]$Method = 'GET',
        [string]$Path,
        $Body
    )
    if (-not $script:Token) { throw 'No GitHub token. Set $env:BFME_GITHUB_TOKEN or pass -Token.' }
    $headers = @{
        Authorization          = "Bearer $script:Token"
        Accept                 = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
        'User-Agent'           = 'bfme-agent'
    }
    $uri = "$($script:ApiRoot)/repos/$Repo/$Path"
    $params = @{
        Method      = $Method
        Uri         = $uri
        Headers     = $headers
        ErrorAction = 'Stop'
    }
    if ($null -ne $Body) {
        $params.Body = ($Body | ConvertTo-Json -Depth 8 -Compress)
        $params.ContentType = 'application/json; charset=utf-8'
    }
    Invoke-RestMethod @params
}

function Get-FileSha {
    param([string]$Path, [string]$Ref)
    try {
        $r = Invoke-GitHub -Path "contents/$Path`?ref=$Ref"
        if ($r -is [array]) { return $null }
        return $r.sha
    } catch {
        return $null
    }
}

function Publish-File {
    param(
        [string]$Path,
        [string]$Content,
        [string]$Message,
        [string]$Branch
    )
    $sha = Get-FileSha -Path $Path -Ref $Branch
    $body = @{
        message = $Message
        content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Content))
        branch  = $Branch
    }
    if ($sha) { $body.sha = $sha }
    try {
        Invoke-GitHub -Method PUT -Path "contents/$Path" -Body $body | Out-Null
        return $true
    } catch {
        Write-Log "publish failed for $Path : $($_.Exception.Message)"
        return $false
    }
}

function Get-HmacSha256 {
    param([string]$Text, [string]$Key)
    $hmac = [System.Security.Cryptography.HMACSHA256]::new([Text.Encoding]::UTF8.GetBytes($Key))
    try {
        $bytes = $hmac.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))
    } finally { $hmac.Dispose() }
    ($bytes | ForEach-Object { $_.ToString('x2') }) -join ''
}

# ----------------------------------------------------------------------------
# command execution
# ----------------------------------------------------------------------------
function Invoke-CommandStep {
    param($Step)

    switch ($Step.action) {
        'ps' {
            $out = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Step.code 2>&1 | Out-String
            return @{ exit_code = $LASTEXITCODE; output = $out }
        }
        'pwsh' {
            $out = & pwsh -NoProfile -NonInteractive -Command $Step.code 2>&1 | Out-String
            return @{ exit_code = $LASTEXITCODE; output = $out }
        }
        'python' {
            $tmp = Join-Path $WorkDir '.tmp-script.py'
            if (-not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }
            Set-Content -Path $tmp -Value $Step.code -Encoding UTF8
            $out = & python $tmp 2>&1 | Out-String
            return @{ exit_code = $LASTEXITCODE; output = $out }
        }
        'download' {
            # { action: 'download', url: 'https://...', path: 'D:\...\file.zip' }
            if (-not $Step.url -or -not $Step.path) { throw 'download requires url and path' }
            $dir = Split-Path -Parent $Step.path
            if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            Invoke-WebRequest -Uri $Step.url -OutFile $Step.path -UseBasicParsing
            $size = (Get-Item $Step.path).Length
            return @{ exit_code = 0; output = "downloaded $($Step.url) -> $($Step.path) ($size bytes)" }
        }
        default { throw "unsupported action '$($Step.action)'" }
    }
}

function Invoke-CommandFile {
    param([string]$Name, [string]$Raw)

    $result = [ordered]@{
        kind          = 'bfme-agent-result'
        id            = $Name
        received_utc  = (Get-Date).ToUniversalTime().ToString('o')
        host          = $env:COMPUTERNAME
        user          = $env:USERNAME
        mode          = $(if ($AllowExecution) { 'execute' } else { 'dry-run' })
        status        = 'ok'
        steps         = @()
    }

    try {
        $doc = $Raw | ConvertFrom-Json
    } catch {
        $result.status = 'rejected'
        $result.error = "invalid JSON: $($_.Exception.Message)"
        return $result
    }

    if ($BridgeKey) {
        $expected = Get-HmacSha256 -Text $Raw -Key $BridgeKey
        if (-not $doc.hmac -or $doc.hmac -ne $expected) {
            $result.status = 'rejected'
            $result.error = 'hmac mismatch'
            return $result
        }
    }

    $steps = @($doc.steps)
    if ($steps.Count -eq 0) {
        $result.status = 'rejected'
        $result.error = 'no steps'
        return $result
    }

    foreach ($step in $steps) {
        if (-not $AllowExecution) {
            $result.steps += [ordered]@{
                action = $step.action
                exit_code = $null
                output = '[dry-run] not executed'
            }
            continue
        }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try {
            $r = Invoke-CommandStep -Step $step
            $sw.Stop()
            $text = [string]$r.output
            if ($text.Length -gt $script:MaxOutputChars) {
                $text = $text.Substring(0, $script:MaxOutputChars) + "`n...[truncated]"
            }
            $result.steps += [ordered]@{
                action    = $step.action
                exit_code = $r.exit_code
                ms        = $sw.ElapsedMilliseconds
                output    = $text
            }
        } catch {
            $sw.Stop()
            $result.steps += [ordered]@{
                action    = $step.action
                exit_code = -1
                ms        = $sw.ElapsedMilliseconds
                output    = "ERROR: $($_.Exception.Message)"
            }
            $result.status = 'error'
        }
    }
    return $result
}

function Invoke-PollOnce {
    $files = @()
    try {
        $files = Invoke-GitHub -Path "contents/$CmdDir"
    } catch {
        Write-Log "cannot list $CmdDir : $($_.Exception.Message)"
        return
    }
    if ($files -isnot [array]) { return }

    $seenPath = Join-Path $WorkDir 'seen.json'
    $seen = @{}
    if (Test-Path $seenPath) {
        try {
            (Get-Content $seenPath -Raw | ConvertFrom-Json).PSObject.Properties |
                ForEach-Object { $seen[$_.Name] = $true }
        } catch { }
    }

    $pending = $files | Where-Object { $_.name -like '*.json' -and $_.name -ne 'README.md' -and -not $seen[$_.name] }
    if (-not $pending) { return }

    foreach ($f in $pending) {
        Write-Log "command found: $($f.name)"
        try {
            $raw = (Invoke-WebRequest -Uri $f.download_url -UseBasicParsing).Content
        } catch {
            $raw = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($f.content -replace '\s', '')))
        }
        $result = Invoke-CommandFile -Name $f.name -Raw $raw
        $stem = [IO.Path]::GetFileNameWithoutExtension($f.name)
        $outPath = "agent/results/$stem.result.json"
        $json = $result | ConvertTo-Json -Depth 8
        $ok = Publish-File -Path $outPath -Content $json -Message "agent: result for $($f.name)" -Branch $ResultBranch
        if ($ok) {
            $seen[$f.name] = $true
            Write-Log "result published: $outPath"
        }
    }

    if (-not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }
    ($seen | ConvertTo-Json) | Set-Content -Path $seenPath -Encoding UTF8
}

# ----------------------------------------------------------------------------
# self test
# ----------------------------------------------------------------------------
function Invoke-SelfTest {
    Write-Host ''
    Write-Host '=== bfme-agent self test ===' -ForegroundColor Cyan
    Write-Host ("powershell : {0}" -f $PSVersionTable.PSVersion)
    Write-Host ("pwsh 7     : {0}" -f $(if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'yes' } else { 'no' }))
    Write-Host ("python     : {0}" -f $(try { (& python --version 2>&1) } catch { 'no' }))
    Write-Host ("git        : {0}" -f $(try { (& git --version 2>&1) } catch { 'no' }))
    Write-Host ("token      : {0}" -f $(if ($Token) { 'set' } else { 'MISSING' }))
    Write-Host ''

    if (-not $Token) { Write-Host 'FAIL: no token' -ForegroundColor Red; return $false }

    try {
        $me = Invoke-GitHub -Path '../user'
    } catch {
        # '../user' is not a repo path; probe the repo instead
    }
    try {
        $repo = Invoke-GitHub -Path ''
        Write-Host ("repo access: OK ({0}, default {1})" -f $repo.full_name, $repo.default_branch) -ForegroundColor Green
    } catch {
        Write-Host ("repo access: FAIL - {0}" -f $_.Exception.Message) -ForegroundColor Red
        return $false
    }

    $payload = "bfme-bridge-selftest $([guid]::NewGuid().ToString('N'))"
    $ok = Publish-File -Path 'agent/results/selftest.json' -Content (@{
        kind = 'bfme-agent-selftest'
        stamp = (Get-Date).ToUniversalTime().ToString('o')
        host = $env:COMPUTERNAME
        payload = $payload
    } | ConvertTo-Json) -Message 'agent: selftest' -Branch $ResultBranch

    if ($ok) {
        Write-Host ("write access: OK (branch {0})" -f $ResultBranch) -ForegroundColor Green
        Write-Host ("payload     : {0}" -f $payload)
        return $true
    }
    Write-Host 'write access: FAIL' -ForegroundColor Red
    return $false
}

# ----------------------------------------------------------------------------
# main
# ----------------------------------------------------------------------------
Write-Host ''
Write-Host '  __ __ __                     _                    ' -ForegroundColor DarkCyan
Write-Host ' |  |  |  |___ ___    ___ ___ _| |_ ___ ___ ___     ' -ForegroundColor DarkCyan
Write-Host ' |_   _|  | . | . |  | . | -_| . |   | -_| . |      ' -ForegroundColor DarkCyan
Write-Host '   |_| |_|___|___|  |___|___|___|_|_|___|_  |      ' -ForegroundColor DarkCyan
Write-Host ''
Write-Log "agent start: repo=$Repo cmd=$CmdDir results=$ResultBranch mode=$(if ($AllowExecution) { 'EXECUTE' } else { 'DRY-RUN' })"

if ($SelfTest) {
    $ok = Invoke-SelfTest
    if (-not $Once) { Write-Host '' }
    if (-not $Once) { return }
    if (-not $ok) { return }
}

if (-not $AllowExecution) {
    Write-Host 'DRY-RUN mode: commands are acknowledged but NOT executed.' -ForegroundColor Yellow
    Write-Host 'Add -AllowExecution when you are ready for real execution.' -ForegroundColor Yellow
    Write-Host ''
}

do {
    try {
        Invoke-PollOnce
    } catch {
        Write-Log "poll error: $($_.Exception.Message)"
    }
    if ($Once) { break }
    Start-Sleep -Seconds ([Math]::Max(30, $PollSeconds))
} while ($true)

Write-Log 'agent stop'
