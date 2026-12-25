"""Will it fly? Plain words with a traffic light each. For planes: ppimport's own analysis and tuning checks. For everything else: forces from craft.py."""
import math
import re

from . import craft as cr, words as core

G = 11.0


def knots(points):
    """[(height, pressure, slope)], also from the way a data pack writes them ({"altitude", "value", "slope"}; a slope may be missing there)"""
    P = sorted((float(p["altitude"]), float(p["value"]), p.get("slope")) if isinstance(p, dict) else tuple(p) for p in points)
    out = []
    for i, (a, v, s) in enumerate(P):
        if s is None:      # as steep as the line between its neighbours
            (b, w, _), (c, x, _) = P[max(i - 1, 0)], P[min(i + 1, len(P) - 1)]
            s = (x - w) / (c - b) if c > b else 0.0
        out.append((a, v, float(s)))
    return out


def pressure(y, curve=None):
    """Air pressure at a height: the world's own curve, or the mod's (suite/parts/aeronautics.lua P.AIR)"""
    P = curve or [(-38.366277, 1.5, -0.006), (63.0, 1.0, -0.004), (263.0, 0.449329, -0.001797), (280.0, 0.41979, -0.0017), (320.0, 0.0, -0.0105)]
    P = knots(P)
    if y <= P[0][0]:
        return P[0][1]
    for (a, v, s), (b, w, q) in zip(P, P[1:]):
        if y <= b:
            h, t = b - a, (y - a) / (b - a)
            return max(0.0, (2 * t ** 3 - 3 * t * t + 1) * v + (t ** 3 - 2 * t * t + t) * h * s + (-2 * t ** 3 + 3 * t * t) * w + (t ** 3 - t * t) * h * q)
    return P[-1][1]


def card(key, light, title, text, value=None, fix=None, parts=None):
    return {"key": key, "light": light, "title": title, "text": text, "value": value, "fix": fix, "parts": parts or []}


def words(n, one, many=None):
    return "%d %s" % (n, one if n == 1 else many or one + "s")


def equipment(A, kind):
    out = []
    c = A.get("computer")
    if not c:
        out.append(card("computer", "red", "Computer", "There is none on it. The autopilot has nothing to run on.", "missing", "Put an advanced computer on the aircraft and glue it on."))
    else:
        adv = c.get("advanced")
        out.append(card("computer", "green" if adv else "yellow", "Computer", "Found%s." % (", number %s" % c["id"] if c.get("id") is not None else ""), "ok" if adv else "simple", None if adv else "Take an advanced (golden) computer: the screens need colours and touch.", [c["pos"]]))
    R = {r["kind"] for r in A.get("routers") or [] if r.get("used")}
    if kind == "plane":
        miss = [n for k, n in (("peripheral", "a peripheral router"), ("redstone", "a redstone router")) if k not in R]
        out.append(card("routers", "red" if miss else "green", "Routers", "Missing: %s. Through them the computer reaches engines and flaps." % " and ".join(miss) if miss else "Found both, joined to the computer.", "missing" if miss else "ok",
                        "Place %s so that it touches the computer, or join it by wired modem. Both have to face the same way." % " and ".join(miss) if miss else None, [r["pos"] for r in A.get("routers") or [] if r.get("used")]))
    if not A.get("monitors"):
        out.append(card("screen", "gray", "Touch screen", "No monitor on it. The autopilot also works on the computer's own screen, but a big advanced monitor is much nicer.", "none"))
    out.append(card("sensors", "green", "Sensors", "Nothing to build: height, position and attitude come from CC: Sable.", "ok"))
    return out


ABOUT = [("fuel", r"^fuel|no fuel|in the tanks"),      # which card a finding of a plane belongs to: the first that fits (many texts name other parts as well: "the balance point lies behind all wheels")
         ("thrust", r"cannot fly this aircraft|no engine|thrust|exhaust|engines? push|engines are too weak|engines have little to spare|propellers are too weak"),
         ("more", r"flap bearing at|^the flap at|^the bearing at"),
         ("flaps", r"landing flap"),
         ("wheels", r"wheel|tyre|\btires?\b|tail strike|scrape|touches the ground"),
         ("balance", r"^the balance point|centre of mass|nose is very heavy|not in the middle|tail-heavy|leans|uneven"),
         ("pitch", r"elevator|nose up"), ("roll", r"aileron|rolls it"), ("yaw", r"rudder|yaw"), ("wings", r"wing|lift")]


def about(text):
    return next((k for k, w in ABOUT if re.search(w, text.lower())), "more")


def plane(A, view):
    """Findings of the analysis and the numbers of the tuner -> cards"""
    K, out, used = view.get("quick") or {}, [], []
    F = A.get("findings") or []

    def take(*w, card=None):
        L = [f for f in F if (about(f["text"]) == card if card else any(x in f["text"].lower() for x in w)) and f not in used]
        used.extend(L)
        return L

    def light(L, ok="green"):
        return "red" if any(f["level"] == "error" for f in L) else "yellow" if any(f["level"] == "warn" for f in L) else ok

    def join(L, text):
        L = [f for f in L if f["level"] != "info"]      # what is fine needs no long story
        return (" ".join(f["text"] for f in L) or text, " ".join(f["fix"] for f in L if f.get("fix")) or None)
    # what is not there at all: the analysis and the tuner both say it. It belongs to its own card and stands there once (with the block names of the first)
    def once(L):
        n = next((m for f in L[1:] for m in [re.search(r"\b(\d+) symmetric sails", f.get("fix") or "")] if m), None)      # (the tuner knows how many)
        return [dict(L[0], fix="%s About %s such sails%s are enough." % (L[0]["fix"], n.group(1), " on each side" if "ailerons" in L[0]["text"] else "") if n and L[0].get("fix") and "symmetric sails" in L[0]["fix"] else L[0].get("fix"))] if L else []
    none = {k: once(take(w)) for k, w in (("pitch", "no elevator"), ("roll", "no ailerons"), ("yaw", "no rudder"), ("wheels", "no wheels"))}
    L = take(card="thrust")
    if any("too weak" in f["text"] for f in L):      # the analysis and the tuner both looked at it: the stronger word is enough
        L = [f for f in L if "little to spare" not in f["text"]]
    T, W = A.get("thrust") or 0, (A.get("mass") or 0) * G
    t, fx = join(L, "The engines push %.1f times its weight." % (T / W if W else 0))
    out.append(card("thrust", "red" if not T else light(L), "Engines", t, "%.2f x weight" % (T / W) if W and T else "none", fx, [e["pos"] for e in A.get("engines") or []]))
    L = take(card="wings")
    v = K.get("vLift")
    t, fx = join(L, "They carry it from %.0f m/s on." % v if v and v < 300 else "Too few sails to carry it.")
    out.append(card("wings", light(L, "green" if v and v < 130 else "yellow" if v and v < 200 else "red"), "Wings", t, "not known" if A.get("liftOpen") else "%.0f m/s to lift off" % v if v and v < 300 else "too small", fx, [w["blocks"][0] for w in A.get("wings") or [] if w.get("lift") and w.get("blocks")][:12]))
    L = take(card="balance")
    t, fx = join(L, "The centre of mass is in a good place.")
    out.append(card("balance", light(L), "Balance", t, "ok" if light(L) == "green" else "check", fx))
    C = A.get("control") or {}
    for key, ax, name in (("pitch", "pitch", "Elevator (nose up and down)"), ("roll", "roll", "Ailerons (lean left and right)"), ("yaw", "yaw", "Rudder (nose left and right)")):
        L = none[key] + take(card=key)
        have = C.get(ax)
        t, fx = join(L, "Found." if have else "None found.")
        out.append(card(key, light(L, "green" if have else "yellow"), name, t, "ok" if have and light(L) == "green" else "weak" if have else "missing", fx, [s["pos"] for s in A.get("surfaces") or [] if ax in (s.get("group") or [])]))
    lf = [s["pos"] for s in A.get("surfaces") or [] if s.get("group") == ["flap"]]
    if lf:
        L = take(card="flaps")
        t, fx = join(L, "Found.")
        out.append(card("flaps", light(L), "Landing flaps", t, words(len(lf), "flap"), fx, lf))
    L = none["wheels"] + take(card="wheels")
    t, fx = join(L, "%s, and it stands well." % words(len(A.get("wheels") or []), "wheel"))
    out.append(card("wheels", light(L, "green" if A.get("wheels") else "red"), "Wheels", t, str(len(A.get("wheels") or [])), fx, [w["pos"] for w in A.get("wheels") or []]))
    m = A.get("fuelMinutes")
    L = take(card="fuel")
    t, fx = join(L, "Enough for about %.0f minutes at full power." % m if m else "The tanks look empty.")
    if T and (m or L):      # (propellers and electric engines burn nothing from tanks)
        out.append(card("fuel", light(L, "green" if m and m > 5 else "yellow"), "Fuel", t, "%.0f min" % m if m else "?", fx))
    take("computer", "router", "monitor", "screen")
    for f in F:
        if f not in used and f["level"] != "info":
            out.append(card("more", light([f]), "Also", f["text"], None, f.get("fix")))
    return out


def hover(A, R, air=None, line=None):
    """R = craft.recognise(...). line: the server's terrain line (height that must be reachable)"""
    kind, M = R["kind"], A["mass"]
    W, out, N = M * G, [], {}
    live = [a for a in R["acts"] if not a.get("off")]
    lift = [a for a in live if a["dir"][2] > 0.7]
    p0 = pressure(70, air)
    top = (line or 200) + 25
    needs = "Your terrain line needs" if line else "To fly over normal hills it needs"
    carried = R["levF"] + (R["gasF"] * p0 if kind == "airship" else 0)
    ids = lambda L: [a["at"] for a in L]
    up = sum(a["max"] * (p0 if a["pexp"] else 1) for a in lift)
    guess = [a for a in lift if not a["sure"]]
    N.update(weight=round(W), lift=round(up), balloon=round(R["gasF"] * p0), levitite=round(R["levF"]))

    if kind == "airship":
        F0 = R["gasF"]
        ratio = (F0 * p0 + R["levF"]) / W
        need = max(W - R["levF"], 0) / (F0 or 1)      # pressure at which the full balloon just carries it
        high = None
        if F0 and need < p0:
            high = 70
            while high < 1200 and pressure(high + 5, air) > need:
                high += 5
        N["ceiling"] = high
        if ratio >= 1.1 or R["levF"] >= 0.999 * W:
            out.append(card("lift", "green" if not high or high >= top or R["levF"] >= 0.999 * W else "yellow", "Lift", "Its balloon and levitite can carry %.1f times its weight near the ground%s." % (ratio, ", and it can rise to about height %d" % high if high else ""), "%.1f x weight" % ratio,
                            None if not high or high >= top or R["levF"] >= 0.999 * W else "%s height %d. Make the balloon bigger or the ship lighter." % (needs, top)))
        else:
            miss = (W * 1.15 - R["levF"] - F0 * p0) / (G * 1.5 * p0)
            hull = sum(b["volume"] for b in R["balloons"])
            spare = sum(b["volume"] - b["can"] for b in R["balloons"])
            say = "%s are not enough to carry it: only %.0f %% of its weight." % ("Balloon and levitite" if F0 else "The %d blocks of levitite" % R["levitite"] if R["levitite"] else "The balloon has no burner below it, so it", 100 * ratio)
            fx = ("The balloon still has room: add burners for %.0f m\u00b3 more hot air." % miss) if spare > miss else "Make the balloon about %.0f m\u00b3 bigger%s, or add %d blocks of levitite." % (miss, "" if hull else " (it has none now)", math.ceil((W - R["levF"] - F0 * p0) / (cr.LEVITITE * G)))
            out.append(card("lift", "red", "Lift", say.replace("so it are", "so it is"), "%.1f x weight" % ratio, fx))
        for b in R["balloons"][:1]:
            f = b["pos"][0]
            out.append(card("balance", "green" if abs(f) < 3 and abs(b["pos"][1]) < 1.5 else "yellow", "Balance", "The balloon pulls %s the centre of mass." % ("right above" if abs(f) < 3 and abs(b["pos"][1]) < 1.5 else "%.0f blocks %s" % (abs(f), "ahead of" if f > 0 else "behind")), "%.1f blocks off" % math.hypot(f, b["pos"][1]),
                            None if abs(f) < 3 and abs(b["pos"][1]) < 1.5 else "Move heavy parts %s, or it hangs %s." % ("forward" if f > 0 else "back", "with the tail down" if f > 0 else "with the nose down"), [h for h in b["burners"][:8]]))
    else:
        need = max(W - carried, 0.0)
        twr = up / need if need else 9.9
        N["thrustToWeight"] = round(twr, 2)
        q, off = cr.share([dict(a, max=a["max"] * (p0 if a["pexp"] else 1)) for a in lift], [need, 0.0, 0.0]) if lift else ([], 1.0)
        light = "green" if twr >= 1.4 else "yellow" if twr >= 1.1 else "red"
        unsure = bool(guess) and light == "green" and twr < 3
        if unsure:
            light = "yellow"
        high = None
        if twr > 1:
            high = 70
            while high < 1200 and sum(a["max"] * (pressure(high + 5, air) if a["pexp"] else 1) for a in lift) > need * 1.05:
                high += 5
        N["ceiling"] = high
        rpm = "" if not guess else " This counts on %d turns per minute, which is a guess: click a rotor and correct it." % (guess[0]["rpm"] or 0)
        out.append(card("hover", light, "Hovering", ("The rotors can lift %.1f times its weight near the ground." % twr if lift else "Nothing on it pushes up.") + rpm, "%.1f x weight" % twr if lift else "none",
                        None if light == "green" else "Click a rotor in step 2 and set how strong it really is." if unsure else ("For a safe margin it needs 1.4 times: " + more(lift, need, up)) if lift else "Add rotors that face up: a propeller bearing with sails.", ids(lift)))
        if lift and high is not None and high < 1195:
            out.append(card("height", "green" if high >= top else "yellow", "Highest height", "The air gets thinner higher up. It can hover up to about height %d." % high, "Y %d" % high, None if high >= top else "%s height %d. Make it lighter, or give it more sails or faster rotors." % (needs, top)))
        if lift:
            gyro = [a for a in lift if a["gyro"]]
            if len(cr.spots(lift)) == 1:
                x = [sum(a["max"] * a["pos"][k] for a in lift) / max(sum(a["max"] for a in lift), 1e-9) for k in range(3)]
                lean = math.degrees(math.atan2(math.hypot(x[0], x[1]), max(x[2], 0.1)))
                N["lean"] = round(lean, 1)
                side = "ahead of" if x[0] > 0.3 else "behind" if x[0] < -0.3 else "right of" if x[1] > 0 else "left of"
                ok = x[2] > 0.5 and lean < 6
                out.append(card("balance", "green" if ok else "yellow" if x[2] > 0.5 and lean < 12 else "red", "Balance", "It hangs under one rotor. %s" % ("The rotor sits right above the centre of mass." if lean < 2 else "The rotor is %.1f blocks %s the centre of mass: it will hang %.0f degrees askew." % (math.hypot(x[0], x[1]), side, lean) if x[2] > 0.5 else "But the rotor is not above the centre of mass, so it wants to tip over."),
                                "%.0f degrees" % lean, None if ok else "Move the rotor or heavy blocks until the rotor stands over the centre of mass."))
            else:
                ok = off < 0.03
                w = max(q) if q else 1.0
                N["busiest"] = round(w, 2)
                out.append(card("balance", "green" if ok and w < 0.85 else "yellow" if ok else "red", "Balance", "All rotors together hold it level; the busiest one works at %.0f %%." % (100 * w) if ok else "The rotors cannot hold it level: the centre of mass is too far from their middle.", "%.0f %%" % (100 * w) if ok else "tips over",
                                None if ok and w < 0.85 else "Move heavy blocks towards the middle of the rotors, or give the weaker side more sails.", ids(lift)))
            tilt = [a for a in lift if a["tilt"] and a["tilt"]["ctl"]]
            swivel = [a for a in lift if a["tilt"] and not a["tilt"]["ctl"]]
            four = spread(lift)
            smart = [a for a in lift if a.get("smart")]
            if swivel:
                up_ = all(a["gyro"] for a in swivel)
                out.append(card("swivel", "yellow", "Tilting rotors", "Its rotors stand on parts that swivel. " + ("But they hang on gyroscopic bearings, which pull straight up again at once. So tilting them does not move it, and I count them as fixed upright." if up_ else
                                "These follow a turning shaft, and the computer can neither see nor set their angle. So I count the rotors as fixed upright."), "not used",
                                "Lock them upright, and move it with propellers that push forward." if up_ else "Lock them upright. Or let the autopilot tilt them: put a tilt adapter (mod Create: Propulsion) into the shaft that turns each swivel bearing.", ids(swivel)))
            if tilt:
                t = tilt[0]["tilt"]["axis"]
                out.append(card("swivel", "yellow", "Tilting rotors", "Tilt adapters turn the swivel bearings of its rotors, and the autopilot uses them. I cannot see in the blocks which way they turn.", "used",
                                "Try it on the ground before the first flight: set 10 degrees on the tilt adapter. The rotor must lean %s. If it leans the other way, click the rotor in step 2 and say so." % ("to the %s" % ("right" if t[0] > 0 else "left") if abs(t[0]) > abs(t[1]) else "forward" if t[1] < 0 else "back"), ids(tilt)))
            if four or gyro or tilt or smart:
                out.append(card("tilt", "green", "Staying level", "It can lean by giving the rotors different power." if four else "It can lean by tilting its rotor." if tilt else
                                "It stays level by itself: %s, and it hangs below them." % ("a gyroscopic bearing always pulls straight up" if gyro else "smart propellers always pull straight up"), "ok"))
            else:
                out.append(card("tilt", "red", "Staying level", "Nothing on it can correct a lean, so it will tip over.", "missing", "Use a gyroscopic propeller bearing above the centre of mass, or at least three rotors around it."))
    # ---- turning and moving
    I = A["inertia"][1]
    shaft = {str(a["ctl"].get("pos")) for a in lift if a["ctl"] and a["ctl"].get("pos")}
    tied = [a for a in live if abs(a["dir"][1]) > 0.7 and a["ctl"] and str(a["ctl"].get("pos")) in shaft]
    both_ways = lambda a: a["steps"] != 1 or a.get("neg")      # a directional gearshift: full push to either side, or none
    side = [a for a in live if abs(a["dir"][1]) > 0.7 and both_ways(a) and a not in tied]
    onoff = [a for a in live if abs(a["dir"][1]) > 0.7 and not both_ways(a)]
    rough = [a for a in side if a["steps"] == 1]
    nozzle = [a for a in lift if "vector_thruster" in a["type"]]
    ahead = [a for a in live if abs(a["dir"][0]) > 0.7]
    tw = 0.0
    for a in side:
        tw += a["max"] * abs(a["pos"][0])
    pair = len({a["pos"][1] > 0 for a in ahead if abs(a["pos"][1]) > 0.7}) > 1      # propellers left and right of the middle that push forward
    if len({round(a["pos"][1]) for a in ahead if abs(a["pos"][1]) > 0.7}) > 1:
        both = [a for a in ahead if a["ctl"] or a["type"].startswith("createpropulsion")]
        own = len({str((a["ctl"] or {}).get("pos")) for a in both})
        if own > 1:
            tw += min(sum(a["max"] * a["pos"][1] for a in ahead if a["pos"][1] > 0), sum(-a["max"] * a["pos"][1] for a in ahead if a["pos"][1] < 0))
    tiltY = sum(a["max"] * abs(a["pos"][1]) * math.sin(math.radians(12)) for a in lift if a["tilt"] and a["tilt"]["ctl"] and a["tilt"]["axis"][1]) if len({a["pos"][1] > 0 for a in lift if a["tilt"]}) > 1 else 0.0
    tw += tiltY + sum(a["max"] * math.sin(math.radians(20)) * math.hypot(a["pos"][0], a["pos"][1]) for a in nozzle if a["ctl"])      # (they swing 30 degrees; some of it is needed for other things)
    ship = kind == "airship"
    far = 0.45 * max((A.get("size") or {}).get("nose") or 0, (A.get("size") or {}).get("tail") or 0, 2) * 2
    need_ = math.radians(1.5 if ship else 4) * I / far      # the push at the nose or tail that turns it well enough
    if need_ <= 200:
        small = "a small propeller"
    else:
        small = "a propeller bearing with about %d sails (at 128 turns per minute)" % math.ceil((need_ / 25.6) ** (2 / 3))      # force = sails ^ 1.5 x turns x 0.2 (suite/parts)
    acc = math.degrees(tw / I) if I else 0
    N["yaw"] = round(acc, 1)
    rud = [s for s in A.get("surfaces") or [] if s.get("hinge") == "upright" and s.get("sails")]
    if acc < 1 and pair and ship:
        out.append(card("yaw", "red", "Turning", "Its left and right propellers hang on the same speed control, so they always push equally and cannot turn it.%s" % (" It has a rudder, but the autopilot cannot set it." if rud else ""), "not separate",
                        "Give the left and the right propeller each its own rotation speed controller: then they turn it, also when it stands still.", ids(ahead)))
    elif acc < 1 and rud and ship:
        out.append(card("yaw", "red", "Turning", "It has a rudder, but the autopilot for airships cannot set it, and a rudder does nothing while the ship stands still.", "rudder only", "Put %s that faces sideways at the nose or tail, with its own rotation speed controller." % small, [s["pos"] for s in rud]))
    elif acc < 1 and tied:
        out.append(card("yaw", "red", "Turning", "Its sideways propeller hangs on the same speed control as the main rotor, so it always pushes along and turns the nose away.", "not separate", "Give the sideways propeller its own rotation speed controller.", ids(tied)))
    elif acc < 1 and onoff:
        out.append(card("yaw", "red", "Turning", "Its sideways propeller can only be switched on and off. That is too rough to hold a direction.", "on/off", "Drive it through its own rotation speed controller instead of the gearshift or clutch.", ids(onoff)))
    elif acc < 1 and kind == "multi" and lift and spread(lift):
        out.append(card("yaw", "yellow", "Turning", "It cannot turn its nose, but it can fly in every direction without turning. Rotors in this mod give no turning force of their own.", "not possible", "To turn it, put %s that faces sideways at the nose and one at the tail, each with its own speed controller." % small))
    else:
        out.append(card("yaw", "yellow" if acc >= 1 and rough else "green" if acc >= (1.5 if ship else 4) else "yellow" if acc >= 1 else "red", "Turning", "It can turn its nose with %s.%s" % ("sideways propellers" if side else "its tilting rotors" if tiltY else "its swinging nozzles" if nozzle and not pair else "different power left and right", " But a sideways propeller of it knows only full power or none, so it holds its direction roughly." if rough else "") if acc >= 1 else "Nothing can turn its nose left and right. Rotors in this mod give no turning force of their own, so different rotor speeds do not turn it.", "%.0f degrees/s\u00b2" % acc if tw else "missing",
                    "Drive it through its own rotation speed controller instead of the gearshift." if acc >= 1 and rough else None if acc >= (1.5 if ship else 4) else "Put %s that faces sideways at the tail%s, as far from the middle as you can, with its own speed controller." % (small, "" if kind == "heli" or ship else " and one at the nose"), ids(side)))
    F = sum(a["max"] for a in ahead if a["dir"][0] > 0)
    Df = max(R["drag"]["f"], 0.05)
    lean = 12 if kind != "airship" else 0
    stiff = bool(lift) and all(a["gyro"] for a in lift)      # such a rotor always pushes straight up, so leaning does not move it
    pull = F or (W * math.tan(math.radians(lean)) if lift and kind != "airship" and not stiff else 0)
    v = pull / Df if pull else 0
    air_ = min([a["max"] / a["vdep"] for a in ahead if a["vdep"]] or [999]) if ahead else 999
    v = min(v, air_, 130)
    known = R["drag"]["f"] >= 0.3 or v < 130      # hardly any sails: the drag of plain blocks is not known, so no number
    N["topSpeed"] = round(v) if known else None
    how = "up to about %d m/s" % v if known else "how fast I cannot say, it has hardly any sails to slow it"
    out.append(card("forward", "green" if pull else "red", "Moving forward", "Propellers push it, %s." % how if F else "It moves by leaning forward, %s." % how if pull else "Nothing pushes it forward%s." % (", and a gyroscopic rotor always pulls straight up" if stiff else ""), ("about %d m/s" % v if known else "ok") if v else "missing", None if pull else core.TWO, ids(ahead)))
    if kind == "vtol" and R["wingSpeed"]:
        out.append(card("wings", "green" if R["wingSpeed"] < 0.8 * v else "yellow", "Wings", "Its wings carry it from about %d m/s on%s." % (R["wingSpeed"], "" if R["wingSpeed"] < 0.8 * v else ", which it hardly reaches: it will fly on its rotors"), "%d m/s" % R["wingSpeed"]))
    if A.get("liftOpen"):      # (the plane's card has it from the findings)
        U = A["liftUnknown"]
        out.append(card("wings", "yellow", "Wing blocks", "How much these blocks carry is not known: %s. They are not counted, so the speed at which its wings carry it is not known either." % ", ".join("%d %s" % (u["count"], u["block"]) for u in U[:4]),
                        "not known", "Try the first flight with a lot of room. Reading the aircraft from inside the game's own folder lets me look into the mod.", [u["places"][0] for u in U]))
    # ---- power and what the computer can reach
    seen = set()
    for a in live:
        if a["short"] and a["at"] and tuple(sorted(tuple(e["pos"]) for e in a["engines"])) not in seen:
            seen.add(tuple(sorted(tuple(e["pos"]) for e in a["engines"])))
            have, need_ = a["short"]
            ok = any("speed controller" in str(b["ctlBy"]) for b in live if b["engines"] == a["engines"])
            out.append(card("power", "yellow" if ok else "red", "Engine power", "At full speed the propellers ask for %d su, the engines give %d." % (need_, have) + (" So I count with fewer turns." if ok else " Then Create stops the whole shaft."), "%d %%" % (100 * have / need_), "Add %s." % words(math.ceil((need_ - have) / 2048), "portable engine")))
    no = [a for a in live if not a["ctl"]]
    fixed = [a for a in live if a["ctl"] and a["steps"] == 1]
    own = {}
    for a in lift:
        if a["ctl"]:
            own.setdefault(str(a["ctl"].get("pos")), []).append(a)
    if no:
        out.append(card("control", "red", "Control", "The computer cannot set the power of %s." % words(len(no), "propeller"), "missing", "Drive each of them through its own rotation speed controller that a wired modem connects to the computer. Is there one? Click the propeller and say which.", ids(no)))
    elif kind == "multi" and len(own) < 3:
        out.append(card("control", "red", "Control", "All rotors hang on %s, so they always turn equally fast and cannot hold it level." % words(len(own), "speed control"), "%d for %d rotors" % (len(own), len(lift)), "Give every rotor its own rotation speed controller.", ids(lift)))
    elif not ship and [a for a in lift if a in fixed]:
        f = [a for a in lift if a in fixed]
        out.append(card("control", "red", "Control", "The computer can only switch the rotors that lift it on and off, nothing between. So it can neither hold its height nor its balance.", "on/off", "Put a rotation speed controller in place of the clutch or gearshift of each rotor (rotors on one shaft share it), and connect it to the computer with a wired modem.", ids(f)))
    elif [a for a in fixed if a not in rough]:
        f = [a for a in fixed if a not in rough]
        out.append(card("control", "yellow", "Control", "%s only full power or none, nothing between." % words(len(f), "propeller knows", "propellers know"), "on/off", "With a rotation speed controller instead of the gearshift or clutch it flies much more smoothly.", ids(f)))
    else:
        out.append(card("control", "green", "Control", "The power of every propeller can be set.", "ok"))
    return out + equipment(A, kind), N


def spread(lift):
    """Three or more rotors that are not in one line"""
    S = cr.spots(lift)
    return any(abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) > 4 for i, a in enumerate(S) for j, b in enumerate(S[i + 1:], i + 1) for c in S[j + 1:])


def more(lift, need, up):
    """What brings it to 1.4 times the weight: more sails on each rotor"""
    k = 1.4 * need / max(up, 1e-9)
    s = [a for a in lift if a["sails"]]
    if s and k < 12:
        n = round(sum(a["sails"] for a in s) / len(s))
        want = math.ceil(n * k ** (2 / 3))
        rpm = max(a["rpm"] or 0 for a in s)
        return "about %d sails on each rotor instead of %d%s." % (want, n, ", or faster rotors (they turn at %d, 256 is the most)" % rpm if rpm < 250 else "")
    return "more or bigger rotors, or make it lighter."


RANK = ("hover", "lift", "tilt", "balance", "power", "yaw", "forward", "control", "height", "wings", "swivel", "spare", "computer")      # what to build first: without lift nothing else matters


def agree(cards, asked):
    """The flight program itself was asked about this description (hoversim.ask). It is the one that flies, so its word counts; but every cause stands only once, in one wording.
    asked: {"why": why it refuses or None, "warn": [...]} or None if nobody could be asked"""
    have = {c["key"]: c for c in cards}
    find = lambda k: have.get(k) or have.get({"lift": "hover", "hover": "lift"}.get(k))

    def put(c, light):
        out = card({"lift": "hover"}.get(c["key"], c["key"]) if "hover" in have else c["key"], light, c["title"], c["text"], None, c["fix"])
        cards.append(out)
        have[out["key"]] = out
    if asked:
        why = core.refusal(asked["why"]) if asked.get("why") else None
        if why:
            c = find(why["key"])
            if not c:
                put(why, "red")
            elif c["light"] != "red":
                c.update(light="red", text=why["text"], value=None, fix=c["fix"] if c["fix"] and c["light"] == "yellow" and why["key"] == "yaw" else why["fix"] or c["fix"])
        said = [w for w in (core.core(w) for w in asked.get("warn") or []) if w]
        for w in said:
            c = find(w["key"])
            if not c:
                put(w, "yellow")
            elif c["light"] == "green":
                c.update(light="yellow", text=w["text"], value=None, fix=w["fix"])
        if not asked.get("why"):      # it would take off: then what I called impossible is at least possible
            for c in cards:
                w = next((w for w in said if w["key"] == c["key"]), None)
                if c["light"] == "red" and c["key"] in ("tilt", "balance", "yaw", "forward"):
                    c.update(light="yellow", value=None, **({"text": w["text"], "fix": w["fix"]} if w else {"text": "The flight program thinks that it can do this, but only just. The test flights in step 4 will show it."}))
    a, b = have.get("yaw"), have.get("forward")
    if a and b and a["light"] == b["light"] == "red" and a["value"] in ("missing", None) and b["value"] in ("missing", None):      # one cure for both
        a.update(title="Moving and turning", text=b["text"] + " And nothing can turn its nose left and right.", fix=core.TWO)
        cards.remove(b)
    return arrange(cards)


def arrange(cards):
    """Red ones first, the most important on top"""
    return sorted(cards, key=lambda c: ({"red": 0, "yellow": 1, "green": 2}.get(c["light"], 3), RANK.index(c["key"]) if c["key"] in RANK else 50))


def verdict(cards):
    red, yellow = [c for c in cards if c["light"] == "red"], [c for c in cards if c["light"] == "yellow"]
    if red and all(c["key"] == "computer" for c in red):
        return {"light": "red", "title": "Not yet", "text": "Only the computer is missing." + (" The test flights in step 4 show whether the rest is good enough." if yellow else "")}
    if red:
        return {"light": "red", "title": "Not yet", "text": "%s must be changed first. Begin at the top of the list." % words(len(red), "thing") if len(red) > 1 else "One thing must be changed first."}
    if yellow:
        return {"light": "yellow", "title": "Yes, with care", "text": "It should fly. %s." % ("One thing could be better" if len(yellow) == 1 else "%d things could be better" % len(yellow))}
    return {"light": "green", "title": "Yes", "text": "Everything it needs is there. The test flights in step 4 show how well it flies."}
