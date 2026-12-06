# Downloads yt-dlp.exe and ffmpeg.exe into the install folder, with a progress bar.
# Called by the installer and by update.ps1; can also be run directly.
param([string]$Dir = $PSScriptRoot)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

function Get-FileWithProgress([string]$Url, [string]$Dest, [string]$Label) {
  try {
    $req = [System.Net.HttpWebRequest]::Create($Url)
    $req.UserAgent = "ClipLooper"
    $resp  = $req.GetResponse()
    $total = [double]$resp.ContentLength
    $in    = $resp.GetResponseStream()
    $out   = [System.IO.File]::Create($Dest)
    $buf   = New-Object byte[] 1048576
    $sum   = 0.0
    while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
      $out.Write($buf, 0, $n); $sum += $n
      if ($total -gt 0) {
        Write-Progress -Activity $Label `
          -Status ("{0:N1} / {1:N1} MB" -f ($sum/1MB), ($total/1MB)) `
          -PercentComplete ([int](($sum/$total)*100))
      } else {
        Write-Progress -Activity $Label -Status ("{0:N1} MB" -f ($sum/1MB))
      }
    }
    $out.Close(); $in.Close(); $resp.Close()
    Write-Progress -Activity $Label -Completed
    return $true
  } catch { Write-Warning "$Label failed: $_"; return $false }
}

$ytdlp  = Join-Path $Dir "yt-dlp.exe"
$ffmpeg = Join-Path $Dir "ffmpeg.exe"

if (-not (Test-Path $ytdlp)) {
  [void](Get-FileWithProgress "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" $ytdlp "Downloading yt-dlp.exe")
  if (Test-Path $ytdlp) { Write-Host "yt-dlp.exe ready." -ForegroundColor Green }
  else { Write-Warning "yt-dlp not installed. Try:  winget install yt-dlp" }
} else { Write-Host "yt-dlp.exe already present." }

if ((Test-Path $ffmpeg) -or (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
  Write-Host "ffmpeg already available."
} else {
  $zip = Join-Path $env:TEMP "ffmpeg_cl.zip"
  $ex  = Join-Path $env:TEMP "ffmpeg_cl"
  if (Get-FileWithProgress "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip" $zip "Downloading ffmpeg") {
    try {
      Write-Progress -Activity "Extracting ffmpeg" -Status "Please wait..." -PercentComplete 0
      if (Test-Path $ex) { Remove-Item $ex -Recurse -Force }
      Expand-Archive -Path $zip -DestinationPath $ex -Force
      $f = Get-ChildItem -Path $ex -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
      if ($f) { Copy-Item $f.FullName $ffmpeg -Force; Write-Host "ffmpeg.exe ready." -ForegroundColor Green }
      Write-Progress -Activity "Extracting ffmpeg" -Completed
    } catch { Write-Warning "ffmpeg extract failed: $_" }
    Remove-Item $zip -Force -ErrorAction SilentlyContinue
    Remove-Item $ex -Recurse -Force -ErrorAction SilentlyContinue
  } else {
    Write-Warning "Could not download ffmpeg. Try:  winget install ffmpeg  (clips still work; GIFs need ffmpeg)."
  }
}
