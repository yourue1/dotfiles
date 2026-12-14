# Publish one local folder as its own private GitHub repo and push it.
# Built for the "I built it on the other machine and never pushed it" case:
# run this on that machine, then clone the repo anywhere.
#
# Usage:
#   .\push-new-project.ps1 -Path "D:\games\vanguard-pro"
#   .\push-new-project.ps1 -Path "D:\games\vanguard-pro" -Slug vanguard-pro
#   .\push-new-project.ps1 -Path . -DryRun          # inspect, change nothing
#   .\push-new-project.ps1 -Path . -Public          # public repo (explicit opt-in)
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [string]$Slug,
    [string]$Message = 'chore: initial commit',
    [switch]$Public,
    [switch]$Force,
    [switch]$NoPush,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-common.ps1')

function Write-Step {
    param([string]$Text)
    Write-Host ''
    Write-Host "== $Text ==" -ForegroundColor Cyan
}

# gh wrapper: stderr must not become a terminating error under PowerShell 5.1.
function Invoke-Gh {
    param([string[]]$Arguments)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & gh @Arguments | ForEach-Object { Write-Host $_ }
        return $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $old
    }
}

# ---------------------------------------------------------------- guard rails

if (-not (Test-Path -LiteralPath $Path)) { throw "not found: $Path" }
$root = (Resolve-Path -LiteralPath $Path).Path
if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw "not a folder: $root" }
$root = $root.TrimEnd('\')

$forbidden = @(
    $env:USERPROFILE.TrimEnd('\'),
    (Join-Path $env:USERPROFILE 'Desktop'),
    (Join-Path $env:USERPROFILE 'Documents'),
    (Join-Path $env:USERPROFILE 'Downloads'),
    (Join-Path $env:USERPROFILE '.config\opencode')
)
if ($forbidden -contains $root) {
    throw "'$root' is a home/root folder, not a project - point -Path at the project itself"
}

# Inside an existing repo? Then the repo owns it: use handoff for workspace
# children, or push that repo manually. Never nest repositories.
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$toplevel = (& git -C $root rev-parse --show-toplevel 2>$null | Out-String).Trim()
$ErrorActionPreference = $oldEap
if ($toplevel) {
    $toplevel = $toplevel.Replace('/', '\').TrimEnd('\')
    if ($toplevel -ne $root) {
        throw "'$root' already lives inside the repo '$toplevel'. Do not nest repos: run handoff for workspace projects, or point -Path at '$toplevel'."
    }
    $hasRemote = ((& git -C $root remote) -join ' ').Trim()
    if ($hasRemote) {
        $ahead = (& git -C $root status --porcelain --branch | Select-Object -First 1)
        throw "already a git repo with remote 'origin' ($ahead). Push it from there instead - this script never touches an existing remote."
    }
    Write-Host "existing repo without a remote - will keep history and add origin"
}

if ($root -like "$env:TEMP*") { Write-Warning "target is a temp folder - is that really the project?" }

Write-Host "project : $root"

# ------------------------------------------------------------- ignore rules

$ignoreDirs = @(
    '.git', 'node_modules', '__pycache__', '.venv', 'venv', '.cache', '.pytest_cache',
    'dist', 'build', 'Build', 'Builds', 'out', 'target', 'coverage', '.next', '.nuxt',
    'Library', 'Temp', 'obj', 'Obj', 'Logs', 'UserSettings', '.vs', '.godot', '.idea', '.vscode'
)
$ignoreFiles = @(
    '*.log', '*.tmp', '*.bak', '*.swp', '*.suo', '*.user', '*.pid',
    '.DS_Store', 'Thumbs.db', 'desktop.ini',
    '*.pyc', '*.pyo',
    '.env', '.env.local', '.env.*.local', '.env.production', '.env.development',
    '*.pem', '*.key', '*.pfx', '*.p12', 'id_rsa*', 'service.json'
)

function Test-IgnoredPath {
    param([string]$Full, [string]$Root)
    $rel = $Full.Substring($Root.Length).TrimStart('\')
    $parts = $rel -split '\\'
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        if ($ignoreDirs -contains $parts[$i]) { return $true }
    }
    $leaf = $parts[$parts.Count - 1]
    if ($leaf -eq '.env.example') { return $false }
    foreach ($p in $ignoreFiles) {
        if ($leaf -like $p) { return $true }
    }
    return $false
}

$allFiles = @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)
$candidates = @($allFiles | Where-Object { -not (Test-IgnoredPath $_.FullName $root) })

Write-Step 'Size check'
$big = @($candidates | Where-Object { $_.Length -gt 50MB })
if ($big.Count -gt 0) {
    $big | ForEach-Object { Write-Host ("  {0,8:N1} MB  {1}" -f ($_.Length / 1MB), $_.FullName.Substring($root.Length)) }
    throw 'aborted: a file is larger than 50 MB - move it out of the folder, or track it with Git LFS'
}
$totalMB = 0
if ($candidates.Count -gt 0) { $totalMB = ($candidates | Measure-Object -Property Length -Sum).Sum / 1MB }
$over5 = @($candidates | Where-Object { $_.Length -gt 5MB })
foreach ($f in $over5) {
    Write-Host ("  {0,8:N1} MB  {1}" -f ($f.Length / 1MB), $f.FullName.Substring($root.Length))
}
Write-Host ("  {0} files to commit, {1:N1} MB total, {2} skipped by .gitignore" -f $candidates.Count, $totalMB, ($allFiles.Count - $candidates.Count))
if ($totalMB -gt 500 -and -not $Force) {
    throw ("aborted: {0:N0} MB is a lot for git - pass -Force if you really want it" -f $totalMB)
}

# -------------------------------------------------------------- secret scan

Write-Step 'Secret scan'
$tokenPattern = 'gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY'
$assignPattern = "(?im)^[^=]*\b(password|passwd|api_key|apikey|secret|token|client_secret)\b\s*[:=]\s*['""]?[^\s'""]{8,}"
$textExt = @(
    '.js', '.mjs', '.cjs', '.ts', '.jsx', '.tsx', '.json', '.jsonc', '.md', '.txt', '.py',
    '.cs', '.html', '.css', '.sh', '.ps1', '.bat', '.yml', '.yaml', '.ini', '.cfg', '.toml',
    '.gd', '.lua', '.java', '.c', '.h', '.cpp', '.hpp', '.xml', '.env', '.sql', '.rs', '.go'
)
$hits = New-Object System.Collections.Generic.List[string]
foreach ($f in $candidates) {
    if ($f.Length -gt 2MB) { continue }
    $ext = $f.Extension.ToLowerInvariant()
    if ($ext -and ($textExt -notcontains $ext)) { continue }
    $text = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction SilentlyContinue
    if (-not $text) { continue }
    if ($text -match $tokenPattern -or $text -match $assignPattern) {
        $rel = $f.FullName.Substring($root.Length)
        $line = 0
        foreach ($l in ($text -split "`n")) {
            $line++
            if ($l -match $tokenPattern -or $l -match $assignPattern) { $hits.Add("  ${rel}:${line}  $($l.Trim())"); break }
        }
    }
}
if ($hits.Count -gt 0) {
    $hits | Select-Object -First 20 | Write-Host
    throw "aborted: $($hits.Count) file(s) look like they hold a credential - remove or gitignore them first, then rerun"
}
Write-Host '  no credentials found'

# ------------------------------------------------------------------ gitignore

Write-Step '.gitignore'
$ignorePath = Join-Path $root '.gitignore'
$wanted = New-Object System.Collections.Generic.List[string]
$wanted.Add('# Generic ignores written by push-new-project.ps1')
foreach ($d in $ignoreDirs | Where-Object { $_ -ne '.git' }) { $wanted.Add("$d/") }
foreach ($f in $ignoreFiles | Where-Object { $_ -ne 'service.json' }) { $wanted.Add($f) }
$wanted.Add('!.env.example')
$wanted.Add('# OS noise')
$wanted.Add('*.bak-*')

$existing = ''
if (Test-Path -LiteralPath $ignorePath) { $existing = [IO.File]::ReadAllText($ignorePath) }
$existingLines = @($existing -split "`r?`n" | ForEach-Object { $_.Trim() })
$missing = @($wanted | Where-Object { $existingLines -notcontains $_ })
if ($missing.Count -eq 0) {
    Write-Host '  already complete'
}
else {
    $text = $existing
    if ($text -and -not $text.EndsWith("`n")) { $text += "`r`n" }
    if ($text) { $text += "`r`n" }
    $text += ($missing -join "`r`n") + "`r`n"
    if ($DryRun) {
        Write-Host "  would append $($missing.Count) line(s):"
        $missing | ForEach-Object { Write-Host "    $_" }
    }
    else {
        Write-Utf8NoBom -Path $ignorePath -Text $text
        Write-Host "  appended $($missing.Count) line(s)"
    }
}

# --------------------------------------------------------------------- commit

Write-Step 'Git'
if (-not (Test-Path -LiteralPath (Join-Path $root '.git'))) {
    if ($DryRun) { Write-Host '  would run: git init -b main' }
    else {
        $code = Invoke-Git @('-C', $root, 'init', '-b', 'main')
        if ($code -ne 0) { throw 'git init failed' }
    }
}

$identity = (& git -C $root config user.email | Out-String).Trim()
if (-not $identity) { throw 'no git identity on this machine - set user.email first (git config --global user.email ...)' }
Write-Host "  identity: $identity"

if ($DryRun) {
    Write-Host '  would run: git add -A; git commit; gh repo create --private --push'
    Write-Step 'Dry run'
    Write-Host '  nothing changed'
    return
}

Invoke-Git @('-C', $root, 'add', '-A') | Out-Null
$staged = (& git -C $root status --short | Out-String).Trim()
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$head = (& git -C $root rev-parse --verify HEAD 2>$null | Out-String).Trim()
$ErrorActionPreference = $oldEap

if (-not $staged) {
    if (-not $head) { throw "nothing to commit and no history in $root - point -Path at the real project folder" }
    Write-Host '  nothing to commit - publishing the existing history'
}
else {
    $count = ($staged -split "`n").Count
    Write-Host "  staging $count path(s)"
    (& git -C $root diff --cached --stat | Select-Object -Last 1) | ForEach-Object { Write-Host "  $_" }

    $stagedText = (& git -C $root diff --cached --no-color | Out-String)
    if ($stagedText -match $tokenPattern) {
        Invoke-Git @('-C', $root, 'reset') | Out-Null
        throw 'aborted: a credential-looking string is staged'
    }

    $code = Invoke-Git @('-C', $root, 'commit', '-m', $Message)
    if ($code -ne 0) { throw 'commit failed' }
}

# --------------------------------------------------------------------- publish

Write-Step 'GitHub'
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$authOut = (& gh auth status 2>&1 | Out-String)
$authCode = $LASTEXITCODE
$ErrorActionPreference = $oldEap
if ($authCode -ne 0) { throw "gh is not authenticated on this machine - run 'gh auth login', then rerun. Commit is local only for now." }
$login = ((& gh api user --jq .login) | Out-String).Trim()
if (-not $login) { throw 'cannot read the GitHub login from gh' }
Write-Host "  account: $login"

if (-not $Slug) {
    $Slug = Split-Path -Leaf $root
}
$plain = $Slug.Normalize([Text.NormalizationForm]::FormD)
$plain = -join ($plain.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark })
$Slug = ($plain.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
if (-not $Slug) { throw 'cannot derive a repo name from the folder name - pass -Slug' }

$name = $null
for ($i = 1; $i -le 9; $i++) {
    $try = if ($i -eq 1) { $Slug } else { "$Slug-$i" }
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & gh repo view "$login/$try" --json name 2>&1 | Out-Null
    $exists = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $oldEap
    if (-not $exists) { $name = $try; break }
    Write-Host "  $login/$try is taken"
}
if (-not $name) { throw "every slug from $Slug-1 to $Slug-9 is taken - pass -Slug" }

$visibility = if ($Public) { '--public' } else { '--private' }
if ($NoPush) {
    Write-Host ''
    Write-Host "ready to publish (-NoPush). Run:" -ForegroundColor Yellow
    Write-Host "  cd `"$root`""
    Write-Host "  gh repo create $name $visibility --source . --remote origin"
    Write-Host '  git push -u origin main'
    return
}

Write-Host "  creating $login/$name ($($visibility.TrimStart('-')))"
# gh pushes from the current directory, so create the repo from inside it and
# push explicitly afterwards instead of trusting --push with --source.
Push-Location $root
try {
    $code = Invoke-Gh @('repo', 'create', $name, $visibility, '--source', '.', '--remote', 'origin')
}
finally { Pop-Location }

if ($code -ne 0) {
    $hasOrigin = @(& git -C $root remote) -contains 'origin'
    if (-not $hasOrigin) { throw "gh repo create failed - the commit is still local in $root" }
    Write-Warning 'repo create reported an error but origin exists - continuing with the push'
}

$code = Invoke-Git @('-C', $root, 'push', '-u', 'origin', 'main')
if ($code -ne 0) { throw "push failed - the commit is local in $root, resolve and run: git -C `"$root`" push -u origin main" }

# ---------------------------------------------------------------------- verify

Write-Step 'Verify'
Invoke-Git @('-C', $root, 'remote', '-v') | Out-Null
Invoke-Git @('-C', $root, 'status', '--short', '--branch') | Out-Null
$url = ''
$vis = ''
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$info = (& gh repo view "$login/$name" --json url,visibility 2>&1 | Out-String).Trim()
$ErrorActionPreference = $oldEap
if ($info) {
    $json = $info | ConvertFrom-Json
    $url = $json.url
    $vis = $json.visibility
}

Write-Host ''
Write-Host 'Published.' -ForegroundColor Green
Write-Host "  repo : $url ($vis)"
Write-Host "  local: $root"
Write-Host ''
Write-Host 'On the other machine:'
Write-Host "  gh repo clone $login/$name `"`$HOME\Desktop\$name`""
