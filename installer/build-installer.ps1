# Builds Pulse-Setup.exe (a self-extracting installer made with Windows' built-in IExpress; no extra tools needed).
param([string]$Version = '1.0.0')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot; $src = Join-Path (Split-Path $root) 'dashboard'; $out = Join-Path $root 'out'; $stage = Join-Path $out 'stage'
Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $stage, "$stage\payload" | Out-Null
# program files only: no logs, browser profile, or this PC's personal state
$skip = 'profile', 'node_modules', 'runtime'; $skipFiles = 'winctl.log', 'winctl.out.log', 'gameroots.json', 'theme-backup.json', 'modes.json', 'layout.json', 'hidden.json', 'dock.json', 'config.json', 'shell.json'
$pay = "$stage\payload"
Get-ChildItem $src -Recurse -File | Where-Object { $rel = $_.FullName.Substring($src.Length + 1); -not ($skip | Where-Object { $rel -like "$_\*" }) -and ($skipFiles -notcontains $rel) } | ForEach-Object {
  $rel = $_.FullName.Substring($src.Length + 1); $to = Join-Path $pay $rel; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null; Copy-Item $_.FullName $to }
'{"apps":[]}' | Set-Content "$pay\config.json" -Encoding ASCII
'{"taskbar":false,"hotkey":{"vk":83,"text":"Ctrl+Alt+S","mods":3},"explorer":true,"main":true,"taskbarPrev":0}' | Set-Content "$pay\shell.json" -Encoding ASCII
New-Item -ItemType Directory -Force "$pay\runtime" | Out-Null; Copy-Item (Get-Command node).Source "$pay\runtime\node.exe"
Compress-Archive "$pay\*" "$stage\payload.zip" -CompressionLevel Optimal; Remove-Item $pay -Recurse -Force
Copy-Item "$root\setup.ps1", "$root\uninstall.ps1" $stage; $Version | Set-Content "$stage\version.txt" -Encoding ASCII
'@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0setup.ps1" %*' | Set-Content "$stage\setup.cmd" -Encoding ASCII
$exe = Join-Path $root 'Pulse-Setup.exe'; Remove-Item $exe -ErrorAction SilentlyContinue
$files = 'payload.zip', 'setup.ps1', 'uninstall.ps1', 'version.txt', 'setup.cmd'
$sed = "[Version]`r`nClass=IEXPRESS`r`nSEDVersion=3`r`n[Options]`r`nPackagePurpose=InstallApp`r`nShowInstallProgramWindow=0`r`nHideExtractAnimation=1`r`nUseLongFileName=1`r`nInsideCompressed=0`r`nCAB_FixedSize=0`r`nCAB_ResvCodeSigning=0`r`nRebootMode=N`r`nInstallPrompt=`r`nDisplayLicense=`r`nFinishMessage=`r`nTargetName=$exe`r`nFriendlyName=Pulse Setup`r`nAppLaunched=cmd.exe /c setup.cmd`r`nPostInstallCmd=<None>`r`nAdminQuietInstCmd=`r`nUserQuietInstCmd=`r`nSourceFiles=SourceFiles`r`n[SourceFiles]`r`nSourceFiles0=$stage\`r`n[SourceFiles0]`r`n"
$i = 0; $strings = ''; foreach ($f in $files) { $sed += "%FILE$i%=`r`n"; $strings += "FILE$i=`"$f`"`r`n"; $i++ }
$sed += "[Strings]`r`n$strings"
Set-Content "$out\pulse.sed" $sed -Encoding ASCII
Start-Process iexpress.exe -ArgumentList '/N', '/Q', "$out\pulse.sed" -Wait -WindowStyle Hidden
if (Test-Path $exe) { "Built: $exe ({0:N1} MB)" -f ((Get-Item $exe).Length / 1MB) } else { throw 'IExpress did not produce the installer' }
