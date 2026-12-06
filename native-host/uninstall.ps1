# Clip Looper - remove the native helper registration.
# Run:  powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
$ErrorActionPreference = "SilentlyContinue"
$hostName = "com.cliplooper.host"
foreach ($base in @(
    "HKCU:\Software\Google\Chrome\NativeMessagingHosts",
    "HKCU:\Software\Microsoft\Edge\NativeMessagingHosts")) {
  $key = Join-Path $base $hostName
  if (Test-Path $key) { Remove-Item $key -Force; Write-Host "Removed $key" }
}
Write-Host "Done. You can also remove the extension from chrome://extensions and delete this folder."
