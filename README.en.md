# SLOWTOP (慢吗?)

> A zero-dependency Windows system monitor that answers one question: **is it slow?**

[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/github/v/release/hyqzz/slowtop)](https://github.com/hyqzz/slowtop/releases)
[![CI](https://github.com/hyqzz/slowtop/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/slowtop/actions/workflows/ci.yml)

![SLOWTOP - why is it slow](assets/demo-slow.svg)

**Utilization says busy. Clocks and temperatures say why.**

Task Manager shows 90% CPU. SLOWTOP also shows whether that is 4.6 GHz of healthy work or 1.1 GHz at 96 °C — the difference between "heavy task" and "throttled".

## Install

```powershell
irm https://raw.githubusercontent.com/hyqzz/slowtop/main/install.ps1 | iex
```

Open a new terminal and run:

```powershell
slowtop
```

If `slowtop` is not found, open a new terminal so the PATH change takes effect, or run `%USERPROFILE%\bin\slowtop\slowtop.cmd` directly (it bypasses the PowerShell execution policy for the monitor process).

## Read it in 3 seconds

| What you see | What it means |
|---|---|
| `CPU 96% @ 1.10 GHz · Max 4.80 GHz · 96°C` | Not just busy — power/thermal limited |
| `CPU 94% @ 4.42 GHz · Max 4.80 GHz · 68°C` | Healthy full load |
| `GPU 99% @ 210 MHz · Max 3105 MHz` | GPU is not reaching its clock |
| `COMMIT 95%` | Commit charge is near the limit |

## Features

- Single `.ps1`, zero dependencies, no admin, no kernel driver
- Per-core usage/frequency (P/E cores, E-core values estimated with `~`)
- GPU clocks, temperature, VRAM and power (NVIDIA, no admin)
- Per-process GPU% and VRAM (WDDM counters, same source as Task Manager)
- Process table with CPU/GPU/memory/VRAM sorting, paging and scrollback
- Works over SSH and on phones (Termux); monochrome ASCII, full-height rendering
- Alternate screen: scrolling never pushes the dashboard away; only the process table scrolls
- Built-in CPU turbo library (253 Intel/AMD models)
- Idle process shown like Task Manager

## Keys

| Key | Action |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | Sort by name / PID / priority / CPU / GPU / memory / VRAM; press again to toggle |
| `↑` `↓` / `PgUp` `PgDn` / `Home` `End` | Scroll / page / jump |
| `Space` | Pause / resume |
| `q` / `Esc` | Quit |

## Limitations

- CPU package temperature needs a kernel driver. With HVCI enabled, SLOWTOP falls back to the ACPI zone value and labels it.
- E-core frequency is estimated.
- Max turbo is a static model library; unknown models show `--`.
- Windows 10 1709+ / Windows 11, PowerShell 5.1 / 7.

## Uninstall

```powershell
irm https://raw.githubusercontent.com/hyqzz/slowtop/main/uninstall.ps1 | iex
```

[中文文档](README.md) · [MIT License](LICENSE)
