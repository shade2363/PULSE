# Makes Pulse your shell at sign-in FOR YOUR USER ONLY. Reversible with uninstall-shell.ps1.
# Nothing is changed until you run this yourself. Test with start-dashboard.cmd first.
$key = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
if (-not (Test-Path $key)) { New-Item $key -Force | Out-Null }
$cmd = Join-Path $PSScriptRoot 'pulse-shell.cmd'
Set-ItemProperty $key Shell $cmd -Type String
"Pulse shell installed. Sign out and back in. Undo: .\uninstall-shell.ps1"
"Emergency undo without the desktop: Ctrl+Shift+Esc -> Run new task -> powershell -> run uninstall-shell.ps1,"
"or boot Safe Mode (shell overrides don't apply there)."
