@echo off
rem Removes yt-dlp.exe and ffmpeg.exe so the installer re-downloads them
rem (lets you re-test the download progress bar). Double-click to run.
setlocal
set "DIR=%LOCALAPPDATA%\ClipLooper"

echo Removing the downloaded tools from:
echo   "%DIR%"
echo.
del /f /q "%DIR%\yt-dlp.exe" 2>nul && echo   deleted yt-dlp.exe || echo   yt-dlp.exe not present
del /f /q "%DIR%\ffmpeg.exe" 2>nul && echo   deleted ffmpeg.exe || echo   ffmpeg.exe not present
echo.

where ffmpeg >nul 2>nul && (
  echo NOTE: ffmpeg is still on your system PATH ^(e.g. installed via winget^),
  echo       so the installer will SKIP the ffmpeg download. yt-dlp will still
  echo       show its progress bar, which is enough to test the feature.
  echo.
)

echo Now re-run ClipLooper-Setup.exe to watch the download progress bar again.
echo ^(Or, to see just the bar without reinstalling, run:
echo   powershell -ExecutionPolicy Bypass -File "%DIR%\fetch-deps.ps1" -Dir "%DIR%" ^)
echo.
pause
