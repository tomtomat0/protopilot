"""Starts the one-file program like a player would, waits for its page, starts it again, and runs the program's own tests with the Python and the Lua inside.   python3 try_exe.py FILE"""
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

exe, win = Path(sys.argv[1]).resolve(), os.name == "nt"
here = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
    env = dict(os.environ, LOCALAPPDATA=t, XDG_DATA_HOME=t)
    for n in ("first start", "second start"):
        t0, page, log = time.time(), None, Path(t) / "out.txt"
        with open(log, "wb") as o:
            p = subprocess.Popen([str(exe), "--no-browser", "--port", "8794"], env=env, stdout=o, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
        while time.time() - t0 < 90 and p.poll() is None and not page:
            time.sleep(0.2)
            m = re.search(r"http://\S+", log.read_text("utf-8", "replace"))
            page = m and m.group(0)
        if not page:
            sys.exit("%s: no page after %.0f s: %s" % (n, time.time() - t0, log.read_text("utf-8", "replace")))
        b = urllib.request.urlopen(page, timeout=20).read()
        assert b"<title>Protopilot" in b, b[:300]
        print("%s: page after %.1f s, %d bytes" % (n, time.time() - t0, len(b)), flush=True)
        if win:
            subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
        else:
            p.terminate()
        p.wait(20)
        time.sleep(1)
    if win:      # a real double click: a window with that title appears; closing it ends the program
        ps = lambda c: subprocess.run(["powershell", "-NoProfile", "-Command", c], capture_output=True, text=True).stdout.strip()
        mine = "Get-Process | Where-Object { $_.MainWindowTitle -like '*Protopilot*' } | "
        p, t0, w = subprocess.Popen([str(exe)], env=env, stdin=subprocess.DEVNULL), time.time(), ""
        while time.time() - t0 < 60 and not w and p.poll() is None:
            time.sleep(1)
            w = ps(mine + "ForEach-Object { $_.ProcessName + ' | ' + $_.MainWindowTitle }")
        print("double click: window after %.0f s: %s" % (time.time() - t0, w or "NONE, program " + ("ended with %s" % p.poll() if p.poll() is not None else "still runs")), flush=True)
        if not w:
            print(ps("Get-CimInstance Win32_Process -Filter \"Name='msedge.exe' or Name='chrome.exe'\" | ForEach-Object { $_.CommandLine.Substring(0, [Math]::Min(300, $_.CommandLine.Length)) }")[:3000])
            sys.exit("no window")
        time.sleep(3)
        ps(mine + "ForEach-Object { $_.CloseMainWindow() }")
        try:
            print("window closed: the program ended by itself with %s" % p.wait(30), flush=True)
        except subprocess.TimeoutExpired:
            subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
            sys.exit("the program still runs after its window was closed")
    app = next(d for d in (Path(t) / ("Protopilot" if win else "protopilot")).glob("app-*"))
    py, lua = app / "python" / ("python.exe" if win else "bin/python3"), app / "lua" / ("lua54.exe" if win else "lua5.4")
    print(subprocess.run([str(lua), "-v"], capture_output=True, text=True).stdout.strip(), flush=True)
    r = subprocess.run([str(py), "-c", "import sqlite3, ctypes, lzma, zlib, hashlib, http.server, ssl, sys; print(sys.version)"], cwd=app)
    bad = r.returncode
    imp = here.parent.parent.parent / "importer" / "tests"      # reading aircraft, tuning planes in the simulator
    run = []
    for f in sys.argv[2:] or [here / ("test_%s.py" % n) for n in ("suite", "replay", "land", "window", "wings_app")] + sorted(imp.glob("test_*.py")):      # four at the same time
        while sum(q.poll() is None for _, _, q in run) >= 4:
            time.sleep(0.5)
        o = open(Path(t) / (Path(f).name + ".log"), "w+b")
        run.append((f, o, subprocess.Popen([str(py), "-W", "ignore", str(here / f)], env=dict(env, PROTOPILOT_LUA_EXE=str(lua), PYTHONUTF8="1"), cwd=(here / f).parent.parent, stdout=o, stderr=subprocess.STDOUT)))
    end = time.time() + 600
    for f, o, p in run:
        try:
            c = p.wait(max(end - time.time(), 1))
        except subprocess.TimeoutExpired:
            p.kill()
            c = p.wait() or 1
        o.seek(0)
        x = o.read().decode("utf-8", "replace")
        o.close()
        print("%s: %s" % (Path(f).name, "ok, " + " ".join(x.split("\n")[-4:]).strip() if c == 0 else "FAILED\n" + x[-6000:]), flush=True)
        bad = bad or c
sys.exit(bad)
