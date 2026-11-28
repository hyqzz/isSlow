#Requires -Version 5.1
<#
.SYNOPSIS
    isSlow installer.

.DESCRIPTION
    One-liner:
        irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex

    Or from a clone:
        .\install.ps1

    Installs into %LOCALAPPDATA%\Programs\isslow:
        bin\isslow.cmd
        lib\isslow.ps1
        lib\cpu-turbo.json
    and adds ...\bin to the user PATH (unless -NoPath).
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\isslow'),
    [string]$Repo = 'hyqzz/isSlow',
    [string]$Branch = 'main',
    [switch]$NoPath
)

$ErrorActionPreference = 'Stop'

if ($env:OS -ne 'Windows_NT') {
    throw 'isSlow supports Windows only.'
}

function Get-NormalizedPath([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    $Value = [Environment]::ExpandEnvironmentVariables($Value.Trim().Trim('"'))
    return $Value.TrimEnd('\').ToLowerInvariant()
}

$binDir = Join-Path $InstallDir 'bin'
$libDir = Join-Path $InstallDir 'lib'
$tmp = $null
$zip = $null

try {
    # --- 1. Locate source files (local clone or download) -------------------
    $src = $null
    if ($MyInvocation.MyCommand.Path) {
        $candidate = Split-Path -Parent $MyInvocation.MyCommand.Path
        if (Test-Path (Join-Path $candidate 'isslow.ps1')) { $src = $candidate }
    }

    if (-not $src) {
        Write-Host "Downloading $Repo ($Branch) ..."
        $zip = Join-Path $env:TEMP ('isslow-' + [guid]::NewGuid().ToString('N') + '.zip')
        # codeload avoids the github.com archive redirect, which some networks stall on.
        $archive = "https://codeload.github.com/$Repo/zip/refs/heads/$Branch"
        Invoke-WebRequest -Uri $archive -OutFile $zip -UseBasicParsing
        $tmp = Join-Path $env:TEMP ('isslow-' + [guid]::NewGuid().ToString('N'))
        Expand-Archive -Path $zip -DestinationPath $tmp -Force

        foreach ($d in @(Get-ChildItem $tmp -Directory)) {
            if (Test-Path (Join-Path $d.FullName 'isslow.ps1')) { $src = $d.FullName; break }
        }
        if (-not $src) {
            $found = Get-ChildItem $tmp -Recurse -Filter 'isslow.ps1' -File | Select-Object -First 1
            if ($found) { $src = $found.Directory.FullName }
        }
        if (-not $src) { throw 'Downloaded archive does not contain isslow.ps1' }
    }

    # --- 2. Copy files -------------------------------------------------------
    # The command lives in bin\; the script and its data live in lib\. Only
    # bin\ is added to PATH, so PowerShell cannot resolve a policy-blocked .ps1.
    New-Item -ItemType Directory -Force -Path $binDir, $libDir | Out-Null

    Copy-Item (Join-Path $src 'isslow.cmd') (Join-Path $binDir 'isslow.cmd') -Force
    foreach ($f in 'isslow.ps1', 'cpu-turbo.json') {
        Copy-Item (Join-Path $src $f) (Join-Path $libDir $f) -Force
    }
    foreach ($f in 'README.md', 'README.zh-CN.md', 'FAQ.md', 'ROADMAP.md', 'SUPPORT.md', 'SECURITY.md', 'CODE_OF_CONDUCT.md', 'LICENSE') {
        $p = Join-Path $src $f
        if (Test-Path $p) { Copy-Item $p (Join-Path $InstallDir $f) -Force }
    }
    Write-Host "Installed files to $InstallDir"

    # --- 3. Add bin to the user PATH ----------------------------------------
    if (-not $NoPath) {
        [string]$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $entries = @($userPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $target = Get-NormalizedPath $binDir
        $alreadyThere = @($entries | Where-Object { (Get-NormalizedPath $_) -eq $target }).Count -gt 0

        if (-not $alreadyThere) {
            $backupDir = Join-Path $env:LOCALAPPDATA 'isslow'
            New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
            $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
            Set-Content -Path (Join-Path $backupDir "path-backup-$stamp.txt") -Value $userPath -Encoding UTF8

            $newPath = if ([string]::IsNullOrWhiteSpace($userPath)) { $binDir } else { $userPath.TrimEnd(';') + ';' + $binDir }
            [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
            Write-Host "Added to user PATH: $binDir"
        } else {
            Write-Host "PATH already contains $binDir"
        }
    }

    Write-Host ""
    Write-Host "isSlow installed successfully." -ForegroundColor Green
    Write-Host "Open a NEW terminal and run:  isslow"
    Write-Host "Try:  isslow -Once   or   isslow -Interval 500"
} finally {
    foreach ($p in @($tmp, $zip)) {
        if ($p -and (Test-Path $p)) { Remove-Item $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
