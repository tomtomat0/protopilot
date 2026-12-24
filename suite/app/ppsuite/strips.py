"""Runways and the real land: the hills before a runway, and flat places for a new one."""
import math
import time

from .heights import N, NONE

AIM, OVER, ROOM = 80, 3, 15      # as the flight computer has them: aim point, height over the threshold, room above a hill (APPDEF, CFG.obsClear in fms.lua)
LOOK = 9000                      # how far before the runway it looks (FR.hillFit)
USUAL, STEEP, MOST = 2.5, 5.0, 8.0      # degrees: the usual glideslope, one that is still easy, the steepest of most aircraft


def ways(crs):
    a = math.radians(crs)
    return math.sin(a), -math.cos(a)


def ident(crs):
    n = round(crs / 10) % 36
    return "%02d" % (n or 36)


def turned(r):
    """The same runway from the other end"""
    if not r.get("len"):
        return None
    dx, dz = ways(r["crs"])
    return dict(r, x=r["x"] + dx * r["len"], z=r["z"] + dz * r["len"], crs=(r["crs"] + 180) % 360, name=None, elev=r.get("elev2") or r.get("elev"))


def low(d):
    """Lower than this, d metres before the runway, is no hill: the usual way in passes well over it"""
    return 2 + 0.02 * d


def slope(d, h):
    """The glideslope that passes a hill of h metres, d metres before the runway. Close to the runway less room is needed"""
    return math.degrees(math.atan2(h + min(ROOM, 4.5 + 0.035 * d) - OVER, d + AIM))


def beside(d, c):
    """A hill c metres beside the way in counts as this much lower (as in FR.hillFit)"""
    return max(0.0, abs(c) - 60 - 0.1 * d)


def corridor(land, r, far, l, near=0, wide=200):
    """The tiles of the way in: (tile, x, z, size of a column)"""
    dx, dz = ways(r["crs"])
    s = N << l
    seen = set()
    d = near
    while d <= far + s:
        w = 60 + 0.1 * d + wide
        for i in range(-int(w // (s / 2)) - 1, int(w // (s / 2)) + 2):
            c = i * s / 2
            x, z = r["x"] - dx * d - dz * c, r["z"] - dz * d + dx * c
            seen.add((int(x // s), int(z // s)))
        d += s / 2
    for x, z in sorted(seen):
        # (does it lie on the way at all? its middle against its half diagonal)
        mx, mz = (x + 0.5) * s - r["x"], (z + 0.5) * s - r["z"]
        a, c = -(mx * dx + mz * dz), abs(-mx * dz + mz * dx)
        if near - 0.71 * s <= a <= far + 0.71 * s and c <= 60 + 0.1 * max(a, 0) + wide + 0.71 * s:
            yield land.tile(l, x, z), x * s, z * s, 1 << l


def approach(land, r, far=LOOK, most=4):
    """What stands before a runway {"x", "z", "crs", "elev" (or None), "len"}: {"gs": the glideslope that passes everything, "known": how much of the last 3 km is known (0..1), "knownFar",
    "hills": [{"x", "y", "z", "d": metres before the runway, "c": metres right of the way, "h": metres above it, "gs"}] the one that decides first}"""
    e = r.get("elev")
    if e is None:
        e = land.height(int(r["x"] // 1), int(r["z"] // 1))
    dx, dz = ways(r["crs"])
    hits, seen, all_ = [], [0, 0], [0, 0]
    if e is None:
        return {"gs": None, "known": 0.0, "knownFar": 0.0, "hills": [], "elev": None}
    for l, a, b in ((2 if land.r.exact else 3, 0, min(3000, far)), (3, 3000, far)):      # (region files are remembered at level 3)
        if b <= a:
            continue
        for t, X, Z, s in corridor(land, r, b, l, a, 200 if a else 150):
            high = max(t.top) if t else NONE
            for j in range(0, N):
                pz = Z + (j + 0.5) * s - r["z"]
                qx = X + 0.5 * s - r["x"]
                # d = -(x dx + z dz), c = -x dz + z dx: both run evenly along a row
                d0, c0 = -(qx * dx + pz * dz), -qx * dz + pz * dx
                for i in range(0, N, 1 if high > e else 2):
                    d, c = d0 - i * s * dx, c0 - i * s * dz
                    if not a <= d < b:
                        continue
                    m = beside(d, c)
                    h = t.top[j * N + i] if t else NONE
                    if not m:
                        all_[a > 0] += s * s
                        if h != NONE:
                            seen[a > 0] += s * s
                    if h == NONE or h - m - e <= low(d):
                        continue
                    hits.append((slope(d, h - m - e), d, c, h, X + i * s, Z + j * s, s))
    hits.sort(reverse=True)
    hills = []
    for g, d, c, h, x, z, s in hits:
        if len(hills) >= most or g <= USUAL:
            break
        if any((x - q["x"]) ** 2 + (z - q["z"]) ** 2 < 500 ** 2 or (x - q["at"][0]) ** 2 + (z - q["at"][1]) ** 2 < 500 ** 2 for q in hills):
            continue
        # the top of this hill: up from there as long as it goes up, but not away from the way in
        top, at, s0 = h, (x, z), (x, z)
        l = 2 if s == 4 else 3
        while True:
            best = max(((land.height(at[0] + u * s, at[1] + v * s, l) or NONE), at[0] + u * s, at[1] + v * s) for u in range(-3, 4) for v in range(-3, 4))
            q = -((best[1] - r["x"]) * dx + (best[2] - r["z"]) * dz)
            if best[0] <= top or q < 0 or beside(q, -(best[1] - r["x"]) * dz + (best[2] - r["z"]) * dx) > 0 and best[0] - top < 3:
                break
            top, at = best[0], best[1:]
        d1, c1 = -((at[0] - r["x"]) * dx + (at[1] - r["z"]) * dz), -(at[0] - r["x"]) * dz + (at[1] - r["z"]) * dx
        hills.append({"x": at[0], "y": int(top), "z": at[1], "d": round(d1), "c": round(c1), "h": round(top - e), "gs": round(g, 1), "at": s0})
    n = lambda k: round(seen[k] / all_[k], 3) if all_[k] else 0.0
    return {"gs": round(max([USUAL] + [q["gs"] for q in hills]), 1), "known": n(0), "knownFar": n(1) if far > 3000 else None, "hills": [{k: v for k, v in q.items() if k != "at"} for q in hills], "elev": e}


def say(A):
    """approach() in the words of the page: (light, text)"""
    if A["gs"] is None or A["known"] < 0.05 and not (A["hills"] and A["gs"] > 3.5):      # (a hill that is known counts, however little is known)
        return "gray", "The land before it is not known yet."
    part = "" if A["known"] >= 0.9 else " Only %d %% of the last 3 km is known." % round(100 * A["known"])
    if not A["hills"]:
        return "gray" if part else "green", "No hills in the way." + part
    q = A["hills"][0]
    where = "%s before it (Y %d)" % ("%d m" % (round(q["d"], -1)) if q["d"] < 1000 else "%.1f km" % (q["d"] / 1000), q["y"])
    if A["gs"] <= 3.5:
        return "yellow" if part else "green", "A low hill %s. No problem.%s" % (where, part)
    if A["gs"] <= STEEP:
        return "yellow", "A hill %s: the aircraft comes in at %.1f°.%s" % (where, A["gs"], part)
    if A["gs"] <= MOST:
        return "yellow", "A hill %s: a steep way in, %.1f°. It needs a longer runway.%s" % (where, A["gs"], part)
    return "red", "Too steep: a hill %s needs %.0f°. Land from the other side.%s" % (where, A["gs"], part)


# ------------------------------------------------------------------------------------------------ a place for a new runway
Q = 16      # metres: the squares the search looks at first


class Flat:
    """The ground of an area as squares of 16 m"""

    def __init__(self, land, box, step=None):
        l = 2 if land.r.exact else 3
        s = N << l
        self.x0, self.z0 = int(box[0] // s) * s, int(box[1] // s) * s
        self.w, self.h = int(-(-(box[2] - self.x0) // s)) * (s // Q), int(-(-(box[3] - self.z0) // s)) * (s // Q)
        self.v = [None] * (self.w * self.h)
        per = s // Q
        for x, z, q in land.many(l, land.r.have(l, self.x0, self.z0, self.x0 + self.w * Q, self.z0 + self.h * Q), -(Q >> l), step):
            ox, oz = (x * s - self.x0) // Q, (z * s - self.z0) // Q
            for j in range(per):
                if 0 <= oz + j < self.h:
                    a = (oz + j) * self.w + ox
                    if 0 <= ox and ox + per <= self.w:
                        self.v[a:a + per] = q[j * per:(j + 1) * per]

    def at(self, x, z):
        i, j = int((x - self.x0) // Q), int((z - self.z0) // Q)
        return self.v[j * self.w + i] if 0 <= i < self.w and 0 <= j < self.h else None

    def before(self, x, z, crs, e, far=3000):
        """Roughly the glideslope that passes the hills before a runway here, and how much is known"""
        dx, dz = ways(crs)
        g, n, k, d = USUAL, 0, 0, 40
        while d < far:
            w = 60 + 0.1 * d
            c = -w
            while c <= w:
                q = self.at(x - dx * d - dz * c, z - dz * d + dx * c)
                n += 1
                if q:
                    k += 1
                    h = q[2] - e
                    if h > low(d):
                        g = max(g, slope(d, h))
                c += max(w / 2, 32)
            d += 40 if d < 800 else 80
        return g, k / n


def cost(g, known):
    """What a way in is worth, in blocks one would rather move"""
    c = 0 if g <= 3 else (g - 3) * 1500 if g <= STEEP else 3000 + (g - STEEP) * 4000
    return min(c, 40000) + 4000 * (1 - known)


def sites(land, area, length=1000, width=40, most=6, step=None, limit=20.0):
    """Flat places for a runway in area (x0, z0, x1, z1): [{"a": {"x", "z", "crs"}, "b": the other end, "elev", "len", "width", "cut": blocks to take away, "fill": to put there, "move": both, "trees": columns with trees,
    "water": share of water, "apA", "apB": approach() from both ends, "cost"}], the best first"""
    tell = step or (lambda p: None)
    F = Flat(land, area, lambda p: tell(0.45 * p))
    dirs = [k * 10 for k in range(18)]
    half, W = width / 2, []
    n = max(int(length // 32), 2)
    lines = []
    for a in dirs:
        dx, dz = ways(a)
        order = sorted(range(n + 1), key=lambda i: (bin(i).count("1") - (i in (0, n)) * 9, i))      # the ends and the middle first: a hill is met sooner
        P = []
        for i in order:
            d = length * i / n
            P += [(dx * d - dz * c, dz * d + dx * c) for c in ((0, -half, half) if width > Q else (0,))]
        lines.append((a, P, dx, dz))
    end, tried = time.time() + limit, 0
    wide, high, v, x00, z00 = F.w, F.h, F.v, F.x0, F.z0
    x1, z1 = min(area[2], x00 + wide * Q), min(area[3], z00 + high * Q)
    grid, done, near = 256, False, 6
    # first wide apart, then closer; first nearly flat land, then rougher
    while grid >= 32 and not done:
        for ox in range(int(max(area[0], x00)), int(x1), grid):
            for oz in range(int(max(area[1], z00)), int(z1), grid):
                if grid < 256 and not (ox - int(max(area[0], x00))) % (2 * grid) and not (oz - int(max(area[1], z00))) % (2 * grid):
                    continue
                q = F.at(ox, oz)
                if not q or grid < 64 and (q[1] - q[0] > near or q[3]):      # (the last look, for narrow valleys: only from flat dry ground)
                    continue
                for a, P, dx, dz in lines:
                    tried += 1
                    lo, hi, L, wet = q[0], q[1], [], 0
                    for px, pz in P:
                        i, j = int((ox + px - x00) // Q), int((oz + pz - z00) // Q)
                        c = v[j * wide + i] if 0 <= i < wide and 0 <= j < high else None
                        if not c:
                            break
                        if c[0] < lo:
                            lo = c[0]
                        if c[1] > hi:
                            hi = c[1]
                        if hi - lo > near * 4:
                            break
                        wet += c[3]
                        L.append(c[0] + c[1])
                    else:
                        L.sort()
                        m = L[len(L) // 2]
                        dirt = sum(abs(u - m) for u in L) / 2 / len(L) * length * width
                        W.append((dirt + 6.0 * wet / len(L) * length * width, ox, oz, a, m / 2))
            if time.time() > end:
                done = True
                break
        W.sort()
        W = W[:3000]
        if len([w for w in W if w[0] < 1500]) > 400:
            break
        grid //= 2
        tell(0.45 + 0.1 * (256 // max(grid, 1)) / 4)
    # with the way in from both ends
    R = []
    for c, x, z, a, e in W[:1500]:
        dx, dz = ways(a)
        ga, ka = F.before(x, z, a, e)
        gb, kb = F.before(x + dx * length, z + dz * length, a + 180, e)
        A, B = sorted((cost(ga, ka), cost(gb, kb)))
        R.append((c + A + 0.5 * B, x, z, a, e))
        if len(R) % 100 == 0 and time.time() > end + 10:
            break
    R.sort()
    tell(0.7)

    def middle(r):
        dx, dz = ways(r[3])
        return r[1] + dx * length / 2, r[2] + dz * length / 2
    some = []
    for r in R:
        if all(math.dist(middle(r), middle(o)) > max(length * 0.6, 400) for o in some):
            some.append(r)
        if len(some) >= most * 2:
            break
    out = []
    for i, (_, x, z, a, e) in enumerate(some):
        s = exact(land, x, z, a, length, width)
        tell(0.7 + 0.3 * (i + 1) / len(some))
        if s:
            out.append(s)
    out.sort(key=lambda s: s["cost"])
    return out[:most]


def exact(land, x, z, crs, length, width):
    """One place, column by column"""
    dx, dz = ways(crs)
    X = [x, x + dx * length]
    Z = [z, z + dz * length]
    m, H, trees, wet, n = width / 2 + 1, {}, 0, 0, 0
    for bx in range(int(min(X) - m), int(max(X) + m) + 1):
        for bz in range(int(min(Z) - m), int(max(Z) + m) + 1):
            u, w = bx + 0.5 - x, bz + 0.5 - z
            if not (0 <= u * dx + w * dz <= length and abs(-u * dz + w * dx) <= width / 2):
                continue
            n += 1
            t = land.tile(0, bx // N, bz // N) or None
            i = bz % N * N + bx % N
            if not t or t.low[i] == NONE:
                continue
            g = t.low[i]
            H[g] = H.get(g, 0) + 1
            trees += t.top[i] > g
            wet += t.wet[i]
    k = sum(H.values())
    if not n or k < 0.95 * n:
        return None
    c, e = 0, None
    for h in sorted(H):      # the height in the middle needs the fewest blocks
        c += H[h]
        if 2 * c >= k:
            e = h
            break
    cut, fill = sum((h - e) * q for h, q in H.items() if h > e), sum((e - h) * q for h, q in H.items() if h < e)
    A = {"x": round(x), "z": round(z), "crs": crs % 360, "len": length, "elev": e}
    B = {"x": round(X[1]), "z": round(Z[1]), "crs": (crs + 180) % 360, "len": length, "elev": e}
    a, b = approach(land, A, 3000), approach(land, B, 3000)
    ca, cb = sorted((cost(a["gs"], a["known"]), cost(b["gs"], b["known"])))
    return {"a": A, "b": B, "elev": e, "len": length, "width": width, "cut": cut, "fill": fill, "move": cut + fill, "trees": trees, "water": round(wet / k, 3), "apA": a, "apB": b,
            "low": min(H), "high": max(H), "cost": round(cut + fill + 0.5 * trees + 6 * wet + ca + 0.5 * cb)}
