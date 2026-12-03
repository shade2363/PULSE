# Restores the normal Windows shell (explorer.exe) for your user.
$key = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
Remove-ItemProperty $key Shell -ErrorAction SilentlyContinue
"Shell override removed. Sign out and back in to get the normal desktop."
Start-Process explorer.exe
