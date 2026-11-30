# Security

isSlow is a read-only monitor on Windows and Linux.

- The monitor does not change power settings or other system state, install services or load kernel drivers.
- It reads Windows PDH/WDDM and Linux `/proc`/sysfs/DRM counters, and runs `nvidia-smi` if present. Optional Linux RAM details use `dmidecode` only when already running as root.
- It does not send telemetry or make network requests while monitoring.
- Windows writes compiled/temperature-probe cache and optional logs under `%LOCALAPPDATA%\isslow`. Linux optional `-Log` diagnostics are written under `${XDG_STATE_HOME:-$HOME/.local/state}/isslow`; profiling output goes to the platform temporary directory.
- Installers are separate from the monitor and require network access. They copy files into the documented user directories. Windows updates user PATH; Linux can download a verified portable PowerShell runtime with `--with-pwsh` and edits `~/.profile` only when `--add-path` is explicitly supplied.
- Release archives and SHA256 values are provided. Review scripts before executing remote content.

If you find a security issue, please open a private security advisory on GitHub rather than a public issue.
