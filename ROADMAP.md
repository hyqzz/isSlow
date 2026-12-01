# Roadmap

No dates. Items move when they are ready and verified. The project deliberately stays focused on clear performance clues rather than becoming a full administration or sensor platform.

## Shipped

- Windows and Linux dashboards with the same layout, key bindings, `-Once` and versioned JSON output.
- Per-logical-processor usage/current clocks and hybrid topology labels where the OS exposes them.
- CPU/GPU clocks, temperatures, VRAM, memory and commit charge, with platform-specific sources and explicit unavailable states.
- NVIDIA support on both platforms; AMD/Intel WDDM data on Windows and driver-backed sysfs/hwmon/DRM `fdinfo` paths on Linux.
- Process table with sorting, paging, scrolling, CPU, memory, priority and supported GPU/VRAM data.
- Win32 and ANSI rendering, alternate screen, resize handling and SSH/mobile-terminal access.
- Windows and Linux user installers/uninstallers, Release archives with SHA256, Scoop and Linux Homebrew tap.
- CI on Windows and Linux.

## Next

- `-Check` with threshold exit codes (load, clock vs max, temperature) for CI and thermal validation.
- Versioned JSON schema documentation and more platform-specific examples for scripts and automation.
- More native-Linux hardware reports across Intel, AMD and NVIDIA systems; broader GPU/driver compatibility verification.
- More terminal layout and permission-degradation tests.

## Later

- Optional history / CSV export if it can remain simple and low-maintenance.
- macOS backend with the same diagnostic language, only after a reliable implementation exists.
- Installer/launcher code signing if a certificate is available.

## Product boundaries

- isSlow stays a foreground monitor that does not change system settings: no background service, telemetry, accounts or cloud sync.
- The project prioritises a clear terminal view over full sensor-database or process-manager coverage.
