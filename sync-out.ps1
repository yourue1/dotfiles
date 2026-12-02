# Push current OpenCode config + session back into this repo.
# Usage:  .\sync-out.ps1 [-Message "..." ] [-Session ses_xxx] [-NoPush]
[CmdletBinding()]
param(
    [string]$Message,
    [string]$Session = $env:OPENCODE_SESSION_ID,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$homeDir = $env:USERPROFILE
$cfgDir = Join-Path $homeDir '.config\opencode'

function Sync-File([string]$src, [string]$dstDir) {
    if (-not (Test-Path -LiteralPath $src)) { Write-Warning "missing: $src"; return }
    New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
    Copy-Item -LiteralPath $src -Destination $dstDir -Force
    Write-Host "  out $([IO.Path]::GetFileName($src))"
}

Write-Host '== Collecting config ==' -ForegroundColor Cyan
Sync-File (Join-Path $cfgDir 'AGENTS.md') (Join-Path $repo 'opencode')
Sync-File (Join-Path $cfgDir 'opencode.json') (Join-Path $repo 'opencode')
Get-ChildItem -LiteralPath (Join-Path $cfgDir 'agents') -Filter *.md -File -ErrorAction SilentlyContinue |
    ForEach-Object { Sync-File $_.FullName (Join-Path $repo 'opencode\agents') }
Sync-File (Join-Path $homeDir '.gitconfig') (Join-Path $repo 'git')

if ($Session) {
    Write-Host '== Exporting session ==' -ForegroundColor Cyan
    if (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
        Write-Warning '  opencode not on PATH, session skipped'
    }
    else {
        New-Item -ItemType Directory -Force -Path (Join-Path $repo 'sessions') | Out-Null
        $out = Join-Path $repo "sessions\$Session.json"
        # cmd redirection keeps opencode's raw UTF-8 output
        cmd /c "opencode session export $Session > `"$out`""
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  out sessions/$Session.json ($('{0:N0}' -f ((Get-Item $out).Length / 1KB)) KB)"
        }
        else {
            Write-Warning "  export failed (exit $LASTEXITCODE)"
        }
    }
}

# Scrub this machine's opencode service secret if it leaked into a transcript,
# and refuse to commit real-looking tokens.
Write-Host '== Safety scan ==' -ForegroundColor Cyan
$svc = Join-Path $cfgDir 'service.json'
if (Test-Path -LiteralPath $svc) {
    $secret = (Get-Content -LiteralPath $svc -Raw | ConvertFrom-Json).password
    if ($secret) {
        Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue | ForEach-Object {
            $raw = [IO.File]::ReadAllText($_.FullName)
            if ($raw.Contains($secret)) {
                $scrubbed = $raw.Replace($secret, '[REDACTED:machine-service-password]')
                [IO.File]::WriteAllText($_.FullName, $scrubbed, (New-Object System.Text.UTF8Encoding($false)))
                Write-Host "  scrubbed machine secret in $($_.Name)"
            }
        }
    }
}
$tokenHit = Select-String -Path (Join-Path $repo 'sessions\*.json') -Pattern 'gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|BEGIN [A-Z ]*PRIVATE KEY' -AllMatches -ErrorAction SilentlyContinue
if ($tokenHit) {
    Write-Warning 'possible credentials found in session exports - not committing'
    $tokenHit | ForEach-Object { Write-Warning "  $($_.Filename):$($_.LineNumber)" }
    throw 'aborted: credential pattern detected'
}

if (-not $Message) { $Message = "sync: $(Get-Date -Format 'yyyy-MM-dd HH:mm')" }

Write-Host '== Git ==' -ForegroundColor Cyan
& git -C $repo add -A
& git -C $repo status --short
$dirty = (& git -C $repo status --porcelain) -ne ''
if (-not $dirty) {
    Write-Host '  nothing to commit'
    return
}
& git -C $repo commit -m $Message
if ($LASTEXITCODE -ne 0) { throw 'commit failed' }

if ($NoPush) {
    Write-Host '  committed locally (-NoPush)'
}
else {
    & git -C $repo push
    if ($LASTEXITCODE -ne 0) { throw 'push failed' }
    & git -C $repo status --short --branch
}
