"""Bridge to suite/hover (the flight core for everything that can stand still in the air, and its simulator sim.lua)."""
import math
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path

from ppimport import tune_sim as ts
from ppimport.analyze_geo import to_rel

from ppimport import analyze_parts as parts, app_output

from . import HERE, craft, suite_dir, words

SIDES = ("top", "bottom", "left", "right", "front", "back")


def craft_text(C):
    return ts.lua({k: v for k, v in C.items() if v is not None}) + "\n"


def settings_files(S):
    """/hover_cfg.txt: the terrain line (hover.lua H.saveCfg: terr, terrMargin 10)"""
    return {"/hover_cfg.txt": ts.lua({"terr": S["line"]}) + "\n"} if S.get("line") is not None else {}


def core():
    """{name on the computer: path}: what the plane program needs beside itself in a VTOL that is a whole plane too (craft.both), or None"""
    d, q = folder(), app_output.program_dir() / "pp_vert.lua"
    return {"hover.lua": d / "hover.lua", "pp_vert.lua": q} if d and q.is_file() else None


def folder():
    d = suite_dir("hover")
    return d if d and (d / "hover.lua").is_file() else None


def program():
    """{name on the computer: path} of the hover program, or None when it is not there (or not complete: it needs a screen and a start file)"""
    d = folder()
    if not d:
        return None
    skip = re.compile(r"^(sim|test|uitest|run|dbg|mk|mock|bench|scen)")
    F = {p.name: p for p in sorted(d.glob("*.lua")) if not skip.match(p.stem)}
    radio = d.parent.parent / "src" / "pp_radio.lua"      # in the project folder the radio lies with the plane's programs; the finished download has it in hover/
    for q in (radio, *(radio.with_name(n) for n in ("clone.lua", "pp_voice.lua", "pp_voice.dat", "pp_hud.lua"))):      # (clone: the settings for a second one that is built the same; voice and head-up display are the plane's)
        if q.name not in F and q.is_file():
            F[q.name] = q
    return F if {"hover.lua", "startup.lua"} <= set(F) else None


# ------------------------------------------------------------------------------------------------ /craft.txt as suite/hover reads it
def triple(p):
    return {"f": round(float(p[0]), 3), "r": round(float(p[1]), 3), "u": round(float(p[2]), 3)} if not isinstance(p, dict) else p


def modems(model):
    """Names that a wired modem gave to the blocks beside it: {place: "Create_RotationSpeedController_3"}"""
    D = {0: (0, -1, 0), 1: (0, 1, 0), 2: (0, 0, -1), 3: (0, 0, 1), 4: (-1, 0, 0), 5: (1, 0, 0)}
    out = {}
    for b in [model.get("be") or {}] + [m.get("be") or {} for m in model.get("moving") or []]:
        for p, t in b.items():
            if not isinstance(t, dict):
                continue
            q = [int(c) for c in (p.split(",") if isinstance(p, str) else p)]
            for i, d in D.items():
                n, k = t.get("PeripheralId%d" % i), t.get("PeripheralType%d" % i)
                if k and isinstance(n, int):
                    out[tuple(q[j] + d[j] for j in range(3))] = "%s_%d" % (k, n)
    return out


def prepare(R, A, model):
    """The findings of craft.recognise -> (craft table for /craft.txt, wiring: what the player has to connect himself)"""
    C = {k: v for k, v in R["craft"].items() if k not in ("act", "lift", "sensors", "fuel", "com")}
    com, frame, names = A.get("com") or [0, 0, 0], A.get("frame") or {}, modems(model)
    C["com"] = {"x": round(com[0], 3), "y": round(com[1], 3), "z": round(com[2], 3)}
    low = min((b[1] for b in model.get("blocks") or [[0, com[1], 0]]), default=com[1])
    for m in model.get("moving") or []:
        low = min([low] + [b[1] for b in m.get("blocks") or []])
    C["gear"] = round(max(com[1] - low, 0.5), 2)
    far = [m["pos"] for m in A.get("monitors") or [] if m.get("farOnly")]
    if far and frame.get("real") and frame.get("router"):      # screens only the peripheral router reaches (used when there is no other)
        C["monitors"] = [list(to_rel(tuple(int(p[i]) - frame["router"][i] for i in range(3)), frame["facing"])) for p in far[:4]]
    keys = A.get("typewriters")
    if keys and frame.get("real") and frame.get("router"):      # MANUAL from the seat: the peripheral router reads its keys
        near = min(keys, key=lambda b: sum((b[i] - frame["router"][i]) ** 2 for i in range(3)))
        C["typewriter"] = list(to_rel(tuple(int(near[i]) - frame["router"][i] for i in range(3)), frame["facing"]))
    n = sum(1 for name, _ in craft.Body(model).all.values() if name.endswith("wheel_mount"))
    if n:      # with enough of them a craft with wings rolls along runways
        C["wheels"] = n
    wire, count, relay = [], {}, [0, 0]

    def router(pos, which):
        base = frame.get("router" if which == "peripheral" else "redstoneRouter")
        return {"router": list(to_rel(tuple(int(pos[i]) - base[i] for i in range(3)), frame["facing"]))} if frame.get("real") and base else None

    def free_side():
        s = {"per": "redstone_relay_%d" % relay[0], "side": SIDES[relay[1]], "call": "setAnalogOutput"}
        relay[1] += 1
        if relay[1] == 6:
            relay[0], relay[1] = relay[0] + 1, 0
        return s

    def connect(c, what, two=False):      # two: one of two signals to the same block (forward and backward), they must not mix
        """ctl of one part with a real address where there is one; else with a name to be, and a line in the wiring list"""
        c = dict(c or {})
        pos, link = c.pop("pos", None), c.pop("link", None)
        own = c.get("per") and re.search(r"_\d+$", str(c["per"]))
        lo, hi, inv = c.get("lo", 0), c.get("hi", 256 if c.get("unit") == "rpm" else 15), c.get("inv")
        out = {"lo": lo, "hi": hi, "unit": c.get("unit") or "redstone"}
        if inv:
            out["inv"] = True
        if own:
            return dict(out, per=c["per"], call=c.get("call"), **({"side": c["side"]} if c.get("side") else {}))
        if c.get("call") in ("setTargetSpeed", "setPower", "setGeneratedSpeed", "setSpeed", "setTargetAngle") or not c:
            if not c:
                out.update(lo=0, hi=256, unit="rpm")
            if pos and tuple(pos) in names:
                return dict(out, per=names[tuple(pos)], call=c["call"])
            if pos and router(pos, "peripheral"):
                return dict(out, per=router(pos, "peripheral"), call=c["call"])
            k = c.get("per") or "Create_RotationSpeedController"
            count[k] = count.get(k, -1) + 1
            n = "%s_%d" % (k, count[k])
            wire.append("%s: connect its %s to the computer with a wired modem and cable. I called it %s." % (what, "thruster" if c.get("call") == "setPower" else "motor" if c.get("call") in ("setGeneratedSpeed", "setSpeed") else "tilt adapter" if c.get("call") == "setTargetAngle" else "rotation speed controller", n))
            return dict(out, per=n, call=c.get("call") or "setTargetSpeed")
        if pos and router(pos, "redstone") and not link and not two:
            return dict(out, per=router(pos, "redstone"), side="all")
        s = free_side()
        wire.append("%s: %s from %s, side %s." % (what, "a redstone link with %s and %s gets its signal" % tuple(str(x).split(":")[-1].replace("_", " ") for x in link) if link else "it gets its redstone signal", s["per"], s["side"]))
        return dict(out, **s)
    body, turn = craft.Body(model), parts.frame(A.get("com") or [0, 0, 0], A.get("forward") or "north")[1]
    acts, first = [], {}
    ship = C["kind"] == "airship"
    lifters = [a for a in R["acts"] if not a.get("off") and a["dir"][2] > 0.7]
    hang = min(1.0, max(C["mass"] * craft.G - R["levF"], 0) / max(sum(a["max"] for a in lifters), 1e-9)) if lifters and not ship else 1.0      # how hard the rotors work while it hovers
    riders = set()      # small lifters of an airship that hang on the shaft of its drive: the core would never push, because pushing also lifts a little. The burner makes up for that
    if ship:
        for a in lifters:
            k = str((a["ctl"] or {}).get("pos"))
            if a["max"] < 0.02 * C["mass"] * craft.G and any(b["dir"][0] > 0.7 and str((b["ctl"] or {}).get("pos")) == k and b["max"] > 5 * a["max"] for b in R["acts"] if not b.get("off")):
                riders.add(a["id"])
    for a in sorted(R["acts"], key=lambda a: -a["max"] * (a["dir"][2] > 0.7 or ship)):      # of parts on one shaft the strongest rotor leads, the others follow
        if a.get("off") or a["id"] in riders:
            continue
        what = {"r": "Rotor", "p": "Propeller", "j": "Thruster"}[a["id"][0]] + " " + a["id"].lstrip("abcdefghijklmnopqrstuvwxyz")
        both = a["min"] < 0 and (a["dir"][2] <= 0.7 or ship) and ((a["ctl"] or {}).get("unit") == "rpm" or bool(a.get("neg")))
        if a.get("shared"):      # it turns with the rotor, so it is only as strong as the rotor is fast while hovering
            a = dict(a, max=max(a["max"] * hang, 1.0))
        q = {"id": a["id"], "type": a["type"], "pos": triple(a["pos"]), "dir": triple(a["dir"]), "max": round(a["max"], 1), "min": -round(a["max"], 1) if both else 0, "pexp": a["pexp"], "vdep": a["vdep"], "tq": 0, "tau": a["tau"], "steps": a["steps"]}
        if a["type"].endswith("propeller_bearing"):
            q["tau"] = round(-0.05 / math.log(max(1 - 0.4 / max(a["sails"], 1) ** 0.5, 0.05)) + 0.02, 3)      # reports/parts-a.md: per tick 0.4 / sqrt(sails) of the way
            if a["gyro"]:
                q["level"], q["cone"] = True, 12
        if a["type"].endswith("smart_propeller"):      # keeps its push upright around ONE axis: a hinge across the "axis" of its block state (seen in the game)
            ax = ((body.cells.get(tuple(a["at"])) or (None, {}))[1] or {}).get("axis", "x")
            w = turn((0, 0, 1) if ax == "x" else (1, 0, 0))
            q["level"], q["cone"], q["hinge"] = True, 45, triple([abs(float(v)) for v in w])
        if a["steps"] == 1:      # on or off: let it stand still when it is not needed
            q["idle"] = 0
        if a["pexp"] == 0:
            q["spool"] = 0.5
        k = str((a["ctl"] or {}).get("pos") or (a["ctl"] or {}).get("per") if a["ctl"] else None)
        if a["ctl"] and k in first:
            q["follow"] = {"id": first[k], "k": 1}
        else:
            if a.get("neg") and both:
                q["ctl"], q["neg"] = connect(a["ctl"], what + " forward", True), connect(a["neg"], what + " backward", True)
            else:
                q["ctl"] = connect(a["ctl"], what)
            if both:
                if not q.get("neg"):
                    q["ctl"]["lo"] = -q["ctl"]["hi"]
                q["unsure"] = True      # which way it pushes when it turns the other way: the first flight makes sure of it, also where I am sure (one wrong sign and it spins itself up)
            if "vector_thruster" in a["type"] and a["dir"][2] > 0.7 and q["ctl"].get("call") == "setPower":      # its nozzle swings 30 degrees both ways: turning and sideways push. Which way is which it finds out in its first flight
                for n, ax in (("tilt", (-1, 0, 0)), ("tilt2", (0, -1, 0))):
                    q[n] = {"axis": triple([float(v) for v in ax]), "from": -30, "to": 30, "rate": 150, "steps": 30, "tau": 0.22}
                q["vector"] = {"call": "setVector", "per": q["ctl"]["per"], "unsure": True}
            if a["ctl"]:
                first[k] = a["id"]
        T = a.get("tilt")
        if T and T.get("ctl"):
            q["tilt"] = {"axis": triple(T["axis"]), "from": T["from"], "to": T["to"], "rate": T["rate"], "steps": 0, "tau": 0.15, "ctl": connect(T["ctl"], what + ", its angle")}
        acts.append(q)
    C["act"] = acts
    lift = {}
    if R["levF"]:
        P = [p for p in cells_of(model, "levitite")]
        see = R["see"]
        lift["parts"] = [{"force": round(R["levF"], 1), "pexp": 0, "pos": triple(see([sum(p[i] for p in P) / len(P) + 0.5 for i in range(3)]))}] if P else []
    burn = [b for b in R["balloons"] if b["can"]]
    if burn:
        lift["burn"] = [{"id": "balloon%d" % (i + 1), "pos": triple(b["pos"]), "max": round(16.5 * (b.get("set") or b["can"]), 1), "cap": round(min(1, b["volume"] / (b.get("set") or b["can"])), 4), "pexp": 1, "steps": 15, "ctl": connect({"unit": "redstone", "lo": 0, "hi": 15, "pos": b["burners"][0] if len(b["burners"]) == 1 else None, "call": "x"}, "Burners of balloon %d (all %d together)" % (i + 1, len(b["burners"])))} for i, b in enumerate(burn)]
        lift["pos"] = triple(burn[0]["pos"])
    if lift:
        C["lift"] = lift
    if C.get("wings"):
        W = A.get("wings") or []
        from .understand import lift_centre
        at_ = lift_centre(A)      # (each block with what it carries; upright ones carry nothing)
        C["wings"] = dict(C["wings"], area=sum(w["count"] for w in W if w["facing"] in ("up", "down") and (w["lift"] or w["across"])), pos=triple(R["see"](at_)) if at_ else triple((0, 0, 0)))
    N = max(C["mass"], 1) ** (2 / 3)      # drag of plain blocks is not known: the same rule of thumb as suite/hover/mkcraft.lua (a guess)
    D = C.get("drag") or {}
    C["drag"] = {"f": round(D.get("f", 0) + 0.35 * N, 2), "r": round(D.get("r", 0) + 0.5 * N, 2), "u": round(D.get("u", 0) + 0.6 * N, 2)}
    if D.get("pos"):      # where the envelope and the sails brake; plain blocks do it around the centre of mass. Seen in the game: an airship leaned 30 degrees because its balloon brakes two blocks higher up
        k = [D[i] / C["drag"][i] if C["drag"][i] else 0 for i in "fru"]
        C["drag"]["pos"] = {i: round(D["pos"][i] * sum(k) / 3, 3) for i in "fru"}
    return C, wire


def cells_of(model, end):
    from . import scene
    return [p for p, (n, _, _) in scene.cells(model).items() if n.endswith(end)]


# ------------------------------------------------------------------------------------------------ simulated flights
LABEL = {"thrustToWeight": ("Lift", "times its weight"), "ceiling": ("Highest height (Y)", ""), "topSpeed": ("Top speed, worked out", "m/s"), "yaw": ("Turning power", "degrees/s\u00b2"), "busiest": ("Busiest rotor when hovering", "% of its power"),
         "lean": ("Hangs askew by", "degrees"), "balloon": ("Balloon carries", "force"), "levitite": ("Levitite carries", "force"),
         "simSpeed": ("Fastest in the test flights", "m/s"), "simTilt": ("Greatest lean in the test flights", "degrees"), "simSink": ("Touches down with", "m/s"), "simOff": ("Beside the middle of the pad", "blocks"), "pad": ("Landing pad", "blocks wide")}


def plain_numbers(n):
    n = dict(n, **({"busiest": 100 * n["busiest"]} if n.get("busiest") else {}))
    return [{"key": k, "label": LABEL[k][0], "value": "%.3g" % v if abs(v) < 1000 else "%.0f" % v, "unit": LABEL[k][1], "help": ""} for k, v in n.items() if k in LABEL and v]


FLIGHTS = [("First flight", {"track": 1}), ("5 % heavier", {"mass": 1.05, "seed": 2}), ("5 % less thrust", {"thrustAll": 0.95, "seed": 3}), ("Gusts of wind", {"gust": 2, "seed": 4}), ("A slow server", {"late": 1, "pace": 0.7, "seed": 5})]


def lua_exe():
    import shutil
    j = not os.environ.get("PROTOPILOT_LUA_EXE") and shutil.which("luajit")
    return [j] if j else ts.find_lua()


class Flight:
    def __init__(self, lua, d, craft, name, job):
        self.name, self.job, self.seen, self.d = name, job, 0, {}
        fd, self.out = tempfile.mkstemp(suffix=".txt", prefix="pp-hover-")
        cmd = [*lua, str(HERE / "lua" / "hover_flight.lua"), str(d) + os.sep, craft] + ["%s=%s" % kv for kv in job.items()]
        self.p = subprocess.Popen(cmd, stdout=fd, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, **({"preexec_fn": lambda: os.nice(5)} if os.name == "posix" else ts._quiet()))
        os.close(fd)
        self.t0 = time.time()

    def read(self, show=None):
        with open(self.out, "rb") as f:
            f.seek(self.seen)
            b = f.read()
        if self.p.poll() is None:
            b = b[:b.rfind(b"\n") + 1]
        self.seen += len(b)
        pts = []
        for l in b.decode("utf-8", "replace").splitlines():
            if l.startswith("@T "):
                q = l.split()
                try:
                    pts.append([float(v) for v in q[1:9]] + [q[9]])
                except (ValueError, IndexError):
                    pass
            elif l.startswith("@@ ") and "=" in l:
                k, v = l[3:].split("=", 1)
                self.d[k] = v
            elif l.strip():
                self.d["other"] = l[:300]
        if pts and show:
            show(pts)

    def num(self, k):
        try:
            v = float(self.d[k])
            return v if math.isfinite(v) else None
        except (KeyError, ValueError):
            return None

    def end(self):
        if self.p.poll() is None:
            self.p.kill()
            self.p.wait()
            self.d.setdefault("result", "LATE")
        self.read()
        try:
            os.unlink(self.out)
        except OSError:
            pass


WORDS = {"OK": "landed on its pad", "CRASH": "crashed", "REFUSED": "refused to take off", "NO TAKEOFF": "did not leave the ground", "LATE": "did not arrive in time"}


def say(s):
    """The flight program shouts in capitals; here it speaks"""
    s = str(s or "").strip().rstrip(".")
    c = words.core(s)
    if c:
        return c["text"][:1].lower() + c["text"][1:].rstrip(".")
    a, _, b = s.partition(": ")      # "TOO HEAVY: the engines lift only ..."
    return a[:1] + a[1:].lower() + (": " + b if b else "") if a.isupper() else s


def fly(craft, S, progress, show, stop, limit=75, air=None):
    lua, d = lua_exe(), folder()
    jobs = FLIGHTS + ([("With the terrain line at %d" % S["line"], {"line": S["line"], "track": 1, "time": 700, "seed": 6})] if S.get("line") is not None else [])
    if re.search(r'kind = "airship"', craft):      # a balloon goes where the wind goes, and the game has none: only a breath of it
        jobs = [(n, dict(j, gust=0.5) if "gust" in j else j) for n, j in jobs]
    if air:
        from .check import knots
        jobs = [(n, dict(j, air=",".join("%g:%.6g:%.6g" % k for k in knots(air)))) for n, j in jobs]
    fd, path = tempfile.mkstemp(suffix=".txt", prefix="pp-craft-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(craft)
    todo, run, done = list(jobs), [], []
    t0 = time.time()
    try:
        while (todo or run) and not stop():
            tracked = any(r.job.get("track") for r in run)
            while todo and len(run) < 4:
                i = next((i for i, (_, j) in enumerate(todo) if not (tracked and j.get("track"))), None)      # two flights cannot be watched at once
                if i is None:
                    break
                n, j = todo.pop(i)
                tracked = tracked or bool(j.get("track"))
                run.append(Flight(lua, d, path, n, j))
            for r in list(run):
                r.read(show)
                if r.p.poll() is not None or time.time() - r.t0 > limit:
                    r.end()
                    run.remove(r)
                    done.append(r)
                    progress(len(done), len(jobs), "Test flights ...")
                    if r.name == "First flight" and r.d.get("result") == "REFUSED":      # the others would say the same
                        return [r]
            time.sleep(0.05)
            if time.time() - t0 > 2 * limit:
                break
    finally:
        for r in run:
            r.end()
        os.unlink(path)
    order = [n for n, _ in jobs]
    return sorted(done, key=lambda r: order.index(r.name))


PAD = 6      # blocks: farther from the middle than this is not "on its pad" (the limit of this program)


def ask(C, air=None, line=None):
    """The question that the flight program answers before every takeoff, without flying: can it fly this? -> {"why": refusal or None, "warn": [...]}, or None if there is no Lua or no flight program"""
    lua, d = lua_exe(), folder()
    if not (lua and d and (d / "sim.lua").is_file() and C["act"]):
        return None
    job = {"time": 0}
    if line is not None:
        job["line"] = line
    if air:
        from .check import knots
        job["air"] = ",".join("%g:%.6g:%.6g" % k for k in knots(air))
    fd, path = tempfile.mkstemp(suffix=".txt", prefix="pp-craft-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(craft_text(C))
    try:
        r = Flight(lua, d, path, "question", job)
        try:
            r.p.wait(20)
        except subprocess.TimeoutExpired:
            pass
        r.end()
    finally:
        os.unlink(path)
    return heard(r.d) if "TW" in r.d or "why" in r.d else None      # None: it did not get that far


def heard(d):
    return {"why": d.get("why") if d.get("result") == "REFUSED" else None, "warn": [d[k] for k in sorted(d) if k.startswith("warn")]}


def judge(r):
    """-> (did this flight end well?, why not). A soft landing somewhere else is not a success."""
    if r.d.get("result") != "OK":
        return False, re.sub(r"^it was still \w+ after", "it was still in the air after", say(r.d.get("why") or r.d.get("other")))
    off, sink = r.num("off"), r.num("sink")
    if off is None or off > PAD:
        last = [r.d[k].split(":", 1)[-1] for k in sorted(r.d, key=lambda k: int(k[3:]) if k[3:].isdigit() else 0) if re.fullmatch(r"say\d+", k)]
        why = words.way(last)
        return False, "landed %s its pad" % ("%.0f blocks from" % off if off is not None else "beside") + (": " + why if why else "")
    if sink is not None and sink >= 3.5:
        return False, "landed hard, with %.1f m/s" % sink
    return True, ""


def run(C, S, progress, show, stop, flights=True, air=None):
    P, F, FL, N, log = program(), [], [], {}, []
    info = lambda level, text, fix=None: F.append({"level": level, "text": text, "fix": fix})
    if not P:
        info("warn", "The flight program for this kind of aircraft is not complete in this download. The description of your aircraft (/craft.txt) is ready for it.")
    done = []
    if flights and folder() and (folder() / "sim.lua").is_file() and lua_exe() and C["act"]:
        progress(0.05, "First test flight ...")
        done = fly(craft_text(C), S, progress, show, stop, air=air)
    elif not flights:
        info("info", "No test flights were simulated: you switched them off.")
    elif not lua_exe():
        info("info", "No test flights were simulated: that needs a Lua. The program borrows the one inside CC: Tweaked and the Java of your Minecraft launcher, but did not find both on this computer.")
    else:
        info("info", "No test flights were simulated for this aircraft.")
    for r in done:
        ok, why = judge(r)
        FL.append({"name": r.name, "good": ok, "result": WORDS.get(r.d.get("result"), "stopped") + ("" if r.d.get("result") == "OK" or not why else ": " + why), "numbers": []})
        if r.d.get("result") == "OK" and not ok:
            FL[-1]["result"] = why
        log.append("%s: %s" % (r.name, " | ".join("%s=%s" % kv for kv in r.d.items())[:900]))
    good = [r for r, f in zip(done, FL) if f["good"]]
    if good:
        top = lambda k: max((r.num(k) or 0) for r in good)
        N.update(simSpeed=round(top("vmax"), 1), simTilt=round(top("maxTilt"), 1), simSink=round(top("sink"), 1), simOff=round(top("off"), 1))
        c = good[0].num("ceiling")
        if c:
            N["ceiling"] = round(c)
    bad = [f for f in FL if not f["good"]]
    asked = heard(done[0].d) if done else ask(C, air, S.get("line"))
    for w in (asked or {}).get("warn") or []:      # what the core warns of counts also when every flight went well
        c = words.core(w)
        F.append({"level": "warn", "text": c["text"], "fix": c["fix"], "title": c["title"], "core": True} if c else {"level": "warn", "text": say(w) + ".", "fix": None, "core": True})
    if not done:
        v = ("careful", "Worked out, not flown", "The numbers come from its shape alone. Make the first flight low and over open, flat land.")
    elif FL[0]["good"] and not bad:
        v = ("good", "It flies", "All %d simulated flights ended on the pad. The real first flight should still be low and over open, flat land." % len(FL))
    elif FL[0]["good"]:
        v = ("careful", "It flies, with care", "%d of %d simulated flights ended well." % (len(good), len(FL)))
        if len(good) * 2 <= len(FL):      # one calm flight is not enough (the half is a rule of this program)
            v = ("bad", "Not ready to fly yet", "Only %d of %d simulated flights ended on the pad. A little wind or weight is too much for it." % (len(good), len(FL)))
        for f in bad:
            info("warn", "%s: it %s." % (f["name"], f["result"]))
    else:
        v = ("bad", "Not ready to fly yet", "It did not come through its first simulated flight.")
        if done[0].d.get("result") == "REFUSED":
            v = v[:2] + ("The autopilot would refuse to take off with it as it is.",)
        info("error", "It %s." % FL[0]["result"])
    return {"asked": asked, "ok": v[0] in ("good", "careful"), "program": P, "verdict": {"level": v[0], "title": v[1], "text": v[2]}, "numbers": N, "flights": FL, "findings": F, "log": "\n".join(log)}
