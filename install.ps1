#Requires -Version 5.1
<#
.SYNOPSIS
    SLOWTOP installer.

.DESCRIPTION
    One-liner:
        irm https://raw.githubusercontent.com/hyqzz/slowtop/main/install.ps1 | iex

    Or from a clone:
        .\install.ps1

    Installs slowtop.ps1 / slowtop.cmd / cpu-turbo.json into %USERPROFILE%\bin\slowtop
    and adds that folder to the user PATH (unless -NoPath).
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE 'bin\slowtop'),
    [string]$Repo = 'hyqzz/slowtop',
    [string]$Branch = 'main',
    [switch]$NoPath
)

$ErrorActionPreference = 'Stop'

if ($env:OS -ne 'Windows_NT') {
    throw 'SLOWTOP supports Windows only.'
}

# --- 1. Locate source files (local clone or download) -------------------
$src = $null
if ($MyInvocation.MyCommand.Path) {
    $candidate = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (Test-Path (Join-Path $candidate 'slowtop.ps1')) { $src = $candidate }
}

if (-not $src) {
    Write-Host "Downloading $Repo ($Branch) ..."
    $zip = Join-Path $env:TEMP "slowtop-$Branch.zip"
    Invoke-WebRequest -Uri "https://github.com/$Repo/archive/refs/heads/$Branch.zip" -OutFile $zip -UseBasicParsing
    $tmp = Join-Path $env:TEMP ('slowtop-' + [guid]::NewGuid().ToString('N'))
    Expand-Archive -Path $zip -DestinationPath $tmp -Force
    $src = Join-Path $tmp "slowtop-$Branch"
    if (-not (Test-Path (Join-Path $src 'slowtop.ps1'))) { throw 'Downloaded archive does not contain slowtop.ps1' }
}

# --- 2. Copy files -------------------------------------------------------
# The script and its data live in lib\; only slowtop.cmd stays in the PATH
# folder. PowerShell prefers .ps1 over .cmd when both match, and a .ps1 can be
# blocked by the execution policy, so keeping it out of PATH makes `slowtop`
# always resolve to the .cmd launcher, which bypasses the policy for its child
# process.
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$lib = Join-Path $InstallDir 'lib'
New-Item -ItemType Directory -Force -Path $lib | Out-Null

foreach ($f in 'slowtop.ps1', 'cpu-turbo.json') {
    $p = Join-Path $src $f
    $dest = Join-Path $lib $f
    if ((Test-Path $p) -and ([IO.Path]::GetFullPath($p) -ne [IO.Path]::GetFullPath($dest))) {
        Copy-Item $p $dest -Force
    }
}
foreach ($f in 'slowtop.cmd', 'README.md', 'README.en.md', 'LICENSE') {
    $p = Join-Path $src $f
    $dest = Join-Path $InstallDir $f
    if ((Test-Path $p) -and ([IO.Path]::GetFullPath($p) -ne [IO.Path]::GetFullPath($dest))) {
        Copy-Item $p $dest -Force
    }
}

# Remove flat-layout leftovers from older versions so `slowtop` cannot resolve
# to a policy-blocked .ps1.
foreach ($f in 'slowtop.ps1', 'cpu-turbo.json') {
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
Write-Host "SLOWTOP installed successfully." -ForegroundColor Green
Write-Host "Open a NEW terminal and run:  slowtop"
Write-Host "Try:  slowtop -Once   or   slowtop -Interval 500"
