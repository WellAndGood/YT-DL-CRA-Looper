@echo off
rem Double-click to update/repair Clip Looper (updates yt-dlp, etc.)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" -Dir "%~dp0."
echo.
pause
