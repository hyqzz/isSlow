## What

Briefly describe the change.

## Why

What problem does it solve? Link an issue if one exists.

## Test

- [ ] Windows PowerShell 5.1 and PowerShell 7 parse checks pass where applicable
- [ ] Windows `.\tests\isslow.Tests.ps1` passes
- [ ] Linux PowerShell 7 `pwsh -NoLogo -NoProfile -File ./tests/isslow.Tests.ps1` passes where applicable
- [ ] `isslow -Once -Cols 20/40/80/120` has no overflow on affected platforms
- [ ] `-Json` parses and keeps the correct `platform` and schema
- [ ] Dashboard layout and output constraints are preserved (process names may contain non-ASCII characters)
- [ ] Affected installer/uninstaller paths were verified in temporary directories only
- [ ] Screenshot/GIF attached for visible UI changes and captured from actual output

## Environment tested

List OS/distribution, hardware/driver, terminal, and whether WSL, a VM or a container was used.

## Notes

Anything reviewers should know (limitations, metric semantics, follow-ups, hardware not tested).
