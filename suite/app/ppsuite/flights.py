"""From a recording to the list of flights with their debriefings and what the replay needs. Runs in the worker process: a recording may be hundreds of megabytes, so only one flight at a time is in memory."""
import gzip
import json
import math
import os
import pickle
import re
from pathlib import Path

from . import after, debrief, flightlog, measure, store

ROWS = 7000            # rows of one flight that the page gets
KEEP, ROOM = 80, 60_000_000      # so many flights of one aircraft are remembered, and so many bytes of them
BOOK = 30              # landings in the logbook of the autopilot


def data(f, most=ROWS):
    """The rows of a flight as the replay wants them: whole columns, numbers short, places from the first one on"""
    I = flightlog.thin(f, most)
    c = f.c
    x0, y0, z0 = c["x"][0], c["y"][0], c["z"][0]

    def col(k, digits, off=0.0, by=1.0):
        L = [c[k][i] for i in I]
        if all(v is None for v in L):
            return None
        q = 10 ** digits
        return [None if v is None else round((v - off) * by * q) / q if digits else round((v - off) * by) for v in L]

    def spans(name):
        out = []
        for n, i in enumerate(I):
            v = name(i)
            if not out or out[-1][1] != v:
                out.append([n, v])
        return out
    phase = lambda i: c["vph"][i] if c["phase"][i] == "AIR" and c["vph"][i] in ("CLB", "CRZ", "DES") else c["phase"][i]
    return {"kind": "plane", "n": len(I), "of": len(f), "at": [round(x0, 1), round(y0, 1), round(z0, 1)], "u": [round(f.u[i], 2) for i in I], "x": col("x", 1, x0), "y": col("y", 1, y0), "z": col("z", 1, z0), "v": col("v", 1), "hdg": col("hdg", 1), "trk": col("trk", 1),
            "pitch": col("pitch", 1), "roll": col("roll", 1), "vs": col("vs", 1), "ra": col("ra", 1), "ele": col("ele", 2), "ail": col("ail", 2), "rud": col("rud", 2), "thr": col("thr", 2), "xtk": col("xtk", 1), "spdT": col("spdT", 0), "hT": col("hT", 1, y0), "tail": col("tail", 1),
            "phase": spans(phase), "lat": spans(lambda i: c["lat"][i]), "vert": spans(lambda i: c["vert"][i]), "gaps": [[round(f.u[i], 1), round(d)] for i, d in f.gaps if d > 8]}


def hover_data(f):
    rows = f["rows"]
    a = rows[0]
    u, X, last = [], [], 0.0
    for r in rows:
        last = max(last, after.seconds(a, r), 0.0)
        p = [r["x"] - a["x"], r["y"] - a["y"], r["z"] - a["z"]]
        if u and last - u[-1] < 0.05:      # several messages at one moment
            X[-1] = p
            continue
        u.append(round(last, 2))
        X.append(p)
    v = [0.0] * len(u)
    trk = [0.0] * len(u)
    for i in range(1, len(u)):
        d = math.dist(X[i], X[i - 1])
        v[i] = round(d / max(u[i] - u[i - 1], 0.5), 1)
        flat = math.hypot(X[i][0] - X[i - 1][0], X[i][2] - X[i - 1][2])
        trk[i] = round(math.degrees(math.atan2(X[i][0] - X[i - 1][0], X[i - 1][2] - X[i][2])) % 360, 1) if flat > 2 else trk[i - 1]
    if len(u) > 1:
        v[0], trk[0] = v[1], trk[1]
    at, spans = {}, []
    for r in rows:
        n = max(i for i, t in enumerate(u) if t <= max(after.seconds(a, r), 0.0) + 0.05)
        at[n] = r["phase"]
    for n in sorted(at):
        if not spans or spans[-1][1] != at[n]:
            spans.append([n, at[n]])
    return {"kind": "hover", "n": len(u), "of": len(rows), "at": [a["x"], a["y"], a["z"]], "u": u, "x": [p[0] for p in X], "y": [p[1] for p in X], "z": [p[2] for p in X], "v": v, "hdg": trk, "trk": trk, "phase": spans or [[0, "AIR"]], "gaps": [],
            "say": [[round(max(after.seconds(a, r), 0.0), 1), r["say"][:160]] for r in rows if r["say"]]}


def write(d, r, w):
    (d / (r["id"] + ".json")).write_text(json.dumps(r), encoding="utf-8")
    (d / (r["id"] + ".gz")).write_bytes(gzip.compress(json.dumps(w, separators=(",", ":")).encode("ascii"), 5, mtime=0))


# ------------------------------------------------------------------------------------------------ the flights that the program remembers
def shelf(key):
    return store.home() / "flights" / key if key else None


def remembered(key):
    """reports of earlier flights of this aircraft"""
    out = {}
    d = shelf(key)
    for p in sorted(d.glob("*.json")) if d and d.is_dir() else []:
        try:
            r = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(r, dict) and r.get("id") == p.stem and isinstance(r.get("measures"), dict) and p.with_suffix(".gz").is_file():
                out[p.stem] = r
        except (OSError, ValueError):
            continue
    return out


def remember(key, r, w):
    """A full disk must not stop the program: then it is not remembered"""
    d = shelf(key)
    try:
        d.mkdir(parents=True, exist_ok=True)
        write(d, r, w)
        L = sorted(d.glob("*.gz"), key=lambda p: int(p.stem) if p.stem.isdigit() else 0)
        size = sum(p.stat().st_size for p in L)
        while len(L) > KEEP or size > ROOM and len(L) > 1:
            p = L.pop(0)
            size -= p.stat().st_size
            p.unlink()
            p.with_suffix(".json").unlink(missing_ok=True)
        return True
    except OSError:
        return False


def same(R, t0, t1):
    """The flights in R that are the same one, only with more or less of it: the computer in the plane throws the oldest lines away"""
    return [r for r in R.values() if r["kind"] == "plane" and min(t1, r["t"] + r["seconds"]) - max(t0, r["t"]) > 0.5 * min(t1 - t0, r["seconds"])]


def forget(key):
    """-> how many flights"""
    d, n = shelf(key), 0
    for p in list(d.iterdir()) if d and d.is_dir() else []:
        if re.fullmatch(r"\d+\.(json|gz)", p.name):
            n += p.suffix == ".gz"
            p.unlink()
    return n


def load(places, i):
    """-> the debriefing of flight i and what the replay needs, from the first of these folders that has it; else (None, None)"""
    if re.fullmatch(r"\d{1,20}", str(i)):
        for d in places:
            p = Path(d) / (str(i) + ".gz")
            try:
                return json.loads(p.with_suffix(".json").read_text(encoding="utf-8")), json.loads(gzip.decompress(p.read_bytes()))
            except (OSError, ValueError, EOFError):
                continue
    return None, None


def shown(key):
    """What is known about this aircraft without reading a recording"""
    L = sorted(remembered(key).values(), key=lambda r: (r.get("t") or 0, r["id"]))
    return {"flights": L[::-1], "trend": debrief.trend(L), "remembered": len(L)}


# ------------------------------------------------------------------------------------------------ the job
def work(logs, F, out, key=None, emit=lambda *a, **k: None, check=lambda: None):
    """logs: paths of recordings. F: the small files as text. out: an empty folder for the results. -> {"flights": reports, newest first, "trend", "read"}"""
    out = Path(out)
    saved = measure.airports(after.table(F.get("airports.txt", "")))
    line = after.table(F.get("terrain.txt", ""))
    line = line.get("top") if isinstance(line, dict) and isinstance(line.get("top"), (int, float)) else None
    B = [b for b in after.seq(after.table(F.get("logbook.txt", ""))) if isinstance(b, dict) and isinstance(b.get("sink"), (int, float)) and isinstance(b.get("side") or 0, (int, float))]
    raw, strips, info, last = [], [], {"rows": 0, "bad": 0, "others": 0, "bytes": 0}, 0
    total = sum(os.path.getsize(p) for p in logs) or 1
    S = flightlog.Splitter()
    logs = sorted(logs, key=flightlog.begins)      # the older one first: a flight can begin in log.old and go on in log.csv
    for p in logs:
        size, one = os.path.getsize(p), {}

        def on(share):
            check()
            emit("progress", text="Reading the recording ... %d %%" % (100 * (last + share * size) / total), share=0.8 * (last + share * size) / total)
        for f in flightlog.read(p, on, one, S, p == logs[-1]):
            n = out / ("raw%d" % len(raw))
            with open(n, "wb") as h:
                pickle.dump(f, h, 5)
            raw.append((f.c["t"][0], f.c["t"][-1], n))
            for td in measure.touchdowns(f):
                r = measure.centreline(f, td)
                if r and not measure.match(strips + saved, r["x"], r["z"], r["crs"], 20, 4):
                    strips.append(r)
        last += size
        info["bytes"] += size
        for k in ("rows", "bad", "others"):
            info[k] += one.get(k, 0)
    R, used = remembered(key), set()
    old = set(R)
    raw.sort(reverse=True)      # the newest first: the logbook goes back from the last landing
    for n, (t0, t1, p) in enumerate(raw):
        check()
        twin = same(R, t0, t1)
        if any(q["seconds"] > t1 - t0 + 1 for q in twin):
            p.unlink()
            continue      # it was read before, and there was more of it then
        emit("progress", text="Looking at flight %d of %d ..." % (n + 1, len(raw)), share=0.8 + 0.2 * n / len(raw))
        with open(p, "rb") as h:
            f = pickle.load(h)
        p.unlink()
        r = debrief.report(f, strips, saved, line, B, used)
        w = data(f)
        write(out, r, w)
        if key:
            remember(key, r, w)
        r["new"] = not any(q["id"] in old for q in twin)
        for q in twin:
            if q["id"] != r["id"]:
                R.pop(q["id"])
                for d in (out, shelf(key)) if key else (out,):
                    for e in (".json", ".gz"):
                        (d / (q["id"] + e)).unlink(missing_ok=True)
        R[r["id"]] = r
    if "hover_log.txt" in F or "hover_log.old" in F:
        pads = after.table(F.get("hover_cfg.txt", ""))
        pads = pads.get("pads") if isinstance(pads, dict) else None
        pads = {n: p for n, p in (pads if isinstance(pads, dict) else {}).items() if isinstance(p, dict) and all(isinstance(p.get(k), (int, float)) for k in "xz")}
        H = after.hover_flights(after.hover_log(F.get("hover_log.old", "") + "\n" + F.get("hover_log.txt", "")))
        for n, f in enumerate(H):
            r, w = debrief.hover(f, n, pads, f is H[-1]), hover_data(f)
            write(out, r, w)
            if key and r["t"]:
                remember(key, r, w)
            r["new"] = r["id"] not in old
            R[r["id"]] = r
    for r in R.values():
        r.setdefault("new", False)
    L = sorted(R.values(), key=lambda r: (r["t"] or 0, r["id"]))
    return {"flights": L[::-1], "trend": debrief.trend(L, B), "read": info, "airports": bool(saved), "remembered": len(old)}
