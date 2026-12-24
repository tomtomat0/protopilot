"""Runs the real autopilot (fms.lua) in the project's flight simulator (harness.lua) for the tuner.

A "model" here is a plain dict made by tune_model.py. Nothing outside a private temporary folder is written."""
import json, math, os, shutil, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
LUA = os.path.join(HERE, "lua")


def find_files():
    """Where fms.lua, mcdu.lua and the simulator are: in the project (../src, ../tools/sim), else in the download (importer/protopilot,
    importer/ppimport/lua). What is not in the answer was not found."""
    prog = os.path.dirname(HERE)
    root = os.path.dirname(prog)
    places = [d for d in (os.environ.get("PROTOPILOT_LUA"), os.path.join(prog, "protopilot"), os.path.join(root, "src"), os.path.join(root, "protopilot"),
                          os.path.join(root, "tools", "sim"), LUA) if d]
    out = {}
    for n in ("fms.lua", "mcdu.lua", "setup.lua", "startup.lua", "harness.lua", "pp_setup.lua", "pp_flight.lua"):
        for d in places:
            p = os.path.join(d, n)
            if os.path.isfile(p):
                out[n] = p
                break
    return out


def find_lua():
    """The command that starts a Lua script, as a list, or None: a Lua 5.4 (5.3 works too), else the one inside the mod CC: Tweaked (gamelua.py)."""
    from . import gamelua
    if os.environ.get("PROTOPILOT_LUA_EXE") == "java":
        return gamelua.find()
    for n in (os.environ.get("PROTOPILOT_LUA_EXE"), os.path.join(LUA, "lua54.exe" if os.name == "nt" else "lua5.4"), "lua5.4", "lua54", "lua-5.4", "lua", "lua5.3", "lua53"):
        p = n and (n if os.path.isfile(n) else shutil.which(n))
        if not p:
            continue
        try:
            v = subprocess.run([p, "-v"], capture_output=True, text=True, timeout=5, **_quiet())
        except (OSError, subprocess.SubprocessError):
            continue
        if "Lua 5.4" in v.stdout + v.stderr or "Lua 5.3" in v.stdout + v.stderr:
            return [p]
    return gamelua.find()


def _quiet():
    if os.name == "nt":
        return {"creationflags": 0x08000000 | 0x00004000}      # no window, below normal priority
    return {}


def lua(v, ind=""):
    """Python data as Lua text (the way textutils.serialize writes it)."""
    if v is None:
        return "nil"
    if v is True or v is False:
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        if isinstance(v, float) and (math.isnan(v) or math.isinf(v)):
            return "0"
        return repr(v) if isinstance(v, int) else ("%.10g" % v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'
    i2 = ind + "  "
    if isinstance(v, (list, tuple)):
        if not v:
            return "{}"
        if all(isinstance(x, (int, float)) and not isinstance(x, bool) for x in v) and len(v) <= 4:
            return "{ " + ", ".join(lua(x) for x in v) + " }"
        return "{\n" + "".join(i2 + lua(x, i2) + ",\n" for x in v) + ind + "}"
    if not v:
        return "{}"
    o = []
    for k, x in v.items():
        if x is None:
            continue
        key = k if isinstance(k, str) and k.isidentifier() and k not in ("end", "and", "or", "not", "in", "for", "if", "do", "then", "else", "local", "function", "return", "while", "repeat", "until", "nil", "true", "false", "break", "goto", "elseif") else "[" + lua(k) + "]"
        o.append(i2 + key + " = " + lua(x, i2) + ",\n")
    return "{\n" + "".join(o) + ind + "}"


def unlua(s):
    """Lua data text (as the flight computer's files have it) back to Python. Numeric tables 1..n become lists."""
    pos = 0

    def ws():
        nonlocal pos
        while pos < len(s) and (s[pos] in " \t\r\n,;"):
            pos += 1

    def val():
        nonlocal pos
        ws()
        c = s[pos]
        if c == "{":
            pos += 1
            d, n = {}, 0
            while True:
                ws()
                if s[pos] == "}":
                    pos += 1
                    break
                if s[pos] == "[":
                    pos += 1
                    k = val()
                    ws()
                    pos += 1
                    ws()
                    pos += 1      # "]" and "="
                    d[k] = val()
                    continue
                j = pos
                while s[j].isalnum() or s[j] == "_":
                    j += 1
                w = s[pos:j]
                m = j
                while s[m] in " \t\r\n":
                    m += 1
                if w and not w[0].isdigit() and s[m] == "=" and s[m + 1] != "=":
                    pos = m + 1
                    d[w] = val()
                else:
                    n += 1
                    d[n] = val()
            if d and all(isinstance(k, int) for k in d) and sorted(d) == list(range(1, len(d) + 1)):
                return [d[i] for i in range(1, len(d) + 1)]
            return d
        if c in "\"'":
            j = pos + 1
            o = []
            while s[j] != c:
                if s[j] == "\\":
                    j += 1
                    o.append({"n": "\n", "\n": "\n", "t": "\t"}.get(s[j], s[j]))
                else:
                    o.append(s[j])
                j += 1
            pos = j + 1
            return "".join(o)
        j = pos
        while j < len(s) and (s[j].isalnum() or s[j] in "+-._"):
            j += 1
        w = s[pos:j]
        pos = j
        if w in ("true", "false"):
            return w == "true"
        if w == "nil":
            return None
        try:
            return int(w)
        except ValueError:
            return float(w)

    return val()


def _rot(x, z, q):
    for _ in range(q % 4):
        x, z = -z, x
    return x, z


def frame(parts):
    """parts: [(x, y, z as the router counts, f, r, u from the centre of mass)] -> (quarter turns between the router's way of counting and
    "nose towards -x", the router seen from the centre of mass (f, r, u), how badly it fits in blocks). Routers count in their own direction."""
    best = None
    for q in range(4):
        a = [_rot(p[0], p[2], -q) for p in parts]
        cf, cr = [p[3] + x for (x, _), p in zip(a, parts)], [p[4] + z for (_, z), p in zip(a, parts)]
        mf, mr, mu = sum(cf) / len(cf), sum(cr) / len(cr), sum(p[5] - p[1] for p in parts) / len(parts)
        bad = max(max(abs(v - mf) for v in cf), max(abs(v - mr) for v in cr))
        if best is None or bad < best[2] - 1e-6:
            best = (q, [mf, mr, mu], bad)
    return best


def sim_model(m):
    """The numbers of the aircraft in the form of tools/sim/planes60/N.lua"""
    return json.loads(json.dumps(spec_text(m, None, None, True)))


def spec_text(m, files, job, plain=False):
    """The aircraft as harness.lua wants it (nose towards -x), with the files of the flight computer and the orders for this flight."""
    q = m["q"]

    def at(p):
        x, z = _rot(p[0], p[2], -q)
        return [x, p[1], z]
    cf, cr, cu = m["routerFRU"]      # the router seen from the centre of mass: ahead, right, up
    place = [[*w["at"], w["f"], w["r"], w["u"]] for w in m["wheels"] + m["engines"]]
    T = sum(e["T"] for e in m["engines"]) or 1.0
    n = max(len(m["engines"]), 1)
    P = dict(m["P"], mass=m["mass"], thrustMax=T)
    eng = [at(e["at"]) for e in m["engines"]]
    for i, e in enumerate(m["engines"]):
        q_ = e.get("prop")
        if q_:
            eng[i] = {1: eng[i][0], 2: eng[i][1], 3: eng[i][2], "prop": {"F": e["T"], "a": q_["a"], "tau": q_["tau"], "rpm": q_["rpm"], "sign": q_["sign"], "n": q_["n"], "sails": q_["sails"], "ctl": at(e["at"]),
                                                                           **({"at": [at(o[:3]) for o in q_["out"]], "small": q_["small"]} if q_.get("out") else {})}}
    d = {"P": P, "com": [1000, 100, 1000], "fwd": m["fwd"], "rr": [0, 0, -1], "engKN": T / n, "reach": [128],
         "engines": eng, "engShare": [e["T"] * n / T for e in m["engines"]],
         "wheels": [at(w["at"]) for w in m["wheels"]], "surf": [], "router": [-cf, cu, -cr],
         "size": m["size"], "inertia": [m["I"]["pitch"], m["I"]["yaw"], m["I"]["roll"]], "steerInv": m.get("steerInv")}
    if plain:
        d["surf"] = []
        n = {ax: sum(1 for b in m["B"] if ax in b.get("axes", ())) for ax in ("pitch", "roll", "yaw")}
        for b in m["B"]:
            s = dict(zip((1, 2, 3), at(b["pr"])))
            for ax in b.get("axes", ()):
                s[ax] = round(1 / n[ax] * (-1 if ax == "roll" and b.get("r", 0) < 0 else 1), 3)
            d["surf"].append(s)
        return d
    hs = max([0.5] + [abs(e["r"]) for e in m["engines"]])
    air = [{"altitude": a, "value": v, "slope": b} for a, v, b in m.get("air") or []]
    pp = {"air": air or None, "files": files, "job": job, "place": place, "engR": [-e["r"] for e in m["engines"]], "engT": [e["T"] / T for e in m["engines"]],
          "engYaw": math.degrees(T / n * hs / m["I"]["yaw"]) * n / 2, "thrQ": m.get("thrQ", 0), "rollQ": m.get("rollQ", 0), "nb": m.get("nb"),
          "B": [{"at": b["at"], "sides": b["sides"], "dq": b["dq"], "dp": b["dp"], "dr": b["dr"], "dL": b["dL"]} for b in m["B"]]}
    surf = [dict(zip((1, 2, 3), at(b["pr"]))) for b in m["B"]]
    for s in surf:
        s["pitch"] = 1      # (only so that the harness puts a flap bearing there; what it does comes from pp.B)
    d["surf"] = surf
    d["pp"] = pp
    return "return " + lua(d) + "\n"


class Stopped(Exception):
    pass


class Runner:
    """Simulated flights, a few at a time. Every flight is a process of its own with a time limit; stop() ends all of them at once."""

    def __init__(self, stop=None, workers=4, show=None):
        self.show = show
        self.files, self.lua, self.stop = find_files(), find_lua(), stop or (lambda: False)
        self.n, self.dir, self.i, self.lock, self.flown = workers, None, 0, threading.Lock(), 0

    def missing(self):
        if not self.lua:
            return "no Lua was found on this computer, and no CC: Tweaked to borrow one from"
        w = [n for n in ("fms.lua", "harness.lua", "pp_setup.lua", "pp_flight.lua") if n not in self.files]
        return "these files are missing: " + ", ".join(w) if w else None

    def __enter__(self):
        self.dir = tempfile.mkdtemp(prefix="protopilot-")
        return self

    def __exit__(self, *a):
        if not os.environ.get("PP_KEEP"):      # (to look at single flights: PP_KEEP=1)
            shutil.rmtree(self.dir, ignore_errors=True)

    def map(self, jobs, done=None):
        """jobs: list of (model, files, job) -> list of results in the same order. done(k) is told after each one."""
        res, todo, run = [None] * len(jobs), list(range(len(jobs))), {}
        k = 0
        try:
            while todo or run:
                if self.stop():
                    raise Stopped()
                while todo and len(run) < self.n:
                    j = todo.pop(0)
                    run[j] = self._start(*jobs[j])
                time.sleep(0.02)
                for j in list(run):
                    p = run[j]
                    if self.show and p["job"].get("track"):
                        self._watch(p)
                    if p["p"].poll() is None and time.time() < p["end"]:
                        continue
                    res[j] = self._finish(p)
                    del run[j]
                    k += 1
                    if done:
                        done(k)
        finally:
            for p in run.values():
                p["p"].kill()
                p["p"].wait()
                p["out"].close()
        return res

    def _start(self, model, files, job):
        with self.lock:
            self.i += 1
            i = self.i
        spec = os.path.join(self.dir, "plane%d.lua" % i)
        with open(spec, "w", encoding="utf-8", newline="\n") as f:
            f.write(spec_text(model, files, job))
        env = {k: v for k, v in os.environ.items() if k in ("PATH", "SYSTEMROOT", "TEMP", "TMP", "HOME", "LANG")}
        env.update(MEMFS="1", SYNC="1", NO_THRFILE="1", PLANE=spec, SETUP=self.files["pp_setup.lua"], ROUTER=str(model["q"]),
                   SIMDIR=os.path.dirname(self.files["harness.lua"]), MCDU=self.files.get("mcdu.lua", ""), RUD="5")
        cmd = [*self.lua, self.files["harness.lua"], self.files["fms.lua"], self.files["pp_flight.lua"], os.path.join(self.dir, "none")]
        if os.name != "nt" and shutil.which("nice"):
            cmd = ["nice", "-n", "12"] + cmd
        out = open(spec + ".out", "w+b")
        p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT, cwd=self.dir, env=env, **_quiet())
        return {"p": p, "out": out, "end": time.time() + (80 if len(self.lua) == 1 else 200),      # (the engine of the mod is slower)
                 "job": job, "spec": spec}

    def _watch(self, r):
        """What a flight with track = true has written since the last look -> show([[t, x, y, z, speed, pitch, bank, heading, phase], ...])"""
        try:
            with open(r["spec"] + ".out", "rb") as f:
                f.seek(r.get("seen", 0))
                b = f.read()
        except OSError:
            return
        b = b[:b.rfind(b"\n") + 1]
        r["seen"] = r.get("seen", 0) + len(b)
        pts = []
        for l in b.decode("utf-8", "replace").splitlines():
            q = l.split()
            if len(q) == 10 and q[0] == "@T":
                try:
                    pts.append([float(v) for v in q[1:9]] + [q[9]])
                except ValueError:
                    pass
        if pts:
            self.show(pts)

    def _finish(self, r):
        if self.show and r["job"].get("track"):
            self._watch(r)
        late = r["p"].poll() is None
        if late:
            r["p"].kill()
        r["p"].wait()
        r["out"].seek(0)
        text = r["out"].read().decode("utf-8", "replace")
        r["out"].close()
        for f in (r["spec"], r["spec"] + ".out"):
            try:
                if not os.environ.get("PP_KEEP"):
                    os.remove(f)
            except OSError:
                pass
        self.flown += 1
        o = {"result": "LATE" if late else "BROKEN", "files": {}, "msgs": "", "job": r["job"]}
        got = False
        for l in text.splitlines():
            if l.startswith("@@ ") and "=" in l:
                k, v = l[3:].split("=", 1)
                got = True
                try:
                    v = float(v)
                except ValueError:
                    v = {"true": True, "false": False}.get(v, v)
                o[k] = v
            elif l.startswith("@M "):
                o["msgs"] = l[3:]
            elif l.startswith("@F "):
                k, v = l[3:].split(" ", 1)
                o["files"][k] = v.replace("\\\\", "\0").replace("\\n", "\n").replace("\0", "\\")
        if not got:
            o["raw"] = text[-1500:]
        return o
