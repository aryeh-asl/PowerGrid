@echo off
rem Double-click: creates the PowerGrid desktop shortcut (MATLAB + grid_gui), see create_shortcut.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0create_shortcut.ps1" %*
pause
