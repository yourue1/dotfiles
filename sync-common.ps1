# Shared item map + helpers for bootstrap.ps1 and sync-out.ps1.
# The repo is the source of truth; the live config is ~/.config/opencode.
# Every entry maps a live path (relative to the config dir) to the repo path.

$ErrorActionPreference = 'Stop'

$script:LiveDir = Join-Path $env:USERPROFILE '.config\opencode'

# live path -> repo path. Keep this table in one place so pull and push can
# never disagree about what "the environment" is.
$script:SyncItems = @(
    @{ Live = 'AGENTS.md';      Repo = 'opencode/AGENTS.md';      Kind = 'file' }
    @{ Live = 'opencode.json';  Repo = 'opencode/opencode.json';  Kind = 'file' }
    @{ Live = 'opencode.jsonc'; Repo = 'opencode/opencode.jsonc'; Kind = 'file' }
    @{ Live = 'cli.json';       Repo = 'opencode/cli.json';       Kind = 'file' }
    @{ Live = 'agents';         Repo = 'opencode/agents';         Kind = 'dir'  }
    @{ Live = 'commands';       Repo = 'opencode/commands';       Kind = 'dir'  }
    @{ Live = 'skills';         Repo = 'opencode/skills';         Kind = 'dir'  }
    @{ Live = 'plugins';        Repo = 'opencode/plugins';        Kind = 'dir'  }
    @{ Live = 'themes';         Repo = 'opencode/themes';         Kind = 'dir'  }
    @{ Live = 'plugin';         Repo = 'opencode/plugin';         Kind = 'dir'  }
)

# Never sync dependencies or VCS internals out of a directory item.
$script:ExcludedDirPattern = '[\\/](node_modules|\.git|__pycache__|\.venv|\.cache)([\\/]|$)'

function Test-ExcludedPath {
    param([string]$Path)
    return ($Path -match $script:ExcludedDirPattern)
}

function ConvertTo-SlashPath {
    param([string]$Path)
    return ($Path -replace '\\', '/')
}

function Get-RelativePath {
    param([string]$Root, [string]$Full)
    $rel = $Full.Substring($Root.Length).TrimStart('\', '/')
    return (ConvertTo-SlashPath $rel)
}

# Enumerate every file under $Root that belongs to a mapped item.
# Returns objects with Rel (slash path, e.g. 'agents/planner.md') and Full.
function Get-TrackedFiles {
    param([string]$Root)

    $result = New-Object System.Collections.Generic.List[object]
    foreach ($item in $script:SyncItems) {
        $path = Join-Path $Root $item.Live
        if (-not (Test-Path -LiteralPath $path)) { continue }

        if ($item.Kind -eq 'file') {
            $result.Add([pscustomobject]@{ Rel = $item.Live; Full = (Resolve-Path -LiteralPath $path).Path })
            continue
        }

        $base = (Resolve-Path -LiteralPath $path).Path
        Get-ChildItem -LiteralPath $base -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object { -not (Test-ExcludedPath $_.FullName) } |
            ForEach-Object {
                $result.Add([pscustomobject]@{ Rel = (Get-RelativePath $Root $_.FullName); Full = $_.FullName })
            }
    }
    return $result
}

# Map a live-relative path to its destination inside the repo.
function Get-RepoPath {
    param([string]$RepoRoot, [string]$Rel)

    foreach ($item in $script:SyncItems) {
        if ($Rel -eq $item.Live) {
            return (Join-Path $RepoRoot (ConvertTo-SlashPath $item.Repo))
        }
        if ($Rel.StartsWith($item.Live + '/')) {
            $mapped = $item.Repo + $Rel.Substring($item.Live.Length)
            return (Join-Path $RepoRoot (ConvertTo-SlashPath $mapped))
        }
    }
    return $null
}

# Map a repo-relative path back to its live destination.
function Get-LivePath {
    param([string]$LiveRoot, [string]$RepoRel)

    foreach ($item in $script:SyncItems) {
        if ($RepoRel -eq $item.Repo) {
            return (Join-Path $LiveRoot (ConvertTo-SlashPath $item.Live))
        }
        if ($RepoRel.StartsWith($item.Repo + '/')) {
            $mapped = $item.Live + $RepoRel.Substring($item.Repo.Length)
            return (Join-Path $LiveRoot (ConvertTo-SlashPath $mapped))
        }
    }
    return $null
}

function Test-SameFile {
    param([string]$Left, [string]$Right)
    if (-not (Test-Path -LiteralPath $Left)) { return $false }
    if (-not (Test-Path -LiteralPath $Right)) { return $false }
    return ((Get-FileHash -LiteralPath $Left -Algorithm SHA256).Hash -eq
            (Get-FileHash -LiteralPath $Right -Algorithm SHA256).Hash)
}

function Copy-WithBackup {
    param(
        [string]$Source,
        [string]$Destination,
        [string]$Stamp
    )

    $destDir = Split-Path -Parent $Destination
    if ($destDir) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }

    if (Test-Path -LiteralPath $Destination) {
        $bak = "$Destination.bak-$Stamp"
        Copy-Item -LiteralPath $Destination -Destination $bak -Force
    }
    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

# Enumerate the payload tracked inside the repo (paths like
# 'opencode/agents/planner.md') and return RepoRel + Full.
function Get-RepoPayloadFiles {
    param([string]$RepoRoot)

    $result = New-Object System.Collections.Generic.List[object]
    foreach ($item in $script:SyncItems) {
        $path = Join-Path $RepoRoot (ConvertTo-SlashPath $item.Repo)
        if (-not (Test-Path -LiteralPath $path)) { continue }

        if ($item.Kind -eq 'file') {
            $result.Add([pscustomobject]@{ RepoRel = $item.Repo; Full = (Resolve-Path -LiteralPath $path).Path })
            continue
        }

        $base = (Resolve-Path -LiteralPath $path).Path
        Get-ChildItem -LiteralPath $base -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object { -not (Test-ExcludedPath $_.FullName) } |
            ForEach-Object {
                $rel = ConvertTo-SlashPath $_.FullName.Substring($base.Length).TrimStart('\', '/')
                $result.Add([pscustomobject]@{ RepoRel = "$($item.Repo)/$rel"; Full = $_.FullName })
            }
    }
    return $result
}

# Make `opencode` resolvable when only the desktop app is installed.
function Ensure-OpencodeCli {
    if (Get-Command opencode -ErrorAction SilentlyContinue) { return }

    $bin = Join-Path $env:LOCALAPPDATA 'opencode\bin'
    $shim = Join-Path $bin 'opencode.cmd'

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\resources\opencode-cli.exe'),
        'C:\Tools\OpenCode\opencode.exe'
    )
    $exe = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

    if ($exe) {
        $expected = '@echo off' + "`r`n" + '"' + $exe + '" %*'
        if (-not (Test-Path -LiteralPath $shim) -or ([IO.File]::ReadAllText($shim) -ne $expected + "`r`n")) {
            New-Item -ItemType Directory -Force -Path $bin | Out-Null
            Set-Content -LiteralPath $shim -Value $expected -Encoding ascii
            Write-Host "  created CLI shim: $shim"
        }
        else {
            Write-Host '  CLI shim already present'
        }
    }
    elseif (Test-Path -LiteralPath $shim) {
        Write-Host '  CLI shim already present'
    }
    else {
        Write-Warning '  opencode CLI not found - install it, then rerun with the CLI on PATH'
        return
    }

    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($userPath -notlike "*$bin*") {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $bin), 'User')
        Write-Host "  added $bin to user PATH"
    }
    $env:PATH = "$bin;$env:PATH"
}

# Raw key/value map from any git config file (lower-cased keys).
function Get-GitConfigMap {
    param([string]$File)

    $map = @{}
    if (-not (Test-Path -LiteralPath $File)) { return $map }

    $lines = & git config --file $File --list
    if ($LASTEXITCODE -ne 0) { return $map }

    foreach ($line in $lines) {
        if ($line -notmatch '=') { continue }
        $k, $v = $line -split '=', 2
        $map[$k.ToLowerInvariant()] = $v
    }
    return $map
}

# Portable git keys from any config file: drops values that belong to one
# machine (editor, credential helpers, proxies, ssh, signing).
function Get-PortableGitConfigMap {
    param([string]$File)

    $map = @{}
    foreach ($entry in (Get-GitConfigMap $File).GetEnumerator()) {
        $key = $entry.Key
        if ($key -match '^(core\.editor|core\.excludesfile|credential\.|http\.|url\.|gpg\.|difftool\.|mergetool\.)') { continue }
        $map[$key] = $entry.Value
    }
    return $map
}

# Render the portable keys to canonical git-config text (stable order, so two
# machines produce byte-identical files).
function New-GitConfigText {
    param([hashtable]$Map)

    if (-not $Map -or $Map.Count -eq 0) { return $null }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('opencode-gitconfig-' + [guid]::NewGuid().ToString('N'))
    try {
        foreach ($key in ($Map.Keys | Sort-Object)) {
            & git config --file $tmp $key $Map[$key]
            if ($LASTEXITCODE -ne 0) { throw "git config failed for $key" }
        }
        return ([IO.File]::ReadAllText($tmp))
    }
    finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Write-Utf8NoBom {
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

# Run git without tripping over PowerShell 5.1 turning progress output on
# stderr into a terminating error. Returns the real exit code.
function Invoke-Git {
    param([string[]]$Arguments)

    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & git @Arguments 2>&1 | ForEach-Object { Write-Host $_ }
        return $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $old
    }
}

# Apply the tracked git config key by key, so machine-local keys
# (core.editor, credential.helper, http.*) survive on this machine.
function Merge-GitConfig {
    param([string]$TrackedFile)

    $pairs = & git config --file $TrackedFile --list
    if ($LASTEXITCODE -ne 0) { throw "cannot read $TrackedFile" }

    foreach ($pair in $pairs) {
        $kv = $pair -split '=', 2
        if ($kv.Count -lt 2 -or [string]::IsNullOrEmpty($kv[0])) { continue }
        & git config --global $kv[0] $kv[1]
        if ($LASTEXITCODE -ne 0) { throw "git config failed for $($kv[0])" }
    }
}

# Personal workspace monorepo synced between machines (see README).
$script:WorkspaceDir = Join-Path $env:USERPROFILE 'opencode'
$script:WorkspaceRepo = 'https://github.com/yourue1/opencode'

# Commit and push the workspace repo when it has local changes.
function Sync-WorkspaceOut {
    if (-not (Test-Path -LiteralPath (Join-Path $script:WorkspaceDir '.git'))) {
        Write-Warning "  workspace is not a git repo yet: $($script:WorkspaceDir)"
        return
    }

    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $porcelain = (& git -C $script:WorkspaceDir status --porcelain 2>&1 | Out-String).Trim()
    $ErrorActionPreference = $old
    if (-not $porcelain) {
        Write-Host '  workspace: no changes'
        return
    }

    Invoke-Git @('-C', $script:WorkspaceDir, 'add', '-A') | Out-Null
    $msg = "workspace: $(Get-Date -Format 'yyyy-MM-dd HH:mm') from $env:COMPUTERNAME"
    $code = Invoke-Git @('-C', $script:WorkspaceDir, 'commit', '-m', $msg)
    if ($code -ne 0) { throw 'workspace commit failed' }
    $code = Invoke-Git @('-C', $script:WorkspaceDir, 'push')
    if ($code -ne 0) { throw "workspace push failed - resolve manually in $($script:WorkspaceDir)" }
}

# Pull the workspace repo, cloning it on a machine that does not have it yet.
function Sync-WorkspaceIn {
    if (Test-Path -LiteralPath (Join-Path $script:WorkspaceDir '.git')) {
        Write-Host '== Workspace ==' -ForegroundColor Cyan
        $code = Invoke-Git @('-C', $script:WorkspaceDir, 'pull', '--ff-only')
        if ($code -ne 0) {
            Write-Warning "  workspace pull failed - resolve manually in $($script:WorkspaceDir)"
        }
        return
    }

    if (-not $script:WorkspaceRepo) { return }

    Write-Host '== Workspace ==' -ForegroundColor Cyan
    if (Test-Path -LiteralPath $script:WorkspaceDir) {
        Write-Warning "  $($script:WorkspaceDir) exists but is not a git repo - not cloning over it"
        return
    }
    $code = Invoke-Git @('clone', $script:WorkspaceRepo, $script:WorkspaceDir)
    if ($code -ne 0) { throw "workspace clone failed: $script:WorkspaceRepo" }
}

# Pick the directory to import a session export into: keep the original
# directory when it exists on this machine, remap another machine's
# user-profile prefix (e.g. C:\Users\<other-user>\...) onto this machine's
# profile, and fall back to the home directory.
function Get-SessionImportDirectory {
    param([string]$ExportFile)

    $target = $env:USERPROFILE
    $original = $null

    try {
        $json = Get-Content -LiteralPath $ExportFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $original = $json.info.location.directory
    }
    catch {
        $original = $null
    }

    if ($original) {
        if (Test-Path -LiteralPath $original) {
            $target = $original
        }
        elseif ($original -match '^[A-Za-z]:[\\/]+Users[\\/]+[^\\/]+[\\/]*(.*)$') {
            $rest = ($Matches[1] -replace '/', '\')
            $mapped = if ($rest) { Join-Path $env:USERPROFILE $rest } else { $env:USERPROFILE }
            if (Test-Path -LiteralPath $mapped) { $target = $mapped }
        }
    }

    return $target
}
