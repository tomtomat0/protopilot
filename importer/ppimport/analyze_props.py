"""Propellers that drive a plane: which ones push along the nose, what sets their speed, and how hard they push.

One speed controller (or motor with a computer connection) = one engine for the autopilot, with all propellers behind it. Formulas of the mod
(suite/reports/parts-a.md): bearing with sails F = sails^1.5 x rpm x 0.2, nothing left at sqrt(sails) x rpm x 0.05 blocks per second;
propeller without sails F = rpm, nothing left at 0.1 x rpm. Which way round it has to turn cannot be seen from the blocks: the setup in the game tries it."""
import math
import re

from . import kinetics
from .analyze_geo import DIR, add, short

BLADE = re.compile(r"(^sail_frame$|_sail$|_wool$|symmetric_sail)")
CALL = {"speed controller": ("Create_RotationSpeedController", "setTargetSpeed")}
TOP = 256.0


def strength(q, rpm):
    """(push standing still, speed at which nothing is left, seconds it needs to follow, power it asks for)"""
    s = q["sails"]
    if q["big"]:
        return s ** 1.5 * rpm * 0.2, math.sqrt(s) * rpm * 0.05, 0.125 * math.sqrt(s), max(s, 2) * 2.0 * rpm
    return rpm * 1.0, 0.1 * rpm, 0.31, 4.0 * rpm


def find(body, turn):
    """All propellers of the hull: [{pos, block, facing, big, sails, along (pushes along the nose axis), drive (kinetics.trace)}]"""
    out = []
    spun = {m["anchor"]: m for m in body.moving if "propeller" in m["type"]}
    for p, (n, pr) in sorted(body.cells.items()):
        s = short(n)
        big = s.endswith("propeller_bearing")
        f = "up" if s == "smart_propeller" else pr.get("facing")
        if not big and s not in kinetics.SMALL or f not in DIR:
            continue
        sails, hub = 0, add(p, DIR[f]) if big else p
        if big:
            B = spun[p]["cells"] if p in spun else body.pick_up(p, f)
            if p not in spun and len(B) > 0.5 * len(body.cells):      # glued to the hull by mistake
                B = {}
            sails = sum(1 for m, _ in B.values() if BLADE.search(short(m)))
        out.append({"pos": p, "hub": hub, "block": n, "facing": f, "big": big, "sails": sails, "along": abs(turn(DIR[f])[0]) > 0.7, "drive": kinetics.trace(body.cells, body.be, p)})
    return out


def engines(body, turn, see, no=()):
    """-> (engines, trouble, propellers). engines: [{pos: the control, kind, call, hi: its full speed, thrust, a, tau, n, sails, propellers, r_: place seen from the
    centre of mass, short: the power is not enough for full speed, sure}]. trouble: [{pos: propellers, why: "none" | "clutch" | "transmission" | "shaft" | "sails" | "mixed", at}]"""
    P = [q for q in find(body, turn) if q["pos"] not in no]
    trouble, groups, uses = [], {}, {}

    def bad(q, why, at=None):
        for t in trouble:
            if t["why"] == why and t["at"] == at:
                t["pos"].append(q["pos"])
                return
        trouble.append({"why": why, "at": at, "pos": [q["pos"]]})
    for q in P:
        q["ctl"] = next((c for c in q["drive"]["controls"] if c["kind"] == "speed controller"), None) or next((c for c in q["drive"]["controls"] if c["kind"] == "motor"), None)
        if q["ctl"]:
            uses.setdefault(tuple(q["ctl"]["pos"]), []).append(q)
    for q in P:
        if not q["along"]:
            continue
        if q["big"] and not q["sails"]:
            bad(q, "sails")
        elif not q["ctl"]:
            K = [c for c in q["drive"]["controls"]]
            c = next((c for c in K if c["kind"] == "analog transmission"), None) or next(iter(K), None)
            bad(q, "transmission" if c and c["kind"] == "analog transmission" else "clutch" if c else "shaft" if q["drive"]["sources"] else "none", tuple(c["pos"]) if c else None)
        elif any(not x["along"] for x in uses[tuple(q["ctl"]["pos"])]):
            bad(q, "mixed", tuple(q["ctl"]["pos"]))
        else:
            groups.setdefault(tuple(q["ctl"]["pos"]), []).append(q)

    def speed(q, hi):      # of the propeller, when its control is at hi
        return hi * abs(q["ctl"].get("ratio") or 1.0)
    out = []
    for at, Q in sorted(groups.items()):
        out.append({"pos": at, "Q": Q, "hi": min([TOP] + [TOP / max(abs(q["ctl"].get("ratio") or 1.0), 1e-6) for q in Q]), "short": None})
    nets = {}      # everything on the same machines shares their power
    for q in P:
        k = tuple(sorted(tuple(s["pos"]) for s in q["drive"]["sources"]))
        if k and all(s["rpm"] and s["su"] for s in q["drive"]["sources"]):
            nets.setdefault(k, []).append(q)
    for net in nets.values():
        have = sum(s["rpm"] * s["su"] for s in net[0]["drive"]["sources"])
        mine = [e for e in out if any(q in net for q in e["Q"])]
        need = sum(strength(q, speed(q, e["hi"]))[3] for e in mine for q in e["Q"] if q in net)
        rest = sum(strength(q, q["drive"]["rpm"])[3] for q in net if not any(q in e["Q"] for e in mine))
        if mine and need + rest > have * 1.001:
            f = max(have - rest, 0.05 * need) / need
            for e in mine:
                e["short"] = (have, need + rest)
                e["hi"] *= f
    for e in out:
        S = [strength(q, speed(q, e["hi"])) for q in e["Q"]]
        F = sum(s[0] for s in S)
        c = e["Q"][0]["ctl"]
        kind, call = CALL.get(c["kind"]) or kinetics.MOTORS[short(c["block"])]
        n = len(e["Q"])
        at = [sum(s[0] * see([v + 0.5 for v in q["hub"]])[i] for s, q in zip(S, e["Q"])) / F for i in range(3)]
        e.update(hi=round(e["hi"]), kind=kind, call=call, control=c["kind"], block=c["block"], thrust=F, a=sum(s[0] * s[1] for s in S) / F, tau=sum(s[0] * s[2] for s in S) / F, n=n,
                 sails=round(sum(q["sails"] for q in e["Q"]) / n) if e["Q"][0]["big"] else 1, big=e["Q"][0]["big"], rpm=max(speed(q, e["hi"]) for q in e["Q"]), propellers=[q["pos"] for q in e["Q"]], rs=[see([v + 0.5 for v in q["hub"]])[1] for q in e["Q"]], r_=at,
                 facing=e["Q"][0]["facing"], power=all(q["drive"]["sources"] for q in e["Q"]),
                 known=all(s["su"] and s["rpm"] or "creative" in s["block"] for q in e["Q"] for s in q["drive"]["sources"]),
                 between=sorted({(k["kind"], tuple(k["pos"])) for q in e["Q"] for k in q["drive"]["controls"] if k["kind"] not in ("speed controller", "motor")}))
        if c["kind"] == "motor":      # (measured in the game: motor and propeller face the same way: a negative speed pushes that way)
            same = e["Q"][0]["facing"] == c.get("facing")
            ahead = turn(DIR[e["Q"][0]["facing"]])[0] > 0
            e["hi"] *= -1 if same == ahead else 1
        del e["Q"]
    return out, trouble, P


def places(rel, e):
    """The propellers behind one control, from the left: [[x, y, z seen from the computer, blocks to the right of the middle]] (the computer reads there how they turn)"""
    return sorted(([*rel(p), round(s, 1)] for p, s in zip(e["propellers"], e["rs"])), key=lambda o: (o[3], o))


def entry(rel, e):
    """The engine as it stands in /aircraft.txt (read by FR.propWrap in fms.lua). rel: block -> place seen from the computer"""
    r = lambda v, k=3: round(v, k)      # noqa: E731
    out = [{1: x, 2: y, 3: z, "r": s} for x, y, z, s in places(rel, e)]
    at = rel(e["pos"])
    return {1: at[0], 2: at[1], 3: at[2], "prop": {"ctl": {"per": {"router": list(at)}, "call": e["call"], "hi": e["hi"], "unit": "rpm", "kind": e["kind"]}, "F": r(e["thrust"], 1), "a": r(e["a"], 2),
                                                      "tau": r(e["tau"]), "n": e["n"], "sails": e["sails"], "r": r(e["r_"][1], 1), "out": out}}
