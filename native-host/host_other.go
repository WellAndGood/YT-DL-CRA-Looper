//go:build !windows

package main

import (
	"os"
	"os/exec"
)

func hideWindow(cmd *exec.Cmd) {}

func killTree(p *os.Process) { _ = p.Kill() }
