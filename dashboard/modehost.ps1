# Game watcher: prints one JSON line whenever a game starts or stops, so Pulse can switch modes automatically.
# A "game" is any running program that lives inside one of the install folders listed in gameroots.json (written by
# server.js from your Steam / Epic / custom tiles). Started and stopped by server.js.
param([int]$Parent = 0, [string]$Roots = '')
$skip = 'crashhandler|crashreport|unitycrash|vc_redist|dxsetup|redist|installer|unins|steamwebhelper|easyanticheat_eos_setup'
$last = '#'; $logged = $false
while ($true) {
  $found = $null
  try {
    $list = @(Get-Content -LiteralPath $Roots -Raw -ErrorAction Stop | ConvertFrom-Json)
    if ($list.Count -gt 0) {
      foreach ($p in (Get-CimInstance Win32_Process -Property ProcessId, ExecutablePath, Name -ErrorAction Stop)) {
        $exe = $p.ExecutablePath; if (-not $exe -or $p.Name -match $skip) { continue }
        foreach ($r in $list) {
          if (($r.dir -and $exe.StartsWith($r.dir, [StringComparison]::OrdinalIgnoreCase)) -or ($r.exe -and $exe -ieq $r.exe)) { $found = @{ id = $r.id; name = $r.name; pid = [int]$p.ProcessId }; break }
        }
        if ($found) { break }
      }
    }
  } catch { }
  $key = if ($found) { "$($found.id)|$($found.pid)" } else { '' }
  if ($key -ne $last) {
    $last = $key
    $json = if ($found) { '{"game":' + ($found | ConvertTo-Json -Compress) + '}' } else { '{"game":null}' }
    [Console]::Out.WriteLine($json); [Console]::Out.Flush()
  }
  Start-Sleep -Seconds 4
  if ($Parent -gt 0 -and -not (Get-Process -Id $Parent -ErrorAction SilentlyContinue)) { break }
}

