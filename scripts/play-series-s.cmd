@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0play.ps1" -Optimized -SeriesS %*
