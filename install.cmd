@echo off
rem Installs the right-click menu items (same as install-menu.ps1) and asks for the interface language. Double-click to run.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-menu.ps1" -Ask
echo.
pause
