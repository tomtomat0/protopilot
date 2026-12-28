#!/usr/bin/env python3
"""Builds the download for players: this program with the engine, the autopilots, the simulators and the part tables in one folder and one zip.
  python3 make_package.py OUTPUT_FOLDER"""
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(ROOT / "importer")]
from ppsuite import VERSION  # noqa: E402

NAME = "Protopilot"
STARTERS = ("start.sh", "Start on Mac.command", "Protopilot.desktop")


def personal():
    import importlib.util
    s = importlib.util.spec_from_file_location("importer_package", ROOT / "importer" / "make_package.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m.personal()


def collect():
    F = {n: HERE / n for n in ("protopilot_app.py", "README.md", "Start on Windows.bat") + STARTERS}

    def tree(base, to, kinds, skip=()):
        for p in sorted(base.rglob("*")):
            r = p.relative_to(base)
            if p.is_file() and p.suffix in kinds and not {"__pycache__", "tests", "craft"} & set(r.parts) and not any(re.match(s, p.name) for s in skip):
                F[to + r.as_posix()] = p
    subprocess.run([sys.executable, str(ROOT / "tools" / "book" / "page.py")], check=True)      # the manual with its pictures, fresh
    F["Manual.html"] = ROOT / "Manual.html"
    F["LICENSE.txt"] = ROOT / "LICENSE"
    tree(HERE / "ppsuite", "ppsuite/", (".py", ".lua", ".gz"))
    tree(HERE / "web", "web/", (".html", ".css", ".js", ".svg"))
    tree(ROOT / "importer" / "ppimport", "engine/ppimport/", (".py", ".html", ".css", ".js", ".lua", ".json", ".class", ".java"))
    for n in ("fms.lua", "mcdu.lua", "setup.lua", "startup.lua", "clone.lua"):
        F["engine/protopilot/" + n] = ROOT / "src" / n
    for p in sorted((ROOT / "src").glob("pp_*.*")):      # the add-ons of the flight computer
        if p.suffix in (".lua", ".dat"):
            F["engine/protopilot/" + p.name] = p
    tree(ROOT / "suite" / "ground", "ground/", (".lua", ".txt", ".md", ".dat"), (r"test", "sim", "run"))
    for to in ("ground/", "hover/"):      # both speak to the aircraft by radio
        F[to + "pp_radio.lua"] = ROOT / "src" / "pp_radio.lua"
    for n in ("clone.lua", "pp_voice.lua", "pp_voice.dat", "pp_hud.lua"):
        F["hover/" + n] = ROOT / "src" / n
    F["engine/ppimport/lua/harness.lua"] = ROOT / "tools" / "sim" / "harness.lua"
    tree(ROOT / "suite" / "parts", "parts/", (".json", ".lua"))
    tree(ROOT / "suite" / "hover", "hover/", (".lua",), (r"run\d", "dbg", "mkcraft", "mock", "test", "uitest", "uimap", "uizone", "calm", "power", "mkwild", "trips", "fails", "maplib", "scen"))
    return F


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else HERE / "dist").resolve()
    F = collect()
    missing = [n for n, p in F.items() if not p.is_file()]
    if missing:
        sys.exit("NOT BUILT, missing: " + ", ".join(missing))
    chk = HERE.parents[1] / "tools" / "globcheck.sh"      # a name used that does not exist (a local used above its own line)
    if chk.is_file() and os.name != "nt" and shutil.which("luac5.4"):
        r = subprocess.run([str(chk)] + [str(p) for n, p in F.items() if n.endswith(".lua") and not {"sim", "tests", "importer"} & set(p.parts)], capture_output=True, text=True)
        if r.returncode:
            sys.exit("NOT BUILT, unknown names:\n" + "\n".join(l for l in r.stdout.splitlines() if "no unknown" not in l))
    data, look = {n: p.read_bytes() for n, p in F.items()}, personal()
    bad = ["%s: %s" % (n, m.group(0)) for n, b in data.items() if not n.endswith(".gz") for m in [look.search(b.decode("utf-8", "replace"))] if m]
    if bad:
        sys.exit("NOT BUILT, this looks like personal data:\n  " + "\n  ".join(bad[:20]))
    folder = out / NAME
    if folder.exists():
        if not (folder / "protopilot_app.py").is_file():
            sys.exit("NOT BUILT: %s is there and was not made by this script" % folder)
        shutil.rmtree(folder)
    out.mkdir(parents=True, exist_ok=True)
    zp = out / ("%s-%s.zip" % (NAME, VERSION))
    with zipfile.ZipFile(zp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for n, b in sorted(data.items()):
            p, run = folder / n, n in STARTERS
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(b)
            p.chmod(0o755 if run else 0o644)
            i = zipfile.ZipInfo(NAME + "/" + n, (2026, 1, 1, 0, 0, 0))      # no times of this computer
            i.create_system, i.external_attr, i.compress_type = 3, (0o100755 if run else 0o100644) << 16, zipfile.ZIP_DEFLATED
            z.writestr(i, b)
    print("Built %s and %s (%d files, %d KB)" % (folder, zp, len(data), zp.stat().st_size // 1024))


if __name__ == "__main__":
    main()
