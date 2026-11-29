@echo off
REM Launches the title with -Optimized settings (Series X + PC FSR 4.1.2 Ultra-Performance -> 1920x1080)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0play.ps1" -Optimized %*
