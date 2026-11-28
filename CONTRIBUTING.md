# Contributing

Thanks for taking a look at SLOWTOP.

## Ground rules

- Windows-only at the moment. PowerShell 5.1 and PowerShell 7 must both keep working.
- The dashboard is intentionally monochrome ASCII and uses short English abbreviations.
- Keep the tool dependency-free: no modules, no drivers, no background service.
- Do not add admin requirements for features that already work without them.
- Keep `-Json` schema changes backwards-compatible or bump `schema`.

## Before opening a PR

1. Parse-check under both shells:
   ```powershell
   $t=$null; $e=$null
   [System.Management.Automation.Language.Parser]::ParseFile("$PWD\slowtop.ps1",[ref]$t,[ref]$e) | Out-Null
   if ($e.Count) { $e | % { $_.Message } }
   ```
2. Run the test suite:
   ```powershell
   .\tests\Slowtop.Tests.ps1
   ```
   It checks `-Version`, `-Json`, widths 20–200, title/blank line, separators, process header and the `.exe` exception for `IDLE`.
3. Run a few frames manually:
   ```powershell
   .\slowtop.ps1 -Once -Cols 120
   .\slowtop.ps1 -Once -Cols 80
   .\slowtop.ps1 -Once -Cols 40
   ```
4. Run the installer into a temp folder:
   ```powershell
   .\install.ps1 -InstallDir "$env:TEMP\slowtop-test" -NoPath
   & "$env:TEMP\slowtop-test\slowtop.cmd" -Once
   .\uninstall.ps1 -InstallDir "$env:TEMP\slowtop-test" -NoPath
   ```

## Version bumps

Update all of these together:

- `$script:AppVersion` in `slowtop.ps1`
- `CHANGELOG.md`
- version strings in `tests/Slowtop.Tests.ps1`
- README JSON examples, if they mention the version

Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds the zip/checksum and creates the Release.

## Reporting bugs

Include:

- Windows version and PowerShell version (`$PSVersionTable`).
- Whether you are on a local terminal or over SSH.
- The output of `slowtop -Once -Cols 100` (redact process names you do not want to share).
- `slowtop -Log` output if the problem is about layout or resizing.
