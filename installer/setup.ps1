# Pulse installer (runs from the self-extracting Pulse-Setup.exe). Per-user install: no admin prompt needed.
param([switch]$Silent, [switch]$AsShell, [switch]$NoDesktop, [switch]$NoStartMenu, [switch]$Autostart)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$here = $PSScriptRoot
$dest = Join-Path $env:LOCALAPPDATA 'Programs\Pulse'
$ver  = (Get-Content (Join-Path $here 'version.txt') -ErrorAction SilentlyContinue | Select-Object -First 1)

$opt = @{ desktop = -not $NoDesktop; start = -not $NoStartMenu; auto = [bool]$Autostart; shell = [bool]$AsShell }
if (-not $Silent) {
  [System.Windows.Forms.Application]::EnableVisualStyles()
  $f = New-Object Windows.Forms.Form; $f.Text = 'Pulse Setup'; $f.StartPosition = 'CenterScreen'; $f.ClientSize = '480,360'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false
  $f.BackColor = [Drawing.Color]::FromArgb(10, 14, 26); $f.ForeColor = [Drawing.Color]::White; $f.Font = New-Object Drawing.Font('Segoe UI', 10)
  $h = New-Object Windows.Forms.Label; $h.Text = 'Pulse'; $h.Font = New-Object Drawing.Font('Segoe UI Light', 26); $h.Location = '24,16'; $h.AutoSize = $true; $f.Controls.Add($h)
  $s = New-Object Windows.Forms.Label; $s.Text = "A console-style dashboard, dock and file manager for Windows.`nInstalls for your user only: $dest"; $s.Location = '28,72'; $s.Size = '430,44'; $f.Controls.Add($s)
  $y = 128; $cbs = @{}
  foreach ($c in @(@('desktop', 'Desktop shortcut', $true), @('start', 'Start menu shortcut', $true), @('auto', 'Start Pulse when I sign in', $false), @('shell', 'Use Pulse as my Windows shell (replaces the desktop; Explorer stays as a fallback)', $false))) {
    $k = New-Object Windows.Forms.CheckBox; $k.Text = $c[1]; $k.Checked = $opt[$c[0]] -or $c[2]; if ($c[0] -eq 'auto' -or $c[0] -eq 'shell') { $k.Checked = $opt[$c[0]] }
    $k.Location = "28,$y"; $k.Size = '430,40'; $k.ForeColor = [Drawing.Color]::White; $f.Controls.Add($k); $cbs[$c[0]] = $k; $y += 40
  }
  $ok = New-Object Windows.Forms.Button; $ok.Text = 'Install'; $ok.Location = '270,306'; $ok.Size = '90,34'; $ok.DialogResult = 'OK'; $ok.FlatStyle = 'Flat'; $ok.BackColor = [Drawing.Color]::FromArgb(40, 110, 255); $f.Controls.Add($ok); $f.AcceptButton = $ok
  $no = New-Object Windows.Forms.Button; $no.Text = 'Cancel'; $no.Location = '368,306'; $no.Size = '90,34'; $no.DialogResult = 'Cancel'; $no.FlatStyle = 'Flat'; $f.Controls.Add($no); $f.CancelButton = $no
  if ($f.ShowDialog() -ne 'OK') { exit 1 }
  foreach ($k in $cbs.Keys) { $opt[$k] = $cbs[$k].Checked }
}

# stop a running copy so files can be replaced
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like "*$dest*" -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' -or $_.MainWindowTitle -like 'Pulse*' } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800

# copy program files; keep the user's own settings when upgrading
$keep = 'config.json', 'dock.json', 'layout.json', 'hidden.json', 'modes.json', 'shell.json', 'theme-backup.json'
$new = New-Item -ItemType Directory -Force $dest
$tmp = Join-Path $env:TEMP ('pulse_payload_' + [guid]::NewGuid().ToString('N')); Expand-Archive (Join-Path $here 'payload.zip') $tmp -Force
foreach ($file in Get-ChildItem $tmp -Recurse -File) {
  $rel = $file.FullName.Substring($tmp.Length + 1); $to = Join-Path $dest $rel
  if ((Test-Path $to) -and ($keep -contains $rel)) { continue }
  New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null; Copy-Item $file.FullName $to -Force
}
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item (Join-Path $here 'uninstall.ps1') (Join-Path $dest 'uninstall.ps1') -Force

# shortcuts
$ws = New-Object -ComObject WScript.Shell
function Make-Link($path) { $l = $ws.CreateShortcut($path); $l.TargetPath = Join-Path $dest 'start-dashboard.cmd'; $l.WorkingDirectory = $dest; $l.WindowStyle = 7; $l.IconLocation = "$env:SystemRoot\System32\imageres.dll,109"; $l.Description = 'Pulse dashboard'; $l.Save() }
if ($opt.desktop) { Make-Link (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Pulse.lnk') }
if ($opt.start) { Make-Link (Join-Path ([Environment]::GetFolderPath('Programs')) 'Pulse.lnk') }
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if ($opt.auto -and -not $opt.shell) { Set-ItemProperty $run 'Pulse' ('"' + (Join-Path $dest 'start-dashboard.cmd') + '"') } else { Remove-ItemProperty $run 'Pulse' -ErrorAction SilentlyContinue }

# Apps & features entry
$u = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Pulse'; New-Item $u -Force | Out-Null
$sz = [int]((Get-ChildItem $dest -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
@{ DisplayName = 'Pulse'; DisplayVersion = "$ver"; Publisher = 'Pulse'; InstallLocation = $dest; EstimatedSize = $sz
   UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest\uninstall.ps1`""; NoModify = 1; NoRepair = 1 }.GetEnumerator() | ForEach-Object { Set-ItemProperty $u $_.Key $_.Value }

if ($opt.shell) { & (Join-Path $dest 'install-shell.ps1') | Out-Null }

if (-not $Silent) {
  $msg = 'Pulse is installed.' + $(if ($opt.shell) { "`n`nSign out and back in to use it as your shell." } else { "`n`nStart it from the desktop or Start menu shortcut." })
  [Windows.Forms.MessageBox]::Show($msg, 'Pulse Setup') | Out-Null
  if (-not $opt.shell) { Start-Process (Join-Path $dest 'start-dashboard.cmd') -WindowStyle Hidden }
}
