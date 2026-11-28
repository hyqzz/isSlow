# Support

## Before opening an issue

1. Install the latest [Release](https://github.com/hyqzz/slowtop/releases).
2. Run:

   ```powershell
   slowtop -Version
   slowtop -Once -Cols 100
   slowtop -Log
   ```

3. Check [FAQ.md](FAQ.md) and existing issues/discussions.

## What to include

- Windows version (`winver`) and PowerShell version (`$PSVersionTable`).
- Terminal or SSH client (Windows Terminal, conhost, VS Code, Termux, ...).
- CPU and GPU model.
- The relevant output of `slowtop -Once -Cols 100` (redact process names you do not want to share).
- The tail of `%LOCALAPPDATA%\slowtop\slowtop.log` if the issue is layout/resizing.
- Whether HVCI / Memory Integrity is enabled.

## Where to ask

- Bug: open an issue with the bug report template.
- Hardware compatibility: use the hardware report template.
- Usage question / idea: GitHub Discussions.
- Security issue: private security advisory (see [SECURITY.md](SECURITY.md)).

## Response expectations

This is a small project. Best effort, usually within a few days. Please do not ping maintainers repeatedly; a clear reproduction is much more useful.
