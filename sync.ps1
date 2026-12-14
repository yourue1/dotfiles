# One-command reconcile for the OpenCode config across machines.
# Does ALL of it in order: push this machine's drift -> pull the other machine's -> import
# into the live config (with backups). Idempotent: safe to run any time, on either machine.
# Usage:  .\sync.ps1 [-Message "..."]
[CmdletBinding()]
param(
    [string]$Message
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot

function Invoke-GitStep {
    param([string[]]$GitArgs, [switch]$AllowFail)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & git -C $repo @GitArgs 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    if ($code -ne 0 -and -not $AllowFail) {
        throw "git $($GitArgs -join ' ') failed:`n$($out | Out-String)"
    }
    return $out
}

Write-Host "== 1/3 push this machine's drift ==" -ForegroundColor Cyan
$syncOut = Join-Path $repo 'sync-out.ps1'
$soArgs = @{}
if ($Message) { $soArgs.Message = $Message }
& $syncOut @soArgs

Write-Host "== 2/3 pull the other machine ==" -ForegroundColor Cyan
$headBefore = (& git -C $repo rev-parse HEAD 2>$null)
$pullOut = Invoke-GitStep @('-C', $repo, 'pull')
if ($LASTEXITCODE -eq 0) { Write-Host ($pullOut | Where-Object { $_ -is [string] } | Select-Object -Last 1) }
$headAfter = (& git -C $repo rev-parse HEAD 2>$null)
if ($headBefore -eq $headAfter) {
    Write-Host '  already up to date'
}

Write-Host "== 3/3 import into live config ==" -ForegroundColor Cyan
# Config-reconcile semantics: sessions stay optional (pickup/handoff own them), and a
# missing/running opencode session import must never fail a config sync.
& (Join-Path $repo 'bootstrap.ps1') -SkipSession

Write-Host ''
Write-Host 'OpenCode config is now in sync across machines.' -ForegroundColor Green
