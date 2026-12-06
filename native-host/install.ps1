# Clip Looper - manual Windows installer for the native helper.
# Run:  powershell -ExecutionPolicy Bypass -File .\install.ps1
# (The one-click ClipLooper-Setup.exe does all of this for you; this is the
#  script-only fallback for locked-down machines.)
$ErrorActionPreference = "Stop"

$here     = $PSScriptRoot
$hostName = "com.cliplooper.host"
$manifest = Join-Path $here "$hostName.json"
$hostExe  = Join-Path $here "host.exe"

Write-Host "Clip Looper helper installer`nFolder: $here`n" -ForegroundColor Cyan
if (-not (Test-Path $hostExe)) { throw "host.exe not found here. Keep install.ps1 next to host.exe." }

# 1. yt-dlp + ffmpeg (shows a progress bar) ----------------------------------
& (Join-Path $here "fetch-deps.ps1") -Dir $here

# 2. point the manifest at the absolute host.exe path ------------------------
$json = Get-Content $manifest -Raw | ConvertFrom-Json
$json.path = $hostExe
($json | ConvertTo-Json -Depth 5) | Set-Content $manifest -Encoding ASCII

# 3. register for Chrome + Edge (HKCU, no admin) -----------------------------
foreach ($base in @(
    "HKCU:\Software\Google\Chrome\NativeMessagingHosts",
    "HKCU:\Software\Microsoft\Edge\NativeMessagingHosts")) {
  $key = Join-Path $base $hostName
  New-Item -Path $key -Force | Out-Null
  Set-ItemProperty -Path $key -Name "(default)" -Value $manifest
  Write-Host "Registered: $key" -ForegroundColor Green
}

Write-Host "`nDone. Now load the extension once:" -ForegroundColor Cyan
Write-Host "  1. Open chrome://extensions"
Write-Host "  2. Turn on 'Developer mode'"
Write-Host "  3. 'Load unpacked' -> the 'clip-looper' folder"
Write-Host "  4. Extension ID must be: ebdldaomjcbekaelednipboagheeekoo"
