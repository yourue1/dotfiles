# Capture this machine's live OpenCode config into the repo and publish it.
# Usage:  .\sync-out.ps1 [-Message "..."] [-Check] [-NoPush] [-Prune]
#                        [-WithSession [-Session id] [-Sanitize]]
[CmdletBinding()]
param(
    [string]$Message,
    [string]$Session = $env:OPENCODE_SESSION_ID,
    [switch]$WithSession,
    [switch]$Sanitize,
    [switch]$Check,
    [switch]$Prune,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-common.ps1')

$repo = $PSScriptRoot
$live = $script:LiveDir

if (-not (Test-Path -LiteralPath $live)) {
    throw "live config not found: $live"
}

$liveFiles = Get-TrackedFiles $live
$repoFiles = Get-RepoPayloadFiles $repo

$changed = New-Object System.Collections.Generic.List[object]
$same = 0

foreach ($file in $liveFiles) {
    $target = Get-RepoPath $repo $file.Rel
    if (-not $target) { continue }
    if (Test-SameFile $file.Full $target) { $same++; continue }
    $changed.Add([pscustomobject]@{ Source = $file.Full; Target = $target; Rel = $file.Rel })
}

$stale = New-Object System.Collections.Generic.List[object]
foreach ($file in $repoFiles) {
    $liveTarget = Get-LivePath $live $file.RepoRel
    if (-not $liveTarget -or -not (Test-Path -LiteralPath $liveTarget)) {
        $stale.Add($file)
    }
}

$gitConfigSource = Join-Path $env:USERPROFILE '.gitconfig'
$gitConfigTarget = Join-Path $repo 'git\.gitconfig'
$gitConfigText = New-GitConfigText (Get-PortableGitConfigMap $gitConfigSource)
$gitConfigChanged = $false
if ($gitConfigText) {
    $current = if (Test-Path -LiteralPath $gitConfigTarget) { [IO.File]::ReadAllText($gitConfigTarget) } else { '' }
    $gitConfigChanged = ($current -ne $gitConfigText)
}

if ($Check) {
    Write-Host '== Drift (live -> repo) ==' -ForegroundColor Cyan
    foreach ($c in $changed) { Write-Host "  changed : $($c.Rel)" }
    foreach ($s in $stale) { Write-Host "  repo-only: $($s.RepoRel)  (deleted on this machine)" }
    if ($gitConfigChanged) { Write-Host '  changed : .gitconfig (portable keys)' }
    if ($changed.Count -eq 0 -and $stale.Count -eq 0 -and -not $gitConfigChanged) {
        Write-Host '  no drift - machines are in sync'
    }
    Write-Host "  unchanged: $same"
    return
}

Write-Host '== Config files ==' -ForegroundColor Cyan
foreach ($c in $changed) {
    $destDir = Split-Path -Parent $c.Target
    if ($destDir) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }
    Copy-Item -LiteralPath $c.Source -Destination $c.Target -Force
    Write-Host "  out $($c.Rel)"
}
if ($changed.Count -eq 0) { Write-Host '  no changes' }

if ($stale.Count -gt 0) {
    if ($Prune) {
        foreach ($s in $stale) {
            Remove-Item -LiteralPath $s.Full -Force
            Write-Host "  pruned $($s.RepoRel)"
        }
    }
    else {
        foreach ($s in $stale) { Write-Warning "  live missing for $($s.RepoRel) - use -Prune to delete it from the repo" }
    }
}

if ($gitConfigChanged) {
    Write-Host '== Git config ==' -ForegroundColor Cyan
    Write-Utf8NoBom -Path $gitConfigTarget -Text $gitConfigText
    Write-Host '  out .gitconfig (portable keys only)'
}

if ($WithSession) {
    Write-Host '== Session export ==' -ForegroundColor Cyan
    if (-not $Session) {
        Write-Warning '  no session id - pass -Session <id>, or use handoff.ps1 which picks the active/newest one'
    }
    elseif (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
        Write-Warning '  opencode not on PATH, session skipped'
    }
    else {
        $dir = Join-Path $repo 'sessions'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $out = Join-Path $dir "$Session.json"
        $cmdArgs = @('session', 'export', $Session)
        if ($Sanitize) { $cmdArgs += '--sanitize' }
        cmd /c "opencode $($cmdArgs -join ' ') > `"$out`""
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  out sessions/$Session.json ($('{0:N0}' -f ((Get-Item $out).Length / 1KB)) KB)"
        }
        else {
            Write-Warning '  export failed'
        }
    }
}

Write-Host '== Safety scan ==' -ForegroundColor Cyan
$svc = Join-Path $live 'service.json'
if (Test-Path -LiteralPath $svc) {
    $secret = (Get-Content -LiteralPath $svc -Raw | ConvertFrom-Json).password
    if ($secret) {
        Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue | ForEach-Object {
            $raw = [IO.File]::ReadAllText($_.FullName)
            if ($raw.Contains($secret)) {
                Write-Utf8NoBom -Path $_.FullName -Text $raw.Replace($secret, '[REDACTED:machine-service-password]')
                Write-Host "  scrubbed machine secret in $($_.Name)"
            }
        }
    }
}

& git -C $repo add -A 2>&1 | Out-Null
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$staged = (& git -C $repo diff --cached 2>&1 | Out-String)
$ErrorActionPreference = $oldEap
$tokenPattern = 'gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY'
if ($staged -match $tokenPattern) {
    Invoke-Git @('-C', $repo, 'reset') | Out-Null
    throw 'aborted: a credential-looking string is staged'
}
Write-Host '  no credentials staged'

if (-not $Message) { $Message = "sync: $(Get-Date -Format 'yyyy-MM-dd HH:mm') from $env:COMPUTERNAME" }

Write-Host '== Git ==' -ForegroundColor Cyan
Invoke-Git @('-C', $repo, 'status', '--short') | Out-Null
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$porcelain = (& git -C $repo status --porcelain 2>&1 | Out-String).Trim()
$ErrorActionPreference = $oldEap
if (-not $porcelain) {
    Write-Host '  nothing to commit'
    return
}

$code = Invoke-Git @('-C', $repo, 'commit', '-m', $Message)
if ($code -ne 0) { throw 'commit failed' }

if ($NoPush) {
    Write-Host '  committed locally (-NoPush)'
}
else {
    $code = Invoke-Git @('-C', $repo, 'push')
    if ($code -ne 0) { throw 'push failed' }
    Invoke-Git @('-C', $repo, 'status', '--short', '--branch') | Out-Null
}
