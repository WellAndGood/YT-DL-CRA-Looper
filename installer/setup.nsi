; Clip Looper - one-click Windows installer (NSIS)
; Builds a per-user setup.exe (no admin / no UAC prompt).

!include "MUI2.nsh"

!ifndef VERSION
  !define VERSION "0.2.0"
!endif
!define APPNAME   "Clip Looper"
!define HOSTNAME  "com.cliplooper.host"
!define EXTID     "ebdldaomjcbekaelednipboagheeekoo"

Name "${APPNAME}"
OutFile "ClipLooper-Setup.exe"
Unicode true
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\ClipLooper"
ShowInstDetails show
ShowUnInstDetails show
BrandingText "Clip Looper ${VERSION}"

!define MUI_ICON "${NSISDIR}\Contrib\Graphics\Icons\modern-install.ico"
!define MUI_UNICON "${NSISDIR}\Contrib\Graphics\Icons\modern-uninstall.ico"

; ---- pages ----------------------------------------------------------------
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES

!define MUI_FINISHPAGE_TITLE "Almost done - one quick step"
!define MUI_FINISHPAGE_TEXT "The helper is installed and registered.$\r$\n$\r$\nTo finish, load the extension once:$\r$\n  1. Open chrome://extensions$\r$\n  2. Turn on 'Developer mode' (top-right)$\r$\n  3. Click 'Load unpacked' and pick the clip-looper folder$\r$\n$\r$\nThe two boxes below open the extensions page and that folder for you."
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "Open the browser extensions page"
!define MUI_FINISHPAGE_RUN_FUNCTION OpenExtensions
!define MUI_FINISHPAGE_SHOWREADME
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Open the clip-looper folder (for 'Load unpacked')"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION OpenFolder
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

; ---- install --------------------------------------------------------------
Section "Install"
  SetOutPath "$INSTDIR\clip-looper"
  File "..\dist\clip-looper\manifest.json"
  File "..\dist\clip-looper\background.js"
  File "..\dist\clip-looper\content.js"
  File "..\dist\clip-looper\panel.css"

  SetOutPath "$INSTDIR"
  File "..\dist\native-host-windows\host.exe"
  File "..\dist\native-host-windows\com.cliplooper.host.json"
  File "..\dist\native-host-windows\host.go"
  File "..\dist\native-host-windows\update.ps1"
  File "..\dist\native-host-windows\Update.bat"
  File "..\dist\native-host-windows\fetch-deps.ps1"

  ; native host manifest "path" is relative ("host.exe"), resolved next to it.
  ; Register the host for Chrome and Edge (current user - no admin needed).
  WriteRegStr HKCU "Software\Google\Chrome\NativeMessagingHosts\${HOSTNAME}" "" "$INSTDIR\${HOSTNAME}.json"
  WriteRegStr HKCU "Software\Microsoft\Edge\NativeMessagingHosts\${HOSTNAME}" "" "$INSTDIR\${HOSTNAME}.json"

  ; Fetch yt-dlp.exe + ffmpeg.exe. Run visibly so the user sees the progress bar.
  DetailPrint "Downloading yt-dlp and ffmpeg - a progress window will open..."
  ExecWait 'powershell -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\fetch-deps.ps1" -Dir "$INSTDIR"'

  ; Add/Remove Programs entry (per-user).
  !define UNINST "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClipLooper"
  WriteRegStr HKCU "${UNINST}" "DisplayName" "${APPNAME}"
  WriteRegStr HKCU "${UNINST}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINST}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST}" "UninstallString" "$\"$INSTDIR\uninstall.exe$\""
  WriteRegStr HKCU "${UNINST}" "NoModify" "1"
  WriteRegStr HKCU "${UNINST}" "NoRepair" "1"

  WriteUninstaller "$INSTDIR\uninstall.exe"

  ; Pre-create the log so the "View log" shortcut always works.
  IfFileExists "$INSTDIR\cliplooper.log" +3 0
    FileOpen $9 "$INSTDIR\cliplooper.log" w
    FileClose $9

  ; Start Menu shortcuts (update + log + uninstall).
  CreateDirectory "$SMPROGRAMS\Clip Looper"
  CreateShortcut "$SMPROGRAMS\Clip Looper\Update Clip Looper.lnk" "$INSTDIR\Update.bat"
  CreateShortcut "$SMPROGRAMS\Clip Looper\View download log.lnk" "$INSTDIR\cliplooper.log"
  CreateShortcut "$SMPROGRAMS\Clip Looper\Open extension folder.lnk" "$INSTDIR\clip-looper"
  CreateShortcut "$SMPROGRAMS\Clip Looper\Uninstall Clip Looper.lnk" "$INSTDIR\uninstall.exe"
SectionEnd

; ---- finish-page actions --------------------------------------------------
Function OpenFolder
  ExecShell "open" "$INSTDIR\clip-looper"
FunctionEnd

Function OpenExtensions
  ; Try common Chrome locations, then Edge, to open the extensions page.
  StrCpy $1 ""
  IfFileExists "$PROGRAMFILES64\Google\Chrome\Application\chrome.exe" 0 +2
    StrCpy $1 "$PROGRAMFILES64\Google\Chrome\Application\chrome.exe"
  ${If} $1 == ""
    IfFileExists "$PROGRAMFILES\Google\Chrome\Application\chrome.exe" 0 +2
      StrCpy $1 "$PROGRAMFILES\Google\Chrome\Application\chrome.exe"
  ${EndIf}
  ${If} $1 == ""
    IfFileExists "$LOCALAPPDATA\Google\Chrome\Application\chrome.exe" 0 +2
      StrCpy $1 "$LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
  ${EndIf}
  ${If} $1 == ""
    IfFileExists "$PROGRAMFILES64\Microsoft\Edge\Application\msedge.exe" 0 +2
      StrCpy $1 "$PROGRAMFILES64\Microsoft\Edge\Application\msedge.exe"
  ${EndIf}
  ${If} $1 == ""
    MessageBox MB_OK "Couldn't find Chrome or Edge automatically.$\r$\nOpen your browser and go to chrome://extensions (or edge://extensions), then 'Load unpacked' the clip-looper folder."
  ${Else}
    Exec '"$1" "chrome://extensions"'
  ${EndIf}
FunctionEnd

; ---- uninstall ------------------------------------------------------------
Section "Uninstall"
  DeleteRegKey HKCU "Software\Google\Chrome\NativeMessagingHosts\${HOSTNAME}"
  DeleteRegKey HKCU "Software\Microsoft\Edge\NativeMessagingHosts\${HOSTNAME}"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClipLooper"
  RMDir /r "$INSTDIR\clip-looper"
  Delete "$INSTDIR\host.exe"
  Delete "$INSTDIR\host.go"
  Delete "$INSTDIR\${HOSTNAME}.json"
  Delete "$INSTDIR\fetch-deps.ps1"
  Delete "$INSTDIR\update.ps1"
  Delete "$INSTDIR\Update.bat"
  Delete "$INSTDIR\yt-dlp.exe"
  Delete "$INSTDIR\ffmpeg.exe"
  Delete "$INSTDIR\cliplooper.log"
  Delete "$INSTDIR\uninstall.exe"
  Delete "$SMPROGRAMS\Clip Looper\Update Clip Looper.lnk"
  Delete "$SMPROGRAMS\Clip Looper\View download log.lnk"
  Delete "$SMPROGRAMS\Clip Looper\Open extension folder.lnk"
  Delete "$SMPROGRAMS\Clip Looper\Uninstall Clip Looper.lnk"
  RMDir "$SMPROGRAMS\Clip Looper"
  RMDir "$INSTDIR"
  MessageBox MB_OK "Clip Looper helper removed. You can also remove the extension from chrome://extensions."
SectionEnd
