"""Flies the aircraft in a simulator before it flies in the game, and finds good settings for its autopilot.

tune(analysis, progress=None, stop=None) -> tuned (see importer/CONTRACT.md). What it does:
 1. a flight model from the places and sizes of all parts (tune_model.py, with the formulas of the mods)
 2. plain checks: enough wing, thrust and control? do the wheels stand right? (tune_advice.py)
 3. the real autopilot (fms.lua, unchanged) flies it: first flight, second flight with what it learned, short runway, gusts, go-around, engine out
 4. the same again with a model that is 15 % off in lift, drag and control: nobody knows an aircraft exactly
 5. if something is poor, other speeds, slopes, bank limits and flap settings are tried in all of these; the choice is the one that does best
    over all of them, never one lucky flight
 6. if it does not fly, single changes to the aircraft are tried until one works: that becomes the advice
The files it hands out are starting values. The autopilot still goes through its careful first flight and corrects them by itself."""
import math, os, re, time

from . import tune_advice as adv
from . import tune_model as tm
from . import tune_sim as ts

OFF = [("as worked out", {}), ("15 % less lift, controls and thrust", dict(lift=0.85, control=0.85, thrust=0.9)), ("15 % more lift and control", dict(lift=1.15, control=1.15)),
       ("15 % more drag, 15 % weaker controls", dict(drag=1.15, control=0.85)), ("15 % less drag, 15 % stronger controls", dict(drag=0.85, control=1.15)),
       ("15 % less lift, less drag", dict(lift=0.85, drag=0.85)), ("nose steadier, 15 % less control", dict(stable=1.3, control=0.85))]
KEEP = {"/fms_learn.txt": True, "/lperf.txt": True, "/thrust.txt": True, "/frame.txt": True, "/tail.txt": True}
WORD = {"OK": "landed", "CRASH": "crashed", "NO TAKEOFF": "did not take off", "REFUSED": "the autopilot refused to take off", "NEVER DOWN": "did not land in time",
        "STOPPED": "the program stopped with an error", "LATE": "took too long to work out", "BROKEN": "the simulator failed"}


# ------------------------------------------------------------------------------------------------ files for the plane's computer
def lift_seen(m):
    """The lift number as the autopilot counts it (it takes a little less gain with the angle than most aircraft have)."""
    if m.get("ab"):
        return tm.seen(m)[2]
    P, s = m["P"], math.sin(math.radians(4))
    return P["K0"] * (0.475 + P.get("liftS", 0.75) * s) / (0.475 + 0.75 * s)


def start_files(m, fly=None, extra=None, final=False):
    """What goes on the computer: only the shape and strength of the aircraft, never "I have flown this" (known, flown, tuned, vlo, sign).
    So the careful first flight, the check of the control directions and all own learning stay switched on."""
    P, a = m["P"], dict(m["profile"])
    fly = {**(fly or {}), **(m.get("wish") or {})}
    if not final:
        a.setdefault("name", "AIRCRAFT")
        if isinstance(a.get("surfaces"), dict):      # landing flaps stay up in the test flights: the first real flight measures them
            a["surfaces"] = {k: v for k, v in a["surfaces"].items() if k != "flap"}
    elif not m.get("real", True):      # without the routers no part has an address: a half profile would start the autopilot blind. The setup in the game does it then
        return {}
    r = lambda v, n=5: float("%.*g" % (n, v))
    if P["elEff"] > 1e-4:
        a["elEff"], a["elMa"] = r(P["elEff"]), r(max(P["Ma"], 0.02 * P["elEff"]))
        V = tm.level_speed(m, 2)      # what holds the nose without any elevator, at flying speed and with the thrust of level flight
        push = (m.get("thrQ") or 0) * min(1.0, tm.level_drag(m, V) / max(sum(e["T"] for e in m["engines"]), 1e-6))
        a["elC"] = r(max(min(P["Ma"] * P["alpha0"] * V * 0.95 + push, 0.4 * P["elEff"] * V), -0.4 * P["elEff"] * V))
        a["qDamp"] = r(P["qDamp"])
    if P["ailEff"] > 1e-4:
        a["ailEff"], a["pDamp"] = r(P["ailEff"]), r(P["pDamp"])
    if m.get("ab") and not m.get("liftOpen"):      # other wing blocks than ordinary ones: how much of the lift is there without an angle
        a["liftA"], a["liftB"] = (r(v, 4) for v in tm.seen(m)[:2])
    a["check"] = True      # startup.lua then lets the setup look at the nose and every flap once, before the first flight
    a.update(extra or {})
    f = {"/aircraft.txt": ts.lua(a) + "\n", "/frame.txt": "{ k = %d }\n" % m["fwd"],
         "/fms_learn.txt": ts.lua({"NP": {i: r(min(max(lift_seen(m), 3), 20000)) for i in range(8, 21)}}) + "\n"}
    if m.get("liftOpen"):      # blocks whose lift nobody knows: the first flight finds the flying speed and measures it, no number from here may mislead it
        f["/fms_learn.txt"] = "{}\n"      # (empty and not left out: what an earlier aircraft on this computer learned must go)
    if m["engines"] and not tm.propellers(m):      # (how hard propellers push stands in the profile)
        f["/thrust.txt"] = "{ scale = %.4g }\n" % (sum(e["T"] for e in m["engines"]) / len(m["engines"]) / 14580)
    if fly:
        f["/apset.txt"] = ts.lua(fly) + "\n"
    f.update(m.get("wishFiles") or {})
    return f


# ------------------------------------------------------------------------------------------------ judging a flight
def judge(r, short=False):
    """(did it fail, how good: 0 = perfect and 1 = poor, what was wrong)"""
    if r["result"] != "OK":
        return True, 10.0, WORD.get(r["result"], r["result"])
    if r["job"].get("dead") and (r.get("td", 0) < -2 or abs(r.get("off", 0)) > 25):      # it cannot fly on: the autopilot puts it down where it is
        s = r.get("sink", 9)
        return s > 4, max(0.0, s - 2) + 0.5, "came down in the open, %.1f m/s at the touch" % s
    if r.get("td", 0) < -1500 or abs(r.get("off", 0)) > 1000:
        return True, 6.0, "gave up there and landed where it had started"
    if r.get("td", 0) < -2:
        return True, 6.0, "touched down %d blocks before the runway" % -r["td"]
    if r.get("stop", 0) > r.get("lenB", 1e9) + 2:
        return True, 6.0, "ran %d blocks past the end of the runway" % (r["stop"] - r["lenB"])
    if abs(r.get("off", 0)) > 25:
        return True, 5.0, "landed %d blocks beside the middle of the runway" % abs(r["off"])
    c, w = 0.0, []
    for v, ok, bad, t in ((r.get("sink", 0), 1.6, 3.0, "hard landing"), (abs(r.get("off", 0)), 3.0, 12.0, "not in the middle of the runway"), (r.get("tailstrike", 0), 0, 1, "the tail scraped the ground"),
                          (0 if r["job"].get("gaAt") else r.get("hdev") or 0, 8, 30, "does not hold its height well"), (r.get("slip") or 0, 25, 60, "flies sideways after an engine failure")):
        x = max(0.0, (v - ok) / (bad - ok))
        c += min(x, 2.0) ** 1.5
        if x > 0.7:
            w.append(t)
    return False, c, ", ".join(w)


def cases(m, seeds=(1, 2, 3), full=True):
    """(name, orders) of the flights after the first ones"""
    sv = max(0.4, min(tm.level_speed(m, 9) / 73.0, 1.5))
    g = 3.0 * sv
    c = [("Short runway", {"need": True})] + [("Gusts %d" % s, {"gust": g, "seed": s, "need": 1.1}) for s in seeds]
    if full:
        c += [("Go-around low over the runway", {"gaAt": 15}), ("Go-around from 60 blocks", {"gaAt": 60, "gust": g / 2, "seed": 4})]
        if len(m["engines"]) > 1:
            i = max(range(len(m["engines"])), key=lambda j: abs(m["engines"][j]["r"]))
            c += [("An engine stops while climbing", {"dead": i + 1, "deadAt": "climb"}), ("An engine stops on the way", {"dead": i + 1, "deadAt": "cruise"})]
    return c


HARD = ("An engine stops",)      # wanted, but not a reason to call the aircraft unfit


def tally(rs):
    """All flights with one setting -> (failures, cost): the mean and the worst count both"""
    J = [judge(r) for r in rs]
    if not J:
        return 0, 0.0
    c = [min(j[1], 10) for j in J]
    return sum(j[0] for j in J), sum(c) / len(c) + 0.5 * max(c)


class Work:
    def __init__(self, m, R, say, log, show=None, clock=None, pace=None):
        self.wish, self.show = m.get("wish") or {}, show      # settings the player decided: no search changes them; show: a flight to watch
        self.m, self.R, self.say, self.log, self.done, self.want = m, R, say, log, 0, 60
        self.clock, self.pace0, self.part, self.busy, self.cap = clock, pace, 0, 0.0, None      # for the time that is left: see left()
        V = min(max(tm.level_speed(m, 5), 15), 130)      # slow aircraft: a shorter trip, and more time for a second approach
        far = max(9000, min(24000, round(24000 * V / 75)))
        self.way = {"dist": far, "max": round(300 + 2.6 * far / min(V, 90) + 9 * V)}
        self.t0 = time.time()
        self.models = [(n, tm.vary(m, **k)) for n, k in OFF]

    def plan(self, more, cap=None):
        """From here on so many flights are expected, and the bar of the page begins anew. cap = (time when no new ones are begun, flights after that)"""
        self.part, self.want, self.cap = self.done, self.done + more, cap

    def left(self, n, busy):
        """Seconds until the expected flights are done, from the flights so far (and those of earlier days), or None while nobody can say"""
        w = 4 if self.pace0 else 0
        if n < 2 and not w:
            return None
        rate = (busy + w * (self.pace0 or 0)) / (n + w)
        t = rate * max(self.want - n, 0)
        return min(t, max(self.cap[0] - time.time(), 0) + rate * self.cap[1]) if self.cap else t

    def fly(self, jobs, text):
        a, t0 = self.done, time.time()
        self.want = max(self.want, a + len(jobs))

        def one(k):
            n, of = a + k - self.part, max(self.want - self.part, 1)
            if self.clock:
                self.clock(n, of, self.left(a + k, self.busy + time.time() - t0))
            self.say(min(n / of, 1.0), text)
        one(0)
        r = self.R.map([(m, f, dict(self.way, **j)) for m, f, j in jobs], one)
        self.done += len(jobs)
        self.busy += time.time() - t0
        return r

    def first(self, fly=None, extra=None, which=None):
        """First and second flight of every variant of the model, with the files that would be handed out. -> per variant: (first, second, files after them)"""
        ms = self.models if which is None else [self.models[i] for i in which]
        f0 = start_files(self.m, fly, extra)      # (always the files made for the aircraft as worked out: the real one is the one that is off)
        a = self.fly([(m, f0, {"keep": KEEP, **({"track": True} if self.show and i == 0 and which is None else {})}) for i, (_, m) in enumerate(ms)], "First test flights ...")
        go = [i for i, r in enumerate(a) if r["result"] == "OK"]
        b = self.fly([(ms[i][1], {**f0, **a[i]["files"]}, {"keep": KEEP}) for i in go], "Second test flights, with what it learned ...")
        out = [(r, None, None) for r in a]
        for i, r in zip(go, b):
            out[i] = (a[i], r, {**f0, **a[i]["files"], **r["files"]})
        return out


def with_set(files, fly, extra, m):
    f = dict(files)
    fly = {**(fly or {}), **(m.get("wish") or {})}
    f.pop("/apset.txt", None)
    if fly:
        f["/apset.txt"] = ts.lua(fly) + "\n"
    if extra is not None:
        f["/aircraft.txt"] = start_files(m, None, extra)["/aircraft.txt"]
    return f


def after(W):
    """How many flights the usual ones are: first, second, and those of battery()"""
    return 2 * len(W.models) + len(cases(W.m)) + 2 * (len(W.models) - 1)


def search(W, start_x, first):
    """Other settings, one after the other, each judged by the same flights (all runways, gusts and model variants)."""
    m, best, bx, tried = W.m, {}, dict(start_x), 0
    ready = [(W.models[i][1], f) for i, (_, _, f) in enumerate(first) if f]
    if not ready:
        return best, bx, None, None
    ready = ready[:4]
    tests = [("short", {"need": True}), ("g1", {"gust": 3 * min(1.5, tm.level_speed(m, 9) / 73), "seed": 5, "need": 1.1}), ("g2", {"gust": 3 * min(1.5, tm.level_speed(m, 9) / 73), "seed": 6}), ("ga", {"gaAt": 30})]

    def run(L):
        jobs = [(mm, with_set(f, s, x, m), dict(j)) for s, x in L for mm, f in ready for _, j in tests]
        r = W.fly(jobs, "It does not fly well enough yet. Trying other settings ...")
        k = len(ready) * len(tests)
        return [tally(r[i * k:(i + 1) * k]) for i in range(len(L))]
    v = first[0][1] or first[0][0]
    va, bank = v.get("Vapp") or 80, v.get("bankLim") or 22
    axes = [("dVapp", [-math.floor(va * 0.06), -math.floor(va * 0.03), math.floor(va * 0.03), math.floor(va * 0.05)]), ("maxBank", [max(8, round(bank * 0.7)), round(bank * 0.85), min(30, round(bank * 1.2))]),
            ("gs", [2.0, 3.0, 3.5]), ("flapTO", [0, 4, 12]), ("flapApp", [4, 8]), ("climbFpa", [4, 5.5]), ("vCrz", [round((v.get("Vcrz") or 80) * 1.1), round((v.get("Vcrz") or 80) * 1.3)])]
    k = len(ready) * len(tests)
    W.plan(k * (1 + sum(len(v) for n, v in axes if n not in W.wish)), (W.t0 + 100, 4 * k + after(W)))
    b0 = start = run([({}, bx or None)])[0]
    for name, vals in axes:
        if name in W.wish:
            continue
        L = []
        for x in vals:
            s, e = dict(best), dict(bx)
            (e if name.startswith("flap") else s)[name] = x
            L.append((s, e or None))
        res = run(L)
        tried += len(L)
        i = min(range(len(L)), key=lambda i: (res[i][0], res[i][1]))
        # clearly better only: a difference that luck can make changes nothing
        if res[i][0] < b0[0] or res[i][0] == b0[0] and res[i][1] < b0[1] - max(0.12, 0.15 * b0[1]):
            best, bx, b0 = L[i][0], L[i][1] or {}, res[i]
            W.log("setting %s = %s: %d failures, cost %.2f" % (name, vals[i], *b0))
        if b0[0] == 0 and b0[1] < 0.15:
            break
        if time.time() - W.t0 > 100:
            W.log("no more settings tried: enough time spent")
            break
    W.log("%d other settings tried: %d failures, cost %.2f -> %d, %.2f" % (tried, *start, *b0))
    return best, bx, start, b0


# ------------------------------------------------------------------------------------------------ the whole thing
def rnd(v, n=0):
    return None if v is None else (round(v, n) if n else int(round(v)))


def flight(name, r, note=None):
    bad, cost, what = judge(r)
    res = WORD.get(r["result"], r["result"]) if r["result"] != "OK" else ("landed" if not what else "landed, but: " + what) if not bad else "failed: " + what
    k = {"liftoffSpeed": rnd(r.get("vlo")), "takeoffRun": rnd(r.get("run")), "touchdownRate": rnd(r.get("sink"), 1), "landingSpeed": rnd(r.get("vtd")), "landingRun": rnd(r.get("roll")),
         "besideMiddle": rnd(abs(r["off"]), 1) if r.get("off") is not None else None}
    if r["result"] != "OK":
        k = {a: b for a, b in k.items() if a in ("liftoffSpeed", "takeoffRun")}
    return {"name": name, "result": res, "ok": not bad, "numbers": {a: b for a, b in k.items() if b is not None}}


def why(r):
    """The autopilot's own last words, in plain English."""
    s = r.get("msgs", "")
    for a, b in (("TAIL CAME UP", "the tail came up by itself while rolling"), ("ELEV SIGN", "the nose did not follow the elevator"), ("NOSE STAYS DOWN", "the nose stayed on the ground"), ("TOO LITTLE THRUST", "it did not get fast enough"),
                 ("NO LIFTOFF", "it did not lift off"), ("ELEVATOR THE OTHER WAY", "the nose did not come up")):
        if a in s:
            return b
    e = re.sub(r"^t=[\d.]+ ", "", r.get("event") or "").lower()
    return e.replace("crash: ", "") if e not in ("", "crash") else "it lost control" if "PULL UP" in s else None


def numbers(m, k, two, firsts, all_r):
    """Performance for the player: from the second flight, distances with the room the autopilot itself asks for."""
    P, n = m["P"], {}
    n["mass"], n["thrust"], n["thrustToWeight"] = rnd(m["mass"], 1), rnd(sum(e["T"] for e in m["engines"])), rnd(k["thrustWeight"], 2)
    n["span"] = rnd(2 * m["size"]["span"]) if m["size"].get("span") else None
    n["stallSpeed"] = rnd(k["vStall"]) if k["vStall"] < 300 else None
    if not two:
        n["liftoffSpeed"] = rnd(k["vLift"]) if k["vLift"] < 300 else None
        return {a: b for a, b in n.items() if b is not None}
    V = two.get("vcrz") or two.get("Vcrz") or 80
    G = tm.grav(m)
    b = math.radians(max(two.get("bankLim") or 20, 5))
    n.update(liftoffSpeed=rnd(two.get("vlo")), takeoffRun=rnd(two.get("run")), landingRun=rnd(two.get("roll")), landingSpeed=rnd(two.get("vtd")), approachSpeed=rnd(two.get("Vapp")), touchdownRate=rnd(two.get("sink"), 1),
             cruiseSpeed=rnd(V), climbRate=rnd(two.get("climb"), 1), turnRadius=rnd(V * V / (G * math.tan(b))), turnRadiusLanding=rnd((two.get("Vapp") or 80) ** 2 / (G * math.tan(b))), bankLimit=rnd(two.get("bankLim")),
             maxSpeed=rnd(min(tm.air_top(m, tm.pressure(m, two.get("crzY") or 140)), two.get("Vmo") or 220)))
    # highest place: where the air still carries it at the autopilot's top angle with the thrust there is
    top = ceiling(m)
    n["ceiling"] = rnd(min(top, two.get("ceil") or top))
    if m.get("air"):
        n["ceiling"] = {"value": n["ceiling"], "unit": "", "note": "With this world's own air (it is not the usual one). Above this the air is too thin for it."}
    good = [r for r in firsts if r and r["result"] == "OK"]
    far = max([r["stop"] for r in good if r.get("stop")] + [r.get("run", 0) * 1.3 for r in good] + [two.get("needS") or 0, 100])
    n["runwayNeeded"] = int(math.ceil(max(two.get("need") or 0, two.get("toNeed") or 0) / 10) * 10) or None
    n["firstFlightRunway"] = int(math.ceil(far * 1.15 / 50) * 50)
    return {a: b for a, b in n.items() if b is not None}


def ceiling(m):
    """Highest place where the air still carries it at 8 degrees and the engines still hold that speed"""
    best = 63
    for y in range(65, 1201, 5):
        p = tm.pressure(m, y)
        if p < 0.05:
            break
        V = tm.level_speed(m, 8, p)
        if V > 200 or tm.air_top(m, p) < V * 1.05:
            break
        best = y
    return best


TOPIC = [("no elevator", r"no elevator"), ("no ailerons", r"no ailerons"), ("no rudder", r"no rudder"), (r"no wheels|only \d wheels", r"no wheels|only \d+ wheel"), ("no engine", r"no engine|cannot fly this aircraft|None of the"),
         ("no wings", r"no wings"), ("ailerons are weak", r"ailerons are weak"), ("leans to the", r"unevenly"), ("wheels carry it only", r"springs? "), ("needs a lot of speed", r"heavy for its wings")]


def without(mine, theirs):
    """The analysis may have said the same already. What is only said again goes; what has tried numbers (how many blocks, how far) stays."""
    out = []
    for f in mine:
        if any(re.search(a, f["text"]) and any(re.search(b, str(g.get("text"))) for g in theirs) for a, b in TOPIC) and not f.get("tried"):
            continue
        out.append({k: f[k] for k in ("level", "text", "fix")})
    return out


def simplify(L):
    o = []
    for f in L:
        if f not in o:
            o.append(f)
    return o


def no_flights(m, k, F, text, log, extra=None):
    F.append({"level": "info", "text": "The simulated test flights were skipped: %s. The files are made from the shape of the aircraft alone." % text,
              "fix": "Start it on the computer you play on: it borrows the Lua inside CC: Tweaked and the Java of your Minecraft launcher. Or install Lua 5.4 (lua.org)." if "Lua" in text else None})
    return {"format": 1, "ok": not any(f["level"] == "error" for f in F), "simModel": ts.sim_model(m), "files": start_files(m, final=True), "numbers": numbers(m, k, None, [], []), "flights": [], "findings": F, "log": "\n".join(log)}


def tune(analysis, progress=None, stop=None, flights=True, workers=4, wish=None, show=None, clock=None, pace=None):
    """wish: {"fly": settings for /apset.txt the player decided, "files": more files on the computer, as /terrain.txt, "line": terrain line for one more test flight}; show(points): called while the first test flight is in the air, points = [[t, x, y, z, V, pitch, bank, heading, phase]]
    clock(done, of, seconds left or None): called before progress while it flies; done and of begin anew when more flights are needed. pace: seconds for one flight on earlier days, for a first guess"""
    stop = stop or (lambda: False)
    if hasattr(stop, "is_set"):
        stop = stop.is_set
    t0, log, F = time.time(), [], []
    say = (lambda f, t: progress(round(max(0.0, min(f, 1.0)), 3), t)) if progress else (lambda f, t: None)
    note = lambda s: log.append("%5.1f s  %s" % (time.time() - t0, s))

    def find(level, text, fix=None):
        F.append({"level": level, "text": text, "fix": fix})
    say(0.01, "Working out how it flies ...")
    try:
        m = analysis["model"] if "model" in analysis and "P" in (analysis["model"] or {}) else tm.from_analysis(analysis)
    except tm.Missing as e:
        find("error", str(e), e.fix)
        return {"format": 1, "ok": False, "simModel": None, "files": {}, "numbers": {}, "flights": [], "findings": F, "log": "\n".join(log)}
    tm.set_air(m, analysis.get("air"))
    m["wish"], m["wishFiles"] = dict((wish or {}).get("fly") or {}), dict((wish or {}).get("files") or {})
    m["line"] = (wish or {}).get("line")
    if m.get("air"):
        note("this world has its own air: %s" % (analysis["air"].get("name") or ""))
    k, todo = adv.look(m, find)
    P = m["P"]
    note("model: " + ", ".join("%s %.4g" % (a, b) for a, b in P.items()))
    note("checks: " + ", ".join("%s %.4g" % (a, b) for a, b in k.items() if isinstance(b, (int, float))))
    for s in m.get("notes") or []:
        note(s)
    if m.get("liftOpen"):
        for f in F:
            if f["level"] == "error" and ("wings" in f["text"] or not f["text"].startswith("It has no ")):      # (all speeds hang on the lift)
                f["level"], f["text"], f["fix"] = "warn", "Without the blocks whose lift is not known: " + f["text"], None
        return no_flights(m, k, F, "the lift of some wing blocks is not known", log)
    if not flights or os.environ.get("PPIMPORT_NO_FLIGHTS"):
        return no_flights(m, k, F, "you asked for it", log)
    try:
        with ts.Runner(stop, workers, show) as R:
            miss = R.missing()
            if miss:
                return no_flights(m, k, F, miss, log)
            r = _tune(m, k, todo, R, say, note, find, F, log, show, clock, pace)
            r["findings"] = without(r["findings"], analysis.get("findings") or [])
            return r
    except ts.Stopped:
        note("stopped")
        return {"format": 1, "ok": False, "stopped": True, "simModel": ts.sim_model(m), "files": start_files(m, final=True), "numbers": numbers(m, k, None, [], []), "flights": [], "findings": F, "log": "\n".join(log)}


def _tune(m, k, todo, R, say, note, find, F, log, show=None, clock=None, pace=None):
    FL = []
    W = Work(m, R, lambda f, t: say(0.03 + 0.9 * f, t), note, show, clock, pace)
    W.plan(after(W) + (m.get("line") is not None))
    bare = not m["engines"] or len(m["wheels"]) < 3 or not any(w.get("main") for w in m["wheels"])
    hopeless = bare or not any("pitch" in q["axes"] for q in m["B"])
    first = [] if hopeless else W.first()
    fly, extra = {}, {}
    ok0 = bool(first) and first[0][1] is not None and first[0][1]["result"] == "OK"
    for i, a in enumerate(first):
        note("%s: first %s, second %s | %s" % (OFF[i][0], a[0]["result"], a[1] and a[1]["result"], a[0]["msgs"][-160:]))
    if ok0:
        rs = battery(W, first)
        easy = lambda rs: [r for n, r in rs if not n.startswith(HARD)]
        nf, cost = tally(easy(rs))
        nf += sum(1 for a in first for r in a[:2] if r is None or judge(r)[0])
        note("%d flights after the first ones: %d failures, cost %.2f" % (len(rs), nf, cost))
        out = [i for i, a in enumerate(first) if not a[2]]
        poor = tally(easy(rs))[0] > 0 or cost > 0.6
        if nf > 0 or poor:
            s, x = {}, {}
            if out:      # a variant that did not get through its first flights: more or less flap for the takeoff is all a player could set for that
                V = [0, 4, 12]
                r = [W.first(None, {"flapTO": v}, out) for v in V]
                n = [sum(1 for a in q if a[2]) for q in r]
                note("other takeoff flaps for the variants that failed: %s" % dict(zip(V, n)))
                if max(n) > 0:
                    x = {"flapTO": V[n.index(max(n))]}
            if poor:
                s, x, c0, c1 = search(W, x, first)
            W.plan((after(W) if s or x else 0) + (m.get("line") is not None))
            if s or x:
                f2 = W.first(s or None, x or None)
                r2 = battery(W, f2, s, x)
                n2, cost2 = tally(easy(r2))
                n2 += sum(1 for a in f2 for r in a[:2] if r is None or judge(r)[0])
                note("with the new settings: %d failures, cost %.2f" % (n2, cost2))
                if (n2, cost2) < (nf, cost - 0.05 if n2 == nf else cost):      # (checked again on other gusts than those it was chosen with)
                    fly, extra, first, rs, nf, cost = s, x, f2, r2, n2, cost2
                    find("info", "Other settings than the usual ones suit it better: %s. They are in the files." % words(s, x, first[0][1]), None)
                else:
                    note("not kept: no better in other weather")
        FL.append(flight("First flight", first[0][0]))
        FL.append(flight("Second flight, with what it learned", first[0][1]))
        for n, r in rs:
            FL.append(flight(n, r))
        for f in F:      # (it flew: what looked impossible on paper is only a weakness, or nothing at all when every variant flew)
            f["text"] = f["text"].replace("The engines are too weak:", "The engines are only just strong enough:")
            if f["level"] != "info":
                f["level"] = "warn" if any(not a[2] for a in first) else "info"
                f["text"] = "The normal test flights went well, but there is little to spare. " * (f["level"] == "info" and "little to spare" not in f["text"]) + f["text"]
        find_soft(first, find)
        report(m, first, rs, find)
        line = m.get("line")
        if line is not None:      # the terrain line of the server: once with it, from takeoff to landing
            say(0.93, "A flight above your terrain line ...")
            r = W.fly([(m, with_set(first[0][2], fly, extra, m), {"line": line, "seed": 5, "max": W.way["max"] + 700, "track": bool(show)})], "A flight above your terrain line ...")[0]
            FL.append(flight("With the terrain line at %d" % line, r))
            y = r.get("crzY")
            if r["result"] == "OK" and y is not None:
                FL[-1]["numbers"]["cruiseHeight"] = rnd(y)
            if judge(r)[0] or y is None or y < line + 38:
                find("warn", "With the terrain line at %d it %s. Fly around high mountains, or build more wing and thrust." % (line, "cruises at only %d" % y if y is not None and r["result"] == "OK" else "did not finish its test flight (it %s)" % WORD.get(r["result"], r["result"])), None)
    else:
        if first:
            r = first[0][1] or first[0][0]
            FL.append(flight("First flight", r))
            w = why(r)
            find("error", "It did not get through its first test flight: it %s%s." % (WORD.get(r["result"], r["result"]), " (%s)" % w if w else ""), None)
        if bare:
            find("info", "No test flights: without %s there is nothing to fly." % ("engines" if not m["engines"] else "wheels"), None)
        else:
            W.plan(45)
            repair(m, todo, W, FL, find, note, first, F)
    good = ok0 and not any(f["level"] == "error" for f in F)
    say(0.97, "Writing the files ...")
    note("%d test flights" % R.flown)
    two = first[0][1] if ok0 else None
    n = numbers(m, k, two, [a[0] for a in first], None)
    if two:
        find("info", "Use a runway of at least %d blocks for the first flight; the autopilot does not know its landing distance until it has landed once. Later %d blocks are enough." % (max(n["firstFlightRunway"], n.get("runwayNeeded") or 0), n.get("runwayNeeded") or 0), None)
    order = {"error": 0, "warn": 1, "info": 2}
    return {"format": 1, "ok": bool(good), "pace": W.busy / W.done if W.done >= 14 else None, "simModel": ts.sim_model(m), "files": start_files(m, fly, extra, True), "numbers": n, "flights": FL, "findings": sorted(simplify(F), key=lambda f: order[f["level"]]), "log": "\n".join(log)}


def battery(W, first, fly=None, extra=None):
    """Short runways, gusts, go-arounds, engine failures as worked out, and the first two also with every variant of the model"""
    jobs, names = [], []
    for i, (_, r, f) in enumerate(first):
        if not f:
            continue
        for n, j in cases(W.m, (1, 2, 3) if i == 0 else (1 + i,), i == 0):
            names.append(n if i == 0 else "%s, %s" % (n.split(" ")[0] + (" runway" if n.startswith("Short") else ""), OFF[i][0]))
            jobs.append((W.models[i][1], f, j))
    return list(zip(names, W.fly(jobs, "Short runways, gusts, go-arounds, engine failures ...")))


def words(s, x, r):
    t = {"dVapp": lambda v: "%s by %d m/s on the approach" % ("faster" if v > 0 else "slower", abs(v)), "maxBank": lambda v: "at most %d degrees of bank" % v, "gs": lambda v: "a way down of %.1f degrees" % v,
         "climbFpa": lambda v: "climbing at %.1f degrees" % v, "vCrz": lambda v: "cruise at %d" % v, "flapTO": lambda v: "flaps %d of 15 for takeoff" % v if v else "no flaps for takeoff", "flapApp": lambda v: "flaps %d of 15 for landing" % v}
    return ", ".join(t[a](b) for a, b in list(s.items()) + list(x.items()))


def find_soft(first, find):
    bad = [OFF[i][0] for i, a in enumerate(first) if i and (a[1] is None or a[0]["result"] != "OK" or a[1]["result"] != "OK")]
    if bad:
        find("warn", "It flies, but only just: with an aircraft that differs a little from the calculation (%s) a test flight failed." % "; ".join(bad), "See the other hints; more wing, a bigger elevator or wheels nearer to the balance point give more room.")


def report(m, first, rs, find):
    bad = [(n, judge(r)) for n, r in rs]
    F = [(n, j) for n, j in bad if j[0]]
    eng = [(n, j) for n, j in F if n.startswith(HARD)]
    if eng:
        find("warn", "If an engine stops it is in danger (%s)." % "; ".join("%s: %s" % (n.lower(), j[2]) for n, j in eng), "Engines nearer to the middle, or a bigger rudder at the tail, would help.")
    oth = [(n, j) for n, j in F if not n.startswith(HARD)]
    if oth:
        find("warn", "%d of %d harder test flights failed: %s." % (len(oth), len(rs), "; ".join("%s: %s" % (n.lower(), j[2]) for n, j in oth[:4])), "Fly it in calm conditions and to long runways first.")
    sink = [r["sink"] for _, r in rs if r.get("sink")]
    if sink and sorted(sink)[len(sink) // 2] > 2.5:
        find("warn", "It lands hard (about %.1f m/s down)." % sorted(sink)[len(sink) // 2], "More wing, or a bigger elevator, makes it softer.")


def repair(m, todo, W, FL, find, note, first, F):
    """It does not fly: which change makes it fly? The smallest one that works, also when it turns out a little weaker than worked out."""
    msgs = first[0][0].get("msgs", "") if first else ""
    weak = dict(lift=0.93, control=0.9, thrust=0.95)

    def two(ms, text):
        r = W.fly([(x, start_files(m2), {}) for m2 in ms for x in (m2, tm.vary(m2, **weak))], text)
        return [r[2 * i]["result"] == "OK" and r[2 * i + 1]["result"] == "OK" for i in range(len(ms))]
    if todo:      # all that the plain checks asked for, together; a little more of it if that is not enough
        sc = (1.0, 1.25, 1.6, 2.2)
        ok = two([adv.apply(m, todo, s) for s in sc], "It did not pass. Trying out what would help ...")
        note("changes %s: %s" % (todo, dict(zip(sc, ok))))
        if any(ok):
            s = sc[ok.index(True)]
            for f in F:      # their amounts have been tried
                f["tried"] = f["level"] != "info"
            w = [x for t, x in todo if t == "wheels"]
            if w and abs(w[0]) > 1:      # is a smaller step enough?
                far, sg = abs(w[0]), 1 if w[0] > 0 else -1
                o2 = two([adv.apply(m, [(t, d * sg if t == "wheels" else x) for t, x in todo], s) for d in range(1, far)], "How far must the wheels move? ...") + [True]
                d = max([i + 1 for i, o in enumerate(o2) if not o] or [0]) + 1
                note("wheels: %d instead of %d blocks" % (d, far))
                for f in F:
                    if f["fix"] and f["fix"].startswith("Move the main wheels"):
                        f["fix"] = "Move the main wheels %s %s%s." % (adv.n_(far, "block"), "forward" if sg > 0 else "back", " (%d is the least that worked)" % d if d < far else "")
            many = len(todo) > 1
            find("info", "With %s it takes off and lands in the test flights%s." % ("all of these changes" if many else "this change", "" if s == 1 else ", if you do about %d %% more than written" % round((s - 1) * 100)), None)
            FL.append({"name": "Flight with the changes", "result": "landed", "ok": True, "numbers": {}})
            return
    if tm.level_speed(m, 8) > 300:
        find("info", "A few changes do not make this an aircraft that flies on wings, so no more were tried.", None)
        return
    L = [t for t in adv.tries(adv.apply(m, todo), msgs)] if todo else adv.tries(m, msgs)
    L.sort(key=lambda t: t[2])
    if time.time() - W.t0 > 90:
        L = L[:8]
    ok = two([t[1] for t in L], "It did not pass. Looking for a change that makes it fly ...")
    note("single changes that work: " + (", ".join("%s %.2f" % (t[3], t[2]) for t, o in zip(L, ok) if o) or "none"))
    got, kinds = [], set()
    for t, o in zip(L, ok):
        # (one that works only by luck, between two that do not, is no advice)
        same = [b for u, b in zip(L, ok) if u[3] == t[3]]
        at = [u for u in L if u[3] == t[3]].index(t)
        if o and t[3] not in kinds and (at + 1 >= len(same) or same[at + 1]):
            kinds.add(t[3])
            got.append(t)
    if got:
        find("error", "%s would make it fly (tried in the simulator)." % ("One change" if not todo else "The changes above and one more"), " Or: ".join(t[0] for t in got[:3]))
        FL.append({"name": "Flight with: " + got[0][0].rstrip("."), "result": "landed", "ok": True, "numbers": {}})
        return
    find("error", "No single change made it fly in the simulator.", "Compare it with an aircraft that flies: wheels a little behind the balance point, elevator far at the back, enough wing for the weight.")
