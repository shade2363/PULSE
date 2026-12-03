# Controller bridge: reads the Xbox-style (XInput) controllers directly from Windows and prints one JSON line
# whenever something changes. The dashboard server relays these lines to the page, so controllers work even when
# the browser window has not been given a button press yet. Started and stopped by server.js.
param([int]$Parent = 0)
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public class XPH {
  [StructLayout(LayoutKind.Sequential)] public struct GP { public ushort Buttons; public byte LT, RT; public short LX, LY, RX, RY; }
  [StructLayout(LayoutKind.Sequential)] public struct ST { public uint Packet; public GP Gamepad; }
  [DllImport("xinput1_4.dll", EntryPoint = "#100")] static extern int GetStateEx(int i, ref ST s);
  static bool[] conn = new bool[4]; static long nextScan = 0;
  static int Dz(int v) { return Math.Abs(v) < 6500 ? 0 : v; }
  public static string Snapshot() {
    long now = DateTime.UtcNow.Ticks; bool scan = now >= nextScan; if (scan) nextScan = now + 10000000L;   // look for new pads once a second
    var sb = new StringBuilder("{\"pads\":["); bool first = true;
    for (int i = 0; i < 4; i++) {
      if (!conn[i] && !scan) continue;
      ST s = new ST(); int r;
      try { r = GetStateEx(i, ref s); } catch { return "{\"pads\":[]}"; }
      conn[i] = (r == 0); if (r != 0) continue;
      if (!first) sb.Append(','); first = false;
      var g = s.Gamepad;
      sb.Append("{\"i\":").Append(i).Append(",\"b\":").Append(g.Buttons).Append(",\"lt\":").Append(g.LT).Append(",\"rt\":").Append(g.RT)
        .Append(",\"lx\":").Append(Dz(g.LX)).Append(",\"ly\":").Append(Dz(g.LY)).Append(",\"rx\":").Append(Dz(g.RX)).Append(",\"ry\":").Append(Dz(g.RY)).Append('}');
    }
    return sb.Append("]}").ToString();
  }
}
'@
$last = ''; $tick = 0
while ($true) {
  $j = [XPH]::Snapshot()
  if ($j -ne $last) { [Console]::Out.WriteLine($j); [Console]::Out.Flush(); $last = $j }
  [Threading.Thread]::Sleep(8)
  if ((++$tick % 250) -eq 0 -and $Parent -gt 0 -and -not (Get-Process -Id $Parent -ErrorAction SilentlyContinue)) { break }   # server gone: stop
}
