# One-command start-of-work pickup on this machine.
# Pulls the latest sync, applies config, imports the newest exported session
# and shows how to resume it (or resumes directly with -Resume).
# Usage:  .\pickup.ps1 [-SkipGitConfig] [-Resume]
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

$latest = Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1

if ($latest) {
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
}
else {
    Write-Host ''
    Write-Host 'No session export in the repo yet - just run: opencode' -ForegroundColor Green
}
