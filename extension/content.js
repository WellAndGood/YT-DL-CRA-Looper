/*
 * Clip Looper for YouTube - content script.
 * Loop any portion of a video and download that portion as a clip or GIF.
 * Loop mechanism: on 'timeupdate', when currentTime reaches the end, seek
 * back to the start. Download buttons reuse the same start/end selection and
 * hand it to the local native helper. Files land in Downloads.
 */
(() => {
  "use strict";

  const PANEL_ID = "clip-looper-panel";
  const WARN_CLIP_SEC = 180; // warn before downloading clips longer than this
  const WARN_GIF_SEC = 60;   // GIFs balloon fast, so warn sooner
  let video = null;
  let state = freshState();
  let saveTimer = null;

  function freshState() {
    return { enabled: false, portion: false, limit: false,
             start: 0, end: 0, maxLoops: 10, played: 0,
             fps: 12, width: 480, palette: "perframe", format: "mp4", mp3kbps: 192 };
  }
  function videoId() { return new URLSearchParams(location.search).get("v") || ""; }
  function cleanUrl() { return "https://www.youtube.com/watch?v=" + videoId(); }

  function fmt(t) {
    t = Math.max(0, Math.floor(Number(t) || 0));
    const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = t % 60;
    const mm = h ? String(m).padStart(2, "0") : String(m);
    return (h ? h + ":" : "") + mm + ":" + String(s).padStart(2, "0");
  }
  function parseTime(str) {
    if (str == null) return 0;
    const parts = String(str).trim().split(":").map(Number).reverse();
    if (parts.some(Number.isNaN)) return 0;
    return (parts[0] || 0) + (parts[1] || 0) * 60 + (parts[2] || 0) * 3600;
  }
  function getVideo() {
    return document.querySelector(
      "video.html5-main-video, video.video-stream, #movie_player video, video");
  }

  // length of the current selection, in seconds
  function selSeconds() {
    const dur = (video && isFinite(video.duration)) ? video.duration : 0;
    const usePortion = state.portion || state.start > 0 || state.end > 0;
    if (usePortion) {
      const end = state.end > 0 ? state.end : dur;
      return Math.max(0, (end || 0) - state.start);
    }
    return dur;
  }

  // ---- persistence --------------------------------------------------------
  function save() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => {
      const id = videoId();
      if (!id || !chrome?.storage?.local) return;
      const { played, ...persist } = state;
      chrome.storage.local.set({ ["loop:" + id]: persist });
    }, 250);
  }
  function load(cb) {
    const id = videoId();
    if (!id || !chrome?.storage?.local) return cb();
    chrome.storage.local.get("loop:" + id, (res) => {
      const saved = res["loop:" + id];
      if (saved) state = Object.assign(freshState(), saved);
      cb();
    });
  }

  // ---- loop ---------------------------------------------------------------
  function onTick() {
    if (!video || !state.enabled) return;
    const dur = video.duration || Infinity;
    const start = state.portion ? Math.min(state.start, dur) : 0;
    const end = state.portion && state.end > 0 ? Math.min(state.end, dur) : dur;
    if (end <= start) return;
    if (video.currentTime >= end - 0.15) {
      state.played += 1;
      if (state.limit && state.played >= state.maxLoops) { state.enabled = false; render(); return; }
      video.currentTime = start;
      video.play().catch(() => {});
      render();
    }
  }

  // ---- download -----------------------------------------------------------
  // ---- actions reused by buttons AND keyboard ----------------------------
  function setStartNow() { if (video) { state.start = video.currentTime; state.portion = true; render(); save(); toast({ type: "info", msg: "Start set to " + fmt(state.start) }); } }
  function setEndNow()   { if (video) { state.end = video.currentTime; state.portion = true; render(); save(); toast({ type: "info", msg: "End set to " + fmt(state.end) }); } }
  function toggleLoop()  { state.enabled = !state.enabled; state.played = 0; render(); save(); toast({ type: "info", msg: state.enabled ? "Loop ON" : "Loop OFF" }); }
  function cycleFormat() { const o = ["mp4", "webm", "mkv", "mp3"]; state.format = o[(o.indexOf(state.format) + 1) % o.length]; render(); save(); toast({ type: "info", msg: "Format: " + state.format.toUpperCase() }); }

  function onKey(e) {
    if (e.ctrlKey || e.metaKey || e.altKey) return;         // leave browser/OS combos alone
    const t = e.target;
    if (t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.isContentEditable)) return; // not while typing
    if (!/\/watch/.test(location.pathname)) return;
    switch (e.key) {                                         // uppercase letters => Shift was held
      case "[": setStartNow(); e.preventDefault(); break;
      case "]": setEndNow();   e.preventDefault(); break;
      case "L": toggleLoop();  e.preventDefault(); break;
      case "F": cycleFormat(); e.preventDefault(); break;
      case "D": download("clip"); e.preventDefault(); break;
      case "G": download("gif");  e.preventDefault(); break;
      case "C": chrome.runtime.sendMessage({ cmd: "cancel" }); toast({ type: "cancelled", msg: "Cancelling…" }); e.preventDefault(); break;
    }
  }

  function pageTitle() {
    const h = document.querySelector(
      "h1.ytd-watch-metadata yt-formatted-string, h1.title yt-formatted-string, #title h1, h1.ytd-watch-metadata");
    const t = (h && h.textContent.trim()) || document.title.replace(/\s*-\s*YouTube\s*$/i, "");
    return t.trim();
  }

  function download(action) {
    if (!videoId()) { toast({ type: "error", msg: "No video detected." }); return; }
    const secs = selSeconds();
    const threshold = action === "gif" ? WARN_GIF_SEC : WARN_CLIP_SEC;
    if (secs > threshold) {
      let msg = "This selection is about " + fmt(secs) + " long and may produce a large file.";
      if (action === "gif") msg += "\n\nGIFs grow very fast - a clip this long can be tens or hundreds of MB.";
      msg += "\n\nDownload anyway?";
      if (!window.confirm(msg)) return;
    }
    const dur = (video && isFinite(video.duration)) ? video.duration : 0;
    const usePortion = state.portion || state.start > 0 || state.end > 0;
    const startSec = usePortion ? state.start : 0;
    const endSec = (usePortion && state.end > 0) ? state.end : dur;
    let trim = false;
    if (usePortion) trim = (dur > 0) ? (startSec > 0.5 || endSec < dur - 0.5) : (startSec > 0.5 || state.end > 0);
    toast({ type: "started", msg: "Sending to helper..." });
    chrome.runtime.sendMessage({
      cmd: "download", action,
      url: cleanUrl(),
      title: pageTitle(),
      portion: trim,
      start: fmt(startSec),   // always populated, for both naming and (if trim) the cut
      end: fmt(endSec),
      format: state.format, mp3kbps: state.mp3kbps,
      fps: state.fps, width: state.width, palette: state.palette
    });
  }

  // ---- toast / progress / cancel -----------------------------------------
  let toastEl = null, toastHide = null;
  function toast(m) {
    if (!toastEl) {
      toastEl = document.createElement("div");
      toastEl.id = "clip-looper-toast";
      toastEl.innerHTML = '<span class="cl-text"></span>';
      document.body.appendChild(toastEl);
    }
    let text = m.msg || "";
    if (m.type === "progress" && m.pct) text = "Downloading " + m.pct + "%";
    if (m.type === "done") text = "✓ " + (m.msg || "Saved to Downloads");
    if (m.type === "error") text = "✗ " + (m.msg || "Error");
    if (m.type === "cancelled") text = m.msg || "Cancelled";
    toastEl.querySelector(".cl-text").textContent = text;
    toastEl.dataset.kind = m.type || "info";

    const active = (m.type === "started" || m.type === "progress");
    let btn = toastEl.querySelector(".cl-cancel");
    if (active && !btn) {
      btn = document.createElement("button");
      btn.className = "cl-cancel";
      btn.textContent = "Cancel";
      btn.addEventListener("click", () => {
        chrome.runtime.sendMessage({ cmd: "cancel" });
        toast({ type: "cancelled", msg: "Cancelling…" });
      });
      toastEl.appendChild(btn);
    } else if (!active && btn) {
      btn.remove();
    }

    clearTimeout(toastHide);
    if (m.type === "info") {
      toastHide = setTimeout(() => { if (toastEl) toastEl.remove(); toastEl = null; }, 1800);
    } else if (m.type === "done" || m.type === "error" || m.type === "cancelled") {
      toastHide = setTimeout(() => { if (toastEl) toastEl.remove(); toastEl = null; }, 6000);
    }
  }
  chrome.runtime.onMessage.addListener((m) => { if (m && m.cl) toast(m); });

  // ---- theme: follow YouTube's light/dark live --------------------------
  let themeObserver = null;
  function applyTheme() {
    const p = document.getElementById(PANEL_ID);
    if (!p) return;
    p.dataset.theme = document.documentElement.hasAttribute("dark") ? "dark" : "light";
  }
  function watchTheme() {
    if (themeObserver) return;
    themeObserver = new MutationObserver(applyTheme);
    themeObserver.observe(document.documentElement, { attributes: true, attributeFilter: ["dark"] });
  }

  // ---- UI -----------------------------------------------------------------
  function updateLength() {
    const p = document.getElementById(PANEL_ID);
    if (!p) return;
    const el = p.querySelector(".cl-length");
    const secs = selSeconds();
    if (!secs || !isFinite(secs)) { el.textContent = ""; return; }
    const usePortion = state.portion || state.start > 0 || state.end > 0;
    el.textContent = (usePortion ? "(≈ " : "(full video: ") + fmt(secs) + " in length)";
  }

  function render() {
    const p = document.getElementById(PANEL_ID);
    if (!p) return;
    p.querySelector(".cl-played").textContent = "Played " + state.played + " times";
    p.querySelector(".cl-enabled").checked = state.enabled;
    p.querySelector(".cl-limit").checked = state.limit;
    p.querySelector(".cl-portion").checked = state.portion;
    p.querySelector(".cl-max").value = state.maxLoops;
    p.querySelector(".cl-start").value = fmt(state.start);
    p.querySelector(".cl-end").value = fmt(state.end || (video ? video.duration : 0));
    p.querySelector(".cl-format").value = state.format;
    p.querySelector(".cl-mp3").value = String(state.mp3kbps);
    updateFormatUI();
    updateLength();
    applyTheme();
  }

  function updateFormatUI() {
    const p = document.getElementById(PANEL_ID);
    if (!p) return;
    const q = p.querySelector(".cl-mp3q");
    if (q) q.style.display = (state.format === "mp3") ? "inline-flex" : "none";
  }

  function buildPanel() {
    if (document.getElementById(PANEL_ID)) return;
    const anchor = document.querySelector("#above-the-fold")
      || document.querySelector("#primary-inner")
      || document.querySelector("#below");
    if (!anchor) return;

    const panel = document.createElement("div");
    panel.id = PANEL_ID;
    panel.innerHTML = `
      <div class="cl-row cl-head">
        <span class="cl-title">Clip Looper
          <span class="cl-info cl-info-r" tabindex="0">&#9432;<span class="cl-tip">
            <b>Keyboard shortcuts</b><br>
            <b>[</b> set start &nbsp; <b>]</b> set end<br>
            <b>Shift+L</b> loop &nbsp; <b>Shift+F</b> format<br>
            <b>Shift+D</b> download &nbsp; <b>Shift+G</b> GIF<br>
            <b>Shift+C</b> cancel<br>
            <span class="cl-tip-dim">YouTube's own shortcuts still work.</span>
          </span></span>
        </span>
        <span class="cl-played">Played 0 times</span>
      </div>
      <label class="cl-row">
        <input type="checkbox" class="cl-enabled"> Loop
        <input type="checkbox" class="cl-limit"> for
        <input type="number" class="cl-max" min="1" step="1" value="10"> times
      </label>
      <label class="cl-row">
        <input type="checkbox" class="cl-portion"> Loop a portion: from
        <input type="text" class="cl-start" size="7" value="0:00"> to
        <input type="text" class="cl-end" size="7" value="0:00">
        <button class="cl-setstart" title="Set start to current time">[</button>
        <button class="cl-setend" title="Set end to current time">]</button>
        <span class="cl-info" tabindex="0">&#9432;<span class="cl-tip">
          <b>[</b> sets the clip START to the current playback time.<br>
          <b>]</b> sets the clip END.<br>
          <span class="cl-tip-dim">Scrub with YouTube's J / L keys, then press [ or ].</span>
        </span></span>
      </label>
      <div class="cl-row"><span class="cl-length"></span></div>
      <div class="cl-row cl-fmt">
        <span class="cl-dl-label">Format:</span>
        <select class="cl-format">
          <option value="mp4">MP4 (most compatible)</option>
          <option value="webm">WebM (best quality / smaller)</option>
          <option value="mkv">MKV (keep best streams)</option>
          <option value="mp3">MP3 (audio only)</option>
        </select>
        <span class="cl-mp3q" style="display:none"> at
          <select class="cl-mp3">
            <option value="128">128 kbps</option>
            <option value="192">192 kbps</option>
            <option value="320">320 kbps</option>
          </select>
        </span>
      </div>
      <div class="cl-row cl-dl">
        <span class="cl-dl-label">Download selection:</span>
        <button class="cl-clip">&#11015; Download</button>
        <button class="cl-gif">&#11015; GIF</button>
      </div>`;
    anchor.prepend(panel);

    const q = (c) => panel.querySelector(c);
    q(".cl-enabled").addEventListener("change", (e) => { state.enabled = e.target.checked; state.played = 0; render(); save(); });
    q(".cl-limit").addEventListener("change", (e) => { state.limit = e.target.checked; save(); });
    q(".cl-portion").addEventListener("change", (e) => { state.portion = e.target.checked; updateLength(); save(); });
    q(".cl-max").addEventListener("change", (e) => { state.maxLoops = Math.max(1, parseInt(e.target.value, 10) || 1); save(); });
    q(".cl-start").addEventListener("change", (e) => { state.start = parseTime(e.target.value); updateLength(); save(); });
    q(".cl-end").addEventListener("change", (e) => { state.end = parseTime(e.target.value); updateLength(); save(); });
    q(".cl-setstart").addEventListener("click", (e) => { e.preventDefault(); setStartNow(); });
    q(".cl-setend").addEventListener("click", (e) => { e.preventDefault(); setEndNow(); });
    q(".cl-format").addEventListener("change", (e) => { state.format = e.target.value; updateFormatUI(); save(); });
    // ⓘ icons sit inside a <label>; stop clicks from toggling the checkbox
    panel.querySelectorAll(".cl-info").forEach((el) => el.addEventListener("click", (e) => { e.preventDefault(); e.stopPropagation(); }));
    q(".cl-mp3").addEventListener("change", (e) => { state.mp3kbps = parseInt(e.target.value, 10) || 192; save(); });
    q(".cl-clip").addEventListener("click", (e) => { e.preventDefault(); download("clip"); });
    q(".cl-gif").addEventListener("click", (e) => { e.preventDefault(); download("gif"); });

    watchTheme();
    render();
  }

  function init() {
    if (!/\/watch/.test(location.pathname)) return;
    video = getVideo();
    if (!video) { setTimeout(init, 400); return; }
    video.removeEventListener("timeupdate", onTick);
    video.addEventListener("timeupdate", onTick);
    video.removeEventListener("loadedmetadata", updateLength);
    video.addEventListener("loadedmetadata", updateLength);
    load(() => {
      buildPanel();
      if (!document.getElementById(PANEL_ID)) setTimeout(buildPanel, 600);
    });
  }

  window.addEventListener("yt-navigate-finish", () => { state = freshState(); init(); });
  document.addEventListener("DOMContentLoaded", init);
  document.addEventListener("keydown", onKey, true); // once per document; survives SPA nav
  init();
})();
