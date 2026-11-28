#Requires -Version 5.1
# Layout, JSON and CLI smoke tests. Runs under PowerShell 5.1 and 7.
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'isslow.ps1'

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
}

Assert-True (Test-Path $script) "isslow.ps1 not found at $script"

$version = (& $script -Version) -join "`n"
Assert-True ($version -match '^isSlow 3\.1\.0$') "unexpected version output: $version"

foreach ($w in @(20, 30, 40, 51, 52, 53, 60, 70, 80, 100, 120, 160, 200)) {
    $lines = @(& $script -Once -Cols $w -Rows 30)
    Assert-True ($lines.Count -eq 30) "width $w produced $($lines.Count) lines, expected 30"
    $max = ($lines | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
    Assert-True ($max -le $w) "width $w overflowed: $max"
    Assert-True ($lines[0] -match '^\s*isSlow') "width ${w}: title missing"
    Assert-True ([string]::IsNullOrWhiteSpace($lines[1])) "width ${w}: title is not followed by a blank line"
    $joined = $lines -join "`n"
    Assert-True ($joined -match 'SORT\[') "width ${w}: footer missing"
    Assert-True ($joined -match 'NAME\s+PID') "width ${w}: process header missing"
    Assert-True (($lines | Where-Object { $_ -match '^\s+_+$' }).Count -ge 2) "width ${w}: separators missing"
    $sepIndex = -1
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        if ($lines[$i] -match '^\s+_+$') { $sepIndex = $i; break }
    }
    Assert-True ($sepIndex -ge 0) "width ${w}: process/footer separator missing"
    Assert-True ($sepIndex -lt ($lines.Count - 1)) "width ${w}: footer missing after separator"
    Assert-True (-not [string]::IsNullOrWhiteSpace($lines[$sepIndex + 1])) "width ${w}: separator added a blank line"
}

$frame80 = @(& $script -Once -Cols 80 -Rows 30)
Assert-True ($frame80.Count -eq 30) '80x30 frame height changed'
Assert-True ($frame80[-2] -match '^\s+_+$') '80x30: process/footer separator missing'
Assert-True ($frame80[-1] -match 'SORT\[') '80x30: footer is not directly below the separator'

$frame0 = @(& $script -Once -Cols 80 -Rows 30 -ScrollTo 0)
$frame4 = @(& $script -Once -Cols 80 -Rows 30 -ScrollTo 4)
Assert-True ($frame0[0] -match '1-4/') "80x30: unexpected first page range: $($frame0[0])"
Assert-True ($frame4[0] -match '5-8/') "80x30: unexpected second page range: $($frame4[0])"

$jsonText = (& $script -Json) -join "`n"
$json = $jsonText | ConvertFrom-Json
Assert-True ($json.schema -eq 'isslow.snapshot.v1') "unexpected JSON schema"
Assert-True ($json.name -eq 'isSlow') "unexpected JSON name"
Assert-True ($json.version -eq '3.1.0') "unexpected JSON version"
Assert-True ($json.cpu.cores -gt 0) "JSON has no cores"
Assert-True ($json.processes.Count -gt 0) "JSON has no processes"
Assert-True ($json.processes[0].name -notmatch 'IDLE\.exe$') "IDLE must not get an .exe suffix"
Assert-True ($json.cpu.perCore.Count -eq $json.cpu.threads) "perCore count does not match threads"

Write-Output 'isSlow tests passed.'
