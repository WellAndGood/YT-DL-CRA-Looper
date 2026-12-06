//go:build windows

package main

import (
	"os"
	"os/exec"
	"strconv"
	"syscall"
)

// hideWindow stops a console window from flashing when we launch yt-dlp/ffmpeg.
func hideWindow(cmd *exec.Cmd) {
	cmd.SysProcAttr = &syscall.SysProcAttr{
		HideWindow:    true,
		CreationFlags: 0x08000000, // CREATE_NO_WINDOW
	}
}

// killTree terminates the whole process tree (yt-dlp may spawn ffmpeg children),
// so a cancel actually stops everything.
func killTree(p *os.Process) {
	_ = exec.Command("taskkill", "/F", "/T", "/PID", strconv.Itoa(p.Pid)).Run()
}
