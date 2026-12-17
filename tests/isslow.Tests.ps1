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
Assert-True ($version -match '^isSlow 3\.3\.4$') "unexpected version output: $version"

# nvidia-smi 进程数据解析（纯函数，不依赖硬件）
$ast = [System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$null)
foreach ($fnName in 'ConvertTo-Num', 'ConvertFrom-NvSmiPmon', 'Merge-ProcessGpu', 'ConvertFrom-LinuxNvidiaPmon', 'ConvertFrom-NvidiaComputeApps',
    'ConvertFrom-NvSmiLines', 'Get-WddmAdapterUtil', 'Get-WddmAdapterMemory',
    'New-GpuRecord', 'Get-GpuShortName', 'Get-DisplayGpus', 'Get-SummaryRowCount') {
    $def = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true)
    Assert-True ($null -ne $def) "helper function missing: $fnName"
    Invoke-Expression $def.Extent.Text
}
$script:Inv = [System.Globalization.CultureInfo]::InvariantCulture

$nvLines = @(
    'NVIDIA GeForce RTX 4070, 5, 50, 1500, 8001, 100, 8192, 590.01, 3105, 8001',
    'NVIDIA GeForce RTX 4080, 33, 61, 2100, 9001, 2048, 16376, 120.5, 2505, 9001'
)
$parsedNv = @(ConvertFrom-NvSmiLines $nvLines)
Assert-True ($parsedNv.Count -eq 2) 'nvidia csv: expected one entry per GPU line'
Assert-True ($parsedNv[1].Name -eq 'NVIDIA GeForce RTX 4080' -and $parsedNv[1].Util -eq 33 -and $parsedNv[1].Power -eq 120.5) 'nvidia csv: second GPU fields mismatch'
Assert-True (@(ConvertFrom-NvSmiLines @('too,few,fields')).Count -eq 0) 'nvidia csv: short lines must be skipped'

$engSamples = @{
    'pid_100_luid_0x00000000_0x00010E34_phys_0_eng_0_engtype_3D'   = 40
    'pid_200_luid_0x00000000_0x00010E34_phys_0_eng_0_engtype_3D'   = 20
    'pid_100_luid_0x00000000_0x00010E34_phys_0_eng_1_engtype_Copy' = 30
    'pid_300_luid_0x00000000_0x00022222_phys_0_eng_2_engtype_3D'   = 90
}
$util = Get-WddmAdapterUtil $engSamples
Assert-True ([Math]::Abs($util.ByLuid['luid_0x00000000_0x00010e34'] - 60) -lt 0.001) 'wddm util: must sum per engine then take busiest engine'
Assert-True ([Math]::Abs($util.ByLuid['luid_0x00000000_0x00022222'] - 90) -lt 0.001) 'wddm util: second adapter mismatch'
Assert-True ($util.Luids.ContainsKey('luid_0x00000000_0x00010e34')) 'wddm util: luid keys missing'
$memMap = Get-WddmAdapterMemory @{
    'luid_0x00000000_0x00010E34_phys_0' = 100
    'luid_0x00000000_0x00010E34_phys_1' = 50
    'luid_0x00000000_0x00022222_phys_0' = 7
}
Assert-True ([Math]::Abs($memMap['luid_0x00000000_0x00010e34'] - 150) -lt 0.001) 'wddm memory: must sum by normalized luid'
Assert-True ((Get-SummaryRowCount 1) -eq 5 -and (Get-SummaryRowCount 2) -eq 7 -and (Get-SummaryRowCount 3) -eq 9) 'summary row count must grow by two rows per extra GPU'
$disp = @(Get-DisplayGpus @(
    (New-GpuRecord -Name 'GPU A' -Kind 'nvidia'),
    (New-GpuRecord -Kind 'nvidia'),
    (New-GpuRecord -Name 'GPU B' -Kind 'wddm')
))
Assert-True ($disp.Count -eq 2) 'display gpus: inactive unnamed placeholder must be filtered'
Assert-True ((Get-GpuShortName 'NVIDIA GeForce RTX 4070') -eq 'RTX 4070') 'gpu short name mismatch'

$pmon = ConvertFrom-NvSmiPmon @(
    '# gpu pid type sm mem',
    '    0  1234  C  94  64  -  -  -  -  llama-server.exe',
    '    0  5678  C+G  -  -  -  -  -  -  desktop.exe',
    '    0  1234  C  99   1  -  -  -  -  llama-server.exe'
)
Assert-True ($pmon[1234] -eq 99) 'pmon: expected the busiest SM value for a pid'
Assert-True (-not $pmon.ContainsKey(5678)) 'pmon: dash samples must be skipped'
$merged = Merge-ProcessGpu @{ 1 = 0.0; 2 = 80.0 } @{ 1 = 96.0; 3 = 50.0 }
Assert-True ($merged[1] -eq 96 -and $merged[2] -eq 80 -and $merged[3] -eq 50) 'process GPU: WDDM and pmon must merge by maximum'
$linuxPmon = ConvertFrom-LinuxNvidiaPmon (@(
    '# gpu pid type sm mem enc dec',
    '    0  1234  C  70  20  10   5  python',
    '    0     -  C   -   -   -   -  idle'
) -join "`n")
Assert-True ($linuxPmon[1234] -eq 70) 'linux pmon: expected the busiest engine value for a pid'
Assert-True ($linuxPmon.Count -eq 1) 'linux pmon: non-pid samples must be skipped'
$linuxVram = ConvertFrom-NvidiaComputeApps (@('1234, 512', '5678, 1024') -join "`n")
Assert-True ($linuxVram[1234] -eq 512MB -and $linuxVram[5678] -eq 1024MB) 'linux compute-apps: VRAM map mismatch'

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
    try {
        $noGpu = @(& $script -Once -Cols 100 -Rows 20 -NoGpu)
        $gpuLines = @($noGpu | Where-Object { $_ -match '^ GPU' })
        Assert-True ($gpuLines.Count -eq 1 -and $gpuLines[0] -match 'NO (NVIDIA|GPU) SENSOR') 'no sensor: sensor marker missing'
        Assert-True ($gpuLines[0] -notmatch ' 0%') 'no sensor: GPU must not show a false 0%'
        $emptyJson = (& $script -Json) -join "`n" | ConvertFrom-Json
        $activeNv = @($emptyJson.gpus | Where-Object { $_.name -match 'NVIDIA' -and $_.active })
        Assert-True ($activeNv.Count -eq 0) 'empty nvidia-smi: NVIDIA must not be marked active'
        Assert-True ($emptyJson.gpu.name -notmatch 'NVIDIA' -or -not $emptyJson.gpu.active) 'empty nvidia-smi: primary GPU must not be an inactive NVIDIA'
        if ($emptyJson.gpus.Count -eq 0) {
            $gpuLine = $noGpu | Where-Object { $_ -match '^ GPU' } | Select-Object -First 1
            Assert-True ($gpuLine -match 'NO (NVIDIA|GPU) SENSOR') 'no sensor frame: marker missing'
        }
    } finally { $env:PATH = $oldPath }
} finally {
    Remove-Item $fake -Recurse -Force
}

# 假 nvidia-smi 返回一条真实格式数据：isSlow 必须原样展示（不跳过首次采样、不改写功率）。
$fake2 = Join-Path ([IO.Path]::GetTempPath()) ('isslow-fake-gpu-data-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $fake2 | Out-Null
try {
    $fakeCsv = 'NVIDIA GeForce RTX 4070 Laptop GPU, 5, 50, 1500, 8001, 100, 8192, 590.01, 3105, 8001'
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        "@echo off`r`necho $fakeCsv`r`nexit /b 0" | Set-Content (Join-Path $fake2 'nvidia-smi.cmd') -Encoding ASCII
    } else {
        $fakeSmi2 = Join-Path $fake2 'nvidia-smi'
        "#!/bin/sh`necho `"$fakeCsv`"`nexit 0`n" | Set-Content $fakeSmi2 -Encoding ASCII
        & chmod +x $fakeSmi2
    }
    $oldPath2 = $env:PATH
    $env:PATH = "$fake2$([IO.Path]::PathSeparator)$oldPath2"
    try {
        $fakeJson = (& $script -Json) -join "`n" | ConvertFrom-Json
        Assert-True ($fakeJson.gpu.active -eq $true) 'fake data: GPU should be active'
        Assert-True ($fakeJson.gpu.name -eq 'NVIDIA GeForce RTX 4070 Laptop GPU') 'fake data: GPU name mismatch'
        Assert-True ([Math]::Abs([double]$fakeJson.gpu.powerW - 590.01) -le 0.06) "fake data: power must be shown as-is, got $($fakeJson.gpu.powerW)"
        $fakeListed = @($fakeJson.gpus | Where-Object { $_.name -eq 'NVIDIA GeForce RTX 4070 Laptop GPU' -and $_.active })
        Assert-True ($fakeListed.Count -eq 1) 'fake data: gpus array must include the active NVIDIA GPU'
        $fakeOnce = @(& $script -Once -Cols 100 -Rows 20)
        $fakeGpuLines = @($fakeOnce | Where-Object { $_ -match '^ GPU' })
        Assert-True ((@($fakeGpuLines | Where-Object { $_ -match '590\.0\s*W' })).Count -ge 1) "fake data: one-shot frame must show 590.0 W, got: $($fakeGpuLines -join ' | ')"
        Assert-True ((@($fakeGpuLines | Where-Object { $_ -match 'NO (NVIDIA|GPU) SENSOR' })).Count -eq 0) 'fake data: GPU line unexpectedly marked as no sensor'
    } finally {
        $env:PATH = $oldPath2
    }
} finally {
    Remove-Item $fake2 -Recurse -Force
}

# 多显卡：假 nvidia-smi 返回两块 GPU，所有显卡都必须各占 GPU/VRAM 行并适配各种宽度。
$fake3 = Join-Path ([IO.Path]::GetTempPath()) ('isslow-fake-multi-gpu-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $fake3 | Out-Null
try {
    $fakeCsvA = 'NVIDIA GeForce RTX 4070, 5, 50, 1500, 8001, 100, 8192, 590.01, 3105, 8001'
    $fakeCsvB = 'NVIDIA GeForce RTX 4080, 33, 61, 2100, 9001, 2048, 16376, 120.5, 2505, 9001'
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        "@echo off`r`necho $fakeCsvA`r`necho $fakeCsvB`r`nexit /b 0" | Set-Content (Join-Path $fake3 'nvidia-smi.cmd') -Encoding ASCII
    } else {
        $fakeSmi3 = Join-Path $fake3 'nvidia-smi'
        "#!/bin/sh`necho `"$fakeCsvA`"`necho `"$fakeCsvB`"`nexit 0`n" | Set-Content $fakeSmi3 -Encoding ASCII
        & chmod +x $fakeSmi3
    }
    $oldPath3 = $env:PATH
    $env:PATH = "$fake3$([IO.Path]::PathSeparator)$oldPath3"
    try {
        $multiJson = (& $script -Json) -join "`n" | ConvertFrom-Json
        $multiNv = @($multiJson.gpus | Where-Object { $_.name -match 'RTX 40(70|80)' -and $_.active })
        Assert-True ($multiNv.Count -eq 2) "multi gpu JSON: expected 2 active NVIDIA GPUs, got $($multiNv.Count)"
        $rtx4080 = @($multiNv | Where-Object { $_.name -eq 'NVIDIA GeForce RTX 4080' })[0]
        Assert-True ($rtx4080.usagePercent -eq 33 -and $rtx4080.clockMhz -eq 2100 -and $rtx4080.memoryUsedMB -eq 2048) 'multi gpu JSON: second GPU values mismatch'
        Assert-True ($multiJson.gpu.name -eq 'NVIDIA GeForce RTX 4070') 'multi gpu JSON: primary GPU should be the first active NVIDIA'
        $frameMulti100 = @(& $script -Once -Cols 100 -Rows 30)
        $joinedMulti = $frameMulti100 -join "`n"
        Assert-True ($joinedMulti -match 'RTX 4070') 'multi gpu frame: first GPU name missing'
        Assert-True ($joinedMulti -match 'RTX 4080') 'multi gpu frame: second GPU name missing'
        $gpuLabels = @($frameMulti100 | Where-Object { $_ -match '^ GPU[0-9]+' })
        $vramLabels = @($frameMulti100 | Where-Object { $_ -match '^ VRAM[0-9]+' })
        Assert-True ($gpuLabels.Count -ge 2 -and $gpuLabels.Count -eq $vramLabels.Count) "multi gpu frame: expected paired GPU/VRAM rows for every GPU, got $($gpuLabels.Count) GPU / $($vramLabels.Count) VRAM"
        foreach ($w in 20, 30, 40, 52, 53, 60, 70, 100, 140) {
            $mframe = @(& $script -Once -Cols $w -Rows 30)
            Assert-True ($mframe.Count -eq 30) "multi gpu width ${w}: expected 30 lines, got $($mframe.Count)"
            $mmax = ($mframe | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
            Assert-True ($mmax -le $w) "multi gpu width ${w}: line overflow $mmax"
            $mgpu = @($mframe | Where-Object { $_ -match '^ GPU[0-9]+' })
            $mvram = @($mframe | Where-Object { $_ -match '^ VRAM[0-9]+' })
            Assert-True ($mgpu.Count -ge 2 -and $mgpu.Count -eq $mvram.Count) "multi gpu width ${w}: GPU/VRAM rows missing"
            Assert-True (($mframe -join "`n") -match 'SORT\[') "multi gpu width ${w}: footer missing"
            if ($w -ge 100) {
                $mj = $mframe -join "`n"
                Assert-True ($mj -match 'RTX 4070' -and $mj -match 'RTX 4080') "multi gpu width ${w}: GPU names not both shown"
            }
        }
    } finally {
        $env:PATH = $oldPath3
    }
} finally {
    Remove-Item $fake3 -Recurse -Force
}

# 异步采集：启动慢进程不能阻塞调用方，完成后再取结果（仅在 Linux 上测 shell 脚本）。
if (-not ($IsWindows -or $env:OS -eq 'Windows_NT')) {
    foreach ($fnName in 'Start-GpuCapture', 'Get-GpuCaptureResult', 'Stop-GpuCapture') {
        $def = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true)
        Assert-True ($null -ne $def) "async helper missing: $fnName"
        Invoke-Expression $def.Extent.Text
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $cap = Start-GpuCapture '/bin/sh' '-c "sleep 0.6; echo slow-ok"' 5000
    $startMs = $sw.ElapsedMilliseconds
    Assert-True ($null -ne $cap) 'async capture: failed to start'
    Assert-True ($startMs -lt 400) "async capture: start blocked for ${startMs}ms"
    $deadline = (Get-Date).AddSeconds(5)
    $res = @{ State = 'pending'; Output = '' }
    while ((Get-Date) -lt $deadline) {
        $res = Get-GpuCaptureResult $cap
        if ($res.State -ne 'pending') { break }
        Start-Sleep -Milliseconds 50
    }
    Assert-True ($res.State -eq 'done') "async capture: expected done, got $($res.State)"
    Assert-True ($res.Output -match 'slow-ok') 'async capture: output not captured'
}

$jsonText = (& $script -Json) -join "`n"
$json = $jsonText | ConvertFrom-Json
Assert-True ($json.schema -eq 'isslow.snapshot.v1') "unexpected JSON schema"
Assert-True ($json.name -eq 'isSlow') "unexpected JSON name"
Assert-True ($json.version -eq '3.3.4') "unexpected JSON version"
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

# Windows：多线程进程 CPU% 不能停在 PDH 的 100/N% 上限（NOCAP100 回归测试）。
if ($isWindowsHost) {
    $burnFile = Join-Path ([IO.Path]::GetTempPath()) ('isslow-burn-' + [guid]::NewGuid().ToString('N') + '.ps1')
    $burnCode = @'
Add-Type -TypeDefinition @"
using System;
using System.Threading;
public static class IsSlowBurn {
    public static void Run(int threads, int seconds) {
        var stop = DateTime.UtcNow.AddSeconds(seconds);
        var ts = new Thread[threads];
        for (int i = 0; i < threads; i++) {
            ts[i] = new Thread(() => { double x = 1.0; while (DateTime.UtcNow < stop) { x = Math.Sqrt(x + 1.0001) * 1.0001; } });
            ts[i].Start();
        }
        foreach (var t in ts) t.Join();
    }
}
"@
[IsSlowBurn]::Run([int]$args[0], [int]$args[1])
'@
    Set-Content -Path $burnFile -Value $burnCode -Encoding ASCII
    $burn = $null
    try {
        $threads = [Environment]::ProcessorCount
        $hostExe = (Get-Process -Id $PID).Path
        $burn = Start-Process -FilePath $hostExe -ArgumentList @('-NoProfile', '-File', $burnFile, "$threads", '15') -PassThru -WindowStyle Hidden
        Start-Sleep -Seconds 3
        $burnJson = (& $script -Json -NoGpu) -join "`n" | ConvertFrom-Json
        $burnProc = @($burnJson.processes | Where-Object { [int]$_.pid -eq $burn.Id }) | Select-Object -First 1
        Assert-True ($null -ne $burnProc) 'process cpu: busy test process missing from JSON'
        Assert-True ([double]$burnProc.cpuPercent -ge 70) "process cpu: multi-thread burn should approach 100%, got $($burnProc.cpuPercent)% (logical processors: $threads)"
        Assert-True ([double]$burnProc.cpuPercent -le 100.5) "process cpu: value must not exceed 100%, got $($burnProc.cpuPercent)%"
    } finally {
        if ($burn -and -not $burn.HasExited) { $burn.Kill() }
        Remove-Item $burnFile -Force -ErrorAction SilentlyContinue
    }
}

Write-Output 'isSlow tests passed.'
