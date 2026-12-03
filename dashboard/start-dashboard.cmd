@echo off
rem Start the Pulse dashboard across all monitors, on top of the normal Windows desktop (safe test mode).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0launch.ps1"
