#Requires -Version 5.1
<#
.SYNOPSIS
    isSlow installer.

.DESCRIPTION
    One-liner:
        irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex

    Or from a clone:
        .\install.ps1

    Installs isslow.ps1 / isslow.cmd / cpu-turbo.json into %USERPROFILE%\bin\isslow
    and adds that folder to the user PATH (unless -NoPath).
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE 'bin\isslow'),
    [string]$Repo = 'hyqzz/isSlow',
    [string]$Branch = 'main',
    [switch]$NoPath
)

$ErrorActionPreference = 'Stop'

if ($env:OS -ne 'Windows_NT') {
    throw 'isSlow supports Windows only.'
}

# --- 1. Locate source files (local clone or download) -------------------
$src = $null
if ($MyInvocation.MyCommand.Path) {
    $candidate = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (Test-Path (Join-Path $candidate 'isslow.ps1')) { $src = $candidate }
}

if (-not $src) {
    Write-Host "Downloading $Repo ($Branch) ..."
    $zip = Join-Path $env:TEMP "isslow-$Branch.zip"
    Invoke-WebRequest -Uri "https://github.com/$Repo/archive/refs/heads/$Branch.zip" -OutFile $zip -UseBasicParsing
    $tmp = Join-Path $env:TEMP ('isslow-' + [guid]::NewGuid().ToString('N'))
    Expand-Archive -Path $zip -DestinationPath $tmp -Force
    # The archive folder can be isSlow-main or isslow-main; locate the script.
    $src = $null
    foreach ($d in @(Get-ChildItem $tmp -Directory)) {
        if (Test-Path (Join-Path $d.FullName 'isslow.ps1')) { $src = $d.FullName; break }
    }
    if (-not $src) {
        $found = Get-ChildItem $tmp -Recurse -Filter 'isslow.ps1' -File | Select-Object -First 1
        if ($found) { $src = $found.Directory.FullName }
    }
    if (-not $src -or -not (Test-Path (Join-Path $src 'isslow.ps1'))) { throw 'Downloaded archive does not contain isslow.ps1' }
}

# --- 2. Copy files -------------------------------------------------------
# The script and its data live in lib\; only isslow.cmd stays in the PATH
# folder. PowerShell prefers .ps1 over .cmd when both match, and a .ps1 can be
# blocked by the execution policy, so keeping it out of PATH makes `isslow`
# always resolve to the .cmd launcher, which bypasses the policy for its child
# process.
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$lib = Join-Path $InstallDir 'lib'
New-Item -ItemType Directory -Force -Path $lib | Out-Null

foreach ($f in 'isslow.ps1', 'cpu-turbo.json') {
    $p = Join-Path $src $f
    $dest = Join-Path $lib $f
    if ((Test-Path $p) -and ([IO.Path]::GetFullPath($p) -ne [IO.Path]::GetFullPath($dest))) {
        Copy-Item $p $dest -Force
    }
}
foreach ($f in 'isslow.cmd', 'README.md', 'README.en.md', 'FAQ.md', 'ROADMAP.md', 'SUPPORT.md', 'SECURITY.md', 'CODE_OF_CONDUCT.md', 'LICENSE') {
    $p = Join-Path $src $f
    $dest = Join-Path $InstallDir $f
    if ((Test-Path $p) -and ([IO.Path]::GetFullPath($p) -ne [IO.Path]::GetFullPath($dest))) {
        Copy-Item $p $dest -Force
    }
}

# Remove flat-layout leftovers from older versions so `isslow` cannot resolve
# to a policy-blocked .ps1.
foreach ($f in 'isslow.ps1', 'cpu-turbo.json') {
    $stale = Join-Path $InstallDir $f
    if (Test-Path $stale) { Remove-Item $stale -Force }
}
Write-Host "Installed files to $InstallDir"

# --- 3. Add to user PATH -------------------------------------------------
if (-not $NoPath) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $entries = @($userPath -split ';' | Where-Object { $_ -ne '' })
    if ($entries -notcontains $InstallDir) {
        $newPath = if ([string]::IsNullOrWhiteSpace($userPath)) { $InstallDir } else { $userPath.TrimEnd(';') + ';' + $InstallDir }
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        Write-Host "Added to user PATH: $InstallDir"

        try {
            Add-Type -Namespace Win32 -Name IsEnv -MemberDefinition '[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);' -ErrorAction Stop
            $r = [UIntPtr]::Zero
            [Win32.IsEnv]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 2, 5000, [ref]$r) | Out-Null
        } catch { }
    } else {
        Write-Host "PATH already contains $InstallDir"
    }
}

Write-Host ""
Write-Host "isSlow installed successfully." -ForegroundColor Green
Write-Host "Open a NEW terminal and run:  isslow"
Write-Host "Try:  isslow -Once   or   isslow -Interval 500"
