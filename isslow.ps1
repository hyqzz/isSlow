#Requires -Version 5.1
<#
.SYNOPSIS
    isSlow - a read-only Windows system monitor for answering "is it slow?"

.DESCRIPTION
    Per-logical-processor usage/frequency at the top, then CPU/GPU/VRAM/MEM/COMMIT,
    then a process table sortable by name/PID/priority/CPU/GPU/memory/VRAM.
    Refreshes every 1000 ms by default; monochrome ASCII for maximum
    terminal compatibility.

.PARAMETER Interval
    Refresh interval in milliseconds (default 1000, minimum 100).

.PARAMETER Once
    Print one plain-text frame and exit (pipe/redirect friendly).

.PARAMETER Duration
    Exit after N seconds; 0 runs forever.

.PARAMETER NoColor
    Kept for compatibility (output is always monochrome ASCII).

.PARAMETER Ascii
    Kept for compatibility (output is always ASCII).

.PARAMETER Compact
    Force the compact core layout (no bars).

.PARAMETER Cols
    Override terminal width (columns).

.PARAMETER GpuInterval
    Minimum GPU sampling interval in milliseconds (default 1000).

.PARAMETER MaxTurboMHz
    Override CPU max turbo when the model is not in the library.

.PARAMETER Sort
    Initial process sort: name/pid/prio/cpu/gpu/mem/vram (default cpu).

.PARAMETER Ascending
    Initial ascending order (default descending).

.PARAMETER ScrollTo
    Initial process scroll row.

.PARAMETER ForceClear
    Force clear-screen + full-frame output (terminal compatibility).

.PARAMETER ECoreBaseMHz
    E-core base clock in MHz (default 0.75 x P-core base).

.PARAMETER NoHybrid
    Treat all cores as P-cores.

.PARAMETER NoLhm
    Skip LibreHardwareMonitor probe and use the ACPI zone temperature.

.EXAMPLE
    isslow
.EXAMPLE
    isslow -Interval 500
.EXAMPLE
    isslow -Once
.EXAMPLE
    isslow -Once -Cols 60 -Ascii
.EXAMPLE
    isslow -Json | ConvertFrom-Json
.EXAMPLE
    isslow -Version
#>
[CmdletBinding()]
param(
    [Alias('i')][ValidateRange(100, 3600000)][int]$Interval = 1000,
    [switch]$Once,
    [Alias('t')][ValidateRange(0, 86400)][int]$Duration = 0,
    [switch]$NoColor,
    [switch]$Ascii,
    [switch]$Compact,
    [ValidateRange(20, 500)][int]$Cols = 0,
    [ValidateRange(10, 200)][int]$Rows = 0,
    [Alias('gi')][ValidateRange(250, 600000)][int]$GpuInterval = 1000,
    [ValidateRange(0, 10000)][double]$ECoreBaseMHz = 0,
    [ValidateRange(0, 10000)][double]$MaxTurboMHz = 0,
    [ValidateSet('name', 'pid', 'prio', 'cpu', 'gpu', 'mem', 'vram')][string]$Sort = 'cpu',
    [switch]$Ascending,
    [ValidateRange(0, 100000)][int]$ScrollTo = 0,
    [switch]$NoHybrid,
    [switch]$NoLhm,
    [switch]$ForceInteractive,
    [switch]$NoVt,
    [switch]$ForceClear,
    [switch]$Log,
    [switch]$Profile,
    [switch]$Json,
    [switch]$Version,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
$script:AppVersion = '3.2.1'
$script:Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:Inv = [System.Globalization.CultureInfo]::InvariantCulture
$script:LogFile = Join-Path $env:LOCALAPPDATA 'isslow\isslow.log'

if ($Version) {
    Write-Output ('isSlow ' + $script:AppVersion)
    return
}

function Write-Diag([string]$msg) {
    if (-not $Log) { return }
    try {
        $dir = Split-Path -Parent $script:LogFile
        if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        Add-Content -Path $script:LogFile -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff') + '  ' + $msg) -Encoding UTF8
    } catch { }
}

if ($Help) {
    [Console]::Out.WriteLine(@"

isSlow - Windows system monitor (read-only)

Usage:
  isslow [options]

Options:
  -Interval <ms>      refresh interval, default 1000, min 100
  -Once               print one frame and exit (pipe/redirect friendly)
  -Duration <sec>     exit after N seconds
  -Compact            compact core layout (no bars)
  -Cols <n>           override width (columns)
  -Rows <n>           override height (rows)
  -GpuInterval <ms>   GPU sampling interval, default 1000
  -MaxTurboMHz <m>    override CPU max turbo (when model is unknown)
  -Sort name|pid|prio|cpu|gpu|mem|vram   initial process sort (default cpu)
  -Ascending          initial ascending order (default descending)
  -ScrollTo <n>       initial process scroll row
  -ForceClear         force clear-screen rendering mode
  -Json               print one snapshot as JSON and exit
  -Version            print version and exit
  -Log                write size/environment diagnostics to %LOCALAPPDATA%\isslow\isslow.log
  -NoLhm              skip LibreHardwareMonitor probe
  -ECoreBaseMHz <m>   E-core base clock, default 0.75 x P-core base
  -NoHybrid           treat all cores as P-cores
  -NoVt               disable the alternate screen (VT 1049)
  -ForceInteractive   attempt live mode when output is redirected
  -Profile            write %TEMP%\isslow-profile.json on live exit

Keys:
  q / Esc             quit              Space      pause/resume
  N/I/P/C/G/M/V       sort by name/PID/priority/CPU/GPU/memory/VRAM (again = toggle)
  Up/Down             scroll            PgUp/PgDn  page
  Home/End            jump to start/end

Layout: title -> blank -> cores (column-major) -> CPU/GPU/VRAM/MEM/COMMIT -> processes -> separator -> footer
Notes:
  * CPU% uses CPU time / (elapsed x logical processors), matching Windows 11
    24H2+ Task Manager; older builds used Processor Utility.
  * Summary CPU speed = _Total Processor Performance x base (Task Manager
    Speed); per-core frequencies are separate. P labels are logical threads;
    counts vary by CPU topology (this machine: 8P+8E, P0-P15 and E0-E7).
    E-core estimates use ~.
  * The process range (for example 1-10/410) is right-aligned on footer
    line 1; key help wraps to the next lines when needed.
  * Max turbo comes from cpu-turbo.json; unknown models show --.
  * The first frame/one-shot primes PDH for 1 s; live sampling reuses at least a
    250 ms window even with a smaller -Interval.
  * CPU temperature from the ACPI zone is marked ACPI.
  * Process MEM is the working set (private + shared), not Task Manager's
    default private working set; process GPU% is the busiest WDDM engine.
  * Summary GPU utilization/VRAM use WDDM; clocks/temps/power use nvidia-smi.
  * Narrow terminals drop MEM/PRIO/GPU/VRAM table columns; NAME/PID/CPU% stay.

"@)
    return
}

# ======================================================================
#  1. 原生接口（PDH / GlobalMemoryStatusEx / CPU 拓扑 / 控制台 VT）
# ======================================================================
$script:NativeSource = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class SysMonPdh
{
    [StructLayout(LayoutKind.Sequential)]
    private struct CounterValue { public uint CStatus; public double Value; }

    [StructLayout(LayoutKind.Sequential)]
    private struct CounterItem { public IntPtr Name; public CounterValue Value; }

    [DllImport("pdh.dll", CharSet = CharSet.Unicode)]
    private static extern int PdhOpenQueryW(string src, IntPtr user, out IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)]
    private static extern int PdhAddEnglishCounterW(IntPtr query, string path, IntPtr user, out IntPtr counter);
    [DllImport("pdh.dll")]
    private static extern int PdhCollectQueryData(IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)]
    private static extern int PdhGetFormattedCounterArrayW(IntPtr counter, uint fmt, ref uint size, out uint count, IntPtr buffer);
    [DllImport("pdh.dll")]
    private static extern int PdhCloseQuery(IntPtr query);

    private const uint FMT_DOUBLE = 0x00000200;
    private const int MORE_DATA = unchecked((int)0x800007D2);

    public static IntPtr Open()
    {
        IntPtr q;
        int rc = PdhOpenQueryW(null, IntPtr.Zero, out q);
        if (rc != 0) throw new Exception("PDH 打开查询失败: 0x" + rc.ToString("X8"));
        return q;
    }

    public static IntPtr Add(IntPtr q, string path)
    {
        IntPtr c;
        int rc = PdhAddEnglishCounterW(q, path, IntPtr.Zero, out c);
        if (rc != 0) throw new Exception("PDH 添加计数器失败 (" + path + "): 0x" + rc.ToString("X8"));
        return c;
    }

    public static void Collect(IntPtr q)
    {
        int rc = PdhCollectQueryData(q);
        if (rc != 0) throw new Exception("PDH 采样失败: 0x" + rc.ToString("X8"));
    }

    public static Dictionary<string, double> Read(IntPtr counter)
    {
        uint size = 0, count = 0;
        var d = new Dictionary<string, double>();
        int rc = PdhGetFormattedCounterArrayW(counter, FMT_DOUBLE, ref size, out count, IntPtr.Zero);
        if (rc != MORE_DATA || size == 0) return d;
        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try
        {
            rc = PdhGetFormattedCounterArrayW(counter, FMT_DOUBLE, ref size, out count, buf);
            if (rc != 0) return d;
            int stride = Marshal.SizeOf(typeof(CounterItem));
            for (int i = 0; i < count; i++)
            {
                CounterItem item = (CounterItem)Marshal.PtrToStructure(IntPtr.Add(buf, i * stride), typeof(CounterItem));
                if (item.Value.CStatus <= 1 && item.Name != IntPtr.Zero)
                    d[Marshal.PtrToStringUni(item.Name)] = item.Value.Value;
            }
        }
        finally { Marshal.FreeHGlobal(buf); }
        return d;
    }

    public static void Close(IntPtr q) { if (q != IntPtr.Zero) PdhCloseQuery(q); }
}

public static class SysMonMem
{
    [StructLayout(LayoutKind.Sequential)]
    public struct MEMORYSTATUSEX
    {
        public uint dwLength;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX b);

    public static MEMORYSTATUSEX Read()
    {
        MEMORYSTATUSEX m = new MEMORYSTATUSEX();
        m.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
        if (!GlobalMemoryStatusEx(ref m)) throw new Exception("GlobalMemoryStatusEx 失败");
        return m;
    }
}

public static class SysMonTopo
{
    [DllImport("kernel32.dll")]
    private static extern bool GetLogicalProcessorInformationEx(int relationship, IntPtr buffer, ref int length);

    public static Dictionary<int, int> Efficiency()
    {
        int len = 0;
        var d = new Dictionary<int, int>();
        GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref len);
        if (len <= 0) return d;
        IntPtr buf = Marshal.AllocHGlobal(len);
        try
        {
            if (!GetLogicalProcessorInformationEx(0, buf, ref len)) return d;
            int off = 0;
            while (off + 8 <= len)
            {
                int rel = Marshal.ReadInt32(buf, off);
                int size = Marshal.ReadInt32(buf, off + 4);
                if (size <= 0) break;
                if (rel == 0 && off + 32 <= len)
                {
                    byte eff = Marshal.ReadByte(buf, off + 9);
                    short gc = Marshal.ReadInt16(buf, off + 30);
                    for (int g = 0; g < gc; g++)
                    {
                        int go = off + 32 + g * 16;
                        if (go + 16 > len) break;
                        ulong mask = (ulong)Marshal.ReadInt64(buf, go);
                        short grp = Marshal.ReadInt16(buf, go + 8);
                        for (int b = 0; b < 64; b++)
                            if ((mask & (1UL << b)) != 0) d[grp * 64 + b] = eff;
                    }
                }
                off += size;
            }
        }
        finally { Marshal.FreeHGlobal(buf); }
        return d;
    }
}

public static class SysMonCon
{
    [DllImport("kernel32.dll")]
    private static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")]
    private static extern bool GetConsoleMode(IntPtr h, out uint m);
    [DllImport("kernel32.dll")]
    private static extern bool SetConsoleMode(IntPtr h, uint m);

    public static bool EnableVt()
    {
        try
        {
            IntPtr h = GetStdHandle(-11);
            uint m;
            if (!GetConsoleMode(h, out m)) return false;
            return SetConsoleMode(h, m | 0x4);
        }
        catch { return false; }
    }
}

// 直接写控制台屏幕缓冲区：不经字符串编码、不经换行、不依赖 ANSI 与光标定位。
public static class SysMonOut
{
    [StructLayout(LayoutKind.Sequential)]
    public struct COORD { public short X; public short Y; }

    [StructLayout(LayoutKind.Sequential)]
    public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct CSBI
    {
        public COORD dwSize;
        public COORD dwCursorPosition;
        public ushort wAttributes;
        public SMALL_RECT srWindow;
        public COORD dwMaximumWindowSize;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct CURSOR_INFO { public uint dwSize; public int bVisible; }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleScreenBufferInfo(IntPtr h, out CSBI info);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool WriteConsoleOutputCharacterW(IntPtr h, string s, uint len, COORD coord, out uint written);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool FillConsoleOutputCharacterW(IntPtr h, char c, uint len, COORD coord, out uint written);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool ReadConsoleOutputCharacterW(IntPtr h, System.Text.StringBuilder sb, uint len, COORD coord, out uint read);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleCursorInfo(IntPtr h, ref CURSOR_INFO info);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleCursorPosition(IntPtr h, COORD pos);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleMode(IntPtr h, out uint mode);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleMode(IntPtr h, uint mode);

    private static IntPtr Out { get { return GetStdHandle(-11); } }
    private static int _top = 0;

    public static bool Info(out int width, out int height)
    {
        width = 0; height = 0;
        CSBI i;
        if (!GetConsoleScreenBufferInfo(Out, out i)) return false;
        // 当前可见窗口在缓冲区中的起始行；所有绘制都必须相对它定位。
        _top = i.srWindow.Top;
        width = i.srWindow.Right - i.srWindow.Left + 1;
        height = i.srWindow.Bottom - i.srWindow.Top + 1;
        return width > 0 && height > 0;
    }

    public static int Top { get { return _top; } }

    public static string Detail()
    {
        CSBI i;
        if (!GetConsoleScreenBufferInfo(Out, out i)) return "info-fail";
        return string.Format("buffer={0}x{1} window=L{2},T{3},R{4},B{5} cursor={6},{7}",
            i.dwSize.X, i.dwSize.Y, i.srWindow.Left, i.srWindow.Top, i.srWindow.Right, i.srWindow.Bottom,
            i.dwCursorPosition.X, i.dwCursorPosition.Y);
    }

    // 写入整行；text 的显示宽度由调用方保证不超过 width。
    public static bool Row(int row, string text)
    {
        uint written;
        if (text == null) text = "";
        return WriteConsoleOutputCharacterW(Out, text, (uint)text.Length, new COORD { X = 0, Y = (short)(_top + row) }, out written);
    }

    public static void BlankRow(int row, int width)
    {
        uint written;
        FillConsoleOutputCharacterW(Out, ' ', (uint)width, new COORD { X = 0, Y = (short)(_top + row) }, out written);
    }

    public static string ReadRow(int row, int width)
    {
        var sb = new System.Text.StringBuilder(width + 2);
        uint read;
        if (!ReadConsoleOutputCharacterW(Out, sb, (uint)width, new COORD { X = 0, Y = (short)(_top + row) }, out read)) return null;
        return sb.ToString(0, (int)read).TrimEnd();
    }

    public static void Cursor(bool visible)
    {
        CURSOR_INFO ci = new CURSOR_INFO();
        ci.dwSize = 25;
        ci.bVisible = visible ? 1 : 0;
        SetConsoleCursorInfo(Out, ref ci);
    }

    public static void MoveTo(int x, int y)
    {
        SetConsoleCursorPosition(Out, new COORD { X = (short)x, Y = (short)(_top + y) });
    }

    // 开启 VT 处理，用于切换备用屏幕缓冲区（1049）。失败时返回 false。
    public static bool EnableVt()
    {
        uint mode;
        if (!GetConsoleMode(Out, out mode)) return false;
        if ((mode & 0x0004) != 0) return true;
        return SetConsoleMode(Out, mode | 0x0004);
    }

    // 备用屏幕：不进入终端滚动历史，退出时恢复原来的屏幕内容。
    public static bool AltScreen(bool enter)
    {
        try
        {
            Console.Out.Write(enter ? "\u001b[?1049h" : "\u001b[?1049l");
            Console.Out.Flush();
            return true;
        }
        catch { return false; }
    }
}
'@

# 首次运行编译一次并缓存为 DLL，后续启动直接加载（约快 2 秒）。
# 按 PowerShell 版本分别缓存，避免 .NET Framework 与 .NET Core 程序集混用。
if (-not ('SysMonOut' -as [type])) {
    $nativeDir = Join-Path $env:LOCALAPPDATA 'isslow'
    try { if (-not (Test-Path $nativeDir)) { New-Item -ItemType Directory -Force -Path $nativeDir | Out-Null } } catch { }
    $edition = 'Desktop'
    if ($PSVersionTable.PSEdition) { $edition = [string]$PSVersionTable.PSEdition }
    # 按源码哈希命名缓存：C# 一旦变化就会生成新 DLL，避免误用旧缓存
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($script:NativeSource))
    } finally { $sha.Dispose() }
    $srcHash = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').Substring(0, 8).ToLowerInvariant()
    $nativeDll = Join-Path $nativeDir ('SysMonNative-' + $edition + '-' + $srcHash + '.dll')

    if (Test-Path $nativeDll) {
        try { [System.Reflection.Assembly]::LoadFrom($nativeDll) | Out-Null } catch { }
    }
    if (-not ('SysMonOut' -as [type])) {
        try {
            if (Test-Path $nativeDll) { Remove-Item $nativeDll -Force -ErrorAction SilentlyContinue }
            Add-Type -TypeDefinition $script:NativeSource -OutputAssembly $nativeDll -ErrorAction Stop
        } catch {
            Add-Type -TypeDefinition $script:NativeSource
        }
        if (-not ('SysMonOut' -as [type])) {
            [System.Reflection.Assembly]::LoadFrom($nativeDll) | Out-Null
        }
    }
}

# ======================================================================
#  2. 终端能力、颜色与字符集
# ======================================================================
$script:E = [char]27
$script:PadLines = $false
$script:SingleFrameMode = $false
$script:NoColorEffective = $NoColor -or ($env:NO_COLOR -ne $null -and $env:NO_COLOR -ne '')
try { $script:IsRedirected = [Console]::IsOutputRedirected } catch { $script:IsRedirected = $true }
$script:RealOutRedirected = $script:IsRedirected
try { $script:IsInputRedirected = [Console]::IsInputRedirected } catch { $script:IsInputRedirected = $true }
if ($ForceInteractive) { $script:IsRedirected = $false; $script:RealOutRedirected = $false; $script:IsInputRedirected = $false }
# 为保证任何终端都能正确显示：固定单色 + ASCII 字符画。
# 颜色/块字符/度数符号在不同终端、字体、代码页下的宽度与解析并不一致，
# 是出现“数值丢失、列错位”的根源，这里完全不用。
$script:UseAnsi = $false
$script:GlyphSet = 'ascii'

# 是否具备可直接读写的真实控制台缓冲区
$script:CanRedraw = $false
if (-not $script:RealOutRedirected) {
    $cw = 0; $ch = 0
    try {
        if ([SysMonOut]::Info([ref]$cw, [ref]$ch)) { $script:CanRedraw = $true }
    } catch {
        $script:CanRedraw = $false
    }
}

# 备用屏幕能力：优先用 Win32 打开 VT 模式；ConPTY/SSH 下 GetConsoleMode 可能
# 拿不到控制台句柄，此时按 TERM 判断（xterm/screen/tmux 等均支持 1049）。
$script:VtCapable = $false
if ($script:CanRedraw) {
    try { $script:VtCapable = [SysMonOut]::EnableVt() } catch { $script:VtCapable = $false }
    if (-not $script:VtCapable) {
        $termName = ''
        try { $termName = [string]$env:TERM } catch { }
        if ($env:WT_SESSION -or $termName -match '^(xterm|screen|tmux|vt100|vt220|ansi|linux|rxvt|alacritty|kitty|wezterm)') {
            $script:VtCapable = $true
        }
    }
}
if ($NoVt) { $script:VtCapable = $false }
$script:AltScreenActive = $false

function Esc([string]$code) { if ($script:UseAnsi) { return ([string]$script:E + '[' + $code) } else { return '' } }
$script:CReset  = Esc '0'
$script:CDim    = Esc '2'
$script:CBold   = Esc '1'
$script:CGreen  = Esc '32'
$script:CYellow = Esc '33'
$script:CRed    = Esc '31'
$script:CCyan   = Esc '36'

if ($script:GlyphSet -eq 'unicode') {
    $script:BarFill  = [string][char]0x2588
    $script:BarEmpty = [string][char]0x2591
    $script:SepChar  = [string][char]0x2500
    $script:DegChar  = [string][char]0x00B0
    $script:SparkChars = @([string][char]0x2581, [string][char]0x2582, [string][char]0x2583, [string][char]0x2584,
                           [string][char]0x2585, [string][char]0x2586, [string][char]0x2587, [string][char]0x2588)
} else {
    $script:BarFill  = '#'
    $script:BarEmpty = '-'
    $script:SepChar  = '_'
    $script:DegChar  = ''
    $script:SparkChars = @('.', ':', '-', '=', '+', '*', '#', '@')
}

function New-Bar {
    param([double]$Pct, [int]$Width)
    if ($Width -le 0) { return '' }
    $p = [Math]::Max(0.0, [Math]::Min(100.0, $Pct))
    $fill = [int][Math]::Floor(($p * $Width / 100.0) + 0.5)
    if ($fill -gt $Width) { $fill = $Width }
    if ($fill -lt 0) { $fill = 0 }
    return ($script:BarFill * $fill) + ($script:BarEmpty * ($Width - $fill))
}

function Get-UsageColor([double]$v) {
    if ($v -ge 80.0) { return $script:CRed }
    elseif ($v -ge 50.0) { return $script:CYellow }
    else { return $script:CGreen }
}

function Get-TempColor([double]$v) {
    if ($v -ge 85.0) { return $script:CRed }
    elseif ($v -ge 70.0) { return $script:CYellow }
    else { return $script:CGreen }
}

function Get-ConsoleSize {
    $w = 0; $h = 0
    if (-not $script:RealOutRedirected) {
        try {
            if (-not [SysMonOut]::Info([ref]$w, [ref]$h)) { $w = 0; $h = 0 }
        } catch {
            $w = 0; $h = 0
        }
    }
    if ($w -le 0) { $w = 100 }
    if ($h -le 0) { $h = 40 }
    $aw = $w
    $ah = $h
    if ($Cols -gt 0) { $w = [Math]::Min($Cols, $aw) }
    if ($Rows -gt 0) { $h = [Math]::Min($Rows, $ah) }
    if ($w -lt 20) { $w = 20 }
    if ($h -lt 6) { $h = 6 }
    return @{ W = $w; H = $h }
}

# ======================================================================
#  3. 传感器后端
# ======================================================================
function Initialize-Lhm {
    $dir = Join-Path $script:Root 'vendor\lhm'
    $dll = Join-Path $dir 'LibreHardwareMonitorLib.dll'
    if (-not (Test-Path $dll)) { return $null }
    try {
        if (-not $script:LhmResolveAdded) {
            $global:SysMonLhmDir = $dir
            $handler = [System.ResolveEventHandler]{
                param($s, $e)
                try {
                    $base = $global:SysMonLhmDir
                    if (-not $base) { return $null }
                    $n = (New-Object System.Reflection.AssemblyName($e.Name)).Name
                    foreach ($rel in @(($n + '.dll'), ('runtimes\win\lib\net10.0\' + $n + '.dll'))) {
                        $p = Join-Path $base $rel
                        if (Test-Path $p) { return [System.Reflection.Assembly]::LoadFrom($p) }
                    }
                } catch { }
                return $null
            }
            [System.AppDomain]::CurrentDomain.add_AssemblyResolve($handler)
            $script:LhmResolveAdded = $true
        }
        [System.Reflection.Assembly]::LoadFrom($dll) | Out-Null
        $comp = New-Object LibreHardwareMonitor.Hardware.Computer
        $comp.IsCpuEnabled = $true
        $comp.Open()
        $cpuHw = $null
        foreach ($hw in $comp.Hardware) {
            if ($hw.HardwareType.ToString() -eq 'Cpu') { $cpuHw = $hw; break }
        }
        if (-not $cpuHw) { $comp.Close(); return $null }
        $cpuHw.Update()
        $temps = @($cpuHw.Sensors | Where-Object {
            $_.SensorType.ToString() -eq 'Temperature' -and $_.Value -ne $null
        })
        if ($temps.Count -eq 0) { $comp.Close(); return $null }
        return @{ Computer = $comp; Hardware = $cpuHw }
    } catch {
        return $null
    }
}

function Get-LhmTemp {
    param($Lhm)
    if (-not $Lhm) { return $null }
    try {
        $Lhm.Hardware.Update()
        $sensors = @($Lhm.Hardware.Sensors | Where-Object {
            $_.SensorType.ToString() -eq 'Temperature' -and $_.Value -ne $null
        })
        if ($sensors.Count -eq 0) { return $null }
        $pkg = $sensors | Where-Object { $_.Name -like 'CPU Package*' } | Select-Object -First 1
        if ($pkg) { return [double]$pkg.Value }
        return [double](($sensors | Measure-Object -Property Value -Maximum).Maximum)
    } catch {
        return $null
    }
}

function Get-AcpiTemp {
    try {
        $zones = Get-CimInstance -Namespace 'root/WMI' -ClassName 'MSAcpi_ThermalZoneTemperature' -ErrorAction Stop
        $vals = @($zones | ForEach-Object { [double]$_.CurrentTemperature / 10.0 - 273.15 } |
                  Where-Object { $_ -gt -40.0 -and $_ -lt 150.0 })
        if ($vals.Count -eq 0) { return $null }
        return [double](($vals | Measure-Object -Maximum).Maximum)
    } catch {
        return $null
    }
}

function Update-Temperature {
    $v = $null
    if ($script:Lhm) {
        $v = Get-LhmTemp $script:Lhm
        if ($v -ne $null) { $script:TempSource = 'LHM' }
    }
    if ($v -eq $null) {
        $v = Get-AcpiTemp
        if ($v -ne $null) { $script:TempSource = 'ACPI' }
        else { $script:TempSource = 'N/A' }
    }
    $script:Temp = $v
}

# ======================================================================
#  4. GPU（nvidia-smi）
# ======================================================================
function Get-NvSmiLine {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:NvSmi
        $psi.Arguments = '--query-gpu=name,utilization.gpu,temperature.gpu,clocks.current.graphics,clocks.current.memory,memory.used,memory.total,power.draw,clocks.max.graphics,clocks.max.memory --format=csv,noheader,nounits'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p.WaitForExit(2000)) {
            try { $p.Kill(); $p.WaitForExit(500) } catch { }
            try { $p.Dispose() } catch { }
            return $null
        }
        $out = $p.StandardOutput.ReadToEnd()
        try { [void]$p.StandardError.ReadToEnd() } catch { }
        $p.Dispose()
        return @($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
    } catch {
        return $null
    }
}

function Reset-Gpu {
    $script:Gpu.Active = $false
    $script:Gpu.Name = ''
    foreach ($k in 'Util', 'Temp', 'Clk', 'MemClk', 'MemUsed', 'MemTotal', 'Power', 'MaxClk', 'MaxMemClk') {
        $script:Gpu[$k] = $null
    }
}

function Update-Gpu {
    if (-not $script:NvSmi) { return }
    try {
        $line = Get-NvSmiLine
        if (-not $line) { Reset-Gpu; return }
        $f = $line -split ','
        if ($f.Count -lt 10) { Reset-Gpu; return }
        $g = $script:Gpu
        $g.Name = $f[0].Trim()
        $g.Util = ConvertTo-Num $f[1]
        $g.Temp = ConvertTo-Num $f[2]
        $g.Clk = ConvertTo-Num $f[3]
        $g.MemClk = ConvertTo-Num $f[4]
        $g.MemUsed = ConvertTo-Num $f[5]
        $g.MemTotal = ConvertTo-Num $f[6]
        $g.Power = ConvertTo-Num $f[7]
        $g.MaxClk = ConvertTo-Num $f[8]
        $g.MaxMemClk = ConvertTo-Num $f[9]
        $g.Active = $true

        # Task Manager's GPU/VRAM come from WDDM, not nvidia-smi. Prefer the
        # adapter with dedicated allocations (the discrete GPU on a laptop).
        try {
            $eng = @{}
            if ($script:CtrGpuEng) { $eng = [SysMonPdh]::Read($script:CtrGpuEng) }
            $adapterMem = @{}
            if ($script:CtrGpuAdapterMem) { $adapterMem = [SysMonPdh]::Read($script:CtrGpuAdapterMem) }

            $adapterKey = $null
            $bestDed = -1.0
            foreach ($k in $adapterMem.Keys) {
                if ($k -match 'luid_(0x[0-9A-Fa-f]+_0x[0-9A-Fa-f]+)_phys') {
                    $v = [double]$adapterMem[$k]
                    if ($v -gt $bestDed) { $bestDed = $v; $adapterKey = $matches[1] }
                }
            }
            if (-not $adapterKey -or $bestDed -le 0) {
                $bestU = -1.0
                foreach ($k in $eng.Keys) {
                    if ($k -match 'luid_(0x[0-9A-Fa-f]+_0x[0-9A-Fa-f]+)_phys') {
                        $v = [double]$eng[$k]
                        if ($v -gt $bestU) { $bestU = $v; $adapterKey = $matches[1] }
                    }
                }
            }

            if ($adapterKey) {
                $maxU = 0.0
                foreach ($k in $eng.Keys) {
                    if ($k -match 'luid_(0x[0-9A-Fa-f]+_0x[0-9A-Fa-f]+)_phys' -and $matches[1] -eq $adapterKey) {
                        $v = [double]$eng[$k]
                        if ($v -gt $maxU) { $maxU = $v }
                    }
                }
                $g.Util = $maxU
                foreach ($k in $adapterMem.Keys) {
                    if ($k -match 'luid_(0x[0-9A-Fa-f]+_0x[0-9A-Fa-f]+)_phys' -and $matches[1] -eq $adapterKey) {
                        $g.MemUsed = [double]$adapterMem[$k] / 1MB
                        break
                    }
                }
            }
        } catch { }
    } catch {
        Reset-Gpu
    }
}

function ConvertTo-Num([string]$s) {
    $t = $s.Trim()
    if ($t -match '^-?[0-9]+(\.[0-9]+)?$') { return [double]::Parse($t, $script:Inv) }
    return $null
}

# ======================================================================
#  5. 初始化
# ======================================================================
try {
    $cis = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)
    $ci = $cis[0]
    $script:NominalP = [double]$ci.MaxClockSpeed
    $script:CpuName = [string]$ci.Name
    $script:CoreCount = [int](($cis | Measure-Object -Property NumberOfCores -Sum).Sum)
    $script:ThreadCount = [int](($cis | Measure-Object -Property NumberOfLogicalProcessors -Sum).Sum)
    if ($script:ThreadCount -le 0) { $script:ThreadCount = [Environment]::ProcessorCount }
    if ($script:CoreCount -le 0) { $script:CoreCount = $script:ThreadCount }
} catch {
    $script:NominalP = 2000.0
    $script:CpuName = 'Unknown CPU'
    $script:CoreCount = [Environment]::ProcessorCount
    $script:ThreadCount = [Environment]::ProcessorCount
}
if ($script:NominalP -le 0) { $script:NominalP = 2000.0 }

$mName = [regex]::Match($script:CpuName, '(i[0-9]+-[0-9]+[A-Za-z]*)')
$script:CpuShort = if ($mName.Success) { $mName.Value } else { $script:CpuName }

# ---- CPU 型号归一化 + 睿频型号库 ----
$script:CpuModelKey = $null
$mKey = [regex]::Match($script:CpuName, '(i[3579]-[0-9]{4,5}[A-Za-z]{0,2})')
if ($mKey.Success) { $script:CpuModelKey = $mKey.Value }
else {
    $mKey = [regex]::Match($script:CpuName, '(Ultra [3579] [0-9]{3}[A-Za-z]{0,2})')
    if ($mKey.Success) { $script:CpuModelKey = $mKey.Value }
    else {
        $mKey = [regex]::Match($script:CpuName, '(Ryzen [3579] [0-9]{4}[A-Za-z]{0,3})')
        if ($mKey.Success) { $script:CpuModelKey = $mKey.Value }
    }
}

$script:TurboLib = @{}
$turboFile = Join-Path $script:Root 'cpu-turbo.json'
if (Test-Path $turboFile) {
    try {
        $tj = Get-Content -Path $turboFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($tj.cpus) {
            foreach ($p in $tj.cpus.PSObject.Properties) {
                $script:TurboLib[$p.Name] = [double]$p.Value
            }
        }
    } catch { }
}

$script:MaxTurbo = $null
if ($MaxTurboMHz -gt 0) { $script:MaxTurbo = $MaxTurboMHz }
elseif ($script:CpuModelKey -and $script:TurboLib.ContainsKey($script:CpuModelKey)) {
    $script:MaxTurbo = $script:TurboLib[$script:CpuModelKey]
}

# ---- 内存规格（类型/实际频率）----
$script:RamType = ''
$script:RamSpeed = 0
try {
    $pm = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction Stop)
    if ($pm.Count -gt 0) {
        $speeds = @($pm | ForEach-Object { [int]$_.ConfiguredClockSpeed } | Where-Object { $_ -gt 0 })
        if ($speeds.Count -gt 0) {
            $script:RamSpeed = ($speeds | Group-Object | Sort-Object -Property @{Expression='Count';Descending=$true}, @{Expression={[int]$_.Name};Descending=$true} | Select-Object -First 1).Name
            $script:RamSpeed = [int]$script:RamSpeed
        }
        $t = @($pm | ForEach-Object { [int]$_.SMBIOSMemoryType } | Where-Object { $_ -gt 0 } | Select-Object -First 1)
        $typeMap = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 34 = 'DDR5' }
        if ($t.Count -gt 0 -and $typeMap.ContainsKey($t[0])) { $script:RamType = $typeMap[$t[0]] }
    }
} catch { }

$script:EffMap = [SysMonTopo]::Efficiency()

$script:Query = [SysMonPdh]::Open()
$script:CtrTime = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\% Processor Time')
$script:CtrPerf = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\% Processor Performance')
$script:CtrFreq = $null
try { $script:CtrFreq = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\Processor Frequency') } catch { }

# 进程与每进程 GPU/显存计数器（缺失时不影响其余功能）
$script:CtrProcCpu = $null; $script:CtrProcWs = $null; $script:CtrProcPrio = $null
$script:CtrGpuEng = $null; $script:CtrGpuMem = $null; $script:CtrGpuAdapterMem = $null
try { $script:CtrProcCpu  = [SysMonPdh]::Add($script:Query, '\Process V2(*)\% Processor Time') } catch { }
try { $script:CtrProcWs   = [SysMonPdh]::Add($script:Query, '\Process V2(*)\Working Set') } catch { }
try { $script:CtrProcPrio = [SysMonPdh]::Add($script:Query, '\Process V2(*)\Priority Base') } catch { }
try { $script:CtrGpuEng   = [SysMonPdh]::Add($script:Query, '\GPU Engine(*)\Utilization Percentage') } catch { }
try { $script:CtrGpuMem   = [SysMonPdh]::Add($script:Query, '\GPU Process Memory(*)\Dedicated Usage') } catch { }
try { $script:CtrGpuAdapterMem = [SysMonPdh]::Add($script:Query, '\GPU Adapter Memory(*)\Dedicated Usage') } catch { }

# PDH 的瞬时值需要足够的采样间隔，间隔过小会返回失真的 100%。
$script:LastCollect = [datetime]::MinValue
$script:Primed = $false
function Invoke-Collect {
    $minGap = [Math]::Max(250, [Math]::Min(1000, $Interval))
    if ($script:LastCollect -ne [datetime]::MinValue) {
        $since = ((Get-Date) - $script:LastCollect).TotalMilliseconds
        if ($since -lt $minGap) {
            Start-Sleep -Milliseconds ([int][Math]::Ceiling($minGap - $since))
        }
    }
    [SysMonPdh]::Collect($script:Query)
    $script:LastCollect = Get-Date
}

Invoke-Collect
Start-Sleep -Milliseconds 1000
Invoke-Collect
$script:Primed = $true

$names = @()
for ($try = 0; $try -lt 8; $try++) {
    $u0 = [SysMonPdh]::Read($script:CtrTime)
    $names = @($u0.Keys | Where-Object { $_ -notmatch '_Total$' } | Sort-Object {
        $p = $_ -split ','
        ([int]$p[0] * 64) + [int]$p[1]
    })
    if ($names.Count -ge $script:ThreadCount) { break }
    Start-Sleep -Milliseconds 1000
    Invoke-Collect
}
if ($names.Count -lt $script:ThreadCount) {
    $have = @{}
    foreach ($n in $names) { $have[$n] = $true }
    for ($i = 0; $i -lt $script:ThreadCount; $i++) {
        $k = "0,$i"
        if (-not $have.ContainsKey($k)) { $names += $k }
    }
    $names = @($names | Sort-Object {
        $p = $_ -split ','
        ([int]$p[0] * 64) + [int]$p[1]
    })
}
if ($names.Count -eq 0) {
    $names = @(0..($script:ThreadCount - 1) | ForEach-Object { "0,$_" })
}

$hybrid = $false
if (-not $NoHybrid) {
    $hasP = $false; $hasE = $false
    foreach ($n in $names) {
        $p = $n -split ','
        $idx = ([int]$p[0] * 64) + [int]$p[1]
        $eff = 1
        if ($script:EffMap.ContainsKey($idx)) { $eff = $script:EffMap[$idx] }
        if ($eff -eq 0) { $hasE = $true } else { $hasP = $true }
    }
    $hybrid = $hasP -and $hasE
}
$script:Hybrid = $hybrid
$script:EBase = if ($ECoreBaseMHz -gt 0) { $ECoreBaseMHz } else { $script:NominalP * 0.75 }

$script:CoreList = New-Object System.Collections.ArrayList
$pIdx = 0; $eIdx = 0
foreach ($n in $names) {
    $p = $n -split ','
    $idx = ([int]$p[0] * 64) + [int]$p[1]
    $eff = 1
    if ($script:EffMap.ContainsKey($idx)) { $eff = $script:EffMap[$idx] }
    if ($hybrid) {
        if ($eff -eq 0) { $label = 'E' + $eIdx; $eIdx++ }
        else { $label = 'P' + $pIdx; $pIdx++ }
    } else {
        $label = 'C' + $idx
    }
    [void]$script:CoreList.Add([pscustomobject]@{ Name = $n; Index = $idx; Label = $label; Eff = $eff })
}

$script:Temp = $null
$script:TempSource = 'N/A'
$script:Lhm = $null
$probeDir = Join-Path $env:LOCALAPPDATA 'isslow'
$probeFile = Join-Path $probeDir 'temp-probe.json'
$skipLhm = $false
if (-not $NoLhm -and (Test-Path $probeFile)) {
    try {
        $pj = Get-Content -Path $probeFile -Raw -ErrorAction Stop | ConvertFrom-Json
        if ($pj.lhmOk -eq $false -and ((Get-Date) - [datetime]$pj.at).TotalHours -lt 24) { $skipLhm = $true }
    } catch { }
}
if (-not $NoLhm -and -not $skipLhm) {
    $script:Lhm = Initialize-Lhm
    if ($script:Lhm) {
        $script:TempSource = 'LHM'
    } else {
        try {
            if (-not (Test-Path $probeDir)) { New-Item -ItemType Directory -Force -Path $probeDir | Out-Null }
            @{ lhmOk = $false; at = (Get-Date).ToString('o') } | ConvertTo-Json | Set-Content -Path $probeFile -Encoding UTF8
        } catch { }
    }
}
if (-not $script:Lhm) {
    $acpi = Get-AcpiTemp
    if ($acpi -ne $null) { $script:TempSource = 'ACPI' }
}

$script:NvSmi = $null
$smiCmd = Get-Command nvidia-smi -ErrorAction SilentlyContinue
if ($smiCmd) { $script:NvSmi = $smiCmd.Source }
$script:Gpu = @{
    Active = $false; Name = ''; Util = $null; Temp = $null; Clk = $null
    MemClk = $null; MemUsed = $null; MemTotal = $null; Power = $null
    MaxClk = $null; MaxMemClk = $null
}
$script:GpuAt = [datetime]::MinValue
$script:TempAt = [datetime]::MinValue

# 历史（总体 CPU 使用率，用于火花线）
$script:History = New-Object System.Collections.ArrayList
$script:HistoryMax = 24

# 进程表状态
$script:Procs = @()
$script:ProcAt = [datetime]::MinValue
$script:SortKey = $Sort
$script:SortDesc = (-not $Ascending)
$script:Scroll = $ScrollTo
$script:ProcPage = 0

function Set-SortKey([string]$key) {
    if ($script:SortKey -eq $key) { $script:SortDesc = -not $script:SortDesc }
    else { $script:SortKey = $key; $script:SortDesc = $true }
    $script:Scroll = 0
}

function Get-SortedProcesses($Procs) {
    if ($null -eq $Procs -or $Procs.Count -eq 0) { return @() }
    $prop = switch ($script:SortKey) {
        'name' { 'Name' }
        'pid'  { 'Pid' }
        'prio' { 'PrioBase' }
        'cpu'  { 'Cpu' }
        'gpu'  { 'Gpu' }
        'mem'  { 'Mem' }
        'vram' { 'Vram' }
    }
    return @($Procs | Sort-Object -Property `
        @{ Expression = { $_.$prop }; Descending = $script:SortDesc }, `
        @{ Expression = { $_.Name }; Descending = $false }, `
        @{ Expression = { $_.Pid }; Descending = $false })
}

$script:Prof = @{
    collect = 0.0; reads = 0.0; gpu = 0.0; temp = 0.0
    mem = 0.0; procs = 0.0; build = 0.0; write = 0.0; frames = 0
}

# ======================================================================
#  6. 采样
# ======================================================================
function Get-ProcDisplayName([string]$name) {
    if ([string]::IsNullOrWhiteSpace($name)) { return $name }
    if ($name -match '\.exe$') { return $name }
    if ($name -match '^(IDLE|System|Registry|Memory Compression|MemCompression|Secure System|vmmem|vmmemWSL)$') { return $name }
    return $name + '.exe'
}

function Get-PriorityName([int]$pb, [bool]$short = $false) {
    if ($short) {
        if ($pb -ge 24) { return 'RT' }
        elseif ($pb -ge 13) { return 'HI' }
        elseif ($pb -ge 10) { return 'AB' }
        elseif ($pb -ge 8) { return 'NM' }
        elseif ($pb -ge 6) { return 'BL' }
        else { return 'ID' }
    }
    if ($pb -ge 24) { return 'RT' }
    elseif ($pb -ge 13) { return 'HIGH' }
    elseif ($pb -ge 10) { return 'ABOVE' }
    elseif ($pb -ge 8) { return 'NORM' }
    elseif ($pb -ge 6) { return 'BELOW' }
    else { return 'IDLE' }
}

function Update-ProcessList([double]$TotalUsage) {
    if (-not $script:CtrProcCpu) {
        $idle = 100.0 - $TotalUsage
        if ($idle -lt 0) { $idle = 0 }
        if ($idle -gt 100) { $idle = 100 }
        $script:Procs = @([pscustomobject]@{ Name = 'IDLE'; Pid = 0; PrioBase = 0; Cpu = $idle; Mem = 0.0; Gpu = 0.0; Vram = 0.0 })
        return
    }
    try {
        $cpu = [SysMonPdh]::Read($script:CtrProcCpu)
        $ws = @{}
        if ($script:CtrProcWs) { $ws = [SysMonPdh]::Read($script:CtrProcWs) }
        $prio = @{}
        if ($script:CtrProcPrio) { $prio = [SysMonPdh]::Read($script:CtrProcPrio) }
        $gpuEng = @{}
        if ($script:CtrGpuEng) { $gpuEng = [SysMonPdh]::Read($script:CtrGpuEng) }
        $gpuMem = @{}
        if ($script:CtrGpuMem) { $gpuMem = [SysMonPdh]::Read($script:CtrGpuMem) }
    } catch {
        return
    }

    $gpuByPid = @{}
    foreach ($k in $gpuEng.Keys) {
        if ($k -match 'pid_([0-9]+)') {
            $p = [int]$matches[1]
            if ($p -gt 0) {
                # Task Manager's per-process GPU column is the busiest engine, not the sum.
                $cur = 0.0
                if ($gpuByPid.ContainsKey($p)) { $cur = $gpuByPid[$p] }
                $gpuByPid[$p] = [Math]::Max($cur, [double]$gpuEng[$k])
            }
        }
    }
    $vramByPid = @{}
    foreach ($k in $gpuMem.Keys) {
        if ($k -match 'pid_([0-9]+)') {
            $p = [int]$matches[1]
            if ($p -gt 0) {
                $cur = 0.0
                if ($vramByPid.ContainsKey($p)) { $cur = $vramByPid[$p] }
                $vramByPid[$p] = $cur + [double]$gpuMem[$k]
            }
        }
    }

    $list = New-Object System.Collections.Generic.List[object]
    foreach ($k in $cpu.Keys) {
        if ($k -notmatch '^(.*):([0-9]+)$') { continue }
        $nm = $matches[1]
        $procId = [int]$matches[2]
        if ($procId -le 0 -or $nm -eq 'Idle' -or $nm -eq '_Total') { continue }

        $c = [double]$cpu[$k] / [double]$script:ThreadCount
        $m = 0.0
        if ($ws.ContainsKey($k)) { $m = [double]$ws[$k] }
        $pb = 8
        if ($prio.ContainsKey($k)) { $pb = [int]$prio[$k] }
        $gv = 0.0
        if ($gpuByPid.ContainsKey($procId)) { $gv = [Math]::Min(100.0, $gpuByPid[$procId]) }
        $vv = 0.0
        if ($vramByPid.ContainsKey($procId)) { $vv = $vramByPid[$procId] }

        [void]$list.Add([pscustomobject]@{
            Name     = $nm
            Pid      = $procId
            PrioBase = $pb
            Cpu      = $c
            Mem      = $m
            Gpu      = $gv
            Vram     = $vv
        })
    }

    # 空闲进程（任务管理器口径）：CPU = 100 - 总使用率，PID 0，优先级空闲
    $idleCpu = 100.0 - $TotalUsage
    if ($idleCpu -lt 0) { $idleCpu = 0 }
    if ($idleCpu -gt 100) { $idleCpu = 100 }
    [void]$list.Add([pscustomobject]@{
        Name     = 'IDLE'
        Pid      = 0
        PrioBase = 0
        Cpu      = $idleCpu
        Mem      = 0.0
        Gpu      = 0.0
        Vram     = 0.0
    })

    $script:Procs = $list
}

function Get-Snapshot {
    $__sw = [Diagnostics.Stopwatch]::StartNew()
    if ($script:Primed) {
        $script:Primed = $false
    } else {
        Invoke-Collect
    }
    $script:Prof.collect += $__sw.Elapsed.TotalMilliseconds

    $__sw.Restart()
    $usage = [SysMonPdh]::Read($script:CtrTime)
    $perf  = [SysMonPdh]::Read($script:CtrPerf)
    $freq  = @{}
    if ($script:CtrFreq) { $freq = [SysMonPdh]::Read($script:CtrFreq) }
    $script:Prof.reads += $__sw.Elapsed.TotalMilliseconds

    $now = Get-Date
    if (($now - $script:GpuAt).TotalMilliseconds -ge $GpuInterval) {
        $__sw.Restart()
        Update-Gpu
        $script:Prof.gpu += $__sw.Elapsed.TotalMilliseconds
        $script:GpuAt = $now
    }
    if (($now - $script:TempAt).TotalMilliseconds -ge 1000) {
        $__sw.Restart()
        Update-Temperature
        $script:Prof.temp += $__sw.Elapsed.TotalMilliseconds
        $script:TempAt = $now
    }

    $total = 0.0
    if ($usage.ContainsKey('_Total')) { $total = $usage['_Total'] }
    elseif ($usage.ContainsKey('0,_Total')) { $total = $usage['0,_Total'] }

    $cores = New-Object System.Collections.ArrayList
    $sum = 0.0
    $usageSum = 0.0
    $peak = 0.0
    foreach ($c in $script:CoreList) {
        $u = 0.0
        if ($usage.ContainsKey($c.Name)) { $u = $usage[$c.Name] }
        $pp = 0.0
        if ($perf.ContainsKey($c.Name)) { $pp = $perf[$c.Name] }
        $base = $script:NominalP
        $est = $false
        if ($script:Hybrid -and $c.Eff -eq 0) {
            # Processor Frequency 在混合 Intel 上对 E 核也返回封装标称值，
            # 不能作为 E 核基频；必须优先使用 EBase（或 -ECoreBaseMHz）。
            $base = $script:EBase
            $est = $true
        } elseif ($freq.ContainsKey($c.Name) -and [double]$freq[$c.Name] -gt 0) {
            $base = [double]$freq[$c.Name]
        }
        $mhz = $pp * $base / 100.0
        if ($mhz -lt 0) { $mhz = 0.0 }
        if ($script:MaxTurbo -and [double]$script:MaxTurbo -gt 0 -and $mhz -gt [double]$script:MaxTurbo) {
            $mhz = [double]$script:MaxTurbo
        }
        $sum += $mhz
        $usageSum += $u
        if ($mhz -gt $peak) { $peak = $mhz }
        [void]$cores.Add([pscustomobject]@{
            Label = $c.Label
            Usage = $u
            Mhz   = $mhz
            Est   = $est
        })
    }
    $avg = if ($cores.Count -gt 0) { $sum / $cores.Count } else { 0.0 }
    $usageAvg = if ($cores.Count -gt 0) { $usageSum / $cores.Count } else { 0.0 }
    # Task Manager's "Speed" is _Total % Processor Performance × base, not the
    # arithmetic mean of all logical processors (E cores pull that mean down).
    $speedMhz = $avg
    $perfTotal = $null
    foreach ($k in '_Total', '0,_Total') {
        if ($perf.ContainsKey($k)) { $perfTotal = [double]$perf[$k]; break }
    }
    $speedBase = $script:NominalP
    foreach ($k in '_Total', '0,_Total') {
        if ($freq.ContainsKey($k) -and [double]$freq[$k] -gt 0) { $speedBase = [double]$freq[$k]; break }
    }
    if ($perfTotal -ne $null -and $perfTotal -gt 0) { $speedMhz = $perfTotal * $speedBase / 100.0 }
    if ($speedMhz -lt 0) { $speedMhz = 0.0 }
    if ($script:MaxTurbo -and [double]$script:MaxTurbo -gt 0 -and $speedMhz -gt [double]$script:MaxTurbo) {
        $speedMhz = [double]$script:MaxTurbo
    }
    # 极少数启动帧可能拿不到 _Total，但每核数据有效；用每核均值兜底，避免显示 0%。
    if ($cores.Count -gt 0 -and $total -le 0 -and $usageAvg -gt 0) { $total = $usageAvg }
    if ($total -lt 0) { $total = 0.0 }
    if ($total -gt 100) { $total = 100.0 }

    [void]$script:History.Add($total)
    while ($script:History.Count -gt $script:HistoryMax) { $script:History.RemoveAt(0) }

    $__sw.Restart()
    $mem = [SysMonMem]::Read()
    $script:Prof.mem += $__sw.Elapsed.TotalMilliseconds

    # 进程表按最少 1 秒采样一次
    if (($now - $script:ProcAt).TotalMilliseconds -ge [Math]::Max(1000, $Interval)) {
        $__sw.Restart()
        Update-ProcessList $total
        $script:Prof.procs += $__sw.Elapsed.TotalMilliseconds
        $script:ProcAt = $now
    }

    return [pscustomobject]@{
        Time        = $now
        TotalUsage  = $total
        Cores       = $cores
        AvgMhz      = $avg
        SpeedMhz    = $speedMhz
        PeakMhz     = $peak
        Temp        = $script:Temp
        MemTotal    = [double]$mem.ullTotalPhys
        MemUsed     = [double]($mem.ullTotalPhys - $mem.ullAvailPhys)
        CommitTotal = [double]$mem.ullTotalPageFile
        CommitUsed  = [double]($mem.ullTotalPageFile - $mem.ullAvailPageFile)
        MemLoad     = [double]$mem.dwMemoryLoad
        Gpu         = $script:Gpu
        History     = @($script:History)
        Procs       = $script:Procs
        MaxTurbo    = $script:MaxTurbo
        RamType     = $script:RamType
        RamSpeed    = $script:RamSpeed
    }
}

# ======================================================================
#  7. 渲染辅助
# ======================================================================
function Format-GB([double]$bytes) {
    return ('{0:0.0}' -f ($bytes / 1073741824.0))
}

function Get-RoundedValue {
    param($Value, [int]$Digits = 1)
    if ($null -eq $Value) { return $null }
    return [Math]::Round([double]$Value, $Digits)
}

function Format-FreqShort([double]$mhz) {
    if ($mhz -le 0) { return '--' }
    if ($mhz -ge 1000) { return ('{0:0.00} GHz' -f ($mhz / 1000.0)) }
    return ('{0:0} MHz' -f $mhz)
}

function Format-Temp($t) {
    if ($t -eq $null) { return '--' + $script:DegChar + 'C' }
    return ('{0:0.0}' -f [double]$t) + $script:DegChar + 'C'
}

function New-Spark([double[]]$vals) {
    if ($vals.Count -eq 0) { return '' }
    $sb = New-Object System.Text.StringBuilder
    foreach ($v in $vals) {
        $x = [Math]::Max(0.0, [Math]::Min(99.999, $v))
        $i = [int][Math]::Floor($x / 100.0 * 8.0)
        if ($i -gt 7) { $i = 7 }
        [void]$sb.Append($script:SparkChars[$i])
    }
    return $sb.ToString()
}

$script:AnsiRe = [regex]'\x1b\[[0-9;?]*[A-Za-z]'

function Limit-Line {
    param([string]$s, [int]$max, [switch]$Pad)
    if ($max -le 0) { return '' }

    $plain = $s
    if ($script:UseAnsi) { $plain = $script:AnsiRe.Replace($s, '') }
    # 纯 ASCII 且不超限：最常见的快速路径
    if ($plain.Length -le $max -and -not ($plain -match '[^\x00-\x7F]')) {
        if ($Pad -and $plain.Length -lt $max) { return $s + (' ' * ($max - $plain.Length)) }
        return $s
    }

    # 计算显示宽度（CJK 占 2 列），超限即停止
    $vis = 0
    $n = $plain.Length
    $fits = $true
    for ($i = 0; $i -lt $n; $i++) {
        $code = [int]$plain[$i]
        $cw = 1
        if ($code -ge 0x1100) {
            if (($code -le 0x115F) -or
                ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
                ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
                ($code -ge 0xF900 -and $code -le 0xFAFF) -or
                ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
                ($code -ge 0xFF00 -and $code -le 0xFF60) -or
                ($code -ge 0xFFE0 -and $code -le 0xFFE6)) { $cw = 2 }
        }
        $vis += $cw
        if ($vis -gt $max) { $fits = $false; break }
    }
    if ($fits) {
        if ($Pad -and $vis -lt $max) { return $s + (' ' * ($max - $vis)) }
        return $s
    }

    # 确实超宽：输出按列截断的纯文本（极端窄屏才会发生）
    $sb = New-Object System.Text.StringBuilder
    $vis = 0
    for ($i = 0; $i -lt $n; $i++) {
        $code = [int]$plain[$i]
        $cw = 1
        if ($code -ge 0x1100) {
            if (($code -le 0x115F) -or
                ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
                ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
                ($code -ge 0xF900 -and $code -le 0xFAFF) -or
                ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
                ($code -ge 0xFF00 -and $code -le 0xFF60) -or
                ($code -ge 0xFFE0 -and $code -le 0xFFE6)) { $cw = 2 }
        }
        if (($vis + $cw) -gt $max) { break }
        [void]$sb.Append($plain[$i])
        $vis += $cw
    }
    if ($Pad -and $vis -lt $max) { [void]$sb.Append(' ' * ($max - $vis)) }
    return $sb.ToString()
}

function Get-DisplayWidth([string]$s) {
    $w = 0
    for ($i = 0; $i -lt $s.Length; $i++) {
        $code = [int]$s[$i]
        $cw = 1
        if ($code -ge 0x1100) {
            if (($code -le 0x115F) -or
                ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
                ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
                ($code -ge 0xF900 -and $code -le 0xFAFF) -or
                ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
                ($code -ge 0xFF00 -and $code -le 0xFF60) -or
                ($code -ge 0xFFE0 -and $code -le 0xFFE6)) { $cw = 2 }
        }
        $w += $cw
    }
    return $w
}

function Pad-Right([string]$s, [int]$width) {
    $cw = Get-DisplayWidth $s
    if ($cw -ge $width) { return $s }
    return $s + (' ' * ($width - $cw))
}

function Pad-Left([string]$s, [int]$width) {
    $cw = Get-DisplayWidth $s
    if ($cw -ge $width) { return $s }
    return (' ' * ($width - $cw)) + $s
}

function Trunc-Display([string]$s, [int]$width) {
    if ((Get-DisplayWidth $s) -le $width) { return $s }
    $sb = New-Object System.Text.StringBuilder
    $cw = 0
    for ($i = 0; $i -lt $s.Length; $i++) {
        $code = [int]$s[$i]
        $chw = 1
        if ($code -ge 0x1100) {
            if (($code -le 0x115F) -or
                ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
                ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
                ($code -ge 0xF900 -and $code -le 0xFAFF) -or
                ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
                ($code -ge 0xFF00 -and $code -le 0xFF60) -or
                ($code -ge 0xFFE0 -and $code -le 0xFFE6)) { $chw = 2 }
        }
        if (($cw + $chw) -gt ($width - 1)) { break }
        [void]$sb.Append($s[$i])
        $cw += $chw
    }
    return $sb.ToString() + '~'
}

function Format-MemShort([double]$bytes) {
    if ($bytes -ge 107374182400.0) { return ('{0:0}G' -f ($bytes / 1073741824.0)) }
    if ($bytes -ge 1073741824.0) { return ('{0:0.0}G' -f ($bytes / 1073741824.0)) }
    return ('{0:0}M' -f [Math]::Round($bytes / 1048576.0))
}

function Get-ProcRangeReserve([int]$ProcCount, [int]$Scroll) {
    if ($ProcCount -le 0) { return 0 }
    $start = [Math]::Min($ProcCount, [Math]::Max(1, $Scroll + 1))
    $sample = ('{0}-{1}/{2}' -f $start, $ProcCount, $ProcCount)
    # Two spaces keep the keys from touching the right-aligned range.
    return $sample.Length + 2
}

function Get-FooterLines([int]$width, [int]$reserveFirst = 0) {
    if ($width -lt 22) {
        $segs = @('SORT[N/I/P]', '[C/G/M/V]', 'SCROLL[Up/Dn]', '[PgUp/PgDn]', '[Home/End]', 'PAUSE[Space]', 'QUIT[q/Esc]')
    } elseif ($width -lt 32) {
        $segs = @('SORT[N/I/P/C/G/M/V]', 'SCROLL[Up/Dn]', '[PgUp/PgDn/Home/End]', 'PAUSE[Space]', 'QUIT[q/Esc]')
    } else {
        $segs = @(
            'SORT[N/I/P/C/G/M/V]',
            'SCROLL[Up/Dn/PgUp/PgDn/Home/End]',
            'PAUSE[Space]',
            'QUIT[q/Esc]'
        )
    }
    $out = New-Object System.Collections.Generic.List[string]
    $cur = ''
    $lineNo = 0
    foreach ($s in $segs) {
        $limit = if ($lineNo -eq 0) { [Math]::Max(1, $width - $reserveFirst) } else { $width }
        if ($cur -eq '') {
            if ((Get-DisplayWidth $s) -le $limit) {
                $cur = $s
            } else {
                if ($lineNo -eq 0) { [void]$out.Add(''); $lineNo++ }
                $cur = $s
            }
        } elseif ((Get-DisplayWidth ($cur + ' ' + $s)) -le $limit) {
            $cur += ' ' + $s
        } else {
            [void]$out.Add($cur)
            $lineNo++
            $cur = $s
        }
    }
    if ($cur -ne '') { [void]$out.Add($cur) }
    elseif ($out.Count -eq 0) { [void]$out.Add('') }
    return $out
}

function New-CoreCell {
    param($Core, [string]$Tier, [int]$BarW = 8)
    $pct = [Math]::Max(0.0, [Math]::Min(100.0, $Core.Usage))
    $pctStr = ('{0,3:0}%' -f [Math]::Round($pct))
    $freqStr = '    --'
    if ($Core.Mhz -gt 0) {
        if ($Core.Mhz -ge 1000) { $freqStr = ('{0,5:0.00}G' -f ($Core.Mhz / 1000.0)) }
        else { $freqStr = ('{0,5:0}M' -f [Math]::Round($Core.Mhz)) }
        if ($Core.Est) { $freqStr = '~' + $freqStr.Substring(1) }
    }

    if ($Tier -eq 'tiny') {
        $plain = $Core.Label.PadRight(4) + $pctStr
        if (-not $script:UseAnsi) { return @{ S = $plain; L = 8 } }
        $col = Get-UsageColor $pct
        return @{ S = ($script:CDim + $Core.Label.PadRight(4) + $script:CReset + $col + $pctStr + $script:CReset); L = 8 }
    }

    if ($Tier -eq 'compact') {
        $plain = $Core.Label.PadRight(4) + $pctStr + ' ' + $freqStr
        if (-not $script:UseAnsi) { return @{ S = $plain; L = 15 } }
        $col = Get-UsageColor $pct
        return @{
            S = ($script:CDim + $Core.Label.PadRight(4) + $script:CReset + $col + $pctStr + $script:CReset + ' ' + $script:CDim + $freqStr + $script:CReset)
            L = 15
        }
    }

    if ($BarW -lt 1) { $BarW = 1 }
    $bar = New-Bar $pct $BarW
    $plain = $Core.Label.PadRight(4) + $bar + ' ' + $pctStr + ' ' + $freqStr
    $cellW = 16 + $BarW
    if (-not $script:UseAnsi) { return @{ S = $plain; L = $cellW } }
    $col = Get-UsageColor $pct
    return @{
        S = ($script:CDim + $Core.Label.PadRight(4) + $script:CReset + $col + $bar + $script:CReset + ' ' + $col + $pctStr + $script:CReset + ' ' + $script:CDim + $freqStr + $script:CReset)
        L = $cellW
    }
}

function Select-Tier {
    param($Size, [int]$CoreN, [bool]$GpuActive, [int]$ProcCount = 0, [int]$Scroll = 0)
    $w = $Size.W
    $h = $Size.H
    $tiers = @(
        @{ Name = 'full';    CellW = 26; Gap = 3 },
        @{ Name = 'compact'; CellW = 15; Gap = 3 },
        @{ Name = 'tiny';    CellW = 8;  Gap = 2 }
    )
    if ($Compact) { $tiers = @($tiers[1], $tiers[2]) }

    # 标题1 + 标题后空行1 + 分隔线4（每条线后加一个空行）+ 汇总5 + 表头1 + 页脚(按宽度折行)
    # target 5 是进程区预算；表底分隔线再占 1 行，因此可见进程比原来少 1 行。
    $rangeReserve = Get-ProcRangeReserve $ProcCount $Scroll
    $fixed = 1 + 1 + 4 + 5 + 1 + @(Get-FooterLines $w $rangeReserve).Count
    $target = 5
    foreach ($t in $tiers) {
        if ($t.CellW -gt $w) { continue }
        $perRow = [int][Math]::Floor(($w + $t.Gap) / ($t.CellW + $t.Gap))
        # 至少每行 2 个核心，避免窄屏下每核独占一整行
        if ($perRow -lt 2) { continue }
        $rows = [int][Math]::Ceiling($CoreN / $perRow)
        if (($h - $fixed - $rows) -ge $target) { return $t }
    }
    return $tiers[$tiers.Count - 1]
}

function Build-Frame {
    param($Snap, $Size, $Tier)

    $w = $Size.W
    $h = $Size.H
    $lines = New-Object System.Collections.Generic.List[string]
    $g = $Snap.Gpu

    # 标题：CPU 规格 → GPU 型号 → 时间
    if ($w -lt 30) {
        $title = ' isSlow  ' + $script:CoreCount + 'C/' + $script:ThreadCount + 'T'
    } else {
        $title = ' isSlow  ' + $script:CpuShort + '  ' + $script:CoreCount + 'C/' + $script:ThreadCount + 'T'
        $gpuName = ''
        if ($g.Name) {
            $gpuName = ([string]$g.Name -replace '^NVIDIA\s+', '' -replace '^GeForce\s+', '').Trim()
        }
        if ($gpuName -and $w -ge 44) {
            $room = $w - (Get-DisplayWidth $title) - 2
            if ($room -ge 8) {
                $title += '  ' + (Trunc-Display $gpuName ([Math]::Min($room, 36)))
            }
        }
        # 窄屏省略时间，给右侧的进程范围留出空间
        if ($Tier.Name -ne 'tiny' -and $w -ge 50) {
            $timeSeg = '   ' + $Snap.Time.ToString('HH:mm:ss')
            if ((Get-DisplayWidth $title) + (Get-DisplayWidth $timeSeg) -le $w) { $title += $timeSeg }
        }
    }
    [void]$lines.Add($title)
    [void]$lines.Add('')

    # ---- 每核网格（最上面）：从上到下、从左到右（列优先）----
    # 高度预算：标题1 + 标题后空行1 + 分隔线4（每条线后加一个空行）+ 汇总5 + 表头1 + 页脚(动态)
    # minProc 3 是进程行预算；表底分隔线另占 1 行，整帧高度不变。
    $procTotal = if ($Snap.Procs) { [int]$Snap.Procs.Count } else { 0 }
    $rangeReserve = Get-ProcRangeReserve $procTotal $script:Scroll
    $footerLines = @(Get-FooterLines $w $rangeReserve)
    $fixed = 1 + 1 + 4 + 5 + 1 + $footerLines.Count
    $minProc = 3
    $avail = $h - $fixed
    if ($avail -lt ($minProc + 1)) { $minProc = [Math]::Max(1, $avail - 1) }
    $maxCores = [Math]::Max(1, $avail - $minProc)

    $count = $Snap.Cores.Count
    $gap = $Tier.Gap
    if ($Tier.Name -eq 'full') {
        # 所有核的百分比条统一 10 格；不再按宽度拉长，也不强求与进程表同宽。
        $barW = 10
        $cellW = 16 + $barW
        $cols = [int][Math]::Floor(($w + $gap) / ($cellW + $gap))
        if ($cols -lt 1) { $cols = 1 }
        $rows = [int][Math]::Ceiling($count / $cols)
    } else {
        $cols = [int][Math]::Floor(($w + $gap) / ($Tier.CellW + $gap))
        if ($cols -lt 1) { $cols = 1 }
        $rows = [int][Math]::Ceiling($count / $cols)
        $cellW = $Tier.CellW
        $barW = 0
    }
    $extra = 0

    $coreRows = New-Object System.Collections.Generic.List[string]
    for ($r = 0; $r -lt $rows; $r++) {
        $sb = New-Object System.Text.StringBuilder
        $first = $true
        for ($c = 0; $c -lt $cols; $c++) {
            $idx = $c * $rows + $r
            if ($idx -ge $count) { continue }
            if (-not $first) {
                $gGap = $gap
                if (($c - 1) -lt $extra) { $gGap++ }
                [void]$sb.Append(' ' * $gGap)
            }
            $cell = New-CoreCell $Snap.Cores[$idx] $Tier.Name $barW
            [void]$sb.Append($cell.S)
            $first = $false
        }
        [void]$coreRows.Add($sb.ToString())
    }

    if ($coreRows.Count -gt $maxCores) {
        $keep = [Math]::Max(0, $maxCores - 1)
        $shown = 0
        for ($rr = 0; $rr -lt $keep; $rr++) {
            for ($cc = 0; $cc -lt $cols; $cc++) {
                if (($cc * $rows + $rr) -lt $count) { $shown++ }
            }
        }
        $kept = New-Object System.Collections.Generic.List[string]
        for ($k = 0; $k -lt $keep; $k++) { [void]$kept.Add($coreRows[$k]) }
        [void]$kept.Add(' ... +' + ($count - $shown) + ' CORES')
        $coreRows = $kept
    }
    foreach ($r in $coreRows) { [void]$lines.Add($r) }
    [void]$lines.Add($script:SepChar * $w)
    [void]$lines.Add('')

    # ---- 汇总（每核之后）：CPU / GPU / 显存 / 内存 / 提交 ----
    # 统一列：标签 7 列 + 等长条 + 百分比 4 列 + 主值列 + 附加信息列。
    # 汇总内部逐列对齐。
    $u = $Snap.TotalUsage
    $tempStr = Format-Temp $Snap.Temp
    if ($Snap.Temp -ne $null -and $script:TempSource -eq 'ACPI') { $tempStr += ' ACPI' }
    $gu = if ($g.Util -ne $null) { [double]$g.Util } else { $null }
    $gt = if ($g.Temp -ne $null) { [double]$g.Temp } else { $null }
    $gp = if ($g.Power -ne $null) { [double]$g.Power } else { $null }
    $gclk = if ($g.Clk -ne $null) { [double]$g.Clk } else { $null }
    $gmax = if ($g.MaxClk -ne $null) { [double]$g.MaxClk } else { $null }
    $memPct = if ($Snap.MemTotal -gt 0) { $Snap.MemUsed / $Snap.MemTotal * 100.0 } else { 0.0 }
    $cPct = if ($Snap.CommitTotal -gt 0) { $Snap.CommitUsed / $Snap.CommitTotal * 100.0 } else { 0.0 }
    $mp = $null
    if ($g.MemTotal -ne $null -and [double]$g.MemTotal -gt 0 -and $g.MemUsed -ne $null) {
        $mp = [double]$g.MemUsed / [double]$g.MemTotal * 100.0
    }

    $cpuNow = $Snap.SpeedMhz / 1000.0
    $cpuMax = if ($Snap.MaxTurbo -ne $null -and [double]$Snap.MaxTurbo -gt 0) { [double]$Snap.MaxTurbo / 1000.0 } else { $null }

    if ($w -ge 53) {
        $longFmt = ($w -ge 70)
        if ($longFmt) {
            $cpuV = ('{0:0.00} GHz' -f $cpuNow)
            $cpuX = ''
            if ($cpuMax -ne $null) { $cpuX = 'Max ' + ('{0:0.00} GHz' -f $cpuMax) }
            if ($cpuX) { $cpuX += '  ' }
            $cpuX += $tempStr
            if ($w -ge 118 -and $Snap.History.Count -ge 8) { $cpuX += '  ' + (New-Spark $Snap.History) }

            $gpuV = '--'
            if ($gclk -ne $null) {
                $gpuV = ('{0:0} MHz' -f $gclk)
            } elseif (-not $g.Active) { $gpuV = 'NO NVIDIA SENSOR' }
            $gpuX = ''
            if ($gmax -ne $null) { $gpuX = 'Max ' + ('{0:0} MHz' -f $gmax) }
            if ($gt -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += Format-Temp $gt
            }
            if ($gp -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += ('{0:0.0} W' -f $gp)
            }

            $vramV = '--'
            if ($g.MemUsed -ne $null -and $g.MemTotal -ne $null) {
                $vramV = ('{0:0}/{1:0} MB' -f [double]$g.MemUsed, [double]$g.MemTotal)
            }
            $vramX = ''
            if ($g.MemClk -ne $null) {
                $vramX = if ($g.MaxMemClk -ne $null) { ('{0:0}/{1:0} MHz' -f [double]$g.MemClk, [double]$g.MaxMemClk) } else { ('{0:0} MHz' -f [double]$g.MemClk) }
            }

            $memV = (Format-GB $Snap.MemUsed) + '/' + (Format-GB $Snap.MemTotal) + ' GB'
            $memX = ''
            if ($Snap.RamType -and $Snap.RamSpeed -gt 0) { $memX = $Snap.RamType + '-' + $Snap.RamSpeed }
            elseif ($Snap.RamSpeed -gt 0) { $memX = $Snap.RamSpeed + ' MT/s' }

            $comV = (Format-GB $Snap.CommitUsed) + '/' + (Format-GB $Snap.CommitTotal) + ' GB'
            $comX = ''
        } else {
            $cpuV = ('{0:0.00}G' -f $cpuNow)
            $cpuX = ''
            if ($cpuMax -ne $null) { $cpuX = 'Max ' + ('{0:0.00}G' -f $cpuMax) }
            if ($cpuX) { $cpuX += '  ' }
            $cpuX += $tempStr

            $gpuV = '--'
            if ($gclk -ne $null) {
                $gpuV = ('{0:0}M' -f $gclk)
            } elseif (-not $g.Active) { $gpuV = 'NO NVIDIA SENSOR' }
            $gpuX = ''
            if ($gmax -ne $null) { $gpuX = 'Max ' + ('{0:0}M' -f $gmax) }
            if ($gt -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += Format-Temp $gt
            }
            if ($gp -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += ('{0:0.0}W' -f $gp)
            }
            if ($w -lt 30) { $cpuX = ''; $gpuX = '' }
            if (-not $g.Active -and $w -lt 52) { $gpuV = 'NO GPU' }

            $vramV = '--'
            if ($g.MemUsed -ne $null -and $g.MemTotal -ne $null) {
                $vramV = ('{0:0}/{1:0}M' -f [double]$g.MemUsed, [double]$g.MemTotal)
            }
            $vramX = ''
            if ($g.MemClk -ne $null) {
                $vramX = if ($g.MaxMemClk -ne $null) { ('{0:0}/{1:0}M' -f [double]$g.MemClk, [double]$g.MaxMemClk) } else { ('{0:0}M' -f $g.MemClk) }
            }

            $memV = (Format-GB $Snap.MemUsed) + '/' + (Format-GB $Snap.MemTotal) + 'G'
            $memX = ''
            if ($Snap.RamType -and $Snap.RamSpeed -gt 0) {
                $memX = if ($w -ge 51) { $Snap.RamType + '-' + $Snap.RamSpeed } else { [string]$Snap.RamSpeed }
            } elseif ($Snap.RamSpeed -gt 0) { $memX = [string]$Snap.RamSpeed }
            $comV = (Format-GB $Snap.CommitUsed) + '/' + (Format-GB $Snap.CommitTotal) + 'G'
            $comX = ''
        }

        # 主值列宽按实际最长值动态计算，避免旧版 20 格留下的大段空白。
        $valW = 2
        foreach ($v in @($cpuV, $gpuV, $vramV, $memV, $comV)) {
            $dw = Get-DisplayWidth $v
            if ($dw -gt $valW) { $valW = $dw }
        }

        # 所有汇总条统一 10 格；不再按宽度拉长/对齐。
        $sumBarW = 10
        if ($w -lt 30) { $cpuX = ''; $gpuX = '' }

        $sumRows = @(
            @{ L = 'CPU';    P = $u;      V = $cpuV;  X = $cpuX },
            @{ L = 'GPU';    P = $gu;     V = $gpuV;  X = $gpuX },
            @{ L = 'VRAM';   P = $mp;     V = $vramV; X = $vramX },
            @{ L = 'MEM';    P = $memPct; V = $memV;  X = $memX },
            @{ L = 'COMMIT'; P = $cPct;   V = $comV;  X = $comX }
        )
        foreach ($row in $sumRows) {
            $vText = if ($row.L -eq 'CPU' -or $row.L -eq 'GPU') { Pad-Right $row.V $valW } else { Pad-Left $row.V $valW }
            $bar = if ($row.P -eq $null) { ' ' * $sumBarW } else { New-Bar $row.P $sumBarW }
            $pct = if ($row.P -eq $null) { '  --' } else { '{0,3:0}%' -f [Math]::Round($row.P) }
            $line = ' ' + ([string]$row.L).PadRight(7) + $bar + ' ' + $pct + '  ' +
                    $vText + '  ' + $row.X
            if ($row.X -and (Get-DisplayWidth $line) -gt $w) {
                $shortX = ''
                if ($row.L -eq 'CPU') { $shortX = $tempStr }
                elseif ($row.L -eq 'GPU' -and $gt -ne $null) { $shortX = Format-Temp $gt }
                $shortLine = if ($shortX) { ' ' + ([string]$row.L).PadRight(7) + $bar + ' ' + $pct + '  ' + $vText + '  ' + $shortX }
                             else { ' ' + ([string]$row.L).PadRight(7) + $bar + ' ' + $pct + '  ' + $vText }
                if ((Get-DisplayWidth $shortLine) -le $w) { $line = $shortLine }
                else { $line = ' ' + ([string]$row.L).PadRight(7) + $bar + ' ' + $pct + '  ' + $vText }
            }
            [void]$lines.Add($line)
        }
    } else {
        # 极窄屏：无条，保持五行
        $cpuV = ('{0:0.0}G' -f $cpuNow)
        $cpuX = ''
        if ($cpuMax -ne $null) { $cpuX = 'Max ' + ('{0:0.0}G' -f $cpuMax) }
        if ($cpuX) { $cpuX += '  ' }
        $cpuX += $tempStr
        $cpuLine = (' ' + 'CPU'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($u)) + '  ' + $cpuV + '  ' + $cpuX
        if ($cpuX -and (Get-DisplayWidth $cpuLine) -gt $w) {
            $cpuLine = (' ' + 'CPU'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($u)) + '  ' + $cpuV
        }
        [void]$lines.Add($cpuLine)
        $gpuPct = if ($gu -ne $null) { '{0,3:0}%' -f [Math]::Round($gu) } else { '  --' }
        if ($g.Active) {
            $gpuV = if ($gclk -ne $null) { ('{0:0}M' -f $gclk) } else { '--' }
            $gpuX = if ($gmax -ne $null) { 'Max ' + ('{0:0}M' -f $gmax) } else { '' }
            if ($gt -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += Format-Temp $gt
            }
            if ($gp -ne $null) {
                if ($gpuX) { $gpuX += '  ' }
                $gpuX += ('{0:0.0}W' -f $gp)
            }
            $gpuLine = (' ' + 'GPU'.PadRight(7)) + $gpuPct + '  ' + $gpuV
            if ($gpuX) { $gpuLine += '  ' + $gpuX }
            if ($gpuX -and (Get-DisplayWidth $gpuLine) -gt $w) {
                $gpuMax = if ($gmax -ne $null) { 'Max ' + ('{0:0}M' -f $gmax) } else { '' }
                $gpuLine = (' ' + 'GPU'.PadRight(7)) + $gpuPct + '  ' + $gpuV
                if ($gpuMax -and (Get-DisplayWidth ($gpuLine + '  ' + $gpuMax)) -le $w) {
                    $gpuLine += '  ' + $gpuMax
                }
            }
            [void]$lines.Add($gpuLine)
        } else {
            $gpuLine = (' ' + 'GPU'.PadRight(7)) + $gpuPct + '  NO NVIDIA SENSOR'
            if ((Get-DisplayWidth $gpuLine) -gt $w) { $gpuLine = (' ' + 'GPU'.PadRight(7)) + $gpuPct }
            [void]$lines.Add($gpuLine)
        }
        $vramPct = if ($mp -ne $null) { '{0,3:0}%' -f [Math]::Round($mp) } else { '  --' }
        [void]$lines.Add((' ' + 'VRAM'.PadRight(7)) + $vramPct)
        $memLine = (' ' + 'MEM'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($memPct)) + '  ' + (Format-GB $Snap.MemUsed) + '/' + (Format-GB $Snap.MemTotal) + 'G'
        if ((Get-DisplayWidth $memLine) -gt $w) { $memLine = (' ' + 'MEM'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($memPct)) }
        [void]$lines.Add($memLine)
        $comLine = (' ' + 'COMMIT'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($cPct)) + '  ' + (Format-GB $Snap.CommitUsed) + '/' + (Format-GB $Snap.CommitTotal) + 'G'
        if ((Get-DisplayWidth $comLine) -gt $w) { $comLine = (' ' + 'COMMIT'.PadRight(7)) + ('{0,3:0}%' -f [Math]::Round($cPct)) }
        [void]$lines.Add($comLine)
    }
    [void]$lines.Add($script:SepChar * $w)
    [void]$lines.Add('')

    # ---- 进程表（最下面）----
    # 进程表与底部按键栏之间加一行分隔线；该行从进程行中占用，
    # 因此整帧高度不变、可见进程比原来少 1 行。高度不足时优先保留进程行。
    $room = $h - $lines.Count - 1 - $footerLines.Count
    $procSep = if ($room -ge 2) { 1 } else { 0 }
    $procRows = $room - $procSep
    if ($procRows -lt 0) { $procRows = 0 }
    # 单帧模式限制行数，避免 -Once 输出过长；实时模式必须占满屏幕
    if ($script:SingleFrameMode -and $procRows -gt 25) { $procRows = 25 }
    $script:ProcPage = $procRows

    # 进程表按宽度逐列降级：始终保留 NAME/PID/CPU%，宽度足够再增加 MEM/PRIO/GPU/VRAM。
    if ($w -ge 43) {
        $nameW = $w - 38
        $pidW = 6; $prioW = 5; $cpuW = 6; $memW = 5; $gpuW = 5; $vramW = 5
        $showPrio = $true; $showMem = $true; $showGpu = $true; $showVram = $true
    } elseif ($w -ge 37) {
        $nameW = $w - 32
        $pidW = 6; $prioW = 5; $cpuW = 6; $memW = 5; $gpuW = 5; $vramW = 0
        $showPrio = $true; $showMem = $true; $showGpu = $true; $showVram = $false
    } elseif ($w -ge 31) {
        $nameW = $w - 26
        $pidW = 6; $prioW = 5; $cpuW = 6; $memW = 5; $gpuW = 0; $vramW = 0
        $showPrio = $true; $showMem = $true; $showGpu = $false; $showVram = $false
    } elseif ($w -ge 25) {
        $nameW = $w - 20
        $pidW = 6; $prioW = 0; $cpuW = 6; $memW = 5; $gpuW = 0; $vramW = 0
        $showPrio = $false; $showMem = $true; $showGpu = $false; $showVram = $false
    } else {
        $nameW = $w - 14
        $pidW = 6; $prioW = 0; $cpuW = 6; $memW = 0; $gpuW = 0; $vramW = 0
        $showPrio = $false; $showMem = $false; $showGpu = $false; $showVram = $false
    }

    $arrow = if ($script:SortDesc) { 'v' } else { '^' }
    $hName = 'NAME'
    $hPid = 'PID'
    $hPrio = 'PRIO'
    $hCpu = 'CPU%'
    $hMem = 'MEM'
    $hGpu = 'GPU%'
    $hVram = 'VRAM'
    switch ($script:SortKey) {
        'name' { $hName += $arrow }
        'pid'  { $hPid += $arrow }
        'prio' { $hPrio += $arrow }
        'cpu'  { $hCpu += $arrow }
        'gpu'  { $hGpu += $arrow }
        'mem'  { $hMem += $arrow }
        'vram' { $hVram += $arrow }
    }

    $colDefs = @(
        @{ Key = 'name'; Header = $hName; Width = $nameW; Align = 'left' }
        @{ Key = 'pid';  Header = $hPid;  Width = $pidW;  Align = 'right' }
    )
    if ($showPrio) { $colDefs += @{ Key = 'prio'; Header = $hPrio; Width = $prioW; Align = 'left' } }
    $colDefs += @{ Key = 'cpu'; Header = $hCpu; Width = $cpuW; Align = 'right' }
    if ($showMem)  { $colDefs += @{ Key = 'mem';  Header = $hMem;  Width = $memW;  Align = 'right' } }
    if ($showGpu)  { $colDefs += @{ Key = 'gpu';  Header = $hGpu;  Width = $gpuW;  Align = 'right' } }
    if ($showVram) { $colDefs += @{ Key = 'vram'; Header = $hVram; Width = $vramW; Align = 'right' } }

    $headerParts = foreach ($c in $colDefs) {
        if ($c.Align -eq 'right') { Pad-Left $c.Header $c.Width }
        else { Pad-Right $c.Header $c.Width }
    }
    $tableHeader = $headerParts -join ' '
    [void]$lines.Add($tableHeader)

    $tableStart = $lines.Count
    $procs = $Snap.Procs
    if ($procs -eq $null) { $procs = @() }
    $sorted = Get-SortedProcesses $procs

    $maxScroll = [Math]::Max(0, $sorted.Count - $procRows)
    if ($script:Scroll -gt $maxScroll) { $script:Scroll = $maxScroll }
    if ($script:Scroll -lt 0) { $script:Scroll = 0 }

    $shownCount = 0
    for ($i = 0; $i -lt $procRows -and ($script:Scroll + $i) -lt $sorted.Count; $i++) {
        $p = $sorted[$script:Scroll + $i]
        $values = @{
            name = Trunc-Display (Get-ProcDisplayName ([string]$p.Name)) $nameW
            pid  = [string]$p.Pid
            prio = Get-PriorityName $p.PrioBase ($prioW -lt 5)
            cpu  = ('{0:0.0}%' -f $p.Cpu)
            mem  = Format-MemShort $p.Mem
            gpu  = ('{0:0}%' -f $p.Gpu)
            vram = Format-MemShort $p.Vram
        }
        $parts = foreach ($c in $colDefs) {
            $text = [string]$values[$c.Key]
            if ($c.Align -eq 'right') { Pad-Left $text $c.Width }
            else { Pad-Right $text $c.Width }
        }
        [void]$lines.Add($parts -join ' ')
        $shownCount++
    }
    for ($i = $shownCount; $i -lt $procRows; $i++) { [void]$lines.Add('') }
    if ($procs.Count -eq 0 -and $procRows -gt 0) {
        $lines[$tableStart] = ' NO DATA'
    }

    # 进程范围固定放在按键帮助第 1 行最右侧；标题只保留 MAX TURBO 提示。
    $titleLine = $lines[0]
    $suffixes = @()
    if ($Snap.MaxTurbo -eq $null) { $suffixes += 'MAX TURBO N/A (-MaxTurboMHz)' }
    foreach ($sfx in $suffixes) {
        if ((Get-DisplayWidth $titleLine) + 2 + (Get-DisplayWidth $sfx) -le $w) {
            $titleLine += '  ' + $sfx
        }
    }
    $lines[0] = $titleLine

    $rangeText = ''
    if ($sorted.Count -gt 0 -and $shownCount -gt 0) {
        $rangeText = '{0}-{1}/{2}' -f ($script:Scroll + 1), ($script:Scroll + $shownCount), $sorted.Count
    }
    if ($rangeText -and $footerLines.Count -gt 0) {
        $leftW = [Math]::Max(0, $w - $rangeText.Length - 2)
        $help = [string]$footerLines[0]
        if ((Get-DisplayWidth $help) -gt $leftW) { $help = Trunc-Display $help $leftW }
        $footerLines[0] = (Pad-Right $help $leftW) + '  ' + $rangeText
    }

    # 页脚：功能名 + 中括号按键；按宽度自动折行，保证按键完整
    # 分隔线与页脚之间不留空行，保持整帧高度不变。
    if ($procSep -gt 0) {
        [void]$lines.Add($script:SepChar * $w)
    }
    foreach ($fl in $footerLines) { [void]$lines.Add($fl) }

    # 极矮窗口：固定布局可能超过请求高度；优先保留标题、顶部内容和页脚。
    if ($lines.Count -gt $h -and $h -gt 0) {
        $footerCount = [Math]::Min($footerLines.Count, [Math]::Max(0, $h - 1))
        $bodyCount = [Math]::Max(0, $h - 1 - $footerCount)
        $clipped = New-Object System.Collections.Generic.List[string]
        [void]$clipped.Add($lines[0])
        for ($i = 1; $i -le $bodyCount -and $i -lt $lines.Count; $i++) { [void]$clipped.Add($lines[$i]) }
        $footerStart = $lines.Count - $footerCount
        for ($i = $footerStart; $i -lt $lines.Count; $i++) { [void]$clipped.Add($lines[$i]) }
        $lines = $clipped
    }

    $out = New-Object System.Collections.Generic.List[string]
    foreach ($l in $lines) {
        $s = Limit-Line $l $w -Pad:$script:PadLines
        if (-not $script:PadLines) { $s = $s.TrimEnd() }
        [void]$out.Add($s)
    }
    return $out
}

# ======================================================================
#  8. 主循环
# ======================================================================
$script:PlainMode = $Once -or $script:IsRedirected
$interactive = (-not $script:PlainMode) -and (-not $script:IsInputRedirected)

if ($Log) {
    $iw = 0; $ih = 0
    try { [void][SysMonOut]::Info([ref]$iw, [ref]$ih) } catch { }
    $cw = ''; $ch = ''
    try { $cw = [Console]::WindowWidth; $ch = [Console]::WindowHeight } catch { }
    Write-Diag ('start pid=' + $PID + ' ps=' + $PSVersionTable.PSVersion + ' edition=' + $PSVersionTable.PSEdition)
    Write-Diag ('env TERM=' + $env:TERM + ' SSH_CONNECTION=' + $env:SSH_CONNECTION + ' SSH_CLIENT=' + $env:SSH_CLIENT + ' SSH_TTY=' + $env:SSH_TTY + ' LINES=' + $env:LINES + ' COLUMNS=' + $env:COLUMNS)
    Write-Diag ('console info=' + $iw + 'x' + $ih + ' detail=' + [SysMonOut]::Detail() + ' consoleWindow=' + $cw + 'x' + $ch + ' redirected=' + $script:IsRedirected + ' canRedraw=' + $script:CanRedraw)
}

function Close-Resources {
    if ($script:Query -ne [IntPtr]::Zero) {
        try { [SysMonPdh]::Close($script:Query) } catch { }
        $script:Query = [IntPtr]::Zero
    }
    if ($script:Lhm) {
        try { $script:Lhm.Computer.Close() } catch { }
        $script:Lhm = $null
    }
}

if ($Json) {
    $snap = Get-Snapshot
    $g = $snap.Gpu
    $perCore = @($snap.Cores | ForEach-Object {
        [ordered]@{
            label         = [string]$_.Label
            usagePercent  = Get-RoundedValue $_.Usage 1
            mhz           = if ($_.Mhz -gt 0) { Get-RoundedValue $_.Mhz 0 } else { $null }
            estimated     = [bool]$_.Est
        }
    })
    $procs = @(Get-SortedProcesses $snap.Procs | ForEach-Object {
            [ordered]@{
                name         = Get-ProcDisplayName ([string]$_.Name)
                pid          = [int]$_.Pid
                priority     = Get-PriorityName $_.PrioBase
                cpuPercent   = Get-RoundedValue $_.Cpu 1
                memoryMB     = Get-RoundedValue ($_.Mem / 1MB) 1
                gpuPercent   = Get-RoundedValue $_.Gpu 1
                vramMB       = Get-RoundedValue ($_.Vram / 1MB) 1
            }
        })
    $obj = [ordered]@{
        schema    = 'isslow.snapshot.v1'
        name      = 'isSlow'
        version   = $script:AppVersion
        timestamp = $snap.Time.ToString('o')
        cpu       = [ordered]@{
            name          = $script:CpuName
            cores         = $script:CoreCount
            threads       = $script:ThreadCount
            usagePercent  = Get-RoundedValue $snap.TotalUsage 1
            avgMhz        = Get-RoundedValue $snap.AvgMhz 0
            speedMhz      = Get-RoundedValue $snap.SpeedMhz 0
            maxTurboMhz   = Get-RoundedValue $snap.MaxTurbo 0
            tempC         = Get-RoundedValue $snap.Temp 1
            tempSource    = $script:TempSource
            perCore       = $perCore
        }
        gpu       = [ordered]@{
            name               = [string]$g.Name
            active             = [bool]$g.Active
            usagePercent       = Get-RoundedValue $g.Util 1
            clockMhz           = Get-RoundedValue $g.Clk 0
            maxClockMhz        = Get-RoundedValue $g.MaxClk 0
            tempC              = Get-RoundedValue $g.Temp 1
            powerW             = Get-RoundedValue $g.Power 1
            memoryUsedMB       = Get-RoundedValue $g.MemUsed 0
            memoryTotalMB      = Get-RoundedValue $g.MemTotal 0
            memoryClockMhz     = Get-RoundedValue $g.MemClk 0
            maxMemoryClockMhz  = Get-RoundedValue $g.MaxMemClk 0
        }
        memory    = [ordered]@{
            usedGB       = Get-RoundedValue ($snap.MemUsed / 1GB) 1
            totalGB      = Get-RoundedValue ($snap.MemTotal / 1GB) 1
            percent      = if ($snap.MemTotal -gt 0) { Get-RoundedValue ($snap.MemUsed / $snap.MemTotal * 100) 1 } else { 0 }
            ramType      = [string]$snap.RamType
            ramSpeed     = $snap.RamSpeed
        }
        commit    = [ordered]@{
            usedGB       = Get-RoundedValue ($snap.CommitUsed / 1GB) 1
            totalGB      = Get-RoundedValue ($snap.CommitTotal / 1GB) 1
            percent      = if ($snap.CommitTotal -gt 0) { Get-RoundedValue ($snap.CommitUsed / $snap.CommitTotal * 100) 1 } else { 0 }
        }
        processes = $procs
    }
    $obj | ConvertTo-Json -Depth 8
    Close-Resources
    return
}

function Write-SingleFrame {
    param($Snap, [int]$W, [int]$H)
    $size = @{ W = $W; H = $H }
    $procCount = if ($Snap.Procs) { [int]$Snap.Procs.Count } else { 0 }
    $tier = Select-Tier $size $Snap.Cores.Count $Snap.Gpu.Active $procCount $script:Scroll
    $script:PadLines = $false
    $script:SingleFrameMode = $true
    try { $frame = Build-Frame $Snap $size $tier } finally { $script:SingleFrameMode = $false }
    Write-Output $frame
}

# 直接写控制台屏幕缓冲区：先整行填空格，再写整行。
# 不经过字符串编码、不经过换行/自动换行、不使用 ANSI 光标序列。
function Write-FrameBuffer {
    param($Frame, [int]$W)
    $n = $Frame.Count
    $rows = [Math]::Max($n, $script:PrevLines)
    for ($i = 0; $i -lt $rows; $i++) {
        [SysMonOut]::BlankRow($i, $W)
        if ($i -lt $n) { [void][SysMonOut]::Row($i, $Frame[$i]) }
    }
    $script:PrevLines = $n
}

# 降级路径：清屏 + 一次性整帧写出（不再做原地定位）。
function Write-FrameClear {
    param($Frame)
    try { [Console]::Clear() } catch { }
    try { $a = 0; $b = 0; [void][SysMonOut]::Info([ref]$a, [ref]$b) } catch { }
    [Console]::Out.Write(($Frame -join "`r`n"))
    $script:PrevLines = $Frame.Count
}

if ($script:PlainMode) {
    $snap = Get-Snapshot
    $w = 120
    if ($Cols -gt 0) { $w = $Cols }
    elseif (-not $script:IsRedirected) { $w = (Get-ConsoleSize).W }
    $h = 999
    if ($Rows -gt 0) { $h = $Rows }
    Write-Diag ('mode=plain size=' + $w + 'x' + $h)
    Write-SingleFrame $snap $w $h
    Close-Resources
    return
}

# 没有真实控制台（IDE 输出窗口、被重定向的宿主等）：只输出一帧，绝不乱刷。
if (-not $script:CanRedraw) {
    $snap = Get-Snapshot
    $w = 100
    if ($Cols -gt 0) { $w = $Cols }
    $h = 999
    if ($Rows -gt 0) { $h = $Rows }
    Write-Diag ('mode=single-fallback size=' + $w + 'x' + $h)
    Write-SingleFrame $snap $w $h
    Write-Output '(Host cannot redraw in place; printed one frame. Use -Once or a real terminal such as Windows Terminal / VS Code / PowerShell 7.)'
    Close-Resources
    return
}

$script:PadLines = $true
$script:PrevLines = 0
$script:RenderMode = if ($ForceClear) { 'clear' } else { 'buffer' }
Write-Diag ('mode=live render=' + $script:RenderMode + ' vt=' + $script:VtCapable)

function Blank-ScreenLive {
    param([int]$W, [int]$H)
    $rows = [Math]::Min($H, 200)
    for ($i = 0; $i -lt $rows; $i++) { [SysMonOut]::BlankRow($i, $W) }
    $script:PrevLines = 0
}

try {
    # 进入备用屏幕：终端的滚动历史不再包含仪表盘，滚轮/向上滚动也不会
    # 把整屏推走；退出时恢复原来的 shell 内容。
    if ($script:VtCapable) {
        try {
            if ([SysMonOut]::AltScreen($true)) {
                $script:AltScreenActive = $true
                try { [Console]::Clear() } catch { }
                try { [SysMonOut]::MoveTo(0, 0) } catch { }
            }
        } catch { $script:AltScreenActive = $false }
    }
    try { [SysMonOut]::Cursor($false) } catch { }

    $last = $null
    $paused = $false
    $quit = $false
    $lastW = -1
    $lastH = -1
    $clock = [Diagnostics.Stopwatch]::StartNew()

    while (-not $quit) {
        $frameStart = $clock.ElapsedMilliseconds
        $size = Get-ConsoleSize

        if ($size.W -ne $lastW -or $size.H -ne $lastH) {
            if ($script:RenderMode -eq 'buffer') { Blank-ScreenLive $size.W $size.H }
            else { try { [Console]::Clear() } catch { } }
            Write-Diag ('size ' + $size.W + 'x' + $size.H + ' ' + [SysMonOut]::Detail())
            $lastW = $size.W
            $lastH = $size.H
        }

        if ($interactive) {
            try {
                while ([Console]::KeyAvailable) {
                    $k = [Console]::ReadKey($true)
                    switch ($k.Key.ToString()) {
                        'Q'         { $quit = $true }
                        'Escape'    { $quit = $true }
                        'Spacebar'  { $paused = -not $paused }
                        'N'         { Set-SortKey 'name' }
                        'I'         { Set-SortKey 'pid' }
                        'P'         { Set-SortKey 'prio' }
                        'C'         { Set-SortKey 'cpu' }
                        'G'         { Set-SortKey 'gpu' }
                        'M'         { Set-SortKey 'mem' }
                        'V'         { Set-SortKey 'vram' }
                        'UpArrow'   { if ($script:Scroll -gt 0) { $script:Scroll-- } }
                        'DownArrow' { $script:Scroll++ }
                        'PageUp'    { $script:Scroll -= [Math]::Max(1, $script:ProcPage); if ($script:Scroll -lt 0) { $script:Scroll = 0 } }
                        'PageDown'  { $script:Scroll += [Math]::Max(1, $script:ProcPage) }
                        'Home'      { $script:Scroll = 0 }
                        'End'       { $script:Scroll = [int]::MaxValue }
                    }
                    if ($quit) { break }
                }
            } catch { }
        }
        if ($quit) { break }

        if (-not $paused -or $last -eq $null) { $last = Get-Snapshot }

        $__sw = [Diagnostics.Stopwatch]::StartNew()
        $procCount = if ($last.Procs) { [int]$last.Procs.Count } else { 0 }
        $tier = Select-Tier $size $last.Cores.Count $last.Gpu.Active $procCount $script:Scroll
        $frame = Build-Frame $last $size $tier
        $script:Prof.build += $__sw.Elapsed.TotalMilliseconds

        if ($paused) {
            $idx = $frame.Count - 1
            $frame[$idx] = (Limit-Line ('[PAUSED]  ' + $frame[$idx].Trim()) $size.W -Pad)
        }

        $__sw.Restart()
        if ($script:RenderMode -eq 'buffer') { Write-FrameBuffer $frame $size.W }
        else { Write-FrameClear $frame }
        $script:Prof.write += $__sw.Elapsed.TotalMilliseconds
        $script:Prof.frames++
        if (($script:Prof.frames % 30) -eq 0) {
            Write-Diag ('frame ' + $script:Prof.frames + ' size=' + $size.W + 'x' + $size.H + ' lines=' + $frame.Count + ' tier=' + $tier.Name + ' procRows=' + $script:ProcPage + ' render=' + $script:RenderMode)
        }

        if ($Duration -gt 0 -and $clock.Elapsed.TotalSeconds -ge $Duration) { break }

        $elapsed = $clock.ElapsedMilliseconds - $frameStart
        $sleepMs = $Interval - $elapsed
        if ($sleepMs -gt 0) { Start-Sleep -Milliseconds ([int]$sleepMs) }
    }
}
finally {
    try { [SysMonOut]::Cursor($true) } catch { }
    if ($script:AltScreenActive) {
        try {
            [SysMonOut]::AltScreen($false) | Out-Null
            Write-Diag ('alt off ' + [SysMonOut]::Detail())
        } catch { }
    } else {
        try {
            $row = $script:PrevLines
            if ($row -lt 0) { $row = 0 }
            $maxRow = 0
            $iw = 0; $ih = 0
            try { if ([SysMonOut]::Info([ref]$iw, [ref]$ih)) { $maxRow = $ih - 1 } } catch { }
            if ($row -gt $maxRow) { $row = $maxRow }
            [SysMonOut]::MoveTo(0, $row)
            [Console]::Out.Write("`n")
        } catch { }
    }
    Write-Diag ('exit frames=' + $script:Prof.frames + ' render=' + $script:RenderMode)
    Close-Resources
    if ($Profile) {
        try {
            $script:Prof['renderMode'] = $script:RenderMode
            $script:Prof | ConvertTo-Json | Set-Content -Path (Join-Path $env:TEMP 'isslow-profile.json') -Encoding UTF8
        } catch { }
    }
}


