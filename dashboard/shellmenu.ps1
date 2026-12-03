# Pulse shell switcher: a small menu (opened by your hotkey) that turns each part of the shell on or off.
#   Main shell   the Pulse dashboard
#   Taskbar      the Mac-style dock (hides the Windows taskbar while on; off = Windows taskbar back)
#   Explorer     use the Pulse file manager (filemanager.ps1) instead of Windows Explorer from the dock and the dashboard
# Also lets you choose the hotkey that opens this menu (checked against what is already taken).
param([string]$Snapshot = '')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
. (Join-Path $PSScriptRoot 'shellstate.ps1')

if (-not ('MenuNative' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class MenuNative {
  [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@
}

if (-not $Snapshot) {
  $created = $false; $mtx = New-Object System.Threading.Mutex($true, 'Pulse.ShellMenu', [ref]$created)
  if (-not $created) { return }
}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PulseShellMenu" WindowStyle="None" AllowsTransparency="True" Background="Transparent" Topmost="True" ShowInTaskbar="False"
        ResizeMode="NoResize" SizeToContent="Height" Width="560" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI Variable Display, Segoe UI">
  <Border Margin="24" CornerRadius="26" Background="#F2141B2E" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="28,24,28,20">
    <Border.Effect><DropShadowEffect BlurRadius="34" ShadowDepth="8" Opacity="0.6" Color="#000000"/></Border.Effect>
    <StackPanel>
      <TextBlock Text="Pulse Shell" Foreground="White" FontSize="26" FontWeight="SemiBold"/>
      <TextBlock Text="Turn each part on or off. Off puts the normal Windows piece back." Foreground="#99FFFFFF" FontSize="13.5" Margin="0,4,0,16"/>
      <StackPanel x:Name="Rows"/>
      <Border Height="1" Background="#26FFFFFF" Margin="0,10,0,12"/>
      <Grid>
        <StackPanel>
          <TextBlock Text="Menu hotkey" Foreground="White" FontSize="15" FontWeight="SemiBold"/>
          <TextBlock x:Name="HkNote" Text="" Foreground="#99FFFFFF" FontSize="12.5" Margin="0,2,0,0"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
          <Border x:Name="HkBox" CornerRadius="10" Background="#26FFFFFF" Padding="14,7"><TextBlock x:Name="HkText" Foreground="White" FontSize="14" FontWeight="SemiBold"/></Border>
          <Border x:Name="HkBtn" CornerRadius="10" Background="#FFFFFFFF" Padding="14,7" Margin="10,0,0,0" Cursor="Hand"><TextBlock x:Name="HkBtnText" Text="Change" Foreground="#08142E" FontSize="14" FontWeight="SemiBold"/></Border>
        </StackPanel>
      </Grid>
      <TextBlock Text="1 / 2 / 3 toggle  -  Esc closes" Foreground="#66FFFFFF" FontSize="12" Margin="0,16,0,0" HorizontalAlignment="Center"/>
    </StackPanel>
  </Border>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Parse($xaml)
$rows = $win.FindName('Rows'); $hkText = $win.FindName('HkText'); $hkNote = $win.FindName('HkNote'); $hkBtn = $win.FindName('HkBtn'); $hkBtnText = $win.FindName('HkBtnText'); $hkBox = $win.FindName('HkBox')

function Brush($hex) { New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($hex)) }

$parts = @(
  @{ key = 'main';     name = 'Main shell';    sub = 'The Pulse dashboard' },
  @{ key = 'taskbar';  name = 'Taskbar';       sub = 'Mac-style dock. Replaces the Windows taskbar while on' },
  @{ key = 'explorer'; name = 'File Explorer'; sub = 'Pulse Files (Finder-style) for the dock and dashboard Files tile' }
)
$script:state = @{
  main = (Test-DashboardRunning); taskbar = (Test-DockRunning); explorer = [bool](Get-ShellCfg).explorer
}
$script:ui = @{}

function Draw-Row($p) {
  $ui = $script:ui[$p.key]; $on = $script:state[$p.key]
  $ui.track.Background = Brush $(if ($on) { '#FF34C759' } else { '#59FFFFFF' })
  $ui.knob.HorizontalAlignment = $(if ($on) { 'Right' } else { 'Left' })
  $ui.status.Text = $(if ($on) { 'On' } else { 'Off' })
}
function Toggle($p) {
  $new = -not $script:state[$p.key]
  $win.Cursor = [System.Windows.Input.Cursors]::Wait
  try { Set-ShellPart $p.key $new; $script:state[$p.key] = $new } catch {}
  $win.Cursor = $null
  Draw-Row $p
}
$i = 1
foreach ($p in $parts) {
  $g = New-Object System.Windows.Controls.Grid; $g.Margin = New-Object System.Windows.Thickness(0, 6, 0, 6); $g.Cursor = [System.Windows.Input.Cursors]::Hand; $g.Background = Brush '#01000000'
  $left = New-Object System.Windows.Controls.StackPanel
  $t1 = New-Object System.Windows.Controls.TextBlock; $t1.Text = "$i  $($p.name)"; $t1.Foreground = Brush '#FFFFFFFF'; $t1.FontSize = 17; $t1.FontWeight = 'SemiBold'
  $t2 = New-Object System.Windows.Controls.TextBlock; $t2.Text = $p.sub; $t2.Foreground = Brush '#99FFFFFF'; $t2.FontSize = 12.5; $t2.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
  [void]$left.Children.Add($t1); [void]$left.Children.Add($t2)
  $right = New-Object System.Windows.Controls.StackPanel; $right.Orientation = 'Horizontal'; $right.HorizontalAlignment = 'Right'; $right.VerticalAlignment = 'Center'
  $st = New-Object System.Windows.Controls.TextBlock; $st.Foreground = Brush '#B3FFFFFF'; $st.FontSize = 13; $st.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0); $st.VerticalAlignment = 'Center'
  $track = New-Object System.Windows.Controls.Border; $track.Width = 54; $track.Height = 30; $track.CornerRadius = New-Object System.Windows.CornerRadius(15)
  $knob = New-Object System.Windows.Shapes.Ellipse; $knob.Width = 24; $knob.Height = 24; $knob.Fill = Brush '#FFFFFFFF'; $knob.Margin = New-Object System.Windows.Thickness(3)
  $track.Child = $knob
  [void]$right.Children.Add($st); [void]$right.Children.Add($track)
  [void]$g.Children.Add($left); [void]$g.Children.Add($right)
  $script:ui[$p.key] = @{ track = $track; knob = $knob; status = $st }
  $pp = $p; $g.Add_MouseLeftButtonUp({ Toggle $pp }.GetNewClosure())
  [void]$rows.Children.Add($g); Draw-Row $p; $i++
}

# ---- hotkey chooser ----
$script:capturing = $false
$cfg0 = Get-ShellCfg
$hkText.Text = $cfg0.hotkey.text; $hkNote.Text = 'Pick any combo that is free on this PC'
function Key-Name($key) {
  $s = $key.ToString()
  if ($s -match '^D(\d)$') { return $Matches[1] }
  if ($s -match '^NumPad(\d)$') { return "Num$($Matches[1])" }
  return $s
}
$hkBtn.Add_MouseLeftButtonUp({
  if ($script:capturing) { $script:capturing = $false; $hkBtnText.Text = 'Change'; $hkBox.Background = Brush '#26FFFFFF'; $hkText.Text = (Get-ShellCfg).hotkey.text; $hkNote.Text = 'Pick any combo that is free on this PC'; return }
  $script:capturing = $true; $hkBtnText.Text = 'Cancel'; $hkText.Text = 'Press new keys...'; $hkBox.Background = Brush '#553B82F6'; $hkNote.Text = 'Hold Ctrl, Alt, Shift or Win and press a key'
})
$win.Add_PreviewKeyDown({
  param($s, $e)
  $k = if ($e.Key -eq 'System') { $e.SystemKey } else { $e.Key }
  if (-not $script:capturing) {
    if ($k -eq 'Escape') { $win.Close(); $e.Handled = $true }
    elseif ($k -eq 'D1' -or $k -eq 'NumPad1') { Toggle $parts[0]; $e.Handled = $true }
    elseif ($k -eq 'D2' -or $k -eq 'NumPad2') { Toggle $parts[1]; $e.Handled = $true }
    elseif ($k -eq 'D3' -or $k -eq 'NumPad3') { Toggle $parts[2]; $e.Handled = $true }
    return
  }
  $e.Handled = $true
  if ($k -eq 'Escape') { $script:capturing = $false; $hkBtnText.Text = 'Change'; $hkBox.Background = Brush '#26FFFFFF'; $hkText.Text = (Get-ShellCfg).hotkey.text; return }
  if ($k -in 'LeftCtrl', 'RightCtrl', 'LeftAlt', 'RightAlt', 'LeftShift', 'RightShift', 'LWin', 'RWin', 'System', 'None') { return }
  $m = [System.Windows.Input.Keyboard]::Modifiers; $mods = 0; $parts2 = @()
  if ($m -band [System.Windows.Input.ModifierKeys]::Control) { $mods += 2; $parts2 += 'Ctrl' }
  if ($m -band [System.Windows.Input.ModifierKeys]::Alt)     { $mods += 1; $parts2 += 'Alt' }
  if ($m -band [System.Windows.Input.ModifierKeys]::Shift)   { $mods += 4; $parts2 += 'Shift' }
  if ($m -band [System.Windows.Input.ModifierKeys]::Windows) { $mods += 8; $parts2 += 'Win' }
  if ($mods -eq 0) { $hkNote.Text = 'Include Ctrl, Alt, Shift or Win so normal typing is not hijacked'; return }
  $vk = [System.Windows.Input.KeyInterop]::VirtualKeyFromKey($k)
  $text = ($parts2 + (Key-Name $k)) -join '+'
  $cur = (Get-ShellCfg).hotkey
  $same = ($cur.mods -eq $mods -and $cur.vk -eq $vk)
  $free = $same
  if (-not $same) {
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $free = [MenuNative]::RegisterHotKey($h, 99, [uint32]$mods, [uint32]$vk)
    if ($free) { [MenuNative]::UnregisterHotKey($h, 99) | Out-Null }
  }
  if (-not $free) { $hkNote.Text = "$text is already used by Windows or another app. Try another."; $hkText.Text = 'Press new keys...'; return }
  $c = Get-ShellCfg; $c.hotkey = @{ mods = $mods; vk = [int]$vk; text = $text }; Save-ShellCfg $c
  $script:capturing = $false; $hkBtnText.Text = 'Change'; $hkBox.Background = Brush '#26FFFFFF'; $hkText.Text = $text
  $hkNote.Text = 'Saved. Takes effect within a few seconds.'
})
$win.Add_Deactivated({ if (-not $script:capturing -and -not $Snapshot) { $win.Close() } })
$win.Add_ContentRendered({ $win.Activate() | Out-Null })

if ($Snapshot) {
  $win.Add_ContentRendered({
    $script:st = New-Object System.Windows.Threading.DispatcherTimer; $script:st.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:st.Add_Tick({
      $script:st.Stop()
      $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
      $rtb.Render($win.Content)
      $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
      $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $win.Close()
    }); $script:st.Start()
  })
}
[void]$win.ShowDialog()
