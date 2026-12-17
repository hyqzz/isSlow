# Changelog

## v3.3.4 - 2026-12-17

- Fixed Windows per-process `CPU%` being capped at `100 / logical processors`
  percent (for example 5% on a 20-thread CPU). PDH percentage counters were
  read without `PDH_FMT_NOCAP100`, so `\Process V2(*)\% Processor Time` was
  clamped at 100 before isSlow divided it by the logical processor count.
  A 10-thread ffmpeg job that Task Manager shows at about 50% now shows about
  50% in isSlow as well.
- Process `CPU%` is clamped to 0–100 on both Windows and Linux, matching Task
  Manager's per-process scale.
- Added a Windows regression test that runs a multi-thread workload and checks
  the reported process `CPU%` approaches 100%.

## v3.3.3 - 2026-12-16

- Windows GPU summaries now cover every detected GPU: NVIDIA GPUs come from
  one `nvidia-smi` query per frame (all lines, not only the first), and
  AMD/Intel/other WDDM adapters read utilization from the busiest WDDM engine
  and memory from WDDM adapter counters (integrated GPUs with a small
  dedicated pool show WDDM shared GPU memory).
- Multi-GPU layouts show paired `GPU1`/`VRAM1`, `GPU2`/`VRAM2`, ... rows with
  the model name and adapt row/column widths to all terminal sizes; JSON adds
  a `gpus` array while keeping the primary `gpu` object. Linux also lists
  multiple NVIDIA and AMD/Intel GPUs.
- Windows machines without an active NVIDIA GPU no longer show
  `NO NVIDIA SENSOR` when a WDDM GPU is present.

## v3.3.2 - 2026-12-04

- Windows NVIDIA GPU summary values (utilization, clocks, temperature, power
  and VRAM) now come only from `nvidia-smi`, so CUDA workloads no longer show
  0% when WDDM engine counters do not advance. Per-process `GPU%` is the larger
  of WDDM engine utilization and `nvidia-smi pmon` SM utilization; per-process
  VRAM stays on WDDM because `nvidia-smi` does not expose it on Windows.
- `install.sh` now uses an existing PowerShell 7 or automatically downloads,
  verifies and installs a portable runtime when `pwsh` is missing. The standard
  Linux installation command is the same in both cases.
- Public documentation and demos now focus on finding underused performance
  and verifying actual workload throughput after configuration changes.

## v3.3.1 - 2026-11-30

- Intel GPU clocks, temperature and power are read from both
  `/sys/class/drm/cardN` and `cardN/device` when the kernel exposes them there.
- `install.sh` cleans up temporary files safely and does not add duplicate
  `--add-path` entries.
- Release notes list the Windows and Linux SHA256 values and the Homebrew
  command.

## v3.3.0 - 2026-11-30

- Linux support with the same dashboard, key bindings, layout, `-Once` and
  `-Json` output:
  - CPU usage and per-process CPU from `/proc/stat` and `/proc/<pid>/stat`;
  - per-core clocks from `cpufreq`, with a P/E topology fallback;
  - CPU temperature from `hwmon`/`thermal`;
  - memory and commit charge from `/proc/meminfo`;
  - GPU summary from `nvidia-smi`, AMD/Intel sysfs, and per-process GPU/VRAM
    from DRM `fdinfo` (busiest engine, deduplicated by DRM client);
  - ANSI alternate screen, resize handling and the existing key bindings.
- Added `install.sh`, `uninstall.sh` and the `isslow` shell launcher for Linux.
  `install.sh --with-pwsh` can bundle a portable PowerShell 7.
- JSON snapshots now include `"platform": "windows" | "linux"`.
- Release workflow publishes a Linux `tar.gz` alongside the Windows zip.
- Windows behaviour and metrics are unchanged.

## v3.2.3 - 2026-11-29

- Summary primary values are right-aligned for every row
  (CPU/GPU/VRAM/MEM/COMMIT).
- The first summary extra field (`Max` clock, memory clock or RAM spec) is
  right-aligned to the widest value in its column; temperature and power
  spacing is unchanged.
- No metric, process-table or narrow-layout changes.

## v3.2.2 - 2026-11-28

- Removed the wide-screen CPU sparkline that appeared as stray
  `. : - = + * # @` characters after the temperature. The CPU summary now
  ends at `Max`/temperature/`ACPI`; no other layout changed.

## v3.2.1 - 2026-11-28

- Moved the process range (for example `1-10/410`) from the title to the
  right edge of footer line 1. Key help now wraps when it cannot fit next to
  the range.

## v3.2.0 - 2026-11-28

- Aligned all displayed metrics with Task Manager semantics:
  - summary CPU speed uses `_Total % Processor Performance × base` (Task
    Manager Speed); JSON exposes `speedMhz` while keeping `avgMhz`;
  - process `MEM` keeps the total working set (private + shared), intentionally
    not Task Manager's default private working set;
  - per-process `GPU%` uses the busiest WDDM engine, not the sum;
  - summary GPU utilization and dedicated VRAM come from WDDM, while clocks,
    temperature and power still come from `nvidia-smi`.
- Documented that Windows 11 24H2+ Task Manager and isSlow both use CPU time /
  (elapsed × logical processors); older builds used Processor Utility.
- Added verification against the same WMI/PDH counters Task Manager uses.

## v3.1.1 - 2026-11-28

- First-frame/one-shot sampling now uses a full 1 s PDH window; total CPU falls
  back to the per-core mean when `_Total` is missing, so `-Once`/`-Json` no
  longer show CPU 0% while cores are busy.
- Clarified the CPU metric: usage is PDH `Processor Time` (busy time); Task
  Manager's overall CPU uses `Processor Utility`, which can be higher under
  turbo. Process CPU% remains Time-based.
- No NVIDIA sensor: GPU/VRAM usage now shows `--`/no bar instead of a false 0%;
  JSON remains `null`.
- ACPI temperatures are labelled on screen; the source is recomputed on every
  update so it cannot stay stuck on ACPI after LHM recovers.
- Process table adapts by width: header arrows no longer truncate VRAM, and
  narrow terminals drop VRAM/GPU/PRIO/MEM columns in priority order while
  always keeping NAME/PID/CPU%.
- Short terminals clip the frame to the requested height while keeping the
  footer visible.
- JSON respects `-Sort`/`-Ascending`; missing per-core MHz is `null`, not 0.
- CPU core/thread totals sum all sockets; per-instance PDH `Processor
  Frequency` is preferred for P/non-hybrid cores, while E cores use the
  EBase/`-ECoreBaseMHz` estimate (and stay marked `~`); bar rounding no longer
  makes 5% look empty.
- `-NoVt` disables the alternate screen; `-ForceInteractive` now attempts live
  mode when redirected; `nvidia-smi` calls have a 2 s timeout. GPU summary uses
  the first NVIDIA GPU.

## v3.1.0 - 2026-11-28

- The installer now installs to `%LOCALAPPDATA%\Programs\isslow`: the launcher
  lives in `bin\`, the script and turbo data in `lib\`, and docs at the root.
- Only `bin\` is added to the user PATH; comparisons normalize case, trailing
  backslashes and environment variables so no duplicate entry is created.
- The launcher resolves the installed `bin` layout, the portable release zip
  layout, and a flat source checkout.
- All section separators now span the full terminal width. The process table's
  bottom separator sits directly above the key bar with no extra blank line;
  the table header keeps its blank line, and the separator takes one process
  row, so the frame height is unchanged.
- The installer removes its temporary download and extraction directory, and
  downloads the archive directly from codeload to avoid redirect stalls.
- The uninstaller removes the new `bin` PATH entry.

## v3.0.0 - 2026-11-28

- Brand/display name is now **isSlow**; the command, file names, install
  paths, URLs and release assets use lowercase **isslow**.
- JSON schema is now `isslow.snapshot.v1`, with `"name": "isSlow"` and
  `"version": "3.0.0"`.
- README, FAQ, release notes, Scoop manifest and assets follow the same
  display/machine casing contract.
- Renamed the product and command; old links redirect.

## v2.1.0 - 2026-11-28

- Added `-Version`.
- Added `-Json` (`isslow.snapshot.v1`) for scripts, CI and AI agents.
- Added layout/JSON/CLI tests and wired them into CI.
- Added tag-triggered release workflow (zip + SHA256 + GitHub Release).
- Added FAQ, roadmap, support, code of conduct, issue forms and PR template.
- Reworked the README (Chinese and English) with comparison, use cases, limitations, FAQ and JSON schema.

## v2.0.3 - 2026-11-28

- CPU/GPU current clock is left-aligned next to the usage percentage.
- The maximum clock in the next column is prefixed with a `Max` label, e.g.
  `Max 4.80 GHz` / `Max 3105 MHz`.
- Process names include the `.exe` suffix; system pseudo-processes (`IDLE`,
  `System`, `Registry`, `Memory Compression`, `Secure System`, `vmmem`) are
  left unchanged.

## v2.0.2 - 2026-11-28

- CPU/GPU primary column now shows only the current clock.
- The maximum clock moved to the first slot of the next column, with units
  (`4.80 GHz`, `3105 MHz`).
- Summary primary values are right-aligned so the maximum/extra column stays
  close to the current value.

## v2.0.1 - 2026-11-28

- Restored the per-core grid above the summary (undoing the v2.0.0 order).
- Added an empty line after the title bar.

## v2.0.0 - 2026-11-28

- Renamed the project; the repository is now `hyqzz/isSlow`. This was a
  breaking rename: install paths, launchers, cache/log paths and install URLs
  changed with the new name.
- Moved the CPU/GPU/VRAM/MEM/COMMIT summary above the per-core grid; the core
  grid now sits between the summary and the process table.

## v1.0.1 - 2026-11-28

UI refinements.

- Per-core and summary percentage bars are fixed at 10 cells; the three
  sections are no longer forced to the same width.
- Summary rows share a 10-cell bar and a primary-value column sized to the
  longest value, cutting the gap before the extra column to 2-3 cells.
- Pairs use a compact `value/value unit` form: `3.15/4.80 GHz`,
  `210/3105 MHz`, `14.9/31.7 GB`.
- Section separators are ASCII underscores with an empty line after each.
- Process table keeps its full-width layout.

## v1.0.0 - 2026-11-28

Initial public release.

- Per-core usage and effective frequency (P/E cores; E-core values estimated).
- CPU current/max turbo, temperature, ACPI fallback with source label.
- GPU model in the title bar; GPU usage, clocks, temperature, VRAM and power
  (NVIDIA) in the summary.
- Summary rows for CPU / GPU / VRAM / MEM / COMMIT.
- Column-major core grid (top-to-bottom, left-to-right).
- Per-process CPU, memory, priority, GPU% and VRAM; the process table fills the
  terminal width.
- Sort keys N/I/P/C/G/M/V with direction toggle; scroll, paging, Home/End.
- Alternate-screen rendering: scrolling never pushes the dashboard away, and
  only the process table scrolls.
- English dashboard abbreviations: CPU / GPU / VRAM / MEM / COMMIT / PRIO / IDLE.
- Adaptive layout from 20 columns, full-height rendering over SSH.
- Built-in CPU turbo library (253 models).
- One-line installer; the script lives in `lib\` so `isslow` always resolves to
  the `.cmd` launcher and is not blocked by the PowerShell execution policy.
