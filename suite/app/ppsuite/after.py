"""After the first flight: what the autopilot wrote down on its computer (flight recording, landings, what it learned) in plain words, and what to change."""
import math
import re
from datetime import datetime

from ppimport import tune_sim as ts

from . import words

WANT = ("log.csv", "log.old", "logbook.txt", "lperf.txt", "fms_learn.txt", "fms_cfg.txt", "thrust.txt", "terrain.txt", "apset.txt", "aircraft.txt", "airports.txt", "craft.txt", "hover_log.txt", "hover_log.old", "hover_tune.txt", "hover_cfg.txt")
SWITCH = "The recording is off unless you switch it on in the aircraft: MORE > LOGBOOK > RECORD OFF in a plane, PLANE > MESSAGES > RECORD OFF in everything else (it then says RECORD ON)."
FILES = "A plane writes log.csv, logbook.txt, airports.txt, lperf.txt and fms_learn.txt. Everything else writes hover_log.txt, hover_tune.txt and hover_cfg.txt."
# columns of /log.csv as src/fms.lua FR.logLine writes them
COL = dict(t=0, phase=1, x=4, y=5, z=6, V=7, hdg=8, pitch=10, roll=11, vs=13, elev=15, ail=16, bankT=19, p=23, hT=29, press=31, vph=36)


def table(text):
    try:
        t = ts.unlua(text)
        return t if isinstance(t, (dict, list)) else {}
    except Exception:
        return {}


def seq(v):
    """A Lua list, whatever unlua made of it"""
    if isinstance(v, list):
        return v
    if isinstance(v, dict):
        return [v[k] for k in sorted((k for k in v if isinstance(k, int) or str(k).isdigit()), key=int)]
    return []


def flights(text):
    """[[row as numbers]] one list per flight: a new one starts after a break of 20 seconds or a stop on the ground"""
    out, cur, last = [], [], None
    for line in text.splitlines():
        q = line.split(",")
        if len(q) < 36:
            continue
        try:
            r = {k: (q[i] if k in ("phase", "vph") else float(q[i])) for k, i in COL.items() if i < len(q)}
        except ValueError:
            continue
        if last is not None and not 0 <= r["t"] - last <= 20:
            out.append(cur)
            cur = []
        last = r["t"]
        cur.append(r)
    out.append(cur)
    return [f for f in out if len(f) > 50]


def mean(L):
    return sum(L) / len(L) if L else None


# ------------------------------------------------------------------------------------------------ helicopters, multicopters, VTOLs, airships
PAD = 6      # blocks: farther from the middle of the pad than this is beside it (the same limit as in the simulated flights)
READY = re.compile(r"Protopilot hover \S+ ready|AIRCRAFT CHANGED")
STAY = {"NOT CLEAR WHICH WAY THE NOZZLES PUSH": "the test movements did not show clearly which way they push", "IT SPINS": "it began to spin when they moved", "FLYING AWAY": "it flew away from its place when they moved",
        "DRIFTED AWAY IN THE TEST MOVEMENTS": "it drifted away in its test movements"}


def hover_log(text):
    """/hover_log.txt as hover.lua H.writeLog writes it: time of day;seconds since the start;phase;x;y;z;message. Without a message it only says where the aircraft was. The phase and the place are those of the moment of writing, up to half a second later."""
    R = []
    for line in text.splitlines():
        q = line.strip().split(";", 6)
        try:
            R.append({"day": q[0], "t": float(q[1]), "phase": q[2], "x": float(q[3]), "y": float(q[4]), "z": float(q[5]), "say": q[6].strip()})
        except (IndexError, ValueError):
            continue
    return R


def hover_flights(R):
    """-> [{"rows", "end"}]. end: "landed" | "refused" (never left, the core said why) | "down" (engines off on the ground, with a reason) | "restart" (the computer started anew without a landing) | "open" (the recording stops)"""
    out, cur = [], None

    def close(end):
        nonlocal cur
        out.append(dict(cur, end=end))
        cur = None
    for r in R:
        s = r["say"]
        if READY.match(s) and r["phase"] == "PARKED":
            if cur:
                close("restart")
        elif r["phase"] == "PARKED":
            if cur:
                cur["rows"].append(r)
                if s == "LANDED":
                    close("landed")
                elif words.refusal(s):
                    close("down")
            elif words.refusal(s):
                if out and out[-1]["end"] == "refused" and out[-1]["rows"][-1]["say"] == s:
                    out[-1]["rows"].append(r)      # the same answer again
                else:
                    out.append({"rows": [r], "end": "refused"})
        else:
            cur = cur or {"rows": []}
            cur["rows"].append(r)
    if cur:
        close("open")
    return out


def hover(F, E, fact, tell):
    """What the hover autopilot wrote down -> facts and advice about its last flight"""
    R = hover_log(F.get("hover_log.old", "") + "\n" + F.get("hover_log.txt", ""))
    L = hover_flights(R)
    K = table(F.get("hover_tune.txt", ""))
    K = K if isinstance(K, dict) else {}
    pads = table(F.get("hover_cfg.txt", ""))
    pads = pads.get("pads") if isinstance(pads, dict) else None
    pads = {n: p for n, p in (pads if isinstance(pads, dict) else {}).items() if isinstance(p, dict) and all(isinstance(p.get(k), (int, float)) for k in "xz")}
    done = [f for f in L if f["end"] != "refused"]
    if not L:
        if R:
            fact("Last entry", R[-1]["day"] or "%.0f s after the start" % R[-1]["t"])
            tell("yellow", "The autopilot is running, but it has not tried to take off yet. Fly once, then come back.")
        return
    landed = sum(1 for f in done if f["end"] == "landed")
    if done:
        fact("Flights in the recording", str(len(done)), None, "gray")
        fact("Ended with a landing", "%d of %d" % (landed, len(done)), None, "green" if landed == len(done) else "yellow")
    if L[-1]["end"] == "refused":      # the newest thing it did: it said no
        f = L[-1]
        c = words.refusal(f["rows"][-1]["say"])
        fact("Last try", "refused to take off", None, "red")
        tell("red", "It refused to take off. " + c["text"] + (" " + c["fix"] if c["fix"] else ""))
    if done:
        last_flight(done[-1], pads, fact, tell, L[-1] is done[-1])
    learned(K, E, fact, tell)


def last_flight(f, pads, fact, tell, newest):
    rows, end = f["rows"], f["end"]
    say = [r["say"] for r in rows]
    a, z = rows[0], rows[-1]
    has = lambda s: any(x.startswith(s) for x in say)
    up = [r for r in rows if r["phase"] in ("AIR", "TUNE", "EMERG")]
    if a["day"]:
        fact("Last flight", a["day"][:16])
    took = seconds(a, z)
    if took > 1:
        fact("It took", "%d min %02d s" % divmod(round(took), 60))
    if up:
        fact("Highest entry", "Y %.0f" % max(r["y"] for r in rows))
    off = [s for s in say if words.refusal(s) and not s.startswith("TOO HEAVY TO CLIMB")]
    dead = [m[1] for m in (re.match(r"ENGINE (\S+) FAILED", s) for s in say) if m]
    forced = any("FORCED LANDING" in s for s in say)
    # ---- how it ended
    if off:
        c = words.refusal(off[-1])
        fact("How it ended", "it did not get off the ground" if not up else "engines switched off", None, "red")
        tell("red", c["text"] + (" " + c["fix"] if c["fix"] and not dead else ""))
    elif end == "landed":
        fact("How it ended", "landed", None, "green")
    elif end == "restart":
        fact("How it ended", "without a landing", None, "red")
        tell("red", "The flight ended in the air: there is no landing in the recording, and after that the computer started anew. Most likely it crashed%s." % (" after %s failed" % " and ".join(words.engine(d) for d in dead) if dead else "") + where(z, a))
    elif has("TOUCHDOWN") and z["phase"] == "SETTLE":
        fact("How it ended", "touched down", None, "green")
    else:
        fact("How it ended", "the recording stops in the air", None, "red" if dead else "yellow")
        tell("red" if dead else "yellow", "The recording stops while it is flying%s. If it is not in the air any more, it crashed there, or the computer was broken or switched off." % (", after %s failed" % " and ".join(words.engine(d) for d in dead) if dead else "") + where(z, a))
    # ---- what happened on the way
    for d in dict.fromkeys(dead):
        n = words.engine(d)
        tell("red", "%s%s stopped pushing, or pushed much less than it should. %s" % (n[:1].upper(), n[1:], "The others could not hold it any more: it came down in a forced landing. " if forced else "The autopilot went to land. ") + "Check its fuel, its shaft and its wiring.")
    if has("TOO HEAVY TO CLIMB"):
        c = words.core("TOO HEAVY TO CLIMB")
        tell("red", c["text"] + " " + c["fix"])
    if has("LOW FUEL"):
        tell("yellow", "It ran low on fuel and went to land. Fill it up, or give it bigger tanks.")
    if has("NO PROGRESS"):
        tell("yellow", "For two minutes it did not get any closer to its goal, so it went down to land where it was. Its drive may be too weak, or a part does not push the way it should. Check in step 2 which way each propeller pushes.")
    if has("NOT ON THE GROUND"):
        tell("yellow", "It thought it had landed, but it was still in the air, and caught itself. Is the landing pad flat and big enough?")
    if has("CTRL ERR") or any(re.match(r"(CONTROL|FUEL|COMMANDS|SCREEN) RESTART", s) for s in say):
        bad = next(s for s in say if s.startswith("CTRL ERR") or " RESTART: " in s)
        tell("yellow", "The autopilot had an error in the flight and went on: \"%s\". Install it again. If the message comes back, a connected part may be missing." % bad[:120])
    if has("COMPUTER RESTARTED"):
        tell("yellow", "The computer started anew in the air and took over again. Do not leave the area while it flies: a computer stops when nobody is near.")
    tests(say, has, fact, tell, bool(up))
    landing(rows, say, pads, fact, tell, a, bool(dead) or has("NO PROGRESS") or has("TOO HEAVY TO CLIMB"))


def seconds(a, z):
    """From one line to another. The seconds in the log begin anew when the computer restarts, the time of day does not"""
    try:
        return (datetime.strptime(z["day"], "%Y-%m-%d %H:%M:%S") - datetime.strptime(a["day"], "%Y-%m-%d %H:%M:%S")).total_seconds()
    except ValueError:
        return z["t"] - a["t"]


def where(z, a):
    d = math.hypot(z["x"] - a["x"], z["z"] - a["z"])
    return " Last entry: x %.0f, y %.0f, z %.0f, %s." % (z["x"], z["y"], z["z"], "%.0f blocks from where it took off" % d if d >= 3 else "above the place where it took off")


def tests(say, has, fact, tell, up):
    """The small movements of the first flight, with which it measures itself"""
    stay = next((STAY[s.split(":")[0]] for s in reversed(say) if s.endswith("THEY STAY STRAIGHT") and s.split(":")[0] in STAY), None)
    if stay:
        fact("Nozzles", "stay straight", "swing", "yellow")
        tell("yellow", "Its nozzles stay straight, because %s. It flies by leaning instead, and turns worse. To let it try again: tap REPEAT TEST FLIGHT on the screen page TUNE, on a wide, flat, open place." % stay)
    if has("TEST MOVEMENTS DONE"):
        fact("Test movements", "done" + (", at the second try" if has("DRIFTED AWAY: ") else ""), None, "green")
    elif has("TEST MOVEMENTS STOPPED: LANDING"):
        fact("Test movements", "stopped, it drifted away", None, "red")
        tell("red", "It drifted away in its test movements, so it stopped them and landed. A part may push the other way than I think: check the arrows in step 2, turn the wrong one round, then tune and install again.")
    elif has("TEST MOVEMENTS STOPPED"):
        fact("Test movements", "stopped by you", None, "yellow")
        tell("yellow", "The test movements were stopped. The next takeoff begins with them again: let them finish, they take about 30 seconds.")
    elif has("FIRST FLIGHT") and not stay:
        fact("Test movements", "not finished", None, "yellow")
    turned = [m[1] for m in (re.match(r"(\S+) PUSHES THE OTHER WAY", s) for s in say) if m]
    if turned:
        fact("Pushes the other way", ", ".join(words.engine(t) for t in turned))
        tell("green", "%s push%s the other way than I thought. The autopilot noticed it and flies with it; you need not change anything." % (", ".join(words.engine(t) for t in turned), "es" if len(turned) == 1 else ""))


def landing(rows, say, pads, fact, tell, a, known):
    """Where it came down, measured from the pad it was going to"""
    at = next((r for r in reversed(rows) if r["say"] in ("LANDED", "TOUCHDOWN")), None)
    if not at:
        return
    goal = next((s[len("LANDING AT "):] for s in reversed(say) if s.startswith("LANDING AT ")), None)
    here = next((i for i, s in reversed(list(enumerate(say))) if s.startswith(("LANDING HERE", "NO PROGRESS", "TOO HEAVY TO CLIMB"))), -1)
    chosen = here > max((i for i, s in enumerate(say) if s.startswith("LANDING AT ")), default=-1)
    far = lambda p: math.hypot(at["x"] - p["x"], at["z"] - p["z"])
    if goal in pads:
        d = far(pads[goal])
        fact("Landed", "on the pad %s" % goal if d <= PAD else "%.0f blocks from the pad %s" % (d, goal), None, "green" if d <= PAD else "yellow")
        if d > PAD and not known and not chosen:
            tell("yellow", "It landed %.0f blocks beside the pad %s. Is something in the way there, or was the pad saved in another place? Stand on it and save it again." % (d, goal))
    elif pads:
        n = min(pads, key=lambda n: far(pads[n]))
        d = far(pads[n])
        fact("Landed", "on the pad %s" % n if d <= PAD else "in the open, %.0f blocks from the pad %s" % (d, n))
    else:
        d = math.hypot(at["x"] - a["x"], at["z"] - a["z"])
        fact("Landed", "where it took off" if d <= PAD else "%.0f blocks from where it took off" % d)


def learned(K, E, fact, tell):
    """/hover_tune.txt: what it measured. kF = its engines push so many times as strongly as /craft.txt says (hover.lua H.runUp, H.learn)"""
    k = K.get("kF") if K.get("tuned") else None
    if isinstance(k, (int, float)) and 0 < k < 9:
        fact("Lift it measured", "%.0f %%" % (100 * k), "100 %", "green" if abs(k - 1) < 0.12 else "yellow")
        if k <= 0.88:
            tell("yellow", "Its engines push only %.0f %% as strongly as I had worked out. The autopilot already flies with the measured value. Do all engines run at full speed and have fuel? If so, my number is too high: in step 2 click the parts that lift it, set each to %.0f %% of its push, and tune again. Then I also know how much it can carry." % (100 * k, 100 * k))
        elif k >= 1.12:
            tell("green", "Its engines push %.0f %% more strongly than I had worked out. The autopilot already flies with the measured value." % (100 * k - 100))
    m, w = K.get("mass"), E.get("weight")
    if isinstance(m, (int, float)) and w:
        k = m * 11 / w      # the game's own number against the blocks I read (gravity 11)
        fact("Weight", "%.1f" % m, "%.1f" % (w / 11), "green" if abs(k - 1) < 0.08 else "yellow")
        if not 0.6 < k < 1.7:
            tell("yellow", "Are these files from another aircraft? This one weighs %.0f, the aircraft that you opened here weighs %.0f. Open the right one in step 1, then read the files again." % (m, w / 11))
        elif abs(k - 1) >= 0.08:
            tell("yellow", "It weighs %.0f %% %s than when I read it in. Did you rebuild or load it? Then read it in again, tune it and install it again." % (abs(100 * k - 100), "more" if k > 1 else "less"))


def look(files, expected):
    """files: {name: text}. expected: numbers of the tuner if they are known. -> {"facts", "advice", "track", "landings"}"""
    F = {k.lower().split("/")[-1]: v for k, v in files.items()}
    facts, advice, track = [], [], []

    def fact(name, value, was=None, light="gray"):
        facts.append({"name": name, "value": value, "expected": was, "light": light})

    def tell(light, text, change=None):
        advice.append({"light": light, "text": text, "change": change})
    E = {k: v for k, v in expected.items() if isinstance(v, (int, float))}
    L = flights(F["log.csv"]) if "log.csv" in F else []
    line = table(F.get("terrain.txt", ""))
    line = line.get("top") if isinstance(line, dict) else None
    if L:
        f = max(L[-3:], key=len)
        air = [r for r in f if r["phase"] in ("AIR", "APPROACH", "FLARE")]
        t0, nxt = f[0]["t"], 0.0
        for r in f:
            if r["t"] >= nxt:
                nxt = r["t"] + 0.5
                track.append([round(r["t"] - t0, 1), r["x"], r["y"], r["z"], r["V"], r["pitch"], r["roll"], r["hdg"], r["vph"] if r["phase"] == "AIR" else r["phase"]])
        fact("Length of the recording", "%d min %02d s" % divmod(round(f[-1]["t"] - t0), 60))
        if air:
            fact("Top speed", "%.0f m/s" % max(r["V"] for r in air), "%.0f" % E["maxSpeed"] if "maxSpeed" in E else None)
            fact("Highest", "Y %.0f" % max(r["y"] for r in air), "Y %.0f" % E["ceiling"] if "ceiling" in E else None)
            fact("Steepest bank", "%.0f degrees" % max(abs(r["roll"]) for r in air), "%.0f" % E["bankLimit"] if "bankLimit" in E else None)
        C = [r for r in air if r["phase"] == "AIR" and r["vph"] == "CRZ" and r["hT"] > 0]
        steady = [r for i, r in enumerate(C) if i > 100 and abs(r["hT"] - C[i - 100]["hT"]) < 1]
        if len(steady) > 60:
            off = [abs(r["y"] - r["hT"]) for r in steady]
            off.sort()
            h = off[int(len(off) * 0.95)]
            fact("Holds its height within", "%.0f blocks" % max(h, 1), None, "green" if h < 6 else "yellow" if h < 15 else "red")
            if h >= 10:
                tell("yellow", "On the way its height swings by %.0f blocks. Gentler settings calm it down." % h, {"style": -1})
            level = [r for r in steady if abs(r["bankT"]) < 2]
            rock = math.sqrt(mean([r["p"] ** 2 for r in level])) if len(level) > 60 else 0
            if rock > 6:
                tell("yellow", "It rocks from side to side while it flies straight (%.0f degrees per second)." % rock, {"style": -1})
        hard = sum(1 for r in air if abs(r["elev"]) > 0.95) / max(len(air), 1)
        if hard > 0.05:
            tell("yellow", "The elevator was fully used in %.0f %% of the flight. It needs a bigger elevator, or the centre of mass is not in the right place." % (100 * hard))
        if line is not None and C:
            low = [r for r in C if r["y"] < line]
            if len(low) > 20:
                tell("red", "It cruised below your terrain line (Y %d), at Y %.0f at the lowest." % (line, min(r["y"] for r in low)))
    B = [b for b in seq(table(F.get("logbook.txt", ""))) if isinstance(b, dict) and isinstance(b.get("sink"), (int, float))]
    land = [{"sink": round(b["sink"], 1), "side": round(abs(b.get("side") or 0), 1), "dest": str(b.get("dest") or ""), "distance": round(b.get("d") or 0)} for b in B[-10:]]
    if B:
        s = mean([b["sink"] for b in B[-5:]])
        fact("Touches down with", "%.1f m/s" % s, "%.1f" % E["touchdownRate"] if "touchdownRate" in E else None, "green" if s < 2 else "yellow" if s < 3 else "red")
        if s >= 2.6:
            tell("yellow", "It lands hard. Coming in 3 m/s faster makes it softer; the runway must be about 50 blocks longer.", {"dVapp": 3})
        w = mean([abs(b.get("side") or 0) for b in B[-5:]])
        fact("Beside the middle of the runway", "%.1f blocks" % w, None, "green" if w < 3 else "yellow" if w < 6 else "red")
        if w >= 6:
            tell("yellow", "It lands %.0f blocks beside the middle. Check the two ends of the runway in the airport page, or make the runway wider." % w)
    P = table(F.get("lperf.txt", ""))
    if isinstance(P, dict) and P:
        to, roll, fl = [[v for v in seq(P.get(k)) if isinstance(v, (int, float))] for k in ("to", "roll", "float")]
        given = P.get("def") if isinstance(P.get("def"), dict) else {}
        if to and not given.get("to"):
            was, far = E.get("takeoffRun"), max(to[:3])
            much = bool(was) and far > 1.4 * was and far > was + 80
            fact("Takeoff needs", "%.0f blocks" % far, "%.0f" % was if was else None, "yellow" if much else "gray")
            if much:
                tell("yellow", "It rolled much further before it lifted off than I had worked out: %.0f blocks instead of %.0f. With FLEX as takeoff thrust that is normal. Otherwise look whether all engines run at full power, whether the wheels turn freely, and whether it has become heavier. The autopilot plans with the measured %.0f." % (far, was, far))
        if roll and not given.get("roll"):
            need = max(roll[:5]) + max(fl[:5] or [0])
            fact("Landing needs", "%.0f blocks" % need, "%.0f" % E["landingRun"] if "landingRun" in E else None)
            long_ = math.ceil(max(max(to[:3] or [0]), need) * 1.2 / 10) * 10
            fact("Runway that is long enough", "%d blocks" % long_, "%.0f" % E["runwayNeeded"] if "runwayNeeded" in E else None)
            if "runwayNeeded" in E and long_ > E["runwayNeeded"] * 1.2:
                tell("yellow", "It needs a longer runway than I had worked out: %d blocks instead of %.0f." % (long_, E["runwayNeeded"]))
    K = table(F.get("fms_learn.txt", ""))
    if isinstance(K, dict) and isinstance(K.get("liftN"), (int, float)):
        was = E.get("liftSeen")
        d = 100 * (K["liftN"] / was - 1) if was else None
        fact("Lift it measured", "%.0f" % K["liftN"], "%.0f" % was if was else None, "gray" if d is None else "green" if abs(d) < 12 else "yellow")
        if d is not None and abs(d) >= 12:
            tell("yellow", "Its wings carry %.0f %% %s than I had worked out. The autopilot already flies with the measured value. If you rebuilt the aircraft, read it in again and install it again." % (abs(d), "more" if d > 0 else "less"))
    if isinstance(K, dict) and isinstance(K.get("burn"), (int, float)):
        fact("Fuel used", "%.2f buckets/min" % (K["burn"] * 60 / 1000) if K["burn"] > 20 else "%.2f per second" % K["burn"])
    if "hover_log.txt" in F or "hover_log.old" in F:
        hover(F, E, fact, tell)
    if not facts:
        tell("yellow", "I found no flight in these files. " + SWITCH + " Then fly once. " + FILES)
    elif not [a for a in advice if a["light"] != "green"]:
        tell("green", "Everything is as it should be. Nothing to change.")
    advice.sort(key=lambda a: ("red", "yellow", "green").index(a["light"]))
    return {"facts": facts, "advice": advice, "track": track, "landings": land, "line": line, "files": sorted(k for k in F if k in WANT)}

