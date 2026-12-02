# One-command start-of-work pickup on this machine.
# Pulls the latest config, pulls (or first-time clones) the workspace, imports
# the newest exported session and resumes it; with -Resume the OpenCode TUI
# launches directly. Usage:  .\pickup.ps1 [-SkipGitConfig] [-Resume]
# Works from any directory:
#   & "$HOME\.config\opencode\pickup.ps1"
[CmdletBinding()]
param(
    [switch]$SkipGitConfig,
    [switch]$Resume
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-common.ps1')

$repo = $PSScriptRoot

Write-Host '== Pull ==' -ForegroundColor Cyan
$code = Invoke-Git @('-C', $repo, 'pull', '--ff-only')
if ($code -ne 0) { throw "git pull failed - resolve manually in $repo" }

$bootArgs = @{}
if ($SkipGitConfig) { $bootArgs['SkipGitConfig'] = $true }
& (Join-Path $repo 'bootstrap.ps1') @bootArgs

Sync-WorkspaceIn

$latest = Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1

if (-not $latest) {
    Write-Host ''
    Write-Host 'No session export in the repo yet.' -ForegroundColor Green
    if ($Resume) {
        $dir = if (Test-Path -LiteralPath $script:WorkspaceDir) { $script:WorkspaceDir } else { $env:USERPROFILE }
        Push-Location $dir
        try { & opencode } finally { Pop-Location }
    }
    else {
        Write-Host "Start fresh:  cd `"$script:WorkspaceDir`"; opencode"
    }
    return
}

$id = [IO.Path]::GetFileNameWithoutExtension($latest.Name)
$dir = Get-SessionImportDirectory $latest.FullName

if ($Resume) {
    Write-Host ''
    Write-Host "== Resume ==" -ForegroundColor Cyan
    Push-Location $dir
    try { & opencode -s $id } finally { Pop-Location }
}
else {
    Write-Host ''
    Write-Host 'Resume the conversation:' -ForegroundColor Green
    Write-Host "  cd `"$dir`""
    Write-Host "  opencode -s $id"
}
