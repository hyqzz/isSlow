# isSlow — Windows & Linux terminal system monitor

[Official page](https://icodestar.net/cases/isslow/) · [Documentation](https://hyqzz.github.io/isSlow/) · [中文](README.zh-CN.md)

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#windows)
[![Linux](https://img.shields.io/badge/Linux-PowerShell%207-5391FE)](#linux)

> **Task slow? PC slow? Open isSlow.**

![isSlow showing load, clocks, temperatures and processes in one terminal screen](assets/demo.png)

isSlow brings **per-core load and clocks, CPU/GPU temperatures, memory, commit charge and processes** into one terminal screen on Windows and Linux. It helps you see whether a slow task is simply heavy, or whether clock, heat or memory readings suggest the machine is holding back.

The interface is deliberately **monochrome, aligned and compact**. It uses no color alerts or decorative charts, works over SSH, and can also print a single frame or JSON snapshot for scripts.

> The product is **isSlow**; the command is **`isslow`**. The core monitor is an auditable PowerShell script. Windows supports Windows PowerShell 5.1 or PowerShell 7; Linux requires PowerShell 7.

## Install

### Windows

Windows 10 1709+ / Windows 11. PowerShell 5.1 or PowerShell 7. No administrator rights for the standard install.

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

Open a new terminal and run:

```powershell
isslow
```

<details>
<summary>Windows installation details</summary>

The default root is `%LOCALAPPDATA%\Programs\isslow`; only its `bin\` folder is added to the user PATH. If the command is not found, open a new terminal or run `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd`.

Scoop:

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

Update with `scoop update isslow`.

Manual install: download `isslow-v*.zip` from [Releases](https://github.com/hyqzz/isSlow/releases), extract it and run `isslow.cmd`. Verify the Release SHA256 with:

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

Uninstall:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

</details>

### Linux

Linux with PowerShell 7 (`pwsh`) and `curl` or `wget`.

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

If PowerShell is not installed, the installer can download and verify a portable runtime:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh -s -- --with-pwsh
```

Then run:

```bash
isslow
```

<details>
<summary>Linux installation details</summary>

The default application directory is `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`; the command is linked into `${XDG_BIN_HOME:-$HOME/.local/bin}`. Add that directory to PATH if needed.

Homebrew on Linux:

```bash
brew install hyqzz/tap/isslow
```

Update with `brew update && brew upgrade isslow`.

Manual install: download the Linux `isslow-v*-linux-x86_64.tar.gz` from [Releases](https://github.com/hyqzz/isSlow/releases), verify its SHA256, extract it and run the included `isslow` launcher with PowerShell 7 available.

Uninstall a default installation:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

If you used `--add-path` or edited `~/.profile`, remove the marked PATH block manually. Custom paths are supported with `--install-dir` and `--bin-dir`; see `install.sh -h` and `uninstall.sh -h`.

</details>

> Prefer reviewing scripts? Release archives and SHA256 values are available for manual installation.

## What it helps you compare

| What you see | What it may tell you |
|---|---|
| High load with clocks close to the expected range | The workload is heavy; look at other resources and the active process if throughput is still low. |
| High load with unusually low clocks and high temperature | Check cooling, power limits and the active workload. |
| High load with low clocks but normal temperature | Check power policy, scheduling, drivers, quotas and virtualization. |
| High commit charge or VRAM use | Memory pressure may affect paging, allocation or throughput. |

isSlow puts these signals together so you can decide what to investigate next. It complements system profilers, benchmark tools and hardware sensor applications.

## Features

- **Clear by default** — no color alerts; information is organized by position, labels and aligned columns.
- **One interface on Windows and Linux** — the same core grid, summary, process table, keys, `-Once` output and versioned JSON schema.
- **Process context** — CPU, memory, priority, GPU and VRAM where the platform exposes them; sort by `N`/`I`/`P`/`C`/`G`/`M`/`V`.
- **Terminal and SSH friendly** — alternate-screen rendering, resize handling, a full-height process table and layouts down to 20 columns.
- **Scriptable output** — `isslow -Once` for text and `isslow -Json` for scripts, CI and automation, with an explicit `platform` field.

## Platform support

<details>
<summary>Windows and Linux data sources</summary>

| Capability | Windows | Linux |
|---|---|---|
| Overall and per-core CPU | PDH; Windows 11 24H2+ Task Manager time formula | `/proc/stat` time deltas |
| Current core clocks | PDH; E-core estimates marked `~` | `cpufreq`, then `/proc/cpuinfo` fallback |
| Summary CPU Speed | Task Manager `_Total` performance × base | Mean current core frequency |
| Hybrid topology | Windows topology | `cpu_core`/`cpu_atom`, with capacity and frequency fallbacks |
| CPU temperature | LHM when available, otherwise labelled ACPI zone | hwmon / thermal |
| NVIDIA GPU | `nvidia-smi` + WDDM | `nvidia-smi` |
| AMD / Intel GPU | WDDM utilization and process data; extended summary clocks/temp/power require NVIDIA | Driver-backed sysfs/hwmon; DRM `fdinfo` where supported |
| Process memory | Working set (private + shared) | RSS |
| Memory and commit | Windows memory and page-file counters | `/proc/meminfo`, including `Committed_AS` and `CommitLimit` |
| Terminal rendering | Win32 console | ANSI terminal |

Unavailable sensors are shown as unavailable; JSON uses `null` where appropriate. WSL, virtual machines and containers may expose less than the physical host.

</details>

## Usage

```bash
isslow                    # live dashboard, 1000 ms refresh
isslow -Interval 500      # 500 ms refresh
isslow -Once              # one plain-text frame
isslow -Json              # one JSON snapshot
isslow -Version           # version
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

<details>
<summary>All options</summary>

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

`-NoColor` and `-Ascii` remain for compatibility; output is always monochrome ASCII. Full help: `isslow -Help`.

</details>

### JSON

```bash
isslow -Json
```

Excerpt; values illustrate the schema and are not a benchmark:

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

Field names are shared, but platform semantics differ: Windows `speedMhz` follows Task Manager Speed while Linux `speedMhz` is the mean current core frequency; process memory is working set on Windows and RSS on Linux.

## When to choose another tool

- **Task Manager** for the built-in Windows GUI and general system views.
- **HWiNFO** for detailed hardware sensor coverage.
- **htop, btop or bottom** for rich process management, trees, history, plugins or a platform-native workflow.
- **`nvidia-smi`** for NVIDIA-specific controls and scripting.

isSlow focuses on one compact view of load, clocks, temperatures and processes across Windows and Linux, especially in a terminal or SSH session.

## Use cases

- Builds, renders and transcodes that feel slower than expected.
- Remote Windows or Linux machines accessed from a terminal or phone SSH client.
- Laptops and small servers where power or thermal limits may matter.
- GPU and local AI workloads where clocks, VRAM and process activity need to be compared.
- Scripts and CI that need a versioned snapshot with an explicit `platform` field.

## Limitations

- Windows and Linux are supported; macOS is not.
- Sensor availability depends on hardware, drivers, permissions and virtualization. Missing values are not treated as zero.
- Windows CPU package temperature may require a driver; under HVCI, isSlow may show a labelled ACPI thermal-zone value.
- Windows E-core clocks are estimates marked `~`.
- Windows extended GPU clocks, temperature and power require NVIDIA. Linux AMD/Intel data depends on driver-exposed sysfs/hwmon and DRM interfaces.
- WSL, virtual machines and containers may not represent the physical host.
- Use the displayed values alongside other system context; a single snapshot is not a complete performance profile.
- isSlow is not affiliated with [pretix/slowtop](https://github.com/pretix/slowtop), the PostgreSQL slow-query tool.

## Security & privacy

- The monitor is read-only: it does not change power settings, install services, load kernel drivers or make network requests.
- It reads OS and driver counters and writes only cache/state/log data. Windows uses `%LOCALAPPDATA%\isslow`; Linux optional logs use `${XDG_STATE_HOME:-$HOME/.local/state}/isslow`.
- Installers need network access to download files. They copy files to documented user directories and make only documented PATH/runtime changes.
- Release archives and SHA256 values are available. Review scripts before executing remote content.

See [SECURITY.md](SECURITY.md), [FAQ.md](FAQ.md) and [SUPPORT.md](SUPPORT.md).

## Contributing

Issues, hardware reports and PRs are welcome. Run `.\tests\isslow.Tests.ps1` on Windows and `pwsh ./tests/isslow.Tests.ps1` on Linux; check widths 20–200 and monochrome ASCII output. See [CONTRIBUTING.md](CONTRIBUTING.md).

If isSlow saves you time, a Star helps other users find it. Questions and ideas belong in Issues or Discussions.

## Changelog

See [CHANGELOG.md](CHANGELOG.md), including Linux support in v3.3.0 and Linux Intel GPU/installer improvements in v3.3.1.

## License

MIT © 2026 hyqzz · Created by hyqzz · An [ICodeStar](https://icodestar.net/) project.
