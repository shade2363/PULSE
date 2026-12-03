# Window control helper for the Pulse dashboard.
#   winctl.ps1 hide     -> minimise the dashboard (go to the Windows desktop)
#   winctl.ps1 show     -> bring the dashboard back to the front
#   winctl.ps1 hotkey   -> stay running; Ctrl+Alt+Home brings the dashboard back
#   winctl.ps1 lower    -> send the dashboard behind other windows
#   winctl.ps1 discord  -> open Discord over the shell
param([Parameter(Mandatory)][ValidateSet('hide','show','hotkey','span','discord','lower','desktop','restore-taskbar')][string]$Action, [int]$X = 0, [int]$Y = 0, [int]$W = 0, [int]$H = 0)

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class W32 {
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern IntPtr SetParent(IntPtr child, IntPtr parent);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool RedrawWindow(IntPtr h, IntPtr r, IntPtr rgn, uint flags);
  [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr h);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hgt, uint flags);
}
'@

[W32]::SetProcessDPIAware() | Out-Null

Add-Type @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public class DW {
  delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EP cb, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet=CharSet.Auto)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Auto)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  // Finds Discord's main window even when it is hidden in the tray (Process.MainWindowHandle returns 0 then).
  public static IntPtr FindMain(int[] pids) {
    IntPtr found = IntPtr.Zero; long best = 0;
    var set = new HashSet<int>(pids);
    EnumWindows((h, l) => {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (!set.Contains((int)pid)) return true;
      var c = new StringBuilder(64); GetClassName(h, c, 64);
      if (!c.ToString().StartsWith("Chrome_WidgetWin_")) return true;
      // Hidden (tray) main window has an empty title and may be class _0 or _1; the real one is by far the biggest.
      RECT r; GetWindowRect(h, out r); long area = (long)Math.Abs(r.R - r.L) * Math.Abs(r.B - r.T);
      if (area < 640L * 480L) return true;
      if (area > best) { best = area; found = h; }
      return true;
    }, IntPtr.Zero);
    return found;
  }
}
'@

Add-Type @'
using System; using System.Runtime.InteropServices;
public class XPad {
  [StructLayout(LayoutKind.Sequential)] public struct GP { public ushort Buttons; public byte LT, RT; public short LX, LY, RX, RY; }
  [StructLayout(LayoutKind.Sequential)] public struct ST { public uint Packet; public GP Gamepad; }
  [DllImport("xinput1_4.dll", EntryPoint = "#100")] public static extern int GetStateEx(int i, ref ST s);
  public static bool GuideDown() {
    for (int i = 0; i < 4; i++) { ST s = new ST(); if (GetStateEx(i, ref s) == 0 && (s.Gamepad.Buttons & 0x0400) != 0) return true; }
    return false;
  }
}
'@

# Take the dashboard out of the Windows taskbar (it has its own pill, dock icon and hotkeys). Tool-window style = no taskbar button.
function Hide-FromTaskbar([IntPtr]$h) {
  $ex = [W32]::GetWindowLong($h, -20)
  if (($ex -band 0x80) -ne 0 -and ($ex -band 0x40000) -eq 0) { return }
  [W32]::SetWindowLong($h, -20, (($ex -bor 0x80) -band (-bnot 0x40000))) | Out-Null
  if (-not [W32]::IsIconic($h) -and -not (Is-Parked $h)) { [W32]::ShowWindow($h, 0) | Out-Null; [W32]::ShowWindow($h, 8) | Out-Null }   # re-show so the taskbar drops the button
}

# Make the dashboard a borderless window covering the whole virtual desktop (all monitors).
# -Raise brings it to the very front. It is deliberately NOT left "always on top": any program opened later (from the Start menu,
# the dock, Alt+Tab, anywhere) must be able to appear over the dashboard.
function Span-Dash([switch]$Raise) {
  $p = Get-Dash; if (-not $p) { return $false }
  $v = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $h = $p.MainWindowHandle
  $style = [W32]::GetWindowLong($h, -16)
  $style = $style -band (-bnot (0x00C00000 -bor 0x00040000 -bor 0x00080000 -bor 0x00020000 -bor 0x00010000))  # caption, thickframe, sysmenu, min, max
  [W32]::SetWindowLong($h, -16, $style) | Out-Null
  Hide-FromTaskbar $h
  [W32]::ShowWindow($h, 9) | Out-Null
  if ($Raise) {
    # briefly topmost to jump the queue, then back to a normal window so it never covers newly opened programs
    [W32]::SetWindowPos($h, [IntPtr](-1), $v.X, $v.Y, $v.Width, $v.Height, 0x60) | Out-Null
    [W32]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x13) | Out-Null
  } else {
    [W32]::SetWindowPos($h, [IntPtr]0, $v.X, $v.Y, $v.Width, $v.Height, 0x64) | Out-Null   # FRAMECHANGED | SHOWWINDOW | NOZORDER
  }
  return $true
}

function Log([string]$m) { try { Add-Content (Join-Path $PSScriptRoot 'winctl.log') ("{0} {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) } catch {} }

# Drop the dashboard to the bottom of the z-order (it stays open, just no longer on top) so windows opened
# from it (Discord, games, apps) appear over the shell and can be used normally.
function Lower-Dash {
  $p = Get-Dash; if (-not $p) { return }
  # HWND_NOTOPMOST = -2 first (clears topmost), then HWND_BOTTOM = 1 ; SWP_NOSIZE 1 | NOMOVE 2 | NOACTIVATE 0x10
  [W32]::SetWindowPos($p.MainWindowHandle, [IntPtr](-2), 0, 0, 0, 0, 0x13) | Out-Null
  [W32]::SetWindowPos($p.MainWindowHandle, [IntPtr]1, 0, 0, 0, 0, 0x13) | Out-Null
}

# Start Discord if needed (or restore it from the tray) and bring its normal window to the front.
function Open-Discord {
  Lower-Dash
  $la = $env:LOCALAPPDATA
  $pids = @(Get-Process Discord, DiscordPTB, DiscordCanary -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
  if ($pids.Count -eq 0) {
    foreach ($pair in @(@('Discord','Discord.exe'), @('DiscordPTB','DiscordPTB.exe'), @('DiscordCanary','DiscordCanary.exe'))) {
      $upd = Join-Path (Join-Path $la $pair[0]) 'Update.exe'
      if (Test-Path $upd) { Log "starting $($pair[1])"; Start-Process $upd -ArgumentList '--processStart', $pair[1]; break }
    }
  } else {
    # Running (maybe in the tray): re-running --processStart makes Discord show its main window.
    foreach ($pair in @(@('Discord','Discord.exe'), @('DiscordPTB','DiscordPTB.exe'), @('DiscordCanary','DiscordCanary.exe'))) {
      $upd = Join-Path (Join-Path $la $pair[0]) 'Update.exe'
      if ((Test-Path $upd) -and (Get-Process ($pair[1] -replace '\.exe$','') -ErrorAction SilentlyContinue)) { Start-Process $upd -ArgumentList '--processStart', $pair[1]; break }
    }
  }
  for ($i = 0; $i -lt 40; $i++) {
    $pids = @(Get-Process Discord, DiscordPTB, DiscordCanary -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    if ($pids.Count -gt 0) {
      $hwnd = [DW]::FindMain([int[]]$pids)
      if ($hwnd -ne [IntPtr]::Zero) {
        [W32]::ShowWindow($hwnd, 9) | Out-Null
        [W32]::SetForegroundWindow($hwnd) | Out-Null
        Log "discord shown hwnd=$hwnd"; return
      }
    }
    Start-Sleep -Milliseconds 500
  }
  Log 'discord window not found'
}

function Get-Dash { Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' } | Select-Object -First 1 }

# The dashboard is never minimised like a normal window: "hiding" it parks it far off-screen (behind everything),
# and showing it snaps it straight back to full-screen over every monitor.
function Is-Parked([IntPtr]$h) { $r = New-Object W32+RECT; [W32]::GetWindowRect($h, [ref]$r) | Out-Null; return ($r.L -le -20000) }
function Park-Dash {
  $p = Get-Dash; if (-not $p) { return }; $h = $p.MainWindowHandle
  if ([W32]::IsIconic($h)) { [W32]::ShowWindow($h, 4) | Out-Null }          # un-minimise (no activation) before parking
  [W32]::SetWindowPos($h, [IntPtr](-2), -32000, -32000, 0, 0, 0x11) | Out-Null   # NOTOPMOST, move, keep size
  [W32]::SetWindowPos($h, [IntPtr]1, -32000, -32000, 0, 0, 0x13) | Out-Null       # HWND_BOTTOM
}
function Show-Dash { $p = Get-Dash; if ($p) { Span-Dash -Raise | Out-Null; [W32]::SetForegroundWindow($p.MainWindowHandle) | Out-Null } }
function Hide-Dash { Park-Dash }

# Minimise the dashboard and show the Windows desktop (like Win+D), without opening any Explorer window.
function Show-Desktop {
  Hide-Dash
  try { (New-Object -ComObject Shell.Application).ToggleDesktop() } catch {}
}

switch ($Action) {
  'desktop' { Show-Desktop }
  'restore-taskbar' { . (Join-Path $PSScriptRoot 'shellstate.ps1'); Stop-Dock; Restore-NativeTaskbar }
  'discord' { Open-Discord }
  'lower' { Lower-Dash }
  'span' { for ($i=0; $i -lt 40; $i++) { if (Span-Dash -Raise) { break }; Start-Sleep -Milliseconds 500 } }
  'hide' { Hide-Dash }
  'show' { Show-Dash }
  'hotkey' {
    # single instance
    $created = $false
    $mtx = New-Object System.Threading.Mutex($true, 'Pulse.Hotkey', [ref]$created)
    if (-not $created) { return }
    $form = New-Object System.Windows.Forms.Form
    $form.ShowInTaskbar = $false; $form.WindowState = 'Minimized'; $form.Opacity = 0
    $null = $form.Handle
    . (Join-Path $PSScriptRoot 'shellstate.ps1')
    # MOD_CONTROL=2 | MOD_ALT=1, VK_HOME=0x24
    [W32]::RegisterHotKey($form.Handle, 1, 3, 0x24) | Out-Null   # Ctrl+Alt+Home
    [W32]::RegisterHotKey($form.Handle, 2, 3, 0x50) | Out-Null   # Ctrl+Alt+P
    Add-Type -ReferencedAssemblies System.Windows.Forms @'
using System; using System.Windows.Forms;
public class HK : NativeWindow { public Action<int> OnKey; public HK(IntPtr h){ AssignHandle(h);} protected override void WndProc(ref Message m){ if(m.Msg==0x312 && OnKey!=null) OnKey((int)m.WParam); base.WndProc(ref m);} }
'@
    $hk = New-Object HK($form.Handle)
    $hk.OnKey = [Action[int]]{ param($id) if ($id -eq 3) { Open-ShellMenu } else { Show-Dash } }

    # Shell-switcher menu hotkey (user-chosen in the menu, stored in shell.json). Falls back if the combo is taken.
    $script:menuHk = $null
    function Open-ShellMenu {
      Start-Process powershell -ArgumentList '-STA','-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$PSScriptRoot\shellmenu.ps1`"" -WindowStyle Hidden
    }
    function Register-MenuHotkey {
      $cfg = Get-ShellCfg; $want = $cfg.hotkey
      if ($script:menuHk -and $script:menuHk.mods -eq $want.mods -and $script:menuHk.vk -eq $want.vk) { return }
      [W32]::UnregisterHotKey($form.Handle, 3) | Out-Null
      $cands = @(@{ mods = [int]$want.mods; vk = [int]$want.vk; text = [string]$want.text },
                 @{ mods = 3; vk = 77; text = 'Ctrl+Alt+M' }, @{ mods = 3; vk = 75; text = 'Ctrl+Alt+K' }, @{ mods = 7; vk = 83; text = 'Ctrl+Shift+Alt+S' })
      foreach ($c in $cands) {
        if ([W32]::RegisterHotKey($form.Handle, 3, [uint32]$c.mods, [uint32]$c.vk)) {
          $script:menuHk = @{ mods = $c.mods; vk = $c.vk }
          if ($c.vk -ne [int]$want.vk -or $c.mods -ne [int]$want.mods) { Log "menu hotkey $($want.text) unavailable, using $($c.text)"; $cfg.hotkey = $c; Save-ShellCfg $cfg }
          return
        }
      }
      Log 'no menu hotkey could be registered'
    }
    Register-MenuHotkey
    Apply-ShellCfg

    # "Dashboard" pill at the top-centre of the desktop: one click returns to the Pulse dashboard.
    Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing @'
using System; using System.Windows.Forms; using System.Drawing; using System.Drawing.Drawing2D; using System.Runtime.InteropServices; using System.Text;
public class HomePill : Form {
  public Action Clicked; bool hot;
  [DllImport("user32.dll", CharSet=CharSet.Auto)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  public static string ClassOf(IntPtr h) { var s = new StringBuilder(128); GetClassName(h, s, 128); return s.ToString(); }
  [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
  // true for real fullscreen apps (games, F11 video, presentations); false for ordinary maximised windows
  public static bool FullScreenApp() { int s; if (SHQueryUserNotificationState(out s) != 0) return false; return s == 2 || s == 3 || s == 4; }
  public HomePill() {
    FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true; StartPosition = FormStartPosition.Manual;
    Size = new Size(176, 30); BackColor = Color.FromArgb(20, 27, 46); Cursor = Cursors.Hand; DoubleBuffered = true;
    var p = new GraphicsPath(); int r = 15; var rc = new Rectangle(0, -r * 2, Width, Height + r * 2);
    p.AddArc(rc.Left, rc.Top, r * 2, r * 2, 180, 90); p.AddArc(rc.Right - r * 2, rc.Top, r * 2, r * 2, 270, 90);
    p.AddArc(rc.Right - r * 2, rc.Bottom - r * 2, r * 2, r * 2, 0, 90); p.AddArc(rc.Left, rc.Bottom - r * 2, r * 2, r * 2, 90, 90); p.CloseFigure();
    Region = new Region(p);
  }
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get { var cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x80; return cp; } }
  protected override void OnPaint(PaintEventArgs e) {
    var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
    g.Clear(hot ? Color.FromArgb(46, 70, 130) : Color.FromArgb(20, 27, 46));
    using (var b = new SolidBrush(Color.FromArgb(90, 150, 255))) g.FillEllipse(b, 14, 9, 12, 12);
    using (var f = new Font("Segoe UI Semibold", 9.5f)) using (var w = new SolidBrush(Color.White)) g.DrawString("Pulse Dashboard", f, w, 34, 6);
  }
  protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
  protected override void OnMouseUp(MouseEventArgs e) { if (Clicked != null) Clicked(); base.OnMouseUp(e); }
}
'@
    $script:pill = New-Object HomePill
    $script:pill.Clicked = [Action]{ if (Get-Dash) { Show-Dash } else { Start-Process (Join-Path $PSScriptRoot 'start-dashboard.cmd') -WindowStyle Hidden } }
    $pt = New-Object System.Windows.Forms.Timer; $pt.Interval = 500
    $pt.Add_Tick({
      try {
        # Always there on the desktop; hidden only while the dashboard itself is in front.
        $dash = Get-Dash; $show = $true
        if ($dash -and [W32]::IsIconic($dash.MainWindowHandle)) { Park-Dash }   # e.g. Win+D: never leave it minimised
        if ($dash -and $dash.MainWindowHandle -eq [W32]::GetForegroundWindow()) { $show = $false }
        if ($show) {
          $sc = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
          $x = $sc.Left + [int](($sc.Width - $script:pill.Width) / 2)
          if (-not $script:pill.Visible) { $script:pill.Location = New-Object System.Drawing.Point($x, $sc.Top); $script:pill.Show() }
          [W32]::SetWindowPos($script:pill.Handle, [IntPtr](-1), 0, 0, 0, 0, 0x13) | Out-Null   # keep it above everything
        } elseif ($script:pill.Visible) { $script:pill.Hide() }
      } catch { Log "pill: $($_.Exception.Message)" }
    })
    $pt.Start()
    # Watchdog: if the dashboard window drifts off the full desktop (Windows/Edge can restore the frame), re-apply.
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 3000
    $timer.Add_Tick({
      try { Register-MenuHotkey } catch {}
      $p = Get-Dash
      if ($p) { Hide-FromTaskbar $p.MainWindowHandle }
      if ($p -and -not [W32]::IsIconic($p.MainWindowHandle) -and -not (Is-Parked $p.MainWindowHandle)) {
        $v = [System.Windows.Forms.SystemInformation]::VirtualScreen
        $r = New-Object W32+RECT; [W32]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
        if ($r.L -ne $v.X -or $r.T -ne $v.Y -or ($r.R - $r.L) -ne $v.Width -or ($r.B - $r.T) -ne $v.Height) { Span-Dash | Out-Null }
      }
    })
    $timer.Start()
    # Controller Guide / PS button brings the dashboard back (edge-triggered).
    $script:guideHeld = $false
    $gt = New-Object System.Windows.Forms.Timer
    $gt.Interval = 120
    $gt.Add_Tick({
      $down = $false; try { $down = [XPad]::GuideDown() } catch {}
      if ($down -and -not $script:guideHeld) {
        $p = Get-Dash
        if ($p -and ([W32]::GetForegroundWindow() -eq $p.MainWindowHandle)) {
          # Dashboard already in front: open/close the Control Center inside it.
          try { $wr = [System.Net.WebRequest]::Create('http://127.0.0.1:4777/api/guide'); $wr.Method = 'POST'; $wr.ContentLength = 0; $wr.Timeout = 1500; $wr.GetResponse().Close() } catch {}
        } else { Show-Dash }
      }
      $script:guideHeld = $down
    })
    $gt.Start()
    [System.Windows.Forms.Application]::Run()
  }
}
