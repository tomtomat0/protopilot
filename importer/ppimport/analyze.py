"""Protopilot Import, part B: from the blocks of an aircraft to its weight, balance, engines, wheels, control surfaces and autopilot profile.

analyze(model, configs=None) -> analysis      see importer/CONTRACT.md. configs: the game's config folder (or {file name: text}); None: found from
the place of the file. More than the contract asks for, for the tuner: "aero" (forces worked out from the sails), "thrust", "stand" (how it stands
on its wheels), "frame" (the routers), and in every engine, wheel and surface the place seen from the centre of mass: f ahead, r right, u up.
model["glue"] = [[x0,y0,z0,x1,y1,z1]] may give the super glue of a schematic; without it the schematic file is asked."""
import math
import os
import re

from . import analyze_aero as aero, analyze_engines as eng, analyze_findings as find, analyze_lift as lift, analyze_parts as parts, analyze_props as props
from .analyze_geo import DIR, G, Body, add, to_rel

K_OF = {"west": 0, "south": 1, "east": 2, "north": 3}


def r1(v):
    return math.floor(v * 10 + 0.5) / 10


def glue(model):
    """Super glue of a schematic: the reader does not pass it on, so it is read here (only reading)"""
    s = model.get("source") or {}
    if s.get("kind") != "schematic" or not os.path.isfile(str(s.get("path") or "")):
        return []
    from . import reader_schematic as rs
    B = rs.bodies(rs.parse(s["path"], True))
    have = {tuple(b[:3]) for b in (model.get("blocks") or [])[:400]}
    out = []
    for b in B:
        if have and have <= {tuple(q[:3]) for q in b["blocks"]}:
            for i, p, d in b["entities"]:
                if i == "create:super_glue" and len(d.get("From") or []) == 3 and len(d.get("To") or []) == 3:
                    out.append([p[k] + float(d["From"][k]) for k in range(3)] + [p[k] + float(d["To"][k]) for k in range(3)])
            break
    return out


def analyze(model, configs=None):
    A = {"format": 1, "source": model.get("source"), "mass": 0.0, "com": [0.0, 0.0, 0.0], "inertia": [0.0, 0.0, 0.0], "forward": "north", "size": {}, "engines": [], "props": [], "wheels": [],
         "surfaces": [], "wings": [], "computer": None, "routers": [], "monitors": [], "fuel": [], "profile": {}, "unknown": [], "confidence": {}, "findings": [], "notes": []}
    try:
        _analyze(model, configs, A)
    except Exception as e:      # a strange build must not stop the program: what is known until here is given back
        import traceback
        A["trace"] = traceback.format_exc()
        A["findings"].insert(0, {"level": "error", "text": "This build could not be worked out completely (%s: %s)." % (type(e).__name__, str(e)[:120]),
                                 "fix": "Please report this together with the file. The numbers below are not complete."})
    return A


def _analyze(model, configs, A):
    N = A["notes"]
    if "glue" not in model:
        try:
            model = dict(model, glue=glue(model))
        except Exception as e:
            N.append("The super glue in the schematic could not be read (%s); what a flap bearing would pick up is found from sails and sticky blocks alone." % type(e).__name__)
    body = Body(model)
    if not body.all:
        A["findings"].append({"level": "error", "text": "There are no blocks in this build.", "fix": "Choose another one."})
        return
    cfg, where = eng.config(configs, model.get("source"))
    rules = eng.Rules(cfg)
    N.append("Thruster strength: " + ("from the game's settings (%s)." % where if where else "the mod's normal values, because the settings of the game (config/createpropulsion-common.toml) were not found."))

    # ---- which blocks carry in the air: each mod has its own numbers ----
    A["liftRead"], A["liftUnknown"] = lift.look(body.all, body.table.spaces, model.get("source"), model.get("places"))
    lift.use(A["liftRead"], A["liftUnknown"])
    if A["liftRead"]:
        N.append("Lift read from the files of the mods: " + ", ".join("%s (%.4g without an angle, %.4g with it)" % (k, v[0], v[1]) for k, v in sorted(A["liftRead"].items())[:8]))

    # ---- weight and balance ----
    M, com, I3, sure = body.weigh()
    if M <= 0:
        A["findings"].append({"level": "error", "text": "Nothing in this build has any weight.", "fix": "Choose another one."})
        return
    A["mass"], A["com"], A["inertia"] = round(M, 4), [round(c, 4) for c in com], [round(I3[k], 1) for k in "xyz"]
    N.append("Weights are those of the mods' own data (importer/ppimport/data/blockdata.json); a block that no mod gives a weight weighs 1, blocks one can walk through weigh nothing.")
    if body.unknown:
        N.append("Blocks of mods that are not in the weight table, counted as 1 each: " + ", ".join("%s (%d)" % kv for kv in sorted(body.unknown.items(), key=lambda kv: -kv[1])[:6]))
    saved = (model.get("saved") or {}).get("com")
    if saved:
        keep, body.moving = body.moving, []
        _, c0, _, _ = body.weigh()
        body.moving = keep
        d = math.dist(c0, saved)
        A["comCheck"] = round(d, 4)
        N.append("Check: the centre of mass of the fixed blocks is %.3f blocks from the one the game stored." % d + (" That is a lot: some block weighs something else in that game (other or older mods), so weight and balance here may be a little wrong." if d > 0.3 else ""))

    # ---- which way it flies ----
    E, other, fuel = eng.engines(body, rules)
    fix = model.get("fix") or {}      # what the player corrected: {"forward": direction, "ignore": [[x,y,z] of parts that are not what they look like]}
    no = {tuple(int(c) for c in p) for p in fix.get("ignore") or []}
    if no:
        E, other = [e for e in E if not no & {tuple(q) for q in e["blocks"]}], [o for o in other if tuple(o["pos"]) not in no]
        N.append("%d part(s) are left out because you said so." % len(no))
    fwd, cf, why = parts.heading(body, com, E, other)
    if fix.get("forward") in K_OF:
        fwd, cf, why = fix["forward"], 1.0, "you said so"
    A["forward"] = fwd
    N.append("Nose to the %s: %s." % (fwd, why))
    see, turn = parts.frame(com, fwd)
    across = "x" if DIR[fwd][2] else "z"
    I = (I3[across], I3["z" if across == "x" else "x"], I3["y"])      # nose up, roll, yaw

    # ---- computer and routers ----
    room = parts.control_room(body, see)
    A["computer"] = room["computer"]
    PR, RR = room["pr"], room["rr"]
    face = {p: body.cells[p][1].get("facing", "north") for p in room["lists"]["pr"] + room["lists"]["rr"]}
    A["routers"] = [{"pos": list(p), "kind": k, "facing": face[p], "used": p in (PR, RR)} for k, l in (("peripheral", "pr"), ("redstone", "rr")) for p in room["lists"][l]]
    A["monitors"] = parts.screens(body, room["lists"]["mon"])
    A["typewriters"] = [list(p) for p in room["lists"]["keys"]]
    for m in A["monitors"]:
        m["touchesComputer"] = any(tuple(q) in {tuple(b) for b in room.get("touching", [])} for q in [m["pos"]]) or bool(room.get("touching")) and m["blocks"] > 1 and \
            any(body.cells[q][1].get("facing") == m["facing"] and math.dist(q, m["pos"]) < 8 for q in room["touching"])
        m["farOnly"] = not m["touchesComputer"] and not any(tuple(q) in room.get("net", ()) for q in m.pop("cells"))
    ok = bool(PR and RR and face[PR] == face[RR])
    base = (PR, face[PR]) if PR else ((tuple(room["computer"]["pos"]) if room["computer"] else tuple(int(c // 1) for c in com)), fwd)
    rbase = (RR, face[RR]) if RR else base

    def rel(p, b=base):
        return list(to_rel(tuple(p[i] - b[0][i] for i in range(3)), b[1]))
    A["frame"] = {"router": list(base[0]), "facing": base[1], "redstoneRouter": list(rbase[0]), "real": ok}

    # ---- engines ----
    drive = []
    for e in E:
        e["r_"] = see(e.get("push") or [c + 0.5 for c in e["pos"]])
        e["way"] = "ahead" if e["facing"] == fwd else "back" if turn(DIR.get(e["facing"], (0, 1, 0)))[0] < -0.5 else "up" if e["facing"] == "up" else "down" if e["facing"] == "down" else "sideways"
        speaker = min(e["blocks"], key=lambda q: tuple(rel(q)))
        if e["way"] == "ahead":
            drive.append((e, speaker))
        A["engines"].append({"pos": list(speaker), "rel": rel(speaker), "kind": e["kind"], "blocks": len(e["blocks"]), "centre": [round(c + 0.5, 2) for c in e["pos"]], "direction": e["facing"], "way": e["way"],
                             "used": e["way"] == "ahead", "thrust": round(e["thrust"], 1), "free": e["free"], "scan": e["scan"], "fuel": e["fuel"], "inTank": e["inTank"], "burn": e.get("use"), "guess": e.get("guess"),
                             "f": round(e["r_"][0], 3), "r": round(e["r_"][1], 3), "u": round(e["r_"][2], 3)})
    A["otherDrive"] = [{"kind": o["kind"], "block": o["name"], "pos": list(o["pos"]), "facing": o["facing"]} for o in other]
    # propellers: only when no thruster pushes ahead (the autopilot drives one kind)
    PE, ptrouble, plist = props.engines(body, turn, see, no)
    pdrive = PE if not drive else []
    for e in PE:
        A["props"].append({"pos": list(e["pos"]), "rel": rel(e["pos"]), "kind": "propeller", "control": e["control"], "block": e["block"], "call": e["call"], "rpm": e["hi"], "propellers": [list(p) for p in e["propellers"]], "out": props.places(rel, e), "n": e["n"],
                           "sails": e["sails"], "big": e["big"], "used": bool(pdrive), "thrust": round(e["thrust"], 1), "a": round(e["a"], 2), "tau": round(e["tau"], 3), "f": round(e["r_"][0], 3), "r": round(e["r_"][1], 3),
                           "u": round(e["r_"][2], 3), "short": [round(v) for v in e["short"]] if e["short"] else None})
    T = sum(e["thrust"] for e, _ in drive) + sum(e["thrust"] for e in pdrive)
    A["thrust"] = round(T, 1)
    A["fuel"] = eng.tanks(body, rules)
    burn = sum(e.get("use") or 0 for e, _ in drive)
    total = sum(fuel.values())
    A["fuelTotal"], A["fuelMinutes"] = round(total), round(total / burn / 60, 1) if burn else None

    # ---- wings and flaps ----
    S, sprof, both = parts.surfaces(body, see, turn, I, (RR, face[RR]) if RR else rbase)
    hung = {q for s in S if not s["assembled"] and s["usable"] for q in s["cells"]}
    blades = {q for p, (n_, pr_) in body.cells.items() if n_.endswith("propeller_bearing") and pr_.get("facing") in DIR and p not in {m["anchor"] for m in body.moving}
              for q in body.pick_up(p, pr_["facing"])}      # what turns with a propeller is no wing
    blades = blades if len(blades) < 0.5 * len(body.cells) else set()
    hung |= blades
    turning = [m for m in body.moving if "propeller" in m["type"]]
    moved = {m["anchor"] for m in body.moving}
    A["wings"], Efix = parts.wings(body, see, turn, hung)
    rest = [e for m in [{"cells": {q: body.cells[q] for q in hung - blades}}] + [m for m in body.moving if m not in turning] for q, (n, pr) in m["cells"].items() for e in [parts.element(q, n, pr, turn, see)] if e]
    air = aero.whole(Efix + rest, M, I)
    A["aero"] = {k: (round(v, 7) if isinstance(v, float) else v) for k, v in air.items()}
    for s in S:
        o = {k: s[k] for k in ("pos", "block", "facing", "axis", "hinge", "usable", "analog", "assembled", "blocks", "sails", "limit", "deg", "speed", "group", "effect") if k in s}
        o["rel"] = list(to_rel(tuple(s["pos"][i] - rbase[0][i] for i in range(3)), rbase[1]))
        o["pr"] = rel(s["pos"])
        o["effect"] = {"pitch": round(s["effect"][0], 6), "roll": round(s["effect"][1], 6), "yaw": round(s["effect"][2], 6)}
        o["sides"] = s.get("sides") or {}
        o["cells"] = [[*q, n, dict(pr)] for q, (n, pr) in sorted(s["cells"].items())] if s["sails"] and len(s["cells"]) < 3000 else []
        o["f"], o["r"], o["u"] = (round(s[k], 3) for k in "fru")
        A["surfaces"].append(o)
    power = {ax: sum(abs(s["effect"][i]) for s in S if s["group"] and ax in s["group"]) for i, ax in enumerate(("pitch", "roll", "yaw"))}
    A["control"] = {k: round(v, 6) for k, v in power.items()}

    # ---- wheels ----
    W = parts.wheels(body, see, M, I)
    on = [w for w in W if w["tire"] or not w["hasData"]]
    steer, mains, tail = parts.rows(on) if on else ([], [], False)
    stand = aero.stand(M * G, on)
    if stand:
        ga, gb, loads = stand
        for w, l in zip(on, loads):
            w["load"] = l / (M * G)
    else:
        low = [w["u"] - w["radius"] - 0.3 for w in (mains or on)]
        ga, gb = (sum(low) / len(low), 0.0) if low else (min(see((p[0], p[1], p[2]))[2] for p in body.all), 0.0)
    pitch = -math.degrees(math.atan(gb))
    c = math.cos(math.atan(gb))
    for w in W:
        A["wheels"].append({"pos": w["pos"], "rel": rel(w["pos"]), "block": w["block"], "tire": w["tire"], "radius": w["radius"], "strength": w["strength"], "hub": w["hub"], "f": round(w["f"], 3), "r": round(w["r"], 3),
                            "u": round(w["u"], 3), "main": w in mains, "steered": w in steer, "load": round(w.get("load", 0), 3), "drag": round(w["drag"], 2)})
    gear = -ga * c
    drag = sum(w["drag"] for w in on) / M

    # ---- outside: how close tail, nose and wing tips come to the ground ----
    B = {}      # the lowest block of every column, seen from the centre of mass, edges included
    for p, (n, pr) in body.all.items():
        f, r, u = see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5))
        if body.table.find(n, pr)["mass"] == 0:
            continue
        if pr.get("facing") == "down" and re.search("link|receiver|handle|connector|panel", n):
            u += 0.75      # flat things that hang under a block
        if (f, r) not in B or u < B[f, r][0]:
            B[f, r] = (u, p)
    hubs = {(round(w["f"]), round(w["r"])) for w in on}

    def reach(way, low):      # farthest edge that way, and the block that touches first when the aircraft leans that way
        far = max(way(f, r) for f, r in B) + 0.5
        k, spot = None, None
        for (f, r), (u, p) in B.items():
            d = way(f, r) + 0.5
            if d > max(low, 1.0):
                h = max((u - 0.5 - ga - gb * f) * c, 0.0)
                if k is None or h / d < k:
                    k, spot = h / d, p
        return far, (k if k is not None else 1.0), spot
    fm = sum(w["f"] for w in mains) / len(mains) if mains else 0.0
    rw = max([abs(w["r"]) for w in on] or [0])
    tailL, kt, pt = reach(lambda f, r: -f, max(-fm, 0) + 1.5)
    noseL, kn, pn = reach(lambda f, r: f, max([w["f"] for w in on] or [0]) + 1.5)
    rr_, k1, p1 = reach(lambda f, r: r, rw + 1.5)
    ll_, k2, p2 = reach(lambda f, r: -r, rw + 1.5)
    legs = max([0.0] + [w["load"] * M * G / w["k"] for w in mains if w.get("load") and w["k"]])      # the legs get longer when the wings carry the weight
    free = None
    strike = None      # turning about the main wheels
    for (f, r), (u, p) in B.items():
        d = fm - f + 0.5
        if d > 1.5 and mains:
            a = math.degrees(math.atan2(max((u - 0.5 - ga - gb * f) * c, 0.0), d))
            if strike is None or a < strike[0]:
                strike = (a, p)
                free = math.degrees(math.atan2(max((u - 0.5 - ga - gb * f) * c, 0.0) + legs, d))
    span = max(rr_, ll_)
    tip = span * min(k1, k2)
    hs = [p[1] for p in body.all]
    A["size"] = {"span": r1(span), "tail": r1(tailL), "tailH": r1(tailL * kt), "nose": r1(noseL), "noseH": r1(noseL * kn), "tipH": r1(tip), "height": max(hs) - min(hs) + 1}
    A["stand"] = {"stands": bool(stand), "gear": round(gear, 3), "pitch": round(pitch, 3), "mainAft": round(-fm, 3), "tailWheel": tail, "rollDrag": round(drag, 4),
                  "tailStrike": round(strike[0], 2) if strike else None, "tailStrikeLight": round(free, 2) if strike else None, "tailSpot": list(strike[1]) if strike else None, "tipSpot": list(p1 if k1 < k2 else p2) if (p1 if k1 < k2 else p2) else None,
                  "roll": round(math.degrees(math.atan(min(k1, k2))), 1)}

    # ---- the profile, as setup.lua would write it ----
    P, conf, un = A["profile"], A["confidence"], A["unknown"]

    def put(k, v, c_, why_=None):
        P[k], conf[k] = v, c_
        if why_:
            un.append({"key": k, "why": why_})

    def miss(k, why_):
        un.append({"key": k, "why": why_})
        conf[k] = 0.0
    src = model.get("source") or {}
    n = src.get("name") or (os.path.splitext(os.path.basename(str(src.get("path") or "")))[0] if src.get("kind") == "schematic" else "")
    n = re.sub(r"[^A-Za-z0-9 \-._]", "", str(n or "").replace("_", " ")).strip().upper()[:20]
    put("name", n or "AIRCRAFT", 0.9 if n else 0.3, None if n else "the build has no name; the setup asks for one")
    P["made"] = "setup"
    put("mass", round(M, 2), round(0.3 + 0.69 * sure, 2))
    nor = "there is no pair of routers at the computer, so the parts have no address yet" if not ok else None
    lists = {"engines": [rel(s) for _, s in drive], "mainWheels": [w["pos"] for w in mains], "steerWheels": [w["pos"] for w in steer]}
    for k in ("mainWheels", "steerWheels"):
        lists[k] = [rel(p) for p in lists[k]]
    lists = {k: sorted(l) for k, l in lists.items()}
    if pdrive:
        lists["engines"] = sorted((props.entry(rel, e) for e in pdrive), key=lambda e: (e[1], e[2], e[3]))
    if ok:
        put("rrOff", [-c_ for c_ in rel(RR)], 0.99)
        for k, l in lists.items():
            if l:
                put(k, l, 0.95)
            else:
                miss(k, "none were found")
        if steer:
            put("noseWheel", lists["steerWheels"][0], 0.95)
        if sprof:
            put("surfaces", sprof, 0.93 if all(s["assembled"] for s in S if s["group"]) else 0.7)
        for k in ("pitch", "roll", "yaw"):
            if k not in sprof:
                miss("surfaces." + k, "no flap bearing with sails was found for it")
        keys = room["lists"]["keys"]
        if keys:
            put("typewriter", rel(min(keys, key=lambda p: math.dist(p, PR))), 0.95)
        far = [m["pos"] for m in A["monitors"] if m["farOnly"]]
        if far:      # screens only the peripheral router reaches: the setup in the game asks if they may show the instruments
            put("monitors", [rel(tuple(p)) for p in sorted(far, key=lambda p: math.dist(p, PR))[:4]], 0.9)
    else:
        for k in ("rrOff", "engines", "mainWheels", "noseWheel", "steerWheels", "surfaces", "typewriter"):
            miss(k, nor)
    if on:
        put("steerSign", -1 if tail else 1, 0.95 if stand else 0.6)
        q = 0.9 if stand and all(w["knownTire"] for w in on) else 0.5
        put("wheelPark", round(0.0 + sum(w["u"] - ga - gb * w["f"] for w in mains) / len(mains), 4), q)
        put("gearOffset", round(gear, 2), q)
        put("parkPitch", r1(pitch), q, "worked out from the wheel springs on flat ground; the setup reads the real angle where it stands")
    else:
        for k in ("steerSign", "wheelPark", "gearOffset", "parkPitch"):
            miss(k, "there are no wheels")
    P["wheelBrakes"] = False
    put("halfSpan", round(span, 1), 0.9)
    far = max([-see([c_ + 0.5 for c_ in w["pos"]])[0] for w in on] + [-s["f"] for s in S if s["usable"]] + [-see([c_ + 0.5 for c_ in s])[0] for _, s in drive] + [-e["r_"][0] for e in pdrive] or [tailL])
    put("tailArm", max(int(far * 1.1 + 0.5), 3), 0.8)
    put("noseLen", int(noseL + 0.5), 0.9)
    P["tailSensBack"] = 0
    put("geom", {"nose": round(noseL, 1), "tail": round(tailL, 1), "tipBack": 0}, 0.9)
    put("distPark", {"nose": round(noseL * kn, 1), "tail": round(tailL * kt, 1), "wr": round(span * k1, 1), "wl": round(span * k2, 1)}, 0.85 if on else 0.3)
    put("tailMargin", round(max(min(1.2, tailL * kt * 0.4), 0.3), 2), 0.9)
    put("tipMargin", round(max(min(1.5, tip * 0.3), 0.4), 2), 0.9)
    learn = "worked out from the sails; the autopilot measures the real value in flight (TUNE)"
    put("elEff", round(power["pitch"], 5) or 0.005, 0.7 if power["pitch"] else 0.1, learn)
    put("ailEff", round(power["roll"], 5) or 0.005, 0.7 if power["roll"] else 0.1, learn)
    ma = max(air["elMa"], 0.0)
    put("elMa", round(ma, 6), 0.6, learn)
    put("elC", round(max(min(air["trim"] * 60, 10), -10), 3), 0.4, learn)
    put("pDamp", round(air["pDamp"], 3), 0.6, learn)
    if room.get("lever"):
        put("throttleLever", room["lever"], 0.97)
    elif ok and room["lists"]["lever"]:      # anywhere else: through the router
        put("throttleLever", rel(min(room["lists"]["lever"], key=lambda p: math.dist(p, PR))), 0.95)
    put("frameK", K_OF[fwd], cf, None if src.get("kind") != "schematic" else "if the schematic is turned when it is placed, this number turns with it; the setup in the game finds it")
    if A.get("comCheck", 0) > 0.3:
        conf["mass"] = min(conf["mass"], 0.7)
    conf["forward"], conf["com"], conf["inertia"] = cf, conf["mass"], conf["mass"]
    if pdrive:
        conf["thrust"] = 0.6
        un.append({"key": "engines.prop", "why": "which way round the propellers have to turn; the setup in the game lets each one push for a moment and looks"})
    else:
        conf["thrust"] = 0.95 if where and drive and all(e["fuel"] for e, _ in drive) else 0.6
    for k, why_ in (("wheelFree", "how far the wheels hang down in the air is measured on the first flight"), ("liftoffSpeed", "found on the first takeoff; the speed given here is worked out from the wings"),
                    ("signs", "the setup moves every flap once and looks which way it goes: that proves the sides given here")):
        un.append({"key": k, "why": why_})
    known = sum(w["count"] for w in A["wings"] if w["lift"] or w["across"])
    A["liftOpen"] = sum(u["count"] for u in A["liftUnknown"]) > 0.03 * known      # so many that the numbers here say little about the wing
    find.findings(A, dict(body=body, com=com, M=M, I=I, T=T, E=E, drive=drive, pdrive=pdrive, ptrouble=ptrouble, other=other, S=S, W=W, on=on, mains=mains, steer=steer, tail=tail, stand=stand, air=air, power=power, room=room,
                          PR=PR, RR=RR, face=face, see=see, strike=strike, drag=drag, gear=gear, pitch=pitch, fm=fm, fuel=fuel, both=both, hung=hung, moved=moved, cf=cf, sure=sure, fwd=fwd, where=where, k=(k1, k2), tips=(p1, p2), span=span))
