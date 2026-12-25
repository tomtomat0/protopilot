"""The flight model of an aircraft for the simulator, made from its geometry (tune_aero.py), and what can be said about it without flying.

build() takes everything seen from the centre of mass (f ahead, r right, u up) and gives the "model" that tune_sim.py flies."""
import copy, math

from . import tune_aero as ta
from .tune_sim import frame

G = ta.G
PMID = 0.93      # the air a little above the ground of a normal world (1 at sea level)


def build(mass, I, fixed, flaps, engines, wheels, profile, size, fwd, q, router):
    """fixed: elements that do not move (see tune_aero.forces). flaps: [{at: signal place "x,y,z", pr: [x,y,z] as the peripheral router sees it,
    E: elements, pivot, axis, deg, rpm}]. engines: [{at, f, r, u, T}], wheels: [{at, f, r, u, strength, main}]. q, router: see tune_sim.frame. profile: /aircraft.txt."""
    every = fixed + [e for b in flaps for e in b["E"]]
    b = ta.body(every, mass, I)
    slope = max(b["slope"], 1e-3)
    K0 = max(b["lift"] / ta.L0, 0.02 * slope / ta.KP0)      # (a wing of symmetric sails carries nothing without an angle)
    if b["lift"] < 0:      # more wing blocks face down than up: K0 cannot say that, so the slope is made smaller until the lift 8 degrees nose up is right
        slope = max(slope - (K0 * ta.L0 - b["lift"]) / math.sin(math.radians(8)), 0.02 * slope)
    Ma = b["Ma"] if abs(b["Ma"]) > 1e-5 else 1e-5
    sf = profile.get("surfaces") or {}
    B = []
    for fl in flaps:
        x, y, z = (int(v) for v in fl["at"].split(","))
        mine = [(ax, e) for ax in ("pitch", "roll", "yaw") for e in sf.get(ax) or [] if [e_(e, 0), e_(e, 1), e_(e, 2)] == [x, y, z]]
        if not mine:
            continue
        ef = ta.flap(fl["E"], fl["pivot"], fl["axis"], fl["deg"], I)
        ax, e = mine[0]
        s = 1 if ef[("pitch", "roll", "yaw").index(ax)] >= 0 else -1      # the profile says which way it helps
        sides = [[e["pos"], e["neg"]]]
        for a2, e2 in mine[1:]:
            if {e2["pos"], e2["neg"]} not in [set(v) for v in sides]:      # the other pair of sides the same bearing might listen to
                sides.append([e2["pos"], e2["neg"]] if a2 == ax else [e2["neg"], e2["pos"]] if s * ef[("pitch", "roll", "yaw").index(a2)] < 0 else [e2["pos"], e2["neg"]])
        B.append({"at": fl["at"], "pr": fl["pr"], "sides": sides, "axes": sorted({a for a, _ in mine}), "dq": s * ef[0], "dp": s * ef[1], "dr": s * ef[2], "dL": s * ef[3],
                  "deg": fl["deg"], "f": fl["pivot"][0], "r": fl["pivot"][1], "n": len(fl["E"]), "rpm": fl.get("rpm")})
    T = sum(e["T"] for e in engines)
    gear = profile.get("gearOffset") or 3.0
    mains = [w for w in wheels if w.get("main")] or wheels
    mf = sum(w["f"] for w in mains) / max(len(mains), 1)
    tail = profile.get("steerSign", 1) < 0
    strike = 10.0
    dp = (profile.get("distPark") or {}).get("tail")
    if dp is not None and size["tail"] + mf > 1:
        strike = math.degrees(math.atan(max(dp, 0.1) / (size["tail"] + mf))) + (profile.get("parkPitch") or 0)
    drag = main = 0.0
    for w in wheels:      # WheelMountBlockEntity: rolling drag 0.075 x grip x 20 x (suspension strength, or the mass that rests there if that is less)
        nm = 1 / (1 / mass + w["f"] ** 2 / I["pitch"] + w["r"] ** 2 / I["roll"])
        d = 0.075 * 20 * min(nm, w.get("strength") or 10.0) / mass
        drag, main = drag + d, main + (d if w.get("main") else 0.0)
    rpm = [q["rpm"] for q in B if q.get("rpm")]
    P = {"g": G, "N": max(b["kd"] / 0.0689, 1.0), "K0": K0, "liftS": slope / K0, "pExp": 1, "dragK": ta.UDRAG * mass / 0.9 + b["drag"], "Ma": Ma, "alpha0": b["c0"] / Ma,
         "qDamp": b["qDamp"], "pDamp": b["pDamp"], "elEff": max(sum(abs(q["dq"]) for q in B if "pitch" in q["axes"]), 1e-6), "ailEff": max(sum(abs(q["dp"]) for q in B if "roll" in q["axes"]), 1e-6),
         "actTau": max([0.25] + [q["deg"] / (6.0 * abs(q["rpm"])) for q in B if q.get("rpm")]), "gearY": 63 + gear, "tailStrike": max(strike, 0.6), "gndDrag": max(min(drag, 1.5), 0.03)}
    if main > 0 and all(w.get("u") is not None for w in mains):      # each wheel drags only while it touches, and pulls at its mount, not at the ground
        P["gndMain"], P["gndArm"] = main / drag, max(-sum(w["u"] for w in mains) / len(mains), 0.3)
    return {"mass": mass, "I": I, "fwd": fwd, "q": q, "routerFRU": list(router), "P": P, "B": B, "engines": engines, "wheels": wheels, "size": size, "profile": profile, "tail": tail,
            "thrQ": -math.degrees(sum(e["T"] * e["u"] for e in engines) / I["pitch"]), "rollQ": b["roll0"], "nb": b["nb"], "aero": b, "mainF": mf, "rpm": rpm}


class Missing(Exception):
    """Something without which no flight model can be made; .fix = what to do"""
    def __init__(self, text, fix=None):
        super().__init__(text)
        self.fix = fix


def lua_keys(v):
    """JSON knows only text as names: "1" becomes 1 again, as the flight computer's files need it"""
    if isinstance(v, dict):
        return {int(k) if isinstance(k, str) and k.isdigit() else k: lua_keys(x) for k, x in v.items()}
    return [lua_keys(x) for x in v] if isinstance(v, (list, tuple)) else v


def from_analysis(a):
    """The analysis of analyze.py -> flight model. Uses the places of all wing blocks and flaps in it, not its summary."""
    from .analyze_geo import DIR, right_of
    from .analyze_lift import flap_kind, use
    use(a.get("liftRead"), a.get("liftUnknown"))
    M, com, prof = a.get("mass"), a.get("com"), lua_keys(a.get("profile") or {})
    if not M or not com or not a.get("inertia") or not all(a["inertia"]):
        raise Missing("The weight of this aircraft is not known, so its flight cannot be worked out.")
    F = DIR[a["forward"]]
    R = right_of(F)
    turn = lambda v: (v[0] * F[0] + v[2] * F[2], v[0] * R[0] + v[2] * R[2], v[1])
    see = lambda p: turn([p[i] + 0.5 - com[i] for i in range(3)])
    ix, iy, iz = a["inertia"]
    I = {"pitch": ix, "roll": iz, "yaw": iy} if F[2] else {"pitch": iz, "roll": ix, "yaw": iy}
    note, sf = [], a.get("surfaces") or []

    def elements(cells):
        out = []
        for x, y, z, name, props in cells or []:
            k = flap_kind(name, props)
            if k:
                out.append(see((x, y, z)) + turn(DIR[k[3]]) + tuple(k[:3]))
        return out
    on_flap = {tuple(c[:3]) for s in sf for c in s.get("cells") or []}
    fixed = [see(q) + turn(DIR[w["facing"]]) + (w["lift"], w["across"], w["drag"]) for w in a.get("wings") or [] for q in w["blocks"] if tuple(q) not in on_flap]
    flaps, made = [], {}
    for s in sf:
        E = elements(s.get("cells"))
        if not (s.get("usable") and s.get("group") and E):
            fixed += E
            continue
        axis = turn({"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[s["axis"]])
        rel = [int(v) for v in s["rel"]]
        flaps.append({"at": "%d,%d,%d" % tuple(rel), "pr": s["pr"], "E": E, "pivot": see(s["pos"]), "axis": axis, "deg": min(float(s.get("deg") or 20), 45.0), "rpm": abs(s.get("speed") or 0) or None,
                      "pitch": "pitch" in s["group"]})
        for ax in s["group"]:
            side = (s.get("sides") or {}).get(ax)
            if side:
                made.setdefault(ax, []).append({1: rel[0], 2: rel[1], 3: rel[2], "pos": side, "neg": {"up": "down", "down": "up", "north": "south", "south": "north", "east": "west", "west": "east"}[side],
                                                **({"flap": 0 if len(s["group"]) > 1 else -1 if see(s["pos"])[1] > 0 else 1} if ax == "roll" else {})})
    if a.get("frame") and not a["frame"].get("real", True) or not prof.get("engines"):
        real = False
    else:
        real = all(prof.get(k) for k in ("engines", "mainWheels", "steerWheels", "surfaces"))
    if not prof.get("surfaces"):
        prof["surfaces"] = made
    for ax in ("pitch", "roll", "yaw"):
        prof["surfaces"].setdefault(ax, [])
    eng = [{"at": e["rel"], "f": e["f"], "r": e["r"], "u": e["u"], "T": e["thrust"]} for e in a.get("engines") or [] if e.get("used") and e.get("thrust")]
    whl = [{"at": w["rel"], "f": w["f"], "r": w["r"], "u": w["u"], "strength": w.get("strength"), "main": bool(w.get("main")), "steered": bool(w.get("steered"))} for w in a.get("wheels") or [] if w.get("tire") or not w.get("block")]
    if not whl:
        whl = [{"at": w["rel"], "f": w["f"], "r": w["r"], "u": w["u"], "strength": w.get("strength"), "main": bool(w.get("main")), "steered": bool(w.get("steered"))} for w in a.get("wheels") or []]
    for e in a.get("props") or []:      # one speed controller with the propellers behind it = one engine
        if e.get("used") and e.get("thrust"):
            eng.append({"at": e["rel"], "f": e["f"], "r": e["r"], "u": e["u"], "T": e["thrust"], "prop": {"a": e["a"], "tau": e["tau"], "rpm": abs(e["rpm"]), "sign": -1 if e["rpm"] < 0 else 1, "n": e["n"], "sails": e["sails"], "out": e.get("out"), "small": not e.get("big", True),
                                                                                                            "call": e["call"], "kind": "Create_RotationSpeedController" if e["control"] == "speed controller" else None}})
    if any(e.get("prop") for e in eng) and not prof.get("engines"):
        prof["engines"] = [{1: e["at"][0], 2: e["at"][1], 3: e["at"][2], "prop": {"ctl": {"per": {"router": e["at"]}, "call": e["prop"]["call"], "hi": e["prop"]["rpm"] * e["prop"]["sign"], "unit": "rpm", "kind": e["prop"]["kind"]},
                            "F": round(e["T"], 1), "a": e["prop"]["a"], "tau": e["prop"]["tau"], "n": e["prop"]["n"], "sails": e["prop"]["sails"], "r": round(e["r"], 1), **({"out": [{1: o[0], 2: o[1], 3: o[2], "r": o[3]} for o in e["prop"]["out"]]} if e["prop"].get("out") else {})}} for e in eng if e.get("prop")]
    prof.setdefault("engines", [e["at"] for e in eng])
    prof.setdefault("mainWheels", [w["at"] for w in whl if w["main"]])
    prof.setdefault("steerWheels", [w["at"] for w in whl if w["steered"]])
    if prof["steerWheels"]:
        prof.setdefault("noseWheel", prof["steerWheels"][0])
    prof.setdefault("rrOff", [0, 0, -1])
    prof.setdefault("wheelBrakes", False)
    size = {k: float((a.get("size") or {}).get(k) or 3.0) for k in ("span", "tail", "tailH", "nose", "noseH", "tipH")}
    places = [(*e["at"], e["f"], e["r"], e["u"]) for e in whl + eng]
    if places:
        q, router, bad = frame(places)
    else:
        q, router = 0, [0.0, 0.0, 0.0]
    m = build(M, I, fixed, flaps, eng, whl, prof, size, {"west": 0, "south": 1, "east": 2, "north": 3}[a["forward"]], q, router)
    if m["aero"]["lift"] < 0 and m["aero"]["lift"] + m["aero"]["slope"] * math.sin(math.radians(8)) <= 0 and not a.get("liftOpen"):      # (more wing in the model would promise a flight that cannot be)
        raise Missing("Its wing blocks push it down more than they carry, so no flight can be worked out.", "Turn the wing blocks that face down.")
    st = a.get("stand") or {}
    if st.get("tailStrike"):
        m["P"]["tailStrike"] = max(float(st["tailStrike"]), 0.6)
    m["real"], m["notes"] = real, note
    m["ab"], m["ab0"], m["liftOpen"] = wing_law(a, fixed, flaps, I), (m["P"]["K0"], m["P"]["liftS"]), bool(a.get("liftOpen"))
    lost = a.get("aero") or {}
    if lost.get("liftB") and abs(m["aero"]["slope"] / lost["liftB"] - 1) > 0.15:
        note.append("lift: %.0f here, %.0f in the analysis (some moving parts are not flaps the autopilot can use)" % (m["aero"]["slope"], lost["liftB"]))
    return m


S9 = math.sin(math.radians(9))
K9 = 0.475 + 0.75 * S9      # what the autopilot counts as 1 x its lift number: an ordinary sail 9 degrees nose up


def wing_law(a, fixed, flaps, I):
    """[a, b]: lift = pressure x speed x (a + b sin(angle)), how the whole aircraft carries when the elevator holds the nose. None: every wing is an ordinary one
    that looks up, and the autopilot's own numbers are right."""
    flat = [w for w in a.get("wings") or [] if w["facing"] in ("up", "down") and (w["lift"] or w["across"])]
    if not flat or all(w["facing"] == "up" and abs(w["lift"] * 0.75 - w["across"] * 0.475) < 1e-6 for w in flat):
        return None
    lift = [q for q in flaps if q.get("pitch")]
    rest = fixed + [e for q in flaps if q not in lift for e in q["E"]]
    sign = [1 if ta.flap(q["E"], q["pivot"], q["axis"], 10, I)[0] >= 0 else -1 for q in lift]

    def carry(deg):
        r = math.radians(deg)

        def at(d):
            E = rest + [e for q, s in zip(lift, sign) for e in ta.turned(q["E"], q["pivot"], q["axis"], s * max(min(d, q["deg"]), -q["deg"]))]
            f = ta.forces(E, math.cos(r), 0.0, -math.sin(r))
            return f[2] * math.cos(r) + f[0] * math.sin(r), f[3]
        lo, hi = -45.0, 45.0
        for _ in range(30 if lift else 0):
            mid = (lo + hi) / 2
            lo, hi = (lo, mid) if at(mid)[1] > 0 else (mid, hi)
        return at((lo + hi) / 2)[0]
    k1, k9 = carry(1), carry(9)
    if k9 <= 0 or k9 <= k1:
        return None
    s1 = math.sin(math.radians(1))
    B = (k9 - k1) / (S9 - s1)
    A0 = max(k9 - B * S9, 0.0)
    return [A0, (k9 - A0) / S9]


def seen(m):
    """(A, B, N) as the autopilot counts it: lift = pressure x speed x N x (A + B sin(angle)), with A + B sin 9 = 0.592 as ordinary sails have it. None: see wing_law"""
    if not m.get("ab"):
        return None
    P = m["P"]
    k, s = m["ab0"]      # (wing blocks added to try something, or a model with a little less lift)
    a, b = max(m["ab"][0] + ta.L0 * (P["K0"] - k), 0.0), m["ab"][1] + P["K0"] * P["liftS"] - k * s
    n = (a + b * S9) / K9
    return a / n, b / n, n


def e_(e, i):
    """x, y, z of a profile entry: a Lua table with places and names is a dict with the keys 1, 2, 3 or "1", "2", "3" (or a plain list)"""
    if isinstance(e, dict):
        return e.get(i + 1, e.get(str(i + 1)))
    return e[i]


def vary(m, lift=1.0, drag=1.0, control=1.0, thrust=1.0, stable=1.0):
    """The same aircraft with the model off by some percent (nobody knows it exactly)."""
    m = copy.deepcopy(m)
    P = m["P"]
    P["K0"] *= lift
    P["N"] *= drag
    P["dragK"] *= drag
    P["gndDrag"] *= drag
    P["elEff"] *= control
    P["ailEff"] *= control
    P["Ma"] *= stable
    for b in m["B"]:
        for k in ("dq", "dp", "dr", "dL"):
            b[k] *= control
    for e in m["engines"]:
        e["T"] *= thrust
    m["thrQ"] *= thrust
    return m


# ------------------------------------------------------------------------------------------------ what paper and pencil say
# Sable's normal air: (height, pressure, slope)
NORMAL = [(-38.366277, 1.5, -0.006), (63.0, 1.0, -0.004), (263.0, 0.449329, -0.001797), (280.0, 0.41979, -0.001679), (320.0, 0.0, -0.02099)]


def set_air(m, air):
    """air: the world's own curve {name, base, gravity, points: [{altitude, value, slope}]}, None = the normal one"""
    if air and len(air.get("points") or []) > 1:
        b = float(air.get("base") or 1.0)
        m["air"] = [(float(q["altitude"]), b * float(q["value"]), b * float(q.get("slope") or 0)) for q in air["points"]]
        if air.get("gravity"):
            m["P"]["g"] = float(air["gravity"])
        m["p0"] = pressure(m, 68)
    return m


def pressure(m, y):
    """Air pressure at that height (cubic curve between the points, as the game works it out)"""
    L = m.get("air") or NORMAL
    if y <= L[0][0]:
        return L[0][1]
    for (a, v, s), (b, w, r) in zip(L, L[1:]):
        if y <= b:
            h = b - a
            t = (y - a) / h
            return max(0.0, (2 * t ** 3 - 3 * t * t + 1) * v + (t ** 3 - 2 * t * t + t) * h * s + (3 * t * t - 2 * t ** 3) * w + (t ** 3 - t * t) * h * r)
    return L[-1][1]


def dens(m):
    """The air just above a runway"""
    return m.get("p0") or 0.97


def grav(m):
    return m["P"].get("g") or G


def level_speed(m, alpha, p=None):
    """Speed at which the wings carry the weight at that angle (degrees)."""
    P = m["P"]
    k = (p or dens(m)) * P["K0"] * (ta.L0 + P.get("liftS", 0.75) * math.sin(math.radians(alpha)))
    return m["mass"] * grav(m) / k if k > 1e-6 else 1e9


def level_drag(m, V, p=0.95):
    """Thrust it takes to fly level at that speed (drag of the lift included)."""
    P = m["P"]
    s = (m["mass"] * grav(m) / (p * P["K0"] * V) - ta.L0) / P.get("liftS", 0.75)
    return V * p * (0.0689 * P["N"] + P["dragK"]) + m["mass"] * grav(m) * max(min(s, 0.5), -0.3)


def thrust(m, V=0.0, p=1.0):
    """What all engines give together at that speed. Propellers: less the faster it flies, and less in thin air (F x p x (1 - V/a))."""
    return sum(e["T"] * (p * max(1.0 - V / e["prop"]["a"], 0.0) if e.get("prop") else 1.0) for e in m["engines"])


def propellers(m):
    return any(e.get("prop") for e in m["engines"])


def climb(m, V, p=None):
    """Steepest climb at that speed (degrees) with full power"""
    p = p or dens(m)
    return math.degrees(math.asin(max(-1.0, min(1.0, (thrust(m, V, p) - level_drag(m, V, p)) / (m["mass"] * grav(m))))))


def ground_top(m):
    """Fastest it can roll at full power."""
    P = m["P"]
    T = sum(e["T"] for e in m["engines"])
    if propellers(m):
        d = P["gndDrag"] * m["mass"] + dens(m) * (0.0689 * P["N"] + P["dragK"])
        lo, hi = 0.0, 1000.0
        for _ in range(40):
            V = (lo + hi) / 2
            lo, hi = (V, hi) if thrust(m, V, dens(m)) > d * V else (lo, V)
        return lo
    d = (P["gndDrag"] * m["mass"]) + dens(m) * (0.0689 * P["N"] + P["dragK"])
    return T / d if d > 0 else 1e9


def air_top(m, p=0.75):
    """Fastest level flight at full power (drag of the lift included)."""
    P = m["P"]
    T = sum(e["T"] for e in m["engines"])
    lo, hi = 1.0, 1000.0
    for _ in range(40):
        V = (lo + hi) / 2
        need = V * p * (0.0689 * P["N"] + P["dragK"])
        s = (m["mass"] * grav(m) / (p * P["K0"] * V) - ta.L0) / P.get("liftS", 0.75)      # sine of the angle it needs
        need += m["mass"] * grav(m) * max(min(s, 0.5), -0.3) if s > -0.6 else 1e9
        if propellers(m):      # (too slow to be carried is no level flight either: the fastest speed that works, from above)
            T = thrust(m, V, p)
        lo, hi = (V, hi) if T > need else (lo, V)
    if propellers(m):
        best, v = 0.0, 1.0
        while v < 250:
            if s_ok(m, v, p) and thrust(m, v, p) > level_drag(m, v, p):
                best = v
            v += 1.0
        return best
    return lo


def s_ok(m, V, p):
    """Is it carried at that speed without a steeper angle than 15 degrees?"""
    return level_speed(m, 15.0, p) <= V


def rot_speed(m, aft=None, control=1.0):
    """The speed at which the elevator can lift the nose off its wheel: the weight left on the main wheels (behind the balance point) and
    their drag hold it down (the ground model of tools/sim/harness.lua, measured with the owner's plane)."""
    P = m["P"]
    if m["tail"]:
        return 0.0
    aft = -m["mainF"] if aft is None else aft
    k2, h, a0 = m["I"]["pitch"] / m["mass"], max(P["gearY"] - 63, 0.5), max(m["profile"].get("parkPitch") or 0, 0)
    V, last = 5.0, 0.0
    top = min(1.3 * level_speed(m, a0), 400.0)      # (without wings it would count for ever)
    while V < top:
        vp = V * dens(m)
        n = max(grav(m) - vp * P["K0"] * (ta.L0 + P.get("liftS", 0.75) * math.sin(math.radians(a0))) / m["mass"], 0)
        up = (P["elEff"] * control - P["Ma"] * (a0 - P["alpha0"])) * vp + (m["thrQ"] if "gndArm" in P else min(m["thrQ"], 0))
        if up < math.degrees(aft * n + P.get("gndArm", h) * min(P["gndDrag"] * V, 5.5 * n)) / k2 + 0.3:
            last = V
        V += 1
    return last + 1 if last < top - 1 else 400.0


def quick(m):
    """Numbers and plain checks before any simulated flight."""
    P, k = m["P"], {}
    aLift = min(P["tailStrike"] - 1.0, 8.0) if not m["tail"] else max(m["profile"].get("parkPitch") or 4, 2)
    k["alphaLift"] = max(aLift, 0.5) if m["wheels"] else 8.0      # (without wheels nobody knows yet when the tail touches)
    k["vLift"] = level_speed(m, k["alphaLift"])
    k["vStall"] = level_speed(m, 15.0)
    k["vGround"], k["vTop"] = ground_top(m), air_top(m)
    T = sum(e["T"] for e in m["engines"])
    k["thrustWeight"] = T / (m["mass"] * grav(m))
    k["needThrust"] = max(1.0, 1.25 * k["vLift"] / max(k["vGround"], 1e-6)) if T else None
    k["margin"] = P["Ma"] * m["I"]["pitch"] / max(P["K0"] * P.get("liftS", 0.75), 1e-6)      # how many blocks the balance point lies ahead of the point where the wings carry
    v = max(k["vLift"], 5)
    k["nose"], k["rollRate"] = P["elEff"] * v, P["ailEff"] * v / max(P["pDamp"], 0.02)      # deg/s2 with the elevator full up; deg/s with the ailerons full
    # angles of attack the elevator can hold with a third of its travel left
    if P["elEff"] > 1e-5 and P["Ma"] > 1e-5:
        k["aMax"], k["aMin"] = P["alpha0"] + 0.67 * P["elEff"] / P["Ma"], P["alpha0"] - 0.67 * P["elEff"] / P["Ma"]
    k["mainAft"], k["vRot"] = -m["mainF"], rot_speed(m)
    k["vFly"] = max(k["vLift"], min(k["vRot"], level_speed(m, max(m["profile"].get("parkPitch") or 0, 0))))
    # springs of the wheels: 400 x strength x 0.65 at the most each
    cap = 0.0
    for w in m["wheels"]:
        nm = 1 / (1 / m["mass"] + w["f"] ** 2 / m["I"]["pitch"] + w["r"] ** 2 / m["I"]["roll"])
        cap += 400 * 0.65 * min(nm, w.get("strength") or 10.0)
    k["wheelLoad"] = m["mass"] * grav(m) / cap if cap else None
    return k
