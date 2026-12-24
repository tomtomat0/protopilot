"""What the program remembers on this computer: corrections per aircraft, what was installed, backups. Never inside a Minecraft folder."""
import gzip
import hashlib
import json
import os
import sys
import tempfile
import zlib
from pathlib import Path


def home():
    if os.environ.get("PROTOPILOT_DATA"):
        return Path(os.environ["PROTOPILOT_DATA"])
    h = Path.home()
    if sys.platform.startswith("win"):
        return Path(os.environ.get("LOCALAPPDATA") or h / "AppData" / "Local") / "Protopilot"
    if sys.platform == "darwin":
        return h / "Library" / "Application Support" / "Protopilot"
    return Path(os.environ.get("XDG_DATA_HOME") or h / ".local" / "share") / "protopilot"


def key(src):
    return hashlib.sha256(("%s|%s" % (os.path.realpath(str(src.get("path") or "")), src.get("id") or "")).encode("utf-8", "replace")).hexdigest()[:24]


def _file(src):
    return home() / "aircraft" / (key(src) + ".json")


def load(src):
    try:
        d = json.loads(_file(src).read_text(encoding="utf-8"))
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def save(src, **k):
    """Adds to what is known about this aircraft. A full disk must not stop the program: then it is not remembered."""
    d = dict(load(src), **k)
    p = _file(src)
    try:
        p.parent.mkdir(parents=True, exist_ok=True)
        fd, t = tempfile.mkstemp(dir=p.parent, suffix=".part")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(d, f)
        os.replace(t, p)
    except OSError:
        pass
    return d


def prefs(**k):
    """What the player likes, for all aircraft. Without arguments: what is known"""
    p = home() / "prefs.json"
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
        d = d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        d = {}
    if k:
        d = {n: v for n, v in dict(d, **k).items() if v is not None}
        try:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(json.dumps(d), encoding="utf-8")
        except OSError:
            pass
    return d


def quick(name, data=None, most=600):
    """Pictures and lists of schematics that have not changed since, so that a big folder opens at once the next time. data None: what is there, or None.
    Only for speed: nothing is lost when it is deleted."""
    d = home() / "quick"
    p = d / (hashlib.sha256(name.encode("utf-8", "replace")).hexdigest()[:24] + ".gz")
    try:
        if data is None:
            return json.loads(gzip.decompress(p.read_bytes()).decode("utf-8"))
        d.mkdir(parents=True, exist_ok=True)
        fd, t = tempfile.mkstemp(dir=d, suffix=".part")
        with os.fdopen(fd, "wb") as f:
            f.write(gzip.compress(json.dumps(data).encode("utf-8"), 3))
        os.replace(t, p)
        L = list(d.iterdir())
        if len(L) > most:      # the oldest go
            for q in sorted(L, key=lambda q: q.stat().st_mtime)[:len(L) - most * 3 // 4]:
                q.unlink()
    except (OSError, ValueError, EOFError, zlib.error):
        return None
    return data


def clean_fix(q):
    """Corrections as the page sends them; anything else is dropped"""
    q = q if isinstance(q, dict) else {}
    out = {}
    if q.get("forward") in ("north", "south", "east", "west"):
        out["forward"] = q["forward"]
    if q.get("kind") in ("plane", "heli", "multi", "vtol", "airship"):
        out["kind"] = q["kind"]
    P = {}
    for k, v in (q.get("parts") or {}).items() if isinstance(q.get("parts"), dict) else []:
        try:
            pos = [int(c) for c in str(k).split(",")]
        except ValueError:
            continue
        if len(pos) != 3 or not isinstance(v, dict) or len(P) >= 300:
            continue
        w = {n: True for n in ("ignore", "flip", "tiltBack") if v.get(n) is True}
        if isinstance(v.get("max"), (int, float)) and not isinstance(v["max"], bool) and 0 < v["max"] < 1e8:
            w["max"] = float(v["max"])
        c = v.get("ctl")
        if isinstance(c, dict):
            t = {n: str(c[n])[:80] for n in ("per", "call", "side", "unit") if c.get(n)}
            for n in ("lo", "hi"):
                if isinstance(c.get(n), (int, float)) and not isinstance(c[n], bool):
                    t[n] = c[n]
            if c.get("inv") is True:
                t["inv"] = True
            if isinstance(c.get("link"), list) and len(c["link"]) == 2:
                t["link"] = [str(x)[:80] for x in c["link"]]
            if t:
                w["ctl"] = t
        if w:
            P["%d,%d,%d" % tuple(pos)] = w
    if P:
        out["parts"] = P
    return out
