@echo off
setlocal
set "ISSLOW_PS1=%~dp0lib\isslow.ps1"
if not exist "%ISSLOW_PS1%" set "ISSLOW_PS1=%~dp0..\lib\isslow.ps1"
if not exist "%ISSLOW_PS1%" set "ISSLOW_PS1=%~dp0isslow.ps1"
where pwsh.exe >nul 2>nul
if errorlevel 1 goto use_windows_powershell
pwsh.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ISSLOW_PS1%" %*
exit /b %errorlevel%

:use_windows_powershell
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ISSLOW_PS1%" %*
exit /b %errorlevel%
