"""Tests of the analyzer: a small aircraft made here from blocks, turned to all four sides, whole and with parts missing. Run: python -m unittest tests.test_analyze"""
import copy
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from ppimport import analyze as an, analyze_aero as aero, analyze_blockdata as bd, analyze_engines as eng, analyze_geo as geo, analyze_parts as parts      # noqa: E402

TURN = {"north": 0, "east": 1, "south": 2, "west": 3}
RING = ["north", "east", "south", "west"]


def plane(fwd="north", assembled=False, leave=(), change=None, extra=()):
    """Nose to the north: body z 0..24 at x 0, wings, tail, 2 engines, 3 wheels, 5 flaps; then turned."""
    B, BE = {}, {}

    def put(p, name, be=None, **props):
        B[p] = (name, props)
        if be is not None:
            BE[p] = be
    for z in range(0, 25):
        put((0, 5, z), "minecraft:oak_planks")
        put((0, 6, z), "minecraft:oak_planks")
    for x in list(range(-9, 0)) + list(range(1, 10)):
        for z in range(9, 15):
            put((x, 5, z), "createpropulsion:wing", facing="up")
    put((-10, 5, 14), "minecraft:oak_planks")
    put((10, 5, 14), "minecraft:oak_planks")
    flap = lambda p, f, lim=20: put(p, "compactflap:analog_compact_flap_bearing", {"ScrollValue": lim, "Speed": 64.0}, facing=f, axis_along_first="false")      # noqa: E731
    sail = lambda p, ax: put(p, "simulated:white_symmetric_sail", axis=ax)      # noqa: E731
    for s, f in ((-1, "west"), (1, "east")):
        if "ailerons" not in leave:
            flap((11 * s, 5, 14), f)
            for x in (12, 13):
                sail((x * s, 5, 14), "y")
                sail((x * s, 5, 15), "y")
        if "elevators" not in leave:
            flap((1 * s, 5, 23), f)
            for x in range(2, 7):
                for z in (23, 24, 25):
                    sail((x * s, 5, z), "y")
        if "engines" not in leave:
            put((5 * s, 4, 14), "createpropulsion:thruster", facing="north")
            put((5 * s, 4, 13), "minecraft:oak_planks")
        if "landing" in extra:
            flap((4 * s, 5, 14), f, 25)
            for x in (5, 6, 7):
                sail((x * s, 5, 14), "y")
                sail((x * s, 5, 15), "y")
    if "rudder" not in leave:
        flap((0, 7, 23), "up")
        for y in range(8, 12):
            for z in (23, 24, 25):
                sail((0, y, z), "x")
    tire = {"CurrentStack": {"id": "offroad:tire", "count": 1}, "ScrollValue": 10}
    if "wheels" not in leave:
        put((-3, 4, 15), "offroad:wheel_mount", dict(tire), facing="west")
        put((3, 4, 15), "offroad:wheel_mount", dict(tire), facing="east")
        put((0, 4, 2), "offroad:wheel_mount", dict(tire), facing="east")
    if "computer" not in leave:
        put((0, 7, 3), "computercraft:computer_advanced", facing="south", state="on")
        if "routers" not in leave:
            put((1, 7, 3), "ccrelativerouting:peripheral_router", facing="north")
            put((-1, 7, 3), "ccrelativerouting:redstone_router", facing="north")
        put((0, 7, 4), "simulated:throttle_lever", facing="south", face="floor")
    if "fuel" not in leave:
        put((0, 7, 12), "create:fluid_tank", {"TankContent": {"Fluid": {"id": "minecraft:lava", "amount": 8000}}})
    if change:
        change(B, BE)
    n = TURN[fwd]

    def tp(p):
        for _ in range(n):
            p = (-p[2], p[1], p[0])
        return p

    def tq(q):
        q = dict(q)
        if q.get("facing") in RING:
            q["facing"] = RING[(RING.index(q["facing"]) + n) % 4]
        if n % 2 and q.get("axis") in ("x", "z"):
            q["axis"] = "z" if q["axis"] == "x" else "x"
        return q
    B = {tp(p): (a, tq(q)) for p, (a, q) in B.items()}
    BE = {tp(p): v for p, v in BE.items()}
    moving = []
    if assembled:
        tmp = geo.Body(model(B, BE, []))
        for p, (a, q) in list(B.items()):
            if "flap_bearing" in a:
                c = tmp.pick_up(p, q["facing"])
                moving.append((p, q["facing"], c))
        for _, _, c in moving:
            for p in c:
                B.pop(p, None)
    return model(B, BE, moving)


def model(B, BE, moving):
    def pack(cells):
        pal, blocks = [], []
        for p, (a, q) in cells.items():
            e = {"name": a, "props": q}
            if e not in pal:
                pal.append(e)
            blocks.append([*p, pal.index(e)])
        return {"palette": pal, "blocks": blocks}
    m = {"format": 1, "source": {"kind": "sublevel", "path": "", "id": "t", "name": "Test plane"}, "be": {"%d,%d,%d" % p: v for p, v in BE.items()}, "saved": {}, "warnings": [], "notes": []}
    m.update(pack(B))
    m["moving"] = [dict(pack(c), id=str(i), type="create:stationary_contraption", anchor=list(p), pos=list(p), axis=None, angle=0.0, be={}, facing=f) for i, (p, f, c) in enumerate(moving)]
    return m


def run(m):
    return an.analyze(m, {"thruster.baseThrust": 1600.0})      # the strength is a setting of the game


def levels(A, text):
    return [f["level"] for f in A["findings"] if text in f["text"]]


class Whole(unittest.TestCase):
    def test_all_four_sides(self):
        ref = None
        for d in RING:
            for assembled in (False, True):
                A = run(plane(d, assembled))
                self.assertNotIn("trace", A)
                json.dumps(A)
                self.assertEqual(A["forward"], d)
                P = A["profile"]
                self.assertEqual(P["frameK"], {"west": 0, "south": 1, "east": 2, "north": 3}[d])
                v = (A["mass"], P["engines"], P["mainWheels"], P["steerWheels"], P["surfaces"]["pitch"], P["gearOffset"], P["elEff"], P["ailEff"], P["halfSpan"], P["throttleLever"])
                ref = ref or v
                for a, b in zip(v[:4] + v[5:], ref[:4] + ref[5:]):
                    self.assertEqual(a, b, d)      # seen by the router nothing changes when the aircraft is turned
                self.assertEqual(len(P["surfaces"]["roll"]), 2)
                self.assertEqual(len(P["surfaces"]["yaw"]), 1)
                self.assertFalse([f for f in A["findings"] if f["level"] == "error"], A["findings"])

    def test_landing_flaps(self):
        """Close to the balance point on both wings: landing flaps. "pos" lowers the rear edge: the opposite of what setup.lua takes for up (liftSides)"""
        over = {"west": "up", "south": "up", "north": "down", "east": "down"}
        for d in RING:
            for put in (False, True):
                A = run(plane(d, put, extra=("landing",), leave=("engines",)))
                F = geo.DIR[d]
                L = [s for s in A["surfaces"] if s["group"] == ["flap"]]
                self.assertEqual(len(L), 2, (d, put, [(s["pos"], s["group"]) for s in A["surfaces"]]))
                self.assertEqual(len([s for s in A["surfaces"] if s["group"] == ["roll"]]), 2)
                for s in L:
                    out = geo.NAME[tuple(int(c) for c in geo.DIR[s["facing"]])]
                    a, b = geo.CCW[out], over[geo.CCW[out]]
                    if (-F[0] if abs(geo.DIR[out][2]) > 0.5 else F[2]) < 0:
                        a, b = geo.OPP[a], geo.OPP[b]
                    self.assertIn(geo.OPP[s["sides"]["flap"]], (a, b), (d, s["pos"]))
                if "surfaces" in A["profile"]:
                    self.assertEqual(len(A["profile"]["surfaces"]["flap"]), 2)
                self.assertTrue(levels(A, "landing flaps"))
                self.assertFalse(levels(A, "ordinary sails"))

    def test_landing_flaps_of_ordinary_sails(self):
        def change(B, BE):
            for s in (1, -1):
                for x in (5, 6, 7):
                    for z in (14, 15):
                        B[x * s, 5, z] = ("create:white_sail", {"facing": "up"})
        A = run(plane(extra=("landing",), leave=("engines",), change=change))
        self.assertEqual(len([s for s in A["surfaces"] if s["group"] == ["flap"]]), 2)
        self.assertEqual(levels(A, "ordinary sails"), ["info"])

    def test_sides_fit_setup_lua(self):
        """The side that lifts the rear edge must be one of the two that setup.lua tries first (liftSides)"""
        over = {"west": "up", "south": "up", "north": "down", "east": "down"}
        for d in RING:
            A = run(plane(d))
            F = geo.DIR[d]
            R = geo.right_of(F)
            for s in A["surfaces"]:
                out = geo.NAME[tuple(int(c) for c in geo.DIR[s["facing"]])]
                if s["hinge"] == "upright":      # to the right: south or west, setup.lua "s.plus"
                    self.assertIn(s["sides"]["yaw"], ("south", "west") if F[0] - F[2] else (), d)
                    continue
                self.assertIn(out, (geo.NAME[R], geo.OPP[geo.NAME[R]]))
                a, b = geo.CCW[out], over[geo.CCW[out]]
                up = -F[0] if abs(geo.DIR[out][2]) > 0.5 else F[2]
                if up < 0:
                    a, b = geo.OPP[a], geo.OPP[b]
                side = s["sides"].get("pitch") or (s["sides"]["roll"] if s["r"] > 0 else geo.OPP[s["sides"]["roll"]])
                self.assertIn(side, (a, b), (d, s["pos"]))

    def test_numbers(self):
        A = run(plane())
        self.assertEqual(len(A["engines"]), 2)
        self.assertAlmostEqual(A["thrust"], 2 * 1600 * 0.75, 0)
        self.assertEqual(sum(w["count"] for w in A["wings"] if w["facing"] == "up"), 108)
        self.assertAlmostEqual(A["aero"]["liftA"], 108 * 0.475, 5)
        self.assertGreater(A["aero"]["elMa"], 0)
        self.assertAlmostEqual(sum(w["load"] for w in A["wheels"]), 1, 1)
        self.assertLess(abs(A["com"][0] - 0.5), 0.05)


class Missing(unittest.TestCase):
    def test_parts_missing(self):
        for part, text, level in (("computer", "no computer", "error"), ("routers", "no peripheral router", "error"), ("engines", "no engine", "error"), ("wheels", "no wheels", "error"),
                                  ("ailerons", "Nothing rolls", None), ("rudder", "Nothing turns", "warn"), ("fuel", "No fuel", "error")):
            A = run(plane(leave=(part,)))
            self.assertNotIn("trace", A, part)
            json.dumps(A)
            if level:
                self.assertIn(level, levels(A, text), part)
            self.assertTrue(all(set(f) == {"level", "text", "fix"} for f in A["findings"]))
        A = run(plane(leave=("routers",)))
        self.assertNotIn("engines", A["profile"])
        self.assertIn("engines", [u["key"] for u in A["unknown"]])

    def test_no_flaps_at_all(self):
        A = run(plane(leave=("ailerons", "elevators", "rudder")))
        self.assertEqual(levels(A, "Nothing moves the nose"), ["error"])

    def test_falls_on_its_tail(self):
        def far(B, BE):
            for p in [p for p, (a, _) in B.items() if a == "offroad:wheel_mount" and p[2] == 15]:
                B[p[0], 4, 6], BE[p[0], 4, 6] = B.pop(p), BE.pop(p)
        self.assertEqual(levels(run(plane(change=far)), "It falls on its tail"), ["error"])

    def test_routers_differ(self):
        def turn(B, BE):
            B[-1, 7, 3] = ("ccrelativerouting:redstone_router", {"facing": "east"})
        self.assertEqual(levels(run(plane(change=turn)), "look different ways"), ["error"])

    def test_too_heavy(self):
        def lead(B, BE):
            for z in range(8, 16):
                for y in range(7, 27):
                    for x in (-1, 0, 1):
                        B.setdefault((x, y, z), ("minecraft:iron_block", {}))
        A = run(plane(change=lead))
        self.assertIn("error", levels(A, "Too little wing"))
        self.assertIn("error", levels(A, "too weak"))

    def test_no_power_for_the_flaps(self):
        def stop(B, BE):
            for v in BE.values():
                if "Speed" in v:
                    v["Speed"] = 0.0
        self.assertEqual(levels(run(plane(change=stop)), "no turning power"), ["error"])

    def test_exhaust_blocked(self):
        def wall(B, BE):
            B[5, 4, 18] = ("minecraft:oak_planks", {})
        A = run(plane(change=wall))
        self.assertIn("warn", levels(A, "is blocked after 3"))

        def lever(B, BE):
            B[5, 4, 16] = ("minecraft:lever", {"face": "wall", "facing": "north"})
        self.assertEqual(levels(run(plane(change=lever)), "is blocked"), [])

    def test_rubbish(self):
        for m in ({}, {"palette": [], "blocks": []}, {"palette": [{"name": "a:b"}], "blocks": [[0, 0, 0, 0]]}, {"palette": [{"name": "minecraft:short_grass", "props": None}], "blocks": [[0, 0, 0, 0]]},
                  {"palette": [{"name": "compactflap:compact_flap_bearing", "props": {"facing": "up"}}], "blocks": [[0, 0, 0, 0], [5, 0, 0, 7]], "be": {"0,0,0": {"ScrollValue": "x", "Speed": None}, "z": 3}, "moving": [{"anchor": None}]}):
            A = an.analyze(copy.deepcopy(m))
            json.dumps(A)
            self.assertTrue(A["findings"])


class Parts(unittest.TestCase):
    def test_glue_and_slime(self):
        w = ("minecraft:oak_planks", {})
        cells = {(0, 0, 0): ("compactflap:analog_compact_flap_bearing", {"facing": "up"}), (0, 1, 0): w, (1, 1, 0): w, (2, 1, 0): w, (0, 2, 0): ("minecraft:slime_block", {}), (0, 3, 0): w}
        m = model(cells, {}, [])
        self.assertEqual(set(geo.Body(m).pick_up((0, 0, 0), "up")), {(0, 1, 0), (0, 2, 0), (0, 3, 0)})
        m["glue"] = [[0, 1, 0, 2, 2, 1]]
        self.assertEqual(set(geo.Body(m).pick_up((0, 0, 0), "up")), {(0, 1, 0), (1, 1, 0), (0, 2, 0), (0, 3, 0)})

    def test_sails_stop_at_the_hull(self):
        s = ("create:white_sail", {"facing": "up"})
        cells = {(0, 0, 0): ("compactflap:analog_compact_flap_bearing", {"facing": "east"}), (1, 0, 0): s, (2, 0, 0): s, (2, 0, 1): s, (1, 1, 0): s, (3, 0, 0): ("minecraft:stone", {})}
        self.assertEqual(set(geo.Body(model(cells, {}, [])).pick_up((0, 0, 0), "east")), {(1, 0, 0), (2, 0, 0), (2, 0, 1)})

    def test_wired_modem(self):
        def wire(B, BE):
            del B[1, 7, 3]
            B[0, 8, 3] = ("computercraft:wired_modem_full", {"modem": "false", "peripheral": "true"})
            B[1, 8, 3] = ("ccrelativerouting:peripheral_router", {"facing": "north"})
        self.assertIn("engines", run(plane(change=wire))["profile"])

    def test_modem_switched_off(self):
        """A modem nobody has clicked joins nothing: said at the modem, not as if there were none"""
        def wire(B, BE):
            del B[1, 7, 3]
            B[0, 8, 3] = ("computercraft:wired_modem_full", {"modem": "false", "peripheral": "false"})
            B[1, 8, 3] = ("ccrelativerouting:peripheral_router", {"facing": "north"})
        A = run(plane(change=wire))
        f = [f for f in A["findings"] if "is not connected" in f["text"]]
        self.assertEqual([x["level"] for x in f], ["error"])
        self.assertIn("switched off", json.dumps(f))

    def test_lever_away_from_the_computer(self):
        """It is read through the peripheral router then"""
        def away(B, BE):
            del B[0, 7, 4]
            B[1, 8, 3] = ("simulated:throttle_lever", {"facing": "south", "face": "floor"})
        A = run(plane(change=away))
        self.assertEqual([abs(v) for v in A["profile"]["throttleLever"]], [0, 1, 0])
        self.assertFalse(levels(A, "throttle lever"))

    def test_lever_over_a_wheel(self):
        """Its redstone goes through a full block and brakes the wheel under it; glass lets nothing through"""
        for block, want in (("computercraft:speaker", ["error"]), ("minecraft:white_stained_glass", []), ("copycats:copycat_byte", [])):
            for face, way in (("floor", (0, 1, 0)), ("ceiling", (0, -1, 0))):
                def over(B, BE):
                    w = (3, 4, 15); k = way[1]
                    B[w[0], w[1] + k, w[2]] = (block, {"facing": "south"})
                    B[w[0], w[1] + 2 * k, w[2]] = ("simulated:throttle_lever", {"facing": "south", "face": face})
                self.assertEqual(levels(run(plane(change=over)), "brakes the wheel"), want, (block, face))

    def test_monitor_beside_cable_or_router(self):
        """A screen touches the computer, hangs on a cable, or only the peripheral router reaches it"""
        def far(B, BE):
            for x in (0, 1, 2):
                B[x, 12, 3] = ("computercraft:monitor_advanced", {"facing": "south", "orientation": "north"})
        A = run(plane(change=far))
        self.assertEqual([m["farOnly"] for m in A["monitors"]], [True])
        self.assertEqual(len(A["profile"]["monitors"]), 1)

        def cable(B, BE):
            far(B, BE)
            n = 0
            for y in range(8, 12):
                if (0, y, 3) not in B:
                    B[0, y, 3] = ("computercraft:wired_modem_full", {"modem": "false", "peripheral": "true"})
                    n += 1
            self.assertEqual(n, 4)
        A = run(plane(change=cable))
        self.assertEqual([m["farOnly"] for m in A["monitors"]], [False])
        self.assertNotIn("monitors", A["profile"])

    def test_cube_of_thrusters(self):
        for w, f in ((2, 1.25), (3, 1.5)):
            cells = {(x, y, z): ("createpropulsion:thruster", {"facing": "south"}) for x in range(w) for y in range(w) for z in range(w)}
            E, _, _ = eng.engines(geo.Body(model(cells, {}, [])), eng.Rules({"thruster.baseThrust": 1600.0}))
            self.assertEqual(len(E), 1)
            self.assertAlmostEqual(E[0]["full"], 1600 * w ** 3 * f * 0.75)
            self.assertEqual(E[0]["free"], 10)

    def test_config(self):
        c = eng.toml('[thruster]\n# x\n baseThrust = 1600.0\n["Fuel Configuration".fuelProperties.minecraft_lava]\n efficiency = 50\n')
        r = eng.Rules(c)
        self.assertEqual((r.base["thruster"], r.fuels["minecraft:lava"][0]), (1600.0, 50.0))

    def test_router_places(self):
        for f in RING:
            for p in ((1, 2, 3), (-4, 0, 7)):
                self.assertEqual(geo.to_rel(geo.to_world(p, f), f), p)
        self.assertEqual(geo.to_world((67, 2, -2), "west"), (-2, 2, -67))      # the elevator of the reference aircraft

    def test_stand(self):
        W = [{"f": -2.0, "u": -3.0, "radius": 1.0, "k": 4000.0}] * 2 + [{"f": 10.0, "u": -3.0, "radius": 1.0, "k": 4000.0}]
        a, b, l = aero.stand(1200.0, W)
        self.assertAlmostEqual(sum(l), 1200, 3)
        self.assertAlmostEqual(l[2], 200, 3)
        self.assertIsNone(aero.stand(1200.0, W[:2]))

    def test_weights(self):
        t = bd.Table()
        self.assertGreater(t.find("minecraft:iron_block")["mass"], 1)
        self.assertEqual(t.find("createpropulsion:wing", {"facing": "up"})["mass"] > 0, True)
        r = t.find("some_mod_nobody_has:thing")
        self.assertEqual((r["mass"], r["sure"]), (1.0, 0.5))

    def test_signs_of_the_air(self):
        # a flat tail behind the balance point: nose up angle -> nose goes down again
        E = [(-10.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.75, 0.07)]
        self.assertLess(aero.forces(E, aero.flow(50, 5))[1][0], 0)
        self.assertGreater(aero.forces(E, aero.flow(50, 5))[0][2], 0)
        self.assertEqual(parts.side_of_plus("west", False), "up")
        self.assertEqual(parts.side_of_plus("east", False), "down")
        self.assertEqual(parts.side_of_plus("up", False), "west")


if __name__ == "__main__":
    unittest.main()
