# isSlow — Windows & Linux terminal system monitor

[中文](README.zh-CN.md) · English

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![Downloads](https://img.shields.io/github/downloads/hyqzz/isSlow/total)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#install)
[![Linux](https://img.shields.io/badge/Linux-PowerShell%207-5391FE)](#linux)
[![Website](https://img.shields.io/badge/website-hyqzz.github.io%2FisSlow-58a6ff)](https://hyqzz.github.io/isSlow/)

> **Task slow? PC slow? Open isSlow.**

![isSlow running with the same monochrome interface on Windows and Linux](assets/demo.gif)

isSlow puts **per-logical-processor load and clocks, CPU/GPU clocks and temperatures, VRAM, memory, commit charge and processes** on one terminal screen. It provides clues to distinguish a heavy workload from a machine that may be limited by power, temperature or another resource—without claiming to diagnose every slowdown from one metric.

The dashboard is deliberately **monochrome, aligned and compact**: no color alerts, no decorative graphs, no driver or service installed by the monitor. Use it locally or over SSH, interactively or as JSON for scripts and AI agents. **No color needed to see what matters.**

> **isSlow** is the product name; the command is **`isslow`**. The core monitor is an auditable PowerShell script. Windows PowerShell 5.1 and PowerShell 7 are supported on Windows; Linux requires PowerShell 7.

## Why it exists

Utilization alone cannot explain performance:

- **High load + reasonable clocks**: the workload is heavy; the CPU readings do not, by themselves, show a clock limitation. Other bottlenecks may still exist.
- **High load + unusually low clocks + high temperature**: the workload is heavy and the machine may also be thermally or power limited.
- **High load + unusually low clocks without high temperature**: check power policy, scheduler, driver, virtualization and other constraints.
- **High COMMIT or VRAM pressure**: memory pressure may contribute to paging, allocation failures or poor throughput.

These are **diagnostic clues, not a universal verdict**. isSlow makes them easy to inspect together, including in a plain SSH session.

## Platform support

| Capability | Windows | Linux |
|---|---|---|
| Overall and per-logical-processor CPU | PDH / Windows 11 24H2+ Task Manager time formula | `/proc/stat` time deltas |
| Per-core current clocks | PDH; Windows E-core estimates marked `~` | `cpufreq`, with `/proc/cpuinfo` fallback |
| Summary CPU Speed | Task Manager `_Total` performance × base | Mean current core frequency; not presented as a Task Manager value |
| Hybrid topology | P/E labels from Windows topology | Kernel `cpu_core`/`cpu_atom`, with capacity/frequency fallbacks |
| CPU temperature | LHM when available, otherwise labelled ACPI zone | hwmon/thermal sources |
| NVIDIA GPU | `nvidia-smi` + WDDM | `nvidia-smi`, including supported process data |
| AMD / Intel GPU | WDDM utilization and per-process data; extended summary clocks/temp/power currently NVIDIA-only | Driver sysfs/hwmon where exposed; DRM `fdinfo` for supported usage and process data |
| Process memory | Working set (private + shared) | Resident set size (RSS) |
| Memory and commit | Windows memory and page-file counters | `/proc/meminfo`, including `Committed_AS` and `CommitLimit` |
| Interactive dashboard | Win32 console | ANSI terminal |
| `-Once` / `-Json` / same keys and layout | Yes | Yes |

Missing or inaccessible sensors show `--`/a labelled unavailable state; JSON uses `null` where appropriate. Sensor availability depends on hardware, drivers, permissions and virtualization. WSL can run the dashboard, but may not expose physical-host clocks, temperatures or GPUs.

## Features

- **Clear at a glance**: per-core grid, aligned summary and process table in a fixed hierarchy; current clocks sit next to load and `Max` values.
- **Cross-platform, same experience**: Windows and Linux use the same monochrome ASCII layout, sorting keys, scrolling, `-Once` and versioned JSON schema.
- **Process insight**: CPU%, memory, priority, GPU% and VRAM where supported; sort by N/I/P/C/G/M/V, reverse direction, scroll and page.
- **GPU details**: utilization, VRAM, current/max clocks, temperature and power when the platform and driver expose them. Process GPU% uses the busiest supported engine rather than a sum.
- **Terminal and SSH friendly**: alternate-screen rendering, resize handling, full-height process table and compact layouts down to 20 columns. From a phone, use a terminal/SSH client to view the Windows or Linux host.
- **Automation ready**: `isslow -Once` for plain text and `isslow -Json` for scripts, CI and AI agents. Snapshots include `"platform": "windows" | "linux"`.
- **Read-only monitoring**: no telemetry, no network requests by the monitor, no service and no driver installation. Installers only copy files and perform their documented PATH/runtime setup.

## Install

### Windows

Requirements: Windows 10 1709+ / Windows 11; Windows PowerShell 5.1 or PowerShell 7. No administrator rights are required for the standard install.

One line:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

Open a new terminal and run:

```powershell
isslow
```

The default root is `%LOCALAPPDATA%\Programs\isslow`; only its `bin\` directory is added to the user PATH. If `isslow` is not found, open a new terminal or run `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd` directly.

Scoop:

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

Update with `scoop update isslow`.

Manual: download `isslow-v*.zip` from [Releases](https://github.com/hyqzz/isSlow/releases), extract it, run `isslow.cmd`, and verify the SHA256 published with the Release:

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

Uninstall:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

### Linux

Requirements: Linux with PowerShell 7 (`pwsh`). The installer supports `curl` or `wget`. Standard monitoring needs no root for commonly exposed counters; some process, memory and sensor data can be restricted by system permissions.

One line:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

If `pwsh` is not installed, let the installer download and verify a portable PowerShell 7 runtime:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh -s -- --with-pwsh
```

The default application directory is `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`, and the command is linked into `${XDG_BIN_HOME:-$HOME/.local/bin}`. Add that bin directory to PATH if necessary.

Homebrew on Linux (installs the PowerShell dependency through the formula):

```bash
brew install hyqzz/tap/isslow
```

Upgrade with `brew update && brew upgrade isslow`.

Manual: download the Linux `isslow-v*-linux-x86_64.tar.gz` from [Releases](https://github.com/hyqzz/isSlow/releases), verify its Release SHA256, extract it, and run the included `isslow` launcher with PowerShell 7 available.

Uninstall an installation made in the default directories:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

If you used `--add-path` or edited `~/.profile`, remove the marked PATH block manually. Custom installations accept `--install-dir` and `--bin-dir`; see `install.sh -h` and `uninstall.sh -h`.

> Review install scripts before piping them to a shell. Release archives and published SHA256 values are available if you prefer manual installation.

## Usage

```bash
isslow                    # live dashboard, 1000 ms refresh
isslow -Interval 500      # refresh every 500 ms
isslow -Once              # print one plain-text frame
isslow -Json              # print one JSON snapshot
isslow -Version           # print version
isslow -Help              # full built-in help
```

### Keys

| Key | Action |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | Sort by name / PID / priority / CPU / GPU / memory / VRAM; press again to reverse |
| `↑` `↓` | Scroll the process table |
| `PgUp` `PgDn` | Page |
| `Home` `End` | Jump to start / end |
| `Space` | Pause / resume |
| `q` / `Esc` | Quit |

### Options

| Option | Meaning |
|---|---|
| `-Interval <ms>` | Refresh interval, default 1000, minimum 100 |
| `-Once` | Print one frame and exit |
| `-Json` | Print one JSON snapshot and exit |
| `-Duration <sec>` | Exit after N seconds; 0 runs indefinitely |
| `-Cols <n>` / `-Rows <n>` | Override width/height |
| `-Sort name\|pid\|prio\|cpu\|gpu\|mem\|vram` | Initial process sort |
| `-Ascending` | Initial ascending order |
| `-ScrollTo <n>` | Initial process row |
| `-GpuInterval <ms>` | Minimum GPU sampling interval |
| `-NoGpu` | Disable GPU collection |
| `-MaxTurboMHz <m>` | Override maximum CPU clock |
| `-ECoreBaseMHz <m>` | Windows E-core base override |
| `-NoHybrid` | Treat all cores as non-hybrid |
| `-NoLhm` | Skip the Windows LibreHardwareMonitor probe |
| `-NoVt` | Disable the alternate screen |
| `-ForceInteractive` | Attempt live mode when redirected |
| `-ForceClear` | Force clear-screen rendering |
| `-Compact` | Compact core layout without bars |
| `-Log` | Write diagnostics to the platform data directory |
| `-Version` | Print version |

`-NoColor` and `-Ascii` remain for compatibility; output is always monochrome ASCII.

### JSON

```bash
isslow -Json
```

Excerpt (values are illustrative of the schema, not a benchmark):

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.3.1",
  "platform": "linux",
  "timestamp": "2026-11-30T12:00:00.0000000+08:00",
  "cpu": {
    "name": "Example CPU",
    "cores": 8,
    "threads": 16,
    "usagePercent": 42.1,
    "avgMhz": 3120,
    "speedMhz": 3120,
    "maxTurboMhz": 4800,
    "tempC": 68.4,
    "tempSource": "hwmon",
    "perCore": [
      { "label": "C0", "usagePercent": 51.2, "mhz": 4100, "estimated": false }
    ]
  },
  "memory": { "usedGB": 14.4, "totalGB": 31.7, "percent": 45.4, "ramType": "", "ramSpeed": null },
  "commit": { "usedGB": 20.1, "totalGB": 36.5, "percent": 55.1 },
  "processes": [
    { "name": "ffmpeg", "pid": 5180, "priority": "NORM", "cpuPercent": 88.4, "memoryMB": 640, "gpuPercent": null, "vramMB": null }
  ]
}
```

Do not infer identical metric semantics across operating systems merely because field names match. In particular, Windows `speedMhz` follows Task Manager Speed, Linux `speedMhz` is mean current core frequency, and process memory is working set on Windows versus RSS on Linux.

## Layout and data sources

```text
Title       CPU model + optional GPU model + cores/threads + time
Cores       Column-major per-logical-processor load and current clock
Summary     CPU / GPU / VRAM / MEM / COMMIT, aligned columns
Processes   NAME PID PRIO CPU% MEM GPU% VRAM, subject to supported sensors and width
Footer      Sort/scroll/pause/quit help and the current process range
```

- Windows CPU usage and process CPU use CPU time / (elapsed × logical processors), matching Windows 11 24H2+ Task Manager; older Task Manager builds used `Processor Utility` for overall CPU.
- Linux CPU usage uses `/proc/stat` deltas, excluding idle and iowait from busy time; process CPU uses `/proc/<pid>/stat` normalized to the machine's logical processors.
- Windows summary Speed is `_Total % Processor Performance × base`; Linux summary Speed is mean current core frequency. Per-core values remain separate.
- Windows E-core clocks use EBase estimates and are marked `~`. Linux labels non-hybrid CPUs as `C0...`; hybrid labels use kernel topology when available, with documented capacity/frequency fallbacks.
- Windows GPU utilization/dedicated VRAM use WDDM and extended clocks/temp/power use `nvidia-smi`. Linux uses `nvidia-smi` or AMD/Intel sysfs/hwmon; supported DRM `fdinfo` data is deduplicated by DRM client and uses the busiest engine for process GPU%.
- Maximum CPU clock comes from OS frequency tables where available, with `cpu-turbo.json` as a fallback; unknown values show `--`.
- Linux RAM type/speed is optional and may require root plus `dmidecode`; unavailable details remain blank.

## When to choose something else

| Tool | Choose it when | How isSlow fits |
|---|---|---|
| Task Manager | You want the built-in Windows GUI and general system views | isSlow focuses on a terminal/SSH view with per-core clocks and temperatures beside load |
| HWiNFO | You need deep sensor coverage | isSlow is not a sensor database or a replacement for comprehensive hardware diagnostics |
| htop / btop / bottom and similar TUIs | You want rich process management, trees, history, plugins or a tool native to your platform | isSlow focuses on a compact monochrome view of load, clocks, temperatures and processes with the same Windows/Linux experience |
| `nvidia-smi` | You only need NVIDIA-specific data and controls | isSlow places supported NVIDIA data beside CPU, memory and processes |

No “best” monitor fits every job. isSlow is for quickly inspecting performance clues without turning the dashboard into a full administration suite.

## Use cases

- Builds, renders and transcodes that feel slower than expected.
- Remote Windows or Linux machines over SSH, including from a phone terminal.
- Laptops and small servers where power or thermal limits may matter.
- Local AI, GPU compute and other workloads where clocks, VRAM and process activity need to be seen together.
- Scripts, CI and AI agents that need a versioned JSON snapshot with an explicit platform field.

## Limitations

- Windows and Linux are supported; macOS is not currently supported.
- Sensors and process GPU data depend on OS, hardware, drivers and permissions. Missing values are not evidence of zero activity.
- Windows CPU package temperature may require a driver; under HVCI isSlow may show a labelled ACPI thermal-zone value instead.
- Windows E-core clocks are estimated (`~`). Linux topology and clock availability vary by kernel and hardware.
- Windows extended GPU clocks/temp/power currently require NVIDIA. Linux AMD/Intel extended data is available only when the driver exposes the relevant sysfs/hwmon files.
- Virtual machines, containers and WSL can expose different or incomplete resources from the physical host.
- A one-screen snapshot provides clues, not proof of a specific root cause. Network, disk, software and scheduling issues may require other tools.
- isSlow is not affiliated with [pretix/slowtop](https://github.com/pretix/slowtop), the PostgreSQL slow-query tool.

## Security & privacy

- The monitor does not make network requests, change power settings, install services or load drivers.
- The monitor reads OS/driver counters and writes only documented cache/state/log data. Windows uses `%LOCALAPPDATA%\isslow`; Linux optional logs use `${XDG_STATE_HOME:-$HOME/.local/state}/isslow`.
- Installers need network access to download files. Windows installation copies to `%LOCALAPPDATA%\Programs\isslow` and updates user PATH; Linux installation copies to the XDG directories and can optionally download PowerShell or edit `~/.profile` when `--add-path` is explicitly requested.
- Prefer Release archives and verify the published SHA256. Review scripts before executing remote content.

See [SECURITY.md](SECURITY.md), [FAQ.md](FAQ.md) and [SUPPORT.md](SUPPORT.md).

## Roadmap

Near-term work focuses on threshold checks, JSON documentation and more hardware compatibility reports. Linux support, including AMD/Intel driver-backed GPU paths, has already shipped in v3.3.x. See [ROADMAP.md](ROADMAP.md).

## Contributing

Issues, hardware reports and PRs are welcome. Before a PR, run `.\tests\isslow.Tests.ps1` on Windows and `pwsh ./tests/isslow.Tests.ps1` on Linux, and check widths 20–200 plus ASCII output. See [CONTRIBUTING.md](CONTRIBUTING.md).

If isSlow saves you time, a Star helps other users find it. Questions and ideas belong in Issues or Discussions.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for release history, including Linux support in v3.3.0 and Linux Intel GPU/installer improvements in v3.3.1.

## License

MIT © 2026 hyqzz · **Created by hyqzz · An [ICodeStar](https://icodestar.net/) project.**
