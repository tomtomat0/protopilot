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
    app = next(d for d in (Path(t) / ("Protopilot" if win else "protopilot")).glob("app-*"))
    py, lua = app / "python" / ("python.exe" if win else "bin/python3"), app / "lua" / ("lua54.exe" if win else "lua5.4")
    print(subprocess.run([str(lua), "-v"], capture_output=True, text=True).stdout.strip(), flush=True)
    r = subprocess.run([str(py), "-c", "import sqlite3, ctypes, lzma, zlib, hashlib, http.server, ssl, sys; print(sys.version)"], cwd=app)
    bad = r.returncode
    for f in sys.argv[2:] or ("test_suite.py", "test_replay.py", "test_land.py", "test_window.py"):
        r = subprocess.run([str(py), "-W", "ignore", str(here / f)], env=dict(env, PROTOPILOT_LUA_EXE=str(lua), PYTHONUTF8="1"), cwd=here.parent)
        print("%s: %s" % (f, "ok" if r.returncode == 0 else "FAILED"), flush=True)
        bad = bad or r.returncode
sys.exit(bad)
