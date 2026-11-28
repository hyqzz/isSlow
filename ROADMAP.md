# Roadmap

No dates. Items move when they are ready and verified.

## Shipped

- Per-core usage/clock, P/E split, turbo library, temperatures.
- GPU model/title, NVIDIA clocks/temps/VRAM/power.
- Process table with sorting, paging, scrolling, IDLE.
- Alternate screen, full-height rendering, SSH/phone.
- 10-cell bars, aligned summary, `Max` label, `.exe` names.
- `-Once`, `-Json`, `-Version`, one-line installer, CI and releases.

## Next

- `-Check` with threshold exit codes (load, clock vs max, temperature) for CI and thermal validation.
- JSON schema documentation and examples for scripts/agents.
- AMD / Intel GPU clocks, temperature and power where a reliable zero-install source exists.
- Optional history / CSV export.
- More terminal layout tests and hardware compatibility reports.

## Later

- Linux / macOS backend with the same diagnostic language.
- Alerting (desktop notification / exit code) and long-running logs.
- Localization of the README and messages.
- Code signing for the installer/launcher, if a certificate is available.

## Not planned

- Background service, kernel driver, telemetry, accounts or cloud sync.
- Replacing HWiNFO's full sensor coverage. slowtop is a focused terminal diagnostic, not a sensor database.
