# isSlow — Windows terminal system monitor

[中文](README.zh-CN.md) · English

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![Downloads](https://img.shields.io/github/downloads/hyqzz/isSlow/total)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#)
[![Website](https://img.shields.io/badge/website-hyqzz.github.io%2FisSlow-58a6ff)](https://hyqzz.github.io/isSlow/)

> **Task Manager tells you it's busy. isSlow tells you it's slow.**

![isSlow demo: thermally throttled CPU vs healthy full load](assets/demo.gif)

A zero-dependency Windows terminal system monitor that puts **per-logical-processor clocks, CPU/GPU clocks, temperatures, VRAM, commit charge and a process table** on one screen, to answer one question: **is this machine/task heavy, or throttled?**

One PowerShell script. No Python, no driver, no admin, no service. Works in Windows Terminal, conhost, over SSH, and on a phone.

> **isSlow** is the product name; the command is **`isslow`**. File names, paths, URLs and release assets are lowercase for portability.

If isSlow saves you time, a Star helps other Windows users find it.

## Contents

- [Read it in 3 seconds](#read-it-in-3-seconds)
- [Why it exists](#why-it-exists)
- [Features](#features)
- [Install](#install)
- [Usage](#usage)
- [Layout](#layout)
- [Compared with](#compared-with)
- [Use cases](#use-cases)
- [Limitations](#limitations)
- [FAQ](#faq)
- [Security & privacy](#security--privacy)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Changelog](#changelog)
- [License](#license)

## What's new in 3.2.2

- Removed the wide-screen CPU sparkline that looked like stray `. : - = + * # @` characters after the temperature.
- Process range (`1-x/y`) is now right-aligned on footer line 1; key help wraps when needed.
- Task Manager-aligned metrics: CPU time usage, Task Manager Speed, WDDM GPU/VRAM, busiest-engine process GPU%, and total process working set.
- See [CHANGELOG.md](CHANGELOG.md) for the full history.

---

## Read it in 3 seconds

| What you see | What it means |
|---|---|
| `CPU 96% 1.10 GHz Max 4.80 GHz 96C` | Not just busy — power/thermal limited |
| `CPU 94% 4.42 GHz Max 4.80 GHz 68C` | Healthy full load |
| `GPU 99% 210 MHz Max 3105 MHz` | GPU is not reaching its clock |
| `COMMIT 95%` | Commit charge near the limit; paging starts |
| Each logical processor (e.g. `P0..P15` / `E0..E7` on this 8P+8E machine) in a column | Column-major; labels and counts vary by CPU topology |

Healthy vs throttled:

![isSlow terminal dashboard showing a healthy full load: high utilization, high clocks, normal temperature](assets/demo-healthy.png)

---

## Why it exists

Task Manager only shows utilization. During a build, render, transcode or local LLM run:

- **90% + 4.6 GHz + 70°C** — the task is heavy, the machine is fine.
- **90% + 1.1 GHz + 96°C** — the machine is thermally/power limited.
- **90% + 1.1 GHz + 60°C** — power limit, driver, power policy or scheduling.

Utilization alone makes those look identical. isSlow puts clocks and temperatures next to load.

---

## Features

- Per-logical-processor usage and current clock; P/E labels follow the CPU topology (this machine: 8P+8E, P0–P15 are the P-core threads). E cores always use the EBase/`-ECoreBaseMHz` estimate and are marked `~`.
- CPU Speed (Task Manager metric) / max turbo / temperature; 253-model Intel/AMD turbo library; `-MaxTurboMHz` override.
- **GPU**: utilization/dedicated VRAM from WDDM (Task Manager metric); current/max core clocks, temperature, power and memory clock from `nvidia-smi`.
- **Per-process GPU% and VRAM**: GPU% is the busiest WDDM engine (Task Manager metric); VRAM is dedicated memory.
- Process table: CPU%, working set (private + shared), priority, GPU%, VRAM; sort N/I/P/C/G/M/V, toggle direction, scroll/page/Home/End.
- 10-cell percentage bars; compact layouts down to 20 columns.
- CPU Speed/GPU current clock next to load; max clock in the next column with a `Max` label.
- Process names include `.exe`; `IDLE`, `System` and other pseudo-processes stay unchanged.
- Alternate-screen rendering: scrolling never pushes the dashboard away; only the process table scrolls.
- Full-height rendering over SSH.
- JSON output: `isslow -Json` for scripts, CI and AI agents.
- Read-only, no network, no telemetry.
- Direct Win32 console buffer writes; no ANSI/font-width dependency.

---

## Install

### One line

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

Open a new terminal and run:

```powershell
isslow
```

If `isslow` is not found, open a new terminal so PATH refreshes, or run `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd` directly.

The default install root is `%LOCALAPPDATA%\Programs\isslow`: commands live in `bin\`, the script and data in `lib\`, and only `bin\` is added to the user PATH.

### Scoop

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

Update: `scoop update isslow`.

### Manual

1. Download `isslow-v*.zip` from [Releases](https://github.com/hyqzz/isSlow/releases).
2. Extract anywhere.
3. Run `isslow.cmd`, or add the folder to PATH and run `isslow`.
4. Verify SHA256: `Get-FileHash isslow-v*.zip -Algorithm SHA256`.

### Requirements

- Windows 10 1709+ / Windows 11
- PowerShell 5.1 or PowerShell 7
- No admin. NVIDIA GPU clocks/temps require `nvidia-smi` (ships with the driver).

### Uninstall

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

---

## Usage

```powershell
isslow                 # live, 1000 ms
isslow -Interval 500   # 500 ms
isslow -Once           # one plain-text frame
isslow -Json           # one JSON snapshot
isslow -Version        # version
```

### Keys

| Key | Action |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | Sort by name / PID / priority / CPU / GPU / memory / VRAM; press again to toggle |
| `↑` `↓` | Scroll the process table only |
| `PgUp` `PgDn` | Page |
| `Home` `End` | Jump to start / end |
| `Space` | Pause / resume |
| `q` / `Esc` | Quit |

### Options

| Option | Meaning |
|---|---|
| `-Interval <ms>` | Refresh interval, default 1000, min 100 |
| `-Once` | Print one frame and exit |
| `-Json` | Print one JSON snapshot and exit |
| `-Duration <sec>` | Exit after N seconds |
| `-Cols <n>` / `-Rows <n>` | Override width/height |
| `-Sort name\|pid\|prio\|cpu\|gpu\|mem\|vram` | Initial sort |
| `-Ascending` | Ascending |
| `-MaxTurboMHz <m>` | Override CPU max turbo |
| `-ECoreBaseMHz <m>` | E-core base override |
| `-NoHybrid` | Treat all cores as P-cores |
| `-NoLhm` | Skip LibreHardwareMonitor probe |
| `-Log` | Diagnostics to `%LOCALAPPDATA%\isslow\isslow.log` |
| `-Version` | Version |

Full help: `isslow -Help`.

### JSON

```powershell
isslow -Json | ConvertFrom-Json
```

Excerpt:

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.2.2",
  "timestamp": "2026-11-28T12:38:01.4633924+08:00",
  "cpu": {
    "name": "12th Gen Intel(R) Core(TM) i7-12800HX",
    "cores": 16,
    "threads": 24,
    "usagePercent": 42.1,
    "avgMhz": 3120,
    "speedMhz": 4180,
    "maxTurboMhz": 4800,
    "tempC": 68.4,
    "tempSource": "ACPI",
    "perCore": [
      { "label": "P0", "usagePercent": 51.2, "mhz": 4100, "estimated": false }
    ]
  },
  "gpu": {
    "name": "NVIDIA GeForce RTX 4070 Laptop GPU",
    "active": true,
    "usagePercent": 99,
    "clockMhz": 210,
    "maxClockMhz": 3105,
    "tempC": 82,
    "powerW": 45,
    "memoryUsedMB": 7900,
    "memoryTotalMB": 8188
  },
  "memory": { "usedGB": 14.4, "totalGB": 31.7, "percent": 45.4, "ramType": "DDR5", "ramSpeed": 5400 },
  "commit": { "usedGB": 34.5, "totalGB": 36.5, "percent": 94.5 },
  "processes": [
    { "name": "ffmpeg.exe", "pid": 5180, "priority": "NORM", "cpuPercent": 88.4, "memoryMB": 640, "gpuPercent": 99, "vramMB": 6963 }
  ]
}
```

---

## Layout

```
Title  CPU model + GPU model + cores/threads + time + process range
(blank line)
Cores  column-major, top-to-bottom then left-to-right
Summary CPU / GPU / VRAM / MEM / COMMIT, columns aligned
        CPU    Speed (Task Manager metric)   max clock   temperature
        GPU    current clock   max clock   temperature   power
        VRAM   used / total    memory clock
        MEM    used / total    RAM type/speed
        COMMIT used / limit
Table  NAME PID PRIO CPU% MEM GPU% VRAM (narrow terminals drop columns by priority; NAME/PID/CPU% stay)
```

At narrow widths, secondary summary fields (GPU power/memory clock) are omitted rather than cut mid-value.

The process range (for example `1-10/410`) is right-aligned on footer line 1; key help wraps to following lines when needed.

### Data sources

- CPU usage and process CPU use the Windows 11 24H2+ Task Manager formula: CPU time / (elapsed × logical processors); older Task Manager builds used `Processor Utility`.
- Summary CPU Speed = `_Total % Processor Performance × base`, matching Task Manager's Speed. Per-logical-processor clocks are separate; on hybrid CPUs the Speed is higher than the arithmetic mean of all logical processors.
- Clock = `% Processor Performance × base`; P/non-hybrid cores prefer per-instance PDH `Processor Frequency`; E cores always use the EBase estimate (0.75×P base or `-ECoreBaseMHz`) and are marked `~`.
- Process CPU% is machine-wide; `MEM` is the working set (private + shared), the project's established metric; it differs from Task Manager's default private working set column.
- Per-process GPU% is the busiest WDDM engine (Task Manager's GPU column); VRAM is WDDM dedicated memory.
- GPU utilization/dedicated memory come from WDDM (Task Manager's source); GPU clocks/temps/power come from `nvidia-smi` (first NVIDIA GPU when multiple).
- CPU temperature from LHM when available, otherwise the ACPI zone.
- Max turbo from `cpu-turbo.json` (Notebookcheck data, spot-checked against Intel ARK).
- Metrics Task Manager does not expose (CPU temperature, per-logical-processor clocks, GPU clocks/power/memory clock) remain extended values and are not presented as Task Manager fields.

---

## Compared with

| | Task Manager | HWiNFO | nvidia-smi | isSlow |
|---|---|---|---|---|
| Terminal / SSH | ❌ | ❌ | ✅ (GPU only) | ✅ |
| No install / no admin | built-in | install | driver | ✅ one script |
| Logical CPU clocks | ❌ | ✅ | ❌ | ✅ |
| CPU temperature | ❌ | ✅ (driver) | ❌ | ✅ (LHM/ACPI) |
| GPU clocks/temp | limited | ✅ | ✅ | ✅ (NVIDIA) |
| Process table | ✅ | ❌ | ❌ | ✅ |
| JSON output | ❌ | ❌ | limited | ✅ |

This is not a replacement for HWiNFO's deep sensor coverage. isSlow is the fastest way to see "is it slow?" in a terminal, especially over SSH/phone.

### Terminal monitors

`pstop`, `wttop`, `htop-win`, `rstop`, `rtop` and similar projects are excellent htop-style monitors. Choose them when you want a rich process manager, trees, colours or history. isSlow deliberately stays narrow: Task Manager-aligned CPU/GPU utilization, clocks, temperatures and throttling, hybrid P/E topology, zero dependencies, SSH/phone support and JSON. They can be used side by side.

---

## Use cases

- Builds, renders, transcodes: heavy task vs throttling.
- Ollama / LM Studio / local LLMs: watch GPU clocks, temperatures and power.
- Laptops, gaming laptops, Windows handhelds: thermal/power limits.
- SSH/phone access to a Windows machine without RDP.
- Scripts, CI and AI agents via `-Json`.

---

## Limitations

- **Windows only** (PDH/Win32).
- **CPU package temperature** needs a kernel driver; with HVCI it is unavailable and the ACPI zone value is shown (labelled).
- **E-core clocks are estimated** (`~`).
- **GPU clocks/temp/power are NVIDIA-only**; per-process GPU/VRAM still works on AMD/Intel.
- Max turbo is a static model library; unknown models show `--`; override with `-MaxTurboMHz`.
- Process names use `.exe`; `IDLE`, `System` and pseudo-processes keep their names.
- Not affiliated with [pretix/slowtop](https://github.com/pretix/slowtop), the PostgreSQL slow-query tool.

---

## FAQ

**Is it safe?**  
Read-only. No system changes, services, drivers, network or telemetry. It writes only caches/logs under `%LOCALAPPDATA%\isslow`.

**Does it need admin?**  
No. `nvidia-smi` does not need admin either.

**Why ACPI temperature?**  
With HVCI/driver restrictions the CPU package sensor is unavailable; the ACPI zone value is not the package temperature and is labelled.

**Why no AMD/Intel GPU clocks yet?**  
There is no universal zero-install Windows CLI; research is ongoing.

**Why `.exe`?**  
Matches Task Manager/Explorer; pseudo-processes stay unchanged.

**Is this the PostgreSQL tool?**  
No. That is `pretix/slowtop`; this is a Windows system monitor.

---

## Security & privacy

- The monitor makes no network requests.
- Read-only counters; no registry/service/driver changes.
- The installer only copies to `%LOCALAPPDATA%\Programs\isslow` and adds only its `bin\` folder to the user PATH.
- Prefer the Release zip and verify SHA256; review `install.ps1` before piping it to `iex`.

---

## Roadmap

- `-Check` / threshold exit codes for CI and thermal validation
- AMD / Intel GPU clocks and temperatures
- Linux / macOS
- History, alerts, CSV export
- More localization

See [ROADMAP.md](ROADMAP.md).

---

## Contributing

Issues and PRs welcome. Before a PR:

```powershell
.\tests\isslow.Tests.ps1
```

Also check PowerShell 5.1/7, widths 20–200, and ASCII output. See [CONTRIBUTING.md](CONTRIBUTING.md).

If this saves you time, a Star helps; questions and ideas go to Issues or Discussions.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for version history.

## License

MIT © 2026 hyqzz · An [iCodeStar](https://icodestar.net) project.
