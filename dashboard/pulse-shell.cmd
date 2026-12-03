@echo off
rem Pulse as the Windows shell. Registered by install-shell.ps1 (per-user, reversible).
rem If anything fails, fall back to explorer.exe so you are never left with a black screen.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0launch.ps1" -Shell
tasklist /fi "imagename eq explorer.exe" | find /i "explorer.exe" >nul || start "" explorer.exe
