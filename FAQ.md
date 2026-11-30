# Frequently asked questions

## What is isSlow?

isSlow is a Windows and Linux terminal system monitor. It brings per-core load and clocks, CPU/GPU temperatures, memory, commit charge and processes into one screen so you can quickly see what deserves attention.

## Why is it called isSlow?

The name is the question: is it slow? Running `isslow` should replace a guess with values you can inspect.

## Does high CPU use mean the computer is slow?

No. A heavy task can use most of the CPU and still run normally. Compare current clocks, maximum clocks, temperature, memory pressure and the active process. High use with unusually low clocks is a reason to investigate further.

## Does a low clock prove throttling?

No. Clock reporting and scheduling vary by hardware, driver, operating system and virtual machine. Low clocks under load are a clue to check power policy, temperature, quotas, drivers and other constraints.

## Is it safe? Does it send data anywhere?

The monitor is read-only and does not change power settings, install services, load kernel drivers or make network requests. It writes only documented cache, state and optional log data. Installers are separate: they need network access, copy files and make only their documented PATH/runtime changes.

## Does it need administrator or root rights?

The standard installation and common monitoring counters do not. Some data can be restricted: Linux RAM type/speed is attempted only for root with `dmidecode`, and other processes' `fdinfo`, hwmon/sysfs or virtualization data may be limited. Unavailable data stays unavailable.

## Which PowerShell version is required?

- Windows: Windows PowerShell 5.1 or PowerShell 7.
- Linux: PowerShell 7 (`pwsh`). `install.sh --with-pwsh` can download and verify a portable runtime.

PowerShell is included with supported Windows versions; it is an additional requirement on Linux.

## Why does CPU Speed differ between Windows and Linux?

The layout and field names are shared, but the platform values are kept honest:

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

**Windows:** WDDM provides GPU utilization, dedicated VRAM and supported per-process data. Extended summary clocks, temperature and power currently require NVIDIA `nvidia-smi`.

**Linux:** NVIDIA uses `nvidia-smi`. AMD and Intel use driver-exposed sysfs/hwmon data where available, while supported per-process GPU/VRAM data comes from DRM `fdinfo` or NVIDIA process queries. Intel integrated GPUs may not expose a dedicated VRAM total or memory clocks, and permissions vary.

## Does it work over SSH or from a phone?

Yes. Use any terminal or SSH client to view the Windows or Linux host. Windows renders through Win32 and Linux through ANSI, both using monochrome ASCII and an alternate screen. A phone acts as a remote terminal client; there is no native Android app.

## Does it work in WSL, containers and virtual machines?

The dashboard can run, but the visible resources may belong to the virtual environment rather than the physical host. WSL commonly lacks some cpufreq, hwmon and DRM interfaces. Containers add their own CPU and memory visibility and quota rules.

## Can I use it in scripts, CI or an AI agent?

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

## Why are the installers scripts instead of signed binaries?

The core monitor and installers are readable scripts, so users can inspect what will run. Release archives and SHA256 values are provided for manual verification. Review remote scripts before executing them.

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
