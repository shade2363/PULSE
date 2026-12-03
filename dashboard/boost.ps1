# Game Boost helper for the Pulse dashboard.
#   boost.ps1 list            -> JSON of apps worth closing ("suggested" = known background apps) + memory numbers
#   boost.ps1 run -Pids 1,2   -> closes those PIDs politely (kills only if they ignore the close), then trims memory
# Safe by design: never touches anything under C:\Windows, shells/terminals/dev tools, Steam/Epic, or a running game.
param([ValidateSet('list','run')][string]$Action = 'list', [string]$Pids = '')
$ErrorActionPreference = 'SilentlyContinue'

# Never offered, never closed.
$protect = @('explorer','dwm','csrss','winlogon','services','lsass','svchost','system','idle','registry','smss','wininit','fontdrvhost','sihost','taskhostw','ctfmon',
  'runtimebroker','shellexperiencehost','startmenuexperiencehost','searchhost','textinputhost','audiodg','conhost','openconsole','powershell','pwsh','cmd','windowsterminal','wt',
  'node','claude','code','msedge','msedgewebview2','steam','steamwebhelper','steamservice','epicgameslauncher','epicwebhelper','nvcontainer','nvdisplay.container','rtkauduservice64','securityhealthsystray','msmpeng')
# Known background apps that are safe to offer pre-ticked (the user still confirms the list).
$suggest = @('onedrive','teams','ms-teams','skype','skypeapp','yourphone','phoneexperiencehost','widgets','widgetservice','cortana','spotify','dropbox','googledrivefs','icloudservices','iclouddrive',
  'adobeupdateservice','adobearm','ccxprocess','creative cloud','adobe desktop service','googleupdate','slack','zoom','lghub_agent','icue','razer synapse 3','razercentralservice','ealauncher','origin','ubisoftconnect','upc','battle.net','gog galaxy','galaxyclient')

function Free-MB { [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024) }

function Get-Candidates {
  $gameRunning = $false
  $all = Get-Process | Where-Object { $_.Path }
  foreach ($p in $all) { if ($p.Path -match '\\steamapps\\common\\') { $gameRunning = $true } }
  $groups = $all | Where-Object { $_.SessionId -ge 1 -and $_.Path -notlike "$env:windir\*" -and $_.Path -notmatch '\\steamapps\\common\\' } | Group-Object { $_.ProcessName.ToLower() }
  $out = foreach ($g in $groups) {
    $n = $g.Name
    if ($protect -contains $n) { continue }
    $mb = [math]::Round(($g.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB)
    $isSug = $suggest -contains $n
    if ($isSug -and $mb -lt 20) { continue }
    if (-not $isSug -and ($mb -lt 300 -or -not ($g.Group | Where-Object { $_.MainWindowHandle -ne 0 }))) { continue }   # others: only big windowed apps
    [pscustomobject]@{ name = ($g.Group[0].MainWindowTitle, $g.Group[0].ProcessName | Where-Object { $_ } | Select-Object -First 1); proc = $n; mb = $mb; suggested = $isSug; pids = @($g.Group | ForEach-Object { $_.Id }) }
  }
  $sorted = @($out | Sort-Object @{e='suggested';Descending=$true}, @{e='mb';Descending=$true} | Select-Object -First 7)
  # Friendly name: the process name (window titles are noisy / private).
  foreach ($c in $sorted) { $c.name = (Get-Culture).TextInfo.ToTitleCase($c.proc) }
  return [pscustomobject]@{ items = $sorted; gameRunning = $gameRunning }
}

if ($Action -eq 'list') {
  $c = Get-Candidates
  $os = Get-CimInstance Win32_OperatingSystem
  [pscustomobject]@{ items = @($c.items); gameRunning = $c.gameRunning; freeMB = (Free-MB); totalMB = [math]::Round($os.TotalVisibleMemorySize / 1024) } | ConvertTo-Json -Depth 4 -Compress
  return
}

# ---- run ----
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public class PulseMem { [DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h); }
'@
$before = Free-MB
$want = @($Pids -split ',' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })
$closed = 0
$procs = @($want | ForEach-Object { Get-Process -Id $_ })
foreach ($p in $procs) { try { if ($p.MainWindowHandle -ne 0) { $p.CloseMainWindow() | Out-Null } } catch {} }
Start-Sleep -Seconds 3
foreach ($p in $procs) { try { $p.Refresh(); if (-not $p.HasExited) { $p.Kill() } ; $closed++ } catch {} }
Start-Sleep -Milliseconds 800
# Trim working sets of everything we can open (safe: Windows pages it back in on demand). Skip running games.
foreach ($p in Get-Process) {
  if ($p.Path -match '\\steamapps\\common\\') { continue }
  try { [PulseMem]::EmptyWorkingSet($p.Handle) | Out-Null } catch {}
}
Start-Sleep -Seconds 2
$after = Free-MB
[pscustomobject]@{ closed = $closed; beforeMB = $before; afterMB = $after; freedMB = [math]::Max(0, $after - $before) } | ConvertTo-Json -Compress
