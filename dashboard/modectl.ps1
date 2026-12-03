# Small system helper for Pulse modes.
#   modectl.ps1 volume 40      set the master volume of the default speakers (0-100)
#   modectl.ps1 getvolume      print the current master volume (0-100)
param([Parameter(Mandatory)][ValidateSet('volume', 'getvolume')][string]$Action, [int]$Level = -1)
Add-Type -ErrorAction Stop @'
using System; using System.Runtime.InteropServices;
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator { int NotImpl1(); [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice { [PreserveSig] int Activate(ref Guid id, int clsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
  int f(); int g(); int h(); int i();
  [PreserveSig] int SetMasterVolumeLevelScalar(float fLevel, ref Guid pguidEventContext);
  int j();
  [PreserveSig] int GetMasterVolumeLevelScalar(out float pfLevel);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorComObject { }
public class Vol {
  static IAudioEndpointVolume Get() {
    var en = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject(); IMMDevice dev; en.GetDefaultAudioEndpoint(0, 1, out dev);
    Guid iid = typeof(IAudioEndpointVolume).GUID; object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o); return (IAudioEndpointVolume)o;
  }
  public static int GetLevel() { float f; Get().GetMasterVolumeLevelScalar(out f); return (int)Math.Round(f * 100); }
  public static void SetLevel(int pct) { Guid g = Guid.Empty; Get().SetMasterVolumeLevelScalar(Math.Max(0, Math.Min(100, pct)) / 100f, ref g); }
}
'@
switch ($Action) {
  'getvolume' { [Vol]::GetLevel() }
  'volume' { if ($Level -ge 0) { [Vol]::SetLevel($Level); [Vol]::GetLevel() } }
}

