# FAQ

## What is isSlow?

A zero-dependency Windows terminal monitor that shows per-logical-processor clocks, CPU/GPU temperatures, VRAM, commit charge and a process table on one screen. It answers: **is this machine/task heavy, or throttled?**

## Is it safe? Does it send data anywhere?

It is read-only. It does not change system state, install services, load kernel drivers, or make network requests. It writes only caches and optional diagnostics under `%LOCALAPPDATA%\isslow`.

## Does it need administrator rights?

No. NVIDIA clocks/temps come from `nvidia-smi`, which does not need admin.

## Why is CPU temperature shown as ACPI?

Reading the CPU package temperature needs a kernel driver. With HVCI (Memory Integrity) enabled, the driver is blocked, so isSlow falls back to the ACPI thermal zone and labels the source. The ACPI value is not the package temperature.

## Why is E-core frequency marked `~`?

Windows exposes core performance as a percentage of a base clock. E-core base is not exposed reliably; the per-instance `Processor Frequency` counter reports the package nominal on hybrid Intel CPUs, so isSlow always estimates E cores from `EBase` (default 0.75 × P-core base) and marks them `~`. Override with `-ECoreBaseMHz`.

## Why does CPU% differ from Task Manager?

On Windows 11 24H2+ Task Manager uses the same normalized CPU-time formula as isSlow: CPU time / (elapsed × logical processors). Older Task Manager builds used `Processor Utility`, which can read higher under turbo. The Processes tab now uses the same time-based formula. Separately, the summary CPU Speed uses `_Total % Processor Performance × base` (Task Manager's Speed), so it can be higher than the mean of the per-core frequencies.

## Does it support AMD / Intel GPUs?

Per-process GPU% and VRAM use WDDM counters and work on AMD/Intel. Summary GPU utilization/VRAM also use WDDM, but the current summary path requires `nvidia-smi` for the GPU name and extended clocks/temperature/power; on a machine without it the summary may show `--`. This is a roadmap item.

## Why do process names have `.exe`?

To match Task Manager/Explorer. `IDLE`, `System`, `Registry`, `Memory Compression`, `Secure System` and `vmmem` are pseudo-processes and keep their names.

## Is this the PostgreSQL `slowtop`?

No. [pretix/slowtop](https://github.com/pretix/slowtop) is a PostgreSQL slow-query TUI. This project is a Windows system monitor; the names are unrelated.

## Why PowerShell?

It is present on every supported Windows version, needs no runtime, and is easy to audit and modify. The `.cmd` launcher runs the script with `-ExecutionPolicy Bypass` in a child process, so the default policy does not block it.

## Does it work over SSH / on a phone?

Yes. Rendering writes directly to the Win32 console buffer and uses monochrome ASCII; it works in Windows Terminal, conhost, SSH sessions and Termux. The alternate screen keeps the dashboard out of scrollback.

## Why does the screen fill the whole window?

The frame height is computed from the visible window, and the process table absorbs the remaining rows. In live mode the alternate screen has no scrollback, so scrolling cannot push the dashboard away.

## Can I use it in scripts, CI or an AI agent?

Yes:

```powershell
isslow -Json | ConvertFrom-Json
```

The schema is `isslow.snapshot.v1`. `-Check` / threshold exit codes are on the roadmap.

## How do I update or uninstall?

Install again with the one-liner; files are replaced in `%LOCALAPPDATA%\Programs\isslow`. Uninstall:

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

## Why is the installer a `.ps1` and not an `.exe`?

An `.exe` would require signing, a build pipeline and antivirus reputation. A readable script is auditable; the Release zip and SHA256 are provided for manual installation.

## Something looks wrong. What should I include in an issue?

Run:

```powershell
isslow -Version
isslow -Once -Cols 100
isslow -Log
```

Include Windows version, PowerShell version, terminal/SSH client, CPU/GPU model, and the relevant part of `%LOCALAPPDATA%\isslow\isslow.log`. See [SUPPORT.md](SUPPORT.md).
