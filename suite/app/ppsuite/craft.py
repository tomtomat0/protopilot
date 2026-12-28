"""Everything that is not simply a plane: finds rotors, propellers, thrusters, balloons and levitite, says which kind of aircraft it is and writes
/craft.txt (format: suite/BLUEPRINT.md; numbers and formulas: suite/parts/*.json, see suite/reports/parts-a.md). Places are blocks from the centre
of mass: f ahead, r right, u up. What is only assumed is said in "notes" and in every part's "say"."""
import json
import math
import re
from collections import Counter

from ppimport import analyze, analyze_parts as parts
from ppimport.analyze_geo import DIR, OPP, Body, add, lift_kind, short

from . import kinetics, suite_dir

G = 11.0
# Mass one block of levitite carries. Sable FloatingBlockController.applyLift multiplies lift_strength (10, aeronautics floating_materials/levitite.json)
# with the gravity vector (11), so it is a force of 110, not 10; together never more than the weight.
LEVITITE = 10.0
BLADE = re.compile(r"(^sail_frame$|_sail$|_wool$|symmetric_sail)")
AIRTIGHT = re.compile(r"(envelope|_wool$|envelope_encased_shaft$)")
KINDS = ("plane", "heli", "multi", "vtol", "airship")
KIND_NAME = {"plane": "Plane", "heli": "Helicopter", "multi": "Multicopter", "vtol": "VTOL", "airship": "Airship", "unknown": "Not an aircraft?"}


def database():
    out = {}
    d = suite_dir("parts")
    for p in sorted(d.glob("*.json")) if d else []:
        try:
            out.update({k: v for k, v in json.loads(p.read_text(encoding="utf-8")).items() if not k.startswith("_") and isinstance(v, dict)})
        except (OSError, ValueError):
            pass
    return out


def constant(db, part, name, default):
    v = (((db.get(part) or {}).get("force") or {}).get("constants") or {}).get(name)
    return float(v) if isinstance(v, (int, float)) else default


def rnd(v, n=3):
    return [rnd(x, n) for x in v] if isinstance(v, (list, tuple)) else round(v, n) + 0.0 if isinstance(v, float) else v


# ------------------------------------------------------------------------------------------------ propellers and rotors
def propellers(body, see, turn, db, fix):
    out = []
    groups = [(body.cells, body.be, None)] + [(m["cells"], m["be"], m) for m in body.moving if "propeller" not in m["type"]]
    spun = {m["anchor"]: m for m in body.moving if "propeller" in m["type"]}
    for cells, be, part in groups:
        for p, (n, pr) in sorted(cells.items()):
            s = short(n)
            big = s.endswith("propeller_bearing")
            if not big and s not in kinetics.SMALL:
                continue
            f = pr.get("facing")
            if s == "smart_propeller":
                f = "up"
            if f not in DIR:
                continue
            if big:
                hub = add(p, DIR[f])
                if p in spun:
                    B = spun[p]["cells"]
                elif cells is body.cells:
                    B = body.pick_up(p, f)
                    if len(B) > 0.5 * len(body.cells):      # glued to the hull by mistake
                        B = {}
                else:      # on a part that turns: the bearing sees only the blocks of that part
                    b2 = Body.__new__(Body)
                    b2.__dict__.update(body.__dict__, cells=cells, be=be)
                    B = b2.pick_up(p, f)
                    if len(B) > 0.7 * len(cells):
                        B = {}
                blades = [q for q, (m, _) in B.items() if BLADE.search(short(m))]
                radius = max([math.dist((q[0], q[1], q[2]), hub) for q in B] or [0]) + 0.5
            else:
                hub, B, blades, radius = p, {}, [], 1.0
            t = kinetics.trace(cells, be, p)
            d = turn(DIR[f])
            guess_up = abs(d[2]) > 0.7
            if guess_up:      # hangs or stands: it is there to lift
                d = (0.0, 0.0, 1.0)
            elif abs(d[0]) > 0.7:
                d = (1.0, 0.0, 0.0)
            out.append({"at": p, "block": n, "facing": f, "big": big, "sails": len(blades), "blades": len(B), "radius": radius, "drive": t, "dir": d, "pos": see((hub[0] + 0.5, hub[1] + 0.5, hub[2] + 0.5) if big else (p[0] + 0.5, p[1] + 0.5, p[2] + 0.5)),
                        "gyro": "gyroscopic" in s, "smart": s == "smart_propeller", "cells": [p] + sorted(B)[:600], "part": part})
    return out


def strength(db, q, rpm):
    """Force standing still at pressure 1, power it asks for (su)"""
    if q["big"]:
        k = constant(db, "aeronautics:propeller_bearing", "propellerBearingThrust", 0.2)
        e = constant(db, "aeronautics:propeller_bearing", "sailExp", 1.5)
        return q["sails"] ** e * rpm * k, max(q["sails"], 2) * 2.0 * rpm
    return rpm * constant(db, "aeronautics:andesite_propeller", "thrust", 1.0), 4.0 * rpm


# ------------------------------------------------------------------------------------------------ balloons
def balloons(body):
    """[{"volume", "at": middle, "burners": [..], "cells": number}]: the air inside closed hulls, as the mod counts it: a place is inside when nothing
    lets the gas out sideways or upwards (BalloonBuilder.upwardsBiasedFloodFill)"""
    skin = {p for p, (n, _) in body.cells.items() if AIRTIGHT.search(short(n))}
    heat = [p for p, (n, _) in body.cells.items() if short(n) in ("adjustable_burner", "steam_vent")]
    if len(skin) < 10:
        return []
    lo = [min(p[i] for p in skin) - 1 for i in range(3)]
    hi = [max(p[i] for p in skin) + 1 for i in range(3)]
    if (hi[0] - lo[0]) * (hi[1] - lo[1]) * (hi[2] - lo[2]) > 6e6:
        return []
    above, inside = None, set()
    for y in range(hi[1], lo[1] - 1, -1):
        out, todo = set(), []
        for x in range(lo[0], hi[0] + 1):
            for z in range(lo[2], hi[2] + 1):
                if (x, y, z) not in skin and (above is None or (x, z) in above or x in (lo[0], hi[0]) or z in (lo[2], hi[2])):
                    out.add((x, z))
                    todo.append((x, z))
        while todo:
            x, z = todo.pop()
            for q in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
                if q not in out and lo[0] <= q[0] <= hi[0] and lo[2] <= q[1] <= hi[2] and (q[0], y, q[1]) not in skin:
                    out.add(q)
                    todo.append(q)
        inside |= {(x, y, z) for x in range(lo[0], hi[0] + 1) for z in range(lo[2], hi[2] + 1) if (x, y, z) not in skin and (x, z) not in out}
        above = out
    rooms, left = [], set(inside)
    while left:
        p = left.pop()
        room, todo = [p], [p]
        while todo:
            a = todo.pop()
            for d in DIR.values():
                q = add(a, d)
                if q in left:
                    left.discard(q)
                    room.append(q)
                    todo.append(q)
        rooms.append(room)
    res = []
    for room in rooms:
        S = set(room)
        mine = []
        for h in heat:
            for k in range(1, 81):
                q = add(h, (0, k, 0))
                if q in S:
                    mine.append(h)
                    break
                if q in skin:
                    break
        if len(room) >= 20 or mine:
            res.append({"volume": len(room), "at": [sum(p[i] for p in room) / len(room) + 0.5 for i in range(3)], "burners": mine})
    return sorted(res, key=lambda b: -b["volume"])


def heater(body, p):
    """(m3 it can give at full signal, m3 as it is set now)"""
    n = short(body.cells[p][0])
    v = body.be.get(p, {}).get("ScrollValue")
    top = 500 if n == "adjustable_burner" else 5000
    v = float(v) if isinstance(v, (int, float)) and v > 0 else top
    return top, min(v, top)


# ------------------------------------------------------------------------------------------------ can it hang in the air, level?
def share(acts, need, rounds=4000):
    """How far must every lifter work (0..1) so that together they give the force and turning moments `need` = [up, pitch, roll]? Least squares inside the
    limits (projected gradient). -> (list of commands, what is missing as a share of the weight)"""
    if not acts:
        return [], 1.0
    s = max(abs(need[0]), 1e-9)
    arm = max([abs(a["pos"][k]) for a in acts for k in (0, 1)] + [1.0])
    M = [[a["max"] * a["dir"][2] / s for a in acts], [a["max"] * a["dir"][2] * a["pos"][0] / s / arm for a in acts], [a["max"] * a["dir"][2] * a["pos"][1] / s / arm for a in acts]]
    t = [need[0] / s, need[1] / s / arm, need[2] / s / arm]
    u = [min(1.0, 1.0 / max(sum(M[0]), 1e-9))] * len(acts)
    L = sum(v * v for r in M for v in r) + 1e-9
    e = t
    for _ in range(rounds):
        e = [sum(m * x for m, x in zip(r, u)) - v for r, v in zip(M, t)]
        if max(map(abs, e)) < 1e-4:
            break
        u = [min(1.0, max(a.get("min", 0) / a["max"] if a["max"] else 0.0, x - sum(M[i][j] * e[i] for i in range(3)) / L)) for j, (a, x) in enumerate(zip(acts, u))]
    return u, max(map(abs, e))


# ------------------------------------------------------------------------------------------------ the whole aircraft
def recognise(model, A, fix=None):
    """model + analysis (ppimport) -> what makes it hang in the air and move, which kind it is, and /craft.txt as a dict"""
    fix = fix or {}
    if "glue" not in model:
        try:
            model = dict(model, glue=analyze.glue(model))
        except Exception:
            pass
    db, body = database(), Body(model)
    if not body.all or not A.get("com"):
        return {"kind": "unknown", "why": "There are no blocks in it.", "acts": [], "notes": [], "craft": None, "balloons": []}
    fwd, com, M = A["forward"], A["com"], A["mass"]
    see, turn = parts.frame(com, fwd)
    N, acts, weight = [], [], M * G
    mine = {tuple(int(c) for c in k.split(",")): v for k, v in (fix.get("parts") or {}).items() if isinstance(v, dict)}
    count = {}

    def put(kind, a):
        count[kind] = count.get(kind, 0) + 1
        a = dict({"id": "%s%d" % (kind, count[kind])}, **a)
        w = mine.get(tuple(a["at"])) or {}
        if w.get("ignore"):
            a["off"] = True
        if w.get("flip"):
            a["dir"] = [-v + 0.0 for v in a["dir"]]
        if isinstance(w.get("max"), (int, float)) and w["max"] > 0:
            k = w["max"] / a["max"] if a["max"] else 1
            a["min"], a["max"], a["say"] = a["min"] * k, float(w["max"]), "strength set by you"
        if isinstance(w.get("ctl"), dict):
            c = a["ctl"] = {k: v for k, v in w["ctl"].items() if v not in (None, "")}
            a.update(ctlBy="you", neg=None, shared=False, steps=15 if c.get("unit") == "redstone" else 0)
            if c.get("unit") != "redstone" and abs(a["dir"][2]) < 0.7 and "propeller" in a["type"]:
                a["min"] = -a["max"]      # a speed controller also turns it round
        acts.append(a)

    P = propellers(body, see, turn, db, fix)
    load = {}      # propellers on the same engines share their power
    for q in P:
        key = tuple(sorted(tuple(x["pos"]) for x in q["drive"]["sources"]))
        q["net"] = key
        if key:
            load.setdefault(key, []).append(q)
    way = lambda q: 0 if q["dir"][2] > 0.7 else 1 if abs(q["dir"][0]) > 0.7 else 2      # up, along, sideways
    uses = {}      # control -> what the propellers behind it do: one that lifts and one that steers must not hang on the same one
    for q in P:
        for c in q["drive"]["controls"]:
            uses.setdefault(tuple(c["pos"]), set()).add((way(q), q["pos"][0] > 0 if way(q) == 2 else 0))
    for q in P:
        t, say = q["drive"], []
        rpm = t["rpm"]
        su = [x["rpm"] * x["su"] for x in t["sources"] if x["rpm"] and x["su"]]
        if q["net"] and len(su) == len(t["sources"]):
            need = sum(strength(db, x, 1.0)[1] * (rpm if t["free"] else x["drive"]["rpm"]) for x in load[q["net"]])
            if need > sum(su) * 1.001:
                if t["free"]:
                    rpm = rpm * sum(su) / need
                    say.append("its engines have power for %d rpm" % rpm)
                q["short"] = (sum(su), need)
        F, use = strength(db, q, rpm)
        ctl, by, neg = None, None, None
        own = [c for c in t["controls"] if len(uses[tuple(c["pos"])]) == 1]      # nearest first
        both = next((c for c in own if c["kind"] == "directional gearshift"), None)
        pool = own if way(q) and any(c["kind"] in ("speed controller", "analog transmission", "motor") for c in own) or both else t["controls"]
        c = next((c for c in pool if c["kind"] == "speed controller"), None)
        a = next((c for c in pool if c["kind"] == "analog transmission"), None)
        both = both if pool is own else None
        g = both if both else next((c for c in pool if c["kind"] in ("directional gearshift", "clutch", "inverted clutch", "sequenced gearshift")), None)      # (a plain gearshift only turns it round: it never stops)
        lead = next((k for k in t["controls"] if k["kind"] == "speed controller"), None) if pool is own and not c else None
        shared = bool(lead) and any(w[0] == 0 for w in uses[tuple(lead["pos"])]) and way(q) != 0      # turns with the rotor's speed, but has a switch of its own
        mo = None if c else next((k for k in t["controls"] if k["kind"] == "motor"), None)
        rev = bool(c or mo and not a)
        if c:
            ctl, by = {"per": "Create_RotationSpeedController", "call": "setTargetSpeed", "lo": 0, "hi": round(rpm), "unit": "rpm", "pos": c["pos"]}, "speed controller at %d %d %d" % tuple(c["pos"])
        elif a and not both:
            ctl, by = {"per": "redstone_relay", "call": "setAnalogOutput", "lo": 0, "hi": 15, "inv": True, "unit": "redstone", "pos": a["pos"]}, "analog transmission at %d %d %d (more signal = slower)" % tuple(a["pos"])
        elif mo and not g:      # (measured in the game: motor and propeller facing the same way: a NEGATIVE speed pushes that way)
            top = 256.0 if q.get("facing", mo["facing"]) != mo["facing"] else -256.0
            if sum(x * y for x, y in zip(turn(DIR[q["facing"]]), q["dir"])) < 0:      # the arrow above was turned forward (or up), the propeller faces the other way (seen in the game: with the wrong sign a quadcopter spun itself up and flew off)
                top = -top
            ctl, by = dict(zip(("per", "call"), kinetics.MOTORS[short(mo["block"])]), lo=0, hi=round(top), unit="rpm", pos=mo["pos"]), "%s at %d %d %d" % ((short(mo["block"]).replace("_", " "),) + tuple(mo["pos"]))
        elif g:
            one = {"per": "redstone_relay", "call": "setAnalogOutput", "lo": 0, "hi": 15, "unit": "redstone", "pos": g["pos"]}
            if g["kind"] == "directional gearshift":      # a signal on its left side: forward, on its right side: backward, none or both: it stands still (DirectionalGearshiftBlockEntity.getRotationSpeedModifier)
                ctl, by, neg = one, "directional gearshift at %d %d %d (forward, off or backward)" % tuple(g["pos"]), dict(one)
                for k, l in zip((ctl, neg), g["links"][:2] if len(g["links"]) >= 2 else []):
                    k["link"] = [l["a"], l["b"]]
                rev = True
            else:      # (a clutch lets go when it gets a signal)
                ctl, by = dict(one, **({"inv": True} if g["kind"] == "clutch" else {})), g["kind"] + " at %d %d %d (only full speed or off)" % tuple(g["pos"])
        elif any(k["kind"] == "gearshift" for k in t["controls"]):
            by = "nothing: its gearshift only turns it round, it never stops it"
        for k in (a, g):
            if ctl and k and k["links"] and not neg:
                ctl.setdefault("link", [k["links"][0]["a"], k["links"][0]["b"]])
        if not t["sure"]:
            say.append("its speed is a guess (%d rpm)" % rpm)
        tilt = None
        if t["swivels"] and q["big"]:
            axes = {tuple(abs(round(v)) for v in turn(DIR[body.cells[tuple(s)][1]["facing"]])) for s in t["swivels"] if tuple(s) in body.cells and body.cells[tuple(s)][1].get("facing") in DIR}
            level = [x for x in axes if not x[2]]
            if level:
                tilt = {"axis": [float(v) for v in sorted(level)[0]], "from": -12.0, "to": 12.0, "rate": 57.0, "both": len(level) > 1, "ctl": None}
                for s in t["swivels"]:
                    turner = kinetics.swivel_drive(body.cells, body.be, tuple(s))
                    face = [abs(round(v)) for v in turn(DIR[body.cells[tuple(s)][1]["facing"]])]
                    tilt["by"] = tilt.get("by") or turner["kind"]
                    if turner["kind"] == "tilt adapter" and not tilt["ctl"] and not face[2] and not q["gyro"]:      # (a gyroscopic bearing levels itself again: in the simulator tilting it moved nothing)
                        # the only part that sets an angle. Its own limit is 45 degrees
                        k = -1.0 if (mine.get(tuple(q["at"])) or {}).get("tiltBack") else 1.0
                        tilt.update(axis=[k * float(v) for v in face], by="tilt adapter", ctl={"per": "tilt_adapter", "call": "setTargetAngle", "lo": -12, "hi": 12, "unit": "deg", "pos": turner["pos"]})
        if q["part"] and q["part"].get("axis") in ("x", "z") and not tilt:      # the whole rotor hangs on a part that turns
            ax = turn({"x": (1, 0, 0), "z": (0, 0, 1)}[q["part"]["axis"]])
            tilt = {"axis": [abs(float(v)) for v in ax], "from": -45.0, "to": 45.0, "rate": 57.0, "both": False, "ctl": None}
        root = max(q["sails"], 1) ** 0.5
        put("rotor" if q["dir"][2] > 0.7 else "prop", {
            "at": list(q["at"]), "type": q["block"], "pos": rnd(list(q["pos"])), "dir": rnd(list(q["dir"])), "max": F, "min": -F if rev else 0.0, "pexp": 1,
            "vdep": round(4.0 * q["sails"] if q["big"] else 10.0, 2), "tq": 0.0, "tau": round((0.05 / (0.4 / root)) if q["big"] else 0.31, 3), "steps": 0 if c else 1 if g and (both or not a and not mo) else 15 if a else 0,
            "tilt": tilt, "ctl": ctl, "neg": neg, "shared": shared, "ctlBy": by, "rpm": round(rpm), "sails": q["sails"], "radius": round(q["radius"], 1), "gyro": q["gyro"], "smart": q["smart"], "su": round(use), "sure": t["sure"],
            "say": "; ".join([t["why"]] + say) if t["why"] else "; ".join(say), "cells": [list(c_) for c_ in q["cells"]], "engines": t["sources"], "links": [l for c_ in t["controls"] for l in c_["links"]], "short": q.get("short")})
    for e in A.get("engines") or []:
        if not e.get("thrust") and not e.get("free"):
            pass
        d = turn(DIR.get(e["direction"], (0, 1, 0)))
        w = {1: 1, 8: 2, 27: 3}.get(e.get("blocks"), 1)
        put("jet", {"at": list(e["pos"]), "type": "createpropulsion:" + e["kind"], "pos": [e["f"], e["r"], e["u"]], "dir": rnd([float(v) for v in d]), "max": float(e["thrust"]), "min": 0.0, "pexp": 0, "vdep": 0.0, "tq": 0.0, "tau": 0.3, "steps": 15,
                    "tilt": None, "ctl": {"per": e["kind"], "call": "setPower", "lo": 0, "hi": 15, "unit": "redstone", "pos": list(e["pos"])}, "ctlBy": "directly (peripheral)", "neg": None, "shared": False, "smart": False, "rpm": None, "sails": 0, "radius": w / 2 + 0.2, "gyro": False, "su": 0,
                    "sure": True, "say": "fuel: " + str(e.get("fuel") or "none in the tanks, counted with lava").split(":")[-1], "cells": [list(e["pos"])], "engines": [], "links": [], "short": None})
    live = [a for a in acts if not a.get("off")]

    # ---- balloons and levitite
    B = balloons(body)
    lev = [p for p, (n, _) in body.all.items() if short(n).endswith("levitite")]
    burn, gas = [], 0.0
    for b in B:
        top = sum(heater(body, h)[0] for h in b["burners"])
        now = sum(heater(body, h)[1] for h in b["burners"])
        b["can"], b["now"], b["gas"], b["pos"] = min(top, b["volume"]), min(now, b["volume"]), min(top, b["volume"]), see(b["at"])
        b["set"] = now      # at full signal the burners heat this much, also when less fits into the balloon: a small signal then already fills much of it (seen in the game: it shot up 30 blocks too high)
        gas += b["can"]
        if b["can"]:
            burn.append({"id": "balloon%d" % (len(burn) + 1), "volume": b["volume"], "max": round(G * 1.5 * b["can"], 1), "now": round(G * 1.5 * b["now"], 1), "pexp": 1, "pos": rnd(list(b["pos"])), "steps": 15, "tauFar": 9.0, "tauNear": 1.5,
                         "burners": [list(h) for h in b["burners"]], "ctl": {"per": "redstone_relay", "call": "setAnalogOutput", "lo": 0, "hi": 15, "unit": "redstone", "pos": list(b["burners"][0])}})
    levF = min(LEVITITE * G * len(lev), weight)
    float_ = levF + G * 1.5 * gas

    # ---- wings and drag, without the blades
    air = A.get("aero") or {}
    wings = {"A": round(air.get("liftA") or 0.0, 3), "B": round(air.get("liftB") or 0.0, 3), "area": sum(w["count"] for w in A.get("wings") or [] if w["facing"] in ("up", "down") and (w["lift"] or w["across"]))}
    blades = {tuple(c) for a in acts for c in a["cells"]} if acts else set()
    drag, at = [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]
    for p, (n, pr) in body.all.items():
        if p in blades:
            continue
        f, r, u = see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5))
        k = lift_kind(n, pr)
        if k:
            v = turn(DIR[k[3]])
            d = [k[1] * v[i] ** 2 + k[2] for i in range(3)]
        elif AIRTIGHT.search(short(n)):
            d = [0.33] * 3
        else:
            continue
        for i in range(3):
            drag[i] += d[i]
        drag[3] += d[1] * f * f + d[0] * r * r
        w = sum(d)
        for i, x in enumerate((f, r, u)):
            at[i] += w * x
        at[3] += w
    size = A.get("size") or {}

    # ---- which kind?
    lift = [a for a in live if a["dir"][2] > 0.7]
    push = [a for a in live if a["dir"][0] > 0.7]
    up = sum(a["max"] for a in lift)
    V = weight / max(wings["A"] + wings["B"] * math.sin(math.radians(6)), 1e-6) if wings["A"] + wings["B"] > 0 else 999.0      # where the wings carry it, 6 degrees nose up
    tilts = [a for a in lift if a["tilt"] and a["tilt"]["axis"][1]]
    hull = sum(b["volume"] for b in B)
    if hull > 60 and (float_ > 0.35 * weight or hull * 1.5 > 0.5 * M) or levF > 0.6 * weight and up < weight:
        kind, sure, why = "airship", 0.9 if float_ > 0.8 * weight else 0.6, "%s carr%s it" % (" and ".join(["a balloon of %d m\u00b3" % hull] * (hull > 60) + ["%d blocks of levitite" % len(lev)] * bool(lev)), "ies" if (hull > 60) != bool(lev) else "y")
    elif up > 0.25 * weight and lift:
        n = len(spots(lift))
        level = [a for a in push if a["type"].endswith("propeller_bearing") or a["max"] > 0.15 * weight]
        if n >= 3 and not (level and V < 70):
            kind, sure, why = "multi", 0.9, "%d rotors lift it" % n
        elif len(tilts) >= 2 and max(a["pos"][1] for a in tilts) * min(a["pos"][1] for a in tilts) < 0:
            kind, sure, why = "vtol", 0.8, "its rotors stand left and right on parts that swivel"
        elif level and V < 70:
            kind, sure, why = "vtol", 0.7, "it has rotors that lift, propellers that push and wings"
        else:
            kind, sure, why = "heli", 0.9 if n == 1 else 0.7, "one rotor lifts it" if n == 1 else "%d rotors lift it" % n
    elif push or any(a["type"].startswith("createpropulsion") for a in live):
        kind, sure, why = "plane", 0.8 if V < 150 else 0.4, "it is pushed forward and flies on its wings" if V < 150 else "it is pushed forward, but its wings are small"
    elif lev:
        kind, sure, why = "airship", 0.4, "levitite carries part of it"
    else:
        kind, sure, why = "unknown", 0.0, "I found nothing that lifts or pushes it"
    what = None
    if fix.get("kind") in KINDS:
        kind, sure, why = fix["kind"], 1.0, "you said so"
    else:
        what = thing(body, kind, lift, lev, float_ / max(weight, 1e-9), hull, V, weight)
        if what:
            kind, sure = "unknown", 0.0
            why = what["why"]

    C = {"format": 1, "name": re.sub(r"[^A-Za-z0-9 \-._]", "", str(A.get("profile", {}).get("name") or "AIRCRAFT"))[:20], "kind": kind, "mass": round(M, 2), "com": rnd(list(com)), "inertia": inertia(A, fwd),
         "size": {"span": round(2 * (size.get("span") or 0), 1), "length": round((size.get("nose") or 0) + (size.get("tail") or 0), 1), "height": size.get("height") or 0}, "forward": fwd,
         "act": [{k: v for k, v in {"id": a["id"], "type": a["type"], "pos": triple(a["pos"]), "dir": triple(a["dir"]), "max": round(a["max"], 1), "min": round(a["min"], 1), "pexp": a["pexp"], "vdep": a["vdep"], "tq": a["tq"], "tau": a["tau"], "steps": a["steps"],
                                    "gyro": a["gyro"] or None, "tilt": {k2: triple(v2) if k2 == "axis" else v2 for k2, v2 in a["tilt"].items() if v2 is not None} if a["tilt"] else None, "ctl": a["ctl"], "at": a["at"]}.items() if v is not None} for a in live],
         "lift": {"static": round(levF, 1), "burn": burn[0] if len(burn) == 1 else burn} if levF or burn else None, "wings": wings if wings["A"] or wings["B"] else None,
         "drag": {"f": round(drag[0], 2), "r": round(drag[1], 2), "u": round(drag[2], 2), "yaw": round(drag[3], 1), "pos": triple([x / at[3] for x in at[:3]]) if at[3] else None}, "sensors": {}, "fuel": {}, "limits": {}}
    C = {k: v for k, v in C.items() if v is not None}
    if any(not a["ctl"] for a in live):
        N.append("For %d part(s) I could not find what sets their power. Click them in the picture and say it, or build a speed controller for each." % sum(1 for a in live if not a["ctl"]))
    N.append("Which way a rotor pushes depends on how its shaft turns. I assume that it pushes the useful way; the check on the ground in the game shows it.")
    return {"see": see, "kind": kind, "thing": what, "kindSure": sure, "why": why, "acts": acts, "balloons": [{**b, "burners": [list(h) for h in b["burners"]]} for b in B], "levitite": len(lev), "levF": levF, "gasF": G * 1.5 * gas, "wings": wings, "wingSpeed": V if V < 999 else None,
            "drag": C["drag"], "craft": C, "notes": N, "level": [a["id"] for a in lift]}


def both(R, A):
    """A VTOL that is also a complete plane (like a Harrier): engines that push stay apart from those that lift, and it has wings, wheels, elevator and ailerons.
    Then the plane program flies it on its wings and the hover core only takes off and lands straight up. -> True, or why not"""
    if R.get("kind") != "vtol":
        return "it is no VTOL"
    P, W = A.get("profile") or {}, R["craft"].get("wings")
    Sf = P.get("surfaces") if isinstance(P.get("surfaces"), dict) else {}
    push = [e for e in A.get("engines") or [] if e.get("used")]
    lift = {tuple(int(c) for c in a["at"]) if isinstance(a.get("at"), (list, tuple)) else None for a in R["acts"] if a["dir"][2] > 0.7}
    if not W:
        return "it has no wings"
    if any(a["tilt"] and a["dir"][2] > 0.7 for a in R["acts"]):
        return "the engines that lift it swivel"
    if not push or not P.get("engines"):
        return "it has no engines that push it ahead"
    if any(tuple(int(c) for c in e["pos"]) in lift for e in push if e.get("pos")):
        return "the same engines lift and push"
    if not (Sf.get("pitch") and Sf.get("roll")):
        return "it has no elevator or no ailerons that I can find"
    if len(P.get("mainWheels") or []) + len(P.get("steerWheels") or []) < 3:
        return "it has fewer than three wheels"
    return True


TOOLS = re.compile(r"drill$|roller$|deployer$|mechanical_saw$|harvester$|plough$")
WATER = re.compile(r"^create_submarine:.*(propeller|floater|ballast|thruster|rudder)")


def thing(body, kind, lift, lev, carried, hull, V, weight):
    """Schematics and sublevels hold much that never flies: boats, trains, stations, machines. -> {"name", "why", "text", "fix"} or None for an aircraft"""
    if kind in ("heli", "multi", "vtol"):
        return None
    n = Counter(name for name, _ in body.all.values())
    count = lambda f: sum(k for name, k in n.items() if f(name))
    track, bogey = count(lambda s: re.search(r"(^|_)track($|_)", short(s))), count(lambda s: re.search(r"bogey|_trailing$", short(s)))
    tools, wheels, water = count(lambda s: TOOLS.search(short(s))), count(lambda s: short(s) == "wheel_mount"), count(lambda s: WATER.search(s))
    if not lift and hull <= 60 and carried < 0.95 and (lev and (kind == "airship" or V >= 150) or water):
        more = math.ceil((weight * 1.0 - carried * weight) / (LEVITITE * G))
        return {"name": "Boat or hovercraft", "why": "it has parts for the water" if water else "levitite carries only a part of it and nothing else lifts it",
                "text": ("Its levitite carries only %.0f %% of its weight, and nothing else lifts it." % (100 * carried) if lev else "Nothing on it lifts it.") + " So it stays on the water or on the ground. This autopilot is for things that fly.",
                "fix": "Shall it fly? Then add about %d more blocks of levitite, or a balloon, and choose \"Airship\" in step 2." % more}
    if kind != "unknown":
        return None
    if tools and tools >= max(5, 0.03 * sum(n.values())):
        return {"name": "Machine", "why": "it is full of drills, saws or other tools", "text": "This looks like a machine: it has %d drills, saws, rollers or deployers, and nothing that lifts it." % tools, "fix": None}
    if bogey:
        return {"name": "Train", "why": "it stands on train wheels", "text": "This looks like a train: it stands on train wheels, and nothing lifts it.", "fix": None}
    if track > 1:
        return {"name": "Track or station", "why": "there is railway track in it", "text": "This looks like a piece of railway: there is track in it, and nothing that lifts it.", "fix": None}
    if wheels > 2:
        return {"name": "Car", "why": "it stands on wheels", "text": "This looks like a car: it stands on wheels, and I see no propeller, thruster, balloon or levitite.", "fix": None}
    return {"name": "Not an aircraft?", "why": "I found nothing that lifts or pushes it", "text": "I see no propeller, thruster, balloon or levitite on it.",
            "fix": "Is it an aircraft all the same? Then its turning parts may be missing: assemble it in the game, let the game save, and read it in again. Or say in step 2 what it is."}


def spots(acts):
    """Rotors one above the other on the same axis count once"""
    out = []
    for a in acts:
        if not any(math.hypot(a["pos"][0] - b[0], a["pos"][1] - b[1]) < 1.5 for b in out):
            out.append(a["pos"])
    return out


def triple(v):
    return {"f": v[0], "r": v[1], "u": v[2]}


def inertia(A, fwd):
    x, y, z = A["inertia"]
    along, across = (x, z) if fwd in ("east", "west") else (z, x)
    return {"pitch": across, "roll": along, "yaw": y}
