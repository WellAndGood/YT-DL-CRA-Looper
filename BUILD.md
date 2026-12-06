# Building Clip Looper

## Prerequisites
- **Go** 1.21+ (to build `host.exe`) — https://go.dev/dl/
- **NSIS** 3.x (to build the installer) — https://nsis.sourceforge.io/
  (On Linux/macOS you can cross-build both; NSIS is `makensis`.)

## 1. Build the native host (`host.exe`)
From `native-host/`:

```
# Windows target, from any OS (self-contained, no CGo):
go build -ldflags="-s -w" -o host.exe host.go host_windows.go

# Run the filename tests:
go test ./...
```

`host_other.go` lets the same source compile on macOS/Linux if you want a host
for those platforms later.

## 2. Build the installer (`ClipLooper-Setup.exe`)
The installer embeds files from `../extension` and `../native-host`, so build
`host.exe` first, then from `installer/`:

```
makensis -DVERSION=0.5.0 setup.nsi
```

Output: `installer/ClipLooper-Setup.exe` (copy to `dist/`).

## 3. The extension ID is fixed on purpose
`extension/manifest.json` contains a `"key"` field (the public key in
`keys/manifest-public-key.txt`). That pins the extension ID to
`ebdldaomjcbekaelednipboagheeekoo`, which the native-messaging manifest
(`com.cliplooper.host.json`) allow-lists. **Keep the key** — changing it changes
the ID and breaks the host pairing until you also update `allowed_origins`.

The matching **private** key (`keys/extension-private-key.pem`) is only needed if
you later pack a signed `.crx` or self-host updates. It is NOT needed for
"Load unpacked".

## Bumping a release
1. Edit versions: `extension/manifest.json` (`"version"`) and the
   `-DVERSION=` you pass to `makensis`.
2. Rebuild host.exe, then the installer.
3. Users re-run the new installer; the extension updates by replacing the
   `extension/` folder and clicking reload on `chrome://extensions`.
   (yt-dlp updates itself via Update.bat and needs no new release.)
