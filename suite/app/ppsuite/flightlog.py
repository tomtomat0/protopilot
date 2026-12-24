"""Reads the recorder of a plane (/log.csv as src/fms.lua FR.logLine writes it) and splits it into flights. Reads line by line, so the file may be as big as it likes; standing aircraft are skipped."""
import math
import os
from collections import deque

# columns in the order they are written; the recorder grew: 23, then 37, then 41 of them
COLS = ("t", "phase", "lat", "vert", "x", "y", "z", "v", "hdg", "trk", "pitch", "roll", "fpa", "vs", "ra", "ele", "ail", "rud", "thr", "bankT", "fpaT", "xtk", "q",
        "p", "r", "posE", "posA", "posR", "spdT", "hT", "dt", "press", "alphaT", "lift", "gi", "qi", "vph", "nose", "tail", "wl", "wr")
WORD = {"phase", "lat", "vert", "vph"}
PHASES = {"PARKED", "TAXI", "CHECK", "TAKEOFF", "AIR", "APPROACH", "FLARE", "ROLLOUT", "MANUAL"}
UP = {"AIR", "APPROACH", "FLARE"}
KEEP = ("t", "phase", "lat", "vert", "x", "y", "z", "v", "hdg", "trk", "pitch", "roll", "vs", "ra", "ele", "ail", "rud", "thr", "bankT", "xtk", "p", "spdT", "hT", "vph", "nose", "tail", "wl", "wr")
NUM = [(COLS.index(k), k) for k in KEEP if k not in WORD]
LEAST = 23
MOST = 60000      # rows of one flight in memory (100 minutes at full detail); a longer one is thinned out as it comes in
PAUSE = 1800      # after half an hour the autopilot does not go on with a trip by itself (guide: If the computer is switched off in flight)


def wrap(a):
    return (a + 180.0) % 360.0 - 180.0


def quantile(L, q):
    """The value that a share q of the list stays below; None without values"""
    L = sorted(v for v in L if v is not None)
    return L[min(len(L) - 1, int(q * len(L)))] if L else None


class Flight:
    """One flight as columns: f.c["y"][i]. f.u = seconds of flying since its beginning (pauses of the recording and a slow game are taken out)"""

    def __init__(self):
        self.c = {k: [] for k in KEEP}
        self.u, self.gaps = [], []      # gaps: (row after it, seconds)
        self.still = 0

    def __len__(self):
        return len(self.c["t"])

    def add(self, r):
        c, n = self.c, len(self.c["t"])
        if n:
            d = r["t"] - c["t"][-1]
            way = math.dist((r["x"], r["y"], r["z"]), (c["x"][-1], c["y"][-1], c["z"][-1]))
            v = (r["v"] + c["v"][-1]) / 2
            fly = way / v if v > 15 else min(d, 0.5)      # how long it really flew: the game can run slower than the clock
            self.u.append(self.u[-1] + (min(max(fly, 0.5 * d), 2 * d) if d < 0.35 else max(min(fly, d), 0.05)))
            if d > 3:
                self.gaps.append((n, d))
        else:
            self.u.append(0.0)
        for k in KEEP:
            c[k].append(r.get(k))
        if n > MOST:
            self.keep(thin(self, MOST // 2))

    def keep(self, I):
        at = {i: n for n, i in enumerate(I)}
        self.gaps = [(at.get(i, min(range(len(I)), key=lambda n: abs(I[n] - i))), d) for i, d in self.gaps]
        self.u = [self.u[i] for i in I]
        for k in KEEP:
            L = self.c[k]
            self.c[k] = [L[i] for i in I]

    def cut(self, a, b):
        self.keep(range(a, b))
        self.u = [v - self.u[0] for v in self.u]


def thin(f, most):
    """Row numbers that are enough to draw the flight: every one near the ground, fewer where nothing changes"""
    c, n = f.c, len(f)
    if n <= most:
        return list(range(n))
    k = 1.0
    while True:
        out, a = [0], 0
        for i in range(1, n - 1):
            near = c["phase"][i] != "AIR" or c["ra"][i] is not None and c["ra"][i] < 25
            s = k if not near else k / 4
            if (c["phase"][i] != c["phase"][i - 1] or f.u[i] - f.u[a] >= 0.4 * s or abs(c["y"][i] - c["y"][a]) > s or abs(wrap(c["roll"][i] - c["roll"][a])) > 1.5 * s or abs(c["pitch"][i] - c["pitch"][a]) > 0.7 * s
                    or abs(c["v"][i] - c["v"][a]) > s or abs((c["ele"][i] or 0) - (c["ele"][a] or 0)) > 0.12 * s):
                out.append(i)
                a = i
        out.append(n - 1)
        if len(out) <= most:
            return out
        if k > 1e6:
            return out[::len(out) // most + 1]
        k *= 1.5


def row(line):
    """A line of the file -> {column: value}, or None if it is no whole line"""
    q = line.split(",")
    n = len(q)
    if n < LEAST or q[1] not in PHASES:
        return None
    try:
        r = {k: float(q[i]) for i, k in NUM if i < n}
    except ValueError:
        return None
    if not (abs(r["x"]) < 4e7 and abs(r["y"]) < 1e5 and abs(r["z"]) < 4e7 and 0 <= r["v"] < 5000 and r["t"] == r["t"]):      # (also not a number)
        return None
    r["phase"], r["lat"], r["vert"] = q[1:4]
    r["vph"] = q[36].strip() if n > 36 else "-"
    if r.get("hT") is not None and r["hT"] <= -1:
        r["hT"] = None
    for k in ("nose", "tail", "wl", "wr"):
        if r.get(k) == -1:
            r[k] = None
    return r


class Splitter:
    """Rows in, flights out"""

    def __init__(self):
        self.cur, self.before, self.last, self.others = None, deque(maxlen=20), None, 0
        self.stood = 0
        self.held = False      # it stands still in the air: the computer was off, or it hit something

    def goes_on(self, r):
        """Is this row the same flight, after a pause or a restart of the computer?"""
        c = self.cur.c
        d = r["t"] - c["t"][-1]
        way = math.hypot(r["x"] - c["x"][-1], r["z"] - c["z"][-1])
        if c["phase"][-1] in UP:
            return r["phase"] in UP | {"MANUAL", "ROLLOUT"} and d < PAUSE and way < 1.3 * max(r["v"], c["v"][-1], 30) * d + 400
        return c["phase"][-1] in ("TAKEOFF", "ROLLOUT", "MANUAL") and r["phase"] != "TAXI" and r["v"] > 5 and 0 <= d < 60 and way < 1.5 * max(r["v"], c["v"][-1]) * d + 50

    def feed(self, r):
        """-> a finished flight, or None"""
        done, cur, last = None, self.cur, self.last
        parked = r["phase"] == "PARKED"
        d = r["t"] - last["t"] if last else 0
        jump = last is not None and (d < 0 or d > 3 or math.dist((r["x"], r["y"], r["z"]), (last["x"], last["y"], last["z"])) > 2 * max(r["v"], last["v"]) * max(d, 0.1) + 30)
        self.last = r
        if cur is not None:
            if parked:
                low = r.get("ra") is None or r["ra"] < 3
                if jump:
                    if low and 0 <= d < 60 and cur.c["phase"][-1] == "ROLLOUT" and math.hypot(r["x"] - cur.c["x"][-1], r["z"] - cur.c["z"][-1]) < cur.c["v"][-1] * d + 10:
                        cur.add(r)      # only the last metres of the landing are missing
                    elif not (cur.c["phase"][-1] in UP and math.dist((r["x"], r["y"], r["z"]), (cur.c["x"][-1], cur.c["y"][-1], cur.c["z"][-1])) < 1.3 * max(cur.c["v"][-1], 30) * max(d, 0) + 400 and not low):
                        done = self.end()
                elif low or not self.held and r["v"] > 5:
                    if r["v"] >= 1 or self.stood < 20:
                        cur.add(r)
                        self.stood = self.stood + 1 if r["v"] < 1 else 0
                    elif cur.c["phase"][-1] in UP | {"PARKED"}:
                        done = self.end()
                else:
                    self.held = True
                if done:
                    self.before.append(r)
                return done
            fresh = r["phase"] in ("TAKEOFF", "TAXI", "CHECK") and cur.c["phase"][-1] in ("PARKED", "ROLLOUT") and r["v"] < 5
            if fresh or (jump or self.held or cur.c["phase"][-1] == "PARKED") and not self.goes_on(r):
                done = self.end()
            else:
                self.held = False
                self.stood = 0
                cur.add(r)
                return None
        elif parked:
            if jump:
                self.before.clear()
            self.before.append(r)
            return None
        self.cur = Flight()
        self.stood, self.held = 0, False
        for b in self.before:
            if 0 <= r["t"] - b["t"] < 5 and math.dist((r["x"], r["y"], r["z"]), (b["x"], b["y"], b["z"])) < 5:
                self.cur.add(b)
        self.before.clear()
        self.cur.add(r)
        return done

    def end(self):
        """The current flight is over -> it, if it was one"""
        f, self.cur = self.cur, None
        if f is None:
            return None
        P, V = f.c["phase"], f.c["v"]
        air = sum(1 for p in P if p in UP)
        if air < 20 and (not ("TAKEOFF" in P and max(V) > 10) or P[-1] == "TAKEOFF" and V[-1] > 0.9 * max(V)):      # (it never left the ground, or the recording ends while it was still rolling)
            self.others += 1
            return None
        i = max((i for i, v in enumerate(V) if v >= 0.5), default=0)      # standing still at the end says nothing: 3 seconds of it are enough
        e = i + 1
        while e < len(f) and f.u[e] - f.u[i] < 3:
            e += 1
        if e < len(f):
            f.cut(0, e)
        return f


def begins(path):
    """The time in the first good line of a file, to put several files in order"""
    with open(path, "rb") as f:
        for _ in range(200):
            r = row(f.readline(4000).decode("utf-8", "replace"))
            if r:
                return r["t"]
    return 0.0


def read(lines, progress=None, info=None, S=None, last=True):
    """lines: text lines, or the path of a file. Yields one flight after the other; info gets {"rows", "bad", "others"}. progress(share) may raise to stop.
    A flight may go on in the next file (log.old, log.csv): then the same S for all of them, and last only for the last one"""
    S, n, bad, was, size, at = S or Splitter(), 0, 0, None, 0, 0
    others = S.others
    info = {} if info is None else info
    fh = None
    if not isinstance(lines, (list, tuple)):
        fh = open(lines, "rb")
        size = os.fstat(fh.fileno()).st_size
        lines = iter(lambda: fh.readline(4000), b"")      # (a file without line ends must not fill the memory)
    try:
        for line in lines:
            if size:
                at += len(line)
                if n % 20000 == 0 and progress:
                    progress(min(at / size, 1.0))
                line = line.decode("utf-8", "replace")
            n += 1
            k = line.find(",")
            if was and S.cur is None and line[k:] == was:      # standing still, the same line again and again
                continue
            r = row(line)
            if r is None:
                bad += bool(line.strip())
                continue
            was = line[k:] if r["phase"] == "PARKED" and r["v"] < 0.5 else None
            f = S.feed(r)
            if f:
                yield f
        f = S.end() if last else None
        if f:
            yield f
    finally:
        if fh:
            fh.close()
        info.update(rows=n, bad=bad, others=S.others - others)
