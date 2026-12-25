#!/usr/bin/env python3
"""Builds the download for players: one folder and one zip.   python3 make_package.py [OUT_FOLDER] [--lua FOLDER]
OUT_FOLDER: default importer/dist. --lua: where fms.lua, mcdu.lua, setup.lua, startup.lua are taken from (default ../src).
Stops if a file names this computer, its user or a place on its disk."""
import argparse
import getpass
import re
import shutil
import socket
import subprocess
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
from ppimport import VERSION  # noqa: E402

NAME = "Protopilot-Import"
START = ROOT / "suite" / "app"      # the start files are the same as those of the suite


def starter(name):
    s = (START / name).read_bytes().decode("ascii").replace("\r\n", "\n")
    return s.replace("protopilot_app.py", "protopilot_import.py").replace("Protopilot", "Protopilot Import")


def personal():
    """Texts that must not be in the download"""
    words = [r"(?-i:/home/\w)", r"/Users/\w", r"/mnt/\w", r"/media/\w", r"[A-Za-z]:\\+Users\\+\w", r"/tmp/\w+-\d"]
    for w in {getpass.getuser(), Path.home().name, socket.gethostname().split(".")[0]}:
        if len(w) > 3 and w.lower() not in ("user", "root", "player", "localhost", "minecraft", "admin", "runner", "runneradmin"):
            words.append(r"\b" + re.escape(w) + r"\b")
    return re.compile("|".join(words), re.I)


def main():
    ap = argparse.ArgumentParser(description="Builds the download for players.")
    ap.add_argument("out", nargs="?", default=str(HERE / "dist"))
    ap.add_argument("--lua", default=str(ROOT / "src"))
    a = ap.parse_args()
    out, lua = Path(a.out).resolve(), Path(a.lua).resolve()
    guide = next((p for p in (lua / "Manual.html", ROOT / "Manual.html", ROOT / "protopilot" / "Manual.html") if p.is_file()), None)
    files = {"protopilot_import.py": HERE / "protopilot_import.py", "README.md": HERE / "README.md"}
    for p in sorted((HERE / "ppimport").rglob("*")):
        if p.is_file() and "__pycache__" not in p.parts and p.suffix in (".py", ".html", ".css", ".js", ".lua", ".json", ".class", ".java"):
            files[p.relative_to(HERE).as_posix()] = p
    for n in ("fms.lua", "mcdu.lua", "setup.lua", "startup.lua", "clone.lua"):
        files["protopilot/" + n] = lua / n
    for p in sorted(lua.glob("pp_*.*")):      # the add-ons
        if p.suffix in (".lua", ".dat"):
            files["protopilot/" + p.name] = p
    if guide:
        files["protopilot/Manual.html"] = guide
    files["ppimport/lua/harness.lua"] = ROOT / "tools" / "sim" / "harness.lua"
    missing = [n for n, p in files.items() if not p.is_file()] + ["ppimport/%s.py" % n for n in ("reader", "analyze", "tune") if not (HERE / "ppimport" / (n + ".py")).is_file()]
    if missing:
        sys.exit("NOT BUILT, missing: " + ", ".join(missing))
    data = {n: p.read_bytes() for n, p in files.items()}
    data["Start on Windows.bat"] = starter("Start on Windows.bat").replace("\n", "\r\n").encode("ascii")
    data["start.sh"] = data["Start on Mac.command"] = starter("start.sh").encode("ascii")
    bad, look = [], personal()
    for n, b in data.items():
        for i, line in enumerate(b.decode("utf-8", "replace").splitlines(), 1):
            m = look.search(line)
            if m:
                bad.append("%s:%d: %s" % (n, i, line[max(0, m.start() - 30):m.end() + 30].strip()))
    if bad:
        sys.exit("NOT BUILT, this looks like personal data:\n  " + "\n  ".join(bad[:20]))
    for n in data:
        if n.endswith(".py"):
            compile(data[n], n, "exec")
        elif n.endswith(".lua") and shutil.which("luac"):
            r = subprocess.run(["luac", "-p", str(files[n])], capture_output=True, text=True)
            if r.returncode:
                sys.exit("NOT BUILT, error in %s:\n%s" % (n, r.stderr))
    folder, zp = out / NAME, out / ("%s-%s.zip" % (NAME, VERSION))
    if folder.exists():
        if not (folder / "protopilot_import.py").is_file():
            sys.exit("NOT BUILT: %s is there and was not made by this script" % folder)
        shutil.rmtree(folder)
    for n, b in data.items():
        p = folder / n
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b)
        if n.endswith((".sh", ".command")):
            p.chmod(0o755)
    with zipfile.ZipFile(zp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for n, b in sorted(data.items()):
            i = zipfile.ZipInfo(NAME + "/" + n, (2026, 1, 1, 0, 0, 0))      # no times of this computer
            i.create_system = 3
            i.external_attr = (0o100755 if n.endswith((".sh", ".command")) else 0o100644) << 16
            i.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(i, b)
    print("Built %s\n      %s (%d files, %d KB)" % (folder, zp, len(data), zp.stat().st_size // 1024))


if __name__ == "__main__":
    main()
