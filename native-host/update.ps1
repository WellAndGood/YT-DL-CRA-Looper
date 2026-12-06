# Clip Looper - update / repair.
# Updates yt-dlp (the part that goes stale), ensures ffmpeg, and re-registers
# the native host in case the registry entry was lost. Safe to run any time.
param([string]$Dir = $PSScriptRoot)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$hostName = "com.cliplooper.host"
$hostJson = Join-Path $Dir "$hostName.json"
$ytdlp    = Join-Path $Dir "yt-dlp.exe"
$ffmpeg   = Join-Path $Dir "ffmpeg.exe"

Write-Host "Updating Clip Looper in: $Dir`n" -ForegroundColor Cyan

# 1. yt-dlp - self-update if present, else download the latest ---------------
if (Test-Path $ytdlp) {
  Write-Host "Updating yt-dlp..."
  try { & $ytdlp -U } catch { Write-Warning "self-update failed; re-downloading."; Remove-Item $ytdlp -Force -ErrorAction SilentlyContinue }
}
if (-not (Test-Path $ytdlp)) {
  try {
    Invoke-WebRequest "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" -OutFile $ytdlp
    Write-Host "yt-dlp downloaded." -ForegroundColor Green
  } catch { Write-Warning "Could not fetch yt-dlp. Try:  winget install yt-dlp" }
}

# 2. ffmpeg - fetch only if missing -----------------------------------------
if (-not (Test-Path $ffmpeg) -and -not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
  $fetch = Join-Path $Dir "fetch-deps.ps1"
  if (Test-Path $fetch) { & $fetch -Dir $Dir } else { Write-Warning "ffmpeg missing. Try:  winget install ffmpeg" }
} else { Write-Host "ffmpeg present." }

# 3. re-register the native host (idempotent repair) ------------------------
if (Test-Path $hostJson) {
  foreach ($base in @(
      "HKCU:\Software\Google\Chrome\NativeMessagingHosts",
      "HKCU:\Software\Microsoft\Edge\NativeMessagingHosts")) {
    $key = Join-Path $base $hostName
    New-Item -Path $key -Force | Out-Null
    Set-ItemProperty -Path $key -Name "(default)" -Value $hostJson
  }
  Write-Host "Native host re-registered (Chrome + Edge)." -ForegroundColor Green
} else {
  Write-Warning "$hostName.json not found in this folder - run the installer instead."
}

Write-Host "`nDone." -ForegroundColor Cyan
Write-Host "If the EXTENSION itself was updated, open chrome://extensions and click the reload (circular arrow) icon on Clip Looper."
