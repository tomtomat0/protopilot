"""The numbers of one flight, from the rows of the recorder: takeoff, climb, cruise, approach, touchdown, rollout. No opinion here; that is debrief.py."""
import math

from .flightlog import UP, quantile, wrap

# ------------------------------------------------------------------------------------------------ runways: a point, a direction, perhaps a length
def side(r, x, z):
    """metres to the right of the centreline"""
    c = math.radians(r["crs"])
    return (x - r["x"]) * math.cos(c) + (z - r["z"]) * math.sin(c)


def along(r, x, z):
    """metres from the point of the runway (its start, where that is known) in its direction"""
    c = math.radians(r["crs"])
    return (x - r["x"]) * math.sin(c) - (z - r["z"]) * math.cos(c)


def turned(r):
    """the same strip, used the other way"""
    if r.get("len"):
        c = math.radians(r["crs"])
        x, z = r["x"] + r["len"] * math.sin(c), r["z"] - r["len"] * math.cos(c)
    else:
        x, z = r["x"], r["z"]
    return dict(r, x=x, z=z, crs=(r["crs"] + 180) % 360, name=None, of=r.get("name"), aim=None, start=bool(r.get("len")))


def solve3(M, b):
    """Three equations; None if they do not say enough"""
    A = [list(M[i]) + [b[i]] for i in range(3)]
    for i in range(3):
        k = max(range(i, 3), key=lambda j: abs(A[j][i]))
        A[i], A[k] = A[k], A[i]
        if abs(A[i][i]) < 1e-9:
            return None
        for j in range(3):
            if j != i:
                q = A[j][i] / A[i][i]
                A[j] = [a - q * c for a, c in zip(A[j], A[i])]
    return [A[i][3] / A[i][i] for i in range(3)]


def centreline(f, td):
    """The runway it landed on, from the recording alone: the autopilot writes down how far it is beside the centreline, so place and distance together give the line"""
    c = f.c
    I = [i for i in range(max(td - 900, 0), td) if c["phase"][i] == "FLARE"]
    J = [i for i in range(max(td - 900, 0), td) if c["phase"][i] == "FLARE" or c["phase"][i] == "APPROACH" and c["lat"][i] == "LOC" and f.u[td] - f.u[i] < 30]
    x0, z0 = c["x"][td], c["z"][td]
    for L in (J, I):      # (on a curved approach the distance belongs to the curve: then only the flare counts)
        if len(L) < 20:
            continue
        M, b = [[0.0] * 3 for _ in range(3)], [0.0] * 3
        for i in L:
            v = ((c["x"][i] - x0) / 100, (c["z"][i] - z0) / 100, 1.0)
            for j in range(3):
                b[j] += v[j] * c["xtk"][i]
                for k in range(3):
                    M[j][k] += v[j] * v[k]
        s = solve3(M, b)
        # (all rows on one straight line at one distance: the direction across is not known from them, so the track says it)
        if s:
            a, d, e = s[0] / 100, s[1] / 100, s[2]
            n = math.hypot(a, d)
            worst = quantile([abs(a * (c["x"][i] - x0) + d * (c["z"][i] - z0) + e - c["xtk"][i]) for i in L], 0.9)
            if 0.9 < n < 1.1 and worst < 0.4:
                crs = math.degrees(math.atan2(d, a)) % 360
                if abs(wrap(crs - c["hdg"][td])) < 20:
                    if abs(crs - round(crs)) < 0.06:      # runways are saved in whole degrees or tenths
                        crs = round(crs) % 360
                    q = math.radians(crs)
                    off = sum((c["x"][i] - x0) * math.cos(q) + (c["z"][i] - z0) * math.sin(q) - c["xtk"][i] for i in L) / len(L)
                    return {"crs": float(crs), "x": x0 + off * math.cos(q), "z": z0 + off * math.sin(q), "len": None, "name": None, "start": False, "how": "recording"}
    if len(I) >= 10:      # it flew dead straight: its own track is the direction
        crs = math.degrees(math.atan2(c["x"][I[-1]] - c["x"][I[0]], c["z"][I[0]] - c["z"][I[-1]])) % 360
        if abs(crs - round(crs)) < 0.35:
            crs = round(crs) % 360
        q, d = math.radians(crs), c["xtk"][td]
        return {"crs": float(crs), "x": x0 - d * math.cos(q), "z": z0 - d * math.sin(q), "len": None, "name": None, "start": False, "how": "track"}
    return None


def airports(t):
    """/airports.txt -> [runway]"""
    out = []
    num = lambda v: isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)
    for n, r in (t.items() if isinstance(t, dict) else []):
        if isinstance(r, dict) and all(num(r.get(k)) for k in ("x", "z", "crs")):
            app = r.get("app") if isinstance(r.get("app"), dict) else {}
            out.append({"name": str(n)[:24], "x": float(r["x"]), "z": float(r["z"]), "crs": r["crs"] % 360.0, "len": float(r["len"]) if num(r.get("len")) and 50 < r["len"] < 30000 else None,
                        "elev": r["elev"] if num(r.get("elev")) else None, "aim": app["aim"] if num(app.get("aim")) else None, "start": True, "how": "saved"})
    return out


def pads(t):
    """The landing pads in /hover_cfg.txt (helicopters, multicopters, VTOLs, airships) -> places like runways, but without a direction to land in"""
    out = []
    num = lambda v: isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)
    P = t.get("pads") if isinstance(t, dict) else None
    for n, r in (P.items() if isinstance(P, dict) else []):
        if isinstance(r, dict) and num(r.get("x")) and num(r.get("z")):
            out.append({"name": str(n)[:24], "x": float(r["x"]), "z": float(r["z"]), "crs": 0.0, "len": None, "elev": r["y"] if num(r.get("y")) else None, "aim": None, "start": True, "how": "saved", "pad": True})
    return out


def match(R, x, z, crs, wide=60, turn=12):
    """The runway of the list at this place in this direction; both ends of a strip count. One that was only worked out from a landing must fit closely"""
    best = None
    for r in R:
        for q in (r, turned(r)):
            if abs(wrap(q["crs"] - crs)) > (turn if r["how"] == "saved" else min(turn, 4)):
                continue
            s, a = abs(side(q, x, z)), along(q, x, z)
            lo, hi = (-250, q["len"] + 400) if q.get("len") else (-300, 3500) if q.get("start") else (-3500, 3500)
            k = (s + (0 if q.get("name") else 5), q)
            if s < (wide if r["how"] == "saved" else min(wide, 15)) and lo < a < hi and (best is None or k[0] < best[0]):
                best = k
    return best[1] if best else None


def near(R, x, z, far=1500):
    """The runway closest to this place, whatever the direction"""
    best = None
    for r in R:
        a = min(max(along(r, x, z), 0), r["len"]) if r.get("len") else 0.0
        c = math.radians(r["crs"])
        d = math.hypot(x - r["x"] - a * math.sin(c), z - r["z"] + a * math.cos(c))
        if d < (best[0] if best else far):
            best = d, r
    return best[1] if best else None


# ------------------------------------------------------------------------------------------------ one flight
def runs(f):
    P, out = f.c["phase"], []
    for i, p in enumerate(P):
        if out and out[-1][0] == p:
            out[-1][2] = i
        else:
            out.append([p, i, i])
    return out


def touchdowns(f):
    """rows at which the autopilot said TOUCHDOWN"""
    P = f.c["phase"]
    return [i for i in range(1, len(P)) if P[i] == "ROLLOUT" and P[i - 1] == "FLARE"]


def at(f, u):
    """row at this second of the flight"""
    import bisect
    return min(bisect.bisect_left(f.u, u), len(f) - 1)


def floor_ra(f):
    """what the height above the ground says while the wheels are on it"""
    c = f.c
    L = [c["ra"][i] for i in range(len(f)) if c["phase"][i] in ("PARKED", "ROLLOUT", "TAKEOFF") and c["v"][i] < 30 and abs(c["ra"][i]) < 5]
    return quantile(L, 0.5) or 0.0


def takeoff(f, strips):
    c, P = f.c, f.c["phase"]
    if "TAKEOFF" not in P:
        return None
    a = P.index("TAKEOFF")
    up = next((i for i in range(a, len(P)) if P[i] in UP), None)
    end = up if up is not None else next((i for i in range(a, len(P)) if P[i] != "TAKEOFF"), len(P) - 1)
    move = next((i for i in range(a, end) if c["v"][i] >= 1), a)
    g = floor_ra(f)
    lo = up
    while lo and lo > move and c["ra"][lo - 1] > g + 1:      # (the nose coming up lifts the middle of the aircraft too: only from 1 m on it surely flies)
        lo -= 1
    # rolling slowly to straighten out does not count: the takeoff begins where it really gets faster
    go = next((i for i in range(lo or max(range(a, end + 1), key=lambda i: c["v"][i]), move, -1) if c["v"][i - 1] < 8), move)
    T = {"start": go, "whole": c["v"][go] < 12, "flew": up is not None, "end": end, "lineup": f.u[go] - f.u[move]}
    r = match(strips, c["x"][go], c["z"][go], c["hdg"][go], 30, 30)
    line = r or {"crs": c["hdg"][go], "x": c["x"][go], "z": c["z"][go], "len": None, "name": None, "start": False, "how": "heading"}
    T["rw"], T["line"] = r, line
    if up is not None:
        T["lift"] = lo
        base = quantile([c["pitch"][i] for i in range(go, lo) if c["v"][i] > 0.5 * c["v"][lo]][: max((lo - go) // 3, 5)], 0.5)
        k = lo
        if base is not None:
            while k > go and c["pitch"][k] > base + 0.7:
                k -= 1
        T["rotate"] = k
        pull = next((i for i in range(go, k + 1) if c["ele"][i] > 0.2 and c["v"][i] > 0.4 * c["v"][lo]), None)
        T["pull"], T["wait"] = pull, f.u[k] - f.u[pull] if pull is not None else 0.0
        T["vr"], T["vlo"] = c["v"][k], c["v"][lo]
        T["run"] = math.hypot(c["x"][lo] - c["x"][go], c["z"][lo] - c["z"][go])
        T["side"] = side(line, c["x"][lo], c["z"][lo])
        T["seconds"] = f.u[lo] - f.u[go]
        near = [i for i in range(k, min(lo + 60, len(P))) if c["ra"][i] < g + 3]
        T["pitch"] = max((c["pitch"][i] for i in near), default=None)
        t = [(c["tail"][i], i) for i in near if c["tail"][i] is not None]
        T["tail"] = min(t) if t else None
        after = [i for i in range(lo, len(P)) if 1 < f.u[i] - f.u[lo] < 15 and P[i] in UP and c["ra"][i] < g + 40]      # (higher up it only levels off)
        T["sag"] = min(((c["vs"][i], i) for i in after), default=None)
        if r and r.get("len"):
            T["left"] = r["len"] - along(r, c["x"][lo], c["z"][lo])
    else:
        T["stop"] = end
        T["vmax"], T["vmaxAt"] = max((c["v"][i], i) for i in range(a, len(P)))
        T["run"] = math.hypot(c["x"][-1] - c["x"][go], c["z"][-1] - c["z"][go])
        T["elevator"] = max((abs(c["ele"][i]) for i in range(a, end)), default=0)
        T["nose"] = max((c["pitch"][i] for i in range(a, end)), default=0) - c["pitch"][go]
        T["side"] = max((side(line, c["x"][i], c["z"][i]) for i in range(go, len(P))), key=abs)
    last = T.get("lift", end)
    W = [(abs(side(line, c["x"][i], c["z"][i])), i) for i in range(go, last + 1) if c["v"][i] > 5]
    T["wide"] = max(W) if W else None
    return T


def weigh(f, i):
    """How many seconds row i stands for: a recorder may write fewer lines while nothing happens"""
    return min(max(f.u[i] - f.u[i - 1], 0.0), 3.0) if i else 0.0


def heavy(L, q):
    """[(value, seconds)] -> the value that q of the time stays below"""
    L = sorted(L)
    rest = q * sum(w for _, w in L)
    for v, w in L:
        rest -= w
        if rest <= 1e-9:
            return v
    return L[-1][0] if L else None


def climb(f, lo):
    """from the liftoff to the height it was going to"""
    c, P, n = f.c, f.c["phase"], len(f)
    A = [i for i in range(lo, n) if P[i] == "AIR"]
    if not A or f.u[A[-1]] - f.u[A[0]] < 5:
        return None
    first = next((i for i in A if abs(c["vs"][i]) < 1 and c["ra"][i] > 30 and f.u[i] - f.u[lo] > 8 and f.u[-1] - f.u[i] > 3 and all(abs(c["y"][j] - c["y"][i]) < 6 for j in range(i, at(f, f.u[i] + 6) + 1))), None)
    if first is None:
        return None
    s = f.u[first] - f.u[lo]
    up = c["y"][first] - c["y"][lo]
    slow = min(((c["v"][i], i) for i in range(lo, first + 1)), default=None)
    want = [c["spdT"][i] for i in range(lo, first + 1) if c["spdT"][i] and c["vert"][i] == "VNAV"]      # what it was told to fly: slowing down to that is no fault
    return {"top": first, "seconds": s, "up": up, "rate": up / max(s, 1), "steep": heavy([(c["vs"][i], weigh(f, i)) for i in range(lo, first + 1)], 0.9), "slow": slow, "want": min(c["v"][lo], max(want)) if want else c["v"][lo]}


def upsets(f):
    """moments at which it was thrown about: on its side, on its tail, or suddenly without speed. -> [(row, last row, "bank" | "nose" | "speed")]"""
    c, P, out = f.c, f.c["phase"], []
    for i in range(3, len(f)):
        if P[i] not in UP:
            continue
        k = "bank" if abs(c["roll"][i]) > 80 else "nose" if abs(c["pitch"][i]) > 55 else "speed" if c["v"][i - 3] > 30 and c["v"][i] < 0.55 * c["v"][i - 3] and c["t"][i] - c["t"][i - 3] < 1.5 else None
        if k:
            if out and f.u[i] - f.u[out[-1][1]] < 25:
                out[-1][1] = i
            else:
                out.append([i, i, k])
    return [tuple(o) for o in out]


def cruise(f, bad=()):
    """How well it keeps height and speed, where it is asked to keep one of them. bad: upsets(f), they are another matter"""
    c, P, n = f.c, f.c["phase"], len(f)
    H, S, R, full, air = [], [], [], 0, 0
    out = set()
    for a, b, _ in bad:
        out.update(range(a, at(f, f.u[b] + 60) + 1))
    mode, hs, vs, level = None, 0, 0, None      # what it is asked for, since when, and the height once it has been there
    for i in range(1, n):
        if P[i] != "AIR" or i in out:
            mode, vs, level = None, i, None
            continue
        w = weigh(f, i)
        air += w
        full += w if c["thr"][i] > 0.98 else 0
        if c["spdT"][i] is None or c["spdT"][i] != c["spdT"][i - 1] or c["lat"][i] == "MAN" or c["vert"][i] == "MAN":
            vs = i
        # VNAV writes its target down (on the way down it is still the old one: that does not count). A height set by hand is not in the recording: there it is the height at which it levelled off
        m = ("VNAV", c["hT"][i]) if c["vert"][i] == "VNAV" and c["hT"][i] is not None and c["vph"][i] != "DES" else ("ALT", None) if c["vert"][i] == "ALT" else None
        if m is None or mode is None or m[0] != mode[0] or m[1] is not None and abs(m[1] - mode[1]) > 0.05 or m[0] == "ALT" and abs(c["vs"][i]) > 4:
            mode, hs, level = m, i, None
        if mode is None:
            continue
        if level is None and abs(c["vs"][i]) < 0.8:
            if mode[0] == "ALT":
                if f.u[i] - f.u[hs] > 10:
                    level = c["y"][i]
            elif abs(c["y"][i] - mode[1]) < 3:
                level = mode[1]
        if level is not None:
            H.append((abs(c["y"][i] - level), i, level))
            if f.u[i] - f.u[vs] > 25 and abs(c["roll"][i]) < 8:
                S.append((abs(c["v"][i] - c["spdT"][i]), i))
            if c["p"][i] is not None and abs(c["bankT"][i]) < 2:
                R.append((c["p"][i] ** 2, w))
    long = lambda I: sum(weigh(f, i) for i in I)
    if len(H) < 5 or long(h[1] for h in H) < 10:
        return None
    rocking = sum(w for _, w in R)
    K = {"height": heavy([(h[0], weigh(f, h[1])) for h in H], 0.95), "heightAt": max(H)[1], "worst": max(H)[0], "level": max(H, key=lambda h: h[2])[2], "from": H[0][1], "to": H[-1][1], "seconds": 0.0, "speed": None,
         "rock": math.sqrt(sum(v * w for v, w in R) / rocking) if rocking > 10 else None, "full": full / max(air, 0.1), "low": min(H, key=lambda h: c["y"][h[1]])[1]}
    if len(S) > 4 and long(i for _, i in S) > 10:
        mean = lambda of, q: heavy([(of(i), weigh(f, i)) for _, i in S], q)
        K["speed"], K["speedAt"], K["want"] = mean(lambda i: abs(c["v"][i] - c["spdT"][i]), 0.9), max(S)[1], mean(lambda i: c["spdT"][i], 0.5)
        K["slower"] = mean(lambda i: c["v"][i] - c["spdT"][i], 0.5)
    prev = None
    for _, i, _ in H:
        if prev is not None and i == prev + 1:
            K["seconds"] += f.u[i] - f.u[prev]
        prev = i
    return K


def flare_x(v, gs, tch=3.0, v0=0.9):
    """src/fms.lua FR.flX: how far behind the point the glideslope aims at the flare ends"""
    v, tn = v * 0.93, math.tan(math.radians(gs))
    s = v * tn
    t = max(6.5, (s - v0) / max(0.45, (0.075 - 0.005 * min(max(s - 8, 0), 3)) * (s + v0)))
    return v * t - ((s + v0) / 2 * t - tch) / tn


def aim_rule(length):
    """src/fms.lua FR.tdRule: where it touches down when nothing is set (guide: Aim point)"""
    n = length or 1600
    return 170 if n < 800 else 250 if n < 1200 else 300 if n < 2400 else 400


def approach(f, a, b, rw):
    """rows a..b: the last way down (phase APPROACH)"""
    c, n = f.c, b - a + 1
    if n < 30:
        return None
    A = {"from": a, "to": b, "seconds": f.u[b] - f.u[a], "height": c["y"][a] - c["y"][b] + max(c["ra"][b], 0)}
    I = [i for i in range(a, b + 1) if f.u[i] - f.u[a] > 6 and c["vert"][i] == "GS"]
    G = [(abs(c["y"][i] - c["hT"][i]), i) for i in I if c["hT"][i] is not None]
    if len(G) > 20:
        A["slope"], A["slopeAt"] = max(G)
        A["slopeEnd"] = c["y"][G[-1][1]] - c["hT"][G[-1][1]]
        low = [g for g in G if c["ra"][g[1]] < max(50, c["ra"][b] + 10)]
        A["slopeLow"], A["slopeLowAt"] = max(low) if low else (None, None)
        s = quantile([d for d, _ in G], 0.5)
        A["slopeMid"] = s
    X = [(abs(c["xtk"][i]), i) for i in I if c["lat"][i] == "LOC" and f.u[b] - f.u[i] < 25]
    if len(X) > 20:
        A["side"], A["sideAt"] = max(X)
    V = [(abs(c["v"][i] - c["spdT"][i]), i) for i in I if c["spdT"][i] and f.u[b] - f.u[i] < 25]
    if len(V) > 20:
        A["speed"], A["speedAt"] = max(V)
        A["vapp"] = c["spdT"][V[-1][1]]
        A["fast"] = quantile([c["v"][i] - c["spdT"][i] for _, i in V], 0.5)
    # the glideslope itself: how steep, and where it meets the runway (the last 12 seconds: before that it bends)
    if rw:
        L = [(along(rw, c["x"][i], c["z"][i]), c["hT"][i]) for i in I if c["hT"][i] is not None and f.u[b] - f.u[i] < 12 and c["lat"][i] == "LOC"]
        if len(L) > 30:
            ax, ay = sum(p[0] for p in L) / len(L), sum(p[1] for p in L) / len(L)
            q = sum((p[0] - ax) ** 2 for p in L)
            m = sum((p[0] - ax) * (p[1] - ay) for p in L) / q if q else 0
            if -1 < m < -0.02 and max(abs(ay + m * (p[0] - ax) - p[1]) for p in L) < 1.5:
                A["gs"] = math.degrees(math.atan(-m))
                A["line"] = (ax, ay, m)
    return A


def landing(f, td, rw, A):
    c, P, n = f.c, f.c["phase"], len(f)
    g = floor_ra(f)
    fl = td
    while fl > 0 and P[fl - 1] == "FLARE":
        fl -= 1
    last = [i for i in range(max(td - 8, 0), td + 1) if f.u[td] - f.u[i] <= 0.32]
    L = {"at": td, "flare": fl, "flareSeconds": f.u[td] - f.u[fl], "flareHeight": c["ra"][fl] - g, "sink": max(-min(c["vs"][i] for i in last), 0.0), "v": c["v"][td], "pitch": c["pitch"][td], "bank": c["roll"][td], "side": side(rw, c["x"][td], c["z"][td]) if rw else c["xtk"][td]}
    t = [(c["tail"][i], i) for i in range(fl, n) if c["tail"][i] is not None and f.u[i] - f.u[td] < 3]
    L["tail"] = min(t) if t else None
    hop = [i for i in range(td + 1, n) if 0.3 < f.u[i] - f.u[td] < 8 and P[i] == "ROLLOUT"]
    j = next((q for q in range(len(hop)) if c["ra"][hop[q]] - g < 0.3), None)      # first the wheels were really down
    H = [(c["ra"][i] - g, i) for i in hop[j:]] if j is not None else []
    L["hop"] = max(H) if H else None
    up = [(c["vs"][i], i) for i in hop if c["ra"][i] - g > 0.8]
    if up and max(up)[0] > 0.6:
        L["hop"] = max((c["ra"][i] - g, i) for _, i in up)
    x = along(rw, c["x"][td], c["z"][td]) if rw else None
    if rw and rw.get("start"):
        L["past"] = x
    if A and "line" in A and rw and "vapp" in A:
        ax, ay, m = A["line"]
        rest = quantile([c["y"][i] for i in range(td, n) if P[i] in ("ROLLOUT", "PARKED") and c["v"][i] < 40 and c["ra"][i] - g < 0.3], 0.5)
        if rest is not None and c["ra"][td] - g < 3:
            meets = ax + (rest + 3 - ay) / m      # (it crosses the start 3 m high, TCH)
            L["line"] = meets + flare_x(A["vapp"], A["gs"])
    if "past" in L:
        # the aim point: what is set for the runway, or the rule. The autopilot moves the glideslope by up to 250 m to hit it (it learns from its landings);
        # when the glideslope leads somewhere else altogether, it had to land there (short runway, hill)
        L["aim"] = max(rw["aim"] if rw.get("aim") is not None else aim_rule(rw.get("len")), 150)
        L["moved"] = "line" in L and abs(L["line"] - L["aim"]) > 275
        if L["moved"]:
            L["aim"] = L["line"]
        L["miss"] = L["past"] - L["aim"]
    return L


def rollout(f, td, rw):
    c, P, n = f.c, f.c["phase"], len(f)
    e = next((i for i in range(td, n) if c["v"][i] < 1.6), None)
    b = e if e is not None else n - 1
    R = {"to": b, "stopped": e is not None, "run": math.hypot(c["x"][b] - c["x"][td], c["z"][b] - c["z"][td]), "seconds": f.u[b] - f.u[td], "v": c["v"][b]}
    if rw:
        W = [(abs(side(rw, c["x"][i], c["z"][i])), i) for i in range(td, b + 1)]
        R["side"], R["sideAt"] = max(W)
        R["end"] = side(rw, c["x"][b], c["z"][b])
        if rw.get("len"):
            R["left"] = rw["len"] - along(rw, c["x"][b], c["z"][b])
        R["askew"] = wrap(c["hdg"][b] - rw["crs"])
    return R


def ending(f):
    """How the recording of this flight ends: "stopped" | "rolling" | "air" | "crash" """
    c, n = f.c, len(f)
    g, e = floor_ra(f), n - 1
    if c["v"][e] < 1.6 and (abs(c["ra"][e] - g) < 3 or c["phase"][e] in ("PARKED", "ROLLOUT")):
        # a sudden stop from flying speed is no rollout
        i = next((i for i in range(n - 1, 0, -1) if c["v"][i - 1] > 25), None)
        i = i if i and c["v"][i] < 0.3 * c["v"][i - 1] and c["t"][i] - c["t"][i - 1] < 1.5 else None
        return ("crash", i) if i else ("stopped", e)
    if c["v"][e] < 1.6:      # it hangs somewhere above the ground that the autopilot knows: in a hill or a tree. (Nothing at all moves: then only the game stands still)
        i = next((i for i in range(n - 1, 0, -1) if c["v"][i - 1] > 25), 0)
        return ("crash", i) if i and abs(c["pitch"][e] - c["pitch"][i - 1]) + abs(c["roll"][e] - c["roll"][i - 1]) > 0.5 else ("air", e)
    h, fall = c["ra"][e] - g, -c["vs"][e]
    if c["phase"][e] in UP and (fall > max(4, 0.115 * c["v"][e]) and h < 3 * fall if c["phase"][e] != "FLARE" else fall > 3 and h < 0.7 * fall):
        return "crash", e      # it falls more than twice as steeply as in an approach, and less than 3 seconds are left: the last lines were never written
    return ("rolling", e) if c["phase"][e] in ("ROLLOUT", "TAKEOFF", "PARKED", "TAXI") else ("air", e)


def tries(f):
    """go-arounds: rows at which an approach was broken off"""
    out = []
    R = runs(f)
    for k in range(len(R) - 1):
        if R[k][0] in ("APPROACH", "FLARE") and R[k + 1][0] == "AIR" and f.u[R[k + 1][2]] - f.u[R[k + 1][1]] > 4 and R[k + 1][1] < len(f) - 1:
            out.append(R[k + 1][1])
    return out


def hands(f):
    """seconds and first row of flying by hand"""
    c, s, a = f.c, 0.0, None
    for i in range(1, len(f)):
        if c["phase"][i] == "MANUAL" or c["phase"][i] == "AIR" and (c["lat"][i] == "MAN" or c["vert"][i] == "MAN"):
            s += f.u[i] - f.u[i - 1]
            a = i if a is None else a
    return s, a


def size(f):
    """Half the wing span and the length, from the room under the wing tips and the ends that the autopilot works out: for the picture of the aircraft"""
    c = f.c
    a = b = 0.0
    for i in range(0, len(f), 3):
        if c["wl"][i] is None or c["wr"][i] is None:
            continue
        s = math.sin(math.radians(c["roll"][i]))
        if abs(s) > 0.05:
            a += s * (c["wl"][i] - c["wr"][i])
            b += 2 * s * s
    h = a / b if b > 0.05 else None
    p = q = 0.0
    m = [i for i in range(0, len(f), 3) if c["nose"][i] is not None and c["tail"][i] is not None]
    if len(m) > 50:
        X, Y = [math.sin(math.radians(c["pitch"][i])) for i in m], [c["nose"][i] - c["tail"][i] for i in m]
        mx, my = sum(X) / len(X), sum(Y) / len(Y)
        p, q = sum((x - mx) * (y - my) for x, y in zip(X, Y)), sum((x - mx) ** 2 for x in X)
    l = p / q if q > 0.02 else None
    return {"span": round(2 * h, 1) if h and 1 < h < 200 else None, "length": round(l, 1) if l and 2 < l < 400 else None}
