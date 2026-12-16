# Frequently asked questions

## What is isSlow?

isSlow is a Windows and Linux terminal performance monitor. It brings per-core load and current clocks, CPU/GPU temperatures, memory, commit charge and processes into one screen so you can see whether a task is using the machine well, adjust the system or task configuration, and verify the resulting throughput.

## Why is it called isSlow?

The name is the question: is it slow? Running `isslow` should replace a guess with values you can inspect.

## Does high CPU use mean the computer is slow?

No. A heavy task can use most of the CPU and still run normally, while high utilization alone does not prove good throughput. Compare current clocks, maximum clocks, temperature, memory pressure and the active process, then verify actual completion time or rendering throughput. High use with unusually low clocks is a reason to investigate further.

## Does a low clock prove throttling?

No. Clock reporting and scheduling vary by hardware, driver, operating system and virtual machine. Low clocks under load are a clue to check power policy, temperature, quotas, drivers and other constraints.

## Is it safe? Does it send data anywhere?

The monitor does not change system or power settings, install services, load kernel drivers, make network requests or send telemetry. It writes only documented cache, state and optional log data. Installers are separate: they need network access, copy files and make only their documented PATH/runtime changes.

## Does it need administrator or root rights?

The standard installation and common monitoring counters do not. Some data can be restricted: Linux RAM type/speed is attempted only for root with `dmidecode`, and other processes' `fdinfo`, hwmon/sysfs or virtualization data may be limited. Unavailable data stays unavailable.

## Which PowerShell version is required?

- Windows: Windows PowerShell 5.1 or PowerShell 7, already included with supported Windows versions.
- Linux: PowerShell 7 (`pwsh`). The standard installer uses an existing `pwsh` or automatically downloads and verifies a portable runtime when it is missing.

You do not need to install a runtime separately before running the standard Linux installation command.

## Why does CPU Speed differ between Windows and Linux?

The layout and field names are shared, but each platform's values have explicit definitions:

- Windows summary Speed follows Task Manager: `_Total % Processor Performance × base`.
- Linux summary Speed is the arithmetic mean of current per-core frequencies.

The per-core values are separate in both cases.

## Why is Windows E-core frequency marked `~`?

Windows does not reliably expose an E-core base clock. isSlow estimates it from EBase (default 0.75 × P-core base, or `-ECoreBaseMHz`) and marks the estimate with `~`. Linux reads current clocks from cpufreq or `/proc/cpuinfo`; its topology labels also depend on kernel data and fallbacks.

## Why does CPU% differ from Task Manager?

On Windows 11 24H2+, isSlow and Task Manager use normalized CPU time: CPU time / (elapsed × logical processors). Older Task Manager builds used `Processor Utility` for overall CPU, which can read higher under turbo. Linux uses time deltas from `/proc/stat`, excluding idle and iowait from busy time.

## What does process MEM mean?

- Windows: working set (private + shared).
- Linux: resident set size (RSS).

These are not interchangeable with Task Manager's default private-working-set column, PSS or USS.

## What does COMMIT mean on Linux?

It shows `Committed_AS / CommitLimit` from `/proc/meminfo`; it is not simply current swap usage. High commit pressure is a clue to investigate memory pressure and allocation risk.

## Does it support NVIDIA, AMD and Intel GPUs?

**Windows:** NVIDIA GPUs use `nvidia-smi` for the GPU summary (utilization, clocks, temperature, power, VRAM) and `pmon` for CUDA per-process `GPU%`. WDDM supplies the graphics-engine `GPU%` and per-process VRAM, because `nvidia-smi` does not expose per-process VRAM on Windows; `GPU%` shows the larger of the two sources. AMD, Intel and other WDDM adapters use WDDM for summary utilization and memory as well as supported per-process data; their summary clocks, temperatures and power remain unavailable on Windows. AMD or Intel users do not need NVIDIA hardware for the WDDM-provided fields. When several GPUs are present, every one gets its own `GPU1`/`VRAM1`, `GPU2`/`VRAM2`, ... rows; virtual display adapters without WDDM GPU counters are not listed as GPUs.

**Linux:** NVIDIA uses `nvidia-smi`. AMD and Intel use driver-exposed sysfs/hwmon data where available, while supported per-process GPU/VRAM data comes from DRM `fdinfo` or NVIDIA process queries. Multiple NVIDIA, AMD or Intel GPUs are each listed. Intel integrated GPUs may not expose a dedicated VRAM total or memory clocks, and permissions vary.

## Does it work over SSH or from a phone?

Yes. Use any terminal or SSH client to view the Windows or Linux host. The dashboard resizes with the terminal and keeps the process table available while you scroll. A phone acts as a remote terminal client; there is no native Android app.

## Does it work in WSL, containers and virtual machines?

The dashboard can run, but the visible resources may belong to the virtual environment rather than the physical host. WSL commonly lacks some cpufreq, hwmon and DRM interfaces. Containers add their own CPU and memory visibility and quota rules.

## Can I use it in scripts, CI or automation?

Yes:

```bash
isslow -Json
```

The schema is `isslow.snapshot.v1` and includes `"platform": "windows" | "linux"`. Field names are shared, so read the platform-specific metric definitions when interpreting a snapshot.

## How do I update or uninstall?

Re-run the appropriate installer, use the Scoop/Homebrew upgrade command, or download the latest Release.

Windows:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

Linux default directories:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

Linux `--add-path` and manual `~/.profile` edits must be removed manually. Custom paths accept `--install-dir` and `--bin-dir`.

## Are the scripts signed, and how do I verify a download?

The core monitor and installers are readable scripts, so users can inspect what will run. They are not currently publisher-signed. Release archives include SHA256 values for integrity checking; a checksum does not replace publisher authentication. Review remote scripts before executing them.

## Something looks wrong. What should I include?

Run:

```bash
isslow -Version
isslow -Once -Cols 100
isslow -Log
```

Include OS/distribution and version, PowerShell version, terminal/SSH client, CPU/GPU model, whether WSL/a VM/a container is involved, and the relevant log. Windows logs are under `%LOCALAPPDATA%\isslow\isslow.log`; Linux logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/isslow/isslow.log`. Redact private data. See [SUPPORT.md](SUPPORT.md).

## Is this the PostgreSQL `slowtop`?

No. [pretix/slowtop](https://github.com/pretix/slowtop) is a PostgreSQL slow-query TUI. isSlow is a Windows and Linux system monitor; the projects are unrelated.
