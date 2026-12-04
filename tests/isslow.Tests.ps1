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
Assert-True ($version -match '^isSlow 3\.3\.1$') "unexpected version output: $version"

# GPU 利用率回退规则与 nvidia-smi pmon 解析（纯函数，不依赖硬件）
$ast = [System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$null)
foreach ($fnName in 'Resolve-GpuUtilization', 'ConvertFrom-NvSmiPmon') {
    $def = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true)
    Assert-True ($null -ne $def) "helper function missing: $fnName"
    Invoke-Expression $def.Extent.Text
}
$r = Resolve-GpuUtilization 45.2 96
Assert-True ($r.Util -eq 45.2 -and -not $r.Blind) 'GPU util: WDDM value must win when available'
$r = Resolve-GpuUtilization 0 96
Assert-True ($r.Util -eq 96 -and $r.Blind) 'GPU util: missing WDDM value must use nvidia-smi'
$r = Resolve-GpuUtilization 0.4 96
Assert-True ($r.Util -eq 96 -and $r.Blind) 'GPU util: WDDM value that rounds to 0% must use nvidia-smi'
$r = Resolve-GpuUtilization $null 12
Assert-True ($r.Util -eq 12 -and $r.Blind) 'GPU util: absent WDDM counter must use nvidia-smi'
$r = Resolve-GpuUtilization 0 0
Assert-True ($r.Util -eq 0 -and -not $r.Blind) 'GPU util: idle GPU must stay idle without fallback'
$pmon = ConvertFrom-NvSmiPmon @(
    '# gpu pid type sm mem',
    '    0  1234  C  94  64  -  -  -  -  llama-server.exe',
    '    0  5678  C+G  -  -  -  -  -  -  desktop.exe',
    '    0  1234  C  99   1  -  -  -  -  llama-server.exe'
)
Assert-True ($pmon[1234] -eq 99) 'pmon: expected the busiest SM value for a pid'
Assert-True (-not $pmon.ContainsKey(5678)) 'pmon: dash samples must be skipped'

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
    Assert-True ($lines[0] -notmatch '\d+-\d+/\d+') "width ${w}: process range must not be in the title"
    Assert-True ($lines[$sepIndex + 1] -match '(\d+)-(\d+)/(\d+)\s*$') "width ${w}: process range is not right-aligned on footer line 1"
    Assert-True ($lines[$sepIndex + 1].Length -eq $w) "width ${w}: footer line 1 does not reach the right edge"
}

$frame80 = @(& $script -Once -Cols 80 -Rows 30)
Assert-True ($frame80.Count -eq 30) '80x30 frame height changed'
$headerIndex = -1
for ($i = 0; $i -lt $frame80.Count; $i++) {
    if ($frame80[$i] -match '^NAME\s+PID') { $headerIndex = $i; break }
}
Assert-True ($headerIndex -gt 0) '80x30: process header missing'
$header80 = $frame80[$headerIndex]
Assert-True ($header80.IndexOf('PRIO') -lt $header80.IndexOf('CPU%')) '80x30: PRIO must be before CPU%'
Assert-True ($header80.IndexOf('CPU%') -lt $header80.IndexOf('MEM')) '80x30: CPU% must be before MEM'
Assert-True ($header80.IndexOf('MEM') -lt $header80.IndexOf('GPU%')) '80x30: MEM must be before GPU%'
Assert-True ($header80.IndexOf('GPU%') -lt $header80.IndexOf('VRAM')) '80x30: GPU% must be before VRAM'
Assert-True ([string]::IsNullOrWhiteSpace($frame80[$headerIndex - 1])) '80x30: blank line above process header missing'
$sep80 = -1
for ($i = $frame80.Count - 1; $i -ge 0; $i--) {
    if ($frame80[$i] -match '^\s*_+$') { $sep80 = $i; break }
}
Assert-True ($sep80 -gt 0) '80x30: process/footer separator missing'
Assert-True ($frame80[$sep80 + 1] -match 'SORT\[') '80x30: footer is not directly below the separator'
Assert-True ($frame80[$sep80 + 1] -match '(\d+)-(\d+)/(\d+)\s*$') '80x30: range is not right-aligned on footer line 1'
Assert-True ($frame80[0] -notmatch '\d+-\d+/\d+') '80x30: range must not be in the title'

$frame0 = @(& $script -Once -Cols 200 -Rows 30 -ScrollTo 0)
$sep0 = -1
for ($i = $frame0.Count - 1; $i -ge 0; $i--) {
    if ($frame0[$i] -match '^\s*_+$') { $sep0 = $i; break }
}
Assert-True ($sep0 -lt ($frame0.Count - 1)) '200x30: footer missing'
$range0 = [regex]::Match($frame0[$sep0 + 1], '(\d+)-(\d+)/(\d+)')
Assert-True $range0.Success "200x30: page range missing: $($frame0[$sep0 + 1])"
$pageRows = [int]$range0.Groups[2].Value - [int]$range0.Groups[1].Value + 1
Assert-True ($pageRows -ge 2) "200x30: page has only $pageRows rows"

$totalProcs = [int]$range0.Groups[3].Value
if ($totalProcs -gt $pageRows) {
    $frameNext = @(& $script -Once -Cols 200 -Rows 30 -ScrollTo $pageRows)
    $sepNext = -1
    for ($i = $frameNext.Count - 1; $i -ge 0; $i--) {
        if ($frameNext[$i] -match '^\s*_+$') { $sepNext = $i; break }
    }
    Assert-True ($sepNext -lt ($frameNext.Count - 1)) '200x30: next footer missing'
    $rangeNext = [regex]::Match($frameNext[$sepNext + 1], '(\d+)-(\d+)/(\d+)')
    Assert-True $rangeNext.Success "200x30: next page range missing: $($frameNext[$sepNext + 1])"
    Assert-True ([int]$rangeNext.Groups[1].Value -eq ($pageRows + 1)) "200x30: next page does not start after the first"
    Assert-True ((([int]$rangeNext.Groups[2].Value - [int]$rangeNext.Groups[1].Value) + 1) -eq $pageRows) "200x30: next page size changed"
}

foreach ($h in 10, 12, 16) {
    $short = @(& $script -Once -Cols 80 -Rows $h)
    Assert-True ($short.Count -eq $h) "80x${h}: frame height is $($short.Count)"
    Assert-True (($short -join "`n") -match 'SORT\[') "80x${h}: footer was clipped away"
}

$frame20 = @(& $script -Once -Cols 20 -Rows 30)
$header20 = $frame20 | Where-Object { $_ -match '^NAME' } | Select-Object -First 1
Assert-True ($header20 -match 'PID' -and $header20 -match 'CPU%') '20 cols: core process columns missing'
Assert-True ($header20 -notmatch 'VRAM') '20 cols: VRAM should be hidden'
Assert-True (($frame20 | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum -le 20) '20 cols: line overflow'

$frame37 = @(& $script -Once -Cols 37 -Rows 20)
$header37 = $frame37 | Where-Object { $_ -match '^NAME' } | Select-Object -First 1
Assert-True ($header37 -match 'GPU%' -and $header37 -notmatch 'VRAM') '37 cols: expected GPU but no VRAM'

$frame43 = @(& $script -Once -Cols 43 -Rows 20)
$header43 = $frame43 | Where-Object { $_ -match '^NAME' } | Select-Object -First 1
Assert-True ($header43 -match 'VRAM') '43 cols: VRAM column missing'

foreach ($w in 50, 80) {
    foreach ($key in 'gpu', 'prio', 'vram') {
        $sortedFrame = @(& $script -Once -Cols $w -Rows 20 -Sort $key)
        $hdr = $sortedFrame | Where-Object { $_ -match '^NAME' } | Select-Object -First 1
        Assert-True ($hdr -match 'VRAM') "width ${w} sort ${key}: VRAM header truncated"
        Assert-True ($hdr.Length -le $w) "width ${w} sort ${key}: header overflow"
    }
}

$fake = Join-Path ([IO.Path]::GetTempPath()) ('isslow-fake-gpu-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $fake | Out-Null
try {
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        '@echo off
exit /b 0' | Set-Content (Join-Path $fake 'nvidia-smi.cmd') -Encoding ASCII
    } else {
        $fakeSmi = Join-Path $fake 'nvidia-smi'
        "#!/bin/sh`nexit 0`n" | Set-Content $fakeSmi -Encoding ASCII
        & chmod +x $fakeSmi
    }
    $oldPath = $env:PATH
    $env:PATH = "$fake$([IO.Path]::PathSeparator)$oldPath"
    $noGpu = @(& $script -Once -Cols 100 -Rows 20)
    $gpuLine = $noGpu | Where-Object { $_ -match '^ GPU' } | Select-Object -First 1
    Assert-True ($gpuLine -match 'NO (NVIDIA|GPU) SENSOR') 'no sensor: sensor marker missing'
    Assert-True ($gpuLine -notmatch ' 0%') 'no sensor: GPU must not show a false 0%'
} finally {
    $env:PATH = $oldPath
    Remove-Item $fake -Recurse -Force
}

$jsonText = (& $script -Json) -join "`n"
$json = $jsonText | ConvertFrom-Json
Assert-True ($json.schema -eq 'isslow.snapshot.v1') "unexpected JSON schema"
Assert-True ($json.name -eq 'isSlow') "unexpected JSON name"
Assert-True ($json.version -eq '3.3.1') "unexpected JSON version"
Assert-True (@('windows', 'linux') -contains [string]$json.platform) "unexpected JSON platform: $($json.platform)"
Assert-True ($json.cpu.speedMhz -gt 0) "JSON has no Task Manager-style CPU speed"
Assert-True ($json.cpu.cores -gt 0) "JSON has no cores"
Assert-True ($json.processes.Count -gt 0) "JSON has no processes"
Assert-True ($json.processes[0].name -notmatch 'IDLE\.exe$') "IDLE must not get an .exe suffix"
Assert-True ($json.cpu.perCore.Count -eq $json.cpu.threads) "perCore count does not match threads"

$isWindowsHost = ($IsWindows -or $env:OS -eq 'Windows_NT')
$eCores = @($json.cpu.perCore | Where-Object { $_.label -like 'E*' })
if ($eCores.Count -gt 0 -and $isWindowsHost) {
    Assert-True (($eCores | Where-Object { -not $_.estimated }).Count -eq 0) 'E cores must be marked as estimated'
}

Assert-True (($frame80 | Where-Object { $_ -match '\bNORM\b' } | Measure-Object).Count -gt 0) '80x30: full priority label missing'

$coreAvg = ($json.cpu.perCore | Measure-Object -Property usagePercent -Average).Average
Assert-True ([Math]::Abs($json.cpu.usagePercent - $coreAvg) -le 3) "total CPU and per-core average disagree by more than 3 points"

if ($json.cpu.tempSource -eq 'ACPI') {
    $cpuLine = $frame80 | Where-Object { $_ -match '^ CPU' } | Select-Object -First 1
    Assert-True ($cpuLine -match 'ACPI') 'ACPI temperature is not labelled on screen'
}

$jsonPid = (& $script -Json -Sort pid -Ascending) -join "`n" | ConvertFrom-Json
$pids = @($jsonPid.processes | ForEach-Object { [int]$_.pid })
$pidsSorted = @($pids | Sort-Object)
Assert-True (($pids -join ',') -eq ($pidsSorted -join ',')) 'JSON ignored -Sort pid -Ascending'

Write-Output 'isSlow tests passed.'
