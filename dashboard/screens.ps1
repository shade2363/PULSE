# Prints the monitor layout as JSON (physical pixels). DPI aware so numbers are real pixels.
Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System.Runtime.InteropServices;
public class Dpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
'@
[Dpi]::SetProcessDPIAware() | Out-Null
$v = [System.Windows.Forms.SystemInformation]::VirtualScreen
$s = [System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
  @{ x = $_.Bounds.X; y = $_.Bounds.Y; w = $_.Bounds.Width; h = $_.Bounds.Height; primary = $_.Primary }
}
@{ virtual = @{ x = $v.X; y = $v.Y; w = $v.Width; h = $v.Height }; screens = @($s) } | ConvertTo-Json -Depth 4 -Compress
