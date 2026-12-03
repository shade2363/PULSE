# Pulse Windows theme - makes Windows itself match the Pulse look (dark, blue accent, clean taskbar, Pulse wallpaper).
# Everything is per-user (HKCU) and fully reversible: the first apply saves the old values to theme-backup.json,
# and "restore" puts them back.
#
#   theme.ps1 -Action status                  show what would change / what is applied
#   theme.ps1 -Action apply [-DryRun]         apply the theme (DryRun only prints)
#   theme.ps1 -Action restore                 put everything back
#   theme.ps1 -Action preview -Out x.png      write the wallpaper image only
#   options: -Accent '#3D8BFF'  -NoWallpaper  -NoTaskbarTweaks
param(
  [ValidateSet('status', 'apply', 'restore', 'preview')][string]$Action = 'status',
  [string]$Accent = '#3D8BFF',
  [switch]$NoWallpaper,
  [switch]$NoTaskbarTweaks,
  [switch]$DryRun,
  [string]$Out
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$backupFile = Join-Path $here 'theme-backup.json'
$wallFile = Join-Path $here 'pulse-wallpaper.png'

Add-Type -AssemblyName System.Drawing
Add-Type -ErrorAction SilentlyContinue @'
using System; using System.Runtime.InteropServices;
public class ThemeNative {
  [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool SystemParametersInfo(int a, int b, string c, int d);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, string l, uint f, uint t, out IntPtr r);
}
'@

$P  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$D  = 'HKCU:\Software\Microsoft\Windows\DWM'
$AC = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
$EA = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$S  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
$DT = 'HKCU:\Control Panel\Desktop'

function Hex-ToAbgr([string]$hex) {
  $h = $hex.TrimStart('#'); if ($h.Length -ne 6) { throw "Bad accent colour '$hex' (use #RRGGBB)" }
  $r = [Convert]::ToInt32($h.Substring(0, 2), 16); $g = [Convert]::ToInt32($h.Substring(2, 2), 16); $b = [Convert]::ToInt32($h.Substring(4, 2), 16)
  return [BitConverter]::ToInt32([byte[]]@($r, $g, $b, 255), 0)
}
$abgr = Hex-ToAbgr $Accent

# path, name, value, label
$changes = @(
  , @($P, 'AppsUseLightTheme', 0, 'Apps use dark mode')
  , @($P, 'SystemUsesLightTheme', 0, 'Windows UI (taskbar, Start) uses dark mode')
  , @($P, 'EnableTransparency', 1, 'Transparency effects on')
  , @($P, 'ColorPrevalence', 0, 'No accent colour on taskbar/Start')
  , @($D, 'ColorPrevalence', 1, 'Accent colour on window title bars and borders')
  , @($D, 'AccentColor', $abgr, "Window accent = $Accent")
  , @($AC, 'AccentColorMenu', $abgr, "Accent colour = $Accent")
  , @($EA, 'HideFileExt', 0, 'Show file extensions')
)
if (-not $NoTaskbarTweaks) {
  $changes += , @($EA, 'ShowTaskViewButton', 0, 'Hide the Task View button')
  $changes += , @($EA, 'TaskbarDa', 0, 'Hide the Widgets button')
  $changes += , @($S, 'SearchboxTaskbarMode', 0, 'Hide the taskbar search box')
}

function To-I32($v) { $l = [int64]$v; if ($l -gt 2147483647) { $l -= 4294967296 }; [int]$l }
function Get-Val($path, $name) {
  try { $v = (Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction Stop).$name; return @{ exists = $true; value = $v } } catch { return @{ exists = $false; value = $null } }
}

function New-Wallpaper([string]$file) {
  $sc = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $w = [Math]::Max(1920, $sc.Width); $h = [Math]::Max(1080, $sc.Height)
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
  $rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
  $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(8, 12, 28)), ([System.Drawing.Color]::FromArgb(22, 38, 84)), 52.0
  $g.FillRectangle($bg, $rect)
  # soft accent glows
  foreach ($o in @(@(0.78, 0.22, 0.55, 70), @(0.18, 0.85, 0.50, 46))) {
    $r = [int]($h * $o[2]); $cx = [int]($w * $o[0]); $cy = [int]($h * $o[1])
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath; $path.AddEllipse($cx - $r, $cy - $r, $r * 2, $r * 2)
    $pg = New-Object System.Drawing.Drawing2D.PathGradientBrush $path
    $pg.CenterColor = [System.Drawing.Color]::FromArgb($o[3], 61, 139, 255); $pg.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 61, 139, 255))
    $g.FillEllipse($pg, $cx - $r, $cy - $r, $r * 2, $r * 2)
  }
  # faint diagonal ribbons
  for ($i = 0; $i -lt 4; $i++) {
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(14 + $i * 4, 140, 190, 255)), (2 + $i * 3)
    $y0 = $h * (0.25 + $i * 0.17)
    $g.DrawBezier($pen, 0, $y0, $w * 0.3, $y0 - $h * 0.25, $w * 0.62, $y0 + $h * 0.3, $w, $y0 - $h * 0.1)
  }
  $g.Dispose(); $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
Add-Type -AssemblyName System.Windows.Forms

function Broadcast-Change {
  $r = [IntPtr]::Zero
  [void][ThemeNative]::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 3000, [ref]$r)
  [void][ThemeNative]::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [IntPtr]::Zero, 'TraySettings', 2, 3000, [ref]$r)
}
function Set-Wall([string]$file) { [void][ThemeNative]::SystemParametersInfo(20, 0, $file, 3) }

switch ($Action) {
  'preview' {
    if (-not $Out) { throw 'preview needs -Out <file.png>' }
    New-Wallpaper $Out; "Wrote $Out"
  }
  'status' {
    $applied = Test-Path $backupFile
    "Theme applied by Pulse: $applied"
    foreach ($c in $changes) {
      $cur = Get-Val $c[0] $c[1]; $now = if ($cur.exists) { $cur.value } else { '(not set)' }
      $mark = if ($cur.exists -and (To-I32 $cur.value) -eq (To-I32 $c[2])) { 'ok ' } else { '-> ' }
      '{0}{1,-52} now: {2}' -f $mark, $c[3], $now
    }
    $wp = (Get-Val $DT 'Wallpaper').value
    "   Wallpaper now: $wp"
  }
  'apply' {
    if ($DryRun) {
      'DRY RUN - nothing will be changed. Would set:'
      foreach ($c in $changes) { $cur = Get-Val $c[0] $c[1]; '  {0,-52} {1} -> {2}' -f $c[3], $(if ($cur.exists) { $cur.value } else { '(not set)' }), $c[2] }
      if (-not $NoWallpaper) { "  Wallpaper -> $wallFile (generated)" }
      return
    }
    if (-not (Test-Path $backupFile)) {
      $bk = @{ values = @(); wallpaper = ((Get-Val $DT 'Wallpaper').value) }
      foreach ($c in $changes) { $cur = Get-Val $c[0] $c[1]; $bk.values += @{ path = $c[0]; name = $c[1]; exists = $cur.exists; value = $cur.value } }
      $bk | ConvertTo-Json -Depth 5 | Set-Content -Path $backupFile -Encoding UTF8
      "Saved your current settings to $backupFile"
    }
    foreach ($c in $changes) {
      if (-not (Test-Path -LiteralPath $c[0])) { New-Item -Path $c[0] -Force | Out-Null }
      try { Set-ItemProperty -LiteralPath $c[0] -Name $c[1] -Value $c[2] -Type DWord -ErrorAction Stop } catch { "Skipped (Windows blocks it): $($c[3])" }
    }
    if (-not $NoWallpaper) { New-Wallpaper $wallFile; Set-Wall $wallFile }
    Broadcast-Change
    'Theme applied. Taskbar button changes may need Explorer to restart (or a sign-out) to show. Run -Action restore to undo.'
  }
  'restore' {
    if (-not (Test-Path $backupFile)) { 'Nothing to restore (no theme-backup.json).'; return }
    $bk = Get-Content $backupFile -Raw | ConvertFrom-Json
    foreach ($v in $bk.values) {
      if ($v.exists) { if (-not (Test-Path -LiteralPath $v.path)) { New-Item -Path $v.path -Force | Out-Null }; Set-ItemProperty -LiteralPath $v.path -Name $v.name -Value (To-I32 $v.value) -Type DWord }
      else { Remove-ItemProperty -LiteralPath $v.path -Name $v.name -ErrorAction SilentlyContinue }
    }
    if ($bk.wallpaper -and (Test-Path -LiteralPath $bk.wallpaper)) { Set-Wall $bk.wallpaper }
    Broadcast-Change
    Remove-Item $backupFile -Force
    'Your previous Windows theme settings are back.'
  }
}
