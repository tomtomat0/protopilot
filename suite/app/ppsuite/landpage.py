"""The page "Map of the land": which worlds and servers there are, pieces of the map, the file for the flight computer, places for a runway."""
import base64
import hashlib
import math
import re
import sys
import threading
import time
from array import array
from pathlib import Path

from ppimport import app_find
from ppimport.app_server import Say

from . import after, heights, install, measure, store, strips

FILE = "heights.dat"
WIDE = 12000      # blocks: so much is searched for a runway at a time


class Pages:
    """The requests of that page; a part of server.App"""

    def __init__(self):
        self.lands, self.shown, self.maps = {}, {}, {}
        self.landlock = threading.Lock()

    def close_lands(self):
        with self.landlock:
            for L in self.shown.values():
                L.close()
            self.shown = {}

    # ---- what there is
    def do_lands(self, q):
        """Every game folder with its worlds and servers"""
        out = []
        for p in app_find.find_places() if not q.get("path") else [{"path": app_find.clean_path(q["path"]), "name": Path(app_find.clean_path(q["path"])).name}]:
            g = app_find.game_dir(p["path"])
            S = heights.together(heights.sources(g, area=False)) if g else []
            for s in S:
                s["id"] = hashlib.sha256((s["kind"] + "|" + (s["world"] or s["path"])).encode("utf-8", "replace")).hexdigest()[:16]
                self.lands[s["id"]] = s
            if S:
                out.append({"name": p["name"], "sources": [{k: s[k] for k in ("id", "name", "kind", "how", "time")} for s in S]})
        out.sort(key=lambda p: -max(s["time"] for s in p["sources"]))
        return {"games": out, "first": heights.FIRST}

    def land(self, q):
        s = self.lands.get(str(q.get("id")))
        if not s:
            raise Say("This land is no longer known. Choose it again.", 404)
        with self.landlock:
            L = self.shown.pop(q["id"], None)
            if not L:
                try:
                    L = heights.Land(s, helpers=1)
                except heights.LandError as e:
                    raise Say(str(e))
                L.lock = threading.Lock()
            self.shown[q["id"]] = L
            for old in list(self.shown)[:-2]:
                o = self.shown.pop(old)
                with o.lock:
                    o.close()
        return s, L

    def runways(self, s):
        """[{"computer": number or None, "runways": [...], "time"}] : the airports that the aircraft of this world know, or the file that was dropped here for a server"""
        out = []
        if s["world"]:
            for f in [f for n in ("airports.txt", "hover_cfg.txt") for f in Path(s["world"]).glob("computercraft/computer/*/" + n)]:
                try:
                    if f.is_symlink() or not f.parent.name.isdigit() or f.stat().st_size > 2000000:
                        continue
                    t, pad = after.table(f.read_text(encoding="utf-8", errors="replace")), f.name == "hover_cfg.txt"
                    R = measure.pads(t) if pad else measure.airports(t)
                    if R or pad or (f.parent / "fms.lua").is_file():
                        out.append({"computer": int(f.parent.name), "runways": R, "time": int(f.stat().st_mtime)})
                except OSError:
                    continue
        R = store.load({"path": s["world"] or s["path"], "id": "land"}).get("runways")
        if isinstance(R, list) and R:
            out.append({"computer": None, "runways": [r for r in R if isinstance(r, dict)], "time": 0})
        out.sort(key=lambda c: -c["time"])
        return out

    def length(self, q):
        """How long a runway the open aircraft needs, or None"""
        if not q.get("open"):
            return None
        try:
            k = store.load(self.job(q["open"], "open").task["source"])
        except Say:
            return None
        N = [(k.get(n) or {}).get("numbers") or {} for n in ("tuned", "installed")]
        t = self.jobs.get(str(q.get("tuned")))
        if t and t.task["cmd"] == "tune" and t.state == "done":
            N.insert(0, t.result.get("raw") or {})
        for n in N:
            v = [n[w] for w in ("runwayNeeded", "firstFlightRunway") if isinstance(n.get(w), (int, float)) and math.isfinite(n[w])]
            if v:
                return int(math.ceil(max(v) / 50) * 50)
        return None

    def do_land(self, q):
        s, L = self.land(q)
        with L.lock:
            L.fresh()
            m = L.middle()
            out = {k: s[k] for k in ("id", "name", "kind", "how", "time")}
            out.update(known=bool(m), first=heights.FIRST, bad=L.bad)
            if m:
                h = L.highest(limit=2.5)
                out.update(middle=m, box=L.box(), km2=round(L.r.area(), 1), top=h and {"y": h[0], "x": h[1], "z": h[2], "sure": h[3]}, rough=L.r.levels)
                out["known"] = bool(h or out["km2"])      # (files with nothing in them)
        out["computers"] = self.runways(s)
        out["runway"] = self.length(q)
        out["open"] = bool(s["world"]) and install.in_use(s["world"]) != "free"
        return out

    def do_landtiles(self, q):
        """Pieces of the map: heights of 64 x 64 columns, little numbers first"""
        s, L = self.land(q)
        l = q.get("l")
        if not isinstance(l, int) or isinstance(l, bool) or not 0 <= l <= 9:
            raise Say("Bad request")
        out = []
        for t in (q.get("tiles") or [])[:12]:
            if not (isinstance(t, list) and len(t) == 2 and all(isinstance(v, int) and not isinstance(v, bool) and abs(v) < 1 << 24 for v in t)):
                raise Say("Bad request")
            more = False
            with L.lock:
                try:
                    if q.get("quick") and isinstance(L.r, heights.Both):      # first what is there at once, the region files a moment later
                        T = L.tiles.get((l, *t)) or L.r.d.tile(l, *t)
                        w = heights.N << l
                        more = (not T or heights.NONE in T.top) and (l, *t) not in L.tiles and bool(L.r.r.have(l, t[0] * w, t[1] * w, t[0] * w + w, t[1] * w + w))
                    else:
                        T = L.tile(l, *t)
                except heights.LandError as e:
                    raise Say(str(e))
            if T:
                a = array("h", T.top)
                if sys.byteorder == "big":
                    a.byteswap()
                wet = bytearray(512)
                for i, v in enumerate(T.wet):
                    if v:
                        wet[i >> 3] |= 1 << (i & 7)
                out.append({"h": base64.b64encode(a.tobytes()).decode(), "w": base64.b64encode(wet).decode() if any(wet) else None, "more": more})
            else:
                out.append({"h": None, "more": more})
        return {"tiles": out}

    def do_landairports(self, q):
        """airports.txt (planes) or hover_cfg.txt (all that hover) of an aircraft on a server, dropped on the page"""
        s, L = self.land(q)
        t = after.table(str(q.get("text") or "")[:2000000])
        R = measure.airports(t) or measure.pads(t)
        if not R:
            raise Say("I found no runway and no landing pad in this file. Planes keep their runways in airports.txt, helicopters and the like their pads in hover_cfg.txt, on the computer in the aircraft.")
        store.save({"path": s["world"] or s["path"], "id": "land"}, runways=R)
        return {"runways": R}

    # ---- the long jobs
    def strips_of(self, s, q):
        C = self.runways(s)
        c = next((c for c in C if c["computer"] == q.get("computer")), C[0] if C else None)
        return c["runways"] if c else []

    def box(self, q, most):
        """The part of the land the player looks at, not bigger than allowed"""
        a = q.get("area")
        if not (isinstance(a, list) and len(a) == 4 and all(isinstance(v, (int, float)) and math.isfinite(v) and abs(v) < 3e7 for v in a)) or a[0] >= a[2] or a[1] >= a[3]:
            raise Say("Bad request")
        for i in (0, 1):
            if a[i + 2] - a[i] > most:
                m = (a[i] + a[i + 2]) / 2
                a[i], a[i + 2] = m - most / 2, m + most / 2
        return [int(v) for v in a]

    def do_landmap(self, q):
        """Works out the file for the flight computer"""
        s, L = self.land(q)
        R = self.strips_of(s, q)
        d = self.tmp / ("land-" + hashlib.sha256(("%s %s" % (q["id"], time.time())).encode()).hexdigest()[:12])
        d.mkdir()
        return {"job": self.start({"cmd": "landmap", "source": s, "runways": R, "area": None if R else self.box(dict(q, area=q.get("area") or [-1, -1, 1, 1]), 40000), "file": str(d / FILE)}, ("landmap", "landsites")).id}

    def do_landsites(self, q):
        """Looks for flat places"""
        s, L = self.land(q)
        n = q.get("length")
        w = q.get("width") or 40
        if any(not isinstance(v, (int, float)) or isinstance(v, bool) for v in (n, w)) or not 50 <= n <= 5000 or not 5 <= w <= 200:
            raise Say("Type a length between 50 and 5000 blocks.")
        return {"job": self.start({"cmd": "landsites", "source": s, "area": self.box(q, max(WIDE, 3 * n)), "length": int(n), "width": int(w)}, ("landmap", "landsites")).id}

    # ---- giving it to the aircraft
    def made(self, q):
        j = self.job(q.get("job"), "landmap")
        if j.state != "done":
            raise Say("The map is not ready yet.")
        try:
            return j, Path(j.task["file"]).read_bytes()
        except OSError:
            raise Say("The map is no longer there. Make it again.")

    def do_landplan(self, q):
        """How the file can get to the computer"""
        j, data = self.made(q)
        s, c = j.task["source"], q.get("computer")
        if not s["world"]:
            return {"way": "file", "why": None}
        if not isinstance(c, int) or isinstance(c, bool):
            return {"way": "file", "why": "I do not know which computer is the one in your aircraft."}
        p = install.plan({"kind": "sublevel", "path": s["world"]}, c, {FILE: data}, old=())
        if not p.get("exists"):
            return {"way": "file", "why": "There is no computer %d in this world." % c}
        i = hashlib.sha256(("%s %s" % (time.time(), c)).encode()).hexdigest()[:16]
        self.maps = dict(list(self.maps.items())[-4:])
        self.maps[i] = (p, {FILE: data})
        return {"plan": i, **{k: p.get(k) for k in ("way", "why", "world", "computer", "forget")}}

    def do_landgive(self, q):
        if q.get("yes") is not True:
            raise Say("Nothing was written.")
        got = self.maps.pop(str(q.get("plan")), None)
        if not got or got[0]["way"] != "direct":
            raise Say("Press the button again first.")
        try:
            return install.install(*got)
        except install.InstallError as e:
            raise Say(str(e))

    def do_landfile(self, q):
        j, data = self.made(q)
        i = base64.urlsafe_b64encode(hashlib.sha256(("%s %s" % (time.time(), j.id)).encode()).digest()[:9]).decode()
        self.downloads = {i: (FILE, data)}
        return {"get": "get/" + i, "name": FILE, "kb": max(1, round(len(data) / 1000))}


# ------------------------------------------------------------------------------------------------ in the worker
def work(task, emit, stop):
    """The two long jobs"""
    try:
        return _work(task, emit, stop)
    except heights.LandError as e:
        raise ValueError(str(e)) from e


def _work(task, emit, stop):
    from ppimport import app_worker as base
    last = [0]

    def step(p, text=None):
        if stop():
            raise base.Stopped()
        if time.time() - last[0] > 0.3 or text:
            last[0] = time.time()
            emit("progress", share=round(p, 3), **({"text": text} if text else {}))
    L = heights.Land(task["source"])
    try:
        if task["cmd"] == "landsites":
            step(0, "Reading the land ...")
            R = strips.sites(L, task["area"], task["length"], task["width"], step=step)
            for r in R:
                for k in ("a", "b"):
                    A = r["ap" + k.upper()]
                    r["say" + k.upper()] = strips.say(A)
            return {"sites": R, "area": task["area"], "bad": L.bad}
        step(0, "Reading the land ...")
        R = [r for r in task["runways"] if abs(r["x"]) < heights.FAR and abs(r["z"]) < heights.FAR]
        m = heights.write(task["file"], L, R, task["area"], step=lambda p: step(0.8 * p))
        ways, seen = [], set()
        way = [r for r in R if not r.get("pad")]      # (nobody flies an approach to a pad)
        for r in way + [t for t in map(strips.turned, way) if t]:
            k = (r["x"], r["z"], r["crs"], r.get("how") == "saved")
            if any(math.hypot(k[0] - a, k[1] - b) < (10 if k[3] and s else 60) and abs((k[2] - c + 180) % 360 - 180) < 10 for a, b, c, s in seen):
                continue      # (the other end is mostly in the list by itself. Two saved runways side by side are two)
            seen.add(k)
            if len(ways) >= 40:
                break
            step(0.8 + 0.2 * len(ways) / max(2 * len(R), 1), "Looking for hills before the runways ...")
            A = strips.approach(L, r)
            light, text = strips.say(A)
            name = r.get("name") or next((re.sub(r"/.*", "", q["name"]) + "/" + strips.ident(r["crs"]) for q in R if q.get("len") and math.hypot(r["x"] - strips.turned(q)["x"], r["z"] - strips.turned(q)["z"]) < 5), strips.ident(r["crs"]))
            ways.append({"name": name, "x": r["x"], "z": r["z"], "crs": r["crs"], "len": r.get("len"), "light": light, "text": text, "saved": bool(r.get("name")), **A})
        ways.sort(key=lambda w: (w["light"] == "gray", w["name"]))
        top = max(q["top"] for q in m["maps"])
        return {"bytes": m["bytes"], "maps": m["maps"], "short": m["short"], "ways": ways, "top": top, "line": line(top), "bad": L.bad}
    finally:
        L.close()


def line(top):
    """The terrain line for land that is this high: the next ten"""
    return -(-top // 10) * 10
