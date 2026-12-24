//go:build !windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"syscall"
)

func tell(s string) {
	fmt.Fprintln(os.Stderr, s)
	for _, c := range [][]string{{"zenity", "--error", "--no-markup", "--text=" + s}, {"kdialog", "--error", s}, {"notify-send", "Protopilot", s}} {
		if exec.Command(c[0], c[1:]...).Run() == nil {
			return
		}
	}
}

// run becomes the program: no second process that would have to be ended too
func run(c *exec.Cmd) error {
	if err := os.Chdir(c.Dir); err != nil {
		return err
	}
	return syscall.Exec(c.Path, c.Args, c.Env)
}
