#!/usr/bin/env python3
"""Builds Protopilot as one file that needs nothing installed: the program, a Python and a Lua packed into a small starter (launcher/, needs Go).
  python3 make_exe.py OUTPUT_FILE --python FOLDER --lua FILE [--windows]
FOLDER: an unpacked Python (python-build-standalone, "install_only_stripped"); FILE: a Lua 5.4 for the same system. GitHub does this by itself: .github/workflows/build.yml"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SKIP = re.compile(r"(^|/)(__pycache__|test|tests|idlelib|tkinter|turtledemo|ensurepip|lib2to3|site-packages|include|share|libs|tcl|tcl8.*|tk8.*|tcl9.*|tk9.*|itcl.*|thread[0-9].*|pkgconfig|config-3.*|Scripts)(/|$)"
                  r"|(^|/)(_tkinter|_test|_ctypes_test|_xxtest|xxlimited|tcl8|tk8|tcl9|tk9|libtcl|libtk|libpython|turtle)[^/]*$|\.(pdb|a|pyc|h)$")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("out", type=Path)
    p.add_argument("--python", type=Path, required=True)
    p.add_argument("--lua", type=Path, required=True)
    p.add_argument("--windows", action="store_true")
    a = p.parse_args()
    with tempfile.TemporaryDirectory() as t:
        subprocess.run([sys.executable, str(HERE / "make_package.py"), t], check=True)
        app, F = Path(t) / "Protopilot", {}
        for f in app.rglob("*"):
            if f.is_file() and f.suffix not in (".bat", ".command", ".sh", ".desktop"):
                F[f.relative_to(app).as_posix()] = (f, False)
        root = a.python.resolve()
        need = root / ("python.exe" if a.windows else "bin/python3")
        if not need.exists():
            sys.exit("NOT BUILT: there is no %s" % need)
        for f in root.rglob("*"):
            r = f.relative_to(root).as_posix()
            if not f.is_file() or SKIP.search(r) or r.startswith("bin/") and r != "bin/python3":      # (python3 is a link: its content goes in)
                continue
            F["python/" + r] = (f, os.access(f, os.X_OK) and not a.windows)
        F["lua/lua54.exe" if a.windows else "lua/lua5.4"] = (a.lua, True)
        lic = HERE.parent.parent / "THIRD-PARTY.md"
        if lic.exists():
            F["THIRD-PARTY.md"] = (lic, False)
        if not any(re.fullmatch(r"python/(.*/)?LICENSE\.txt", n) for n in F):
            sys.exit("NOT BUILT: the licence of Python is missing")
        pay = HERE / "launcher" / "payload.zip"
        try:
            with zipfile.ZipFile(pay, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
                for n, (f, run) in sorted(F.items()):
                    i = zipfile.ZipInfo(n, (2026, 1, 1, 0, 0, 0))
                    i.create_system, i.external_attr, i.compress_type = 3, (0o100755 if run else 0o100644) << 16, zipfile.ZIP_DEFLATED
                    z.writestr(i, f.read_bytes())
            env = dict(os.environ, CGO_ENABLED="0", GOOS="windows" if a.windows else "linux", GOFLAGS="-trimpath")
            a.out.resolve().parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(["go", "build", "-ldflags", "-s -w" + (" -H windowsgui" if a.windows else ""), "-o", str(a.out.resolve()), "."], cwd=HERE / "launcher", env=env, check=True)
        finally:
            pay.unlink(missing_ok=True)
    print("Built %s (%d files inside, %.1f MB)" % (a.out, len(F), a.out.stat().st_size / 1e6))


if __name__ == "__main__":
    main()
