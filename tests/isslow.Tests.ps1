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
    $separators = @($lines | Where-Object { $_ -match '^\s*_+$' })
    Assert-True ($separators.Count -ge 2) "width ${w}: separators missing"
    Assert-True (($separators | Where-Object { $_.Length -ne $w }).Count -eq 0) "width ${w}: a separator does not span the screen"
    $sepIndex = -1
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        if ($lines[$i] -match '^\s*_+$') { $sepIndex = $i; break }
    }
    Assert-True ($sepIndex -ge 0) "width ${w}: process/footer separator missing"
    Assert-True ($sepIndex -lt ($lines.Count - 1)) "width ${w}: footer missing after separator"
    Assert-True ($lines[$sepIndex].Length -eq $w) "width ${w}: bottom separator does not span the screen"
    Assert-True (-not [string]::IsNullOrWhiteSpace($lines[$sepIndex + 1])) "width ${w}: separator added a blank line"
}

$frame80 = @(& $script -Once -Cols 80 -Rows 30)
Assert-True ($frame80.Count -eq 30) '80x30 frame height changed'
$headerIndex = -1
for ($i = 0; $i -lt $frame80.Count; $i++) {
    if ($frame80[$i] -match '^NAME\s+PID') { $headerIndex = $i; break }
}
Assert-True ($headerIndex -gt 0) '80x30: process header missing'
Assert-True ([string]::IsNullOrWhiteSpace($frame80[$headerIndex - 1])) '80x30: blank line above process header missing'
Assert-True ($frame80[-2] -match '^\s*_+$') '80x30: process/footer separator missing'
Assert-True ($frame80[-1] -match 'SORT\[') '80x30: footer is not directly below the separator'

$frame0 = @(& $script -Once -Cols 200 -Rows 30 -ScrollTo 0)
$range0 = [regex]::Match($frame0[0], '(\d+)-(\d+)/(\d+)')
Assert-True $range0.Success "200x30: page range missing: $($frame0[0])"
$pageRows = [int]$range0.Groups[2].Value - [int]$range0.Groups[1].Value + 1
Assert-True ($pageRows -ge 2) "200x30: page has only $pageRows rows"

$frameNext = @(& $script -Once -Cols 200 -Rows 30 -ScrollTo $pageRows)
$rangeNext = [regex]::Match($frameNext[0], '(\d+)-(\d+)/(\d+)')
Assert-True $rangeNext.Success "200x30: next page range missing: $($frameNext[0])"
Assert-True ([int]$rangeNext.Groups[1].Value -eq ($pageRows + 1)) "200x30: next page does not start after the first"
Assert-True ((([int]$rangeNext.Groups[2].Value - [int]$rangeNext.Groups[1].Value) + 1) -eq $pageRows) "200x30: next page size changed"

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
