# isSlow

**Windows / Linux terminal performance monitor**

[Official page](https://icodestar.net/cases/isslow/) · [Documentation](https://hyqzz.github.io/isSlow/) · [中文](README.zh-CN.md)

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

> **Is the task slow? Is the machine slow? Open isSlow.**

![isSlow comparing load, clocks, memory and active processes in a terminal](assets/demo.png)

isSlow helps you see whether a render, build or other demanding task is genuinely using the machine well—or whether resources and performance are being left unused. It puts **per-core load and current clocks, CPU/GPU temperatures, memory, commit charge and active processes** on one terminal screen. Windows E-core clocks are estimates marked `~`.

Use it to spot underused resources and performance limits, make one targeted change, and run the same task again. What matters is shorter completion time and better throughput.

**Windows & Linux · Local terminal or SSH · One command to install · No separate dependency setup**

## Quick start

### Windows

Windows 10 1709+ / Windows 11. Uses the included Windows PowerShell 5.1 or PowerShell 7; no additional runtime is needed. The standard install does not require administrator rights.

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

Scoop is also available as a Windows package channel. To install manually, download `isslow-v*.zip` from [Releases](https://github.com/hyqzz/isSlow/releases), extract it and run `isslow.cmd`. Verify the Release SHA256 with:

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

Uninstall:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

</details>

### Linux

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

Then run:

```bash
isslow
```

The installer uses an existing PowerShell 7 (`pwsh`) when available. If it is missing, the installer automatically downloads and verifies a portable PowerShell 7 runtime in the application directory. No separate runtime installation or root access is required for the standard setup.

<details>
<summary>Linux installation details</summary>

The default application directory is `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`; the command is linked into `${XDG_BIN_HOME:-$HOME/.local/bin}`. Add that directory to PATH if needed. The download command uses `curl`; the installer also supports `wget` when invoked from a downloaded script.

Linux Homebrew is available as an alternative package channel. For a manual install, download the Linux `isslow-v*-linux-x86_64.tar.gz` from [Releases](https://github.com/hyqzz/isSlow/releases), verify its SHA256, extract it and run the included installer or launcher.

Uninstall a default installation:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

If you used `--add-path` or edited `~/.profile`, remove the marked PATH block manually. Custom paths are supported with `--install-dir` and `--bin-dir`; see `install.sh -h` and `uninstall.sh -h`.

</details>

> Prefer reviewing scripts first? Release archives and SHA256 values are available for manual installation.

## See where performance is being lost

| What you see | What to investigate |
|---|---|
| High load with clocks in the expected range and good throughput | The task is genuinely demanding; compare its completion time before changing the system. |
| Busy cores with unusually low clocks | Check power policy, process throttling, temperature, quotas and virtualization. |
| Load concentrated on E-cores while P-cores are underused | On a supported hybrid system, check scheduling, power mode and process policy. |
| High commit charge or VRAM use | Check whether memory pressure is causing paging, allocation limits or lower throughput. |

Compare the same workload before and after each change. A full CPU meter alone does not prove that the task is finishing faster.

## Features

- **The useful signals together** — per-core load beside current clocks, followed by system summaries and a sortable process table.
- **One workflow on Windows and Linux** — the same layout, controls, `-Once` output and versioned JSON schema, with platform-specific metric definitions.
- **Made for local and SSH terminals** — resize handling, a full-height process table and layouts down to 20 columns.
- **Simple to run and automate** — no third-party PowerShell modules, database or background service; use `isslow -Once` for one frame or `isslow -Json` for scripts.

## Usage

```bash
isslow                    # live dashboard, 1000 ms refresh
isslow -Interval 500      # 500 ms refresh
isslow -Once              # one plain-text frame
isslow -Json              # one JSON snapshot
isslow -Version           # version
```

| Key | Action |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | Sort by name / PID / priority / CPU / GPU / memory / VRAM; press again to reverse |
| `↑` `↓` `PgUp` `PgDn` | Scroll or page through processes |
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
| `-Profile` | Write timing diagnostics to the platform temporary directory |
| `-Version` | Print version |

Full help: `isslow -Help`.

</details>

<details>
<summary>Platform data sources and metric definitions</summary>

| Capability | Windows | Linux |
|---|---|---|
| Overall and per-core CPU | PDH; Windows 11 24H2+ Task Manager time formula | `/proc/stat` time deltas |
| Current core clocks | PDH; E-core estimates marked `~` | `cpufreq`, then `/proc/cpuinfo` fallback |
| Summary CPU Speed | Task Manager `_Total` performance × base | Mean current core frequency |
| Hybrid topology | Windows topology | `cpu_core`/`cpu_atom`, with capacity and frequency fallbacks |
| CPU temperature | LHM when available, otherwise labelled ACPI zone | hwmon / thermal |
| NVIDIA GPU | Summary from `nvidia-smi`; per-process `GPU%` from WDDM + `pmon`; per-process VRAM from WDDM | `nvidia-smi` |
| AMD / Intel GPU | WDDM utilization and process data; extended summary clocks/temp/power are currently NVIDIA-only | Driver-backed sysfs/hwmon; DRM `fdinfo` where supported |
| Process memory | Working set (private + shared) | RSS |
| Memory and commit | Windows memory and page-file counters | `/proc/meminfo`, including `Committed_AS` and `CommitLimit` |
| Terminal rendering | Win32 console | ANSI terminal |

Unavailable sensors are shown as unavailable; JSON uses `null` where appropriate. On Windows, NVIDIA summary values (utilization, clocks, temperature, power, VRAM) come only from `nvidia-smi`. AMD, Intel and other WDDM adapters get summary utilization from the busiest WDDM engine (summed per engine across processes) and memory from WDDM adapter counters; integrated GPUs with a small dedicated pool show shared GPU memory. Per-process `GPU%` is the larger of WDDM engine utilization and `nvidia-smi pmon` SM utilization; per-process VRAM comes from WDDM because `nvidia-smi` does not expose it on Windows. Every detected GPU is listed separately: with multiple GPUs each gets its own `GPU1`/`VRAM1`, `GPU2`/`VRAM2`, ... rows, and JSON provides both the primary `gpu` object and a `gpus` array. WSL, virtual machines and containers may expose less than the physical host.

</details>

<details>
<summary>JSON snapshot example</summary>

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.3.2",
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

Values illustrate the schema, not a benchmark. Windows `speedMhz` follows Task Manager Speed while Linux `speedMhz` is the mean current core frequency; process memory is working set on Windows and RSS on Linux.

</details>

## Origin

isSlow began during a video render on a machine reached over SSH. While working in an AI coding tool with a terminal UI, I wanted to see whether the render was running fast and could not find a TUI monitor that put the active process, per-core load, current clocks and temperatures together in that workflow. So I built the screen I needed.

[Read the rendering and performance-investigation story](https://hyqzz.github.io/isSlow/case-ssh-rendering.html).

## Limitations, security and privacy

- Supported platforms: Windows and Linux. Sensor availability varies; missing values remain unavailable. On Windows, E-core clocks are estimates marked `~`; extended GPU clocks, temperature and power are NVIDIA-only.
- Use snapshots alongside completion time or throughput; they provide investigation evidence, not an automatic root-cause diagnosis.
- Security, files written, and installer network/PATH behavior: see [SECURITY.md](SECURITY.md).

See [FAQ](FAQ.md) and [SUPPORT.md](SUPPORT.md).

## Contributing and license

Issues, hardware reports and PRs are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) and [CHANGELOG.md](CHANGELOG.md).

MIT © 2026 hyqzz · An [ICodeStar](https://icodestar.net/) project.
