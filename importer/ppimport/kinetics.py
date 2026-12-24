"""Follows shafts, cogwheels, belts and gearboxes from a propeller back to its engine: how fast can it turn, and what sets its speed?
(The same as suite/app/ppsuite/kinetics.py; here every control also says how fast the propeller turns for one turn of it: "ratio".)
Geometry as Create does it (shaft faces meet, cogs mesh, a large cog turns a small one twice as fast). What this does not know (chains between
cogs, other mods' gears) ends the search; then the speed the save stored counts, and if there is none the answer says that it is a guess."""
import re
from collections import deque

from .analyze_geo import DIR, OPP, add, short

AX = {"x": ("west", "east"), "y": ("down", "up"), "z": ("north", "south")}
AXIS_OF = {"west": "x", "east": "x", "down": "y", "up": "y", "north": "z", "south": "z"}
# rpm, power per rpm (su), from suite/parts/aeronautics.json and addons.json. The others: speed set by the player or by the boiler, so not known here.
SOURCES = {"portable_engine": (32, 64), "huge_diesel_engine": (224, 16384 / 224), "large_diesel_engine": (96, 8192 / 96), "diesel_engine": (96, 64), "electric_motor": (256, 64), "stirling_engine": (256, 16),
           "gas_turbine_gearbox": (64, 1024), "turboshaft_gearbox": (256, 512)}
MACHINES = ("creative_motor", "steam_engine", "powered_shaft", "powered_engine_shaft", "water_wheel", "windmill_bearing", "hand_crank")
GAUGES = ("directional_gearshift", "stressometer", "speedometer")      # the shaft goes straight through; facing and axis_along_first say along which axis
SMALL = ("andesite_propeller", "wooden_propeller", "smart_propeller")


def _dir_shift(pr):
    """directional gearshift, analog flap ...: facing and axis_along_first say which way the shaft goes"""
    f, first = AXIS_OF.get(pr.get("facing"), "y"), str(pr.get("axis_along_first")) == "true"
    rest = [a for a in "xyz" if a != f]
    return rest[0 if first else 1]


def ends(n, pr):
    """The sides on which a shaft sticks out"""
    s, ax, f = short(n), pr.get("axis"), pr.get("facing")
    if "encased" in s and "cogwheel" in s:
        lo, hi = AX.get(ax, AX["y"])
        return [d for d, k in ((lo, "bottom_shaft"), (hi, "top_shaft")) if str(pr.get(k)) == "true"]
    if s.endswith("gearbox") and not s.endswith(("turbine_gearbox", "turboshaft_gearbox")):      # also those of other mods (createcasing:industrial_iron_gearbox)
        return [d for d in DIR if AXIS_OF[d] != ax]
    if s.endswith("propeller_bearing") or s in ("andesite_propeller", "wooden_propeller"):
        return [OPP[f]] if f in OPP else []
    if s == "smart_propeller":      # it stands on its shaft, or hangs from it; "axis" is the hinge (seen in the game)
        return ["up" if str(pr.get("ceiling")) == "true" else "down"]
    if s.endswith("portable_engine") or s in ("creative_motor", "electric_motor"):
        return [f] if f in OPP else []
    if s == "belt":
        if pr.get("part") not in ("start", "end", "pulley"):
            return []
        a = "y" if pr.get("slope") == "sideways" else "x" if AXIS_OF.get(f) == "z" else "z"
        return list(AX[a])
    if s in GAUGES:
        return list(AX[_dir_shift(pr)])
    if s.endswith("tilt_adapter"):      # the axis is a facing or an axis, depending on the version
        return list(AX[AXIS_OF[f]]) if f in OPP else list(AX.get(ax, ()))
    if "swivel_bearing" in s or s.endswith("diesel_engine"):
        return list(AX[AXIS_OF[f]]) if f in OPP else []
    if s.endswith("water_wheel") and ax not in AX and f in OPP:
        return list(AX[AXIS_OF[f]])
    if ax in AX and (s in ("shaft", "cogwheel", "large_cogwheel", "clutch", "inverted_clutch", "gearshift", "sequenced_gearshift", "rotation_speed_controller", "analog_transmission", "powered_shaft",
                           "powered_engine_shaft", "smart_propeller", "flywheel", "water_wheel", "large_water_wheel") or "encased_shaft" in s or "chain_drive" in s or "chain_gearshift" in s or "metal_girder_encased_shaft" in s):
        return list(AX[ax])
    return []


MOTORS = {"creative_motor": ("Create_CreativeMotor", "setGeneratedSpeed"), "electric_motor": ("electric_motor", "setSpeed")}      # motors with a peripheral of their own


def cog(n):
    s = short(n)
    if "chain" in s or "cogwheel" not in s and s != "analog_transmission":
        return None
    return "large" if "large" in s else "small"


def around(cells, p):
    """[(neighbour that turns with p, its speed for one turn of p, how)]"""
    n, pr = cells[p]
    s, out = short(n), []
    for d in ends(n, pr):
        q = add(p, DIR[d])
        if q in cells and OPP[d] in ends(*cells[q]):
            out.append((q, 1.0, "shaft"))
    k, ax = cog(n), pr.get("axis")
    if k and ax in AX:
        flat = [DIR[d] for d in DIR if AXIS_OF[d] != ax]
        for a in flat:
            q = add(p, a)
            if k == "small" and q in cells and cog(cells[q][0]) == "small" and cells[q][1].get("axis") == ax:
                out.append((q, 1.0, "cog"))
            for b in flat:
                if sum(x * y for x, y in zip(a, b)) or a >= b:
                    continue
                q = add(add(p, a), b)
                if q in cells and cells[q][1].get("axis") == ax and cog(cells[q][0]) not in (None, k):
                    out.append((q, 2.0 if k == "large" else 0.5, "cog"))
        if k == "large":      # two large cogs at a right angle: one step along each axis
            for other in "xyz":
                if other == ax:
                    continue
                for i in AX[ax]:
                    for j in AX[other]:
                        q = add(add(p, DIR[i]), DIR[j])
                        if q in cells and cog(cells[q][0]) == "large" and cells[q][1].get("axis") == other:
                            out.append((q, 1.0, "cog"))
            q = add(p, DIR["down"])
            if q in cells and short(cells[q][0]) == "rotation_speed_controller":
                out.append((q, 1.0, "controller"))
    if s == "rotation_speed_controller":
        q = add(p, DIR["up"])
        if q in cells and cog(cells[q][0]) == "large":
            out.append((q, 1.0, "controller"))
    if s == "belt" and pr.get("facing") in DIR:
        f, sl = DIR[pr["facing"]], pr.get("slope")
        step = (0, 1, 0) if sl == "vertical" else (f[0], 1, f[2]) if sl == "upward" else (f[0], -1, f[2]) if sl == "downward" else f
        for g in (1, -1):
            q = add(p, step, g)
            if q in cells and short(cells[q][0]) == "belt" and cells[q][1].get("facing") == pr["facing"] and cells[q][1].get("slope") == sl:
                part, qp = pr.get("part"), cells[q][1].get("part")
                if not ({part, qp} == {"start", "end"} and (part == "start") == (g < 0) and sl != "vertical"):
                    out.append((q, 1.0, "belt"))
    if "chain_drive" in s or "chain_gearshift" in s:
        for d in DIR.values():
            q = add(p, d)
            if q in cells and ("chain_drive" in cells[q][0] or "chain_gearshift" in cells[q][0]) and cells[q][1].get("axis") == ax and "none" not in (pr.get("part"), cells[q][1].get("part")) \
                    and AXIS_OF[next(k for k, v in DIR.items() if v == d)] != ax:
                out.append((q, 1.0, "chain"))
    if s == "steam_engine" and pr.get("facing") in DIR:
        d = {"floor": DIR["up"], "ceiling": DIR["down"]}.get(pr.get("face"), DIR[pr["facing"]])
        q = add(p, d, 2)
        if q in cells:
            out.append((q, 1.0, "engine"))
    return out


def swivel_drive(cells, be, p, limit=600):
    """What turns the swivel bearing at p? Its own small cogwheel follows a shaft: only a tilt adapter on the way sets an ANGLE (content.blocks.swivel_bearing
    and Create Propulsion's tilt_adapter). -> {"kind": "tilt adapter" | "speed controller" | "gearshift" | "shaft" | "", "pos", "block"}"""
    ax = AXIS_OF.get(cells[p][1].get("facing"), "y")
    flat = [DIR[d] for d in DIR if AXIS_OF[d] != ax]
    first = [add(p, a) for a in flat if cog(cells.get(add(p, a), ("",))[0]) == "small"] + [add(add(p, a), b) for a in flat for b in flat if a < b and not sum(x * y for x, y in zip(a, b)) and cog(cells.get(add(add(p, a), b), ("",))[0]) == "large"]
    first = [q for q in first if cells[q][1].get("axis") == ax]
    seen, todo, kind = {p} | set(first), deque(first), "shaft" if first else ""
    found = {}
    while todo and len(seen) < limit:
        q = todo.popleft()
        s = short(cells[q][0])
        k = "tilt adapter" if s.endswith("tilt_adapter") else "gearshift" if "gearshift" in s else "speed controller" if s == "rotation_speed_controller" else None
        if k:
            found.setdefault(k, q)
            if k != "gearshift":
                continue      # what stands behind it belongs to the engine
        if "swivel_bearing" in s or s.endswith("propeller_bearing") or s.endswith(SMALL):
            continue
        for r, _, _ in around(cells, q):
            if r not in seen:
                seen.add(r)
                todo.append(r)
    for k in ("tilt adapter", "gearshift", "speed controller"):
        if k in found:
            return {"kind": k, "pos": list(found[k]), "block": cells[found[k]][0]}
    return {"kind": kind, "pos": None, "block": None}


def links(cells, be, p):
    """Redstone links next to a block that receive: [{"a", "b": the two items of the frequency, "side": on which side, "pos", "analog"}]"""
    out = []
    for d, v in DIR.items():
        q = add(p, v)
        n, pr = cells.get(q, ("", {}))
        s = short(n)
        if s in ("redstone_link", "modulating_linked_receiver", "directional_linked_receiver") and pr.get("facing") == d:      # it hangs on this block
            e = be.get(q, {})
            if s == "redstone_link" and str(pr.get("receiver")) != "true":
                continue
            item = lambda k: str((e.get(k) or {}).get("id") or "")
            out.append({"a": item("FrequencyFirst"), "b": item("FrequencyLast"), "side": d, "pos": list(q), "block": n})
    return out


def trace(cells, be, start, limit=4000):
    """-> {"rpm", "sure": bool, "why", "sources": [{pos, block, rpm, su, ratio}], "controls": [{pos, block, kind, links}], "swivels": [pos], "network"}"""
    seen, todo = {start: 1.0}, deque([start])
    src, ctl, swivel, free = [], [], [], False      # free: a speed controller stands between, the engine's speed does not matter
    behind, came = set(), {}
    while todo and len(seen) < limit:
        p = todo.popleft()
        n, pr = cells[p]
        s = short(n)
        r = seen[p]
        if p != start:
            m = next((m for m in list(SOURCES) + list(MACHINES) if s.endswith(m) or m in s), None)
            if m:
                e = be.get(p, {})
                rpm, su = SOURCES.get(m, (None, None))
                if m == "creative_motor":
                    rpm = abs(e.get("ScrollValue") or 16)
                if abs(e.get("Speed") or 0) > 0.01:
                    rpm = abs(e["Speed"])
                if s in MOTORS and p not in behind:      # a computer sets its speed itself (setGeneratedSpeed, setSpeed): what it is set to now says nothing
                    rpm = 256.0
                    ctl.append({"pos": list(p), "block": n, "kind": "motor", "links": [], "set": e.get("ScrollValue"), "ratio": 1 / r, "facing": pr.get("facing")})
                src.append({"pos": list(p), "block": n, "rpm": rpm, "su": su, "ratio": None if p in behind else 1 / r})
            kind = {"rotation_speed_controller": "speed controller", "analog_transmission": "analog transmission", "clutch": "clutch", "inverted_clutch": "inverted clutch", "gearshift": "gearshift", "directional_gearshift": "directional gearshift",
                    "sequenced_gearshift": "sequenced gearshift", "adjustable_chain_gearshift": "chain gearshift"}.get(s)
            if kind:
                ctl.append({"pos": list(p), "block": n, "kind": kind, "links": links(cells, be, p), "set": be.get(p, {}).get("ScrollValue"), "ratio": 1 / r})
            if "swivel_bearing" in s:
                swivel.append(list(p))
            if s.endswith("propeller_bearing") or s.endswith(SMALL):      # another propeller on the same shaft: not a way to an engine
                continue
        for q, f, how in around(cells, p):
            if q not in seen:
                came[q] = p
                seen[q] = r * f
                if p in behind or how == "controller" and s != "rotation_speed_controller":
                    behind.add(q)
                    free = True
                todo.append(q)
    way = set()      # only what stands between the propeller and an engine counts, not the branches to other propellers
    for q in src:
        p = tuple(q["pos"])
        while p != start and p not in way:
            way.add(p)
            p = came[p]
    if way:
        ctl, swivel = [c for c in ctl if tuple(c["pos"]) in way], [p for p in swivel if tuple(p) in way]
        free = any(c["kind"] == "speed controller" for c in ctl)
    motor = next((c for c in ctl if c["kind"] == "motor"), None)
    e = be.get(start, {})
    now = abs(e.get("Speed") or 0)
    known = [q["rpm"] * q["ratio"] for q in src if q["rpm"] and q["ratio"]]
    if free:
        rpm, sure, why = 256.0, True, "a speed controller can set it to anything up to 256"
    elif motor:
        rpm, sure, why = min(256.0, 256.0 * abs(motor["ratio"])), True, "the computer sets the speed of its motor, up to 256"
    elif now > 0.01:
        rpm, sure, why = now, True, "it turned this fast when the game saved it"
    elif known:
        rpm, sure, why = min(256.0, max(known)), True, "from its engine and the gears between"
    else:
        other = [abs(be.get(p, {}).get("Speed") or 0) / r for p, r in seen.items() if p != start]
        other = [v for v in other if v > 0.01]
        if other:
            rpm, sure, why = min(256.0, max(other)), True, "from the speed of the shafts that drive it when the game saved it"
        else:
            rpm, sure, why = 128.0, False, "a guess: I could not follow the shafts to an engine whose speed is known"
    same = [list(p) for p in seen if p != start and (short(cells[p][0]).endswith("propeller_bearing") or short(cells[p][0]) in SMALL)]
    return {"rpm": rpm, "sure": sure, "why": why, "sources": src, "controls": ctl, "swivels": swivel, "sameShaft": same, "free": free, "reach": len(seen)}
