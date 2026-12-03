# Pulse Dock: a Mac-style dock (frosted glass, icons that grow under the pointer, dots under running apps).
# Original design and code. Pinned apps live in dock.json next to this file.
#   dock.ps1                 run the dock
#   dock.ps1 -Snapshot a.png render the dock to a PNG (for checking the look) and exit
param([string]$Snapshot = '')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Drawing, System.Windows.Forms

Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public class WinInfo { public long H; public uint Pid; public string Title; }
public static class DockNative {
  delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EP cb, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet=CharSet.Auto)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int s);
  [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr h);

  public static string ClassOf(IntPtr h) { var s = new StringBuilder(128); GetClassName(h, s, 128); return s.ToString(); }
  [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
  // true for real fullscreen apps (games, F11 video, presentations); false for ordinary maximised windows
  public static bool FullScreenApp() { int s; if (SHQueryUserNotificationState(out s) != 0) return false; return s == 2 || s == 3 || s == 4; }

  // Taskbar-style list of real application windows.
  public static List<WinInfo> Windows() {
    var res = new List<WinInfo>();
    EnumWindows((h, l) => {
      if (!IsWindowVisible(h)) return true;
      if (GetWindow(h, 4) != IntPtr.Zero) return true;                       // owned window
      int ex = GetWindowLong(h, -20);
      if ((ex & 0x80) != 0 && (ex & 0x40000) == 0) return true;              // tool window
      int cloaked; DwmGetWindowAttribute(h, 14, out cloaked, 4); if (cloaked != 0) return true;
      var t = new StringBuilder(256); GetWindowText(h, t, 256); if (t.Length == 0) return true;
      string c = ClassOf(h); if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd") return true;
      uint pid; GetWindowThreadProcessId(h, out pid);
      res.Add(new WinInfo { H = h.ToInt64(), Pid = pid, Title = t.ToString() });
      return true;
    }, IntPtr.Zero);
    return res;
  }

  // Crisp large icon (up to 256px) straight from an exe/dll/ico.
  [DllImport("user32.dll", CharSet=CharSet.Unicode)]
  static extern uint PrivateExtractIcons(string file, int index, int cx, int cy, IntPtr[] phicon, uint[] piconid, uint n, uint flags);
  [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
  public static IntPtr IconHandle(string path, int size) {
    IntPtr[] ic = new IntPtr[1]; uint[] id = new uint[1];
    uint n = PrivateExtractIcons(path, 0, size, size, ic, id, 1, 0);
    return (n >= 1 && n != 0xFFFFFFFF) ? ic[0] : IntPtr.Zero;
  }
}
'@

$W = [System.Windows.Media.Brushes]
. (Join-Path $PSScriptRoot 'shellstate.ps1')
$cfgPath = Join-Path $PSScriptRoot 'dock.json'
$self = $PSScriptRoot

# ---------- pins ----------
function First-Existing($list) { foreach ($p in $list) { if ($p -and (Test-Path $p)) { return $p } } return $null }
function Default-Pins {
  $la = $env:LOCALAPPDATA
  $pins = @()
  $pins += @{ id = 'files'; name = 'Files'; path = "$env:windir\explorer.exe"; launch = 'explorer.exe'; match = 'explorer' }
  $edge = First-Existing @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
  if ($edge) { $pins += @{ id = 'browser'; name = 'Browser'; path = $edge; launch = $edge; match = 'msedge' } }
  $pins += @{ id = 'terminal'; name = 'Terminal'; glyph = '>_'; color = '#3a3f52'; launch = 'wt.exe'; match = 'windowsterminal' }
  $ss = First-Existing @("$env:windir\ImmersiveControlPanel\SystemSettings.exe")
  $pins += @{ id = 'settings'; name = 'Settings'; path = $ss; glyph = 'S'; color = '#5b6478'; launch = 'ms-settings:' }
  foreach ($d in @('Discord', 'DiscordPTB', 'DiscordCanary')) {
    $upd = Join-Path (Join-Path $la $d) 'Update.exe'
    if (Test-Path $upd) {
      $exe = Get-ChildItem (Join-Path $la $d) -Filter "$d.exe" -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
      $pins += @{ id = 'discord'; name = $d; path = $(if ($exe) { $exe.FullName } else { $null }); glyph = 'D'; color = '#5865F2'; launch = $upd; args = @('--processStart', "$d.exe"); match = $d.ToLower() }
      break
    }
  }
  $steam = First-Existing @("${env:ProgramFiles(x86)}\Steam\steam.exe")
  if ($steam) { $pins += @{ id = 'steam'; name = 'Steam'; path = $steam; launch = $steam; match = 'steam' } }
  return $pins
}
function Load-Pins {
  if (Test-Path $cfgPath) { try { $j = Get-Content $cfgPath -Raw | ConvertFrom-Json; if ($j.pins) { return @($j.pins | Where-Object { $_.special -ne 'dashboard' } | ForEach-Object { $h = @{}; $_.PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value }; $h }) } } catch {} }
  $d = Default-Pins; Save-Pins $d; return $d
}
function Save-Pins($pins) { try { @{ pins = $pins } | ConvertTo-Json -Depth 5 | Set-Content $cfgPath -Encoding UTF8 } catch {} }
$script:pins = @(Load-Pins)

# ---------- icons ----------
$script:iconCache = @{}
function Make-Glyph($text, $color) {
  $dv = New-Object System.Windows.Media.DrawingVisual
  $dc = $dv.RenderOpen()
  $c = [System.Windows.Media.ColorConverter]::ConvertFromString($(if ($color) { $color } else { '#4a5578' }))
  $dark = [System.Windows.Media.Color]::FromRgb(18, 22, 38)
  $b = New-Object System.Windows.Media.LinearGradientBrush($c, $dark, 90)
  $dc.DrawRoundedRectangle($b, $null, (New-Object System.Windows.Rect(10, 10, 236, 236)), 58, 58)
  $ft = New-Object System.Windows.Media.FormattedText($text, [Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, (New-Object System.Windows.Media.Typeface('Segoe UI Semibold')), $(if ($text.Length -gt 1) { 96 } else { 128 }), $W::White)
  $px = (256 - $ft.Width) / 2; $py = (256 - $ft.Height) / 2; $dc.DrawText($ft, (New-Object System.Windows.Point -ArgumentList $px, $py))
  $dc.Close()
  $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(256, 256, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
  $rtb.Render($dv); $rtb.Freeze(); return $rtb
}
function Get-Icon($path, $glyph, $color) {
  $key = "$path|$glyph|$color"
  if ($script:iconCache.ContainsKey($key)) { return $script:iconCache[$key] }
  $src = $null
  if ($path -and (Test-Path $path)) {
    try {
      $hb = [DockNative]::IconHandle($path, 256)
      if ($hb -ne [IntPtr]::Zero) {
        $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($hb, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        [DockNative]::DestroyIcon($hb) | Out-Null; $src.Freeze()
      }
    } catch { $src = $null }
  }
  if (-not $src) { $src = Make-Glyph $(if ($glyph) { $glyph } else { '?' }) $color }
  $script:iconCache[$key] = $src; return $src
}

# ---------- running windows ----------
$skipProc = @('textinputhost', 'searchhost', 'shellexperiencehost', 'startmenuexperiencehost', 'lockapp', 'systemsettingsbroker', 'widgets')
function Get-Running {
  $res = [ordered]@{}; $script:dashHwnd = [IntPtr]::Zero
  foreach ($w in [DockNative]::Windows()) {
    if ($w.Title -eq 'PulseDock') { continue }
    $p = Get-Process -Id $w.Pid -ErrorAction SilentlyContinue; if (-not $p) { continue }
    $n = $p.ProcessName.ToLower()
    if ($skipProc -contains $n) { continue }
    if ($n -eq 'msedge' -and $w.Title -like 'Pulse*') { continue }          # the dashboard window: shown as the Pulse Dashboard pin
    if ($n -eq 'applicationframehost') { $key = "uwp:$($w.H)"; $path = $null; $name = $w.Title }
    else { $key = $n; $path = $(try { $p.Path } catch { $null }); $name = $p.ProcessName }
    if (-not $res.Contains($key)) { $res[$key] = [pscustomobject]@{ key = $key; name = $name; path = $path; hwnds = New-Object System.Collections.ArrayList; title = $w.Title } }
    [void]$res[$key].hwnds.Add([IntPtr]$w.H)
  }
  $d = Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($d) { $script:dashHwnd = [IntPtr]$d.MainWindowHandle }
  return $res
}

# ---------- window ----------
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PulseDock" WindowStyle="None" AllowsTransparency="True" Background="Transparent" Topmost="True" ShowInTaskbar="False"
        ResizeMode="NoResize" ShowActivated="False" Height="190" Width="1400" SnapsToDevicePixels="False">
  <Grid x:Name="Root" VerticalAlignment="Bottom" HorizontalAlignment="Stretch" Height="190" Background="Transparent">
    <Border x:Name="Glass" HorizontalAlignment="Center" VerticalAlignment="Bottom" Height="76" Width="200" Margin="0,0,0,10" CornerRadius="24"
            BorderThickness="1" BorderBrush="#66FFFFFF" Background="#8C1C2236">
      <Border.Effect><DropShadowEffect BlurRadius="28" ShadowDepth="6" Opacity="0.5" Color="#000000"/></Border.Effect>
    </Border>
    <Border x:Name="Sheen" HorizontalAlignment="Center" VerticalAlignment="Bottom" Height="38" Width="200" Margin="0,0,0,48" CornerRadius="24,24,0,0" IsHitTestVisible="False" Opacity="0.55">
      <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#30FFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="1"/></LinearGradientBrush></Border.Background>
    </Border>
    <StackPanel x:Name="Items" Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,19"/>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Parse($xaml)
$items = $win.FindName('Items'); $glass = $win.FindName('Glass'); $sheen = $win.FindName('Sheen'); $root = $win.FindName('Root')

$BASE = 52.0; $MAXS = 1.75; $script:cells = @(); $script:model = @(); $script:sig = ''; $script:mx = $null

function Place-Window {
  $wa = [System.Windows.SystemParameters]::WorkArea
  $win.Width = [Math]::Min($wa.Width, 1500); $win.Left = $wa.Left + ($wa.Width - $win.Width) / 2
  $win.Top = $wa.Bottom - $win.Height
}

function Activate-Hwnd([IntPtr]$h) {
  if ([DockNative]::IsIconic($h)) { [DockNative]::ShowWindow($h, 9) | Out-Null }
  [DockNative]::SetForegroundWindow($h) | Out-Null
}
function Launch-Pin($pin) {
  try {
    if ($pin.special -eq 'dashboard') {
      $ps = Join-Path $self 'winctl.ps1'
      if (Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' }) { Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $ps, 'show' -WindowStyle Hidden }
      else { Start-Process (Join-Path $self 'start-dashboard.cmd') -WindowStyle Hidden }
      return
    }
    if ($pin.id -eq 'files' -and (Get-ShellCfg).explorer) {
      Start-Process powershell -ArgumentList '-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', (Join-Path $self 'filemanager.ps1') -WindowStyle Hidden
      return
    }
    if ($pin.args) { Start-Process -FilePath $pin.launch -ArgumentList @($pin.args) } else { Start-Process -FilePath $pin.launch }
  } catch {}
}
function Bounce($img) {
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -26, [TimeSpan]::FromMilliseconds(260))
  $a.AutoReverse = $true; $a.RepeatBehavior = New-Object System.Windows.Media.Animation.RepeatBehavior(3)
  $a.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
  $img.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
}

function Build-Model($running) {
  $model = @(); $usedKeys = @{}
  foreach ($pin in $script:pins) {
    $run = $null
    if ($pin.match -and $running.Contains($pin.match)) { $run = $running[$pin.match]; $usedKeys[$pin.match] = $true }
    elseif ($pin.special -eq 'dashboard' -and $script:dashHwnd -ne [IntPtr]::Zero) { $run = [pscustomobject]@{ key = 'pulse-dashboard'; name = 'Pulse Dashboard'; path = $null; hwnds = (New-Object System.Collections.ArrayList) }; [void]$run.hwnds.Add($script:dashHwnd) }
    $model += [pscustomobject]@{ type = 'app'; pinned = $true; pin = $pin; run = $run; name = $pin.name; path = $pin.path; glyph = $pin.glyph; color = $pin.color }
  }
  $others = @($running.Values | Where-Object { -not $usedKeys.ContainsKey($_.key) })
  if ($others.Count -gt 0) { $model += [pscustomobject]@{ type = 'sep' } }
  foreach ($r in $others) {
    $g = if ($r.name) { ($r.name.Substring(0, 1)).ToUpper() } else { '?' }
    $model += [pscustomobject]@{ type = 'app'; pinned = $false; pin = $null; run = $r; name = $r.name; path = $r.path; glyph = $g; color = '#4a5578' }
  }
  return $model
}

function Build-Items {
  $items.Children.Clear(); $script:cells = @()
  foreach ($m in $script:model) {
    if ($m.type -eq 'sep') {
      $r = New-Object System.Windows.Shapes.Rectangle; $r.Width = 1.5; $r.Height = $BASE * 0.78; $r.Fill = [System.Windows.Media.Brushes]::White; $r.Opacity = 0.28
      $r.Margin = New-Object System.Windows.Thickness(7, 0, 7, 9); $r.VerticalAlignment = 'Bottom'; [void]$items.Children.Add($r); continue
    }
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.VerticalAlignment = 'Bottom'; $sp.Background = [System.Windows.Media.Brushes]::Transparent
    $img = New-Object System.Windows.Controls.Image
    $img.Source = Get-Icon $m.path $m.glyph $m.color
    $img.Width = $BASE; $img.Height = $BASE; $img.Margin = New-Object System.Windows.Thickness(5, 0, 5, 0)
    $img.RenderTransform = New-Object System.Windows.Media.TranslateTransform
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($img, 'Fant')
    $dot = New-Object System.Windows.Shapes.Ellipse; $dot.Width = 4.5; $dot.Height = 4.5; $dot.Fill = [System.Windows.Media.Brushes]::White
    $dot.Opacity = $(if ($m.run) { 0.9 } else { 0 }); $dot.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0); $dot.HorizontalAlignment = 'Center'
    [void]$sp.Children.Add($img); [void]$sp.Children.Add($dot)
    $tt = New-Object System.Windows.Controls.ToolTip; $tt.Content = $m.name; $tt.Placement = 'Top'; $tt.VerticalOffset = -6
    $tt.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromArgb(235, 28, 32, 48)); $tt.Foreground = $W::White
    $tt.BorderBrush = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromArgb(90, 255, 255, 255)); $tt.Padding = New-Object System.Windows.Thickness(10, 4, 10, 4)
    [System.Windows.Controls.ToolTipService]::SetInitialShowDelay($sp, 150); $sp.ToolTip = $tt
    $cell = [pscustomobject]@{ sp = $sp; img = $img; model = $m; cur = 1.0; target = 1.0 }
    $sp.Tag = $cell
    $sp.Add_MouseLeftButtonUp({
      param($s, $e); $c = $s.Tag; $m = $c.model
      if ($m.pin -and $m.pin.special -eq 'dashboard') { Launch-Pin $m.pin }
      elseif ($m.run) {
        $h = $m.run.hwnds[0]
        if ($m.run.hwnds.Count -eq 1 -and [DockNative]::GetForegroundWindow() -eq $h -and -not [DockNative]::IsIconic($h)) { [DockNative]::ShowWindow($h, 6) | Out-Null }
        else { Activate-Hwnd $h }
      } elseif ($m.pin) { Bounce $c.img; Launch-Pin $m.pin }
    })
    $sp.Add_MouseRightButtonUp({
      param($s, $e); $c = $s.Tag; $m = $c.model
      $menu = New-Object System.Windows.Controls.ContextMenu
      $add = { param($text, $fn) $mi = New-Object System.Windows.Controls.MenuItem; $mi.Header = $text; $mi.Add_Click($fn); [void]$menu.Items.Add($mi) }
      $mm = $m
      if ($mm.pin) { & $add 'Open' { Launch-Pin $mm.pin }.GetNewClosure() }
      if ($mm.run) { & $add 'Close' { foreach ($h in $mm.run.hwnds) { [DockNative]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null } }.GetNewClosure() }
      [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
      if ($mm.pinned) { & $add 'Remove from Dock' { $script:pins = @($script:pins | Where-Object { $_ -ne $mm.pin }); Save-Pins $script:pins; $script:sig = '' }.GetNewClosure() }
      elseif ($mm.path) { & $add 'Keep in Dock' { $script:pins = @($script:pins) + @{ id = [guid]::NewGuid().ToString('N'); name = $mm.name; path = $mm.path; launch = $mm.path; match = $mm.run.key }; Save-Pins $script:pins; $script:sig = '' }.GetNewClosure() }
      & $add 'Quit Dock' { $c2 = Get-ShellCfg; $c2.taskbar = $false; Save-ShellCfg $c2; $win.Close() }
      $menu.IsOpen = $true; $e.Handled = $true
    })
    [void]$items.Children.Add($sp); $script:cells += $cell
  }
  $items.UpdateLayout()
}

function Refresh-Dock {
  $running = Get-Running
  $script:model = Build-Model $running
  $sig = ($script:model | ForEach-Object { if ($_.type -eq 'sep') { '|' } else { "$($_.name):$([bool]$_.run)" } }) -join ','
  if ($sig -ne $script:sig) { $script:sig = $sig; Build-Items }
  else {
    # same layout: just refresh the run info (window handles) on existing cells
    $i = 0; foreach ($m in $script:model) { if ($m.type -eq 'app') { $script:cells[$i].model = $m; $i++ } }
  }
}

function Update-Glass {
  $w = [Math]::Max(120, $items.ActualWidth + 30)
  $glass.Width = $w; $sheen.Width = $w
}

# magnification (macOS-style gaussian falloff around the pointer)
$animTimer = New-Object System.Windows.Threading.DispatcherTimer; $animTimer.Interval = [TimeSpan]::FromMilliseconds(16)
$animTimer.Add_Tick({
  $busy = $false
  $n = $script:cells.Count
  if ($n -gt 0 -and $null -ne $script:mx) {
    $cw = $BASE + 10; $total = $n * $cw; $left = ($win.ActualWidth - $total) / 2
    for ($i = 0; $i -lt $n; $i++) {
      $cx = $left + $i * $cw + $cw / 2; $d = [Math]::Abs($script:mx - $cx)
      $script:cells[$i].target = 1 + ($MAXS - 1) * [Math]::Exp(-($d * $d) / (2 * 62 * 62))
    }
  } else { foreach ($c in $script:cells) { $c.target = 1.0 } }
  foreach ($c in $script:cells) {
    $diff = $c.target - $c.cur
    if ([Math]::Abs($diff) -gt 0.004) { $c.cur += $diff * 0.32; $busy = $true } else { $c.cur = $c.target }
    $sz = $BASE * $c.cur; $c.img.Width = $sz; $c.img.Height = $sz
  }
  Update-Glass
  if (-not $busy -and $null -eq $script:mx) { $animTimer.Stop() }
})
$win.Add_MouseMove({ param($s, $e); $script:mx = $e.GetPosition($win).X; if (-not $animTimer.IsEnabled) { $animTimer.Start() } })
$win.Add_MouseLeave({ $script:mx = $null; if (-not $animTimer.IsEnabled) { $animTimer.Start() } })

# keep the dock out of the way: hidden while the dashboard or a fullscreen window is in front
$script:selfHwnd = [IntPtr]::Zero
$visTimer = New-Object System.Windows.Threading.DispatcherTimer; $visTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$visTimer.Add_Tick({
  try {
    $fg = [DockNative]::GetForegroundWindow(); $hide = $false
    if ($fg -ne [IntPtr]::Zero -and $fg -ne $script:selfHwnd) {
      $dash = Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Pulse*' } | Select-Object -First 1
      if ($dash -and $dash.MainWindowHandle -eq $fg) { $hide = $true }
      else {
        if ([DockNative]::FullScreenApp()) { $hide = $true }
      }
    }
    if (-not $Snapshot) { [TrayNative]::ShowTrays($false) }
    if ($hide -and $win.Visibility -eq 'Visible') { $win.Visibility = 'Hidden' }
    elseif (-not $hide -and $win.Visibility -ne 'Visible') { $win.Visibility = 'Visible'; Place-Window }
  } catch {}
})

$refTimer = New-Object System.Windows.Threading.DispatcherTimer; $refTimer.Interval = [TimeSpan]::FromMilliseconds(2000)
$refTimer.Add_Tick({ if ($null -eq $script:mx) { try { Refresh-Dock; Update-Glass } catch {} } })

$win.Add_SourceInitialized({
  $script:selfHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
})
$win.Add_Closed({ if (-not $Snapshot) { Restore-NativeTaskbar } })
$win.Add_Loaded({
  if (-not $Snapshot) { Hide-NativeTaskbar }
  Place-Window; Refresh-Dock; $items.UpdateLayout(); Update-Glass
  $win.Add_SizeChanged({ Place-Window })
  $items.Add_SizeChanged({ Update-Glass })
  $refTimer.Start(); $visTimer.Start()
  if ($Snapshot) {
    $script:t = New-Object System.Windows.Threading.DispatcherTimer; $script:t.Interval = [TimeSpan]::FromMilliseconds(900)
    $script:t.Add_Tick({
      $script:t.Stop()
      $script:mx = ($win.ActualWidth / 2) + 40; $animTimer.Start()
      $script:t2 = New-Object System.Windows.Threading.DispatcherTimer; $script:t2.Interval = [TimeSpan]::FromMilliseconds(900)
      $script:t2.Add_Tick({
        $script:t2.Stop()
        $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($root)
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $win.Close()
      }); $script:t2.Start()
    }); $script:t.Start()
  }
})

if (-not $Snapshot) {
  $created = $false; $mtx = New-Object System.Threading.Mutex($true, 'Pulse.Dock', [ref]$created)
  if (-not $created) { return }
}
$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnMainWindowClose'
[void]$app.Run($win)
