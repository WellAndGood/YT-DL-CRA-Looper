/*
 * Clip Looper - service worker (MV3).
 * Bridges the content script to the native messaging host and keeps a handle
 * on the active download so a Cancel can reach it.
 */
const HOST = "com.cliplooper.host";
let activePort = null;
let activeTab = null;

function notify(tabId, m) {
  if (tabId != null) chrome.tabs.sendMessage(tabId, { cl: true, ...m });
}

chrome.runtime.onMessage.addListener((req, sender) => {
  if (!req) return;
  const tabId = sender.tab && sender.tab.id;

  if (req.cmd === "cancel") {
    if (activePort) {
      try { activePort.postMessage({ action: "cancel" }); } catch (_) {}
    }
    return;
  }

  if (req.cmd !== "download") return;

  // only one download at a time - cancel any previous one first
  if (activePort) {
    try { activePort.postMessage({ action: "cancel" }); } catch (_) {}
    try { activePort.disconnect(); } catch (_) {}
    activePort = null;
  }

  let port;
  try {
    port = chrome.runtime.connectNative(HOST);
  } catch (e) {
    notify(tabId, { type: "error", msg: "Helper not installed. Run the installer (see README)." });
    return;
  }
  activePort = port;
  activeTab = tabId;

  port.onMessage.addListener((m) => {
    notify(activeTab, m);
    if (m && (m.type === "done" || m.type === "error" || m.type === "cancelled")) {
      try { port.disconnect(); } catch (_) {}
      if (activePort === port) activePort = null;
    }
  });

  port.onDisconnect.addListener(() => {
    const err = chrome.runtime.lastError;
    if (err && activePort === port) {
      notify(activeTab, { type: "error", msg: "Helper not reachable: " + err.message +
        " - check host.exe is installed and yt-dlp.exe is present." });
    }
    if (activePort === port) activePort = null;
  });

  port.postMessage({
    action: req.action, url: req.url, title: req.title, portion: req.portion,
    start: req.start, end: req.end, format: req.format, mp3kbps: req.mp3kbps,
    fps: req.fps, width: req.width, palette: req.palette
  });
});
