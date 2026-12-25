"""What is wrong with an aircraft and what to change, in blocks: worked out with the formulas of tune_model.py, then tried in the simulator."""
import copy, math

from . import tune_aero as ta
from .tune_model import climb, dens, grav, ground_top, level_speed, propellers, quick, rot_speed, thrust
from .tune_sim import _rot

FAST, TOOFAST = 115.0, 150.0      # lift-off speeds: hard to handle on normal runways / more than the autopilot waits for on a first flight


def n_(x, one, many=None):
    x = int(math.ceil(x - 1e-9))
    return "%d %s" % (x, one if x == 1 else many or one + "s")


# ------------------------------------------------------------------------------------------------ changing the aircraft
def move_wheels(m, d):
    """The main wheels d blocks forward (negative: backward)."""
    m = copy.deepcopy(m)
    d = int(round(d))
    for w in m["wheels"]:
        if w.get("main"):
            w["f"] += d
            x, z = _rot(w["at"][0], w["at"][2], -m["q"])
            x, z = _rot(x - d, z, m["q"])
            old, w["at"] = list(w["at"]), [x, w["at"][1], z]
            for k in ("mainWheels", "steerWheels"):
                m["profile"][k] = [w["at"] if _xyz(v) == old else v for v in m["profile"].get(k) or []]
    m["mainF"] += d
    return m


def nose_wheel(m, aft=2.0):
    """The same wheels the other way round: the tail wheel under the nose, the main wheels `aft` blocks behind the balance point, all legs equally long."""
    m = copy.deepcopy(m)
    m = move_wheels(m, -int(math.ceil(m["mainF"] + aft - 1e-9)))
    mains = [w for w in m["wheels"] if w.get("main")]
    u, y = sum(w["u"] for w in mains) / len(mains), mains[0]["at"][1]
    for w in m["wheels"]:
        if not w.get("main"):
            d = int(round(0.6 * m["size"]["nose"] - w["f"]))
            x, z = _rot(w["at"][0], w["at"][2], -m["q"])
            x, z = _rot(x - d, z, m["q"])
            old, w["at"] = list(w["at"]), [x, y, z]
            w["f"], w["u"] = w["f"] + d, u
            m["profile"]["steerWheels"] = [w["at"] if _xyz(v) == old else v for v in m["profile"].get("steerWheels") or []]
            if _xyz(m["profile"].get("noseWheel") or old) == old:
                m["profile"]["noseWheel"] = w["at"]
    m["tail"], m["profile"]["steerSign"], m["profile"]["parkPitch"] = False, 1, 0.0
    dp = (m["profile"].get("distPark") or {}).get("tail")
    if dp is not None and m["size"]["tail"] + m["mainF"] > 1:
        m["P"]["tailStrike"] = max(math.degrees(math.atan(max(dp, 0.1) / (m["size"]["tail"] + m["mainF"]))), 0.6)
    return m


def _xyz(v):
    return [v.get(i, v.get(str(i))) for i in (1, 2, 3)] if isinstance(v, dict) else list(v)[:3]


def add_wings(m, each):
    """That many more sail or wing blocks on each side, at the height and place of the balance point."""
    m = copy.deepcopy(m)
    P, S = m["P"], 0.75
    k0, ls = P["K0"], P.get("liftS", S)
    P["K0"] = k0 + 2 * each
    P["liftS"] = (k0 * ls + 2 * each * S) / P["K0"]
    P["N"] += 2 * each
    f = P["K0"] / k0
    P["pDamp"] = 0.09 + (P["pDamp"] - 0.09) * f
    return m


def tail_block(m, deg=20.0, press=1.0):
    """What one symmetric sail does at the end of the tail: elevator (deg/s2 per speed), steadiness, damping"""
    f, I = max(m["size"]["tail"] - 1, 2.0), m["I"]["pitch"]
    return (math.degrees(1.75 * math.sin(math.radians(deg)) * math.cos(math.radians(deg)) * f / I), 1.75 * f / I, 1.75 * f * f / I * 0.93)


def add_elevator(m, n):
    """n more elevator blocks (symmetric sails) at the end of the tail."""
    m = copy.deepcopy(m)
    a, b, c = tail_block(m)
    P = m["P"]
    pit = [q for q in m["B"] if "pitch" in q["axes"]]
    old = sum(q["dq"] for q in pit)
    if not pit:      # none at all: one new flap, two blocks behind everything else
        x, z = _rot(-m["routerFRU"][0] * -1 + m["size"]["tail"], 0, m["q"])
        x, z = int(round(x)), int(round(z))
        rr = _xyz(m["profile"].get("rrOff") or [0, 0, 0])
        at = [x - rr[0], 1 - rr[1], z - rr[2]]
        m["B"].append({"at": "%d,%d,%d" % tuple(at), "pr": [x, 1, z], "sides": [["up", "down"]], "axes": ["pitch"], "dq": 0.0, "dp": 0.0, "dr": 0.0, "dL": 0.0, "deg": 20.0,
                       "f": -m["size"]["tail"], "r": 0.0, "n": 0, "rpm": None})
        sf = m["profile"].setdefault("surfaces", {})
        sf["pitch"] = [{1: at[0], 2: at[1], 3: at[2], "pos": "up", "neg": "down"}]
        pit = [m["B"][-1]]
    for q in pit:
        q["dq"] += a * n / len(pit)
        q["dL"] -= 0.56 * n / len(pit)
        q["n"] += n / len(pit)
    P["elEff"] = old + a * n
    c0 = P["Ma"] * P["alpha0"]
    P["Ma"] += b * n
    P["alpha0"] = c0 / P["Ma"] if abs(P["Ma"]) > 1e-6 else 0
    P["qDamp"] += c * n
    P["N"] += n
    P["liftS"] = P.get("liftS", 0.75) + 1.75 * n / P["K0"]
    return m


def add_ailerons(m, each):
    """A flap with that many symmetric sails near each wing tip."""
    m = copy.deepcopy(m)
    r = max(m["size"]["span"] - 4, 2.0)
    a = math.degrees(1.75 * 0.32 * r / m["I"]["roll"]) * each
    rr, sf = _xyz(m["profile"].get("rrOff") or [0, 0, 0]), m["profile"].setdefault("surfaces", {})
    sf["roll"] = []
    for s in (1, -1):
        x, z = _rot(round(m["routerFRU"][0]), round(s * r - m["routerFRU"][1]), m["q"])
        at = [int(x) - rr[0], 2 - rr[1], int(z) - rr[2]]
        m["B"].append({"at": "%d,%d,%d" % tuple(at), "pr": [int(x), 2, int(z)], "sides": [["up", "down"]], "axes": ["roll"], "dq": 0.0, "dp": s * a, "dr": 0.0, "dL": s * 0.56 * each, "deg": 20.0, "f": 0.0, "r": s * r, "n": each, "rpm": None})
        sf["roll"].append({1: at[0], 2: at[1], 3: at[2], "pos": "up" if s > 0 else "down", "neg": "down" if s > 0 else "up", "flap": -s})
    m["P"]["ailEff"] = 2 * a
    m["P"]["pDamp"] += 2 * each * 1.75 * r * r / m["I"]["roll"] * 0.93
    return m


def more_control(m, ax, f):
    m = copy.deepcopy(m)
    for q in m["B"]:
        if ax in q["axes"]:
            for k in ("dq", "dp", "dr", "dL"):
                q[k] *= f
            q["n"] *= f
    k = {"pitch": "elEff", "roll": "ailEff"}.get(ax)
    if k:
        m["P"][k] *= f
    return m


def more_thrust(m, f):
    m = copy.deepcopy(m)
    for e in m["engines"]:
        e["T"] *= f
        if e.get("prop") and e["prop"]["sails"] > 1:      # more sails: thrust like sails^1.5, and it still pushes at a higher speed (like the root of the sails)
            q = e["prop"]
            q["sails"], q["a"] = round(q["sails"] * f ** (2 / 3)), q["a"] * f ** (1 / 3)
            q["tau"] *= f ** (1 / 3)
    for e in (m["profile"].get("engines") or []) if any(q.get("prop") for q in m["engines"]) else []:
        q = e["prop"]
        q["F"] *= f
        if q["sails"] > 1:
            q["sails"], q["a"], q["tau"] = round(q["sails"] * f ** (2 / 3)), q["a"] * f ** (1 / 3), q["tau"] * f ** (1 / 3)
    m["thrQ"] *= f
    return m


# ------------------------------------------------------------------------------------------------ how much of a change
def wings_for(m, V, alpha):
    """Wing blocks to add on each side so that it is carried at speed V."""
    P = m["P"]
    need = m["mass"] * grav(m) / (dens(m) * V)
    s = math.sin(math.radians(alpha))
    return max(0, math.ceil((need - P["K0"] * (ta.L0 + P.get("liftS", 0.75) * s)) / (ta.L0 + 0.75 * s) / 2))


def aft_max(m, V, control=0.8):
    """How far behind the balance point the main wheels may stand so that the nose comes up at speed V."""
    lo, hi = 0.0, 30.0
    if rot_speed(m, 0.0, control) > V:
        return None
    for _ in range(12):
        c = (lo + hi) / 2
        lo, hi = (c, hi) if rot_speed(m, c, control) <= V else (lo, c)
    return lo


def tail_need(m):
    """Tail wheel: how strong the elevator must be (times the present one) to hold the tail down until the plane flies. The wheels pull at their hubs, far
    under the balance point, as hard as their springs are strong, whatever weight is on them (WheelMountBlockEntity), and that lifts the tail; the weight
    behind them holds it down, but the wings take that away as the speed grows. (33 made-up aircraft: up to 1.6 they fly, from 2.2 on they do not. Main wheels
    further ahead do not help: when the wings carry the plane there is no weight left on them, but the drag stays.)"""
    P = m["P"]
    k2, a0 = m["I"]["pitch"] / m["mass"], m["profile"].get("parkPitch") or 0
    h = max(P["gearY"] - 63 - (m["profile"].get("wheelPark") or 1.25), 0.3)
    d, V0, worst, V = m["mainF"] + h * math.sin(math.radians(a0)), min(level_speed(m, a0), 400.0), 0.0, 10.0
    hold = math.radians((P["elEff"] - P["Ma"] * (a0 - P["alpha0"])) * dens(m) + min(m["thrQ"], 0) / max(0.9 * V0, 10)) * k2
    while V < 0.9 * V0:
        worst = max(worst, h * P["gndDrag"] - d * grav(m) * (1 - V / V0) / V)
        V += 2
    return worst / hold if hold > 1e-6 else (99.0 if worst > 0 else 0.0)


def elevator_for(m, V):
    """Elevator strength (times the present one) with which the nose comes up at speed V and the wings can be held at 7 degrees."""
    P = m["P"]
    for f in (1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5, 6, 8, 10, 14, 20, 30, 50):
        if P["elEff"] * f < 1e-4:
            continue
        if (m["tail"] or rot_speed(m, None, 0.8 * f) <= V) and P["alpha0"] + 0.67 * P["elEff"] * f / max(P["Ma"], 1e-5) >= 7:
            return f
    return None


def ail_for(m, V):
    """Sails on each aileron for about 8 degrees of roll per second"""
    n = 1
    while n < 300:
        P = add_ailerons(m, n)["P"]
        if P["ailEff"] * V / P["pDamp"] >= 8:
            break
        n += 1
    return n


def hops(m):
    """Weak engines, nose wheel: does it fly off once the nose is up? Then the wings carry more, the nose wheel does not brake any more, and the dampers of the main
    wheels push it up (WheelMountBlockEntity: 10 x strength for each m/s across the wheel, the drag is 1.5 x). The real airliner with 1.4 times its weight in thrust: off at 58 m/s"""
    P, T = m["P"], sum(e["T"] for e in m["engines"])
    if m["tail"] or propellers(m) or not P.get("gndMain") or rot_speed(m) > 0.97 * ground_top(m):
        return False
    s, wh, W = math.sin(math.radians(min(max(P["tailStrike"] - 0.5, 0.5), 8.0))), P["gndMain"] * P["gndDrag"], m["mass"] * grav(m)
    air = dens(m) * (0.0689 * P["N"] + P["dragK"])
    V = T / (wh * m["mass"] + air)
    return (dens(m) * P["K0"] * (ta.L0 + P.get("liftS", 0.75) * s) + m["mass"] * wh / 0.15 * s) * V + T * s > 1.1 * W and T / air > 1.15 * level_speed(m, 6.0)


def weak_propellers(m, k, V, find, todo):
    """Is there enough push left at flying speed? It has to roll faster than it lifts off, and to climb about 3 degrees."""
    def ok(q):
        return ground_top(q) > 1.15 * V and max(climb(q, V * s) for s in (1.1, 1.25, 1.4)) > 3
    if ok(m):
        return
    f = 1.1
    while f < 30 and not ok(more_thrust(m, f)):
        f *= 1.07
    q = more_thrust(m, f)
    e, g = m["engines"][0]["prop"], q["engines"][0]["prop"]
    a = max(x["prop"]["a"] for x in m["engines"])
    fix = "%.0f sails on each propeller instead of %.0f would do" % (g["sails"], e["sails"]) if e["sails"] > 1 else "about %.0f propellers instead of %.0f, or a propeller bearing with sails" % (math.ceil(sum(x["prop"]["n"] for x in m["engines"]) * f), sum(x["prop"]["n"] for x in m["engines"]))
    find("error", "The propellers are too weak: it has to fly at about %d m/s, and there they push with only %d (standing still %d; at %d m/s nothing is left)." % (1.2 * V, thrust(m, 1.2 * V, dens(m)), thrust(m), a),
         "More sails%s: %s. Lighter, or more wing, helps as well." % ("" if e["rpm"] > 250 else ", or a higher speed (now %d rpm)" % e["rpm"], fix) if f < 30 else "Lighter, more wing, and many more sails.")
    todo.append(("thrust", f))


def look(m, find):
    """Plain checks before any flight. find(level, text, fix) takes them; returns (numbers, repairs): repairs = [(kind, amount)] to be tried."""
    P, todo = m["P"], []
    k = quick(m)
    T = sum(e["T"] for e in m["engines"])
    if not m["engines"] or T <= 0:
        find("error", "It has no engine that the autopilot can use.", "Add at least one thruster that pushes to the back, or a propeller with a Rotation Speed Controller.")
        return k, todo
    if P["K0"] * (ta.L0 + P.get("liftS", 0.75) * 0.14) < 1:
        find("error", "It has no wings: nothing on it lifts.", "Add sails or wing blocks that lie flat, about %s on each side." % n_(wings_for(m, 80, 6), "block"))
        todo.append(("wings", wings_for(m, 80, 6)))
    pit, rol, yaw = ([q for q in m["B"] if a in q["axes"]] for a in ("pitch", "roll", "yaw"))
    V, al = k["vLift"], min(k["alphaLift"], 6.0)
    if V > TOOFAST:
        n = wings_for(m, 95, al)
        find("error", "It is too heavy for its wings: it would only lift off at %d m/s." % V,
             "Add %s on each side (sails or wing blocks lying flat, around the balance point), or make it %d %% lighter. Then it lifts off at about 95." % (n_(n, "more wing block"), round(100 * (1 - 95 / level_speed(m, al)))))
        todo.append(("wings", n))
    elif V > FAST:
        find("warn", "It needs a lot of speed to lift off: about %d m/s. Runways must be long." % V,
             "With %s on each side it would be about 90." % n_(wings_for(m, 90, al), "more wing block"))
    Vt = min(V, 95.0) if todo else V
    if not pit:
        a, b, _ = tail_block(m)
        one = max(0.0072 * 40 / max(Vt, 20), 0.02)      # a degree and more per second, every second, for each block per second
        n = one / a
        near = apply(m, todo)
        if not m["tail"] and -m["mainF"] > 4:      # (the wheels are too far back as well: that is said below)
            near = move_wheels(near, int(-m["mainF"] - 3))
        while n < 2000 and rot_speed(add_elevator(near, n), None, 0.8) > Vt:
            n *= 1.25
        n = 2 * math.ceil(n / 2)
        find("error", "It has no elevator (the flap at the tail that moves the nose up and down), so it cannot take off or land.",
             "Build a flap bearing at the tail with about %d symmetric sails lying flat, half of them on each side." % n)
        todo.append(("newelevator", n))
    m2 = apply(m, todo)
    if pit and not m["tail"]:
        rv = rot_speed(m2, None, 0.8)
        if rv > 1.3 * Vt or P["alpha0"] + 0.67 * P["elEff"] / max(P["Ma"], 1e-5) < 4:
            f = elevator_for(m2, Vt)
            if f and f > 1:
                blocks = sum(q["n"] for q in pit)
                todo.append(("elevator", f))
                find("warn", "The elevator is weak for this aircraft: %s." % ("it lifts the nose only at %d m/s" % rv if rv < 399 else "it cannot lift the nose off the runway"),
                     "Make the elevator %.1f times as big%s." % (f, " (about %s more)" % n_(blocks * (f - 1), "block") if blocks >= 1 else ""))
    if not rol:
        find("error", "It has no ailerons (the flaps on the wings that make it roll), so it cannot turn.", "Build a flap bearing near each wing tip with %d symmetric sails lying flat on it." % ail_for(m, Vt))
        todo.append(("newaileron", ail_for(m, Vt)))
    elif P["ailEff"] * max(Vt, 5) / max(P["pDamp"], 0.02) < 2.5:
        find("warn", "The ailerons are weak: it rolls only %.1f degrees per second, turns become very wide." % (P["ailEff"] * Vt / P["pDamp"]), "Make them bigger, or move them further out.")
    if not yaw and m["nb"] < 0.01:      # (tried with fins of every size: below this it crashes in still air)
        n = math.ceil((0.015 - m["nb"]) * m["I"]["yaw"] / (1.75 * max(m["size"]["tail"] - 1, 2.0)))
        find("error", "It has no fin or rudder big enough to hold its nose straight: in the air it swings sideways and crashes.", "Put %s upright at the end of the tail, as a fin or on the rudder's flap bearing." % n_(n, "symmetric sail"))
    elif not yaw:
        find("info", "It has no rudder. It flies without one, but landings in wind are less exact%s." % (" and it cannot keep straight when an engine stops" if len(m["engines"]) > 1 else ""), None)
    # wheels
    mains = [w for w in m["wheels"] if w.get("main")]
    if len(m["wheels"]) < 3 or not mains:
        find("error" if not m["wheels"] else "warn", "It has %s: it needs a pair near the balance point and one at the nose or tail." % ("no wheels" if not m["wheels"] else "only %d wheels" % len(m["wheels"])), "Add wheel mounts.")
    else:
        if m["tail"]:
            need = tail_need(m2)
            if need > 1.6:
                d = math.ceil(m2["mainF"] + 2 - 1e-9)
                find("error" if need > 2 else "warn", "It stands on a tail wheel, and the elevator is too weak for that: on the runway the drag of the main wheels lifts the tail, and the autopilot stops the takeoff.",
                     "Put the tail wheel under the nose and move the main wheels %s back (%.3g behind the balance point), all legs equally long." % (n_(d, "block"), d - m2["mainF"]))
                todo.append(("nosewheel", d - m2["mainF"]))
        else:
            aft = -m2["mainF"]
            if aft <= 0.3:
                d = math.ceil(1.5 - aft)
                find("error", "It would sit on its tail: the main wheels stand %s the balance point." % ("right under" if aft > -0.3 else "%.1f blocks ahead of" % -aft), "Move the main wheels %s back." % n_(d, "block"))
                todo.append(("wheels", -d))
            else:
                mx = aft_max(apply(m, [t for t in todo if t[0] != "elevator"]), Vt)
                if mx is not None and aft > mx + 0.5 and aft - mx >= 0.5:
                    d = min(math.ceil(aft - mx), max(int(aft - 1), 1))
                    find("error" if rot_speed(m2, None, 0.8) > 1.3 * Vt else "warn", "The main wheels stand %.1f blocks behind the balance point. That is too far back: their weight keeps the nose down." % aft,
                         "Move the main wheels %s forward." % n_(d, "block"))
                    todo.append(("wheels", d))
        if k["wheelLoad"] and k["wheelLoad"] > 0.8 and all(w.get("strength") for w in m["wheels"]):
            find("warn", "The wheels carry it only just: %d %% of what their springs can hold." % (100 * k["wheelLoad"]), "Add %s, or set the suspension of the wheels stronger." % n_(len(m["wheels"]) * (k["wheelLoad"] / 0.6 - 1), "more wheel"))
    # thrust
    vg = k["vGround"]
    if propellers(m):
        weak_propellers(m, k, Vt, find, todo)
    elif vg < 1.2 * min(Vt, 95 if todo and todo[0][0] == "wings" else Vt):
        f = 1.35 * Vt / vg
        if hops(m):
            find("warn", "The engines have little to spare: rolling with the nose down it gets no faster than about %d m/s. The autopilot raises the nose early, so that the wings carry and the wheels brake less, and flies off like that. The takeoff gets long." % vg,
                 "Use a long runway for the first flight. A third more thrust would make the takeoffs much shorter.")
        else:
            find("error", "The engines are too weak: rolling with full power it gets no faster than about %d m/s. It lifts off at %d and needs a fifth more than that on the ground." % (vg, Vt), "It needs %.1f times the thrust%s." % (f, ", that is about %s" % n_(len(m["engines"]) * (f - 1), "more engine") if f < 6 else ""))
        todo.append(("thrust", f))
    # balance
    if P["Ma"] < 0.02 * P["elEff"] and pit:
        a, b, _ = tail_block(m)
        want = 0.05 * P["elEff"]
        n = 2 * math.ceil((want - P["Ma"]) / b / 2)
        back = (want - P["Ma"]) * m["I"]["pitch"] / max(P["K0"] * P.get("liftS", 0.75), 1e-6)
        find("warn", "It is tail-heavy: the balance point lies %s the point where the wings carry, so the nose does not come back by itself." % ("behind" if P["Ma"] < 0 else "almost at"),
             "Move the balance point %s forward (weight to the nose, or the wings back), or add %s lying flat at the tail." % (n_(back, "block"), n_(n, "symmetric sail")))
        todo.append(("tail", n))
    if abs(m.get("rollQ") or 0) > 0.25 * P["ailEff"] and rol:
        side = "right" if m["rollQ"] > 0 else "left"
        find("warn", "It leans to the %s: one side is heavier or has more wing." % side, "Build both sides alike, or put weight on the other side.")
    return k, todo


def apply(m, todo, scale=1.0):
    for kind, x in todo:
        if kind == "wings":
            m = add_wings(m, math.ceil(x * scale))
        elif kind == "newelevator":
            m = add_elevator(m, x * scale)
        elif kind == "newaileron":
            m = add_ailerons(m, math.ceil(x * scale))
        elif kind == "elevator":
            m = more_control(m, "pitch", 1 + (x - 1) * scale)
        elif kind == "wheels":
            m = move_wheels(m, x)
        elif kind == "nosewheel":
            m = nose_wheel(m, x)
        elif kind == "thrust":
            m = more_thrust(m, 1 + (x - 1) * scale)
        elif kind == "tail":
            e = m["P"]["elEff"]
            el = [dict(q) for q in m["B"]]
            m = add_elevator(m, x * scale)
            m["P"]["elEff"] = e
            m["B"] = el
    return m


def tries(m, msgs):
    """Single changes that might make it fly, small ones first: [(text, changed aircraft, how much it is asked for)]"""
    out, P = [], m["P"]
    pit = [q for q in m["B"] if "pitch" in q["axes"]]
    nb = sum(q["n"] for q in pit)
    if m["tail"] and any(w.get("main") for w in m["wheels"]):
        d = math.ceil(m["mainF"] + 2 - 1e-9)
        out.append(("Put the tail wheel under the nose and move the main wheels %s back, all legs equally long." % n_(d, "block"), nose_wheel(m, d - m["mainF"]), 0.5, "nosewheel"))
    elif any(w.get("main") for w in m["wheels"]):
        for d in range(1, 9):
            for s in ((1,) if -m["mainF"] > 1 else (-1,)):
                if -(m["mainF"] + d * s) >= 0.8:
                    out.append(("Move the main wheels %s %s." % (n_(d, "block"), "forward" if s > 0 else "back"), move_wheels(m, d * s), d * 0.12, "wheels"))
    if pit:
        for f in (1.25, 1.5, 2, 2.5, 3, 4):
            out.append(("Make the elevator %s times as big%s." % ("%g" % f, " (about %s more)" % n_(nb * (f - 1), "block") if nb >= 1 else ""), more_control(m, "pitch", f), (f - 1) * 0.6, "elevator"))
    for f in (0.1, 0.2, 0.35, 0.5, 0.75, 1.0):
        n = max(1, math.ceil(P["K0"] * f / 2))
        out.append(("Add %s on each side (around the balance point)." % n_(n, "more wing block"), add_wings(m, n), 0.3 + f, "wings"))
    if "THRUST" in msgs or "STUCK" in msgs:
        for f in (1.25, 1.5, 2, 3):
            out.append(("Give it %s times the thrust." % ("%g" % f), more_thrust(m, f), (f - 1) * 0.8, "thrust"))
    return out
