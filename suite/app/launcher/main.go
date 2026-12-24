// Protopilot as one file: the program, a Python and a Lua are packed inside. The first start unpacks them (a few seconds), then it only starts the program.
//
//	Windows: %LOCALAPPDATA%\Protopilot\app-<number>     Linux: ~/.local/share/protopilot/app-<number>
//
// The number belongs to the content, so a new version gets a folder of its own; folders of older versions are removed.
package main

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	_ "embed"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
)

//go:embed payload.zip
var payload []byte

func base() (string, error) {
	h, err := os.UserHomeDir()
	if runtime.GOOS == "windows" {
		if d := os.Getenv("LOCALAPPDATA"); d != "" {
			return filepath.Join(d, "Protopilot"), nil
		}
		return filepath.Join(h, "AppData", "Local", "Protopilot"), err
	}
	if d := os.Getenv("XDG_DATA_HOME"); d != "" {
		return filepath.Join(d, "protopilot"), nil
	}
	return filepath.Join(h, ".local", "share", "protopilot"), err
}

func unpack(to string) error {
	z, err := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
	if err != nil {
		return err
	}
	for _, f := range z.File {
		p := filepath.Join(to, filepath.FromSlash(f.Name))
		if !strings.HasPrefix(p, to+string(os.PathSeparator)) {
			return errors.New("bad name in the package: " + f.Name)
		}
		if strings.HasSuffix(f.Name, "/") {
			continue
		}
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			return err
		}
		if err := write(f, p); err != nil {
			return err
		}
	}
	return nil
}

func write(f *zip.File, p string) error {
	r, err := f.Open()
	if err != nil {
		return err
	}
	defer r.Close()
	mode := os.FileMode(0o644)
	if f.Mode()&0o100 != 0 {
		mode = 0o755
	}
	w, err := os.OpenFile(p, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, mode)
	if err != nil {
		return err
	}
	if _, err = io.Copy(w, r); err != nil {
		w.Close()
		return err
	}
	return w.Close()
}

// ready returns the folder with the unpacked program. It is unpacked beside its place and then renamed: a start that was cut off leaves nothing half done.
func ready() (string, error) {
	b, err := base()
	if err != nil {
		return "", err
	}
	name := fmt.Sprintf("app-%x", sha256.Sum256(payload))[:16]
	dir := filepath.Join(b, name)
	if _, err := os.Stat(filepath.Join(dir, "protopilot_app.py")); err == nil {
		return dir, nil
	}
	if err := os.MkdirAll(b, 0o755); err != nil {
		return "", err
	}
	tmp, err := os.MkdirTemp(b, "new-app-")
	if err != nil {
		return "", err
	}
	defer os.RemoveAll(tmp)
	if err := unpack(tmp); err != nil {
		return "", err
	}
	if err := os.Rename(tmp, dir); err != nil {
		if _, e := os.Stat(filepath.Join(dir, "protopilot_app.py")); e != nil { // (not another start that was faster)
			return "", err
		}
	}
	old, _ := filepath.Glob(filepath.Join(b, "app-*"))
	for _, o := range old {
		if o == dir || len(filepath.Base(o)) != 16 {
			continue
		}
		if _, err := os.Stat(filepath.Join(o, "protopilot_app.py")); err == nil {
			// renamed first: that fails while the older version still runs, and then it stays whole
			if g := o + "-old"; os.Rename(o, g) == nil {
				os.RemoveAll(g)
			}
		}
	}
	return dir, nil
}

func main() {
	dir, err := ready()
	if err != nil {
		tell("Protopilot could not be unpacked: " + err.Error() + "\n\nIs the disk full?")
		os.Exit(1)
	}
	py, lua := filepath.Join(dir, "python", "bin", "python3"), filepath.Join(dir, "lua", "lua5.4")
	if runtime.GOOS == "windows" {
		py, lua = filepath.Join(dir, "python", "pythonw.exe"), filepath.Join(dir, "lua", "lua54.exe")
		if len(os.Args) > 1 {
			py = filepath.Join(dir, "python", "python.exe")
		}
	}
	c := exec.Command(py, append([]string{"-I", "protopilot_app.py"}, os.Args[1:]...)...)
	c.Dir = dir
	for _, e := range os.Environ() { // (settings of another Python on this computer must not reach this one)
		if !strings.HasPrefix(strings.ToUpper(e), "PYTHON") {
			c.Env = append(c.Env, e)
		}
	}
	c.Env = append(c.Env, "PROTOPILOT_LUA_EXE="+lua)
	err = run(c)
	var x *exec.ExitError
	if errors.As(err, &x) {
		os.Exit(x.ExitCode())
	}
	if err != nil {
		tell("Protopilot did not start: " + err.Error())
		os.Exit(1)
	}
}
