# Apply this repo to the live OpenCode config on this machine.
# Usage:  .\bootstrap.ps1 [-SkipGitConfig] [-SkipSession]
[CmdletBinding()]
param(
    [switch]$SkipGitConfig,
    [switch]$SkipSession
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-common.ps1')

$repo = $PSScriptRoot
$live = $script:LiveDir
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$copied = 0
$unchanged = 0

Write-Host '== Config files ==' -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $live | Out-Null

foreach ($file in Get-RepoPayloadFiles $repo) {
    $target = Get-LivePath $live $file.RepoRel
    if (-not $target) { continue }

    if (Test-SameFile $file.Full $target) {
        $unchanged++
        continue
    }

    Copy-WithBackup -Source $file.Full -Destination $target -Stamp $stamp
    Write-Host "  ok $($file.RepoRel) -> $([IO.Path]::GetFileName($target))"
    $copied++
}
Write-Host "  copied $copied, unchanged $unchanged"

if (-not $SkipGitConfig) {
    Write-Host '== Git config ==' -ForegroundColor Cyan
    $tracked = Join-Path $repo 'git\.gitconfig'
    if (Test-Path -LiteralPath $tracked) {
        $homeConfig = Join-Path $env:USERPROFILE '.gitconfig'
        $trackedMap = Get-GitConfigMap $tracked
        $homeMap = Get-GitConfigMap $homeConfig
        $pending = @($trackedMap.Keys | Where-Object {
            -not $homeMap.ContainsKey($_) -or $homeMap[$_] -ne $trackedMap[$_]
        })

        if ($pending.Count -eq 0) {
            Write-Host '  already in sync'
        }
        else {
            if (Test-Path -LiteralPath $homeConfig) {
                $bak = "$homeConfig.bak-$stamp"
                Copy-Item -LiteralPath $homeConfig -Destination $bak -Force
                Write-Host "  backup -> $(Split-Path -Leaf $bak)"
            }
            Merge-GitConfig -TrackedFile $tracked
            Write-Host "  merged: $($pending -join ', ')"
        }
    }
    else {
        Write-Warning "  missing $tracked"
    }

    # Editor is per-machine: only fill it in when this machine has none.
    $editor = & git config --global --get core.editor
    if (-not $editor) {
        if (Get-Command code -ErrorAction SilentlyContinue) {
            & git config --global core.editor 'code --wait'
            Write-Host '  set core.editor = code --wait'
        }
        else {
            Write-Host '  core.editor left unset (no VS Code on PATH)'
        }
    }
}

Write-Host '== OpenCode CLI ==' -ForegroundColor Cyan
Ensure-OpencodeCli

Write-Host '== Desktop shortcuts ==' -ForegroundColor Cyan
$desktop = [Environment]::GetFolderPath('Desktop')
foreach ($name in @('handoff.bat', 'pickup.bat', 'sync-opencode.bat')) {
    $src = Join-Path $repo $name
    if (-not (Test-Path -LiteralPath $src)) { continue }
    $dst = Join-Path $desktop $name
    if (Test-SameFile $src $dst) {
        Write-Host "  ok $name (already current)"
    }
    else {
        Copy-Item -LiteralPath $src -Destination $dst -Force
        Write-Host "  ok $name -> $desktop"
    }
}

$sessionId = $null
$importDir = $null
if (-not $SkipSession) {
    Write-Host '== Session ==' -ForegroundColor Cyan
    $latest = Get-ChildItem -LiteralPath (Join-Path $repo 'sessions') -Filter *.json -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1

    if (-not $latest) {
        Write-Host '  no session export in repo'
    }
    elseif (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
        Write-Warning "  opencode is not on PATH - import later: opencode session import `"$($latest.FullName)`""
    }
    else {
        $importDir = Get-SessionImportDirectory $latest.FullName
        # EAP must be Continue around native stderr: 2>&1 otherwise turns "Session already
        # exists" into a terminating error before the graceful $LASTEXITCODE branch below.
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $out = & opencode session import $latest.FullName --directory $importDir 2>&1
        $code = $LASTEXITCODE
        $ErrorActionPreference = $oldEap
        if ($code -eq 0) {
            $sessionId = [IO.Path]::GetFileNameWithoutExtension($latest.Name)
            Write-Host "  imported $($latest.Name) -> $importDir"
        }
        else {
            Write-Warning "  import skipped: $out"
        }
    }
}

Write-Host ''
Write-Host '== Done ==' -ForegroundColor Green
Write-Host "files copied: $copied (unchanged: $unchanged)"
Write-Host ''
Write-Host 'Next steps:'
Write-Host '  1) opencode auth login        # tokens are never in this repo'
if ($sessionId) {
    Write-Host "  2) cd `"$importDir`""
    Write-Host "     opencode -s $sessionId"
}
else {
    Write-Host '  2) opencode'
}
Write-Host '  3) opencode models            # confirm the provider is wired up'
