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
    [switch]$NoGpu,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
$script:AppVersion = '3.3.4'
$script:Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:Inv = [System.Globalization.CultureInfo]::InvariantCulture

# 平台识别。Windows PowerShell 5.1 没有 $IsWindows，用 $env:OS 最稳。
$script:OnWindows = ($env:OS -eq 'Windows_NT')
$script:OnLinux = (-not $script:OnWindows) -and (Test-Path '/proc/stat')
$script:OnMac = (-not $script:OnWindows) -and (-not $script:OnLinux)
# 仅用于测试/移植验证：允许把 DRM sysfs / proc 根指向假目录。
$script:DrmRoot = if ($env:ISSLLOW_DRM_ROOT) { $env:ISSLLOW_DRM_ROOT } else { '/sys/class/drm' }
$script:ProcRoot = if ($env:ISSLLOW_PROC_ROOT) { $env:ISSLLOW_PROC_ROOT } else { '/proc' }
$script:AsyncGpu = $false

function Get-PlatformDataDir {
    if ($script:OnWindows) {
        $base = $env:LOCALAPPDATA
        if ([string]::IsNullOrWhiteSpace($base)) { $base = Join-Path $HOME 'AppData\Local' }
    } else {
        $base = $env:XDG_STATE_HOME
        if ([string]::IsNullOrWhiteSpace($base)) { $base = Join-Path $HOME '.local/state' }
    }
    return (Join-Path $base 'isslow')
}

function Get-PlatformCacheDir {
    if ($script:OnWindows) {
        $base = $env:LOCALAPPDATA
        if ([string]::IsNullOrWhiteSpace($base)) { $base = Join-Path $HOME 'AppData\Local' }
    } else {
        $base = $env:XDG_CACHE_HOME
        if ([string]::IsNullOrWhiteSpace($base)) { $base = Join-Path $HOME '.cache' }
    }
    return (Join-Path $base 'isslow')
}

function Get-PlatformTempDir { return [System.IO.Path]::GetTempPath() }

$script:LogFile = Join-Path (Get-PlatformDataDir) 'isslow.log'

if ($Version) {
    Write-Output ('isSlow ' + $script:AppVersion)
    return
}

if ($script:OnMac) {
    Write-Error 'isSlow currently supports Windows and Linux only.'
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

isSlow - Windows/Linux system monitor (read-only)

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
  -Log                write size/environment diagnostics to $script:LogFile
  -NoLhm              skip LibreHardwareMonitor probe (Windows)
  -ECoreBaseMHz <m>   E-core base clock, default 0.75 x P-core base (Windows)
  -NoHybrid           treat all cores as P-cores
  -NoVt               disable the alternate screen (VT 1049)
  -ForceInteractive   attempt live mode when output is redirected
  -Profile            write isslow-profile.json to the temp dir on live exit

Keys:
  q / Esc             quit              Space      pause/resume
  N/I/P/C/G/M/V       sort by name/PID/priority/CPU/GPU/memory/VRAM (again = toggle)
  Up/Down             scroll            PgUp/PgDn  page
  Home/End            jump to start/end

Layout: title -> blank -> cores (column-major) -> CPU/GPU/VRAM/MEM/COMMIT -> processes -> separator -> footer
Notes:
  * CPU% uses CPU time / (elapsed x logical processors), matching Windows 11
    24H2+ Task Manager; Linux uses the same formula over /proc/stat.
  * Summary CPU speed uses the Task Manager formula on Windows and the mean
    current core frequency on Linux; per-core frequencies are separate.
    P labels are logical threads; counts vary by CPU topology. E-core
    estimates use ~.
  * The process range (for example 1-10/410) is right-aligned on footer
    line 1; key help wraps to the next lines when needed.
  * Max turbo comes from the CPU/OS frequency tables, with cpu-turbo.json as
    a fallback; unknown models show --.
  * The first frame/one-shot primes counters for about 1 s; live sampling
    reuses at least a 250 ms window even with a smaller -Interval.
  * Temperature sources that are not package sensors are labelled.
  * Process MEM is the working set / resident set (private + shared), not
    Task Manager's default private working set; process GPU% is the busiest
    engine.
  * GPU summary: NVIDIA GPUs read nvidia-smi; AMD/Intel and other WDDM
    adapters read WDDM utilization/VRAM. Every detected GPU is listed; with
    multiple GPUs each gets its own GPU1/VRAM1, GPU2/VRAM2, ... rows.
  * Narrow terminals drop MEM/PRIO/GPU/VRAM table columns; NAME/PID/CPU% stay.

"@)
    return
}

# ======================================================================
#  1. 原生接口（PDH / GlobalMemoryStatusEx / CPU 拓扑 / 控制台 VT）
#     仅 Windows；Linux 使用 /proc + sysfs + ANSI。
# ======================================================================
if ($script:OnWindows) {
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
    // 不加 NOCAP100 时 PDH 会把百分比计数器截断在 100；
    // \Process V2 % Processor Time 是按单核归一化的（多核进程可超过 100），
    // 截断后再除以逻辑处理器数会把多线程进程错误地压到 100/N%。
    private const uint FMT_NOCAP100 = 0x00008000;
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
        int rc = PdhGetFormattedCounterArrayW(counter, FMT_DOUBLE | FMT_NOCAP100, ref size, out count, IntPtr.Zero);
        if (rc != MORE_DATA || size == 0) return d;
        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try
        {
            rc = PdhGetFormattedCounterArrayW(counter, FMT_DOUBLE | FMT_NOCAP100, ref size, out count, buf);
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

public class GpuAdapterInfo
{
    public string Description;
    public string LuidKey;
    public string VendorHex;
    public string DeviceHex;
    public uint VendorId;
    public uint DeviceId;
    public uint Flags;
    public ulong DedicatedVideoMemory;
    public ulong DedicatedSystemMemory;
    public ulong SharedSystemMemory;
}

public static class SysMonGpu
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DXGI_ADAPTER_DESC1
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
        public uint VendorId;
        public uint DeviceId;
        public uint SubSysId;
        public uint Revision;
        public UIntPtr DedicatedVideoMemory;
        public UIntPtr DedicatedSystemMemory;
        public UIntPtr SharedSystemMemory;
        public long AdapterLuid;
        public uint Flags;
    }

    [ComImport, Guid("770aae78-f26f-4dba-a829-253c83d1b387"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDXGIFactory1
    {
        int SetPrivateData();
        int SetPrivateDataInterface();
        int GetPrivateData();
        int GetParent();
        int EnumAdapters(uint index, out IntPtr adapter);
        int MakeWindowAssociation();
        int GetWindowAssociation();
        int CreateSwapChain();
        int CreateSoftwareAdapter();
        int EnumAdapters1(uint index, out IntPtr adapter);
    }

    [ComImport, Guid("29038f61-3839-4626-91fd-086879011a05"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDXGIAdapter1
    {
        int SetPrivateData();
        int SetPrivateDataInterface();
        int GetPrivateData();
        int GetParent();
        int EnumOutputs(uint index, out IntPtr output);
        int GetDesc();
        int CheckInterfaceSupport();
        int GetDesc1(out DXGI_ADAPTER_DESC1 desc);
    }

    [DllImport("dxgi.dll")]
    private static extern int CreateDXGIFactory1(ref Guid riid, out IntPtr factory);

    public static GpuAdapterInfo[] ListAdapters()
    {
        var list = new List<GpuAdapterInfo>();
        try
        {
            Guid iid = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
            IntPtr factoryPtr;
            if (CreateDXGIFactory1(ref iid, out factoryPtr) != 0 || factoryPtr == IntPtr.Zero) return list.ToArray();
            try
            {
                var factory = (IDXGIFactory1)Marshal.GetObjectForIUnknown(factoryPtr);
                for (uint i = 0; i < 32; i++)
                {
                    IntPtr adapterPtr;
                    int rc;
                    try { rc = factory.EnumAdapters1(i, out adapterPtr); }
                    catch { break; }
                    if (rc != 0 || adapterPtr == IntPtr.Zero) break;
                    try
                    {
                        var adapter = (IDXGIAdapter1)Marshal.GetObjectForIUnknown(adapterPtr);
                        DXGI_ADAPTER_DESC1 d;
                        if (adapter.GetDesc1(out d) == 0)
                        {
                            uint low = unchecked((uint)(d.AdapterLuid & 0xffffffffL));
                            uint high = unchecked((uint)(((ulong)d.AdapterLuid) >> 32));
                            GpuAdapterInfo info = new GpuAdapterInfo();
                            info.Description = d.Description ?? "";
                            info.VendorId = d.VendorId;
                            info.DeviceId = d.DeviceId;
                            info.VendorHex = d.VendorId.ToString("x4");
                            info.DeviceHex = d.DeviceId.ToString("x4");
                            info.Flags = d.Flags;
                            info.DedicatedVideoMemory = d.DedicatedVideoMemory.ToUInt64();
                            info.DedicatedSystemMemory = d.DedicatedSystemMemory.ToUInt64();
                            info.SharedSystemMemory = d.SharedSystemMemory.ToUInt64();
                            info.LuidKey = string.Format("luid_0x{0:x8}_0x{1:x8}", high, low);
                            list.Add(info);
                        }
                    }
                    catch { }
                }
            }
            catch { }
        }
        catch { }
        return list.ToArray();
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

# --- 控制台抽象：Windows 直写屏幕缓冲区；Linux 使用 ANSI ---
$script:EscS = [string]$script:E

function Get-ConsoleInfoRaw {
    $w = 0; $h = 0
    if ($script:OnWindows) {
        try { if ([SysMonOut]::Info([ref]$w, [ref]$h)) { return @{ W = $w; H = $h } } } catch { }
    } else {
        try { $w = [Console]::WindowWidth; $h = [Console]::WindowHeight } catch { }
        if ($w -le 0) { $w = [int]$env:COLUMNS }
        if ($h -le 0) { $h = [int]$env:LINES }
    }
    return @{ W = $w; H = $h }
}

function Get-ConsoleDetail {
    if ($script:OnWindows) {
        try { return [SysMonOut]::Detail() } catch { return 'info-fail' }
    }
    $c = Get-ConsoleInfoRaw
    return ('console={0}x{1} term={2}' -f $c.W, $c.H, $env:TERM)
}

function Write-Ansi([string]$Text) {
    try { [Console]::Out.Write($Text); [Console]::Out.Flush() } catch { }
}

function Set-ConsoleCursor([bool]$Visible) {
    if ($script:OnWindows) {
        try { [SysMonOut]::Cursor($Visible) } catch { }
        return
    }
    $seq = if ($Visible) { '[?25h' } else { '[?25l' }
    Write-Ansi ($script:EscS + $seq)
}

function Clear-ConsoleScreen {
    if ($script:OnWindows) { try { [Console]::Clear() } catch { } }
    else { Write-Ansi ($script:EscS + '[2J' + $script:EscS + '[H') }
}

function Move-ConsoleTo([int]$X, [int]$Y) {
    if ($script:OnWindows) {
        try { [SysMonOut]::MoveTo($X, $Y) } catch { }
    } else {
        Write-Ansi ($script:EscS + '[' + ($Y + 1) + ';' + ($X + 1) + 'H')
    }
}

function Enter-ConsoleAltScreen {
    if ($script:OnWindows) {
        try { return [SysMonOut]::AltScreen($true) } catch { return $false }
    }
    Write-Ansi ($script:EscS + '[?1049h' + $script:EscS + '[2J' + $script:EscS + '[H')
    return $true
}

function Exit-ConsoleAltScreen {
    if ($script:OnWindows) {
        try { return [SysMonOut]::AltScreen($false) } catch { return $false }
    }
    Write-Ansi ($script:EscS + '[?1049l')
    return $true
}

$script:CanRedraw = $false
if (-not $script:RealOutRedirected) {
    $ci = Get-ConsoleInfoRaw
    if ($ci.W -gt 0 -and $ci.H -gt 0) { $script:CanRedraw = $true }
    elseif (-not $script:OnWindows -and $env:TERM -and $env:TERM -ne 'dumb') {
        # 某些 PTY/SSH 客户端在首次查询时返回 0x0；只要不是重定向就按终端处理。
        $script:CanRedraw = $true
    }
}

# 备用屏幕能力：Windows 优先 Win32 VT；Linux 终端默认支持 ANSI 1049。
$script:VtCapable = $false
if ($script:CanRedraw) {
    if ($script:OnWindows) {
        try { $script:VtCapable = [SysMonOut]::EnableVt() } catch { $script:VtCapable = $false }
        if (-not $script:VtCapable) {
            $termName = ''
            try { $termName = [string]$env:TERM } catch { }
            if ($env:WT_SESSION -or $termName -match '^(xterm|screen|tmux|vt100|vt220|ansi|linux|rxvt|alacritty|kitty|wezterm)') {
                $script:VtCapable = $true
            }
        }
    } else {
        $termName = ''
        try { $termName = [string]$env:TERM } catch { }
        if ($termName -ne 'dumb') { $script:VtCapable = $true }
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
} else {
    $script:BarFill  = '#'
    $script:BarEmpty = '-'
    $script:SepChar  = '_'
    $script:DegChar  = ''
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
        $ci = Get-ConsoleInfoRaw
        $w = $ci.W; $h = $ci.H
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

function Get-LinuxTemperature {
    $best = $null
    $source = 'N/A'
    try {
        $vals = @()
        foreach ($d in [IO.Directory]::GetDirectories('/sys/class/hwmon', 'hwmon*')) {
            $name = ''
            try { $name = [IO.File]::ReadAllText((Join-Path $d 'name')).Trim() } catch { }
            foreach ($f in [IO.Directory]::GetFiles($d, 'temp*_input')) {
                try {
                    $v = [double]([IO.File]::ReadAllText($f).Trim()) / 1000.0
                    if ($v -gt -40.0 -and $v -lt 150.0) {
                        $label = ''
                        $lf = $f -replace '_input$', '_label'
                        try { $label = [IO.File]::ReadAllText($lf).Trim() } catch { }
                        $vals += [pscustomobject]@{ V = $v; Name = $name; Label = $label }
                    }
                } catch { }
            }
        }
        if ($vals.Count -gt 0) {
            $pkg = $vals | Where-Object { $_.Name -match 'coretemp|k10temp|zenpower' -and $_.Label -match 'Package|Tctl|Tdie' } | Select-Object -First 1
            if (-not $pkg) { $pkg = $vals | Where-Object { $_.Label -match 'Package|Tctl|Tdie' } | Select-Object -First 1 }
            if ($pkg) { $best = $pkg.V }
            else { $best = [double](($vals | Measure-Object -Property V -Maximum).Maximum) }
            $source = 'hwmon'
        }
    } catch { }
    if ($best -eq $null) {
        try {
            $vals = @()
            foreach ($z in [IO.Directory]::GetDirectories('/sys/class/thermal', 'thermal_zone*')) {
                try {
                    $v = [double]([IO.File]::ReadAllText((Join-Path $z 'temp')).Trim()) / 1000.0
                    if ($v -gt -40.0 -and $v -lt 150.0) { $vals += $v }
                } catch { }
            }
            if ($vals.Count -gt 0) {
                $best = [double](($vals | Measure-Object -Maximum).Maximum)
                $source = 'thermal'
            }
        } catch { }
    }
    return @{ Value = $best; Source = $source }
}

function Update-Temperature {
    if (-not $script:OnWindows) {
        $t = Get-LinuxTemperature
        $script:Temp = $t.Value
        $script:TempSource = $t.Source
        return
    }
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
#  4. GPU（NVIDIA 汇总走 nvidia-smi；AMD/Intel 等 WDDM 适配器走 PDH）
# ======================================================================
function Get-NvSmiLines {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:NvSmi
        $psi.Arguments = '--query-gpu=name,utilization.gpu,temperature.gpu,clocks.current.graphics,clocks.current.memory,memory.used,memory.total,power.draw,clocks.max.graphics,clocks.max.memory --format=csv,noheader,nounits'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p.WaitForExit(5000)) {
            try { $p.Kill(); $p.WaitForExit(500) } catch { }
            try { $p.Dispose() } catch { }
            return @()
        }
        $out = $p.StandardOutput.ReadToEnd()
        try { [void]$p.StandardError.ReadToEnd() } catch { }
        $p.Dispose()
        return @($out -split "`r?`n" | Where-Object { $_.Trim() })
    } catch {
        return @()
    }
}

function Get-NvSmiLine {
    $lines = @(Get-NvSmiLines)
    if ($lines.Count -gt 0) { return [string]$lines[0] }
    return $null
}

# 解析 nvidia-smi 的 CSV 行（每块 NVIDIA GPU 一行）。字段不足 10 的行跳过。
function ConvertFrom-NvSmiLines {
    param([string[]]$Lines)
    $list = New-Object System.Collections.ArrayList
    if (-not $Lines) { return @() }
    foreach ($line in $Lines) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $f = $line -split ','
        if ($f.Count -lt 10) { continue }
        [void]$list.Add([pscustomobject]@{
            Name     = $f[0].Trim()
            Util     = ConvertTo-Num $f[1]
            Temp     = ConvertTo-Num $f[2]
            Clk      = ConvertTo-Num $f[3]
            MemClk   = ConvertTo-Num $f[4]
            MemUsed  = ConvertTo-Num $f[5]
            MemTotal = ConvertTo-Num $f[6]
            Power    = ConvertTo-Num $f[7]
            MaxClk   = ConvertTo-Num $f[8]
            MaxMemClk = ConvertTo-Num $f[9]
        })
    }
    return @($list)
}

# WDDM GPU Engine 计数器：同一 LUID 下按引擎汇总各进程利用率，再取最忙引擎作为适配器使用率。
function Get-WddmAdapterUtil {
    param($EngineSamples)
    $eng = @{}
    $luids = @{}
    if ($EngineSamples) {
        foreach ($k in $EngineSamples.Keys) {
            if ([string]$k -match '(?i)^pid_([0-9]+)_luid_(0x[0-9a-f]+_0x[0-9a-f]+)_phys_([0-9]+)_eng_([0-9]+)_engtype_') {
                $luid = 'luid_' + $matches[2].ToLowerInvariant()
                $engKey = $matches[3] + '_' + $matches[4]
                $v = [double]$EngineSamples[$k]
                if ($v -lt 0) { $v = 0.0 }
                $key = "$luid|$engKey"
                if (-not $eng.ContainsKey($key)) { $eng[$key] = 0.0 }
                $eng[$key] += $v
                $luids[$luid] = $true
            }
        }
    }
    $by = @{}
    foreach ($key in $eng.Keys) {
        $luid = $key.Substring(0, $key.IndexOf('|'))
        $v = [double]$eng[$key]
        if ($v -gt 100.0) { $v = 100.0 }
        if (-not $by.ContainsKey($luid) -or $v -gt $by[$luid]) { $by[$luid] = $v }
    }
    return @{ ByLuid = $by; Luids = $luids }
}

# WDDM GPU Adapter Memory 计数器：按 LUID 汇总字节数（Dedicated 或 Shared）。
function Get-WddmAdapterMemory {
    param($Samples)
    $by = @{}
    if ($Samples) {
        foreach ($k in $Samples.Keys) {
            if ([string]$k -match '(?i)^luid_(0x[0-9a-f]+_0x[0-9a-f]+)_phys_') {
                $luid = 'luid_' + $matches[1].ToLowerInvariant()
                $v = [double]$Samples[$k]
                if ($v -lt 0) { $v = 0.0 }
                if (-not $by.ContainsKey($luid)) { $by[$luid] = 0.0 }
                $by[$luid] += $v
            }
        }
    }
    return $by
}

# 解析 nvidia-smi pmon 输出：pid -> SM 利用率（%）。'-' 表示该采样无活动。
function ConvertFrom-NvSmiPmon([string[]]$Lines) {
    $map = @{}
    foreach ($line in $Lines) {
        $t = "$line".Trim()
        if (-not $t -or $t.StartsWith('#')) { continue }
        $f = $t -split '\s+'
        if ($f.Count -lt 4) { continue }
        $procId = 0
        if (-not [int]::TryParse($f[1], [ref]$procId) -or $procId -le 0) { continue }
        $sm = 0.0
        if ($f[3] -eq '-' -or -not [double]::TryParse($f[3], [ref]$sm)) { continue }
        if ($sm -lt 0) { $sm = 0.0 }
        if ($sm -gt 100) { $sm = 100.0 }
        if (-not $map.ContainsKey($procId) -or $sm -gt $map[$procId]) { $map[$procId] = $sm }
    }
    return $map
}

# 进程 GPU% 取 WDDM 与 pmon 中较大的值：WDDM 覆盖图形引擎，pmon 覆盖 CUDA。
function Merge-ProcessGpu($Wddm, $Pmon) {
    $map = @{}
    foreach ($k in $Wddm.Keys) { $map[$k] = [double]$Wddm[$k] }
    foreach ($k in $Pmon.Keys) {
        $v = [double]$Pmon[$k]
        if (-not $map.ContainsKey($k) -or $v -gt $map[$k]) { $map[$k] = $v }
    }
    return $map
}

# nvidia-smi pmon：pid -> SM 利用率（%），用于 CUDA 进程。
function Get-NvSmiPmon {
    if (-not $script:NvSmi) { return @{} }
    $out = Invoke-ShortProcess $script:NvSmi 'pmon -c 1 -s um' 5000
    if (-not $out) { return @{} }
    return ConvertFrom-NvSmiPmon ($out -split "`r?`n")
}

function New-GpuRecord {
    param(
        [string]$Name = '',
        [string]$Kind = '',
        [string]$Vendor = '',
        [string]$Source = 'none',
        [string[]]$Luids = @(),
        [double]$DedicatedBytes = 0,
        [double]$SharedBytes = 0,
        [string]$Dev = '',
        [string]$Card = ''
    )
    return [pscustomobject]@{
        Name           = $Name
        Kind           = $Kind
        Vendor         = $Vendor
        Source         = $Source
        Luids          = @($Luids)
        Luid           = ''
        DedicatedBytes = $DedicatedBytes
        SharedBytes    = $SharedBytes
        Dev            = $Dev
        Card           = $Card
        Active         = $false
        Util           = $null
        Temp           = $null
        Clk            = $null
        MemClk         = $null
        MemUsed        = $null
        MemTotal       = $null
        Power          = $null
        MaxClk         = $null
        MaxMemClk      = $null
    }
}

function Reset-GpuRecord {
    param($Gpu)
    if (-not $Gpu) { return }
    $Gpu.Active = $false
    $Gpu.Luid = ''
    foreach ($k in 'Util', 'Temp', 'Clk', 'MemClk', 'MemUsed', 'MemTotal', 'Power', 'MaxClk', 'MaxMemClk') {
        $Gpu.$k = $null
    }
}

function Reset-Gpu {
    foreach ($g in @($script:Gpus)) { Reset-GpuRecord $g }
}

function Reset-NvidiaGpus {
    foreach ($g in @($script:Gpus)) {
        if ($g.Kind -eq 'nvidia') { Reset-GpuRecord $g }
    }
}

# 用 nvidia-smi 解析结果更新所有 NVIDIA 条目；多卡时每行对应一块 GPU。
function Apply-NvSmiGpus {
    param($Parsed)
    $parsedList = @($Parsed)
    if ($parsedList.Count -gt 0 -and $parsedList[0] -eq $null) { $parsedList = @() }
    $nv = @($script:Gpus | Where-Object { $_.Kind -eq 'nvidia' })
    while ($nv.Count -lt $parsedList.Count) {
        $ng = New-GpuRecord -Kind 'nvidia' -Vendor 'nvidia' -Source 'nvidia-smi'
        [void]$script:Gpus.Add($ng)
        $nv += $ng
    }
    for ($i = 0; $i -lt $nv.Count; $i++) {
        $g = $nv[$i]
        if ($i -lt $parsedList.Count) {
            $p = $parsedList[$i]
            if ($p.Name) { $g.Name = $p.Name }
            $g.Util = $p.Util
            $g.Temp = $p.Temp
            $g.Clk = $p.Clk
            $g.MemClk = $p.MemClk
            $g.MemUsed = $p.MemUsed
            $g.MemTotal = $p.MemTotal
            $g.Power = $p.Power
            $g.MaxClk = $p.MaxClk
            $g.MaxMemClk = $p.MaxMemClk
            $g.Active = $true
            $g.Source = 'nvidia-smi'
        } else {
            Reset-GpuRecord $g
        }
    }
}

function Get-GpuPrimary {
    $list = @($script:Gpus | Where-Object { $_.Active -or -not [string]::IsNullOrWhiteSpace([string]$_.Name) })
    foreach ($g in $list) { if ($g.Kind -eq 'nvidia' -and $g.Active) { return $g } }
    foreach ($g in $list) { if ($g.Active) { return $g } }
    if ($list.Count -gt 0) { return $list[0] }
    return New-GpuRecord
}

function Get-GpuShortName([string]$Name) {
    if (-not $Name) { return '' }
    return ([string]$Name -replace '^NVIDIA\s+', '' -replace '^GeForce\s+', '').Trim()
}

function ConvertTo-GpuNameKey([string]$Name) {
    if (-not $Name) { return '' }
    return ([string]$Name -replace '(?i)\(R\)|\(TM\)', '' -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
}

function Get-GpuVendorId([string]$Pnp, [string]$Compat, [string]$Name) {
    if ($Pnp -match '(?i)VEN_([0-9a-f]{4})') { return $matches[1].ToLowerInvariant() }
    $t = [string]$Compat + ' ' + [string]$Name
    if ($t -match '(?i)NVIDIA|GeForce|Quadro|Tesla|\bRTX\b|\bGTX\b') { return '10de' }
    if ($t -match '(?i)\bAMD\b|ATI|Radeon') { return '1002' }
    if ($t -match '(?i)Intel') { return '8086' }
    return ''
}

function Get-WmiGpuAdapters {
    $out = New-Object System.Collections.ArrayList
    try {
        foreach ($vc in @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop)) {
            $nm = [string]$vc.Name
            if (-not $nm) { $nm = [string]$vc.Description }
            $pnp = [string]$vc.PNPDeviceID
            $compat = [string]$vc.AdapterCompatibility
            $dev = ''
            if ($pnp -match '(?i)DEV_([0-9a-f]{4})') { $dev = $matches[1].ToLowerInvariant() }
            [void]$out.Add([pscustomobject]@{
                Name   = $nm.Trim()
                Pnp    = $pnp
                Vendor = (Get-GpuVendorId $pnp $compat $nm)
                Device = $dev
                IsPci  = ($pnp -match '^PCI\\')
            })
        }
    } catch { }
    return @($out)
}

function Initialize-WindowsGpus {
    if ($NoGpu) { return }
    $dx = @()
    try {
        if ('SysMonGpu' -as [type]) { $dx = @([SysMonGpu]::ListAdapters()) }
    } catch { $dx = @() }

    # 初始化时 PDH 已至少采样一轮：用适配器计数找出真正在 WDDM 中活动的 LUID，
    # 避免 DXGI 偶发的同型号重复 LUID 被当成第二块显卡。
    $activeLuids = @{}
    if ($script:CtrGpuAdapterDed) {
        try {
            $m = [SysMonPdh]::Read($script:CtrGpuAdapterDed)
            foreach ($k in $m.Keys) {
                if ([string]$k -match '(?i)^luid_(0x[0-9a-f]+_0x[0-9a-f]+)_phys_') {
                    $activeLuids['luid_' + $matches[1].ToLowerInvariant()] = $true
                }
            }
        } catch { }
    }
    if ($script:CtrGpuEng) {
        try {
            $m = [SysMonPdh]::Read($script:CtrGpuEng)
            foreach ($k in $m.Keys) {
                if ([string]$k -match '(?i)^pid_[0-9]+_(luid_0x[0-9a-f]+_0x[0-9a-f]+)_phys_') {
                    $activeLuids[$matches[1].ToLowerInvariant()] = $true
                }
            }
        } catch { }
    }

    $dxItems = New-Object System.Collections.ArrayList
    foreach ($a in $dx) {
        $flags = [uint32]$a.Flags
        if (($flags -band 2) -ne 0) { continue }          # DXGI_ADAPTER_FLAG_SOFTWARE
        $vh = [string]$a.VendorHex
        if ($vh -eq '1414') { continue }                  # Microsoft Basic Render Driver
        [void]$dxItems.Add([pscustomobject]@{
            Name      = [string]$a.Description
            Vendor    = $vh.ToLowerInvariant()
            Device    = ([string]$a.DeviceHex).ToLowerInvariant()
            Luid      = ([string]$a.LuidKey).ToLowerInvariant()
            Dedicated = [double]$a.DedicatedVideoMemory
            Shared    = [double]$a.SharedSystemMemory
            Used      = $false
        })
    }

    $wmi = @(Get-WmiGpuAdapters)
    foreach ($vc in $wmi) {
        if (-not $vc.Name) { continue }
        if ($vc.Vendor -eq '1414') { continue }
        if ($vc.Vendor -eq '10de') {
            [void]$script:Gpus.Add((New-GpuRecord -Name $vc.Name -Kind 'nvidia' -Vendor 'nvidia' -Source 'nvidia-smi'))
            continue
        }
        $nameKey = ConvertTo-GpuNameKey $vc.Name
        $cand = @($dxItems | Where-Object {
            if ($_.Used) { return $false }
            if ($vc.Vendor -and ($_.Vendor -ne $vc.Vendor)) { return $false }
            if ($vc.Device) {
                if ($_.Device -eq $vc.Device) { return $true }
                if ($vc.Vendor) { return $false }
            }
            return ((ConvertTo-GpuNameKey $_.Name) -eq $nameKey)
        })
        $activeCand = @($cand | Where-Object { $activeLuids.ContainsKey($_.Luid) })
        $chosen = $null
        $luids = @()
        if ($activeCand.Count -gt 0) {
            $chosen = $activeCand[0]
            $luids = @($chosen.Luid)
        } elseif ($cand.Count -gt 0 -and $vc.IsPci) {
            $chosen = $cand[0]
            $luids = @($cand | ForEach-Object { $_.Luid } | Select-Object -Unique)
        }
        if ($chosen) {
            $chosen.Used = $true
            $kind = switch ($vc.Vendor) {
                '8086' { 'intel' }
                '1002' { 'amd' }
                default { 'wddm' }
            }
            [void]$script:Gpus.Add((New-GpuRecord -Name $vc.Name -Kind $kind -Vendor $vc.Vendor -Source 'wddm' `
                -Luids $luids -DedicatedBytes ([double]$chosen.Dedicated) -SharedBytes ([double]$chosen.Shared)))
        } elseif ($vc.IsPci) {
            # 物理显卡但当前没有 DXGI 信息（驱动异常等）：仍列出名称，数据不可用。
            [void]$script:Gpus.Add((New-GpuRecord -Name $vc.Name -Kind 'wddm' -Vendor $vc.Vendor -Source 'wddm'))
        }
        # 非 PCI 且无 DXGI/WDDM 的虚拟显示适配器（如远程虚拟显示器）不是 GPU，跳过。
    }

    # WMI 没有列出、但在 WDDM 中活动的非软件适配器（兜底）。
    foreach ($a in $dxItems) {
        if ($a.Used) { continue }
        if (-not $activeLuids.ContainsKey($a.Luid)) { continue }
        if ($a.Vendor -eq '10de') {
            if (-not @($script:Gpus | Where-Object { $_.Kind -eq 'nvidia' }).Count) {
                [void]$script:Gpus.Add((New-GpuRecord -Name $a.Name -Kind 'nvidia' -Vendor 'nvidia' -Source 'nvidia-smi'))
            }
            continue
        }
        $kind = switch ($a.Vendor) {
            '8086' { 'intel' }
            '1002' { 'amd' }
            default { 'wddm' }
        }
        [void]$script:Gpus.Add((New-GpuRecord -Name $a.Name -Kind $kind -Vendor $a.Vendor -Source 'wddm' `
            -Luids @($a.Luid) -DedicatedBytes ([double]$a.Dedicated) -SharedBytes ([double]$a.Shared)))
        $a.Used = $true
    }
}

function Update-WindowsWddmGpus {
    $engSamples = @{}
    $dedSamples = @{}
    $shSamples = @{}
    if ($script:CtrGpuEng) { try { $engSamples = [SysMonPdh]::Read($script:CtrGpuEng) } catch { } }
    if ($script:CtrGpuAdapterDed) { try { $dedSamples = [SysMonPdh]::Read($script:CtrGpuAdapterDed) } catch { } }
    if ($script:CtrGpuAdapterShared) { try { $shSamples = [SysMonPdh]::Read($script:CtrGpuAdapterShared) } catch { } }
    $engUtil = Get-WddmAdapterUtil $engSamples
    $dedBy = Get-WddmAdapterMemory $dedSamples
    $shBy = Get-WddmAdapterMemory $shSamples

    foreach ($g in @($script:Gpus)) {
        if ($g.Kind -eq 'nvidia') { continue }
        $pick = ''
        foreach ($l in @($g.Luids)) {
            if ($dedBy.ContainsKey($l) -or $shBy.ContainsKey($l)) { $pick = $l; break }
        }
        if (-not $pick) {
            foreach ($l in @($g.Luids)) {
                if ($engUtil.Luids.ContainsKey($l)) { $pick = $l; break }
            }
        }
        if (-not $pick) { Reset-GpuRecord $g; continue }
        $g.Active = $true
        $g.Luid = $pick
        $g.Util = if ($engUtil.ByLuid.ContainsKey($pick)) { [double]$engUtil.ByLuid[$pick] } else { 0.0 }
        $g.Temp = $null; $g.Clk = $null; $g.MemClk = $null; $g.Power = $null
        $g.MaxClk = $null; $g.MaxMemClk = $null
        # 独立显卡（专用显存 >= 256 MB）显示专用显存；核显/小共享池显示 WDDM 共享显存。
        $useDedicated = ($g.DedicatedBytes -ge 268435456.0) -or ($g.SharedBytes -le 0 -and $g.DedicatedBytes -gt 0)
        if ($useDedicated) {
            $g.MemTotal = $g.DedicatedBytes / 1MB
            $g.MemUsed = if ($dedBy.ContainsKey($pick)) { $dedBy[$pick] / 1MB } else { 0.0 }
        } elseif ($g.SharedBytes -gt 0) {
            $g.MemTotal = $g.SharedBytes / 1MB
            $g.MemUsed = if ($shBy.ContainsKey($pick)) { $shBy[$pick] / 1MB } else { 0.0 }
        } else {
            $g.MemTotal = $null
            $g.MemUsed = $null
        }
    }
}

# ----------------------------------------------------------------------
#  Linux GPU：NVIDIA（nvidia-smi）/ AMD、Intel（sysfs + fdinfo）
# ----------------------------------------------------------------------
function Invoke-ShortProcess {
    param([string]$File, [string]$Arguments, [int]$TimeoutMs = 2000)
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $File
        $psi.Arguments = $Arguments
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p.WaitForExit($TimeoutMs)) {
            try { $p.Kill(); $p.WaitForExit(500) } catch { }
            try { $p.Dispose() } catch { }
            return $null
        }
        $out = $p.StandardOutput.ReadToEnd()
        try { [void]$p.StandardError.ReadToEnd() } catch { }
        $p.Dispose()
        return $out
    } catch { return $null }
}

# 异步短进程：启动后立即返回，主循环每帧只轮询状态，不等待 nvidia-smi。
function Start-GpuCapture {
    param([string]$File, [string]$Arguments, [int]$TimeoutMs = 5000)
    if (-not $File) { return $null }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $File
        $psi.Arguments = $Arguments
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        return @{
            Proc      = $p
            OutTask   = $p.StandardOutput.ReadToEndAsync()
            ErrTask   = $p.StandardError.ReadToEndAsync()
            Started   = Get-Date
            TimeoutMs = $TimeoutMs
        }
    } catch { return $null }
}

function Get-GpuCaptureResult {
    param($Capture)
    if (-not $Capture -or -not $Capture.Proc) { return @{ State = 'failed'; Output = '' } }
    $p = $Capture.Proc
    try {
        if ($p.HasExited) {
            $out = ''
            try {
                if ($Capture.OutTask) {
                    [void]$Capture.OutTask.Wait(1000)
                    if ($Capture.OutTask.IsCompleted) { $out = [string]$Capture.OutTask.Result }
                } else {
                    $out = $p.StandardOutput.ReadToEnd()
                }
            } catch { }
            try { if ($Capture.ErrTask) { [void]$Capture.ErrTask.Wait(100) } } catch { }
            try { $p.Dispose() } catch { }
            return @{ State = 'done'; Output = $out }
        }
        $elapsed = ((Get-Date) - $Capture.Started).TotalMilliseconds
        if ($elapsed -ge $Capture.TimeoutMs) {
            try { $p.Kill(); [void]$p.WaitForExit(500) } catch { }
            try { $p.Dispose() } catch { }
            return @{ State = 'timeout'; Output = '' }
        }
    } catch {
        try { $p.Dispose() } catch { }
        return @{ State = 'failed'; Output = '' }
    }
    return @{ State = 'pending'; Output = '' }
}

function Stop-GpuCapture {
    param($Capture)
    if ($Capture -and $Capture.Proc) {
        try {
            if (-not $Capture.Proc.HasExited) {
                $Capture.Proc.Kill()
                [void]$Capture.Proc.WaitForExit(500)
            }
        } catch { }
        try { $Capture.Proc.Dispose() } catch { }
    }
}

function Get-LinuxGpuCards {
    $list = New-Object System.Collections.ArrayList
    try {
        $dirs = @([IO.Directory]::GetDirectories($script:DrmRoot, 'card*') | Sort-Object {
            $nm = [IO.Path]::GetFileName($_)
            if ($nm -match 'card([0-9]+)$') { [int]$matches[1] } else { 999999 }
        })
        foreach ($c in $dirs) {
            if ([IO.Path]::GetFileName($c) -notmatch '^card[0-9]+$') { continue }
            $dev = Join-Path $c 'device'
            if (-not (Test-Path (Join-Path $dev 'vendor'))) { continue }
            $vendor = ''
            try { $vendor = ([IO.File]::ReadAllText((Join-Path $dev 'vendor')).Trim()).ToLowerInvariant() } catch { }
            if ($vendor -ne '0x1002' -and $vendor -ne '0x8086') { continue }
            $vram = 0L
            try { $vram = [long]([IO.File]::ReadAllText((Join-Path $dev 'mem_info_vram_total')).Trim()) } catch { }
            $kind = if ($vendor -eq '0x1002') { 'amd' } else { 'intel' }
            [void]$list.Add(@{ Kind = $kind; Dev = (Resolve-Path $dev).Path; Card = (Resolve-Path $c).Path; Vram = $vram })
        }
    } catch { }
    return @($list)
}

function Get-LinuxGpuName([string]$Dev) {
    try {
        $slot = Split-Path -Leaf $Dev
        $lspci = Get-Command lspci -ErrorAction SilentlyContinue
        if ($lspci) {
            $out = Invoke-ShortProcess $lspci.Source ('-s ' + $slot) 1500
            if ($out) {
                $line = @($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)[0]
                if ($line -match ':\s+(.+)$') {
                    $name = $matches[1].Trim()
                    $name = $name -replace '^\[AMD/ATI\]\s*', ''
                    return $name
                }
            }
        }
    } catch { }
    return ''
}

function Read-LinuxSysfsNumber([string]$Path) {
    try {
        if (Test-Path $Path) { return [double]([IO.File]::ReadAllText($Path).Trim()) }
    } catch { }
    return $null
}

function Read-LinuxDpmClock([string]$Path) {
    # pp_dpm_* 输出形如 "0: 500Mhz\n1: 2100Mhz *"；返回当前值与最大值（MHz）。
    try {
        if (-not (Test-Path $Path)) { return @{ Cur = $null; Max = $null } }
        $cur = $null; $max = $null
        foreach ($line in [IO.File]::ReadAllLines($Path)) {
            if ($line -match '([0-9]+)\s*Mhz') {
                $v = [double]$matches[1]
                if ($max -eq $null -or $v -gt $max) { $max = $v }
                if ($line -match '\*\s*$') { $cur = $v }
            }
        }
        return @{ Cur = $cur; Max = $max }
    } catch { return @{ Cur = $null; Max = $null } }
}

function Read-LinuxGpuHwmon([string]$Dev) {
    $temp = $null; $power = $null
    try {
        foreach ($h in [IO.Directory]::GetDirectories((Join-Path $Dev 'hwmon'), 'hwmon*')) {
            foreach ($f in [IO.Directory]::GetFiles($h, 'temp*_input')) {
                try {
                    $v = [double]([IO.File]::ReadAllText($f).Trim()) / 1000.0
                    if ($v -gt -40 -and $v -lt 150 -and ($temp -eq $null -or $v -gt $temp)) { $temp = $v }
                } catch { }
            }
            $pf = Join-Path $h 'power1_average'
            if (Test-Path $pf) {
                try { $power = [double]([IO.File]::ReadAllText($pf).Trim()) / 1000000.0 } catch { }
            }
        }
    } catch { }
    return @{ Temp = $temp; Power = $power }
}

function Read-LinuxDrmUsage {
    $now = Get-Date
    $first = ($script:DrmAt -eq [datetime]::MinValue)
    $elapsed = if ($first) { 0.0 } else { ($now - $script:DrmAt).TotalSeconds }
    if ($elapsed -le 0) { $elapsed = 0.0 }
    $prev = $script:DrmPrev
    $cur = @{}
    $gpu = @{}
    $vram = @{}
    $agg = @{}
    $clients = @{}
    try {
        foreach ($pd in [IO.Directory]::GetDirectories($script:ProcRoot)) {
            $pidName = Split-Path -Leaf $pd
            if ($pidName -notmatch '^[0-9]+$') { continue }
            $procId = [int]$pidName
            $fdDir = Join-Path $pd 'fdinfo'
            if (-not [IO.Directory]::Exists($fdDir)) { continue }
            try { $files = [IO.Directory]::GetFiles($fdDir) } catch { continue }
            foreach ($f in $files) {
                $text = ''
                try { $text = [IO.File]::ReadAllText($f) } catch { continue }
                if ($text -notmatch 'drm-engine-') { continue }
                $pdev = ''; $client = ''
                foreach ($line in ($text -split "`n")) {
                    if ($line -match '^drm-pdev:\s*(\S+)') { $pdev = $matches[1] }
                    elseif ($line -match '^drm-client-id:\s*(\S+)') { $client = $matches[1] }
                }
                $ckey = "$procId|$pdev|$client"
                if ($clients.ContainsKey($ckey)) { continue }
                $clients[$ckey] = $true
                $clientVram = 0L
                foreach ($line in ($text -split "`n")) {
                    if ($line -match '^drm-engine-([^:]+):\s*([0-9]+)\s*ns') {
                        $eng = $matches[1]; $v = [long]$matches[2]
                        $key = "$procId|$pdev|$client|$eng"
                        $cur[$key] = $v
                        $d = if ($prev.ContainsKey($key)) { [long]$v - [long]$prev[$key] } else { 0L }
                        if ($d -lt 0) { $d = 0L }
                        $akey = "$pdev|$eng"
                        if (-not $agg.ContainsKey($akey)) { $agg[$akey] = 0L }
                        $agg[$akey] += $d
                        $ukey = "$procId|$eng"
                        if (-not $gpu.ContainsKey($ukey)) { $gpu[$ukey] = 0L }
                        $gpu[$ukey] += $d
                    } elseif ($line -match '^drm-memory-vram:\s*([0-9]+)\s*KiB') {
                        $clientVram += [long]$matches[1] * 1024
                    } elseif ($line -match '^drm-resident-([^:]+):\s*([0-9]+)(?:\s*(KiB|MiB))?') {
                        $region = $matches[1]; $amt = [long]$matches[2]; $unit = $matches[3]
                        if ($region -match 'local|vram') {
                            if ($unit -eq 'KiB') { $amt *= 1024 } elseif ($unit -eq 'MiB') { $amt *= 1048576 }
                            $clientVram += $amt
                        }
                    }
                }
                if ($clientVram -gt 0) {
                    if (-not $vram.ContainsKey($procId)) { $vram[$procId] = 0L }
                    $vram[$procId] += $clientVram
                }
            }
        }
    } catch { }
    $gpuPct = @{}
    if ($elapsed -gt 0) {
        foreach ($k in $gpu.Keys) {
            $procPid = [int]($k -split '\|')[0]
            $v = [double]$gpu[$k] / ($elapsed * 1000000000.0) * 100.0
            if ($v -gt 100) { $v = 100 }
            if (-not $gpuPct.ContainsKey($procPid) -or $v -gt $gpuPct[$procPid]) { $gpuPct[$procPid] = $v }
        }
    }
    $aggPct = $null
    $byDev = @{}
    if ($elapsed -gt 0) {
        foreach ($k in $agg.Keys) {
            $pdev = $k.Substring(0, $k.IndexOf('|'))
            $v = [double]$agg[$k] / ($elapsed * 1000000000.0) * 100.0
            if ($v -gt 100) { $v = 100 }
            if ($aggPct -eq $null -or $v -gt $aggPct) { $aggPct = $v }
            if (-not $byDev.ContainsKey($pdev) -or $v -gt $byDev[$pdev]) { $byDev[$pdev] = $v }
        }
    }
    $script:DrmPrev = $cur
    $script:DrmAt = $now
    $script:GpuProc = $gpuPct
    $script:VramProc = $vram
    return @{ Pct = $aggPct; ByDev = $byDev }
}

function Set-GpuFromNvSmiLines {
    param([string[]]$Lines)
    $parsed = @(ConvertFrom-NvSmiLines $Lines)
    Apply-NvSmiGpus $parsed
    return ($parsed.Count -gt 0)
}

function Set-GpuFromNvSmiLine {
    param([string]$Line)
    if (-not $Line) { Apply-NvSmiGpus @(); return $false }
    return (Set-GpuFromNvSmiLines @($Line))
}

function ConvertFrom-LinuxNvidiaPmon([string]$Out) {
    $gpu = @{}
    if (-not $Out) { return $gpu }
    foreach ($l in ($Out -split "`r?`n")) {
        if ($l -match '^\s*#') { continue }
        $cols = @($l -split '\s+' | Where-Object { $_ -ne '' })
        if ($cols.Count -lt 6) { continue }
        $procPid = 0
        if (-not [int]::TryParse($cols[1], [ref]$procPid)) { continue }
        if ($procPid -le 0) { continue }
        $best = 0.0
        foreach ($idx in 3, 4, 5, 6) {
            if ($idx -lt $cols.Count) {
                $v = ConvertTo-Num $cols[$idx]
                if ($v -ne $null -and $v -gt $best) { $best = [double]$v }
            }
        }
        $gpu[$procPid] = if ($gpu.ContainsKey($procPid)) { [Math]::Max([double]$gpu[$procPid], [Math]::Min(100.0, $best)) } else { [Math]::Min(100.0, $best) }
    }
    return $gpu
}

function ConvertFrom-NvidiaComputeApps([string]$Out) {
    $vram = @{}
    if (-not $Out) { return $vram }
    foreach ($l in ($Out -split "`r?`n")) {
        $cols = @($l -split ',' | ForEach-Object { $_.Trim() })
        if ($cols.Count -lt 2) { continue }
        $procPid = 0
        if ([int]::TryParse($cols[0], [ref]$procPid) -and $procPid -gt 0) {
            $mb = ConvertTo-Num $cols[1]
            if ($mb -ne $null) {
                $bytes = [double]$mb * 1MB
                if ($vram.ContainsKey($procPid)) { $vram[$procPid] = [double]$vram[$procPid] + $bytes }
                else { $vram[$procPid] = $bytes }
            }
        }
    }
    return $vram
}

# 单帧模式（-Once / -Json / 重定向）：同步取一次完整 GPU 数据。
function Update-LinuxNvidiaGpu {
    $lines = @(Get-NvSmiLines)
    if (-not (Set-GpuFromNvSmiLines $lines)) { return }
    $now = Get-Date
    if (($now - $script:GpuProcAt).TotalSeconds -lt 2) { return }
    $script:GpuProcAt = $now
    $out = Invoke-ShortProcess $script:NvSmi 'pmon -c 1 -s um' 5000
    $script:GpuProc = ConvertFrom-LinuxNvidiaPmon $out
    $out = Invoke-ShortProcess $script:NvSmi '--query-compute-apps=pid,used_memory --format=csv,noheader,nounits' 5000
    $script:VramProc = ConvertFrom-NvidiaComputeApps $out
}

# 实时模式：nvidia-smi 查询、pmon、compute-apps 都在后台进程执行并轮询结果，
# 不让驱动初始化耗时阻塞渲染和按键；采样值按 nvidia-smi 原样展示。
function Update-LinuxNvidiaGpuAsync {
    $now = Get-Date

    if ($script:GpuQueryJob) {
        $r = Get-GpuCaptureResult $script:GpuQueryJob
        if ($r.State -eq 'done') {
            $script:GpuQueryJob = $null
            $lines = @($r.Output -split "`r?`n" | Where-Object { $_.Trim() })
            [void](Set-GpuFromNvSmiLines $lines)
        } elseif ($r.State -eq 'timeout' -or $r.State -eq 'failed') {
            $script:GpuQueryJob = $null
            Reset-NvidiaGpus
        }
    }
    if (-not $script:GpuQueryJob -and $script:NvSmi -and (($now - $script:GpuAt).TotalMilliseconds -ge $GpuInterval)) {
        $script:GpuAt = $now
        $script:GpuQueryJob = Start-GpuCapture $script:NvSmi '--query-gpu=name,utilization.gpu,temperature.gpu,clocks.current.graphics,clocks.current.memory,memory.used,memory.total,power.draw,clocks.max.graphics,clocks.max.memory --format=csv,noheader,nounits' 5000
        if (-not $script:GpuQueryJob) { Reset-NvidiaGpus }
    }

    if ($script:GpuPmonJob) {
        $r = Get-GpuCaptureResult $script:GpuPmonJob
        if ($r.State -eq 'done') {
            $script:GpuPmonJob = $null
            $script:GpuProc = ConvertFrom-LinuxNvidiaPmon $r.Output
        } elseif ($r.State -eq 'timeout' -or $r.State -eq 'failed') {
            $script:GpuPmonJob = $null
        }
    }
    if ($script:GpuVramJob) {
        $r = Get-GpuCaptureResult $script:GpuVramJob
        if ($r.State -eq 'done') {
            $script:GpuVramJob = $null
            $script:VramProc = ConvertFrom-NvidiaComputeApps $r.Output
        } elseif ($r.State -eq 'timeout' -or $r.State -eq 'failed') {
            $script:GpuVramJob = $null
        }
    }
    if (-not $script:GpuPmonJob -and -not $script:GpuVramJob -and
        (($now - $script:GpuProcAt).TotalMilliseconds -ge 2000)) {
        $script:GpuProcAt = $now
        $script:GpuPmonJob = Start-GpuCapture $script:NvSmi 'pmon -c 1 -s um' 5000
        $script:GpuVramJob = Start-GpuCapture $script:NvSmi '--query-compute-apps=pid,used_memory --format=csv,noheader,nounits' 5000
    }
}

function Update-LinuxSysfsGpu {
    param($Gpu, $Drm = $null)
    if (-not $Gpu) { return }
    $dev = $Gpu.Dev
    $card = $Gpu.Card
    if (-not $dev -or -not (Test-Path $dev)) { Reset-GpuRecord $Gpu; return }
    $g = $Gpu
    $nm = Get-LinuxGpuName $dev
    if (-not $nm) { $nm = if ($g.Kind -eq 'amd') { 'AMD GPU' } else { 'Intel GPU' } }
    $g.Name = $nm
    $vramUsed = $null; $vramTotal = $null
    foreach ($base in @($dev, $card)) {
        if (-not $base) { continue }
        if ($vramUsed -eq $null) { try { $vramUsed = [double]([IO.File]::ReadAllText((Join-Path $base 'mem_info_vram_used')).Trim()) / 1MB } catch { } }
        if ($vramTotal -eq $null) { try { $vramTotal = [double]([IO.File]::ReadAllText((Join-Path $base 'mem_info_vram_total')).Trim()) / 1MB } catch { } }
    }
    $g.MemUsed = $vramUsed
    $g.MemTotal = $vramTotal
    $hw = Read-LinuxGpuHwmon $dev
    if ($hw.Temp -eq $null -and $hw.Power -eq $null -and $card) { $hw = Read-LinuxGpuHwmon $card }
    $g.Temp = $hw.Temp
    $g.Power = $hw.Power
    $util = $null
    if ($Gpu.Kind -eq 'amd') {
        $util = Read-LinuxSysfsNumber (Join-Path $dev 'gpu_busy_percent')
        $sclk = Read-LinuxDpmClock (Join-Path $dev 'pp_dpm_sclk')
        $mclk = Read-LinuxDpmClock (Join-Path $dev 'pp_dpm_mclk')
        $Gpu.Clk = $sclk.Cur; $Gpu.MaxClk = $sclk.Max
        $Gpu.MemClk = $mclk.Cur; $Gpu.MaxMemClk = $mclk.Max
    } else {
        $util = $null
        foreach ($base in @($dev, $card)) {
            if (-not $base) { continue }
            if ($Gpu.Clk -eq $null) { $Gpu.Clk = Read-LinuxSysfsNumber (Join-Path $base 'gt_cur_freq_mhz') }
            if ($Gpu.MaxClk -eq $null) { $Gpu.MaxClk = Read-LinuxSysfsNumber (Join-Path $base 'gt_max_freq_mhz') }
        }
        if ($Gpu.MaxClk -eq $null) {
            foreach ($base in @($dev, $card)) {
                if (-not $base) { continue }
                if ($Gpu.MaxClk -eq $null) { $Gpu.MaxClk = Read-LinuxSysfsNumber (Join-Path $base 'gt_boost_freq_mhz') }
            }
        }
        $Gpu.MemClk = $null; $Gpu.MaxMemClk = $null
    }
    if ($Drm -ne $null -and $util -eq $null) {
        $agg = $null
        if ($Drm.ByDev) {
            $pdev = Split-Path -Leaf $dev
            if ($Drm.ByDev.ContainsKey($pdev)) { $agg = $Drm.ByDev[$pdev] }
            elseif (@($script:Gpus | Where-Object { $_.Kind -eq 'amd' -or $_.Kind -eq 'intel' }).Count -le 1) { $agg = $Drm.Pct }
        }
        $util = $agg
    }
    if ($util -ne $null -or $Drm -ne $null) { $Gpu.Util = $util }
    $Gpu.Active = $true
}

function Update-LinuxGpu {
    if ($NoGpu -or @($script:Gpus).Count -eq 0) { Reset-Gpu; return }
    $nv = @($script:Gpus | Where-Object { $_.Kind -eq 'nvidia' })
    if ($nv.Count -gt 0) {
        if ($script:AsyncGpu) { Update-LinuxNvidiaGpuAsync }
        else { Update-LinuxNvidiaGpu }
    }
    $cards = @($script:Gpus | Where-Object { $_.Kind -eq 'amd' -or $_.Kind -eq 'intel' })
    $drm = $null
    if ($cards.Count -gt 0) {
        $now = Get-Date
        if (($now - $script:GpuProcAt).TotalSeconds -ge 1) {
            $script:GpuProcAt = $now
            $drm = Read-LinuxDrmUsage
        }
    }
    foreach ($g in $cards) { Update-LinuxSysfsGpu $g $drm }
}

function Update-Gpu {
    if ($NoGpu) { Reset-Gpu; return }
    if (-not $script:OnWindows) { Update-LinuxGpu; return }
    try { Update-WindowsWddmGpus } catch { }
    try {
        $lines = @()
        if ($script:NvSmi) { $lines = @(Get-NvSmiLines) }
        $parsed = @(ConvertFrom-NvSmiLines $lines)
        Apply-NvSmiGpus $parsed
    } catch {
        Apply-NvSmiGpus @()
    }
}

function ConvertTo-Num([string]$s) {
    $t = $s.Trim()
    if ($t -match '^-?[0-9]+(\.[0-9]+)?$') { return [double]::Parse($t, $script:Inv) }
    return $null
}

# ----------------------------------------------------------------------
#  Linux 平台初始化与采集辅助
# ----------------------------------------------------------------------
function Read-LinuxCpuStat {
    $map = @{}
    try {
        foreach ($line in [IO.File]::ReadAllLines((Join-Path $script:ProcRoot 'stat'))) {
            if ($line -match '^cpu(\d*)\s+(.+)$') {
                $key = if ($matches[1] -eq '') { 'total' } else { 'cpu' + $matches[1] }
                $map[$key] = @($matches[2].Trim() -split '\s+' | ForEach-Object { [double]$_ })
            }
        }
    } catch { }
    return $map
}

function Get-LinuxCpuBusy($vals) {
    if (-not $vals -or $vals.Count -lt 4) { return @{ Busy = 0.0; Total = 0.0 } }
    $total = 0.0
    foreach ($v in $vals) { $total += [double]$v }
    $idle = [double]$vals[3]
    $iowait = if ($vals.Count -gt 4) { [double]$vals[4] } else { 0.0 }
    return @{ Busy = $total - $idle - $iowait; Total = $total }
}

function Read-LinuxCpuInfo {
    $info = @{ Name = 'Unknown CPU'; Threads = 0; Cores = 0; BaseMhz = 0.0; MaxMhz = 0.0 }
    try {
        $text = [IO.File]::ReadAllText((Join-Path $script:ProcRoot 'cpuinfo'))
        $blocks = @($text -split "`r?`n`r?`n" | Where-Object { $_.Trim() })
        $logical = 0
        $coreKeys = @{}
        $max = 0.0
        foreach ($b in $blocks) {
            if ($b -notmatch '(?m)^processor\s*:') { continue }
            $logical++
            if ($info.Name -eq 'Unknown CPU' -and $b -match '(?m)^model name\s*:\s*(.+)$') { $info.Name = $matches[1].Trim() }
            $pkg = ''; $core = ''
            if ($b -match '(?m)^physical id\s*:\s*(\d+)') { $pkg = $matches[1] }
            if ($b -match '(?m)^core id\s*:\s*(\d+)') { $core = $matches[1] }
            if ($pkg -ne '' -and $core -ne '') { $coreKeys["${pkg}:${core}"] = $true }
            if ($b -match '(?m)^cpu MHz\s*:\s*([0-9.]+)') { $m = [double]$matches[1]; if ($m -gt $max) { $max = $m } }
        }
        $info.Threads = $logical
        if ($coreKeys.Count -gt 0) { $info.Cores = $coreKeys.Count } else { $info.Cores = $logical }
        $info.MaxMhz = $max
    } catch { }
    return $info
}

function Parse-LinuxCpuList([string]$Path) {
    $set = @{}
    try {
        if (-not (Test-Path $Path)) { return $set }
        foreach ($part in ([IO.File]::ReadAllText($Path).Trim() -split ',')) {
            if ($part -match '^(\d+)-(\d+)$') {
                for ($i = [int]$matches[1]; $i -le [int]$matches[2]; $i++) { $set[$i] = $true }
            } elseif ($part -match '^(\d+)$') { $set[[int]$part] = $true }
        }
    } catch { }
    return $set
}

function Read-LinuxCoreMhz([string]$CpuName) {
    foreach ($f in 'scaling_cur_freq', 'cpuinfo_cur_freq') {
        $p = "/sys/devices/system/cpu/$CpuName/cpufreq/$f"
        try {
            if (Test-Path $p) {
                $v = [double]([IO.File]::ReadAllText($p).Trim()) / 1000.0
                if ($v -gt 0) { return $v }
            }
        } catch { }
    }
    return $null
}

function Read-LinuxCpuMhzMap {
    $map = @{}
    try {
        foreach ($b in @([IO.File]::ReadAllText((Join-Path $script:ProcRoot 'cpuinfo')) -split "`r?`n`r?`n" | Where-Object { $_.Trim() })) {
            if ($b -match '(?m)^processor\s*:\s*(\d+)') {
                $idx = [int]$matches[1]
                if ($b -match '(?m)^cpu MHz\s*:\s*([0-9.]+)') { $map['cpu' + $idx] = [double]$matches[1] }
            }
        }
    } catch { }
    return $map
}

function Read-LinuxProcTicks {
    $map = @{}
    try {
        foreach ($pd in [IO.Directory]::GetDirectories($script:ProcRoot)) {
            $pidName = Split-Path -Leaf $pd
            if ($pidName -notmatch '^[0-9]+$') { continue }
            try {
                $text = [IO.File]::ReadAllText((Join-Path $pd 'stat'))
                $r = $text.LastIndexOf(')')
                if ($r -lt 0) { continue }
                $f = ($text.Substring($r + 2)) -split '\s+'
                if ($f.Count -lt 20) { continue }
                $ticks = [long]$f[11] + [long]$f[12]
                $map["$pidName|$($f[19])"] = $ticks
            } catch { }
        }
    } catch { }
    return $map
}

function Read-LinuxRamInfo {
    $res = @{ Type = ''; Speed = 0 }
    try {
        $uid = & id -u 2>$null
        if ([string]$uid -ne '0') { return $res }
        $dm = Get-Command dmidecode -ErrorAction SilentlyContinue
        if (-not $dm) { return $res }
        $out = Invoke-ShortProcess $dm.Source '-t 17' 3000
        if (-not $out) { return $res }
        $type = ''
        $speed = 0
        foreach ($line in ($out -split "`r?`n")) {
            if ($line -match '^\s*Type:\s*(DDR\d?)') { if (-not $type) { $type = $matches[1] } }
            elseif ($line -match '^\s*(Configured Memory Speed|Speed):\s*(\d+)\s*MT/s') {
                $v = [int]$matches[2]
                if ($v -gt $speed) { $speed = $v }
            }
        }
        if ($type) { $res.Type = $type }
        if ($speed -gt 0) { $res.Speed = $speed }
    } catch { }
    return $res
}

function Initialize-LinuxPlatformCpu {
    $info = Read-LinuxCpuInfo
    $script:CpuName = if ($info.Name) { $info.Name } else { 'Unknown CPU' }
    $script:ThreadCount = if ($info.Threads -gt 0) { [int]$info.Threads } else { [Environment]::ProcessorCount }
    $script:CoreCount = if ($info.Cores -gt 0) { [int]$info.Cores } else { $script:ThreadCount }
    $base = $null
    try { $base = [double]([IO.File]::ReadAllText('/sys/devices/system/cpu/cpu0/cpufreq/base_frequency').Trim()) / 1000.0 } catch { }
    if ($base -eq $null -or $base -le 0) { $base = $info.BaseMhz }
    if ($base -eq $null -or $base -le 0) { $base = $info.MaxMhz }
    if ($base -eq $null -or $base -le 0) { $base = 2000.0 }
    $script:NominalP = [double]$base

    $script:PlatformMaxTurbo = $null
    try {
        $max = 0.0
        foreach ($d in [IO.Directory]::GetDirectories('/sys/devices/system/cpu', 'cpu*')) {
            if ([IO.Path]::GetFileName($d) -notmatch '^cpu[0-9]+$') { continue }
            $p = Join-Path $d 'cpufreq/cpuinfo_max_freq'
            try {
                $v = [double]([IO.File]::ReadAllText($p).Trim()) / 1000.0
                if ($v -gt $max) { $max = $v }
            } catch { }
        }
        if ($max -gt 0) { $script:PlatformMaxTurbo = $max }
    } catch { }

    $pSet = Parse-LinuxCpuList '/sys/devices/cpu_core/cpus'
    $eSet = Parse-LinuxCpuList '/sys/devices/cpu_atom/cpus'
    $useSet = ($pSet.Count -gt 0 -and $eSet.Count -gt 0)
    if (-not $useSet) {
        $caps = @{}
        foreach ($d in [IO.Directory]::GetDirectories('/sys/devices/system/cpu', 'cpu*')) {
            $n = Split-Path -Leaf $d
            if ($n -notmatch '^cpu(\d+)$') { continue }
            $idx = [int]$matches[1]
            try { $caps[$idx] = [double]([IO.File]::ReadAllText((Join-Path $d 'cpu_capacity')).Trim()) } catch { }
        }
        if ($caps.Count -gt 0) {
            $maxCap = [double](($caps.Values | Measure-Object -Maximum).Maximum)
            $minCap = [double](($caps.Values | Measure-Object -Minimum).Minimum)
            if ($maxCap -gt 0 -and $minCap -lt ($maxCap * 0.9)) {
                foreach ($k in @($caps.Keys)) {
                    if ($caps[$k] -lt ($maxCap * 0.9)) { $eSet[$k] = $true } else { $pSet[$k] = $true }
                }
                $useSet = $true
            }
        }
    }
    if (-not $useSet) {
        $mf = @{}
        foreach ($d in [IO.Directory]::GetDirectories('/sys/devices/system/cpu', 'cpu*')) {
            $n = Split-Path -Leaf $d
            if ($n -notmatch '^cpu(\d+)$') { continue }
            $idx = [int]$matches[1]
            try { $mf[$idx] = [double]([IO.File]::ReadAllText((Join-Path $d 'cpufreq/cpuinfo_max_freq')).Trim()) / 1000.0 } catch { }
        }
        if ($mf.Count -gt 1) {
            $maxF = [double](($mf.Values | Measure-Object -Maximum).Maximum)
            $minF = [double](($mf.Values | Measure-Object -Minimum).Minimum)
            if ($maxF -gt 0 -and $minF -lt ($maxF * 0.9)) {
                foreach ($k in @($mf.Keys)) {
                    if ($mf[$k] -lt ($maxF * 0.9)) { $eSet[$k] = $true } else { $pSet[$k] = $true }
                }
                $useSet = $true
            }
        }
    }

    $script:Hybrid = $false
    if ($useSet -and -not $NoHybrid) {
        $hasP = $false; $hasE = $false
        for ($i = 0; $i -lt $script:ThreadCount; $i++) {
            if ($pSet.ContainsKey($i)) { $hasP = $true }
            if ($eSet.ContainsKey($i)) { $hasE = $true }
        }
        $script:Hybrid = $hasP -and $hasE
    }
    $script:EBase = if ($ECoreBaseMHz -gt 0) { $ECoreBaseMHz } else { $script:NominalP * 0.75 }

    $script:CoreList = New-Object System.Collections.ArrayList
    $pIdx = 0; $eIdx = 0
    for ($i = 0; $i -lt $script:ThreadCount; $i++) {
        $eff = 1
        if ($script:Hybrid) {
            if ($eSet.ContainsKey($i) -and -not $pSet.ContainsKey($i)) {
                $eff = 0; $label = 'E' + $eIdx; $eIdx++
            } else {
                $label = 'P' + $pIdx; $pIdx++
            }
        } else {
            $label = 'C' + $i
        }
        [void]$script:CoreList.Add([pscustomobject]@{ Name = ('cpu' + $i); Index = $i; Label = $label; Eff = $eff })
    }
}

function Initialize-LinuxGpus {
    $script:NvSmi = $null
    $script:GpuKind = 'none'
    $script:GpuSysfs = ''
    $script:GpuCard = ''
    if ($NoGpu) { return }
    $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($smi) {
        $script:NvSmi = $smi.Source
        $script:GpuKind = 'nvidia'
        [void]$script:Gpus.Add((New-GpuRecord -Kind 'nvidia' -Vendor 'nvidia' -Source 'nvidia-smi'))
    }
    $cards = @(Get-LinuxGpuCards)
    foreach ($card in $cards) {
        [void]$script:Gpus.Add((New-GpuRecord -Kind ([string]$card.Kind) -Vendor ([string]$card.Kind) -Source 'sysfs' -Dev ([string]$card.Dev) -Card ([string]$card.Card)))
    }
    if ($cards.Count -gt 0) {
        if ($script:GpuKind -eq 'none') { $script:GpuKind = [string]$cards[0].Kind }
        $script:GpuSysfs = [string]$cards[0].Dev
        $script:GpuCard = [string]$cards[0].Card
    }
}

function Initialize-LinuxCounters {
    $script:LinuxHZ = 100
    try { $hz = & getconf CLK_TCK 2>$null; if ([string]$hz -match '^\d+$') { $script:LinuxHZ = [int]$hz } } catch { }
    $script:LinuxPageSize = 4096
    try { $psz = & getconf PAGESIZE 2>$null; if ([string]$psz -match '^\d+$') { $script:LinuxPageSize = [int]$psz } } catch { }
    $script:LinuxPrevCpu = Read-LinuxCpuStat
    $script:LinuxPrevProc = Read-LinuxProcTicks
    $script:LinuxProcAt = Get-Date
    $script:DrmPrev = @{}
    $script:DrmAt = [datetime]::MinValue
    $script:GpuProc = @{}
    $script:VramProc = @{}
    $script:GpuProcAt = [datetime]::MinValue
    Start-Sleep -Milliseconds 1000
}

function Read-LinuxCpuSample {
    $cur = Read-LinuxCpuStat
    $prev = $script:LinuxPrevCpu
    $script:LinuxPrevCpu = $cur
    $total = 0.0
    if ($cur.ContainsKey('total') -and $prev.ContainsKey('total')) {
        $c = Get-LinuxCpuBusy $cur['total']
        $p = Get-LinuxCpuBusy $prev['total']
        $dt = $c.Total - $p.Total
        if ($dt -gt 0) { $total = ($c.Busy - $p.Busy) / $dt * 100.0 }
    }
    $cores = New-Object System.Collections.ArrayList
    $sum = 0.0; $usageSum = 0.0; $peak = 0.0
    $mhzMap = $null
    foreach ($core in $script:CoreList) {
        $u = 0.0
        if ($cur.ContainsKey($core.Name) -and $prev.ContainsKey($core.Name)) {
            $c = Get-LinuxCpuBusy $cur[$core.Name]
            $p = Get-LinuxCpuBusy $prev[$core.Name]
            $dt = $c.Total - $p.Total
            if ($dt -gt 0) { $u = ($c.Busy - $p.Busy) / $dt * 100.0 }
        }
        if ($u -lt 0) { $u = 0.0 }
        if ($u -gt 100) { $u = 100.0 }
        $mhz = Read-LinuxCoreMhz $core.Name
        if ($mhz -eq $null) {
            if ($mhzMap -eq $null) { $mhzMap = Read-LinuxCpuMhzMap }
            if ($mhzMap.ContainsKey($core.Name)) { $mhz = [double]$mhzMap[$core.Name] }
        }
        if ($mhz -eq $null) { $mhz = 0.0 }
        if ($script:MaxTurbo -and [double]$script:MaxTurbo -gt 0 -and $mhz -gt [double]$script:MaxTurbo) { $mhz = [double]$script:MaxTurbo }
        $sum += $mhz; $usageSum += $u
        if ($mhz -gt $peak) { $peak = $mhz }
        [void]$cores.Add([pscustomobject]@{ Label = $core.Label; Usage = $u; Mhz = $mhz; Est = $false })
    }
    $avg = if ($cores.Count -gt 0) { $sum / $cores.Count } else { 0.0 }
    $usageAvg = if ($cores.Count -gt 0) { $usageSum / $cores.Count } else { 0.0 }
    if ($total -le 0 -and $usageAvg -gt 0) { $total = $usageAvg }
    if ($total -lt 0) { $total = 0.0 }
    if ($total -gt 100) { $total = 100.0 }
    $speed = $avg
    if ($script:MaxTurbo -and [double]$script:MaxTurbo -gt 0 -and $speed -gt [double]$script:MaxTurbo) { $speed = [double]$script:MaxTurbo }
    return @{ Total = $total; Cores = $cores; Avg = $avg; Speed = $speed; Peak = $peak; UsageAvg = $usageAvg }
}

function Read-LinuxMemory {
    $m = @{}
    try {
        foreach ($line in [IO.File]::ReadAllLines((Join-Path $script:ProcRoot 'meminfo'))) {
            if ($line -match '^(\w+):\s+(\d+)\s+kB') { $m[$matches[1]] = [double]$matches[2] * 1024.0 }
        }
    } catch { }
    $total = 0.0; $avail = 0.0; $commitTotal = 0.0; $commitUsed = 0.0
    if ($m.ContainsKey('MemTotal')) { $total = $m['MemTotal'] }
    if ($m.ContainsKey('MemAvailable')) { $avail = $m['MemAvailable'] }
    elseif ($m.ContainsKey('MemFree')) { $avail = $m['MemFree'] }
    if ($m.ContainsKey('CommitLimit')) { $commitTotal = $m['CommitLimit'] }
    if ($m.ContainsKey('Committed_AS')) { $commitUsed = $m['Committed_AS'] }
    $used = $total - $avail
    if ($used -lt 0) { $used = 0.0 }
    $load = 0.0
    if ($total -gt 0) { $load = $used / $total * 100.0 }
    return @{ MemTotal = $total; MemUsed = $used; CommitTotal = $commitTotal; CommitUsed = $commitUsed; MemLoad = $load }
}

# ======================================================================
#  5. 初始化
# ======================================================================
$script:PlatformMaxTurbo = $null
if ($script:OnWindows) {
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
} else {
    Initialize-LinuxPlatformCpu
}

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
elseif ($script:PlatformMaxTurbo -ne $null -and [double]$script:PlatformMaxTurbo -gt ([double]$script:NominalP * 1.05)) {
    $script:MaxTurbo = [double]$script:PlatformMaxTurbo
}
elseif ($script:CpuModelKey -and $script:TurboLib.ContainsKey($script:CpuModelKey)) {
    $script:MaxTurbo = $script:TurboLib[$script:CpuModelKey]
}
elseif ($script:PlatformMaxTurbo -ne $null -and [double]$script:PlatformMaxTurbo -gt 0) {
    $script:MaxTurbo = [double]$script:PlatformMaxTurbo
}

# ---- 内存规格（类型/实际频率）----
$script:RamType = ''
$script:RamSpeed = 0
if ($script:OnWindows) {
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
} else {
    $ram = Read-LinuxRamInfo
    if ($ram.Type) { $script:RamType = $ram.Type }
    if ($ram.Speed -gt 0) { $script:RamSpeed = [int]$ram.Speed }
}

if ($script:OnWindows) {
$script:EffMap = [SysMonTopo]::Efficiency()

$script:Query = [SysMonPdh]::Open()
$script:CtrTime = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\% Processor Time')
$script:CtrPerf = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\% Processor Performance')
$script:CtrFreq = $null
try { $script:CtrFreq = [SysMonPdh]::Add($script:Query, '\Processor Information(*)\Processor Frequency') } catch { }

# 进程与每进程 GPU/显存计数器（缺失时不影响其余功能）
$script:CtrProcCpu = $null; $script:CtrProcWs = $null; $script:CtrProcPrio = $null
$script:CtrGpuEng = $null; $script:CtrGpuMem = $null
$script:CtrGpuAdapterDed = $null; $script:CtrGpuAdapterShared = $null
try { $script:CtrProcCpu  = [SysMonPdh]::Add($script:Query, '\Process V2(*)\% Processor Time') } catch { }
try { $script:CtrProcWs   = [SysMonPdh]::Add($script:Query, '\Process V2(*)\Working Set') } catch { }
try { $script:CtrProcPrio = [SysMonPdh]::Add($script:Query, '\Process V2(*)\Priority Base') } catch { }
# GPU Engine / GPU Process Memory：进程图形 GPU% 与专用显存（NVIDIA 的 CUDA 另取 pmon）。
try { $script:CtrGpuEng   = [SysMonPdh]::Add($script:Query, '\GPU Engine(*)\Utilization Percentage') } catch { }
try { $script:CtrGpuMem   = [SysMonPdh]::Add($script:Query, '\GPU Process Memory(*)\Dedicated Usage') } catch { }
# 适配器级 WDDM 显存/共享显存：AMD/Intel/核显的汇总使用率与显存来自 WDDM。
try { $script:CtrGpuAdapterDed = [SysMonPdh]::Add($script:Query, '\GPU Adapter Memory(*)\Dedicated Usage') } catch { }
try { $script:CtrGpuAdapterShared = [SysMonPdh]::Add($script:Query, '\GPU Adapter Memory(*)\Shared Usage') } catch { }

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
}

$script:Temp = $null
$script:TempSource = 'N/A'
$script:Lhm = $null
if ($script:OnWindows) {
    $probeDir = Get-PlatformDataDir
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
} else {
    $t = Get-LinuxTemperature
    $script:Temp = $t.Value
    $script:TempSource = $t.Source
}

$script:NvSmi = $null
if ($script:OnWindows) {
    $smiCmd = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($smiCmd) { $script:NvSmi = $smiCmd.Source }
}
$script:Gpus = New-Object System.Collections.ArrayList
if ($script:OnWindows) { Initialize-WindowsGpus }
else { Initialize-LinuxGpus }
$script:GpuAt = [datetime]::MinValue
$script:GpuQueryJob = $null
$script:GpuPmonJob = $null
$script:GpuVramJob = $null
$script:TempAt = [datetime]::MinValue

if (-not $script:OnWindows) { Initialize-LinuxCounters }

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
    if (-not $script:OnWindows) { return $name }
    if ($name -match '\.exe$') { return $name }
    if ($name -match '^(IDLE|System|Registry|Memory Compression|MemCompression|Secure System|vmmem|vmmemWSL)$') { return $name }
    return $name + '.exe'
}

function Get-NoGpuLabel {
    return 'NO GPU SENSOR'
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

function Update-LinuxProcessList([double]$TotalUsage) {
    $now = Get-Date
    $elapsed = ($now - $script:LinuxProcAt).TotalSeconds
    if ($elapsed -le 0) { $elapsed = 1.0 }
    $prev = $script:LinuxPrevProc
    $cur = @{}
    $list = New-Object System.Collections.Generic.List[object]
    $gpu = $script:GpuProc
    $vram = $script:VramProc
    try {
        foreach ($pd in [IO.Directory]::GetDirectories($script:ProcRoot)) {
            $pidName = Split-Path -Leaf $pd
            if ($pidName -notmatch '^[0-9]+$') { continue }
            $procId = [int]$pidName
            if ($procId -le 0) { continue }
            try {
                $text = [IO.File]::ReadAllText((Join-Path $pd 'stat'))
                $l = $text.IndexOf('(')
                $r = $text.LastIndexOf(')')
                if ($l -lt 0 -or $r -le $l) { continue }
                $nm = $text.Substring($l + 1, $r - $l - 1)
                $f = ($text.Substring($r + 2)) -split '\s+'
                if ($f.Count -lt 22) { continue }
                $ticks = [long]$f[11] + [long]$f[12]
                $start = $f[19]
                $key = "$pidName|$start"
                $cur[$key] = $ticks
                $delta = 0L
                if ($prev.ContainsKey($key)) {
                    $delta = $ticks - [long]$prev[$key]
                    if ($delta -lt 0) { $delta = 0L }
                }
                $cpu = 0.0
                if ($elapsed -gt 0 -and $script:LinuxHZ -gt 0 -and $script:ThreadCount -gt 0) {
                    $cpu = [double]$delta / ([double]$script:LinuxHZ * $elapsed) / [double]$script:ThreadCount * 100.0
                    if ($cpu -lt 0) { $cpu = 0.0 } elseif ($cpu -gt 100.0) { $cpu = 100.0 }
                }
                $mem = [double]([long]$f[21]) * [double]$script:LinuxPageSize
                $nice = 0
                try { $nice = [int]$f[16] } catch { }
                $policy = 0
                if ($f.Count -gt 38) { try { $policy = [int]$f[38] } catch { } }
                $pb = 8
                if ($policy -eq 1 -or $policy -eq 2) { $pb = 24 }
                elseif ($nice -le -10) { $pb = 13 }
                elseif ($nice -lt 0) { $pb = 10 }
                elseif ($nice -eq 0) { $pb = 8 }
                elseif ($nice -le 9) { $pb = 6 }
                else { $pb = 0 }
                $gv = 0.0
                if ($gpu.ContainsKey($procId)) { $gv = [Math]::Min(100.0, [double]$gpu[$procId]) }
                $vv = 0.0
                if ($vram.ContainsKey($procId)) { $vv = [double]$vram[$procId] }
                [void]$list.Add([pscustomobject]@{
                    Name = $nm; Pid = $procId; PrioBase = $pb
                    Cpu = $cpu; Mem = $mem; Gpu = $gv; Vram = $vv
                })
            } catch { }
        }
    } catch { }
    $script:LinuxPrevProc = $cur
    $script:LinuxProcAt = $now
    $idle = 100.0 - $TotalUsage
    if ($idle -lt 0) { $idle = 0 }
    if ($idle -gt 100) { $idle = 100 }
    [void]$list.Add([pscustomobject]@{
        Name = 'IDLE'; Pid = 0; PrioBase = 0
        Cpu = $idle; Mem = 0.0; Gpu = 0.0; Vram = 0.0
    })
    $script:Procs = $list
}

function Update-ProcessList([double]$TotalUsage) {
    if (-not $script:OnWindows) { Update-LinuxProcessList $TotalUsage; return }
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
    if ($script:NvSmi) {
        # WDDM 不统计 CUDA 引擎；与 pmon 的 SM 利用率取较大值。
        $gpuByPid = Merge-ProcessGpu $gpuByPid (Get-NvSmiPmon)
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
        if ($c -lt 0) { $c = 0.0 } elseif ($c -gt 100.0) { $c = 100.0 }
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
    if ($script:OnWindows) {
        if ($script:Primed) {
            $script:Primed = $false
        } else {
            Invoke-Collect
        }
    }
    $script:Prof.collect += $__sw.Elapsed.TotalMilliseconds

    $__sw.Restart()
    if ($script:OnWindows) {
        $usage = [SysMonPdh]::Read($script:CtrTime)
        $perf  = [SysMonPdh]::Read($script:CtrPerf)
        $freq  = @{}
        if ($script:CtrFreq) { $freq = [SysMonPdh]::Read($script:CtrFreq) }
    }
    $script:Prof.reads += $__sw.Elapsed.TotalMilliseconds

    $now = Get-Date
    $asyncNvGpu = (-not $script:OnWindows) -and $script:AsyncGpu -and $script:GpuKind -eq 'nvidia'
    if ($asyncNvGpu) {
        $__sw.Restart()
        Update-Gpu
        $script:Prof.gpu += $__sw.Elapsed.TotalMilliseconds
    } elseif (($now - $script:GpuAt).TotalMilliseconds -ge $GpuInterval) {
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

    if ($script:OnWindows) {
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
    } else {
        $sample = Read-LinuxCpuSample
        $total = $sample.Total
        $cores = $sample.Cores
        $avg = $sample.Avg
        $usageAvg = $sample.UsageAvg
        $peak = $sample.Peak
        $speedMhz = $sample.Speed
    }

    [void]$script:History.Add($total)
    while ($script:History.Count -gt $script:HistoryMax) { $script:History.RemoveAt(0) }

    $__sw.Restart()
    if ($script:OnWindows) {
        $mem = [SysMonMem]::Read()
        $memTotal = [double]$mem.ullTotalPhys
        $memUsed = [double]($mem.ullTotalPhys - $mem.ullAvailPhys)
        $commitTotal = [double]$mem.ullTotalPageFile
        $commitUsed = [double]($mem.ullTotalPageFile - $mem.ullAvailPageFile)
        $memLoad = [double]$mem.dwMemoryLoad
    } else {
        $lm = Read-LinuxMemory
        $memTotal = [double]$lm.MemTotal
        $memUsed = [double]$lm.MemUsed
        $commitTotal = [double]$lm.CommitTotal
        $commitUsed = [double]$lm.CommitUsed
        $memLoad = [double]$lm.MemLoad
    }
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
        MemTotal    = $memTotal
        MemUsed     = $memUsed
        CommitTotal = $commitTotal
        CommitUsed  = $commitUsed
        MemLoad     = $memLoad
        Gpu         = (Get-GpuPrimary)
        Gpus        = @($script:Gpus)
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

function Get-DisplayGpus {
    param($Gpus)
    $out = New-Object System.Collections.ArrayList
    foreach ($g in @($Gpus)) {
        if ($null -eq $g) { continue }
        if (-not $g.Active -and [string]::IsNullOrWhiteSpace([string]$g.Name)) { continue }
        [void]$out.Add($g)
    }
    if ($out.Count -eq 0) {
        [void]$out.Add((New-GpuRecord))
    }
    return @($out)
}

function Get-SnapshotDisplayGpus {
    param($Snap)
    $src = if ($null -ne $Snap.Gpus) { $Snap.Gpus } else { @($Snap.Gpu) }
    return @(Get-DisplayGpus $src)
}

function Get-SummaryRowCount {
    param([int]$GpuCount)
    if ($GpuCount -le 1) { return 5 }
    return 3 + 2 * $GpuCount
}

function Select-Tier {
    param($Size, [int]$CoreN, [int]$GpuCount = 1, [int]$ProcCount = 0, [int]$Scroll = 0)
    $w = $Size.W
    $h = $Size.H
    $tiers = @(
        @{ Name = 'full';    CellW = 26; Gap = 3 },
        @{ Name = 'compact'; CellW = 15; Gap = 3 },
        @{ Name = 'tiny';    CellW = 8;  Gap = 2 }
    )
    if ($Compact) { $tiers = @($tiers[1], $tiers[2]) }

    # 标题1 + 标题后空行1 + 分隔线4（每条线后加一个空行）+ 汇总(随 GPU 数增长) + 表头1 + 页脚(按宽度折行)
    # target 5 是进程区预算；表底分隔线再占 1 行，因此可见进程比原来少 1 行。
    $rangeReserve = Get-ProcRangeReserve $ProcCount $Scroll
    $summaryRows = Get-SummaryRowCount $GpuCount
    $fixed = 1 + 1 + 4 + $summaryRows + 1 + @(Get-FooterLines $w $rangeReserve).Count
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
    $gpuList = @(Get-SnapshotDisplayGpus $Snap)
    $multiGpu = ($gpuList.Count -gt 1)
    $g = $Snap.Gpu
    if ($null -eq $g) { $g = $gpuList[0] }

    # 标题：CPU 规格 → GPU 型号 → 时间
    if ($w -lt 30) {
        $title = ' isSlow  ' + $script:CoreCount + 'C/' + $script:ThreadCount + 'T'
    } else {
        $title = ' isSlow  ' + $script:CpuShort + '  ' + $script:CoreCount + 'C/' + $script:ThreadCount + 'T'
        $gpuName = ''
        if ($multiGpu) {
            $gpuName = (@($gpuList | ForEach-Object { Get-GpuShortName ([string]$_.Name) } | Where-Object { $_ }) -join ' + ')
        } elseif ($g.Name) {
            $gpuName = Get-GpuShortName ([string]$g.Name)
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
    # 高度预算：标题1 + 标题后空行1 + 分隔线4（每条线后加一个空行）+ 汇总(随 GPU 数增长) + 表头1 + 页脚(动态)
    # minProc 3 是进程行预算；表底分隔线另占 1 行，整帧高度不变。
    $procTotal = if ($Snap.Procs) { [int]$Snap.Procs.Count } else { 0 }
    $rangeReserve = Get-ProcRangeReserve $procTotal $script:Scroll
    $footerLines = @(Get-FooterLines $w $rangeReserve)
    $summaryRows = Get-SummaryRowCount $gpuList.Count
    $fixed = 1 + 1 + 4 + $summaryRows + 1 + $footerLines.Count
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

    # ---- 汇总（每核之后）：CPU / 每块 GPU + VRAM / 内存 / 提交 ----
    # 统一列：标签 7 列 + 等长条 + 百分比 4 列 + 主值列 + 附加信息列。
    # 多显卡时每块 GPU 各占 GPU/VRAM 两行（标签 GPU1/VRAM1…），行尾显示型号。
    $u = $Snap.TotalUsage
    $tempStr = Format-Temp $Snap.Temp
    if ($Snap.Temp -ne $null -and ($script:TempSource -eq 'ACPI' -or $script:TempSource -eq 'thermal')) { $tempStr += ' ' + $script:TempSource }
    $memPct = if ($Snap.MemTotal -gt 0) { $Snap.MemUsed / $Snap.MemTotal * 100.0 } else { 0.0 }
    $cPct = if ($Snap.CommitTotal -gt 0) { $Snap.CommitUsed / $Snap.CommitTotal * 100.0 } else { 0.0 }
    if ($memPct -gt 100.0) { $memPct = 100.0 }
    if ($cPct -gt 100.0) { $cPct = 100.0 }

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

            $memV = (Format-GB $Snap.MemUsed) + '/' + (Format-GB $Snap.MemTotal) + 'G'
            $memX = ''
            if ($Snap.RamType -and $Snap.RamSpeed -gt 0) {
                $memX = if ($w -ge 51) { $Snap.RamType + '-' + $Snap.RamSpeed } else { [string]$Snap.RamSpeed }
            } elseif ($Snap.RamSpeed -gt 0) { $memX = [string]$Snap.RamSpeed }
            $comV = (Format-GB $Snap.CommitUsed) + '/' + (Format-GB $Snap.CommitTotal) + 'G'
            $comX = ''
        }
        if ($w -lt 30) { $cpuX = '' }

        $sumRows = New-Object System.Collections.ArrayList
        [void]$sumRows.Add(@{ L = 'CPU'; P = $u; V = $cpuV; X = $cpuX; Name = ''; ShortX = $tempStr })

        for ($gi = 0; $gi -lt $gpuList.Count; $gi++) {
            $gpu = $gpuList[$gi]
            $suffix = if ($multiGpu) { [string]($gi + 1) } else { '' }
            $gLabel = 'GPU' + $suffix
            $vLabel = 'VRAM' + $suffix
            $gName = ''
            if ($multiGpu) {
                $gName = Get-GpuShortName ([string]$gpu.Name)
                if (-not $gName) { $gName = 'GPU' + $suffix }
            }
            $gu = if ($gpu.Util -ne $null) { [double]$gpu.Util } else { $null }
            $gt = if ($gpu.Temp -ne $null) { [double]$gpu.Temp } else { $null }
            $gp = if ($gpu.Power -ne $null) { [double]$gpu.Power } else { $null }
            $gclk = if ($gpu.Clk -ne $null) { [double]$gpu.Clk } else { $null }
            $gmax = if ($gpu.MaxClk -ne $null) { [double]$gpu.MaxClk } else { $null }
            $mp = $null
            if ($gpu.MemTotal -ne $null -and [double]$gpu.MemTotal -gt 0 -and $gpu.MemUsed -ne $null) {
                $mp = [double]$gpu.MemUsed / [double]$gpu.MemTotal * 100.0
                if ($mp -lt 0.0) { $mp = 0.0 }
                if ($mp -gt 100.0) { $mp = 100.0 }
            }
            if ($longFmt) {
                $gpuV = '--'
                if ($gclk -ne $null) { $gpuV = ('{0:0} MHz' -f $gclk) }
                elseif (-not $gpu.Active -and -not $multiGpu) { $gpuV = Get-NoGpuLabel }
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
                if ($gpu.MemUsed -ne $null -and $gpu.MemTotal -ne $null) {
                    $vramV = ('{0:0}/{1:0} MB' -f [double]$gpu.MemUsed, [double]$gpu.MemTotal)
                }
                $vramX = ''
                if ($gpu.MemClk -ne $null) {
                    $vramX = if ($gpu.MaxMemClk -ne $null) { ('{0:0}/{1:0} MHz' -f [double]$gpu.MemClk, [double]$gpu.MaxMemClk) } else { ('{0:0} MHz' -f [double]$gpu.MemClk) }
                }
            } else {
                $gpuV = '--'
                if ($gclk -ne $null) { $gpuV = ('{0:0}M' -f $gclk) }
                elseif (-not $gpu.Active -and -not $multiGpu) { $gpuV = Get-NoGpuLabel }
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
                if ($w -lt 30) { $gpuX = '' }
                $vramV = '--'
                if ($gpu.MemUsed -ne $null -and $gpu.MemTotal -ne $null) {
                    $vramV = ('{0:0}/{1:0}M' -f [double]$gpu.MemUsed, [double]$gpu.MemTotal)
                }
                $vramX = ''
                if ($gpu.MemClk -ne $null) {
                    $vramX = if ($gpu.MaxMemClk -ne $null) { ('{0:0}/{1:0}M' -f [double]$gpu.MemClk, [double]$gpu.MaxMemClk) } else { ('{0:0}M' -f [double]$gpu.MemClk) }
                }
            }
            [void]$sumRows.Add(@{ L = $gLabel; P = $gu; V = $gpuV; X = $gpuX; Name = $gName; ShortX = $(if ($gt -ne $null) { Format-Temp $gt } else { '' }) })
            [void]$sumRows.Add(@{ L = $vLabel; P = $mp; V = $vramV; X = $vramX; Name = ''; ShortX = '' })
        }
        [void]$sumRows.Add(@{ L = 'MEM'; P = $memPct; V = $memV; X = $memX; Name = ''; ShortX = '' })
        [void]$sumRows.Add(@{ L = 'COMMIT'; P = $cPct; V = $comV; X = $comX; Name = ''; ShortX = '' })

        # 主值列宽按实际最长值动态计算，避免旧版 20 格留下的大段空白。
        $valW = 2
        foreach ($row in $sumRows) {
            $dw = Get-DisplayWidth ([string]$row.V)
            if ($dw -gt $valW) { $valW = $dw }
        }

        # 所有汇总条统一 10 格；不再按宽度拉长/对齐。
        $sumBarW = 10

        # 附加列首个字段（Max / 显存频率 / 内存规格）右对齐；其余附加字段保持原间距。
        $xFirstW = 0
        foreach ($row in $sumRows) {
            $s = [string]$row.X
            if ($s -eq '') { continue }
            $dw = Get-DisplayWidth (@($s -split '  ', 2)[0])
            if ($dw -gt $xFirstW) { $xFirstW = $dw }
        }
        foreach ($row in $sumRows) {
            $vText = Pad-Left ([string]$row.V) $valW
            $bar = if ($row.P -eq $null) { ' ' * $sumBarW } else { New-Bar $row.P $sumBarW }
            $pct = if ($row.P -eq $null) { '  --' } else { '{0,3:0}%' -f [Math]::Round($row.P) }
            $prefix = ' ' + ([string]$row.L).PadRight(7) + $bar + ' ' + $pct + '  ' + $vText
            $xText = [string]$row.X
            if ($xText) {
                $xParts = @($xText -split '  ', 2)
                $xCandidate = Pad-Left $xParts[0] $xFirstW
                if ($xParts.Count -gt 1) { $xCandidate += '  ' + $xParts[1] }
                if ((Get-DisplayWidth ($prefix + '  ' + $xCandidate)) -le $w) { $xText = $xCandidate }
            }
            $line = $prefix
            if ($xText) { $line = $prefix + '  ' + $xText }
            if ($row.X -and (Get-DisplayWidth $line) -gt $w) {
                $shortX = [string]$row.ShortX
                if ($shortX -and (Get-DisplayWidth ($prefix + '  ' + $shortX)) -le $w) { $line = $prefix + '  ' + $shortX }
                else { $line = $prefix }
            }
            if ($row.Name) {
                $avail = $w - (Get-DisplayWidth $line) - 2
                if ($avail -lt 6 -and $xText) {
                    $line = $prefix
                    if ($row.ShortX -and (Get-DisplayWidth ($line + '  ' + [string]$row.ShortX)) -le ($w - 8)) {
                        $line += '  ' + [string]$row.ShortX
                    }
                    $avail = $w - (Get-DisplayWidth $line) - 2
                }
                if ($avail -ge 1) {
                    $line += '  ' + (Trunc-Display ([string]$row.Name) $avail)
                }
            }
            [void]$lines.Add($line)
        }
    } else {
        # 极窄屏：无条；每块 GPU 仍各占 GPU/VRAM 两行。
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
        for ($gi = 0; $gi -lt $gpuList.Count; $gi++) {
            $gpu = $gpuList[$gi]
            $suffix = if ($multiGpu) { [string]($gi + 1) } else { '' }
            $gLabel = 'GPU' + $suffix
            $vLabel = 'VRAM' + $suffix
            $gName = ''
            if ($multiGpu) {
                $gName = Get-GpuShortName ([string]$gpu.Name)
                if (-not $gName) { $gName = 'GPU' + $suffix }
            }
            $gu = if ($gpu.Util -ne $null) { [double]$gpu.Util } else { $null }
            $gt = if ($gpu.Temp -ne $null) { [double]$gpu.Temp } else { $null }
            $gp = if ($gpu.Power -ne $null) { [double]$gpu.Power } else { $null }
            $gclk = if ($gpu.Clk -ne $null) { [double]$gpu.Clk } else { $null }
            $gmax = if ($gpu.MaxClk -ne $null) { [double]$gpu.MaxClk } else { $null }
            $mp = $null
            if ($gpu.MemTotal -ne $null -and [double]$gpu.MemTotal -gt 0 -and $gpu.MemUsed -ne $null) {
                $mp = [double]$gpu.MemUsed / [double]$gpu.MemTotal * 100.0
                if ($mp -lt 0.0) { $mp = 0.0 }
                if ($mp -gt 100.0) { $mp = 100.0 }
            }
            $gpuPct = if ($gu -ne $null) { '{0,3:0}%' -f [Math]::Round($gu) } else { '  --' }
            if ($gpu.Active) {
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
                $base = (' ' + $gLabel.PadRight(7)) + $gpuPct + '  ' + $gpuV
                if ($multiGpu -and $gName) {
                    # 多卡窄屏时优先显示型号，附加的 Max/温度/功耗仅在完整放得下时附上。
                    $line = $base
                    $avail = $w - (Get-DisplayWidth $line) - 2
                    if ($avail -ge 1) { $line += '  ' + (Trunc-Display $gName $avail) }
                    if ($gpuX) {
                        $candLine = $line + '  ' + $gpuX
                        if ((Get-DisplayWidth $candLine) -le $w) { $line = $candLine }
                    }
                    [void]$lines.Add($line)
                } else {
                    $line = $base
                    if ($gpuX) {
                        $candLine = $base + '  ' + $gpuX
                        if ((Get-DisplayWidth $candLine) -le $w) { $line = $candLine }
                        else {
                            $gpuMax = if ($gmax -ne $null) { 'Max ' + ('{0:0}M' -f $gmax) } else { '' }
                            if ($gpuMax -and (Get-DisplayWidth ($base + '  ' + $gpuMax)) -le $w) { $line = $base + '  ' + $gpuMax }
                        }
                    }
                    [void]$lines.Add($line)
                }
            } elseif ($multiGpu -and $gName) {
                $line = (' ' + $gLabel.PadRight(7)) + $gpuPct
                $avail = $w - (Get-DisplayWidth $line) - 2
                if ($avail -ge 1) { $line += '  ' + (Trunc-Display $gName $avail) }
                [void]$lines.Add($line)
            } else {
                $gpuLine = (' ' + $gLabel.PadRight(7)) + $gpuPct + '  ' + (Get-NoGpuLabel)
                if ((Get-DisplayWidth $gpuLine) -gt $w) { $gpuLine = (' ' + $gLabel.PadRight(7)) + $gpuPct }
                [void]$lines.Add($gpuLine)
            }
            $vramPct = if ($mp -ne $null) { '{0,3:0}%' -f [Math]::Round($mp) } else { '  --' }
            [void]$lines.Add((' ' + $vLabel.PadRight(7)) + $vramPct)
        }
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
    $ci = Get-ConsoleInfoRaw
    $iw = $ci.W; $ih = $ci.H
    $cw = ''; $ch = ''
    try { $cw = [Console]::WindowWidth; $ch = [Console]::WindowHeight } catch { }
    Write-Diag ('start pid=' + $PID + ' ps=' + $PSVersionTable.PSVersion + ' edition=' + $PSVersionTable.PSEdition)
    Write-Diag ('env TERM=' + $env:TERM + ' SSH_CONNECTION=' + $env:SSH_CONNECTION + ' SSH_CLIENT=' + $env:SSH_CLIENT + ' SSH_TTY=' + $env:SSH_TTY + ' LINES=' + $env:LINES + ' COLUMNS=' + $env:COLUMNS)
    Write-Diag ('console info=' + $iw + 'x' + $ih + ' detail=' + (Get-ConsoleDetail) + ' consoleWindow=' + $cw + 'x' + $ch + ' redirected=' + $script:IsRedirected + ' canRedraw=' + $script:CanRedraw)
}

function Close-Resources {
    foreach ($cap in @($script:GpuQueryJob, $script:GpuPmonJob, $script:GpuVramJob)) {
        if ($cap) { Stop-GpuCapture $cap }
    }
    $script:GpuQueryJob = $null
    $script:GpuPmonJob = $null
    $script:GpuVramJob = $null
    if ($script:OnWindows -and $script:Query -ne [IntPtr]::Zero) {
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
    $jsonGpus = @(@($snap.Gpus) | Where-Object {
        $null -ne $_ -and ($_.Active -or -not [string]::IsNullOrWhiteSpace([string]$_.Name))
    } | ForEach-Object {
        [ordered]@{
            name               = [string]$_.Name
            active             = [bool]$_.Active
            usagePercent       = Get-RoundedValue $_.Util 1
            clockMhz           = Get-RoundedValue $_.Clk 0
            maxClockMhz        = Get-RoundedValue $_.MaxClk 0
            tempC              = Get-RoundedValue $_.Temp 1
            powerW             = Get-RoundedValue $_.Power 1
            memoryUsedMB       = Get-RoundedValue $_.MemUsed 0
            memoryTotalMB      = Get-RoundedValue $_.MemTotal 0
            memoryClockMhz     = Get-RoundedValue $_.MemClk 0
            maxMemoryClockMhz  = Get-RoundedValue $_.MaxMemClk 0
        }
    })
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
    $platformName = if ($script:OnWindows) { 'windows' } else { 'linux' }
    $obj = [ordered]@{
        schema    = 'isslow.snapshot.v1'
        name      = 'isSlow'
        version   = $script:AppVersion
        platform  = $platformName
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
        gpus      = $jsonGpus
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
            percent      = if ($snap.CommitTotal -gt 0) { [Math]::Min(100.0, (Get-RoundedValue ($snap.CommitUsed / $snap.CommitTotal * 100) 1)) } else { 0 }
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
    $gpuCount = @(Get-SnapshotDisplayGpus $Snap).Count
    $tier = Select-Tier $size $Snap.Cores.Count $gpuCount $procCount $script:Scroll
    $script:PadLines = $false
    $script:SingleFrameMode = $true
    try { $frame = Build-Frame $Snap $size $tier } finally { $script:SingleFrameMode = $false }
    Write-Output $frame
}

# Linux：按行定位 + 清行，避免整行写满时触发自动换行。
function Write-AnsiFrame {
    param($Frame)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append($script:EscS + '[H')
    for ($i = 0; $i -lt $Frame.Count; $i++) {
        [void]$sb.Append($script:EscS + '[' + ($i + 1) + ';1H')
        [void]$sb.Append($Frame[$i])
        [void]$sb.Append($script:EscS + '[K')
    }
    [void]$sb.Append($script:EscS + '[J')
    Write-Ansi $sb.ToString()
}

# 直接写控制台屏幕缓冲区（Windows）；Linux 使用 ANSI 逐行定位。
function Write-FrameBuffer {
    param($Frame, [int]$W)
    if (-not $script:OnWindows) {
        Write-AnsiFrame $Frame
        $script:PrevLines = $Frame.Count
        return
    }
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
    if (-not $script:OnWindows) {
        Write-Ansi ($script:EscS + '[2J' + $script:EscS + '[H')
        Write-AnsiFrame $Frame
        $script:PrevLines = $Frame.Count
        return
    }
    try { [Console]::Clear() } catch { }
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
    Write-Output '(Host cannot redraw in place; printed one frame. Use -Once or a real terminal.)'
    Close-Resources
    return
}

$script:PadLines = $true
$script:PrevLines = 0
$script:RenderMode = if ($ForceClear) { 'clear' } else { 'buffer' }
Write-Diag ('mode=live render=' + $script:RenderMode + ' vt=' + $script:VtCapable)

function Blank-ScreenLive {
    param([int]$W, [int]$H)
    if (-not $script:OnWindows) {
        Write-Ansi ($script:EscS + '[2J' + $script:EscS + '[H')
        $script:PrevLines = 0
        return
    }
    $rows = [Math]::Min($H, 200)
    for ($i = 0; $i -lt $rows; $i++) { [SysMonOut]::BlankRow($i, $W) }
    $script:PrevLines = 0
}

try {
    # 进入备用屏幕：终端的滚动历史不再包含仪表盘，滚轮/向上滚动也不会
    # 把整屏推走；退出时恢复原来的 shell 内容。
    if ($script:VtCapable) {
        try {
            if (Enter-ConsoleAltScreen) {
                $script:AltScreenActive = $true
                if ($script:OnWindows) {
                    try { [Console]::Clear() } catch { }
                    try { Move-ConsoleTo 0 0 } catch { }
                }
            }
        } catch { $script:AltScreenActive = $false }
    }
    Set-ConsoleCursor $false

    # 实时模式启动时取一次同步样本，确保首帧有完整 GPU 数据；之后全部异步轮询。
    if (-not $script:OnWindows -and $script:GpuKind -eq 'nvidia' -and -not $NoGpu) {
        try {
            $__swPrime = [Diagnostics.Stopwatch]::StartNew()
            $primeAt = Get-Date
            Update-Gpu
            $script:Prof.gpu += $__swPrime.Elapsed.TotalMilliseconds
            $script:GpuAt = $primeAt
        } catch { }
    }
    $script:AsyncGpu = $true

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
            Write-Diag ('size ' + $size.W + 'x' + $size.H + ' ' + (Get-ConsoleDetail))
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
        $gpuCount = @(Get-SnapshotDisplayGpus $last).Count
        $tier = Select-Tier $size $last.Cores.Count $gpuCount $procCount $script:Scroll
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
    Set-ConsoleCursor $true
    if ($script:AltScreenActive) {
        try {
            [void](Exit-ConsoleAltScreen)
            Write-Diag ('alt off ' + (Get-ConsoleDetail))
        } catch { }
    } else {
        try {
            $row = $script:PrevLines
            if ($row -lt 0) { $row = 0 }
            $maxRow = 0
            $ci = Get-ConsoleInfoRaw
            if ($ci.H -gt 0) { $maxRow = $ci.H - 1 }
            if ($row -gt $maxRow) { $row = $maxRow }
            Move-ConsoleTo 0 $row
            [Console]::Out.Write("`n")
        } catch { }
    }
    Write-Diag ('exit frames=' + $script:Prof.frames + ' render=' + $script:RenderMode)
    Close-Resources
    if ($Profile) {
        try {
            $script:Prof['renderMode'] = $script:RenderMode
            $script:Prof | ConvertTo-Json | Set-Content -Path (Join-Path (Get-PlatformTempDir) 'isslow-profile.json') -Encoding UTF8
        } catch { }
    }
}


