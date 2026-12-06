// Clip Looper native messaging host.
//
// Protocol: Chrome native messaging over stdin/stdout
//   each message = 4-byte little-endian length prefix + UTF-8 JSON.
// Receives download/cancel requests, runs yt-dlp (+ffmpeg), writes to the
// Downloads folder, streams progress, logs every attempt, and can cancel a
// running download (kills the whole yt-dlp/ffmpeg process tree).
//
// Build: GOOS=windows GOARCH=amd64 go build -ldflags="-s -w" -o host.exe host.go host_windows.go
package main

import (
	"bufio"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode"
)

type request struct {
	Action  string `json:"action"` // "clip" | "gif" | "cancel"
	URL     string `json:"url"`
	Title   string `json:"title"`   // page title, for the filename
	Portion bool   `json:"portion"` // true = trim to [start,end]
	Format  string `json:"format"`  // clip: mp4 | webm | mkv | mp3
	Mp3Kbps int    `json:"mp3kbps"` // 128 | 192 | 320
	Start   string `json:"start"`
	End     string `json:"end"`
	FPS     int    `json:"fps"`
	Width   int    `json:"width"`
	Palette string `json:"palette"`
}

type response struct {
	Type string `json:"type"` // started | progress | done | error | cancelled
	Msg  string `json:"msg,omitempty"`
	Pct  string `json:"pct,omitempty"`
	Path string `json:"path,omitempty"`
}

var (
	out   = bufio.NewWriter(os.Stdout)
	outMu sync.Mutex

	jobMu      sync.Mutex
	curCmd     *exec.Cmd
	cancelFlag bool
	busy       bool
)

func main() {
	defer out.Flush()
	for {
		req, err := readMessage()
		if err != nil {
			killCurrent() // Chrome closed the port -> stop any running download
			return
		}
		if strings.EqualFold(req.Action, "cancel") {
			killCurrent()
			continue
		}
		jobMu.Lock()
		if busy {
			jobMu.Unlock()
			send(response{Type: "error", Msg: "A download is already running - cancel it first."})
			continue
		}
		busy = true
		cancelFlag = false
		jobMu.Unlock()

		go func(r *request) {
			defer func() { jobMu.Lock(); busy = false; jobMu.Unlock() }()
			handle(r)
		}(req)
	}
}

// ---- job control ---------------------------------------------------------

func setCur(c *exec.Cmd) { jobMu.Lock(); curCmd = c; jobMu.Unlock() }
func clearCur()          { jobMu.Lock(); curCmd = nil; jobMu.Unlock() }
func killCurrent() {
	jobMu.Lock()
	cancelFlag = true
	if curCmd != nil && curCmd.Process != nil {
		killTree(curCmd.Process)
	}
	jobMu.Unlock()
}
func wasCancelled() bool { jobMu.Lock(); defer jobMu.Unlock(); return cancelFlag }

// ---- native-messaging framing -------------------------------------------

func readMessage() (*request, error) {
	var n uint32
	if err := binary.Read(os.Stdin, binary.LittleEndian, &n); err != nil {
		return nil, err
	}
	if n == 0 || n > 64*1024*1024 {
		return nil, fmt.Errorf("bad message length %d", n)
	}
	buf := make([]byte, n)
	if _, err := io.ReadFull(os.Stdin, buf); err != nil {
		return nil, err
	}
	var r request
	if err := json.Unmarshal(buf, &r); err != nil {
		return nil, err
	}
	return &r, nil
}

func send(r response) {
	b, _ := json.Marshal(r)
	outMu.Lock()
	binary.Write(out, binary.LittleEndian, uint32(len(b)))
	out.Write(b)
	out.Flush()
	outMu.Unlock()
}

// ---- logging -------------------------------------------------------------

func logPath() string { return filepath.Join(exeDir(), "cliplooper.log") }

func logEvent(status string, r *request, detail string) {
	f, err := os.OpenFile(logPath(), os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0644)
	if err != nil {
		return
	}
	defer f.Close()
	detail = strings.ReplaceAll(strings.ReplaceAll(detail, "\t", " "), "\n", " | ")
	if len(detail) > 500 {
		detail = detail[:500]
	}
	fmt.Fprintf(f, "%s\t%s\t%s\turl=%s\tstart=%s\tend=%s\t%s\n",
		time.Now().Format("2006-01-02 15:04:05"), status, r.Action, r.URL, r.Start, r.End, detail)
}

// ---- tools & folders -----------------------------------------------------

func exeDir() string {
	p, err := os.Executable()
	if err != nil {
		return "."
	}
	return filepath.Dir(p)
}
func locate(names ...string) string {
	dir := exeDir()
	for _, n := range names {
		if _, err := os.Stat(filepath.Join(dir, n)); err == nil {
			return filepath.Join(dir, n)
		}
	}
	for _, n := range names {
		if p, err := exec.LookPath(n); err == nil {
			return p
		}
	}
	return ""
}
func downloadsDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return exeDir()
	}
	if d := filepath.Join(home, "Downloads"); dirExists(d) {
		return d
	}
	return home
}
func dirExists(d string) bool { s, err := os.Stat(d); return err == nil && s.IsDir() }

// ---- dispatch ------------------------------------------------------------

var pctRe = regexp.MustCompile(`(\d+(?:\.\d+)?)%`)
var destRe = regexp.MustCompile(`(?:Destination:|Merging formats into)\s+"?(.+?)"?\s*$`)

func handle(req *request) {
	logEvent("REQUEST", req, "")
	ytdlp := locate("yt-dlp.exe", "yt-dlp")
	if ytdlp == "" {
		m := "yt-dlp not found. Run the installer/Update, or put yt-dlp.exe next to host.exe."
		logEvent("FAIL", req, m)
		send(response{Type: "error", Msg: m})
		return
	}
	ffmpeg := locate("ffmpeg.exe", "ffmpeg")

	section := ""
	if req.Portion && strings.TrimSpace(req.Start) != "" && strings.TrimSpace(req.End) != "" {
		section = "*" + strings.TrimSpace(req.Start) + "-" + strings.TrimSpace(req.End)
	}
	base := buildBase(req)

	dl := downloadsDir()
	if req.Action == "gif" {
		runGif(req, ytdlp, ffmpeg, section, base, dl)
		return
	}
	runClip(req, ytdlp, ffmpeg, section, base, dl)
}

// ---- filename: YYYYMMDD-HHMM-TitlePascal-SSSS-EEEE ------------------------

func buildBase(req *request) string {
	ts := time.Now().Format("20060102-1504") // local download time
	return ts + "-" + titleToName(req.Title, 40) + "-" + padTime(req.Start) + "-" + padTime(req.End)
}

// titleToName: whitespace separates words; all other non-alphanumerics are
// removed (so "Destiny's" -> "Destinys"); each word gets Capitalized-rest-lower;
// words joined with "_"; capped at max chars on a word boundary.
func titleToName(title string, max int) string {
	fields := strings.Fields(title)
	parts := make([]string, 0, len(fields))
	for _, w := range fields {
		var b strings.Builder
		for _, r := range w {
			if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') {
				b.WriteRune(r)
			}
		}
		s := b.String()
		if s == "" {
			continue
		}
		rs := []rune(strings.ToLower(s))
		rs[0] = unicode.ToUpper(rs[0])
		parts = append(parts, string(rs))
	}
	name := ""
	for _, p := range parts {
		cand := p
		if name != "" {
			cand = name + "_" + p
		}
		if len(cand) > max {
			break
		}
		name = cand
	}
	if name == "" {
		if len(parts) > 0 {
			name = parts[0]
			if len(name) > max {
				name = name[:max]
			}
		} else {
			name = "video"
		}
	}
	return name
}

// padTime: "0:15" -> "0015", "1:02" -> "0102", "15:20" -> "1520" (MMSS, each 2 digits).
func padTime(s string) string {
	sec := parseSeconds(s)
	return fmt.Sprintf("%02d%02d", sec/60, sec%60)
}

func parseSeconds(s string) int {
	s = strings.TrimSpace(s)
	if s == "" {
		return 0
	}
	parts := strings.Split(s, ":")
	total, mult := 0, 1
	for i := len(parts) - 1; i >= 0; i-- {
		n, _ := strconv.Atoi(strings.TrimSpace(parts[i]))
		total += n * mult
		mult *= 60
	}
	if total < 0 {
		total = 0
	}
	return total
}

func baseArgs(ffmpeg string) []string {
	args := []string{"--newline", "--no-warnings"}
	if ffmpeg != "" {
		args = append(args, "--ffmpeg-location", ffmpeg)
	}
	return args
}

func finishError(req *request, tail string) {
	if wasCancelled() {
		logEvent("CANCEL", req, "")
		send(response{Type: "cancelled", Msg: "Download cancelled."})
		return
	}
	logEvent("FAIL", req, "yt-dlp error: "+tail)
	send(response{Type: "error", Msg: "Download failed. Update yt-dlp (Update.bat) and retry."})
}

// clipFormatArgs picks streams + container for the requested format.
// mp4 prefers H.264/AAC (plays everywhere); webm/mkv keep higher-quality
// VP9/AV1/Opus; mp3 extracts audio only.
func clipFormatArgs(format string, mp3kbps int) []string {
	switch strings.ToLower(format) {
	case "webm":
		return []string{"-f", "bv*[ext=webm]+ba[ext=webm]/bv*+ba/b", "--merge-output-format", "webm"}
	case "mkv":
		return []string{"-f", "bv*+ba/b", "--merge-output-format", "mkv"}
	case "mp3":
		k := mp3kbps
		if k != 128 && k != 192 && k != 320 {
			k = 192
		}
		return []string{"-f", "ba/b", "-x", "--audio-format", "mp3", "--audio-quality", strconv.Itoa(k) + "K"}
	default: // mp4
		return []string{"-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b", "--merge-output-format", "mp4"}
	}
}

func runClip(req *request, ytdlp, ffmpeg, section, base, dl string) {
	send(response{Type: "started", Msg: "Downloading clip..."})
	args := baseArgs(ffmpeg)
	args = append(args, clipFormatArgs(req.Format, req.Mp3Kbps)...)
	if section != "" {
		args = append(args, "--download-sections", section, "--force-keyframes-at-cuts")
	}
	args = append(args, "-o", filepath.Join(dl, base+".%(ext)s"), req.URL)

	path, ok, tail := runAndStream(ytdlp, args, dl)
	if !ok {
		finishError(req, tail)
		return
	}
	logEvent("OK", req, path)
	send(response{Type: "done", Msg: "Clip saved to Downloads.", Path: path})
}

func runGif(req *request, ytdlp, ffmpeg, section, base, dl string) {
	if ffmpeg == "" {
		m := "ffmpeg required for GIFs. Run Update.bat or 'winget install ffmpeg'."
		logEvent("FAIL", req, m)
		send(response{Type: "error", Msg: m})
		return
	}
	fps, width, pal := req.FPS, req.Width, req.Palette
	if fps <= 0 {
		fps = 12
	}
	if width <= 0 {
		width = 480
	}
	if pal == "" {
		pal = "perframe"
	}

	send(response{Type: "started", Msg: "Downloading clip for GIF..."})
	tmp := filepath.Join(os.TempDir(), "cliplooper_tmp.mp4")
	os.Remove(tmp)

	args := baseArgs(ffmpeg)
	args = append(args, "-f", "bv*[height<=?720]/bv*/b")
	if section != "" {
		args = append(args, "--download-sections", section, "--force-keyframes-at-cuts")
	}
	args = append(args, "--recode-video", "mp4", "-o", tmp, req.URL)
	_, ok, tail := runAndStream(ytdlp, args, dl)
	if !ok {
		if m, _ := filepath.Glob(filepath.Join(os.TempDir(), "cliplooper_tmp.*")); len(m) > 0 && !wasCancelled() {
			tmp = m[0]
		} else {
			finishError(req, tail)
			return
		}
	}
	if _, err := os.Stat(tmp); err != nil {
		if m, _ := filepath.Glob(filepath.Join(os.TempDir(), "cliplooper_tmp.*")); len(m) > 0 {
			tmp = m[0]
		} else {
			finishError(req, "temp clip missing after download")
			return
		}
	}

	send(response{Type: "progress", Msg: "Converting to GIF...", Pct: "90"})
	gifPath := filepath.Join(dl, base+".gif")
	vf := fmt.Sprintf("fps=%d,scale=%d:-1:flags=lanczos", fps, width)
	var filter string
	if pal == "global" {
		filter = vf + ",split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse=dither=bayer:bayer_scale=5"
	} else {
		filter = vf + ",split[s0][s1];[s0]palettegen=stats_mode=single[p];[s1][p]paletteuse=new=1:dither=bayer:bayer_scale=5"
	}
	cmd := exec.Command(ffmpeg, "-y", "-i", tmp, "-vf", filter, "-loop", "0", gifPath)
	hideWindow(cmd)
	setCur(cmd)
	errOut, _ := cmd.CombinedOutput()
	clearCur()
	if _, err := os.Stat(gifPath); err != nil {
		if wasCancelled() {
			logEvent("CANCEL", req, "")
			send(response{Type: "cancelled", Msg: "Download cancelled."})
			return
		}
		logEvent("FAIL", req, "ffmpeg: "+lastLines(string(errOut), 3))
		send(response{Type: "error", Msg: "GIF conversion failed (see cliplooper.log)."})
		return
	}
	os.Remove(tmp)
	logEvent("OK", req, gifPath)
	send(response{Type: "done", Msg: "GIF saved to Downloads.", Path: gifPath})
}

// runAndStream runs yt-dlp, forwards progress %, returns (finalPath, ok, tail).
func runAndStream(ytdlp string, args []string, fallbackDir string) (string, bool, string) {
	cmd := exec.Command(ytdlp, args...)
	hideWindow(cmd)
	stdout, _ := cmd.StdoutPipe()
	cmd.Stderr = cmd.Stdout
	if err := cmd.Start(); err != nil {
		return "", false, "could not start yt-dlp: " + err.Error()
	}
	setCur(cmd)
	defer clearCur()

	finalPath := ""
	tail := make([]string, 0, 48)
	sc := bufio.NewScanner(stdout)
	sc.Buffer(make([]byte, 1024*1024), 1024*1024)
	lastPct := ""
	for sc.Scan() {
		line := sc.Text()
		tail = append(tail, line)
		if len(tail) > 40 {
			tail = tail[1:]
		}
		if m := destRe.FindStringSubmatch(line); m != nil {
			finalPath = strings.TrimSpace(m[1])
		}
		if strings.Contains(line, "[download]") {
			if m := pctRe.FindStringSubmatch(line); m != nil && m[1] != lastPct {
				lastPct = m[1]
				send(response{Type: "progress", Pct: m[1], Msg: "Downloading " + m[1] + "%"})
			}
		}
	}
	err := cmd.Wait()
	if finalPath == "" {
		finalPath = fallbackDir
	}
	if err != nil {
		return finalPath, false, lastLines(strings.Join(tail, "\n"), 4)
	}
	return finalPath, true, ""
}

func lastLines(s string, n int) string {
	lines := strings.Split(strings.TrimRight(s, "\n"), "\n")
	if len(lines) > n {
		lines = lines[len(lines)-n:]
	}
	return strings.Join(lines, " | ")
}
