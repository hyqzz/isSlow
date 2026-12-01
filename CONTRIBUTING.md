# Contributing

Thanks for taking a look at isSlow.

## Ground rules

- Keep Windows (PowerShell 5.1 and 7) and Linux (PowerShell 7) support working. macOS is not currently supported.
- The current dashboard renderer uses fixed labels, aligned columns and short English abbreviations on both platforms. Preserve its output constraints; process names may contain non-ASCII characters.
- Do not add module, service or driver requirements to the core monitor. Do not add admin/root requirements for features that already work without them.
- Preserve platform-specific metric semantics. Matching UI labels or JSON fields must not hide meaningful differences between Windows and Linux sources.
- Missing sensors and permission failures must be reported as unavailable; do not turn unknown values into fake zeros.
- Keep `-Json` schema changes backwards-compatible or bump `schema`.
- Keep installer changes separate from monitor changes. Test installation and removal in a temporary directory and never overwrite an existing user installation.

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

Run on native Linux where hardware/sensor behavior matters. WSL is useful for CLI/layout checks but is not proof of physical-host sensor support. The standard installer uses an existing `pwsh` or automatically installs a verified portable copy when it is missing.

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

A release includes both the Windows zip and Linux tar.gz with SHA256 values. When a change affects packaging, verify that both archives are produced correctly and document the platforms and hardware tested.

## Reporting bugs

Include:

- OS/distribution and kernel/version, plus PowerShell version (`$PSVersionTable`).
- CPU/GPU and relevant driver, terminal/SSH client, and whether WSL, a VM or a container is involved.
- Output of `isslow -Once -Cols 100` and, for sensor issues, `isslow -Json` with private data redacted.
- `isslow -Log` output for layout/resizing/startup problems. Windows logs are under `%LOCALAPPDATA%\isslow\isslow.log`; Linux logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/isslow/isslow.log`.
