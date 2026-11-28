#Requires -Version 5.1
# Layout, JSON and CLI smoke tests. Runs under PowerShell 5.1 and 7.
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'slowtop.ps1'

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
}

Assert-True (Test-Path $script) "slowtop.ps1 not found at $script"

$version = (& $script -Version) -join "`n"
Assert-True ($version -match '^slowtop 2\.1\.0$') "unexpected version output: $version"

foreach ($w in @(20, 30, 40, 51, 52, 53, 60, 70, 80, 100, 120, 160, 200)) {
    $lines = @(& $script -Once -Cols $w -Rows 30)
    Assert-True ($lines.Count -eq 30) "width $w produced $($lines.Count) lines, expected 30"
    $max = ($lines | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
    Assert-True ($max -le $w) "width $w overflowed: $max"
    Assert-True ($lines[0] -match '^\s*SLOWTOP') "width ${w}: title missing"
    Assert-True ([string]::IsNullOrWhiteSpace($lines[1])) "width ${w}: title is not followed by a blank line"
    $joined = $lines -join "`n"
    Assert-True ($joined -match 'SORT\[') "width ${w}: footer missing"
    Assert-True ($joined -match 'NAME\s+PID') "width ${w}: process header missing"
    Assert-True (($lines | Where-Object { $_ -match '^\s+_+$' }).Count -ge 2) "width ${w}: separators missing"
}

$jsonText = (& $script -Json) -join "`n"
$json = $jsonText | ConvertFrom-Json
Assert-True ($json.schema -eq 'slowtop.snapshot.v1') "unexpected JSON schema"
Assert-True ($json.version -eq '2.1.0') "unexpected JSON version"
Assert-True ($json.cpu.cores -gt 0) "JSON has no cores"
Assert-True ($json.processes.Count -gt 0) "JSON has no processes"
Assert-True ($json.processes[0].name -notmatch 'IDLE\.exe$') "IDLE must not get an .exe suffix"
Assert-True ($json.cpu.perCore.Count -eq $json.cpu.threads) "perCore count does not match threads"

Write-Output 'Slowtop tests passed.'
