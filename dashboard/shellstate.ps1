# Shared helpers for the Pulse shell switcher (dot-sourced by winctl.ps1, dock.ps1 and shellmenu.ps1).
# Three independent parts, each can be turned on or off at any time:
#   main     the Pulse dashboard (the "main shell")
#   taskbar  the Mac-style dock; while on, the native Windows taskbar is hidden. Off = Windows taskbar is back.
#   explorer preference for the Pulse file manager over Windows Explorer (file manager not built yet; stored only)
# State lives in shell.json next to this file.

$script:ShellRoot = $PSScriptRoot
$script:ShellCfgPath = Join-Path $PSScriptRoot 'shell.json'

if (-not ('TrayNative' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class TrayNative {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindow(string cls, string title);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowW(string cls, string title);
  [StructLayout(LayoutKind.Sequential)] struct APPBARDATA { public uint cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public int l, t, r, b; public IntPtr lParam; }
  [DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA d);
  public static int GetState() { var d = new APPBARDATA(); d.cbSize = (uint)Marshal.SizeOf(d); return (int)SHAppBarMessage(4, ref d).ToUInt32(); }   // ABM_GETSTATE
  public static void SetState(int s) { var d = new APPBARDATA(); d.cbSize = (uint)Marshal.SizeOf(d); d.lParam = (IntPtr)s; SHAppBarMessage(10, ref d); }  // ABM_SETSTATE
  public static void ShowTrays(bool show) {
    int cmd = show ? 5 : 0;
    IntPtr t = FindWindow("Shell_TrayWnd", null); if (t != IntPtr.Zero) ShowWindow(t, cmd);
    IntPtr s = IntPtr.Zero;
    while ((s = FindWindowEx(IntPtr.Zero, s, "Shell_SecondaryTrayWnd", null)) != IntPtr.Zero) ShowWindow(s, cmd);
  }
}
'@
}

function Get-ShellCfg {
  $d = @{ main = $true; taskbar = $false; explorer = $false; hotkey = @{ mods = 3; vk = 83; text = 'Ctrl+Alt+S' }; taskbarPrev = -1 }
  if (Test-Path $script:ShellCfgPath) {
    try {
      $j = Get-Content $script:ShellCfgPath -Raw | ConvertFrom-Json
      foreach ($k in 'main', 'taskbar', 'explorer') { if ($null -ne $j.$k) { $d[$k] = [bool]$j.$k } }
      if ($j.hotkey -and $j.hotkey.vk) { $d.hotkey = @{ mods = [int]$j.hotkey.mods; vk = [int]$j.hotkey.vk; text = [string]$j.hotkey.text } }
      if ($null -ne $j.taskbarPrev) { $d.taskbarPrev = [int]$j.taskbarPrev }
    } catch {}
  }
  return $d
}
function Save-ShellCfg($cfg) { try { $cfg | ConvertTo-Json -Depth 4 | Set-Content $script:ShellCfgPath -Encoding UTF8 } catch {} }

function Test-DashboardRunning { [bool](Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' }) }
function Test-DockRunning { [bool](Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'dock\.ps1' -and $_.CommandLine -notmatch 'Snapshot' }) }

# --- native Windows taskbar: hide (auto-hide + hidden window) / restore exactly as it was ---
function Hide-NativeTaskbar {
  $cfg = Get-ShellCfg
  if ($cfg.taskbarPrev -lt 0) { $cfg.taskbarPrev = [TrayNative]::GetState(); Save-ShellCfg $cfg }
  [TrayNative]::SetState(1)            # ABS_AUTOHIDE: frees the work area
  [TrayNative]::ShowTrays($false)
}
function Restore-NativeTaskbar {
  $cfg = Get-ShellCfg
  if ($cfg.taskbarPrev -lt 0) { [TrayNative]::ShowTrays($true); return }   # we did not hide it
  $prev = if ($cfg.taskbarPrev -ge 0) { $cfg.taskbarPrev } else { 2 }   # ABS_ALWAYSONTOP
  [TrayNative]::ShowTrays($true)
  [TrayNative]::SetState($prev)
  $cfg.taskbarPrev = -1; Save-ShellCfg $cfg
}

function Start-Dock {
  if (-not (Test-DockRunning)) {
    Start-Process powershell -ArgumentList '-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$script:ShellRoot\dock.ps1`"" -WindowStyle Hidden
  }
}
function Stop-Dock {
  # ask the dock window to close itself (it restores the taskbar), then make sure
  $h = [TrayNative]::FindWindowW($null, 'PulseDock')
  if ($h -ne [IntPtr]::Zero) { [TrayNative]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null; Start-Sleep -Milliseconds 700 }
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'dock\.ps1' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Restore-NativeTaskbar
}

function Start-Main {
  if (-not (Test-DashboardRunning)) { Start-Process (Join-Path $script:ShellRoot 'start-dashboard.cmd') -WindowStyle Hidden }
}
function Stop-Main {
  Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' } | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {} }
  Start-Sleep -Milliseconds 600
  Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' } | Stop-Process -Force -ErrorAction SilentlyContinue
}

# Apply one switch and remember it.
function Set-ShellPart([string]$part, [bool]$on) {
  $cfg = Get-ShellCfg; $cfg[$part] = $on; Save-ShellCfg $cfg
  switch ($part) {
    'main'     { if ($on) { Start-Main } else { Stop-Main } }
    'taskbar'  { if ($on) { Start-Dock } else { Stop-Dock } }
    'explorer' { }   # preference only until the Pulse file manager exists
  }
}

# Bring the running system in line with shell.json (used at login / dashboard start).
function Apply-ShellCfg {
  $cfg = Get-ShellCfg
  if ($cfg.taskbar) { Start-Dock }
}
