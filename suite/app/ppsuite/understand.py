"""Everything the page shows about one aircraft: the picture, its parts with what I understood of them, the checks."""
import re

from ppimport import air as airmod, analyze, app_picture, app_view, reader
from ppimport.analyze_geo import DIR, short

from . import check, craft, places, scene

ROLES = {      # role -> (name, colour in the picture, switched on at first)
    "engine": ("Engines and propellers", "#ff6b4a", True), "wing": ("Wings", "#5aa9ff", False), "surface": ("Flaps and rudders", "#4ade80", True), "wheel": ("Wheels", "#c9a4ff", False),
    "balloon": ("Balloon, burners, levitite", "#ffb020", True), "computer": ("Computer, routers, screens", "#ffe14a", True), "sensor": ("Sensors and controls", "#4ad9d9", False)}
SENSOR = re.compile(r"(_sensor$|navigation_table|gyroscope$|linked_typewriter|throttle_lever|steering_wheel|joystick|radar_bearing|display_link|gimbal)")
WIRES = ("wired_modem_full", "cable", "wired_modem")


def load(src, fix=None, air=None):
    """air: the curve the player chose (settings), None = the one of the world it stands in"""
    m = reader.load(src)
    fix = fix or {}
    m["fix"] = {"forward": fix.get("forward"), "ignore": [[int(c) for c in k.split(",")] for k, v in (fix.get("parts") or {}).items() if isinstance(v, dict) and v.get("ignore")]}
    try:
        m["glue"] = analyze.glue(m)
    except Exception:
        m["glue"] = []
    A = analyze.analyze(m)
    try:
        A["air"] = airmod.flat(air or airmod.of(m.get("source")))
    except Exception:
        A["air"] = None
    return m, A


def num(v, unit="", n=0):
    return "%s%s" % (("%.*f" % (n, v)) if isinstance(v, (int, float)) else v, " " + unit if unit else "")


def place(a):
    f, r, u = a
    return "%.0f %s, %.0f %s, %.0f %s of the centre of mass" % (abs(f), "ahead" if f >= 0 else "behind", abs(r), "right" if r >= 0 else "left", abs(u), "above" if u >= 0 else "below")


def nice(n):
    return short(str(n)).replace("_", " ").capitalize()


def item(p):
    return short(p).replace("_", " ") if p else "empty"


def parts(model, A, R):
    """[{"id", "role", "name", "block", "at": middle, "cells", "dir", "length" (of the arrow, 0..1), "facts": [[what, value]], "can": what may be corrected, "off"}]"""
    out = []
    big = max([a["max"] for a in R["acts"]] or [1]) or 1
    lets = {}      # the direction arrows are drawn in: craft uses f/r/u, the page wants x/y/z
    F = DIR.get(A.get("forward"), (0, 0, -1))
    back = lambda d: [d[0] * F[0] - d[1] * F[2], d[2], d[0] * F[2] + d[1] * F[0]]
    com = A.get("com") or [0, 0, 0]
    mid = lambda p: [com[i] + back(p)[i] for i in range(3)]
    for a in R["acts"]:
        c = a.get("ctl") or {}
        facts = [["Pushes", num(a["max"]) + " (can hold up a weight of %.0f)" % (a["max"] / 11)]]
        if a["sails"]:
            facts.append(["Sails", num(a["sails"])])
        if a["rpm"]:
            facts.append(["Turns per minute", num(a["rpm"]) + ("" if a["sure"] else " (a guess)")])
            facts.append(["Power needed", num(a["su"], "su")])
        if a["pexp"]:
            facts.append(["Higher up", "weaker, like the air"])
        facts.append(["Set by", a["ctlBy"] or "I could not find it"])
        for l in a["links"][:4]:
            facts.append(["Redstone link", "%s + %s" % (item(l["a"]), item(l["b"]))])
        if a["say"]:
            facts.append(["How I know", a["say"]])
        n = {"rotor": "Rotor", "prop": "Propeller", "jet": "Thruster"}[a["id"].rstrip("0123456789")]
        out.append({"id": a["id"], "role": "engine", "name": "%s %s" % (n, a["id"].lstrip("abcdefghijklmnopqrstuvwxyz")), "block": a["type"], "at": mid(a["pos"]), "key": a["at"], "cells": a["cells"], "dir": back(a["dir"]), "length": round(max(0.25, (a["max"] / big) ** 0.5), 3), "radius": a["radius"] if a["sails"] else 0,
                    "facts": facts + [["Place", place(a["pos"])]], "can": ["ignore", "flip", "max", "ctl"] + (["tiltBack"] if a["tilt"] and a["tilt"].get("ctl") else []), "ctl": c, "max": round(a["max"]), "off": bool(a.get("off"))})
    for i, w in enumerate(A.get("wheels") or []):
        out.append({"id": "wheel%d" % (i + 1), "role": "wheel", "name": "Wheel %d" % (i + 1), "block": w["block"], "at": [c + 0.5 for c in w["pos"]], "key": w["pos"], "cells": [w["pos"]], "dir": None,
                    "facts": [["Does", ("main wheel" if w["main"] else "support") + (", steers" if w["steered"] else "")], ["Carries", num(100 * w["load"], "% of the weight")], ["Tyre", item(w["tire"]) if w["tire"] else "none"]], "can": []})
    for i, s in enumerate(A.get("surfaces") or []):
        g = s.get("group") or []
        does = {"pitch": "nose up and down (elevator)", "roll": "leans left and right (aileron)", "yaw": "turns the nose (rudder)", "flap": "goes down for takeoff and landing (landing flap)"}
        cells = [c[:3] for c in s.get("cells") or []] or []
        out.append({"id": "flap%d" % (i + 1), "role": "surface", "name": {"pitch": "Elevator", "roll": "Aileron", "yaw": "Rudder", "flap": "Landing flap"}.get(g[0] if g else "", "Bearing") + " %d" % (i + 1), "block": s["block"], "at": [c + 0.5 for c in s["pos"]], "key": s["pos"], "cells": [s["pos"]] + cells, "dir": None,
                    "facts": [["Does", " and ".join(does[x] for x in g) if g else "not used by the autopilot"], ["Sails on it", num(s["sails"])], ["Turns up to", num(s.get("deg"), "degrees")]] + ([] if s["usable"] else [["Note", "the plane autopilot can only set flap bearings of the mod Compact Flap"]]), "can": []})
    for i, w in enumerate(A.get("wings") or []):
        c = w.get("blocks") or []
        if c:
            out.append({"id": "wing%d" % (i + 1), "role": "wing", "name": "Wing part %d" % (i + 1), "block": w.get("block") or "", "at": [sum(p[k] for p in c) / len(c) + 0.5 for k in range(3)], "key": c[0][:3], "cells": [p[:3] for p in c[:1500]], "dir": None, "facts": [["Sails", num(w.get("count") or len(c))], ["Kind", kind_of(w)], ["Lift of each block", worth(w)]], "can": []})
    for i, u in enumerate(A.get("liftUnknown") or []):
        c = u["places"]
        out.append({"id": "nolift%d" % (i + 1), "role": "wing", "name": "Lift not known", "block": u["block"], "at": [sum(p[k] for p in c) / len(c) + 0.5 for k in range(3)], "key": c[0][:3], "cells": [p[:3] for p in c[:1500]], "dir": None,
                    "facts": [["Blocks", num(u["count"])], ["Lift", "not known: " + u["why"]], ["What happens", "not counted here; the autopilot measures it in flight"]], "can": []})
    for i, b in enumerate(R["balloons"]):
        out.append({"id": "balloon%d" % (i + 1), "role": "balloon", "name": "Balloon %d" % (i + 1), "block": "", "at": b["at"], "key": [int(v) for v in b["at"]], "cells": b["burners"], "dir": [0, 1, 0], "length": 1.0,
                    "facts": [["Room inside", num(b["volume"], "m\u00b3")], ["Burners below", num(len(b["burners"]))], ["Hot air at full power", num(b["can"], "m\u00b3")], ["Carries near the ground", num(1.5 * b["can"]) + " of %.0f weight" % (A.get("mass") or 0)]], "can": []})
    lev, sens, comp = [], [], []
    for p, (n, pr, w) in scene.cells(model).items():
        s = short(n)
        if s.endswith("levitite"):
            lev.append(list(p))
        elif SENSOR.search(s):
            sens.append((p, n))
        elif n.startswith("computercraft:") and s not in WIRES or n.startswith("ccrelativerouting:"):
            comp.append((p, n))
    if lev:
        out.append({"id": "levitite", "role": "balloon", "name": "Levitite", "block": "aeronautics:levitite", "at": [sum(p[k] for p in lev) / len(lev) + 0.5 for k in range(3)], "key": lev[0], "cells": lev[:2000], "dir": [0, 1, 0], "length": 0.6,
                    "facts": [["Blocks", num(len(lev))], ["Carries", "%.0f of %.0f weight" % (10 * len(lev), A.get("mass") or 0)]], "can": []})
    for i, (p, n) in enumerate(sens[:80]):
        out.append({"id": "sensor%d" % (i + 1), "role": "sensor", "name": nice(n), "block": n, "at": [c + 0.5 for c in p], "key": list(p), "cells": [list(p)], "dir": None, "facts": [["For the autopilot", "not needed"]], "can": []})
    seen = {}
    for p, n in comp:      # a screen of 12 blocks is one part
        if "monitor" in n:
            seen.setdefault("monitor", []).append(list(p))
    main = A.get("computer") or {}
    k = 0
    for p, n in comp:
        if "monitor" in n and list(p) != seen["monitor"][0]:
            continue
        k += 1
        cells = seen["monitor"] if "monitor" in n else [list(p)]
        facts = []
        if "monitor" in n:
            facts = [["Blocks", num(len(cells))]]
        elif "computer" in n:
            here = main.get("pos") == list(p)
            facts = [["Autopilot", "this one" if here else "another computer"]] + ([["Number", num(main["id"])]] if here and main.get("id") is not None else [])
        elif "router" in n:
            facts = [["Used", "yes" if any(r["pos"] == list(p) and r.get("used") for r in A.get("routers") or []) else "no"]]
        out.append({"id": "computer%d" % k, "role": "computer", "name": nice(n), "block": n, "at": [sum(c[j] for c in cells) / len(cells) + 0.5 for j in range(3)], "key": list(p), "cells": cells, "dir": None, "facts": facts, "can": []})
    if R["kind"] == "plane":      # the plane engine knows only these corrections
        for p in out:
            p["can"] = ["ignore"] if p["can"] else []
    return out


def quick(A):
    """The tuner's plain numbers for a plane (no flights)"""
    from ppimport import tune_advice as adv, tune_model as tm
    try:
        m = tm.from_analysis(A)
        tm.set_air(m, A.get("air"))
        F = []
        k, todo = adv.look(m, lambda level, text, fix=None: F.append({"level": level, "text": text, "fix": fix}))
        return {a: b for a, b in k.items() if isinstance(b, (int, float))}, F
    except tm.Missing as e:
        return {}, [{"level": "error", "text": str(e), "fix": e.fix}]
    except Exception:
        return {}, []


AGAIN = [("no wings|too heavy for its wings|push it down more", "no wings that lift"), ("too heavy for its wings|needs a lot of speed", "Too little wing|heavy for its wings"), ("engines (are too weak|have little to spare|are only just strong enough): rolling", "engines are too weak: they|engines have little to spare"), ("would sit on its tail", "falls on its tail"),
         ("elevator is weak", "elevators lift the nose only|elevators cannot lift the nose|elevators are weak"), ("leans to the", "unevenly"), ("ailerons are weak", "ailerons are weak"), ("no engine", "no engine|cannot fly this aircraft|None of the"), (r"only \d+ wheel", r"only \d+ wheel")]


def both(A, F):
    """The findings of the analysis and of the tuner in one list. What both say stands there once, in the tuner's words (its numbers are those of the cards and of the test flights) but as serious as the graver of the two"""
    G = list(A.get("findings") or [])
    if A.get("liftOpen"):      # every speed of the tuner hangs on the lift, and that is not known: the analysis has already said so
        F = [f for f in F if f["text"].startswith("It has no ") and "wings" not in f["text"]]
    if any("no wings that lift" in g["text"] for g in G):      # (without a lift-off speed nothing can be said about the engines)
        F = [f for f in F if "engines are too weak" not in f["text"]]
    F = [f for f in F if not any(f["text"][:25] == g["text"][:25] for g in G) or "engines have little to spare" in f["text"]]
    for a, b in AGAIN:
        mine, theirs = [f for f in F if re.search(a, f["text"])], [g for g in G if re.search(b, g["text"]) and g["level"] != "info"]
        if mine and theirs:
            if a.startswith(("leans", "no ", "ailerons", "only")):      # (here the analysis knows more: how much, which blocks)
                F = [f for f in F if f not in mine]
            else:
                G = [g for g in G if g not in theirs]
                if any(g["level"] == "error" for g in theirs) and not any(re.search("only just strong enough|little to spare", f["text"]) for f in mine):      # (it has flown: then paper has nothing more to say)
                    F = [dict(f, level="error") if f in mine else f for f in F]
    return G + F


def kind_of(w):
    if w.get("facing") not in ("up", "down"):
        return "stands upright: steadies, carries nothing"
    if not w.get("lift"):
        return "carries only with the nose up" if w.get("across") else "only brakes"
    return "carries" if w["facing"] == "up" else "looks down: pushes down"


def worth(w):
    L, K = w.get("lift") or 0, w.get("across") or 0
    if abs(L - 0.475) < 1e-6 and abs(K - 0.75) < 1e-6:
        return "that of an ordinary sail"
    return "%.3g at once, %.3g with the angle (ordinary sail: 0.475 and 0.75)" % (L, K)


def carries(w):
    """How much one block of this wing part carries 5 degrees nose up (an ordinary sail: 0.54). Upright ones carry nothing"""
    return ((w.get("lift") or 0) if w.get("facing") == "up" else -(w.get("lift") or 0)) + 0.087 * (w.get("across") or 0) if w.get("facing") in ("up", "down") else 0.0


def lift_centre(A):
    """The middle of all sails that carry (x, y, z), or None"""
    W = [(w["centre"], w["count"] * carries(w)) for w in A.get("wings") or [] if w.get("centre") and carries(w)]
    n = sum(k for _, k in W)
    if n < 1e-6:
        return None
    return [sum(c[i] * k for c, k in W) / n for i in range(3)] if n else None


def speak(cards, P):
    """Places in the texts ("12 5 -3") become the names of the parts there; the page can show them"""
    at = {}
    for p in P:
        for c in [p["key"]] + p["cells"]:
            at.setdefault(tuple(c), p)
    for c in cards:
        hit = [at[tuple(q)]["id"] for q in c["parts"] if q and tuple(q) in at]

        def name(m):
            p = at.get(tuple(int(v) for v in m.groups()))
            if p:
                hit.append(p["id"])
            return p["name"].lower() if p else "a block (x %s, y %s, z %s)" % m.groups()
        for k in ("text", "fix"):
            if c[k]:
                c[k] = re.sub(r"balance point \(?-?\d+ -?\d+ -?\d+\)?", "balance point (the white ball in the picture)", c[k])
                for one in (r"\((-?\d+) (-?\d+) (-?\d+)\)", r"(-?\d+) (-?\d+) (-?\d+)"):      # (a list in brackets keeps its brackets)
                    c[k] = re.sub(one, name, c[k])
        c["parts"] = list(dict.fromkeys(hit))
    return cards


def asked(R, A, model, curve, line):
    """What the flight program says to this aircraft before a flight"""
    from . import hoversim, settings
    try:
        S = settings.clean({"line": line})
        return hoversim.ask(settings.craft_limits(hoversim.prepare(R, A, model)[0], S, R, A), curve, S["line"])
    except (KeyError, TypeError, ValueError, OSError, ZeroDivisionError):      # the checks of this program stand on their own
        return None


def lacks(cards, model, A, R, P, view=None):
    """Computer, routers and mods that are missing: names and free places, the same words in every step"""
    if R["kind"] == "unknown":
        return
    try:
        M = places.missing(model, A, R["kind"], P)
    except (KeyError, TypeError, ValueError, ZeroDivisionError):      # without the marks in the picture the texts still stand
        M = []
    places.tell(cards, M)
    if view is not None:
        view["missing"] = M
        for name, what in places.no_mods((model.get("source") or {}).get("path"), R["kind"] == "plane"):
            cards.append(check.card("mods", "yellow", "Mod " + name, "This game does not have it. " + what, "missing", "Put the mod %s into the mods folder of this game, and on the server." % name))


def everything(src, fix=None, line=None, air=None):
    model, A = load(src, fix, air)
    R = craft.recognise(model, A, fix)
    curve = (A.get("air") or {}).get("points")
    view = {"scene": scene.build(model), "kind": R["kind"], "kindName": (R.get("thing") or {}).get("name") or craft.KIND_NAME[R["kind"]], "thing": R.get("thing"), "kindSure": R.get("kindSure", 0), "kindWhy": R["why"], "forward": A.get("forward"), "forwardSure": (A.get("confidence") or {}).get("forward"),
            "mass": A.get("mass"), "com": A.get("com"), "size": app_picture.size(model), "blocks": len(model.get("blocks") or []) + sum(len(m["blocks"]) for m in model.get("moving") or []), "warnings": model.get("warnings") or [], "name": (A.get("profile") or {}).get("name") or "AIRCRAFT"}
    view["air"] = None if not A.get("air") else {"name": A["air"]["name"], "at": airmod.shares(A["air"])}
    view["parts"] = parts(model, A, R) if R["acts"] or A.get("com") else []
    view["roles"] = [{"id": k, "name": v[0], "colour": v[1], "on": v[2]} for k, v in ROLES.items() if any(p["role"] == k for p in view["parts"])]
    view["liftCentre"] = lift_centre(A)
    if R["kind"] in ("plane", "unknown"):
        K, F = quick(A)
        A2 = dict(A, findings=both(A, F))
        view["cards"], view["numbers"] = check.plane(A2, {"quick": K}) + check.equipment(A, "plane"), {k: v for k, v in K.items() if v == v and abs(v) < 1e6}
        if R["kind"] == "unknown":
            t = R.get("thing") or {}
            view["cards"] = [check.card("kind", "gray", "What I see", t.get("text") or R["why"], None, t.get("fix"))]
    else:
        cards, view["numbers"] = check.hover(A, R, curve, line)
        view["cards"] = check.agree(cards, asked(R, A, model, curve, line))
    lacks(view["cards"], model, A, R, view["parts"], view)
    speak(view["cards"], view["parts"])
    view["verdict"] = check.verdict(view["cards"]) if R["kind"] != "unknown" else {"light": "gray", "title": "This is not an aircraft" if (R.get("thing") or {}).get("name", "?")[-1] != "?" else "I do not see an aircraft", "text": "So there is nothing to fly or to install here."}
    comp = A.get("computer") or {}
    view["computer"] = comp.get("id") if (model.get("source") or {}).get("kind") == "sublevel" else None
    view["both"] = craft.both(R, A) is True      # it gets the plane program with the hover core in it
    view["notes"] = (R["notes"] if R["kind"] != "plane" else []) + (A.get("notes") or [])
    return view, model, A, R
