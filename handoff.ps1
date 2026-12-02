# One-command end-of-work handoff to the other machine.
# Exports the active (or newest) session, syncs config, commits and pushes.
# Usage:  .\handoff.ps1 [-Session <id>] [-Sanitize] [-NoPush] [-Message "..."]
# Works from any directory:
#   & "$HOME\.config\opencode\handoff.ps1"
[CmdletBinding()]
param(
    [string]$Session,
    [string]$Message,
    [switch]$Sanitize,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-common.ps1')

Ensure-OpencodeCli

if (-not $Session) { $Session = $env:OPENCODE_SESSION_ID }

if (-not $Session) {
    # Not run from inside an opencode session: fall back to the newest one.
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $raw = (& opencode api get /api/session 2>$null) -join "`n"
    }
    finally {
        $ErrorActionPreference = $old
    }
    try {
        $newest = ($raw | ConvertFrom-Json).data |
            Sort-Object { $_.time.updated } -Descending |
            Select-Object -First 1
        if ($newest) { $Session = $newest.id }
    }
    catch { }
}

if (-not $Session) {
    throw 'no session found - start opencode first, or pass -Session <id>'
}

Write-Host "handoff session: $Session" -ForegroundColor Cyan

$syncArgs = @{ WithSession = $true; Session = $Session }
if ($Sanitize) { $syncArgs['Sanitize'] = $true }
if ($NoPush)   { $syncArgs['NoPush'] = $true }
if ($Message)  { $syncArgs['Message'] = $Message }

& (Join-Path $PSScriptRoot 'sync-out.ps1') @syncArgs

Write-Host '== Workspace ==' -ForegroundColor Cyan
Sync-WorkspaceOut

Write-Host ''
Write-Host 'Handoff done - the other machine can now run pickup.' -ForegroundColor Green
