# Contributing

Thanks for taking a look at isSlow.

## Ground rules

- Keep Windows (PowerShell 5.1 and 7) and Linux (PowerShell 7) support working. macOS is not currently supported.
- The dashboard is intentionally monochrome ASCII and uses short English abbreviations on both platforms.
- Do not add module, service or driver requirements to the core monitor. Do not add admin/root requirements for features that already work without them.
- Preserve platform-specific metric semantics. Matching UI labels or JSON fields must not hide meaningful differences between Windows and Linux sources.
- Missing sensors and permission failures must degrade honestly; do not turn unknown values into fake zeros.
- Keep `-Json` schema changes backwards-compatible or bump `schema`.
- Keep release/install changes separate from monitor changes and test only in temporary directories. Never overwrite the maintainer's Scoop installation.

## Before opening a PR

### Windows

1. Parse-check under both supported shells:

   ```powershell
   $t=$null; $e=$null
   [System.Management.Automation.Language.Parser]::ParseFile("$PWD\isslow.ps1",[ref]$t,[ref]$e) | Out-Null
   if ($e.Count) { $e | ForEach-Object { $_.Message } }
   ```

2. Run tests and sample layouts:

   ```powershell
   .\tests\isslow.Tests.ps1
   .\isslow.ps1 -Version
   .\isslow.ps1 -Once -Cols 120
   .\isslow.ps1 -Once -Cols 80
   .\isslow.ps1 -Once -Cols 40
   .\isslow.ps1 -Json | ConvertFrom-Json
   ```

3. Only when installer/launcher/layout/packaging files changed, verify in a temporary directory:

   ```powershell
   $v = Join-Path $env:TEMP 'isslow-test'
   .\install.ps1 -InstallDir $v -NoPath
   & "$v\bin\isslow.cmd" -Version
   & "$v\bin\isslow.cmd" -Once -Cols 80
   .\uninstall.ps1 -InstallDir $v -NoPath
   ```

### Linux

Run on native Linux where hardware/sensor behavior matters. WSL is useful for CLI/layout checks but is not proof of physical-host sensor support.

```bash
pwsh -NoLogo -NoProfile -File ./tests/isslow.Tests.ps1
./isslow -Version
./isslow -Once -Cols 120
./isslow -Once -Cols 80
./isslow -Once -Cols 40
./isslow -Json
```

Only when Linux installer/launcher/packaging files changed:

```bash
R=$(mktemp -d)
sh ./install.sh --install-dir "$R/app" --bin-dir "$R/bin" --no-path
"$R/bin/isslow" -Version
"$R/bin/isslow" -Once -Cols 80 -Rows 20 -NoGpu
sh ./uninstall.sh --install-dir "$R/app" --bin-dir "$R/bin"
```

Document the actual OS, hardware and drivers tested. A change limited to one platform still needs regression checks that show the other platform was not broken.

## Version bumps

Update all of these together:

- `$script:AppVersion` in `isslow.ps1`
- `CHANGELOG.md`
- Version strings in `tests/isslow.Tests.ps1`
- README/website examples if they mention the version
- Relevant package metadata and documentation

The existing release workflow publishes the Windows zip and Linux tar.gz with SHA256 values. Verify the existing Scoop and Linux Homebrew channels as applicable; do not edit release channels merely for documentation or promotion work.

## Reporting bugs

Include:

- OS/distribution and kernel/version, plus PowerShell version (`$PSVersionTable`).
- CPU/GPU and relevant driver, terminal/SSH client, and whether WSL, a VM or a container is involved.
- Output of `isslow -Once -Cols 100` and, for sensor issues, `isslow -Json` with private data redacted.
- `isslow -Log` output for layout/resizing/startup problems. Windows logs are under `%LOCALAPPDATA%\isslow\isslow.log`; Linux logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/isslow/isslow.log`.
