# Starts the Pulse dashboard spanning ALL monitors. -Shell = running as the Windows shell.
param([switch]$Shell)
$root = $PSScriptRoot
# installed builds ship their own Node in .\runtime (no separate Node install needed)
if (Test-Path "$root\runtime\node.exe") { $env:PATH = "$root\runtime;$env:PATH" }
Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System.Runtime.InteropServices;
public class Dpi2 { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
'@
[Dpi2]::SetProcessDPIAware() | Out-Null
$v = [System.Windows.Forms.SystemInformation]::VirtualScreen

$env:PULSE_SHELL = if ($Shell) { '1' } else { '0' }
if (-not (Get-CimInstance Win32_Process -Filter "name='node.exe'" | Where-Object { $_.CommandLine -like "*$root\server.js*" })) {
  Start-Process node -ArgumentList "`"$root\server.js`"" -WindowStyle Hidden -WorkingDirectory $root
}
Start-Process powershell -ArgumentList '-NoProfile','-WindowStyle','Hidden','-File',"`"$root\winctl.ps1`"",'hotkey' -WindowStyle Hidden

for ($i=0; $i -lt 30; $i++) { try { Invoke-WebRequest http://127.0.0.1:4777/api/token -UseBasicParsing -TimeoutSec 1 | Out-Null; break } catch { Start-Sleep -Milliseconds 300 } }

$edge = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$edgeArgs = @("--app=http://127.0.0.1:4777/?span=1", "--user-data-dir=$root\profile", "--no-first-run", "--disable-features=Translate",
  "--autoplay-policy=no-user-gesture-required", "--window-position=$($v.X),$($v.Y)", "--window-size=$($v.Width),$($v.Height)", "--force-device-scale-factor=1")
$proc = Start-Process $edge -ArgumentList $edgeArgs -PassThru
& powershell -NoProfile -ExecutionPolicy Bypass -File "$root\winctl.ps1" span

if ($Shell) {
  # keep the shell session alive until the dashboard window is gone, then fall back to Explorer
  while (Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' }) { Start-Sleep 2 }
  if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

