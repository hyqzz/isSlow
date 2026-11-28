# Support

## Before opening an issue

1. Install the latest [Release](https://github.com/hyqzz/isSlow/releases).
2. Run:

   ```powershell
   isslow -Version
   isslow -Once -Cols 100
   isslow -Log
   ```

3. Check [FAQ.md](FAQ.md) and existing issues/discussions.

## What to include

- Windows version (`winver`) and PowerShell version (`$PSVersionTable`).
- Terminal or SSH client (Windows Terminal, conhost, VS Code, Termux, ...).
- CPU and GPU model.
- The relevant output of `isslow -Once -Cols 100` (redact process names you do not want to share).
- The tail of `%LOCALAPPDATA%\isslow\isslow.log` if the issue is layout/resizing.
- Whether HVCI / Memory Integrity is enabled.

## Where to ask

- Bug: open an issue with the bug report template.
- Hardware compatibility: use the hardware report template.
- Usage question / idea: GitHub Discussions.
- Security issue: private security advisory (see [SECURITY.md](SECURITY.md)).

## Response expectations

This is a small project. Best effort, usually within a few days. Please do not ping maintainers repeatedly; a clear reproduction is much more useful.
