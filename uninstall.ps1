#Requires -Version 5.1
<#
.SYNOPSIS
    SLOWTOP uninstaller: removes %USERPROFILE%\bin\slowtop and its user PATH entry.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE 'bin\slowtop'),
    [switch]$NoPath
)

$ErrorActionPreference = 'Stop'

if (-not $NoPath) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $entries = @($userPath -split ';' | Where-Object { $_ -ne '' -and $_ -ne $InstallDir })
    $newPath = $entries -join ';'
    if ($newPath -ne $userPath) {
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        Write-Host "Removed from user PATH: $InstallDir"
    }
}

if (Test-Path $InstallDir) {
    Remove-Item $InstallDir -Recurse -Force
    Write-Host "Removed $InstallDir"
}

Write-Host "SLOWTOP uninstalled. Open a NEW terminal for the PATH change to take effect."
