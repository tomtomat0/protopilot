"""The debriefing: what a flight instructor would say about one flight, and whether the flights get better. The numbers come from measure.py. The limits below were set with
more than a hundred recorded flights of a real plane: what nearly all good flights manage is green, what only the bad ones show is yellow or red (tests/test_replay.py)."""
import math
from datetime import datetime

from . import measure as M
from .flightlog import quantile

MONTH = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split()
LETTER = ((90, "A", "Very good"), (78, "B", "Good"), (62, "C", "Fair"), (40, "D", "Needs work"), (0, "E", "Bad"))
WEIGHT = {"takeoff": 2, "climb": 1, "cruise": 1.5, "approach": 2, "landing": 4, "rollout": 1.5}
HIDE = {"takeoff": 0.55, "climb": 0.35, "approach": 0.5, "landing": 0.9, "way": 0.5, "end": 1}      # how much of a bad part shows in the grade, however good the rest was
TITLE = {"takeoff": "Takeoff", "climb": "Climb", "way": "On the way", "cruise": "Cruise", "approach": "Approach", "landing": "Landing", "rollout": "Rollout", "end": "The end"}
# value -> points of 100, straight lines in between
CURVE = {
    "to_side": ((3, 97), (8, 82), (15, 62), (22, 45), (40, 10)), "tail": ((0, 0), (0.4, 45), (0.8, 78), (1.2, 100)), "to_left": ((0, 0), (50, 40), (150, 75), (300, 100)),
    "sag": ((0.6, 100), (1, 88), (2, 62), (4, 20)), "slow": ((4, 100), (8, 78), (15, 40)), "full": ((0.1, 100), (0.4, 76), (0.8, 50)),
    "hold": ((4, 100), (6, 92), (10, 75), (15, 55), (30, 20)), "drop": ((9, 100), (15, 82), (30, 58), (80, 30), (200, 5)), "speed": ((1, 100), (3, 85), (6, 65), (12, 35)), "rock": ((1, 100), (3, 88), (6, 65), (12, 25)),
    "ap_slope": ((3, 100), (6, 85), (10, 68), (15, 45), (30, 8)), "ap_side": ((5, 100), (10, 84), (20, 58), (30, 30), (45, 0)), "ap_speed": ((2, 100), (4, 85), (7, 60), (14, 20)),
    "sink": ((1.5, 100), (2, 90), (2.6, 72), (3, 54), (4, 25), (6, 0)), "side": ((1, 100), (3, 88), (6, 62), (12, 30), (22, 0)), "miss": ((60, 100), (120, 88), (200, 72), (300, 55), (600, 15)),
    "hop": ((0.5, 100), (1, 78), (2, 50), (4, 10)), "bank": ((2, 100), (4, 80), (8, 40)), "ro_side": ((4, 100), (8, 80), (15, 50), (25, 10)), "ro_left": ((0, 0), (50, 45), (150, 80), (250, 100))}


def limits(v=None, span=None, length=None, runway=None):
    """How much wider or narrower each limit is for this aircraft. The CURVEs were set with a plane of 80 x 80 blocks that comes in at 80 m/s on about 1600 m of runway: for that one all are 1.
    Distances along the runway and errors in speed grow with the approach speed (the same seconds, the same per cent). Room beside the centreline and under the tail goes with the size, but less than in proportion,
    because the runway stays as wide as it is. A long wing touches the ground at less bank. How hard it may touch down does not change: a wheel feels the same blow under every aircraft.
    The recording does not hold the mass; the approach speed stands for it (it comes from mass and wing area)."""
    to = lambda x, a, b: max(a, min(b, x))
    V = v / 80 if v else 1.0
    size = max(span or 0, length or 0)
    z = to(math.sqrt(size / 80 if size else V), 0.7, 1.2)
    k = {"to_side": z, "side": z, "ro_side": z, "ap_side": z, "ap_slope": to(math.sqrt(V), 0.7, 1.3), "ap_speed": to(V, 0.4, 1.8), "speed": to(V, 0.4, 1.8), "slow": to(V, 0.35, 1.8), "sag": to(V, 0.6, 1.5),
         "to_left": to(V, 0.25, 2), "ro_left": to(V, 0.25, 2), "miss": to(V if V > 1 else math.sqrt(V), 0.7, 2) * to(math.sqrt((runway or 1600) / 1600), 0.75, 1.5), "tail": to(math.sqrt((length or size or 80 * V) / 80), 0.55, 1), "bank": to(80 / (span or size or 80), 0.8, 2.5)}
    return k


def score(k, v, by=None):
    """by: limits() of the aircraft"""
    C, v = CURVE[k], v / (by or {}).get(k, 1)
    if v <= C[0][0]:
        return float(C[0][1])
    for (a, p), (b, q) in zip(C, C[1:]):
        if v <= b:
            return p + (q - p) * (v - a) / (b - a)
    return float(C[-1][1])


light = lambda p: "gray" if p is None else "green" if p >= 78 else "yellow" if p >= 50 else "red"


def letter(p):
    p = round(p)
    return next({"letter": l, "word": w, "points": p} for m, l, w in LETTER if p >= m)


def when(t):
    d = datetime.fromtimestamp(t)
    return "%d %s %d, %02d:%02d" % (d.day, MONTH[d.month - 1], d.year, d.hour, d.minute)


clock = lambda s: "%d:%02d" % divmod(int(s), 60)
lr = lambda v: "right" if v > 0 else "left"
metres = lambda v: "%.1f m" % v if abs(v) < 9.95 else "%.0f m" % v


def much(s):
    return "%d s" % round(s) if s < 90 else "%d min %02d s" % divmod(round(s), 60)


def runway_name(r):
    """What the player calls it; without a name the direction, as it is painted on runways"""
    if r.get("name"):
        return r["name"]
    if r.get("of"):
        return r["of"] + ", other side"
    n = round(r["crs"] / 10) % 36 or 36
    return "runway %02d" % n


class Section:
    def __init__(self, key):
        self.key, self.lines, self.numbers, self.marks, self.u = key, [], [], [], None

    def say(self, text, points=None, u=None, light_=None, mark=True):
        """One sentence. points: how good this was (None: only for information)"""
        l = light_ or light(points)
        self.lines.append({"light": l, "text": text, "u": None if u is None else round(u, 1)})
        if points is not None and mark:
            self.marks.append(points)
        return l

    def number(self, name, value, points=None, u=None):
        self.numbers.append({"name": name, "value": value, "light": light(points), "u": None if u is None else round(u, 1)})

    def points(self):
        return 0.5 * min(self.marks) + 0.5 * sum(self.marks) / len(self.marks) if self.marks else None

    def out(self):
        p = self.points()
        return {"key": self.key, "title": TITLE[self.key], "u": None if self.u is None else round(self.u, 1), "grade": letter(p) if p is not None else None, "lines": self.lines, "numbers": self.numbers}


class Report:
    """Collects while the flight is gone through from front to back"""

    def __init__(self, f):
        self.f, self.sections, self.change, self.events, self.notes, self.good, self.bad, self.m, self.cap = f, [], [], [], [], [], [], {}, 100
        self.by, self.vapp = {}, None

    def score(self, k, v):
        return score(k, v, self.by)

    def section(self, key):
        s = Section(key)
        self.sections.append(s)
        return s

    def todo(self, key, text, where=None, change=None, u=None, weight=50):
        """weight: how urgent (points lost)"""
        if all(c["key"] != key for c in self.change):
            self.change.append({"key": key, "text": text, "where": where, "change": change, "u": None if u is None else round(u, 1), "weight": round(weight)})

    def event(self, i, name, kind="mark"):
        self.events.append({"u": round(self.f.u[i], 1), "name": name, "kind": kind})


# ------------------------------------------------------------------------------------------------ the parts of a flight
def takeoff(R, T):
    f, c = R.f, R.f.c
    s = R.section("takeoff")
    u = f.u
    s.u = u[T["start"]]
    R.event(T["start"], "Takeoff")
    if not T["flew"]:
        return broken_off(R, T, s)
    lo, k = T["lift"], T["rotate"]
    where = "the centreline"
    R.event(k, "Nose up")
    R.event(lo, "Off the ground")
    if T["whole"]:
        s.say("It needed %.0f m and %.0f s to get off the ground. The nose came up at %.0f m/s, the wheels left the ground at %.0f m/s." % (T["run"], T["seconds"], T["vr"], T["vlo"]), u=u[k])
        s.number("Length", "%.0f m" % T["run"], u=u[T["start"]])
        R.m["run"] = T["run"]
    else:
        s.say("The recording begins while it is already rolling, so the length of the takeoff is not known. The wheels left the ground at %.0f m/s." % T["vlo"], u=u[lo])
    s.number("Nose up at", "%.0f m/s" % T["vr"], u=u[k])
    s.number("Off the ground at", "%.0f m/s" % T["vlo"], u=u[lo])
    d, wide = abs(T["side"]), T["wide"]
    p = R.score("to_side", d)
    if not T["rw"]:      # it may have started askew: then its first direction is not that of the runway
        s.say("When the wheels left the ground it was %s beside the line on which it started. I do not know this runway, so I cannot say how far that is from its centreline." % metres(d), None, u[lo])
        wide = None
    else:
        s.number("Beside the centreline", metres(d) + (" " + lr(T["side"]) if d >= 0.5 else ""), p, u[lo])
        R.m["offset"] = d
    if not T["rw"]:
        pass
    elif d < 3:
        s.say("It stayed on %s: %s beside it when the wheels left the ground." % (where, metres(d)), p, u[lo])
        R.good.append((p, "It took off straight along %s." % where))
    else:
        s.say("It ran to the %s: %s beside %s when the wheels left the ground." % (lr(T["side"]), metres(d), where), p, u[lo])
        if p < 80:
            R.bad.append((p, "it ran %.0f m to the %s during the takeoff" % (d, lr(T["side"])), u[lo]))
            R.todo("offset", "Keep it on the centreline during the takeoff. Let the controls check show whether the nose wheel is set up and turns the right way. Then look whether the plane pulls to one side: the same engines, wheels and weight on the left and on the right. Protopilot learns the pull while it rolls and forgets it when the computer is switched off.", "PERF > SYSTEMS > CONTROLS CHECK", None, u[lo], 100 - p)
    if wide and wide[0] > d + 4 and wide[0] > 8:
        s.say("On the way there it was up to %s beside it." % metres(wide[0]), R.score("to_side", wide[0]), u[wide[1]])
    if T["wait"] > 3 and T["pull"] is not None:
        i = T["pull"]
        far = math.hypot(c["x"][k] - c["x"][i], c["z"][k] - c["z"][i])
        s.say("The elevator pulled for %.0f s before the nose came up. That took %.0f m of the runway." % (T["wait"], far), u=u[i])
        if T.get("left") is not None and T["left"] < 300 * R.by.get("to_left", 1):
            R.todo("late", "The nose comes up late. A bigger elevator, or the centre of mass closer to the main wheels, shortens the takeoff.", None, None, u[i], 40)
    if T["tail"]:
        t, i = T["tail"]
        p = R.score("tail", t)
        s.number("Least tail room", metres(t), p, u[i])
        if p < 78:
            s.say("The tail came down to %s above the ground when the nose came up." % metres(t), p, u[i])
            R.bad.append((p, "the tail came within %s of the ground at the takeoff" % metres(t), u[i]))
            R.todo("to_tail", "More room under the tail at the takeoff: raise VR by about 5 m/s, or build longer main wheels.", "PERF > TAKEOFF > VR", None, u[i], 100 - p)
        else:
            s.marks.append(p)
    if T.get("left") is not None:
        p = R.score("to_left", T["left"])
        s.number("Runway left", "%.0f m" % T["left"], p, u[lo])
        if p < 78:
            s.say("When it left the ground there %s." % ("were only %.0f m of runway left" % T["left"] if T["left"] > 0 else "was no runway left any more: it was %.0f m behind its end" % -T["left"]), p, u[lo])
            R.bad.append((p, "the runway was nearly too short for the takeoff", u[lo]))
            R.todo("to_left", "Start further back, or make the runway longer.", "PERF > TAKEOFF shows how much runway the takeoff needs", None, u[lo], 100 - p)
        else:
            s.marks.append(p)


def broken_off(R, T, s):
    f, c, u = R.f, R.f.c, R.f.u
    P = c["phase"]
    a, e = T["start"], T["stop"]
    top = T["vmaxAt"]
    g = M.floor_ra(f)
    R.event(e, "Takeoff broken off", "bad")
    s.say("The takeoff was broken off at %.0f m/s, after %.0f m." % (c["v"][e], math.hypot(c["x"][e] - c["x"][a], c["z"][e] - c["z"][a])), None, u[e], "yellow")
    s.number("Highest speed", "%.0f m/s" % T["vmax"], u=u[top])
    s.number("Rolled in all", "%.0f m" % T["run"], u=u[-1])
    high, hi = max((c["ra"][i] - g, i) for i in range(a, len(f)))
    if high > 2:
        sink, si = max((-c["vs"][i], i) for i in range(hi, len(f)))
        s.say("It was already in the air then: it rose to %.0f m without engines and came down again at %.0f m/s." % (high, sink), R.score("sink", sink), u[hi])
        R.bad.append((10, "it was already flying when the takeoff was broken off, and came down at %.0f m/s" % sink, u[hi]))
        R.todo("rto", "Do not break off a takeoff once the wheels have left the ground. Climb, fly round and land.", None, None, u[hi], 90)
        if sink > 4:
            R.todo("look", "Look at the wheels and the wings before the next flight: it came down hard.", None, None, u[si], 95)
        return
    pulled = [i for i in range(a, e) if c["ele"][i] > 0.9]
    long_ = sum(u[i + 1] - u[i] for i in pulled)
    if long_ > 3:
        s.say("The elevator pulled fully for %s at up to %.0f m/s, but the nose did not come up." % (much(long_), T["vmax"]), 20, u[pulled[0]])
        R.bad.append((20, "the nose did not come up although the elevator pulled fully", u[pulled[0]]))
        R.todo("nose", "Find out why the nose stays down: does the elevator have power (steam), does it turn the right way, is it big enough, is the centre of mass too far in front of the main wheels?", "PERF > SYSTEMS > CONTROLS CHECK", None, u[pulled[0]], 90)
    else:
        s.say("I cannot see a fault in the recording. Somebody stopped it, or Protopilot did; MORE > MESSAGES on the screen says why.", None, u[e])


def climb(R, C, T):
    f, u = R.f, R.f.u
    s = R.section("climb")
    a = T["lift"] if T else C["from"]
    s.u = u[a]
    if T and T["sag"]:
        v, i = T["sag"]
        p = R.score("sag", -v)
        if p < 88:
            s.say("After it had left the ground it sank again, at up to %.1f m/s." % -v, p, u[i])
            R.bad.append((p, "it sank again right after the takeoff", u[i]))
            R.todo("sag", "Let it get faster before the nose comes up: raise VR and V2 by about 5 m/s.", "PERF > TAKEOFF", None, u[i], 100 - p)
        else:
            s.marks.append(p)
    if C:
        s.say("It climbed %.0f m in %s, on average %.1f m/s." % (C["up"], much(C["seconds"]), C["rate"]), u=u[C["top"]])
        s.number("Climbed", "%.0f m" % C["up"], u=u[C["top"]])
        s.number("On average", "%.1f m/s" % C["rate"], u=u[a])
        if T and C["slow"]:
            lost = min(C["want"], 1.05 * R.vapp if R.vapp else 1e9) - C["slow"][0]      # (above its approach speed it is safe)
            p = R.score("slow", lost)
            s.number("Slowest", "%.0f m/s" % C["slow"][0], p, u[C["slow"][1]])
            if p < 78:
                s.say("It got %.0f m/s too slow while it climbed." % lost, p, u[C["slow"][1]])
                R.bad.append((p, "it lost speed in the climb", u[C["slow"][1]]))
                R.todo("fpa", "Climb less steeply.", "PERF > VERTICAL > Climb FPA", None, u[C["slow"][1]], 100 - p)
            else:
                s.marks.append(p)
                if not s.lines or all(l["light"] in ("gray", "green") for l in s.lines):
                    s.say("It kept its speed all the way up.", p, u[a], mark=False)
    if not s.lines:
        R.sections.remove(s)


def trouble(R, U, still):
    """Thrown about, or the game stood still"""
    f, c, u = R.f, R.f.c, R.f.u
    s = R.section("way")
    for a, b, k in U:
        j = min(M.at(f, u[b] + 40), len(f) - 1)
        low = min(range(a, j + 1), key=lambda i: c["ra"][i])
        was = c["v"][max(a - 4, 0)]
        s.u = u[a] if s.u is None else s.u
        if k == "speed":
            t = "Suddenly it lost its speed: from %.0f to %.0f m/s within a second, %.0f m above the ground." % (was, min(c["v"][a:min(a + 12, len(f))]), c["ra"][a])
            t += " It probably touched something." if c["ra"][a] < 25 else " It hit something, or the game stood still for a moment."
            R.bad.append((15, "it suddenly lost its speed in the air", u[a]))
            R.event(a, "Lost its speed", "bad")
        elif k == "nose":
            t = "It went %s steeply: %.0f degrees." % ("down" if min(c["pitch"][a:b + 1]) < 0 else "up", max(abs(v) for v in c["pitch"][a:b + 1]))
            R.bad.append((15, "it lost control for a moment", u[a]))
            R.event(a, "Out of control", "bad")
        else:
            t = "It was on its side: %.0f degrees of bank." % max(abs(v) for v in c["roll"][a:b + 1])
            R.bad.append((15, "it lost control for a moment", u[a]))
            R.event(a, "Out of control", "bad")
        s.say(t + " The lowest point after that was %.0f m above the ground." % max(c["ra"][low], 0), 15, u[a])
        R.cap = min(R.cap, 58)
        if c["ra"][a] < 25 and k == "speed":
            R.todo("low", "It flew too low there. Give it more height above the land.", "PERF > VERTICAL > Cruise alt and Terrain line", None, u[a], 95)
        else:
            R.todo("upset", "Look at this moment in the replay before you fly this way again: what was there?", None, None, u[a], 85)
    for a, sec, e in still:
        t = "The game stood still for a moment (%.0f s)" % max(sec, 1)
        v, was, bank = max(c["v"][e:e + 20]), c["v"][max(a - 4, 0)], max(abs(q) for q in c["roll"][e:e + 20])
        s.say(t + ("; after that it flew on." if v < 1.3 * was and bank < 45 else ". After that it flew on with a jerk: %.0f m/s and %.0f degrees of bank. That came from the game." % (v, bank)), None, u[a])
    if not s.lines:
        R.sections.remove(s)


def cruise(R, K, line=None):
    f, c, u = R.f, R.f.c, R.f.u
    s = R.section("cruise")
    s.u = u[K["from"]]
    p = min(R.score("hold", K["height"]), R.score("drop", K["worst"]))
    s.number("Height kept within", "%.0f m" % max(K["height"], 1), p, u[K["heightAt"]])
    R.m["hold"] = K["height"]
    if K["worst"] >= 30:
        i = K["heightAt"]
        down = c["y"][i] < K["level"]
        s.say("%s %.0f m too %s%s." % ("It kept its height within %.0f m most of the time, but once it was" % max(K["height"], 1) if K["height"] < 20 else "It did not keep its height: at the worst moment it was", K["worst"], "low" if down else "high", ", in a turn at %.0f m/s" % c["v"][i] if abs(c["roll"][i]) > 15 else ""), p, u[i])
        R.bad.append((p, "it was %.0f m too %s for a while" % (K["worst"], "low" if down else "high"), u[i]))
        if down:
            R.todo("drop", "Up there the air is thin and the wings carry less, most of all in a turn. Fly faster, or not so high.", "PERF > SPEEDS > Cruise, PERF > VERTICAL > Cruise alt", None, u[i], 100 - p)
    elif p >= 78:
        s.say("It kept its height within %.0f m." % max(K["height"], 1), p, u[K["heightAt"]])
        R.good.append((p - 5, "It kept its height well."))
    else:
        s.say("Its height swung by %.0f m." % K["height"], p, u[K["heightAt"]])
        R.bad.append((p, "its height swung by %.0f m in cruise" % K["height"], u[K["heightAt"]]))
        R.todo("hold", "Calmer settings let it swing less: move the slider in step 4 (Change how it flies) one step to gentle and fly again.", "Step 4, Test flights", {"style": -1}, u[K["heightAt"]], 100 - p)
    if K["speed"] is not None:
        p = R.score("speed", K["speed"])
        s.number("Speed kept within", "%.1f m/s" % max(K["speed"], 0.1), p, u[K["speedAt"]])
        if p >= 78:
            s.say("It kept its speed of %.0f m/s within %.1f m/s." % (K["want"], max(K["speed"], 0.1)), p, u[K["speedAt"]])
        else:
            slow = K["slower"] < -1.5
            s.say("Its speed was up to %.0f m/s off the %.0f m/s it should have flown." % (K["speed"], K["want"]), p, u[K["speedAt"]])
            R.bad.append((p, "it did not keep its speed", u[K["speedAt"]]))
            if slow and K["full"] > 0.3:
                R.todo("vmax", "It cannot fly this fast. Choose a lower cruise speed.", "PERF > SPEEDS > Cruise", None, u[K["speedAt"]], 100 - p)
    if K["full"] > 0.1:
        p = R.score("full", K["full"])
        s.say("The engines ran at full power for %.0f %% of the time in the air." % (100 * K["full"]), p, u[K["from"]])
        if p < 78:
            R.todo("power", "Leave the engines some power to spare: choose a lower cruise speed.", "PERF > SPEEDS > Cruise", None, u[K["from"]], 100 - p)
    if K["rock"] is not None:
        p = R.score("rock", K["rock"])
        if p < 78:
            s.say("It rocked from side to side while it flew straight (%.0f degrees per second)." % K["rock"], p, u[K["from"]])
            R.bad.append((p, "it rocked from side to side", u[K["from"]]))
            R.todo("rock", "Calmer settings stop the rocking: move the slider in step 4 (Change how it flies) one step to gentle and fly again. Or let it measure its controls again.", "PERF > SYSTEMS > TUNE", {"style": -1}, u[K["from"]], 100 - p)
        else:
            s.marks.append(p)
    if line is not None:
        low = [i for i in range(K["from"], K["to"] + 1) if c["phase"][i] == "AIR" and c["vph"][i] == "CRZ" and c["y"][i] < line]
        if len(low) > 20:
            i = min(low, key=lambda i: c["y"][i])
            s.say("It flew below your terrain line (Y %.0f): Y %.0f at the lowest." % (line, c["y"][i]), 30, u[i])
            R.bad.append((30, "it flew below your terrain line", u[i]))
            R.todo("line", "Set the cruise altitude above the terrain line, or correct the line if the land is lower.", "PERF > VERTICAL > Terrain line", None, u[i], 80)


def again(R, G):
    """Approaches that were broken off"""
    f, c, u = R.f, R.f.c, R.f.u
    out = []
    for i in G:
        j = i - 1
        h, d = c["ra"][j], []
        if abs(c["xtk"][j]) > 8:
            d.append("%.0f m beside the centreline" % abs(c["xtk"][j]))
        if c["hT"][j] is not None and c["vert"][j] == "GS" and abs(c["y"][j] - c["hT"][j]) > 8:
            d.append("%.0f m too %s" % (abs(c["y"][j] - c["hT"][j]), "high" if c["y"][j] > c["hT"][j] else "low"))
        out.append((i, "At %.0f m it broke off the landing and went round%s." % (h, ": it was " + " and ".join(d) if d else ""), len(d) > 0))
        R.event(i, "Go-around", "bad" if d else "mark")
    return out


def approach(R, A, G):
    f, c, u = R.f, R.f.c, R.f.u
    s = R.section("approach")
    for i, t, real in again(R, G):
        s.say(t, 70 if real else 80, u[i], "yellow" if real else "gray")
        s.u = u[i] if s.u is None else s.u
    if not A:
        if not s.lines:
            R.sections.remove(s)
        return
    a, b = A["from"], A["to"]
    s.u = u[a] if s.u is None else s.u
    R.event(a, "Approach")
    if "gs" in A:
        s.number("Glideslope", "%.1f degrees" % A["gs"], u=u[b])
    s.say("The last %.0f m down took %s%s." % (A["height"], much(A["seconds"]), ", on a glideslope of %.1f degrees" % A["gs"] if "gs" in A else ""), u=u[a])
    end = range(M.at(f, u[b] - 10), b + 1)
    gs = [(abs(c["y"][i] - c["hT"][i]), i) for i in end if c["hT"][i] is not None and c["vert"][i] == "GS" and u[b] - u[i] < 8]
    sd = [(abs(c["xtk"][i]), i) for i in end if c["lat"][i] == "LOC"]
    sp = [(abs(c["v"][i] - c["spdT"][i]), i) for i in end if c["spdT"][i] and u[b] - u[i] < 8]
    if gs:
        d, i = max(gs)
        p = R.score("ap_slope", d)
        R.m["slope"] = d
        s.number("Off the glideslope", metres(d), p, u[i])
        high = c["y"][i] > c["hT"][i]
        if p >= 78:
            s.say("It stayed on the glideslope, within %s near the ground." % metres(max(d, 1)), p, u[i])
        else:
            s.say("Near the ground it was %s too %s for the glideslope." % (metres(d), "high" if high else "low"), p, u[i])
            R.bad.append((p, "it came in %.0f m too %s" % (d, "high" if high else "low"), u[i]))
            if high:
                R.todo("slope", "Give it more room to get down: a longer final leg, a higher start of the final approach, or a less steep glideslope if no hill is in the way.", "PERF > APPROACH > Final from, G/S; TOUCHDOWN + FINAL > Final leg", None, u[i], 100 - p)
            else:
                R.todo("slope", "It came in too low. Look whether the height of the runway is right (Ground Y).", "AIRPORTS > EDIT", None, u[i], 110 - p)
    if sd:
        d, i = max(sd)
        p = R.score("ap_side", d)
        s.number("Beside the centreline", metres(d), p, u[i])
        if p >= 78:
            s.say("It was lined up with the runway, within %s." % metres(max(d, 1)), p, u[i])
            if gs and light(R.score("ap_slope", max(gs)[0])) == "green":
                R.good.append((min(p, R.score("ap_slope", max(gs)[0])) - 3, "The approach was steady and lined up."))
        else:
            s.say("%.0f s before the flare it was still %s to the %s of the centreline." % (max(u[b] - u[i], 1), metres(d), lr(c["xtk"][i])), p, u[i])
            R.bad.append((p, "it was lined up late", u[i]))
            R.todo("lined", "Give it a longer straight way in: a longer final leg, or the straight-in pattern instead of the curve.", "PERF > APPROACH > Pattern; TOUCHDOWN + FINAL > Final leg", None, u[i], 100 - p)
    if sp:
        d, i = max(sp)
        p = R.score("ap_speed", d)
        fast = c["v"][i] > c["spdT"][i]
        s.number("Approach speed", "%.0f m/s" % c["v"][b], p, u[b])
        if p >= 78:
            s.say("Its speed was right: %.0f m/s (Vapp %.0f)." % (c["v"][b], c["spdT"][b] or c["v"][b]), p, u[b])
        else:
            s.say("It was %.0f m/s too %s: %.0f instead of %.0f m/s." % (d, "fast" if fast else "slow", c["v"][i], c["spdT"][i]), p, u[i])
            R.bad.append((p, "it was too %s on the approach" % ("fast" if fast else "slow"), u[i]))
            weak = not fast and c["thr"][i] > 0.9
            R.todo("apspeed", "Its engines ran at full power and it was still too slow. Do all of them run, and have fuel?" if weak else "Give it more time to settle on its approach speed: a longer final leg%s." % (", or a less steep glideslope if no hill is in the way" if A.get("gs", 0) > 3.5 or A["height"] > 150 else ""),
                   None if weak else "PERF > APPROACH > TOUCHDOWN + FINAL > Final leg", None, u[i], 100 - p)


def landing(R, L, A, rw, times=1):
    f, c, u = R.f, R.f.c, R.f.u
    td = L["at"]
    s = R.section("landing")
    s.u = u[L["flare"]]
    if L["flare"] < td:
        R.event(L["flare"], "Flare")
    R.event(td, "Touchdown", "good")
    p = R.score("sink", L["sink"])
    R.m["sink"] = L["sink"]
    word = "very softly" if L["sink"] < 1.5 else "softly" if L["sink"] < 1.95 else "firmly" if L["sink"] < 3 else "hard" if L["sink"] < 4.5 else "very hard"
    s.number("Touched down with", "%.1f m/s" % L["sink"], p, u[td])
    s.say("It touched down %s, with %.1f m/s (under 2 is soft, 3 and more is hard), at %.0f m/s." % (word, L["sink"], L["v"]), p, u[td])
    if L["sink"] < 1.95:
        R.good.append((p + 3, "The touchdown was soft."))
    if L["sink"] >= 2.6:
        R.bad.append((p, "it touched down %s, with %.1f m/s" % (word, L["sink"]), u[td]))
        v = A.get("vapp") if A else None
        R.todo("sink", "Come in 3 m/s faster%s: that makes the touchdown softer. The runway must be about 50 m longer." % (", with Vapp %.0f instead of %.0f" % (v + 3, v) if v else ""), "PERF > APPROACH > Vapp", {"dVapp": 3}, u[td], 100 - p)
    d = abs(L["side"])
    p = R.score("side", d)
    R.m["side"] = d
    s.number("Beside the centreline", metres(d) + (" " + lr(L["side"]) if d >= 0.5 else ""), p, u[td])
    if d < 3:
        s.say("%s beside the centreline: that is good." % metres(d).capitalize(), p, u[td])
        R.good.append((p, "It came down on the centreline."))
    else:
        s.say("It came down %s to the %s of the centreline." % (metres(d), lr(L["side"])), p, u[td])
        if p < 78:
            R.bad.append((p, "it touched down %s beside the centreline" % metres(d), u[td]))
            R.todo("side", "Look whether the place and the direction of the runway are right. A tenth of a degree is 2 m on every kilometre.", "AIRPORTS > EDIT", None, u[td], 100 - p)
    if "past" in L:
        x, m = L["past"], L["miss"]
        p = R.score("miss", abs(m)) if x > 0 else 5
        short = m < 0 and x >= 40 and p < 90 and (rw.get("len") or 1e9) < 500      # the rule for the aim point (170 m) lies near the end of a runway like that: earlier is better there
        if short:
            p = 90.0
        s.number("Behind the start of the runway", "%.0f m" % x, p, u[td])
        s.number("From the aim point", "%.0f m %s" % (abs(m), "too early" if m < 0 else "too late") if abs(m) >= 10 else "%.0f m" % abs(m), p, u[td])
        R.m["miss"] = abs(m)
        a = "%.0f m" % L["aim"]
        if x <= 0:
            s.say("It touched down %.0f m before the runway begins." % -x, p, u[td])
            R.bad.append((p, "it touched down before the runway", u[td]))
        elif short:
            s.say("It touched down %.0f m behind the start of the runway: right for one that is only %.0f m long." % (x, rw["len"]), p, u[td])
        elif p >= 88 - 1e-9:
            s.say("It touched down %.0f m behind the start of the runway. The aim point is at %s: well met." % (x, a), p, u[td])
            R.good.append((p - 2, "It hit its aim point."))
        else:
            s.say("It touched down %.0f m behind the start of the runway, %.0f m %s the aim point at %s." % (x, abs(m), "before" if m < 0 else "behind", a), p, u[td])
        if p < 82:
            R.bad.append((p, "it touched down %.0f m %s the aim point" % (abs(m), "before" if m < 0 else "behind"), u[td]))
            R.todo("miss", ("Protopilot remembers where the last three landings touched down and moves its glideslope by itself. If the next landings are still too %s, move the aim point%s." % ("early", " further along the runway") if m < 0 else
                            "Protopilot remembers where the last three landings touched down and moves its glideslope by itself. If the next landings are still too late, lower the height over the threshold or come in slower.") if not L["moved"] else
                   "The way in is steep here, so it lands far along the runway. If no hill is in the way, choose a flatter glideslope.",
                   "PERF > APPROACH > TOUCHDOWN + FINAL > Aim point" if m < 0 else "PERF > APPROACH > TOUCHDOWN + FINAL > Threshold" if not L["moved"] else "PERF > APPROACH > G/S", None, u[td], (100 - p) if x > 60 else 90)
    elif rw is not None:
        R.notes.append("I do not know where this runway begins, so I cannot say how well it met the aim point. With the file airports.txt from the aircraft's computer I can.")
    if L["tail"]:
        t, i = L["tail"]
        p = R.score("tail", t)
        s.number("Least tail room", metres(t), p, u[i])
        if p < 78:
            s.say("The tail came down to %s above the ground." % metres(t), p, u[i])
            R.bad.append((p, "the tail came within %s of the ground at the landing" % metres(t), u[i]))
            R.todo("tail", "More room under the tail: come in 3 m/s faster, then the nose is lower. Or build longer main wheels.", "PERF > APPROACH > Vapp", {"dVapp": 3}, u[i], 100 - p)
        else:
            s.marks.append(p)
    if L["hop"]:
        h, i = L["hop"]
        p = R.score("hop", h)
        if p < 78:
            s.say("It bounced: the wheels came up again, %s high." % metres(h), p, u[i])
            R.bad.append((p, "it bounced", u[i]))
        else:
            s.marks.append(p)
    p = R.score("bank", abs(L["bank"]))
    if p < 78:
        s.say("One wing hung down when it touched the ground (%.0f degrees)." % abs(L["bank"]), p, u[td])
    if L["pitch"] < -0.7:
        s.say("It touched down with the nose wheel first (nose %.1f degrees down)." % -L["pitch"], 55, u[td])
        R.todo("nosefirst", "The nose must be up when it touches down: come in a little slower.", "PERF > APPROACH > Vapp", {"dVapp": -3}, u[td], 45)
    if times > 1:
        s.say("The wheels touched the ground on %d approaches. This is about the last one." % times, u=u[td])


def rollout(R, O, L):
    f, c, u = R.f, R.f.c, R.f.u
    s = R.section("rollout")
    td = L["at"]
    s.u = u[td]
    if O["stopped"]:
        s.say("It stopped after %.0f m and %.0f s." % (O["run"], O["seconds"]), u=u[O["to"]])
        s.number("Rolled", "%.0f m" % O["run"], u=u[O["to"]])
        R.event(O["to"], "Stopped")
        R.m["roll"] = O["run"]
    else:
        s.say("The recording ends while it is still rolling, at %.0f m/s." % O["v"], u=u[O["to"]])
    if "side" in O:
        p = R.score("ro_side", O["side"])
        s.number("Furthest from the centreline", metres(O["side"]), p, u[O["sideAt"]])
        if p >= 78:
            s.say("It rolled straight, never more than %s beside the centreline." % metres(max(O["side"], 0.1)), p, u[O["sideAt"]])
        else:
            s.say("While it rolled it got %s away from the centreline." % metres(O["side"]), p, u[O["sideAt"]])
            R.bad.append((p, "it did not roll straight after the landing", u[O["sideAt"]]))
            R.todo("roll", "Let the controls check show whether the nose wheel is set up and turns the right way.", "PERF > SYSTEMS > CONTROLS CHECK", None, u[O["sideAt"]], 100 - p)
    if O.get("left") is not None and O["stopped"]:
        p = R.score("ro_left", O["left"])
        s.number("Runway left", "%.0f m" % O["left"], p, u[O["to"]])
        if p < 78:
            s.say("Only %.0f m of runway were left." % O["left"] if O["left"] > 0 else "It rolled %.0f m over the end of the runway." % -O["left"], p, u[O["to"]])
            R.bad.append((p, "the runway was nearly too short for the landing", u[O["to"]]))
            R.todo("ro_left", "Touch down earlier (Aim point), come in slower (Vapp), or make the runway longer.", "PERF > APPROACH", None, u[O["to"]], 100 - p)
        else:
            s.marks.append(p)


def crash(R, i):
    f, c, u = R.f, R.f.c, R.f.u
    s = R.section("end")
    j = max(i - 3, 0)
    s.u = u[max(M.at(f, u[i] - 10), 0)]
    h = c["ra"][i]
    sink = -min(c["vs"][max(i - 15, 0):i + 1])
    if i == len(f) - 1 and c["v"][i] > 5:
        s.say("The recording stops %.0f m above the ground, while it was coming down at %.0f m/s. It must have hit the ground a moment later." % (max(h, 0), -c["vs"][i]), 0, u[i])
        R.event(i, "Crash", "bad")
        R.bad.append((0, "it crashed", u[i]))
        R.cap = 15
        R.todo("crash", "Look at the last seconds before it in the replay: did the engines run, was it too slow, or did the wind push it down?", None, None, s.u, 100)
        return
    s.say("It crashed: within a second its speed fell from %.0f to %.0f m/s." % (max(c["v"][max(i - 8, 0):i + 1]), c["v"][min(i + 3, len(f) - 1)]), 0, u[i])
    R.event(i, "Crash", "bad")
    R.bad.append((0, "it crashed", u[i]))
    R.cap = 15
    if h > 12:
        s.say("For the autopilot there were still %.0f m of air below it. So it flew into something it did not know: a hill, a tree or a building." % h, 0, u[i], mark=False)
        R.todo("hill", "Tell it about the hill: type in how high the hilltops before this runway are, and set the terrain line above the highest land.", "HILLTOP on the runway's RULES page; PERF > VERTICAL > Terrain line", None, u[max(M.at(f, u[i] - 10), 0)], 100)
    elif c["phase"][j] in ("APPROACH", "FLARE"):
        s.say("That was in the approach, it was sinking at %.0f m/s." % sink, 0, u[i], mark=False)
        R.todo("crash", "Look at the last seconds before it in the replay.", None, None, s.u, 100)
    else:
        s.say("It was %.0f m above the ground and sinking at %.0f m/s." % (max(h, 0), sink) if sink > 1 else "It was %.0f m above the ground." % max(h, 0), 0, u[i], mark=False)
        R.todo("crash", "Look at the last seconds before it in the replay: did it sink because it was too slow, or was it too low?", None, None, s.u, 100)


# ------------------------------------------------------------------------------------------------ one flight, whole
def stills(f, U):
    """The game stood still for a moment: no speed at all, then it flies on as before. -> ([(row, seconds)], the real upsets)"""
    c, S, out = f.c, [], []
    for a, b, k in U:
        z = next((i for i in range(a, min(a + 6, len(f))) if c["v"][i] < 0.05 and abs(c["vs"][i]) < 0.05), None) if k == "speed" else None
        if z is not None:
            e = next((i for i in range(z, len(f)) if c["v"][i] > 1), None)
            as_before = e is not None and c["v"][min(e + 2, len(f) - 1)] > 0.6 * c["v"][max(a - 4, 0)] and abs(c["y"][e] - c["y"][z]) < 5
            # hanging in the air without moving at all, and flying on later: nothing but the game itself can do that
            hung = e is not None and c["ra"][z] is not None and c["ra"][z] > 20 and c["t"][e - 1] - c["t"][z] > 1.5 and c["v"][min(e + 2, len(f) - 1)] > 30 and all(abs(c[k][i] - c[k][z]) < 0.3 for k in "xyz" for i in (z + 2, (z + e) // 2, e - 1))
            if as_before or hung:
                S.append((z, c["t"][e] - c["t"][z], e))
                continue
        out.append((a, b, k))
    return S, out


def book(B, L, used):
    """The entry of the logbook that belongs to this landing"""
    for i in range(len(B) - 1, -1, -1):
        b = B[i]
        if i not in used and abs(b["sink"] - L["sink"]) < 0.16 and abs(abs(b.get("side") or 0) - abs(L["side"])) < 0.31:
            used.add(i)
            return b
    return None


def report(f, strips=(), saved=(), line=None, logbook=(), used=None):
    """f: flightlog.Flight. strips: runways worked out from landings. saved: those of airports.txt. -> everything the page shows about this flight"""
    c, u, P, n = f.c, f.u, f.c["phase"], len(f)
    R = Report(f)
    known = list(saved) + list(strips)
    g = M.floor_ra(f)
    T = M.takeoff(f, known)
    how, end = M.ending(f)
    still, U = stills(f, M.upsets(f))
    if how == "crash":
        U = [q for q in U if q[1] < end - 5]
    TD = M.touchdowns(f)
    G = M.tries(f)
    hand, hand_at = M.hands(f)
    K = M.cruise(f, U)
    td = TD[-1] if TD else None
    rw = A = L = O = None
    if td is not None:
        rw = M.match(saved, c["x"][td], c["z"][td], c["hdg"][td]) or M.centreline(f, td) or M.match(strips, c["x"][td], c["z"][td], c["hdg"][td])
    ap = [q for q in M.runs(f) if q[0] == "APPROACH"]
    if ap and (td is None or ap[-1][1] < td):
        A = M.approach(f, ap[-1][1], min(ap[-1][2], end - 4) if how == "crash" else ap[-1][2], rw)
        if td is None and G and G[-1] > ap[-1][2]:
            A = None
    if td is not None:
        L, O = M.landing(f, td, rw, A), M.rollout(f, td, rw)
    flew = any(p in M.UP for p in P)
    sizes = M.size(f)
    R.vapp = A.get("vapp") if A else None
    R.by = limits(A.get("vapp") if A else L["v"] if L else T["vlo"] / 1.15 if T and T["flew"] else None, sizes["span"], sizes["length"], rw.get("len") if rw else None)
    if T:
        takeoff(R, T)
        if T["flew"]:
            climb(R, M.climb(f, T["lift"]), T)
    elif flew:
        R.notes.append("The recording begins in the air, so the takeoff is missing.")
    trouble(R, U, still)
    if K:
        cruise(R, K, line)
    if A or G:
        approach(R, A, G)
    if L:
        landing(R, L, A, rw, len(TD))
        rollout(R, O, L)
    if how == "crash":
        crash(R, end)
    elif how == "air" and flew and td is None:
        R.notes.append("The recording ends in the air, so the landing is missing.")
    elif flew and td is None and how != "crash":
        R.notes.append("It came down and rolled to a stop without a landing by the autopilot, so I cannot judge the landing.")
    if hand > 5:
        R.notes.append("%s of it were flown by hand." % much(hand).capitalize())
    gaps = [b for a, b in f.gaps if b > 8]
    if gaps:
        R.notes.append("The recording has %s; the replay jumps there." % ("a gap of %.0f s" % gaps[0] if len(gaps) == 1 else "%d gaps, %.0f s in all" % (len(gaps), sum(gaps))))
    # ---- the grade: the landing counts most, and one bad part cannot be hidden behind good ones
    S = {s.key: s.points() for s in R.sections if s.points() is not None}
    W = [(WEIGHT.get(k, 1.5), p) for k, p in S.items()]
    grade = None
    if W and flew:
        p = sum(w * p for w, p in W) / sum(w for w, _ in W)
        p = min([p, R.cap] + [100 - (100 - q) * HIDE.get(k, 0.5) for k, q in S.items()])
        grade = letter(max(p, 0))
        R.m["points"] = grade["points"]
    a = M.match(saved, c["x"][T["start"]], c["z"][T["start"]], c["hdg"][T["start"]], 60, 40) if T else None
    if T and not a:
        a = T["rw"]
    e = book(logbook, L, used if used is not None else set()) if L and logbook else None
    if T and not a:
        a = M.near(known, c["x"][0], c["z"][0])
        a = dict(a, x=0, z=0) if a else None
    From = runway_name(a) if a and (a.get("name") or a.get("of")) else str(e["from"])[:24] if e and e.get("from") else runway_name(a) if a else "unknown place" if T else "in the air"
    To = runway_name(rw) if rw and (rw.get("name") or rw.get("of")) else str(e["dest"])[:24] if e and e.get("dest") else runway_name(rw) if rw else "the runway" if td is not None else None
    if not flew:
        name = "%s: takeoff broken off" % From
    elif To:
        name = "%s → %s" % (From, To)
    else:
        name = "%s → %s" % (From, "crash" if how == "crash" else "in the air" if how == "air" else "a stop on the ground")
    name = name[:1].upper() + name[1:]
    R.bad.sort(key=lambda b: b[0])
    R.good.sort(key=lambda b: -b[0])
    R.change.sort(key=lambda b: -b["weight"])
    strips_ = []
    for r, b0, b1 in ((T and (T["rw"] or T["line"]), T and T["start"], T and T.get("lift", n - 1)), (rw, td, O and O["to"])):
        if r and b0 is not None:
            strips_.append(strip(f, r, b0, b1, L if r is rw else None, g))
    return {"id": "%d" % c["t"][0], "t": round(c["t"][0]), "when": when(c["t"][0]), "name": name, "from": From, "to": To, "kind": "plane", "seconds": round(u[-1], 1), "distance": round(f.far if hasattr(f, "far") else sum(math.hypot(c["x"][i] - c["x"][i - 5], c["z"][i] - c["z"][i - 5]) for i in range(5, n, 5))),
            "end": how if flew else "broken off", "whole": bool(T) and (td is not None or how == "crash") or not flew, "grade": grade, "say": headline(R, S, grade, how, flew, T, L), "notes": R.notes, "sections": [s.out() for s in R.sections],
            "good": list(dict.fromkeys(t for _, t in R.good))[:4], "bad": [{"text": t[:1].upper() + t[1:] + ".", "u": round(v, 1)} for _, t, v in R.bad[:4]], "change": R.change[:5], "events": sorted(R.events, key=lambda e: e["u"]),
            "measures": {k: round(v, 2) for k, v in R.m.items()}, "runways": join(strips_), "size": sizes, "ground": round(ground(f, g), 1)}


def headline(R, S, grade, how, flew, T, L):
    """Two sentences to begin with"""
    if how == "crash":
        return "This flight ended in a crash. Look at the last seconds before it."
    if not flew:
        return "It did not fly: the takeoff was broken off." + (" " + R.bad[0][1][:1].upper() + R.bad[0][1][1:] + "." if R.bad else "")
    if not grade:
        return "There is not enough in the recording for a judgement."
    a = {"A": "A very good flight.", "B": "A good flight.", "C": "A fair flight with something to work on.", "D": "This flight needs work.", "E": "This went badly."}[grade["letter"]]
    n = sum(e["name"] == "Go-around" for e in R.events)
    if n:
        a += " It went round %s before it landed." % ("once" if n == 1 else "%d times" % n) if L else " It broke off its landing."
    if R.bad and R.bad[0][0] < 82:
        b = R.bad[0][1]
        return a + " " + ("The most important point: " if len(R.bad) > 1 else "Only one point: ") + b + "."
    good = sorted(R.good, key=lambda g: -g[0])
    return a + (" " + good[0][1] if good else "")


def ground(f, g):
    """Y of the ground where it stood, as the middle of the aircraft sees it"""
    c = f.c
    L = [c["y"][i] - c["ra"][i] for i in range(len(f)) if c["phase"][i] in ("PARKED", "ROLLOUT", "TAKEOFF")]
    return quantile(L or [c["y"][i] - c["ra"][i] for i in range(len(f))], 0.5) or 0.0


def strip(f, r, a, b, L, g):
    """A runway for the picture. Without a saved length: the part on which the wheels rolled"""
    c = f.c
    X = [M.along(r, c["x"][i], c["z"][i]) for i in (a, b)]
    known = bool(r.get("len"))
    lo, hi = (0.0, r["len"]) if known else ((0.0 if r.get("start") else min(X) - 60), max(X) + 60)
    q = math.radians(r["crs"])
    y = c["y"][a if L is None else b] - c["ra"][a if L is None else b]
    return {"name": runway_name(r), "crs": round(r["crs"], 2), "x": round(r["x"] + lo * math.sin(q), 1), "z": round(r["z"] - lo * math.cos(q), 1), "len": round(hi - lo), "known": known, "y": round(y, 1),
            "elev": r.get("elev"), "aim": round(L["aim"] - lo) if L and "aim" in L else None}


def join(S):
    """The same strip used twice is drawn once"""
    out = []
    for s in S:
        for o in out:
            q = {"x": o["x"], "z": o["z"], "crs": o["crs"]}
            e = math.radians(s["crs"])
            m = s["x"] + s["len"] / 2 * math.sin(e), s["z"] - s["len"] / 2 * math.cos(e)
            turn = abs(M.wrap(s["crs"] - o["crs"]))
            if (turn < 3 or turn > 177) and abs(M.side(q, *m)) < 30 and -200 < M.along(q, *m) < o["len"] + 200:
                X = [M.along(q, s["x"] + t * math.sin(e), s["z"] - t * math.cos(e)) for t in (0, s["len"])]
                if not o["known"]:
                    lo, hi = min(X + [0]), max(X + [o["len"]])
                    c = math.radians(o["crs"])
                    if s["known"]:
                        lo, hi = min(X), max(X)
                    o["x"], o["z"], o["len"], o["known"] = round(o["x"] + lo * math.sin(c), 1), round(o["z"] - lo * math.cos(c), 1), round(hi - lo), s["known"]
                    X = [x - lo for x in X]
                if s["aim"] is not None:
                    o["aim"], o["aimTurned"] = round(X[0] + (s["aim"] if turn < 90 else -s["aim"])), turn > 90
                if s["name"] != o["name"]:
                    o["name"] = o["name"] + " / " + s["name"] if turn > 90 else s["name"] if o["name"].startswith("runway") else o["name"]
                break
        else:
            out.append(dict(s, aimTurned=False))
    return out


# ------------------------------------------------------------------------------------------------ several flights
#            name, unit, digits, a change that counts, "good enough" from here on
FOLLOW = {"points": ("Points", "", 0, 5, 90), "sink": ("Touchdown", "m/s", 1, 0.25, 1.9), "side": ("Beside the centreline at the touchdown", "m", 1, 0.8, 1.5), "miss": ("From the aim point", "m", 0, 25, 60),
          "offset": ("Beside the centreline at the takeoff", "m", 1, 2, 3), "hold": ("Height kept within", "m", 0, 2, 5), "slope": ("Off the glideslope", "m", 1, 1.5, 3)}
REPEAT = {"offset": "it runs to the side during the takeoff", "sink": "it lands hard", "side": "it lands beside the centreline", "miss": "it misses the aim point", "tail": "the tail comes close to the ground when it lands", "to_tail": "the tail comes close to the ground when it takes off",
          "hold": "its height swings", "rock": "it rocks", "slope": "it is not on the glideslope near the ground", "lined": "it is lined up late", "roll": "it does not roll straight after the landing", "apspeed": "its approach speed is wrong", "drop": "it loses height up high", "sag": "it sinks after the takeoff"}


def middle(L):
    """The median"""
    L = sorted(L)
    return (L[(len(L) - 1) // 2] + L[len(L) // 2]) / 2


def trend(L, logbook=()):
    """L: reports, oldest first. -> {"series": [...], "say": [{light, text}]}. The last flights (half of them, at most five) against the ten before them, both by their median"""
    L = [r for r in L if r.get("kind") == "plane" and r["end"] != "broken off"]
    series, say = [], []
    for k, (name, unit, digits, step, enough) in FOLLOW.items():
        V = [{"id": r["id"], "v": r["measures"][k]} for r in L if k in r["measures"]]
        source = "flights"
        if k in ("sink", "side"):
            B = [abs(b.get(k) or 0) for b in logbook if isinstance(b.get(k), (int, float))]
            if len(B) > len(V):      # the logbook on the aircraft knows more landings than the recording
                V, source = [{"id": None, "v": round(float(v), 2)} for v in B], "logbook"
        if len(V) < 2:
            continue
        S = {"key": k, "name": name, "unit": unit, "digits": digits, "values": V[-40:], "enough": enough, "up": k == "points", "source": source}
        if len(V) >= 4:
            m = min(len(V) // 2, 5)
            a, b = middle([q["v"] for q in V[-m - 10:-m]]), middle([q["v"] for q in V[-m:]])
            d = (b - a) * (1 if S["up"] else -1)
            S["was"], S["now"] = round(a, 2), round(b, 2)
            S["way"] = "better" if d >= step else "worse" if d <= -step else "same"
        series.append(S)
    show = lambda s, v: ("%%.%df" % s["digits"]) % v + (" " + s["unit"] if s["unit"] else "")
    for s in series:
        if s.get("way") in ("better", "worse"):
            ok = s["now"] >= s["enough"] if s["up"] else s["now"] <= s["enough"]
            say.append({"light": "green" if s["way"] == "better" else "gray" if ok else "yellow", "text": "%s: %s, from %s to %s%s." % (s["name"], s["way"], show(s, s["was"]), show(s, s["now"]), " (still good)" if ok and s["way"] == "worse" else "")})
    last = L[-5:]
    if len(last) >= 3:
        for k, t in REPEAT.items():
            m = sum(1 for r in last if any(q["key"] == k for q in r["change"]))
            if m >= 3:
                say.insert(0, {"light": "yellow", "text": "In %d of the last %d flights %s. It keeps happening: change something." % (m, len(last), t)})
    if not say and any("way" in s for s in series):
        say.append({"light": "green", "text": "The last flights were as good as those before."})
    return {"series": series, "say": say, "flights": len(L)}


# ------------------------------------------------------------------------------------------------ everything that hovers: only messages with a time and a place, nothing in between
def hover(f, number, pads=None, newest=True):
    """f: a flight of after.hover_flights. The words are those of after.last_flight"""
    from . import after, words
    rows, end = f["rows"], f["end"]
    a, z = rows[0], rows[-1]
    facts, tells = [], []
    after.last_flight(f, pads or {}, lambda name, value, was=None, light="gray": facts.append((name, value, light)), lambda light, text, change=None: tells.append((light, text)), newest)
    U = [max(after.seconds(a, r), 0.0) for r in rows]
    for i in range(1, len(U)):
        U[i] = max(U[i], U[i - 1])
    try:
        t = datetime.strptime(a["day"], "%Y-%m-%d %H:%M:%S").timestamp()
    except ValueError:
        t = None
    s = Section("way")
    s.u = 0.0
    P = {"red": 25, "yellow": 68, "green": 96, "gray": 96}
    seen = set()
    for r, u in zip(rows, U):      # what the flight program said about itself on the way, in plain words
        c = words.core(r["say"])
        if c and c["key"] not in seen and not any(c["text"] in t for _, t in tells):
            seen.add(c["key"])
            s.say(c["text"], None, u, "gray")
    for l, text in tells:
        s.say(text, P[l], None, l)
    skip = ("Last flight", "It took")
    for name, value, l in facts:
        if name not in skip:
            s.number(name, value, P[l] if l in ("red", "yellow", "green") else None)
            if l in ("green", "yellow", "red"):
                s.marks.append(P[l])
    flew = end != "refused" and any(r["phase"] in ("AIR", "TUNE", "EMERG") for r in rows)
    grade = None
    if flew:
        p = s.points() if s.marks else 90
        if end == "restart":
            p = min(p, 15)
        elif end == "open" and z["phase"] != "SETTLE":
            p = None if not any(l == "red" for l, _ in tells) else min(p, 15)      # (it may still be flying)
        grade = letter(p) if p is not None else None
    ev = []
    for r, u in zip(rows, U):
        n = next((n for k, n in (("TAKEOFF", "Takeoff"), ("FIRST FLIGHT", "Test movements"), ("TEST MOVEMENTS DONE", "Test movements done"), ("LANDING AT", "Going to land"), ("LANDING HERE", "Landing here"), ("NO PROGRESS", "No progress"), ("LOW FUEL", "Low on fuel"), ("TOUCHDOWN", "Touchdown"), ("LANDED", "Landed"), ("COMPUTER RESTARTED", "Computer restarted"),
                                 ("TIPS OVER", "Tips over"), ("DRIFTED AWAY", "Drifted away"), ("TOO HEAVY", "Too heavy")) if r["say"].startswith(k)), None)
        if n is None and " FAILED" in r["say"] and r["say"].startswith("ENGINE "):
            n = "Engine failed"
        if n:
            ev.append({"u": round(u, 1), "name": n, "kind": "good" if n in ("Landed", "Touchdown") else "bad" if n in ("Engine failed", "Tips over", "No progress", "Too heavy", "Low on fuel", "Drifted away", "Computer restarted") else "mark"})
    at = lambda r: next((n for n, p in (pads or {}).items() if math.hypot(r["x"] - p["x"], r["z"] - p["z"]) <= 8), None)
    goal = next((r["say"][len("LANDING AT "):] for r in reversed(rows) if r["say"].startswith("LANDING AT ")), None)
    From, To = at(a), at(z) if end == "landed" else None
    name = "%s → %s" % (From or "Takeoff", To or ("landing" if end == "landed" else goal and "on the way to " + goal or "in the air")) if flew else "It did not fly"
    bad = [(l, t) for l, t in tells if l in ("red", "yellow")]
    if not flew:
        say = "It did not get into the air."
    elif end == "restart" or grade and grade["letter"] == "E":
        say = "This flight went badly."
    elif not bad:
        say = "A good flight. Nothing to change." if end == "landed" else "Nothing bad in the recording, but it stops before the landing."
    else:
        say = "It flew, but there is something to look at."
    far = sum(math.dist((p["x"], p["y"], p["z"]), (q["x"], q["y"], q["z"])) for p, q in zip(rows, rows[1:]))
    return {"id": "%d" % t if t else "0%d" % number, "t": t, "when": when(t) if t else "flight %d" % (number + 1), "name": name, "from": From, "to": To, "kind": "hover", "seconds": round(U[-1], 1), "distance": round(far), "end": end, "whole": end == "landed", "grade": grade, "say": say,
            "notes": [] if sum(not r["say"] for r in rows) > 10 else ["This autopilot writes down only what happened and where. The way between is drawn as a straight line."], "sections": [s.out()] if s.lines or s.numbers else [], "good": [t for l, t in tells if l == "green"][:3], "bad": [], "change": [], "events": ev, "measures": {}, "runways": [], "size": {"span": None, "length": None}, "ground": min(r["y"] for r in rows)}
