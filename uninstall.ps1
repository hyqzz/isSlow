#Requires -Version 5.1
<#
.SYNOPSIS
    isSlow uninstaller: removes %LOCALAPPDATA%\Programs\isslow and its user PATH entry.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\isslow'),
    [switch]$NoPath
)

$ErrorActionPreference = 'Stop'

function Get-NormalizedPath([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    $Value = [Environment]::ExpandEnvironmentVariables($Value.Trim().Trim('"'))
    return $Value.TrimEnd('\').ToLowerInvariant()
}

$binDir = Join-Path $InstallDir 'bin'

if (-not $NoPath) {
    [string]$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $target = Get-NormalizedPath $binDir
    $entries = @($userPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Get-NormalizedPath $_) -ne $target })
    $newPath = $entries -join ';'
    if ($newPath -ne $userPath) {
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        Write-Host "Removed from user PATH: $binDir"
    }
}

if (Test-Path $InstallDir) {
    Remove-Item $InstallDir -Recurse -Force
    Write-Host "Removed $InstallDir"
}

Write-Host "isSlow uninstalled. Open a NEW terminal for the PATH change to take effect."
