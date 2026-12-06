# Clip Looper for YouTube

Loop any portion of a YouTube video **and** download that exact portion as a
clip or GIF into the **Downloads** folder.

Two cooperating pieces:

- **`extension/`** – the Chrome/Edge extension (in-page loop UI + Download buttons).
- **`native-host/`** – a tiny local helper (`host.exe`) that actually runs
  `yt-dlp` + `ffmpeg`. Browsers are sandboxed and can't download YouTube
  themselves (and the Chrome Web Store bans it), so the extension asks the
  helper to do the work. This "native messaging host" pattern is the same one
  password managers use to reach their desktop app.

> **Extension ID (fixed):** `ebdldaomjcbekaelednipboagheeekoo`

---

## Project structure

```
ClipLooper-project/
├── extension/                 The browser extension (load unpacked)
│   ├── manifest.json          MV3 manifest; the "key" fixes the extension ID
│   ├── background.js          Service worker: bridges extension <-> host, cancel
│   ├── content.js             In-page panel: loop, length, warning, download, cancel
│   └── panel.css              Light/dark theming + toast styling
│
├── native-host/               The Windows helper + its scripts
│   ├── host.exe               Self-contained Go binary (no Python/Node needed)
│   ├── host.go                Source for host.exe
│   ├── host_windows.go        Windows-only: hide console, kill process tree
│   ├── host_other.go          Non-Windows stubs (so it also builds on mac/linux)
│   ├── host_test.go           Unit tests for the filename logic
│   ├── com.cliplooper.host.json   Native-messaging manifest (allow-lists the ext ID)
│   ├── install.ps1            Manual installer (fallback if the .exe is blocked)
│   ├── uninstall.ps1          Manual uninstaller
│   ├── update.ps1 / Update.bat   Update/repair (self-updates yt-dlp, re-registers)
│   └── fetch-deps.ps1         Downloads yt-dlp.exe + ffmpeg.exe with a progress bar
│
├── installer/
│   └── setup.nsi              NSIS source for the one-click installer
│
├── dist/
│   └── ClipLooper-Setup.exe   The compiled one-click installer (ship this)
│
├── keys/                      MAINTAINER-ONLY — do not redistribute (see keys/README.txt)
│   ├── extension-private-key.pem
│   ├── manifest-public-key.txt
│   └── extension-id.txt
│
├── README.md                  (this file)
└── BUILD.md                   How to rebuild host.exe and the installer
```

---

## For end users (Windows)

1. Run **`dist/ClipLooper-Setup.exe`** (no admin needed). It installs the helper,
   downloads yt-dlp + ffmpeg (with a progress bar), and registers everything.
2. One-time: load the extension — `chrome://extensions` → **Developer mode** →
   **Load unpacked** → pick the **`extension`** folder (ID must match above).
3. Open any YouTube video → the **Clip Looper** panel sits under the player.

**Updating later:** Start Menu → *Clip Looper → Update Clip Looper* (mainly keeps
yt-dlp current — the part that breaks when YouTube changes).

**Logs:** Start Menu → *Clip Looper → View download log* (`cliplooper.log`);
failures are tagged `FAIL` with yt-dlp's actual error.

---

## Features

- A-B loop of any portion; "loop N times" or forever.
- Live **length readout** of the selection; **size warning** for long clips/GIFs.
- **Download Clip or GIF** of the selected portion → Downloads folder.
- **Cancel** a running download (kills the whole yt-dlp/ffmpeg tree).
- Downloads named: `YYYYMMDD-HHMM-TitlePascal-SSSS-EEEE.ext`
  e.g. `20261206-1636-Destinys_Biggest_Opp_Is_Finished-0015-0102.mp4`
- Light/dark theme aware.

## Distribution & compliance notes

- **Not Chrome-Web-Store distributable** — Google prohibits YouTube downloaders.
  This is meant to be **sideloaded** ("Load unpacked") within a community.
- `yt-dlp` is legal software, but downloading from YouTube is restricted by
  YouTube's Terms of Service except for your own content, rights-holder-permitted
  content, or what's otherwise allowed by law.
