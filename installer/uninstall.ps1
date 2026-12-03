# Removes Pulse (per-user). Also restores the normal Windows shell.
param([switch]$Silent)
Add-Type -AssemblyName System.Windows.Forms
$dest = $PSScriptRoot
if (-not $Silent -and [Windows.Forms.MessageBox]::Show('Remove Pulse from this PC?', 'Pulse', 'YesNo', 'Question') -ne 'Yes') { exit }
Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon' Shell -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' Pulse -ErrorAction SilentlyContinue
Remove-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Pulse' -Recurse -Force -ErrorAction SilentlyContinue
foreach ($p in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) { Remove-Item (Join-Path $p 'Pulse.lnk') -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*$dest*" -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
# delete the folder after this script exits
Start-Process cmd.exe -ArgumentList '/c', "ping 127.0.0.1 -n 3 >nul & rmdir /s /q `"$dest`"" -WindowStyle Hidden
if (-not $Silent) { [Windows.Forms.MessageBox]::Show('Pulse was removed.', 'Pulse') | Out-Null }
