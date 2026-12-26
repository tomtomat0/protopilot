"""Turns model + analysis + tuned into what the player reads. The page, the text report and the HTML report all show this one thing.
It never invents: what a part did not say is left out or called unknown."""
import re
from pathlib import Path

from . import app_picture

# key (lower case, only letters) -> (what it is called, unit, what it means)
NUMBERS = {      # shown in this order
    "firstflightrunway": ("Runway for the first flight", "blocks", "Longer than later on: the plane first has to find out how fast it must be."),
    "runwayneeded": ("Runway needed later", "blocks", "Long enough for takeoff and landing, with some to spare."),
    "liftoffspeed": ("Takeoff speed", "m/s", "How fast it must roll before it lifts off."),
    "takeoffrun": ("Rolls before takeoff", "blocks", "From standing still until the wheels leave the ground."),
    "cruisespeed": ("Cruise speed", "m/s", "Its speed on the way."),
    "maxspeed": ("Top speed", "m/s", "The fastest it should fly."),
    "climbrate": ("Climb", "m/s up", "How fast it gains height."),
    "climbangle": ("Climb angle", "degrees", "How steeply it climbs."),
    "ceiling": ("Highest height (Y)", "", "Above this the air is too thin for it."),
    "turnradius": ("Turn radius", "blocks", "How wide its turns are on the way."),
    "turnradiuslanding": ("Turn radius before landing", "blocks", "How wide its turns are when it lines up with the runway."),
    "banklimit": ("Leans at most", "degrees", "How far it leans to the side in a turn."),
    "approachspeed": ("Approach speed", "m/s", "How fast it flies on its way down to the runway."),
    "landingspeed": ("Landing speed", "m/s", "How fast it is when it touches down."),
    "touchdownrate": ("Touchdown", "m/s down", "Under 2 is soft, 3 and more is hard."),
    "landingrun": ("Rolls after landing", "blocks", "From touching down until it stands."),
    "besidemiddle": ("Beside the middle of the runway", "blocks", "How far off the centre line it touched down."),
    "stallspeed": ("Slowest speed", "m/s", "Any slower and the wings cannot carry it."),
    "span": ("Wing span", "blocks", "From wing tip to wing tip."),
    "mass": ("Weight", "game units", "Blocks have different weights; the wings must carry the sum."),
    "thrust": ("Engine thrust", "game units", "How hard all engines push together."),
    "thrusttoweight": ("Thrust compared with weight", "times", "The higher, the sooner it takes off."),
}
ORDER = {k: i for i, k in enumerate(NUMBERS)}
ALIASES = {"vlo": "liftoffspeed", "liftoff": "liftoffspeed", "takeoffspeed": "liftoffspeed", "vlof": "liftoffspeed", "takeoffdistance": "takeoffrun", "landingdistance": "landingrun", "stoppingdistance": "landingrun",
           "vcrz": "cruisespeed", "cruise": "cruisespeed", "vapp": "approachspeed", "vmax": "maxspeed", "topspeed": "maxspeed", "climb": "climbrate", "roc": "climbrate", "radius": "turnradius",
           "vstall": "stallspeed", "touchdownspeed": "landingspeed", "twr": "thrusttoweight", "thrustweight": "thrusttoweight", "maxaltitude": "ceiling"}
UNITS = {"mps": "m/s", "ms": "m/s", "m": "blocks", "deg": "degrees", "s": "seconds", "pct": "%", "y": "(Y)", "blocks": "blocks"}

# keys of /aircraft.txt in plain words
PROFILE = {
    "name": "Name", "engines": "Engines", "rrOff": "Where the redstone router is", "noseWheel": "Steered wheel", "steerWheels": "Steered wheels", "mainWheels": "Main wheels", "steerSign": "Which way the wheels steer",
    "wheelPark": "How deep the wheels sink in", "wheelBrakes": "Wheel brakes", "surfaces": "Flaps and what each one does", "typewriter": "Typewriter for flying by hand", "monitors": "Monitors", "gearOffset": "Height of the balance point above the ground",
    "parkPitch": "How the plane stands on the ground", "halfSpan": "Middle to wing tip", "tailArm": "Middle to the end of the tail", "tailSensBack": "Tail sensor", "noseLen": "Middle to the tip of the nose", "geom": "Size",
    "distPark": "Heights of nose, tail and wing tips", "tailMargin": "Room left under the tail", "tipMargin": "Room left under the wing tips", "elEff": "How strongly the tail flaps act", "ailEff": "How strongly the wing flaps act",
    "elMa": "How steady the nose is", "elC": "How the tail flaps hold the nose", "pDamp": "How calmly it rolls", "qDamp": "How calmly the nose moves", "throttleLever": "Throttle lever", "frameK": "Which way the nose points", "cableScreens": "Monitors on a cable",
    "mass": "Weight", "gains": "How firmly the autopilot steers", "chkV": "Speed of the controls check", "wheelFree": "How far the wheels hang down in the air", "liftoffSpeed": "Takeoff speed", "signs": "Which way each flap moves",
    "surfaces.pitch": "Flaps for nose up and down", "surfaces.roll": "Flaps for leaning", "surfaces.yaw": "Rudder", "surfaces.flap": "Landing flaps",
}


def _key(s):
    return re.sub(r"[^a-z]", "", str(s).lower())


def words(key):
    """liftoffSpeed_kmh -> Liftoff speed kmh"""
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", str(key)).replace("_", " ").strip()
    return s[:1].upper() + s[1:].lower() if s else s


def num(v):
    if isinstance(v, bool):
        return "yes" if v else "no"
    if isinstance(v, (int, float)):
        if v != v or abs(v) == float("inf"):
            return "unknown"
        a = abs(v)
        t = "%.0f" % v if a >= 30 or a == int(a) else "%.1f" % v if a >= 1 else "%.2f" % v
        return "0" if t in ("-0", "-0.0", "-0.00") else t
    if isinstance(v, (list, tuple)):
        if len(v) == 2 and all(isinstance(x, (int, float)) for x in v):
            return "%s to %s" % (num(v[0]), num(v[1]))
        return ", ".join(num(x) for x in v)
    return str(v)


def number(key, v):
    """One line of the table, or None. v may be a number, a text or {"value", "unit", "label", "note"}"""
    label = unit = note = None
    if isinstance(v, dict):
        label, unit, note = v.get("label") or v.get("name"), v.get("unit"), v.get("note") or v.get("help") or v.get("why")
        v = v.get("value")
    if v is None or v == "" or isinstance(v, dict):
        return None
    k, u2 = _key(key), None
    if k not in NUMBERS and k not in ALIASES:
        parts = re.split(r"_", str(key))
        if len(parts) > 1 and parts[-1].lower() in UNITS:
            u2 = UNITS[parts[-1].lower()]
            k = _key("".join(parts[:-1]))
    known = NUMBERS.get(ALIASES.get(k, k))
    if known:
        label, unit, note = label or known[0], unit or known[1], note or known[2]
    if isinstance(v, (str, bool)):
        unit = "" if not known or isinstance(v, bool) else unit if re.search(r"\d$", str(v)) else ""
    return {"key": str(key), "label": label or words(re.sub(r"_[a-z]+$", "", str(key)) if u2 else key), "value": num(v), "unit": unit if unit is not None else u2 or "", "help": note or ""}


TRIPLE = re.compile(r"(?<![\d.])(-?\d+)\s*[,/ ]\s*(-?\d+)\s*[,/ ]\s*(-?\d+)(?!\d|\.\d)")


def positions(f):
    """The blocks a finding talks about: a field if there is one, else coordinates in its text"""
    out = []

    def take(p):
        if isinstance(p, dict) and all(k in p for k in "xyz"):
            p = [p["x"], p["y"], p["z"]]
        if isinstance(p, str):
            m = TRIPLE.search(p)
            p = [int(g) for g in m.groups()] if m else None
        if isinstance(p, (list, tuple)):
            if len(p) >= 3 and all(isinstance(q, (int, float)) and not isinstance(q, bool) for q in p[:3]):
                out.append([p[0], p[1], p[2]])
            else:
                for q in p:
                    if isinstance(q, (list, tuple, dict, str)):
                        take(q)
    for k in ("pos", "at", "block", "positions", "blocks", "where"):
        if f.get(k) is not None:
            take(f[k])
    if not out:
        for m in TRIPLE.finditer(" ".join(str(f.get(k) or "") for k in ("text", "fix"))):
            out.append([int(g) for g in m.groups()])
    return out[:8]


LEVELS = {"error": 0, "warn": 1, "warning": 1, "info": 2}


def findings(lists, pic):
    seen, out = set(), []
    for L in lists:
        for f in L or []:
            if isinstance(f, str):
                f = {"level": "info", "text": f}
            t = str(f.get("text") or "").strip()
            if not t or t in seen:
                continue
            seen.add(t)
            lv = LEVELS.get(str(f.get("level")).lower(), 2)
            out.append({"level": ("error", "warn", "info")[lv], "text": t, "fix": str(f["fix"]).strip() if f.get("fix") else "", "pos": positions(f)})
    out.sort(key=lambda f: LEVELS[f["level"]])
    number = {}      # every place has one number, also when several findings talk about it
    for f in out:
        f["marks"] = []
        for p in f.pop("pos"):
            m = app_picture.mark(pic, p)
            if m and not any(q["n"] == number.get(tuple(p)) for q in f["marks"]):
                m["n"] = number.setdefault(tuple(p), len(number) + 1)
                f["marks"].append(m)

        def spot(m):      # a place on an aircraft from a world has numbers in the millions that nobody can go to
            p = tuple(int(g) for g in m.groups())
            return "[%d]" % number[p] if max(abs(p[0]), abs(p[2])) > 100000 and p in number else m.group(0)
        f["text"], f["fix"] = (re.sub(r"\(\[(\d+)\]\)", r"[\1]", TRIPLE.sub(spot, f[k])) for k in ("text", "fix"))
    return out


def later(unknown):
    """What the setup in the game still measures -> [{"what", "why"}]"""
    out = []
    items = unknown.items() if isinstance(unknown, dict) else unknown or []
    for u in items:
        why = ""
        if isinstance(u, dict):
            k = u.get("key") or u.get("name") or u.get("what") or ""
            why = u.get("why") or u.get("text") or u.get("reason") or ""
        elif isinstance(u, (list, tuple)) and u:
            k, why = u[0], u[1] if len(u) > 1 else ""
        else:
            k = str(u)
            m = re.match(r"^\s*([\w.]+)\s*(?::|-|\()\s*(.+?)\)?\s*$", k)
            if m:
                k, why = m.group(1), m.group(2)
        k = str(k)
        what, why = PROFILE.get(k) or PROFILE.get(k.split(".")[0]) or words(k), str(why)
        same = [o for o in out if o["why"] == why and why]
        if same:      # one reason for several things: said once
            if what.lower() not in same[0]["what"].lower().split(", "):
                same[0]["what"] += ", " + what[:1].lower() + what[1:]
        elif not any(o["what"] == what and o["why"] == why for o in out):
            out.append({"what": what, "why": why})
    return out


def was_set(profile, conf):
    """What is in /aircraft.txt, in words, with how sure it is"""
    out = []

    def add(key, value):
        c = conf.get(key)
        c = c if isinstance(c, (int, float)) and not isinstance(c, bool) else None
        out.append({"label": PROFILE.get(key) or words(key), "value": value, "sure": None if c is None else "sure" if c >= 0.8 else "likely" if c >= 0.5 else "a guess"})
    P = profile or {}

    def places(key):
        L = P.get(key)
        return L if isinstance(L, list) else []
    if P.get("name"):
        add("name", str(P["name"]))
    if places("engines"):
        add("engines", "%d found" % len(places("engines")))
    if places("mainWheels"):
        add("mainWheels", "%d found" % len(places("mainWheels")))
    if places("steerWheels"):
        add("steerWheels", "%d found%s" % (len(places("steerWheels")), ", at the tail" if P.get("steerSign") == -1 else ""))
    S = P.get("surfaces")
    if isinstance(S, dict):
        def n(ax):      # the same flap can be there twice, once for each pair of sides
            return len({tuple(e[i] if isinstance(e, list) else e.get(i, e.get(str(i))) for i in ((0, 1, 2) if isinstance(e, list) else (1, 2, 3))) for e in S.get(ax) or [] if isinstance(e, (list, dict))})
        try:
            add("surfaces", "nose up and down: %d, leaning: %d, rudder: %d" % (n("pitch"), n("roll"), n("yaw")) + (", landing flaps: %d" % n("flap") if S.get("flap") else ""))
        except (TypeError, AttributeError):
            add("surfaces", "found")
    if P.get("frameK") is not None:
        add("frameK", "found")
    for k, unit in (("mass", ""), ("halfSpan", " blocks"), ("tailArm", " blocks"), ("noseLen", " blocks"), ("gearOffset", " blocks"), ("parkPitch", " degrees nose up")):
        if isinstance(P.get(k), (int, float)):
            add(k, num(P[k]) + unit)
    if P.get("typewriter"):
        add("typewriter", "found")
    if P.get("monitors"):
        add("monitors", "%d reached by the router (instruments, no touch)" % len(P["monitors"]))
    if P.get("throttleLever"):
        add("throttleLever", "found" if isinstance(P["throttleLever"], (list, tuple)) else "on the computer's %s side" % P["throttleLever"])
    if any(k in P for k in ("elEff", "ailEff", "gains", "pDamp", "elMa")):
        add("gains", "calculated for this plane")
    return out


def flights(L):
    out = []
    for f in L or []:
        if not isinstance(f, dict):
            out.append({"name": str(f), "result": "", "good": None, "numbers": []})
            continue
        r = f.get("result", f.get("ok"))
        good = r if isinstance(r, bool) else None
        text = {True: "worked", False: "did not work"}.get(r, "") if isinstance(r, bool) or r is None else str(r)
        if good is None and isinstance(f.get("ok"), bool):
            good = f["ok"]
        if good is None and text:
            low = text.lower()
            good = False if re.search(r"crash|fail|not |stuck|timeout|no takeoff|error", low) else True if re.search(r"ok|land|good|worked|parked|success", low) else None
        nums = f.get("numbers")
        out.append({"name": str(f.get("name") or "Flight"), "result": text, "good": good, "numbers": [n for n in (number(k, v) for k, v in nums.items()) if n] if isinstance(nums, dict) else []})
    return out


def computer_id(model):
    """The number of the ComputerCraft computer on the aircraft, if the save knows it: (number, how many computers)"""
    ids = []
    for be in [model.get("be") or {}] + [m.get("be") or {} for m in model.get("moving") or []]:
        for pos, t in be.items():
            if not isinstance(t, dict):
                continue
            low = {str(k).lower(): v for k, v in t.items()}
            ident = str(low.get("id", "")).lower()
            if "computerid" in low and "turtle" not in ident and "pocket" not in ident:
                try:
                    ids.append((int(low["computerid"]), pos))
                except (TypeError, ValueError):
                    pass
    return ids


def usable_files(analysis, files):
    """With a file /aircraft.txt the autopilot starts at once and the setup in the game never asks. So a profile without all the parts it needs to
    steer must not get there: without the file the setup comes by itself. (What was learned about the plane goes with it, setup would remove it.)"""
    files = dict(files or {})
    P = analysis.get("profile") or {}
    S = P.get("surfaces") if isinstance(P.get("surfaces"), dict) else {}
    if P.get("engines") and P.get("mainWheels") and P.get("rrOff") and S.get("pitch") and S.get("roll"):
        return files
    return {n: t for n, t in files.items() if n.strip("/") == "apset.txt"}


def build(model, analysis, tuned, seconds=0, flights_wanted=True, **k):
    flights_wanted = k.get("flights", flights_wanted)
    source = dict(analysis.get("source") or model.get("source") or {})
    source["size"] = app_picture.size(model) or source.get("size")      # with the flaps, wheels and fins that hang on bearings
    pic = app_picture.picture(model, analysis.get("forward"))
    home = str(Path.home())      # the report may be shown to others: no name of a person's folder in it
    hide = lambda t: str(t).replace(home, "~") if len(home) > 3 else str(t)
    made, tried = analysis.get("findings") or [], tuned.get("findings") or []
    if any(isinstance(f, dict) and f.get("level") == "error" for f in made):      # the real reasons are said already
        tried = [f for f in tried if not (isinstance(f, dict) and str(f.get("text", "")).startswith("No single change"))]
    F = findings([made, tried], pic)
    for w in model.get("warnings") or []:
        F.append({"level": "info", "text": str(w), "fix": "", "marks": []})
    errors, warns = [f for f in F if f["level"] == "error"], [f for f in F if f["level"] == "warn"]
    FL = flights(tuned.get("flights"))
    keep = usable_files(analysis, tuned.get("files"))
    files = sorted(keep)
    ready = "/aircraft.txt" in ["/" + f.lstrip("/") for f in files]
    well = sum(f["good"] is not False for f in FL)
    flew = "All %d simulated flights ended well." % len(FL) if well == len(FL) and well > 1 else "The simulated flight ended well." if well == len(FL) else "%d of %d simulated flights ended well." % (well, len(FL))
    if errors or tuned.get("ok") is False:
        flown_badly = any(f["good"] is False for f in FL)
        verdict = {"level": "bad", "title": "Not ready to fly yet", "text": ("Fix the %s below first, then run this again." % ("point" if len(errors) == 1 else "%d red points" % len(errors))) if errors
                   else "It did not come through its simulated flights." if flown_badly else "The checks did not come out well. Read the points below."}
    elif not FL:
        verdict = {"level": "careful", "title": "It should fly", "text": "The parts and the numbers look right, but no test flight was simulated%s. Make the first flight over open, flat land." % (" (you switched that off)" if not flights_wanted else "")}
    elif warns or well < len(FL):
        verdict = {"level": "careful", "title": "It flies, with care", "text": flew + " Read the %s below before the first real one." % ("point" if len(warns) == 1 else "%d points" % len(warns) if warns else "list of flights")}
    else:
        verdict = {"level": "good", "title": "It flies", "text": flew + " The real first flight should still be over open, flat land."}
    nums = [n for n in (number(k2, v) for k2, v in (tuned.get("numbers") or {}).items()) if n]
    nums.sort(key=lambda n: ORDER.get(ALIASES.get(_key(n["key"]), _key(n["key"])), 99))
    prof = analysis.get("profile") or {}
    conf = analysis.get("confidence") or {}
    ids = computer_id(model)
    comp = analysis.get("computer")
    wanted = None
    if isinstance(comp, dict):
        for key in ("id", "computerId", "ComputerId", "computerID"):
            if isinstance(comp.get(key), int) and not isinstance(comp.get(key), bool):
                wanted = comp[key]
        if wanted is None and comp.get("pos"):
            hit = [i for i, p in ids if p == ",".join(str(int(q)) for q in comp["pos"][:3])]
            wanted = hit[0] if hit else None
    if wanted is None and len({i for i, _ in ids}) == 1:
        wanted = ids[0][0]
    if source.get("kind") != "sublevel":
        wanted = None      # the number in a schematic belongs to the computer it was copied from
    for f in F:
        f["text"], f["fix"] = hide(f["text"]), hide(f["fix"])
    notes = [hide(n) for n in (model.get("notes") or []) + (analysis.get("notes") or []) + (tuned.get("notes") or [])]
    return {"name": str(prof.get("name") or source.get("name") or source.get("id") or "Aircraft"), "source": source, "verdict": verdict, "findings": F, "numbers": nums, "set": was_set(prof, conf), "later": later([u for u in analysis.get("unknown") or [] if not (ready and isinstance(u, dict) and u.get("key") == "name")]),
            "flights": FL, "notes": notes, "picture": pic, "computer": wanted, "computers": len(ids), "saved": source.get("saved"), "ready": ready, "files": files, "log": hide(tuned.get("log") or ""), "seconds": round(seconds)}
