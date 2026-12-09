@echo off
rem Removes everything install.cmd added (same as uninstall-menu.ps1). Double-click to run.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall-menu.ps1"
echo.
pause
