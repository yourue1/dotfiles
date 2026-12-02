# Restore this machine's OpenCode + Git environment from this repo.
# Usage:  .\bootstrap.ps1 [-SkipGitConfig] [-SkipSession]
[CmdletBinding()]
param(
    [switch]$SkipGitConfig,
    [switch]$SkipSession
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$homeDir = $env:USERPROFILE
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$copied = New-Object System.Collections.Generic.List[string]

function Backup-IfExists([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        $bak = "$Path.bak-$stamp"
        Copy-Item -LiteralPath $Path -Destination $bak -Recurse -Force
        Write-Host "    backup -> $(Split-Path -Leaf $bak)"
    }
}

Write-Host '== OpenCode config ==' -ForegroundColor Cyan
$cfgDir = Join-Path $homeDir '.config\opencode'
$agentsDir = Join-Path $cfgDir 'agents'
New-Item -ItemType Directory -Force -Path $agentsDir | Out-Null

foreach ($name in @('AGENTS.md', 'opencode.json')) {
    $src = Join-Path $repo "opencode\$name"
    if (-not (Test-Path -LiteralPath $src)) { Write-Warning "missing source: $src"; continue }
    $dst = Join-Path $cfgDir $name
    Backup-IfExists $dst
    Copy-Item -LiteralPath $src -Destination $dst -Force
    Write-Host "  ok $name"
    $copied.Add($dst)
}

$agentFiles = Get-ChildItem -LiteralPath (Join-Path $repo 'opencode\agents') -Filter *.md -File -ErrorAction SilentlyContinue
foreach ($f in $agentFiles) {
    $dst = Join-Path $agentsDir $f.Name
    Backup-IfExists $dst
    Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
    Write-Host "  ok agents/$($f.Name)"
    $copied.Add($dst)
}

if (-not $SkipGitConfig) {
    Write-Host '== Git config ==' -ForegroundColor Cyan
    $gc = Join-Path $repo 'git\.gitconfig'
    if (Test-Path -LiteralPath $gc) {
        $dst = Join-Path $homeDir '.gitconfig'
        Backup-IfExists $dst
        Copy-Item -LiteralPath $gc -Destination $dst -Force
        Write-Host '  ok .gitconfig'
        $copied.Add($dst)
    }
    else {
        Write-Warning "missing source: $gc"
    }
}

$sessionId = $null
if (-not $SkipSession) {
    Write-Host '== Sessions ==' -ForegroundColor Cyan
    $latest = Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1

    if (-not $latest) {
        Write-Host '  no session file in repo, skipped'
    }
    elseif (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
        Write-Warning '  opencode is not on PATH - install it, then run: opencode session import <file>'
        Write-Host "  pending file: $($latest.FullName)"
    }
    else {
        & opencode session import $latest.FullName
        if ($LASTEXITCODE -eq 0) {
            $sessionId = [IO.Path]::GetFileNameWithoutExtension($latest.Name)
            Write-Host "  ok imported $($latest.Name) ($('{0:N0}' -f ($latest.Length / 1KB)) KB)"
        }
        else {
            Write-Warning "  import failed (exit $LASTEXITCODE) for $($latest.FullName)"
        }
    }
}

Write-Host ''
Write-Host '== Done ==' -ForegroundColor Green
Write-Host "files restored: $($copied.Count)"
Write-Host ''
Write-Host 'Next steps:'
Write-Host '  1) opencode auth login            # keys are NOT in this repo'
if ($sessionId) {
    Write-Host "  2) opencode -s $sessionId"
}
else {
    Write-Host '  2) opencode'
}
Write-Host '  3) verify: opencode models'
