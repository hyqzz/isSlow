# Support

## Before opening an issue

1. If it is safe and does not destroy the reproduction environment, check whether the issue still occurs with the latest [Release](https://github.com/hyqzz/isSlow/releases). For installation failures or version-specific bugs, keep the original environment and report that version instead.
2. Run:

   ```bash
   isslow -Version
   isslow -Once -Cols 100
   isslow -Log
   ```

3. Check [FAQ.md](FAQ.md) and existing issues/discussions.

## What to include

- Operating system and version: Windows `winver`, or Linux distribution/release and kernel (`uname -a`).
- PowerShell version (`$PSVersionTable`).
- Terminal or SSH client (Windows Terminal, conhost, VS Code, GNOME Terminal, Termux, ...).
- CPU and GPU model; on Linux, the relevant driver if known.
- Whether WSL, a VM, or a container is involved.
- The relevant output of `isslow -Once -Cols 100` and, for sensor problems, `isslow -Json` with private process data redacted.
- The log tail if the issue concerns layout, resizing or startup:
  - Windows: `%LOCALAPPDATA%\isslow\isslow.log`
  - Linux: `${XDG_STATE_HOME:-$HOME/.local/state}/isslow/isslow.log`
- On Windows, whether HVCI / Memory Integrity is enabled. On Linux, whether `/proc`, cpufreq, hwmon/thermal or DRM `fdinfo` is accessible to your user.

Do not post private paths, IP addresses, credentials or process names you do not want to share.

## Where to ask

- Bug: open an issue with the bug report template.
- Hardware compatibility: use the hardware report template.
- Usage question / idea: GitHub Discussions.
- Security issue: private security advisory (see [SECURITY.md](SECURITY.md)).

## Response expectations

This is a small open-source project. Reports are handled on a best-effort basis without a guaranteed response time. A clear reproduction is the fastest way to get help.
