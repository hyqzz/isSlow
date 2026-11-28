@echo off
setlocal
set "SLOWTOP_PS1=%~dp0lib\slowtop.ps1"
if not exist "%SLOWTOP_PS1%" set "SLOWTOP_PS1=%~dp0slowtop.ps1"
where pwsh.exe >nul 2>nul
if errorlevel 1 goto use_windows_powershell
pwsh.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SLOWTOP_PS1%" %*
exit /b %errorlevel%

:use_windows_powershell
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SLOWTOP_PS1%" %*
exit /b %errorlevel%
