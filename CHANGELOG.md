# Changelog

## v1.0.0 - 2026-11-28

Initial public release.

- Per-core usage and effective frequency (P/E cores; E-core values estimated).
- CPU current/max turbo, temperature, ACPI fallback with source label.
- GPU model in the title bar; GPU usage, clocks, temperature, VRAM and power
  (NVIDIA) in the summary.
- Aligned summary columns for CPU / GPU / VRAM / MEM / COMMIT, with a shared
  10-cell percentage bar and a primary-value column sized to its longest value.
- Pairs use a compact `value/value unit` form: `3.15/4.80 GHz`,
  `210/3105 MHz`, `14.9/31.7 GB`.
- Section separators are ASCII underscores with an empty line after each.
- Column-major core grid (top-to-bottom, left-to-right) with a 10-cell bar and
  wider gaps between cores.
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
