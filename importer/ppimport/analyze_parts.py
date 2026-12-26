"""Finding the parts of an aircraft: which way it flies, computer and routers, wheels, control surfaces, wings."""
from . import analyze_aero as aero
from .analyze_lift import flap_kind
from .analyze_geo import CCW, CW, DIR, NAME, OPP, add, lift_kind, right_of, short, to_rel, word

# radius of the tires: TireLike in Create: Offroad, CustomTireLike in Offroad Step Up
TIRE = {"offroad:small_tire": 0.75, "offroad:tire": 0.96875, "offroad:large_tire": 1.25, "offroad:monstrous_tire": 2.0, "create:crushing_wheel": 1.0, "create:water_wheel": 1.0,
        "create:flywheel": 1.375, "create:large_water_wheel": 2.4375, "offroad:rockcutting_wheel": 0.8, "create:mechanical_roller": 0.7, "offroadstepup:tiny_tire": 0.5625}


def frame(com, fwd):
    """-> function: place in the world -> (blocks ahead, to the right, up) of the centre of mass, and the same for a direction"""
    F = DIR[fwd]
    R = right_of(F)

    def turn(v):
        return v[0] * F[0] + v[2] * F[2], v[0] * R[0] + v[2] * R[2], v[1]
    return (lambda p: turn((p[0] - com[0], p[1] - com[1], p[2] - com[2]))), turn


def element(p, name, props, turn, see, flap=False):
    k = (flap_kind if flap else lift_kind)(name, props)
    if not k or flap and not (k[0] or k[1]):      # (a sail that only brakes steers nothing)
        return None
    return see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5)) + turn(DIR[k[3]]) + k[:3]


def heading(body, com, engines, other):
    """-> (direction, how sure 0..1, why)"""
    push = {}
    for e in engines:
        if e["facing"] in DIR:
            push[e["facing"]] = push.get(e["facing"], 0) + e["full"]
    flat = {d: v for d, v in push.items() if d in CW}
    if flat:
        d = max(flat, key=flat.get)
        rest = sum(v for k, v in flat.items() if k != d)
        if flat[d] > 1.2 * rest:
            return d, 0.97 if flat[d] > 3 * rest else 0.75, "the engines push that way"
    score = {d: 0.0 for d in CW}
    why = []
    # left and right look the same: blocks that have a twin on the other side of the middle
    best = {}
    cells = body.all
    for i, ax in ((0, "x"), (2, "z")):
        lo, hi = min(p[i] for p in cells), max(p[i] for p in cells)
        mid = max((round(2 * (com[i] - 0.5)) + k for k in (-1, 0, 1)), key=lambda m: _twins(cells, i, m)) if hi > lo else 2 * lo
        best[ax] = _twins(cells, i, mid)
    if abs(best["x"] - best["z"]) > 0.05:
        for d in ("north", "south") if best["x"] > best["z"] else ("east", "west"):
            score[d] += 3 * abs(best["x"] - best["z"]) + 0.5
        why.append("left and right look the same that way")
    for o in other:
        if o["facing"] in CW:
            score[o["facing"]] += 0.6 / len(other)
            score[OPP[o["facing"]]] += 0.6 / len(other)
    for d in CW:      # upright fins and rudders stand at the tail, wings near the middle
        F = DIR[d]
        fin = [(p[0] + 0.5 - com[0]) * F[0] + (p[2] + 0.5 - com[2]) * F[2] for p, (n, pr) in cells.items()
               for k in [lift_kind(n, pr)] if k and k[3] in CW and k[3] not in (d, OPP[d])]
        if fin:
            half = max(1.0, max(abs((p[0] + 0.5 - com[0]) * F[0] + (p[2] + 0.5 - com[2]) * F[2]) for p in cells))
            m = -sum(fin) / len(fin) / half
            if m > 0.1:
                score[d] += min(m, 0.8)
    if any(s > 0 for s in score.values()):
        why.append("the upright fins would be at the tail")
    on = [p for p, (n, _) in cells.items() if short(n).endswith("wheel_mount")]
    for d in CW:      # one wheel alone at an end is usually the nose wheel
        v = sorted((p[0] * DIR[d][0] + p[2] * DIR[d][2] for p in on), reverse=True)
        if len(v) >= 3 and v[0] - v[1] > 2 and v[1] - v[-1] < v[0] - v[1]:
            score[d] += 0.3
    for p, (n, pr) in cells.items():      # a computer screen looks at the pilot, a stair used as a chair looks forward
        if n.startswith("computercraft:computer") and pr.get("facing") in OPP and OPP[pr["facing"]] in score:
            score[OPP[pr["facing"]]] += 0.1
    d = sorted(score, key=lambda k: (-score[k], k))
    gap = score[d[0]] - score[d[1]]
    return d[0], round(min(0.7, 0.25 + gap / 2), 2), " and ".join(why) or "a guess: nothing on it shows where the nose is"


def _twins(cells, i, m):
    n = 0
    for p in cells:
        q = (m - p[0], p[1], p[2]) if i == 0 else (p[0], p[1], m - p[2])
        n += q in cells
    return n / max(len(cells), 1)


def control_room(body, see):
    """The computer the autopilot runs on, its routers, screens, typewriter and lever"""
    by = {"pr": [], "rr": [], "comp": [], "mon": [], "keys": [], "lever": []}
    for p, (n, pr) in body.cells.items():
        s = short(n)
        k = "pr" if n == "ccrelativerouting:peripheral_router" else "rr" if n == "ccrelativerouting:redstone_router" else "comp" if n.startswith("computercraft:computer") else \
            "mon" if n.startswith("computercraft:monitor") else "keys" if s == "linked_typewriter" else "lever" if n == "simulated:throttle_lever" else None
        if k:
            by[k].append(p)

    def near(p, q):
        return sum(abs(a - b) for a, b in zip(p, q)) == 1

    def wired(c, off=None):      # what a computer reaches through wired modems and cables; off: gets the modems on the way that are switched off
        got, todo, seen = set(), [], set()

        def step(q, first):
            n, pr = body.cells.get(q, ("", {}))
            if q in seen or not (n == "computercraft:wired_modem_full" or n == "computercraft:cable" and (first or pr.get("cable") == "true")):
                return
            seen.add(q)
            todo.append(q)
        for d in DIR.values():
            q = add(c, d)
            n, pr = body.cells.get(q, ("", {}))
            if n == "computercraft:cable" and DIR.get(str(pr.get("modem", "none")).split("_")[0]) != tuple(-k for k in d):
                continue      # a bare cable beside the computer does nothing: it needs a modem on that side
            step(q, True)
        while todo:
            q = todo.pop()
            n, pr = body.cells[q]
            if n == "computercraft:cable":
                m = str(pr.get("modem", "none"))
                if m.endswith("_peripheral"):
                    got.add(add(q, DIR[m.split("_")[0]]))
                elif m != "none" and off is not None:
                    off.append((q, [add(q, DIR[m.split("_")[0]])]))
            elif pr.get("peripheral") == "true":
                got.update(add(q, d) for d in DIR.values())
            elif off is not None:
                off.append((q, [add(q, d) for d in DIR.values()]))
            for d in DIR.values():
                step(add(q, d), False)
        return got
    pick = None
    for c in sorted(by["comp"], key=lambda p: (-see(p)[0], p)):
        net = wired(c)
        a, b = ([q for q in by[k] if near(c, q) or q in net] for k in ("pr", "rr"))
        n, pr = body.cells[c]
        v = 4 * bool(a and b) + bool(a) + bool(b) + 0.5 * any(near(c, q) for q in by["lever"]) + 0.3 * ("advanced" in n) + 0.2 * (pr.get("state") == "on") + 0.1 * any(near(c, q) for q in by["mon"])
        if not pick or v > pick[0]:
            pick = (v, c, a, b)
    out = {"computer": None, "pr": None, "rr": None, "lists": by}
    if pick:
        c = pick[1]
        n, pr = body.cells[c]
        be = body.be.get(c, {})
        out["computer"] = {"pos": list(c), "kind": short(n), "facing": pr.get("facing"), "advanced": "advanced" in n, "id": be.get("ComputerId"), "label": be.get("Label")}

        def face(q):
            return body.cells[q][1].get("facing", "north")
        pairs = [(face(a) != face(b), a, b) for a in pick[2] for b in pick[3]]
        if pairs:
            _, out["pr"], out["rr"] = min(pairs)
        else:
            out["pr"], out["rr"] = (pick[2] or [None])[0], (pick[3] or [None])[0]
        out["reached"] = pick[2]
        out["off"] = []
        out["net"] = wired(c, out["off"])
        f = pr.get("facing", "north")
        for q in by["lever"]:
            if near(c, q):
                d = NAME[tuple(q[i] - c[i] for i in range(3))]
                out["lever"] = {"up": "top", "down": "bottom", f: "front", OPP.get(f): "back", CCW.get(f): "left", CW.get(f): "right"}[d]
        out["touching"] = [q for q in by["mon"] if near(c, q)]
    return out


def screens(body, L):
    """Monitors as whole screens: blocks that touch and look the same way"""
    left, out = set(L), []
    while left:
        p = min(left)
        f = body.cells[p][1].get("facing")
        todo, g = [p], []
        left.discard(p)
        while todo:
            q = todo.pop()
            g.append(q)
            for d in DIR.values():
                r = add(q, d)
                if r in left and body.cells[r][1].get("facing") == f and body.cells[r][0] == body.cells[p][0]:
                    left.discard(r)
                    todo.append(r)
        ext = [max(q[i] for q in g) - min(q[i] for q in g) + 1 for i in range(3)]
        flat = body.cells[p][1].get("orientation", "north") in ("up", "down")
        w = max(ext[0], ext[2])
        out.append({"pos": list(p), "size": [w, min(ext[0], ext[2]) if flat else ext[1]], "facing": f, "advanced": "advanced" in body.cells[p][0], "blocks": len(g), "cells": g})
    return out


def wheels(body, see, mass, I):
    """Wheel mounts: hub, radius, spring. The numbers are those of WheelMountBlockEntity.sable$physicsTick."""
    out = []
    for p, (n, pr) in sorted(body.cells.items()):
        if not short(n).endswith("wheel_mount") and short(n) != "wheel_mount":
            continue
        be, f = body.be.get(p, {}), pr.get("facing") or pr.get("horizontal_facing")
        stack = be.get("CurrentStack") or be.get("HeldItem") or {}
        tire = stack.get("id") if isinstance(stack, dict) else None
        d = DIR.get(f, (0, 0, 0)) if f in CW else (0, 0, 0)
        c = DIR[CW[f]] if f in CW else (0, 0, 0)
        out_ = 0.0 if short(n).startswith("centered") else 1.0
        lon, lat, up = (float(be.get("Tracks%sOffset" % k) or 0) for k in ("Longitudinal", "Lateral", "Height"))
        hub = tuple(p[i] + 0.5 + d[i] * (out_ + lon) + c[i] * lat + (up if i == 1 else 0) for i in range(3))
        w = {"pos": list(p), "block": n, "facing": f, "tire": tire, "radius": TIRE.get(tire, 0.96875), "knownTire": tire in TIRE, "hasData": p in body.be,
             "strength": float(be.get("ScrollValue") or 10), "hub": [round(x, 4) for x in hub]}
        w["f"], w["r"], w["u"] = see(hub)
        w["bf"], w["br"], w["bu"] = see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5))
        nm = 1 / (1 / mass + w["f"] ** 2 / I[0] + w["r"] ** 2 / I[1]) if mass else 1.0      # the mass this wheel feels
        s = min(nm, w["strength"])
        w["k"], w["drag"] = 400 * s * float(be.get("TracksWheelSpringMultiplier") or 1), 1.5 * s      # force per block of spring; rolling drag per m/s (0.075 x 20 x s)
        out.append(w)
    return out


def rows(W):
    """Front and back wheels as setup.lua tells them apart: the biggest gap between them -> (steered, main, tail wheel?)"""
    if len(W) < 2:
        return W, W, False
    s = sorted(W, key=lambda w: -w["bf"])
    i = max(range(len(s) - 1), key=lambda j: s[j]["bf"] - s[j + 1]["bf"]) + 1
    front, back = s[:i], s[i:]
    tail = abs(front[0]["bf"]) < abs(back[0]["bf"])
    return (back, front, True) if tail else (front, back, False)


def side_of_plus(facing, first):
    """The side of a flap bearing that turns it the positive (right-hand) way about its axis: CompactFlapBearingBlock"""
    x = facing in ("east", "west")
    if facing in ("up", "down"):
        return "south" if first else "west"
    h = CCW[facing]
    if first == x:
        return h
    ring = ["up", "north", "down", "south"] if x else ["up", "east", "down", "west"]      # Direction.getClockWise(axis)
    return ring[(ring.index(h) + 1) % 4]


def surfaces(body, see, turn, I, rr):
    """Every bearing that moves something, what hangs on it and what that does to the aircraft"""
    out, asm = [], {m["anchor"]: m for m in body.moving if m["anchor"]}
    for p, (n, pr) in sorted(body.cells.items()):
        s, f = short(n), pr.get("facing")
        if not (("bearing" in s or s == "compact_swivel_flap") and "propeller" not in s and "radar" not in s and "sonar" not in s and "link_block" not in s) or f not in DIR:
            continue
        be, m = body.be.get(p, {}), asm.get(p)
        cells = m["cells"] if m else body.pick_up(p, f)
        E = [e for q, (a, b) in cells.items() for e in [element(q, a, b, turn, see, True)] if e]
        lim = be.get("ScrollValue")
        usable = "flap_bearing" in s
        o = {"pos": list(p), "block": n, "facing": f, "usable": usable, "analog": "analog" in s, "assembled": bool(m), "blocks": len(cells), "sails": len(E), "limit": lim,
             "speed": be.get("Speed"), "group": None, "cells": cells, "E": E, "hasData": p in body.be}
        o["f"], o["r"], o["u"] = see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5))
        axis = [abs(c) for c in DIR[f]]
        o["axis"] = "xyz"[axis.index(1)]
        a = turn(axis)
        o["hinge"] = "upright" if o["axis"] == "y" else "along" if abs(a[0]) > 0.5 else "across"
        deg = float(lim) if isinstance(lim, (int, float)) and lim else 90.0 if o["hasData"] or not usable else 20.0
        o["deg"] = deg
        d = min(deg, 45.0)
        # a right-hand turn in the world is a left-hand one seen in (ahead, right, up)
        o["effect"] = aero.flap(E, (o["f"], o["r"], o["u"]), a, -d, I) if E else [0.0, 0.0, 0.0]
        if usable:
            o["plus"] = side_of_plus(f, str(pr.get("axis_along_first")) == "true")
        out.append(o)
    use = [o for o in out if o["usable"] and o["sails"]]
    lift = [o for o in use if o["hinge"] == "across"]
    for o in use:
        if o["hinge"] == "upright":
            o["group"] = ["yaw"]
    wide = max([abs(o["r"]) for o in lift] or [0])
    far = max([abs(o["f"]) for o in lift] or [0])
    outer = any(abs(o["f"]) < 0.6 * far and abs(o["r"]) >= 0.65 * wide for o in lift)
    for o in lift:      # the same rule as groups() in setup.lua
        inner = outer and abs(o["r"]) < 0.65 * wide and abs(o["f"]) < 0.25 * far
        if abs(o["r"]) > 1.5 and abs(o["r"]) >= 0.45 * wide and abs(o["f"]) < 0.6 * far and not inner:
            o["group"] = ["roll"]
        elif abs(o["f"]) >= 0.25 * far:
            o["group"] = ["pitch"]
    both = bool(lift) and not (any(o["group"] == ["roll"] for o in lift) and any(o["group"] == ["pitch"] for o in lift))
    if both:
        for o in lift:
            o["group"] = ["pitch", "roll"] if abs(o["r"]) > 1.5 else ["pitch"]
    else:      # level with the balance point, with a twin on the other wing: landing flaps
        for o in lift:
            if not o["group"] and abs(o["r"]) > 0.8 and any(q is not o and abs(q["r"] + o["r"]) < 1.2 and abs(q["f"] - o["f"]) < 1.2 for q in lift):
                o["group"] = ["flap"]
    prof = {}
    for ax, i in (("pitch", 0), ("roll", 1), ("yaw", 2)):
        for o in use:
            if not o["group"] or ax not in o["group"] or abs(o["effect"][i]) < 1e-7:
                continue
            side = o["plus"] if o["effect"][i] > 0 else OPP[o["plus"]]
            o.setdefault("sides", {})[ax] = side
            if rr:
                rel = to_rel(tuple(o["pos"][k] - rr[0][k] for k in range(3)), rr[1])
                e = {"1": rel[0], "2": rel[1], "3": rel[2], "pos": word(side, rr[1]), "neg": word(OPP[side], rr[1])}
                if ax == "roll":
                    e["flap"] = 0 if both else -1 if o["r"] > 0 else 1
                prof.setdefault(ax, []).append(e)
    for o in use:      # landing flaps: "pos" = the rear edge goes down (up would roll the aircraft to that flap's own side)
        if o["group"] == ["flap"] and abs(o["effect"][1]) >= 1e-7:
            side = o["plus"] if o["effect"][1] * o["r"] < 0 else OPP[o["plus"]]
            o.setdefault("sides", {})["flap"] = side
            if rr:
                rel = to_rel(tuple(o["pos"][k] - rr[0][k] for k in range(3)), rr[1])
                prof.setdefault("flap", []).append({"1": rel[0], "2": rel[1], "3": rel[2], "pos": word(side, rr[1]), "neg": word(OPP[side], rr[1])})
    for l in prof.values():
        l.sort(key=lambda e: (e["1"], e["2"], e["3"]))
    return out, prof, both


def wings(body, see, turn, skip=()):
    """The blocks that carry the aircraft or steady it, in groups that touch and look the same way (without those on bearings)"""
    K = {p: (n, lift_kind(n, pr)) for p, (n, pr) in body.cells.items() if p not in skip}
    K = {p: v for p, v in K.items() if v[1]}
    left, out, E = set(K), [], []
    for p in sorted(K):
        E.append(see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5)) + turn(DIR[K[p][1][3]]) + K[p][1][:3])
        if p not in left:
            continue
        left.discard(p)
        todo, g = [p], []
        while todo:
            q = todo.pop()
            g.append(q)
            for d in DIR.values():
                r = add(q, d)
                if r in left and K[r][1] == K[p][1]:
                    left.discard(r)
                    todo.append(r)
        L, kp, kd, d = K[p][1]
        out.append({"block": K[p][0], "facing": d, "count": len(g), "lift": L, "across": kp, "drag": kd, "centre": [round(sum(q[i] for q in g) / len(g) + 0.5, 3) for i in range(3)],
                    "blocks": [list(q) for q in g]})
    return out, E
