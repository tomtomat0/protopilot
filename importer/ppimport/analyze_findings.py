"""What is missing or wrong on an aircraft, in plain words, each with the numbers it rests on and what to change."""
import math
import re

from . import analyze_aero as aero
from .analyze_geo import DIR, G, OPP, add, at, lift_kind, short

ORDER = {"error": 0, "warn": 1, "info": 2}


def some(L, n=4):
    """places in words"""
    L = [at(p) for p in L]
    return "; ".join(L[:n]) + (" and %.0f more" % (len(L) - n) if len(L) > n else "")


def propellers(A, d, say):
    """A plane that is driven by propellers: how strong, and what is missing between the engine and the propeller"""
    fwd, drive = d["fwd"], d["pdrive"]
    HOW = "Put a Rotation Speed Controller into the shaft between the engine and the propeller: the engine turns the controller, a large cogwheel on top of it drives the propeller. The autopilot then sets the speed through the peripheral router; no redstone is needed."
    for t in d["ptrouble"]:
        many = "propellers" if len(t["pos"]) > 1 else "propeller"
        level = "warn" if drive else "error"
        P = "The %s at %s" % (many, some(t["pos"]))
        if t["why"] == "sails":
            say(level, "%s %s no sails, so %s nothing." % (P, *(("have", "they push") if len(t["pos"]) > 1 else ("has", "it pushes"))), "Build sails around it and glue them together.")
        elif t["why"] == "mixed":
            say(level, "%s and another one that does not push ahead hang on the same speed controller (%s): the autopilot cannot set the one without the other." % (P, at(t["at"])), "Give the propellers that drive the aircraft a speed controller of their own.")
        elif t["why"] == "clutch":
            say(level, "%s can only be switched on and off (%s at %s). The autopilot has to set the speed in fine steps to hold a glidepath." % (P, short(d["body"].cells[tuple(t["at"])][0]).replace("_", " "), at(t["at"])), HOW)
        elif t["why"] == "transmission":
            say(level, "%s get%s the speed from an analog transmission at %s, which follows a redstone signal. The autopilot does not use that for a plane: it sets a speed controller." % (P, "" if len(t["pos"]) > 1 else "s", at(t["at"])), HOW)
        elif t["why"] == "shaft":
            say(level, "%s always turn%s at full speed: nothing the computer can reach sets the speed." % (P, "" if len(t["pos"]) > 1 else "s"), HOW)
        else:
            say(level, "%s: I could not follow the shaft to an engine or a speed controller." % P, "Check that the shafts are joined. " + HOW)
    if not drive:
        return
    for e in drive:
        say("info", "The %s at %s sets %s: %s at %.0f rpm. They push with %.0f standing still, less the faster it flies, and nothing at %.0f m/s." % (
            e["control"], at(e["pos"]), "the propeller" if e["n"] == 1 else "%.0f propellers" % e["n"], "%.0f sails" % e["sails"] if e["big"] else "no sails", e["rpm"], e["thrust"], e["a"]))
        if e["short"]:
            say("warn", "The engines behind the control at %s have power for only %.0f rpm (they give %.0f su, full speed takes %.0f)." % (at(e["pos"]), abs(e["hi"]), *e["short"]), "Add engines, or use fewer sails. The autopilot asks for no more than that speed.")
        if e["power"] and not e["known"] and not e["short"]:
            say("info", "How much power the engines behind the control at %s have is not known here; the numbers take it that it is enough for %.0f rpm. Look with goggles that nothing is overstressed at full speed." % (at(e["pos"]), abs(e["hi"])))
        if e["between"]:
            say("info", "On the shafts of that propeller there is also: %s. Leave it without a signal in flight, or the propeller does not follow the autopilot." % "; ".join("%s at %s" % (k, at(p)) for k, p in e["between"][:4]))
        if not e["power"]:
            say("warn", "I could not see what turns the speed controller at %s; the numbers here take it that the power is enough for %.0f rpm." % (at(e["pos"]), abs(e["hi"])), "Look with goggles that the network is not overstressed at full speed.")
    say("info", "With the mod Create: Avionics the computer can read the propellers, and the autopilot names one that stops, is overstressed or comes apart within about half a second. Without that mod it notices a stopped one only by the way the aircraft slows down and swings, after one or two seconds.")
    T = sum(e["thrust"] for e in drive)
    off = sum(e["thrust"] * e["r_"][1] for e in drive) / T
    turn, rud = math.degrees(abs(off) * T / d["I"][2]), A["control"]["yaw"] * 60
    if abs(off) > 0.3 and (turn > 0.35 * rud or abs(off) > 1.5):
        say("error" if turn > rud else "warn", "The propellers push %.1f blocks %s of the middle, so the aircraft turns by itself: %.1f degrees/s each second, the rudder has %.1f at 60 m/s." % (abs(off), "right" if off > 0 else "left", turn, rud),
            "Build the propellers the same left and right of the middle.")
    if len(drive) == 1:
        say("info", "All propellers hang on one control: if that stops, the aircraft has to land." if drive[0]["n"] > 1 else "There is only one propeller: if it stops, the aircraft has to land.")


def findings(A, d):
    F, M, W, see, S = A["findings"], d["M"], d["M"] * G, d["see"], d["S"]

    def say(level, text, fix=None):
        F.append({"level": level, "text": text, "fix": fix})

    def spot(f, r, u):      # seen from the centre of mass -> a block
        D = DIR[d["fwd"]]
        R = (-D[2], 0, D[0])
        return tuple(int(math.floor(d["com"][i] + f * D[i] + r * R[i] + (u if i == 1 else 0))) for i in range(3))
    room, air, on, mains = d["room"], d["air"], d["on"], d["mains"]
    fwd = d["fwd"]
    schem = (A.get("source") or {}).get("kind") == "schematic"

    # ---- computer, routers, what the pilot uses ----
    comps = room["lists"]["comp"]
    c = tuple(room["computer"]["pos"]) if room["computer"] else None
    if not c:
        say("error", "There is no computer on the aircraft, so the autopilot has nothing to run on.", "Put an Advanced Computer anywhere on the aircraft, with a peripheral router and a redstone router (both from CC: Relative Routing) touching it or joined to it by wired modem.")
    elif not room["computer"]["advanced"]:
        say("warn", "The computer at %s is a normal one: the autopilot has no colours there and cannot be clicked." % at(c), "Replace it by an Advanced Computer (golden).")
    if c and len(comps) > 1 and not (d["PR"] and d["RR"]):
        say("info", "There are %.0f computers; the one at %s was taken." % (len(comps), at(c)))
    PR, RR = d["PR"], d["RR"]
    for have, kind, all_ in ((PR, "peripheral router", room["lists"]["pr"]), (RR, "redstone router", room["lists"]["rr"])):
        if have or not c:
            continue
        what = "reads the parts and sets the engines" if kind[0] == "p" else "moves the flaps"
        off = [q for q, near in room.get("off") or [] if any(tuple(p) in near for p in all_)]
        if all_:
            say("error", "The %s at %s is not connected to the computer at %s; the autopilot %s through it." % (kind, at(all_[0]), at(c), what), "Right-click the wired modem at %s: it is switched off (its ring must be red)." % at(off[0]) if off else "Put it on a free side of the computer, or join both with a wired modem.")
        else:
            say("error", "There is no %s. The autopilot %s through it." % (kind, what), "Put a %s (CC: Relative Routing) on a free side of the computer at %s, facing the same way as the other router." % (kind, at(c)))
    if len(room.get("reached") or []) > 1:
        say("warn", "The computer reaches %.0f peripheral routers (%s); the autopilot takes one of them, not always the same." % (len(room["reached"]), some(room["reached"])), "Leave only one connected to this computer.")
    if PR and RR and d["face"][PR] != d["face"][RR]:
        say("error", "The two routers look different ways: the peripheral router at %s looks %s, the redstone router at %s looks %s. Then the places of the flaps are wrong." % (at(PR), d["face"][PR], at(RR), d["face"][RR]),
            "Turn one of them so that both look the same way.")
    base = tuple(A["frame"]["router"])
    farp = [p["pos"] for p in A["engines"] + A["props"] if p["used"]] + [w["pos"] for w in A["wheels"]] + [s["pos"] for s in A["surfaces"] if s["usable"]]
    out = [p for p in farp if max(abs(p[i] - base[i]) for i in range(3)) > 128]
    if PR and out:
        say("error", "%.0f part(s) are more than 128 blocks from the router, which is as far as it reaches: %s." % (len(out), some(out)), "Put the computer and its routers closer to them, or raise maxRange and peripheralMaxRange in config/ccrelativerouting-common.toml.")
    if c and not room["lists"]["keys"]:
        say("info", "There is no linked typewriter: the autopilot can fly, but nobody can steer by hand through it.", "Put a Linked Typewriter (Create: Simulated) near the computer if you want to fly by hand.")
    # The lever gives off as much redstone as it is pushed, also through the block it stands on, and a wheel brakes on redstone: with full thrust a real jet
    # got no faster than 44 m/s (nose wheel under the block under the lever, 2026-12-26). Glass, slabs and the like pass nothing on.
    cells = d["body"].cells
    for q in room["lists"]["lever"]:
        pr = cells[tuple(q)][1] or {}
        under = add(q, DIR["down" if pr.get("face", "floor") == "floor" else "up" if pr.get("face") == "ceiling" else OPP.get(pr.get("facing"), "down")])
        solid = under in cells and not re.search(r"glass|slab|stairs|leaves|copycat|glowstone|sea_lantern|fence|wall$|pane|door|carpet|layer|panel|step", short(cells[under][0]))
        for w in A["wheels"]:
            w = tuple(w["pos"]); by = sum(abs(w[i] - q[i]) for i in range(3)) == 1
            if by or solid and w != under and sum(abs(w[i] - under[i]) for i in range(3)) == 1:
                say("error", "The throttle lever at %s brakes the wheel at %s: %s. The more thrust, the harder it brakes, and it does not get fast enough to fly." % (at(q), at(w), "they touch, and the lever gives off redstone" if by else "its redstone goes through the block at %s" % at(under)),
                    "Put the lever somewhere else, or glass under it." if not by else "Put the lever somewhere else.")
    if c and room["lists"]["lever"] and not room.get("lever") and not PR:
        say("info", "The throttle lever at %s does not touch the computer, so it is not used." % at(room["lists"]["lever"][0]), "Move it onto a side of the computer at %s." % at(c))

    # ---- engines ----
    drive, E, T = d["drive"], d["E"], d["T"]
    other = A["otherDrive"]
    if not drive and (d["pdrive"] or d["ptrouble"]):
        propellers(A, d, say)
        other = [o for o in other if "propeller" not in o["block"] or "engine_propeller" in o["block"]]
        if other:
            say("info", "There are also %s (%s) that the autopilot does not control." % (" and ".join(sorted({o["kind"] for o in other})), some([o["pos"] for o in other])))
    elif not drive:
        if other:
            k = sorted({o["kind"] for o in other})
            say("error", "It is driven by %s (%s). None of them pushes the aircraft ahead (%s) in a way the autopilot can use, so it cannot fly this aircraft as it is." % (" and ".join(k), some([o["pos"] for o in other]), fwd),
                "Add thrusters from Create: Propulsion that face %s (the nose), or propellers along that direction with a Rotation Speed Controller, the same strength left and right." % fwd)
        elif E:
            say("error", "None of the %.0f engine(s) pushes the aircraft ahead (%s); they push: %s." % (len(E), fwd, ", ".join(sorted({e["way"] for e in E}))), "Turn the thrusters so that they face the nose.")
        else:
            say("error", "There is no engine the autopilot can use.", "Add thrusters from Create: Propulsion that face the nose (%s), the same strength left and right." % fwd)
    wrong = [e for e in E if e["way"] not in ("ahead",)]
    if drive and wrong:
        back = sum(e["full"] for e in wrong if e["way"] == "back")
        big = back > 0.5 * T
        say("warn" if big else "info", "%.0f engine(s) do not push ahead (%s): %s. The autopilot leaves them alone." % (len(wrong), ", ".join(sorted({e["way"] for e in wrong})), some([e["blocks"][0] for e in wrong])),
            "If they are meant to drive the aircraft, turn them to face %s." % fwd if big else None)
        touch = [e for e in wrong if any(sum(abs(a - b) for a, b in zip(p, q)) == 1 for p in e["blocks"] for x, _ in drive for q in x["blocks"])]
        if touch:
            say("info", "The engine(s) at %s touch the main engines. The setup in the game counts thrusters that touch as one engine and speaks to the one with the most fuel: keep these empty." % some([e["blocks"][0] for e in touch]))
    if other and drive:
        say("info", "There are also %s (%s) that the autopilot does not control." % (" and ".join(sorted({o["kind"] for o in other})), some([o["pos"] for o in other])))
    for e, _ in drive:
        if e["free"] < e["scan"]:
            f = OPP[fwd]
            say("error" if e["free"] == 0 else "warn", "The exhaust of the engine at %s is blocked after %.0f block(s): it gives only %.0f %% of its power (%.0f of %.0f kN)." % (at(e["blocks"][0]), e["free"], 100 * e["free"] / e["scan"], e["thrust"], e["full"]),
                "Keep %.0f blocks free behind it (to the %s)." % (e["scan"], f))
    if drive and T > 0:
        mom = sum(e["thrust"] * e["r_"][1] for e, _ in drive)
        off = mom / T
        rud = A["control"]["yaw"] * 60
        turn = math.degrees(abs(mom) / d["I"][2])
        if abs(off) > 0.3 and (turn > 0.35 * rud or abs(off) > 1.5):
            say("error" if turn > rud else "warn", "The engines push %.1f blocks %s of the middle, so the aircraft turns by itself: %.1f degrees/s each second, the rudder has %.1f at 60 m/s." % (abs(off), "right" if off > 0 else "left", turn, rud),
                "Build the engines the same left and right of the middle.")
        if len(drive) == 1:
            say("info", "There is only one engine: if it stops, the aircraft has to land.")
    guess = [e for e, _ in drive if e.get("guess")]
    if guess:
        say("info", "The strength of the creative engine(s) at %s is set on the block; it was counted with the normal value." % some([e["blocks"][0] for e in guess]))

    # ---- fuel ----
    thirsty = [e for e, _ in drive if e["kind"] in ("thruster", "liquid_vector_thruster", "vector_thruster")]
    if thirsty:
        if not d["fuel"]:
            say("warn" if schem else "error", "No fuel was found in the tanks%s. The thrust was counted with lava." % (" (a schematic may simply not carry it)" if schem else ""), "Fill the tanks with lava, turpentine or another thruster fuel before the first flight.")
        else:
            m = A["fuelMinutes"]
            name = max(d["fuel"], key=d["fuel"].get)
            if m is not None:
                say("warn" if m < 5 else "info", "Fuel: %.0f buckets of %s on board, enough for %s minutes at full power." % (sum(d["fuel"].values()) / 1000, short(name).replace("_", " "), ("%.0f" % m) if m >= 2 else "%.1f" % m), "Add tanks: a flight between two airports takes 5 to 15 minutes." if m < 5 else None)
    if any(e["kind"] == "ion_thruster" for e, _ in drive):
        say("info", "Ion engines run on electricity (40 FE a tick for each block); whether the wires bring enough cannot be seen here.")

    # ---- lift ----
    open_ = A.get("liftOpen")
    if A.get("liftUnknown"):
        n = sum(u["count"] for u in A["liftUnknown"])
        say("warn" if open_ else "info", "Lift not known: %s. %s block(s) look like wings, but how much they carry could not be read, so they are not counted in the numbers here (on a flap they count as usual sails)." % (
            ", ".join("%d %s (%s)" % (u["count"], u["block"], u["why"]) for u in A["liftUnknown"][:5]), n),
            "Nothing to do: the autopilot measures the lift on its first flight. Choose a long runway for it. If the mod is in your mods folder, open the build from inside the game's folder, then its numbers can be read." if open_ else None)
    lb, st = air["liftA"], A["stand"]
    strike = st["tailStrike"]
    reach = 8.0 if strike is None else max(min(st["tailStrikeLight"] - 0.5, 8.0), 0.0)
    if d["tail"] and d["stand"]:
        reach = max(d["pitch"], reach, 1)
    lifted = A["aero"]["liftA"] + A["aero"]["liftB"] * math.sin(math.radians(reach))
    flo = {}
    for p, (n, pr) in d["body"].all.items():
        if "envelope" in n or "levitite" in n or "end_stone" in n and "aeronautics" in n:
            flo[short(n)] = flo.get(short(n), 0) + 1
    if flo:
        say("error", "It has %.0f block(s) that lift it without flying (balloon or levitation: %s). They were not counted, so weight, balance and speeds here are not right for this aircraft." % (sum(flo.values()), ", ".join(sorted(flo)[:3])),
            "The autopilot is made for aircraft that fly on wings and take off from a runway.")
    V = None
    down = sum(w["count"] for w in A["wings"] if w["facing"] == "down" and w["lift"] > 0)
    if down:
        say("warn", "%.0f wing block(s) face down and push the aircraft towards the ground: %s." % (down, some([w["blocks"][0] for w in A["wings"] if w["facing"] == "down" and w["lift"] > 0])), "Turn them so that they face up.")
    if flo:
        pass
    elif lifted <= 1e-6 or air["liftB"] < 1:
        say("warn" if open_ else "error", "It has no wings that lift%s: %.0f sail or wing blocks were found that could." % (", as far as is known" if open_ else "", sum(w["count"] for w in A["wings"] if w["facing"] in ("up", "down") and (w["lift"] or w["across"]))),
            None if down > 0.5 * W / 0.97 / 60 / 0.58 else "Add wings: Create sails or Create: Propulsion wing blocks lying flat, facing up. For this weight (%.0f) about %.0f of them for a take-off at 60 m/s." % (M, W / 0.97 / 60 / 0.58))      # (turning them is enough)
    else:
        V = aero.speed(W, air["liftA"], air["liftB"], reach)
        A["aero"]["liftoffSpeed"], A["aero"]["liftoffAngle"] = round(V, 1), round(reach, 1)
        need = W / 0.97 / 60 / 0.58
        have = lifted / 0.58
        if V > 130:
            say("warn" if open_ else "error", "Too little wing for the weight" + (" (without the blocks whose lift is not known)" if open_ else "") + ": it weighs %.0f and would lift off only at %.0f m/s (%.0f degrees nose up)." % (M, V, reach), "Add about %.0f more wing or sail blocks facing up, or build lighter." % max(need - have, 1))
        elif V > 95:
            say("warn", "It is heavy for its wings (%.0f for %.0f blocks' worth of wing): it lifts off at about %.0f m/s and needs a long runway." % (M, have, V), "About %.0f more wing blocks would bring that down to 60 m/s." % max(need - have, 1))
        else:
            say("info", "Weight %.0f, wings worth %.0f blocks: it lifts off at about %.0f m/s." % (M, have, V))
        # power
        if drive and T > 0:
            hold = M * (aero.UDRAG + d["drag"]) * V + 0.97 * air["drag"] * V
            A["aero"]["thrustNeeded"], a = round(hold, 1), T / M
            main = sum(w["drag"] for w in A["wheels"] if w.get("main")) / M      # nose up: only the main wheels brake, their dampers push it up, and the wings carry (measured on a real aircraft)
            up, top = math.sin(math.radians(reach)), T / (M * (aero.UDRAG + main) + 0.97 * air["drag"])
            hop = not d["tail"] and not d["pdrive"] and main > 0 and (0.97 * (air["liftA"] + air["liftB"] * up) + M * main / 0.15 * up) * top + T * up > 1.1 * W and T / (M * aero.UDRAG + 0.97 * air["drag"]) > 1.15 * V
            if T < 1.3 * hold and hop:
                say("warn", "The engines have little to spare: rolling with the nose down it gets no faster than about %.0f m/s. The autopilot raises the nose early, so that the wings carry and the wheels brake less, and flies off like that. The take-off gets long." % (T / (hold / V)),
                    "Use a long runway for the first flight. A third more thrust would make the take-offs much shorter.")
            elif T < hold:
                say("error", "The engines are too weak: they push with %.0f kN, but at the lift-off speed of %.0f m/s the wheels and the air already hold back %.0f kN." % (T, V, hold),
                    "It needs about %.1f times the thrust, more wing, %sor less weight." % (1.3 * hold / max(T, 1.0), "softer wheels (their suspension strength also brakes) " if d["drag"] > 0.25 else ""))
            elif T < 1.3 * hold:
                say("warn", "The engines have little to spare: %.0f kN, and %.0f kN are needed just to roll at the lift-off speed (%.0f m/s). The take-off gets long." % (T, hold, V), "A third more thrust would help.")
            else:
                say("info", "Engines: %.0f kN, %.1f times what it takes to roll at the lift-off speed; it gains %.0f m/s each second at the start." % (T, T / max(hold, 1e-9), a))
    # balance of the lift
    n = air.get("neutral")
    if n is not None and air["liftB"] >= 1 and not flo:
        ahead = -n      # the point where more lift appears lies that far behind the centre of mass
        half = A["size"]["nose"] + A["size"]["tail"]
        if ahead < 0:
            say("error" if ahead < -0.03 * half else "warn", "The balance point is %.1f blocks behind the point where the wings carry: the nose wants to swing up by itself, faster and faster. The autopilot can hold that only for a while." % -ahead,
                "Move weight forward (engines, fuel, cargo) or add tail surfaces at the back.")
        elif ahead > 0.25 * half:
            say("warn", "The nose is very heavy: the balance point is %.1f blocks ahead of the point where the wings carry." % ahead, "Move weight back or the wings forward.")
    lat = air["roll0"]
    if A["control"]["roll"] > 1e-6 and abs(lat) > 0.1 * A["control"]["roll"]:
        side = "right" if lat > 0 else "left"
        say("error" if abs(lat) > 0.6 * A["control"]["roll"] else "warn", "The wings lift unevenly for the balance point: it rolls to the %s by itself and that takes %.0f %% of the ailerons all the time." % (side, 100 * abs(lat) / A["control"]["roll"]),
            "Build left and right the same (wings and weight).")
    mid = [p for p in d["body"].all]
    if mid:
        rs = [see((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5))[1] for p in mid]
        c0 = (max(rs) + min(rs)) / 2
        if abs(c0) > 0.75 and abs(c0) > 0.03 * (max(rs) - min(rs)):
            say("warn", "The weight is not in the middle: the balance point is %.1f blocks %s of it." % (abs(c0), "left" if c0 > 0 else "right"), "Move something heavy to the %s side." % ("right" if c0 > 0 else "left"))

    # ---- control surfaces ----
    use = [s for s in S if s["usable"] and s["sails"]]
    for s in S:
        if s["usable"] and not s["sails"]:
            say("warn", "The flap bearing at %s %s, so it moves nothing in the air." % (at(s["pos"]), "carries %.0f block(s) but no sail or wing" % s["blocks"] if s["blocks"] else "has nothing on it"), "Put symmetric sails on its %s side." % s["facing"])
        if s["usable"] and s["blocks"] > 0.4 * len(d["body"].all):
            say("error", "The flap bearing at %s would pick up %.0f of the %.0f blocks: its flap is glued to the aircraft." % (at(s["pos"]), s["blocks"], len(d["body"].all)), "Take the glue off between the flap and the rest, and leave a gap of one block around the flap.")
        if s["usable"] and s["hinge"] == "along" and s["sails"]:
            say("warn", "The flap at %s turns about the long axis of the aircraft; it cannot steer that way." % at(s["pos"]), "Let the bearing face left or right for elevators and ailerons, up or down for a rudder.")
        if s["usable"] and s["sails"] and s["hasData"] and s["deg"] > 45:
            say("warn", "The flap at %s swings up to %.0f degrees; above 45 it brakes more than it steers." % (at(s["pos"]), s["deg"]), "Set the angle on the bearing to 15 to 25 degrees (hold the mouse wheel value on its side).")
        if s["usable"] and s["sails"] and not s["analog"]:
            say("info", "The bearing at %s only knows full left, middle and full right. The autopilot steers more smoothly with the analog one." % at(s["pos"]), "Replace it by an Analog Compact Flap Bearing.")
    dead = [s for s in use if s["hasData"] and s["speed"] is not None and abs(s["speed"]) < 0.01]
    if dead:
        say("warn" if schem else "error", "%.0f flap(s) had no turning power when this was saved (%s); without it they do not move." % (len(dead), some([s["pos"] for s in dead])), "Connect the bearings to a running engine (steam engine, motor) by shafts. The faster they turn, the quicker the flaps answer.")
    slow = [s for s in use if s["speed"] and 0.01 <= abs(s["speed"]) < 32]
    if slow:
        say("warn", "The bearing at %s turns with only %.0f rpm: its flap answers slowly." % (at(slow[0]["pos"]), abs(slow[0]["speed"])), "Give it 64 rpm or more.")
    loose = [s for s in use if not s["assembled"]]
    if loose:
        say("info", "%.0f flap(s) are not put together yet (%s). What they would pick up was worked out from sails and glue: %s blocks." % (len(loose), some([s["pos"] for s in loose]), ", ".join(str(s["blocks"]) for s in loose[:6])),
            "Give the bearings turning power and a signal once, so that they take up their flaps, and look whether anything else moves with them.")
    alien = [s for s in S if not s["usable"] and s["sails"]]
    v = min(V, 130) if V else 60.0
    names = {"pitch": ("moves the nose up and down (no elevator)", "a flap on each side of the tail, lying flat, its bearing facing left and right"), "roll": ("rolls it left and right (no ailerons)", "a flap near each wing tip, lying flat, its bearing facing left and right"),
             "yaw": ("turns the nose left and right (no rudder)", "an upright flap at the tail, its bearing facing up")}
    for ax in ("pitch", "roll", "yaw"):
        if not any(s["group"] and ax in s["group"] for s in use):
            say("error" if ax != "yaw" else "warn", "Nothing %s." % names[ax][0] + (" There are flaps on other bearings (%s), but the autopilot can only set flap bearings of the mod Compact Flap." % some([s["pos"] for s in alien]) if alien else ""),
                "Add %s: symmetric sails on an Analog Compact Flap Bearing (Compact Flap), 15 to 25 degrees." % names[ax][1])
    lf = [s for s in use if s["group"] == ["flap"]]
    if lf:
        w = max(s["deg"] for s in lf)
        say("info", "%.0f landing flaps (%s). They go down for the landing and half way for the takeoff. In the first flight the autopilot tries them and measures what they are worth." % (len(lf), some([s["pos"] for s in lf])))
        plain = sum(1 for s in lf for n, pr in s["cells"].values() if (lift_kind(n, pr) or (0,))[0])
        if plain:
            say("info", "The landing flaps have %d ordinary sails or wing blocks. Those carry as much down as symmetric ones, but nearly as much up, so lowering them makes about a third of the difference." % plain, "Use symmetric sails for landing flaps.")
        if w > 45 or w < 10:
            say("info", "The landing flaps turn by up to %.0f degrees. They work best at 20 to 30 degrees: %s." % (w, "beyond that they mostly brake" if w > 45 else "less gives little lift"), "Set 25 degrees on their bearings.")
        l, r = (sum(s["sails"] for s in lf if (s["r"] > 0) == right) for right in (False, True))
        if max(l, r) > 1.2 * max(min(l, r), 1):
            say("warn", "The landing flaps are not the same on both sides (%.0f and %.0f sails): they roll the aircraft when they go down." % (l, r), "Give both the same size and the same angle.")
    pw = A["control"]
    if use and V:
        p = 0.97 * v
        if pw["pitch"]:
            a, need = pw["pitch"] * p, 2.0
            hold = abs(air["elMa"]) * 4 / pw["pitch"]
            if a < need or hold > 0.8:
                say("error" if a < 0.5 * need or hold > 1.3 else "warn", "The elevators are weak: at %.0f m/s they turn the nose by %.1f degrees/s each second, and 4 degrees more nose need %.0f %% of them." % (v, a, 100 * hold), "Make them bigger, put them further back, or give them more angle (20 to 25 degrees).")
        if pw["roll"]:
            rate = pw["roll"] * p / max(air["pDamp"], 0.05)
            if rate < 6:
                say("error" if rate < 2 else "warn", "The ailerons are weak: fully used at %.0f m/s they roll the aircraft with %.1f degrees a second." % (v, rate), "Make them bigger, put them further out, or give them more angle (20 to 25 degrees).")
        if d["both"]:
            say("info", "The same flaps steer up/down and left/right on this aircraft.")
        for ax in ("pitch", "roll"):
            a = [s["effect"][{"pitch": 0, "roll": 1}[ax]] * (1 if s["sides"][ax] == s["plus"] else -1) for s in use if ax in (s.get("sides") or {})]
            l, r = (sum(abs(s["effect"][1]) for s in use if s["group"] and "roll" in s["group"] and (s["r"] > 0) == right) for right in (False, True))
            if ax == "roll" and a and max(l, r) > 1.5 * min(l, r):
                say("warn", "The ailerons are not the same on both sides (left %.3f, right %.3f): rolling also turns the nose." % (l, r), "Make both flaps the same size, the same distance from the middle, and give both bearings the same angle.")

    # ---- wheels ----
    empty = [w for w in d["W"] if not w["tire"] and w["hasData"]]
    if empty:
        say("error" if not on else "warn", "%.0f wheel mount(s) have no tire: %s." % (len(empty), some([w["pos"] for w in empty])), "Put a tire on them.")
    if any(w["tire"] and not w["knownTire"] for w in on):
        say("info", "The size of the tire %s is not known; it was counted as a normal one." % next(w["tire"] for w in on if w["tire"] and not w["knownTire"]))
    if not d["W"]:
        say("error", "There are no wheels. The autopilot takes off from and lands on runways.", "Add wheel mounts (Create: Offroad) with tires: two or more close behind the balance point (%s), one under the nose." % at(spot(-2, 0, 0)))
    elif on and len(on) < 3:
        say("error", "There are only %.0f wheel(s) with a tire; it needs at least 3 to stand." % len(on), "Two main wheels left and right, close behind the balance point (%s), and one under the nose." % at(spot(-2, 0, 0)))
    if on:
        fs, rs = [w["f"] for w in on], [w["r"] for w in on]
        if len(on) >= 3:
            if max(fs) <= 0.2 or min(fs) >= -0.2:
                back = max(fs) <= 0.2
                say("error", "It falls on its %s: the balance point (%s) lies %.1f blocks %s of all wheels." % ("nose" if back else "tail", at(spot(0, 0, 0)), abs(max(fs) if back else min(fs)), "ahead" if back else "behind"),
                    "Put a wheel further %s, or move weight %s." % (("to the front", "back") if back else ("back", "forward")))
            elif not d["stand"]:
                say("error", "The wheel springs cannot carry it (weight %.0f)." % M, "Raise the suspension strength of the wheels or add wheels.")
            if max(rs) < 0.2 or min(rs) > -0.2:
                say("error", "All wheels are on one side of the balance point: it tips over sideways.", "Put main wheels left and right of the middle.")
            elif min(max(rs), -min(rs)) < 0.12 * d["span"] and st["roll"] > 3:
                say("warn", "The main wheels stand close together (%.1f blocks from the middle, wings %.0f): a wing tip can touch down in a turn." % (min(max(rs), -min(rs)), d["span"]), "Put them further out.")
        if d["stand"]:
            sag = [w for w in on if w.get("load", 0) * W > 0.62 * w["k"]]
            if sag:
                say("warn", "The spring of the wheel at %s is pressed down completely: it carries %.0f %% of the weight." % (at(sag[0]["pos"]), 100 * sag[0]["load"]), "Raise the suspension strength on the wheel mount or add wheels.")
        if d["drag"] > 0.4:
            say("warn", "The wheels brake a lot: strong suspension also means more rolling drag (%.2f of the speed each second)." % d["drag"], "Set the suspension strength of the wheels lower (now %s), or use fewer." % ", ".join(sorted({"%.0f" % w["strength"] for w in on})))
        # can it lift its nose?
        if V and not d["tail"] and pw["pitch"] and d["stand"] and d["fm"] < 0:
            aft, h, k2 = -d["fm"], d["gear"], d["I"][0] / M
            Vr, x, a0 = 5.0, 5.0, max(d["pitch"], 0)
            # engines above the balance point press the nose down; that engines below it lift it is not counted (not seen in the recorded take-offs)
            high = max(math.degrees(sum(e["thrust"] * e["r_"][2] for e, _ in drive) / d["I"][0]), 0)
            while x < 1.6 * V:
                q = x * 0.97
                left = max(G - q * aero.lift(air["liftA"], air["liftB"], a0) / M, 0)
                up = (pw["pitch"] - air["elMa"] * a0 + air["trim"]) * q - high
                if up <= math.degrees(aft * left + h * min(d["drag"] * x, 5.5 * left)) / k2:
                    Vr = x + 0.5
                x += 0.5
            if Vr >= 1.6 * V:
                Vr = None
            A["aero"]["noseUpSpeed"] = Vr
            if Vr is None or Vr > 1.25 * V:
                say("error" if Vr is None else "warn", "The main wheels are %.1f blocks behind the balance point: %s, although the wings could carry it from %.0f m/s." % (aft, "the elevators cannot lift the nose at all" if Vr is None else "the elevators lift the nose only at %.0f m/s" % Vr, V),
                    "Move the main wheels forward, to 1 to 3 blocks behind the balance point (%s), or make the elevators bigger." % at(spot(0, 0, 0)))
            if aft < 0.7:
                say("warn", "The main wheels are only %.1f blocks behind the balance point: it can fall on its tail when it stands or is loaded." % aft, "Move them 1 to 2 blocks back.")
        if d["tail"]:
            say("info", "Its main wheels are ahead of the balance point and it stands on a tail wheel: it is harder to keep straight on the runway, but the autopilot can do it.")
        if strike is not None and not d["tail"]:
            p = st["tailSpot"]
            v8 = aero.speed(W, air["liftA"], air["liftB"], 8)
            if strike < 1.5 or V and v8 and V > 1.2 * v8:
                say("error" if strike < 1.5 else "warn", "The tail touches the ground when the nose is only %.1f degrees up (block %s), so it needs %s m/s to lift off instead of %s." % (strike, at(p), "%.0f" % V if V else "?", "%.0f" % v8 if v8 else "?"), "Longer legs (lower wheels) or a tail that rises to the back.")
            else:
                say("info", "The nose can come up %.0f degrees before the tail touches the ground (block %s)." % (strike, at(p)))
        if 0 < st["roll"] < 6 and st["tipSpot"]:
            say("warn", "A wing tip touches the ground at only %.1f degrees of bank (block %s)." % (st["roll"], at(st["tipSpot"])), "Longer legs or wings that rise to the tips.")
        if A["size"]["noseH"] < 0.3:
            say("warn", "The nose is only %.1f blocks above the ground." % A["size"]["noseH"], "Lower the front wheel.")

    # ---- how good the numbers are ----
    if d["cf"] < 0.8:
        say("warn" if d["cf"] < 0.5 else "info", "It is not certain where the nose is; %s was taken (%s)." % (fwd, "sure to %.0f %%" % (100 * d["cf"])), "The setup in the game asks you and shows it.")
    if d["sure"] < 0.97:
        u = sorted(d["body"].unknown.items(), key=lambda kv: -kv[1])
        say("info", "The weight of some blocks is not known for certain (%.0f %% of the weight is)%s." % (100 * d["sure"], ": " + ", ".join("%.0f %s" % (n, short(k)) for k, n in u[:3]) if u else ""), "Rebuild the weight table from your mods folder: python -m ppimport.analyze_blockdata \"<mods folder>\"" if u else None)
    if not d["where"] and drive:
        say("info", "The game's thruster settings were not found; the thrust is counted with the mod's normal values.")
    if open_:      # every speed and the point where the wings carry hang on the lift: nothing is said about them then, and no advice given (more wing, move weight ...)
        F[:] = [f for f in F if not any(w in f["text"] for w in ("It has no wings that lift", "Too little wing for", "It is heavy for its wings", "wings worth", "The wings lift unevenly",
                "The balance point is", "The nose is very heavy", "The engines are too weak", "The engines have little to spare", "what it takes to roll", "although the wings could carry it", "m/s to lift off instead of"))]
    F.sort(key=lambda f: ORDER[f["level"]])
