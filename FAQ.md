# FAQ

## What is isSlow?

isSlow is a read-only Windows and Linux terminal system monitor. It puts per-logical-processor load and clocks, CPU/GPU clocks and temperatures, VRAM, memory, commit charge and processes on one screen, providing clues to distinguish a heavy workload from a machine that may be limited. It is not a one-click root-cause diagnosis or a system tuner.

## Does high CPU utilization mean the computer is slow?

No. A heavy task can legitimately produce high utilization. Compare current clocks, maximum clocks, temperature, memory/commit pressure and the active process. High utilization plus unusually low clocks may indicate a limitation, but the cause still needs investigation.

## Does a low clock prove throttling?

No. Clock reporting and scheduling vary across hardware, drivers, virtual machines and operating systems. A low clock under load is a clue to check power policy, temperature, driver behavior, CPU quotas and virtualization—not proof of one specific cause.

## Is it safe? Does it send data anywhere?

The monitor itself is read-only: it does not change power settings, install services, load kernel drivers or make network requests. It reads OS/driver counters and writes only documented cache/state data and optional diagnostics. Installers are separate: they need network access, copy files and perform only their documented PATH/runtime changes.

## Does it need administrator or root rights?

The standard installation and common monitoring counters do not require them. Some data can still be restricted: Linux RAM type/speed is attempted only for root with `dmidecode`, and other processes' `fdinfo`, hwmon/sysfs and virtualization data may be limited by the system. Missing values are shown as unavailable rather than treated as proof of zero activity.

## Which PowerShell version is required?

- Windows: Windows PowerShell 5.1 or PowerShell 7.
- Linux: PowerShell 7 (`pwsh`). Use `install.sh --with-pwsh` if you want the installer to download and verify a portable runtime.

PowerShell is included with supported Windows versions; it is an additional requirement on Linux.

## Why does CPU Speed differ between Windows and Linux?

The field names and layout are shared, but the operating-system metrics are not forced into a false equivalence:

- Windows summary Speed follows Task Manager: `_Total % Processor Performance × base`.
- Linux summary Speed is the arithmetic mean of current per-logical-processor frequencies.

Per-core frequencies are separate in both cases.

## Why is Windows E-core frequency marked `~`?

Windows does not reliably expose an E-core base clock. isSlow estimates it from EBase (default 0.75 × P-core base or `-ECoreBaseMHz`) and marks the estimate with `~`. Linux reads current clocks from cpufreq or `/proc/cpuinfo` instead of applying the Windows EBase estimate; Linux topology labels can still depend on kernel data and fallbacks.

## Why does CPU% differ from Task Manager?

On Windows 11 24H2+, isSlow and Task Manager use normalized CPU time: CPU time / (elapsed × logical processors). Older Task Manager builds used `Processor Utility` for overall CPU, which can read higher under turbo. Linux uses time deltas from `/proc/stat`, excluding idle and iowait from busy time.

## What does process MEM mean?

- Windows: working set (private + shared).
- Linux: resident set size (RSS).

These are related to resident memory but are not interchangeable with Task Manager's default private-working-set column, PSS or USS.

## What does COMMIT mean on Linux?

It shows `Committed_AS / CommitLimit` from `/proc/meminfo`. It is not simply current swap usage. High commit pressure is a clue to investigate memory pressure and allocation risk; paging can also occur before any particular percentage is reached.

## Does it support NVIDIA, AMD and Intel GPUs?

**Windows:** GPU utilization/dedicated VRAM and supported per-process data use WDDM. Extended summary clocks/temp/power currently require NVIDIA `nvidia-smi`.

**Linux:** NVIDIA uses `nvidia-smi`. AMD and Intel use driver-exposed sysfs/hwmon data where available. Supported per-process GPU/VRAM data uses DRM `fdinfo`, deduplicated by DRM client, or NVIDIA process queries. Intel integrated GPUs may not expose a dedicated VRAM total; Intel memory clocks are not currently shown. Driver formats and permissions vary.

Missing sensor data does not prove zero GPU activity.

## Does it work over SSH or from a phone?

Yes. Use a terminal or SSH client to view the Windows or Linux host. Windows uses the Win32 console and Linux uses ANSI; both render monochrome ASCII in an alternate screen. A phone is a remote terminal client, not a native Android build of isSlow.

## Does it work in WSL, containers and virtual machines?

The dashboard can run, but available resources may describe the virtual environment rather than the physical host. WSL commonly lacks some cpufreq, hwmon and DRM interfaces. Containers can add CPU/memory visibility and quota considerations. Do not use WSL alone as proof of physical Linux sensor compatibility.

## Can I use it in scripts, CI or an AI agent?

Yes:

```bash
isslow -Json
```

The schema is `isslow.snapshot.v1` and includes `"platform": "windows" | "linux"`. Matching field names do not imply identical semantics across platforms; read the metric definitions in README. `-Check` / threshold exit codes are on the roadmap.

## How do I update or uninstall?

Re-run the appropriate installer or use Scoop/Homebrew upgrade commands. Release archives are also available.

Windows:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

Linux default directories:

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

Linux `--add-path` and manual `~/.profile` edits must be removed manually. Custom installation directories accept `--install-dir` and `--bin-dir`.

## Why are the installers scripts instead of signed binaries?

The core monitor is an auditable PowerShell script, and the installers are readable PowerShell/POSIX shell scripts. Release archives and SHA256 values are provided for manual verification. Review remote scripts before running them.

## Something looks wrong. What should I include?

Run:

```bash
isslow -Version
isslow -Once -Cols 100
isslow -Log
```

Include OS/distribution and version, PowerShell version, terminal/SSH client, CPU/GPU model, whether WSL/a VM/container is involved, and the relevant log. Windows logs are under `%LOCALAPPDATA%\isslow\isslow.log`; Linux logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/isslow/isslow.log`. Redact process names and other private data. See [SUPPORT.md](SUPPORT.md).

## Is this the PostgreSQL `slowtop`?

No. [pretix/slowtop](https://github.com/pretix/slowtop) is a PostgreSQL slow-query TUI. isSlow is a Windows and Linux system monitor; the projects are unrelated.
