"""Tests of the tuner (ppimport/tune*.py).   python3 -m unittest importer/tests/test_tune.py   (from the project folder)

The flights need Lua 5.4 and the autopilot's files; without them those tests are skipped. The reference aircraft is described here by its
shape only (where the sails, flaps, wheels and engines are), not by its blocks."""
import copy, json, math, os, sys, time, unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from ppimport import tune, tune_advice as adv, tune_aero as ta, tune_model as tm, tune_sim as ts      # noqa: E402

WING, SYM = "create:white_sail", "simulated:white_symmetric_sail"


def small(mass=300.0, wings=(13, 6), elevator=(6, 3), wheel=2, thrust=9000.0, inertia=(14000.0, 26000.0, 13000.0)):
    """The analysis of a small aircraft with its nose to the north (-z), balance point at 0.5, 0.5, 0.5: wings x wing[0] to each side and wing[1]
    deep, elevator and ailerons on flap bearings, one wheel at the nose, two main wheels `wheel` blocks behind the balance point."""
    N = lambda x, z, y=0: [x, y, z]      # the router stands in the balance point and looks north: it counts in world directions here
    span, deep = wings
    W = [{"block": WING, "facing": "up", "lift": 0.475, "across": 0.75, "drag": 0.0689, "blocks": [N(x, z) for x in range(-span, span + 1) for z in range(-deep // 2 + 1, deep // 2 + 1)]}] if span else []
    W.append({"block": SYM, "facing": "east", "lift": 0.0, "across": 1.75, "drag": 0.0689, "blocks": [N(0, z, y) for z in (15, 16) for y in (2, 3, 4)]})
    S = []

    def flap(pos, cells, group, side):
        S.append({"pos": pos, "rel": pos, "pr": pos, "axis": "x" if group != ["yaw"] else "y", "usable": True, "group": group, "deg": 20.0, "speed": 256.0, "sides": {group[0]: side},
                  "cells": [[*c, SYM, {"axis": "y" if group != ["yaw"] else "x"}] for c in cells]})
    if elevator:
        n, d = elevator
        for s in (1, -1):
            flap(N(s, 16, 1), [N(s * (1 + i), 17 + j, 1) for i in range(1, n + 1) for j in range(d)], ["pitch"], "up" if s > 0 else "down")
    for s in (1, -1):
        flap(N(s * max(span - 4, 1), deep // 2 + 1), [N(s * (span - i), deep // 2 + 1 + j) for i in range(4) for j in range(2)], ["roll"], "up")
    flap(N(0, 18, 2), [N(0, 18 + j, 3 + i) for i in range(4) for j in range(3)], ["yaw"], "east")
    E = [{"rel": N(s * 3, 2), "f": -2.0, "r": 3.0 * s, "u": 0.0, "thrust": thrust / 2, "used": True} for s in (1, -1)]
    wh = [{"rel": N(x, z, -3), "f": -float(z), "r": float(x), "u": -3.0, "strength": 10.0, "main": z > 0, "steered": z < 0, "tire": "offroad:tire", "block": "offroad:wheel_mount"} for x, z in ((0, -10), (4, wheel), (-4, wheel))]
    prof = {"name": "TEST", "mass": mass, "engines": [e["rel"] for e in E], "mainWheels": [w["rel"] for w in wh if w["main"]], "steerWheels": [wh[0]["rel"]], "noseWheel": wh[0]["rel"], "rrOff": [0, 0, 1], "steerSign": 1,
            "gearOffset": 4.0, "parkPitch": 0.4, "wheelPark": 1.2, "wheelBrakes": False, "halfSpan": span + 0.5, "tailArm": 20, "tailSensBack": 0, "noseLen": 12, "geom": {"nose": 12, "tail": 20, "tipBack": 0},
            "distPark": {"nose": 3.0, "tail": 4.0, "wl": 3.4, "wr": 3.4}, "tailMargin": 1.2, "tipMargin": 1.0}
    for s in S:
        ax = s["group"][0]
        a = s["sides"][ax]
        prof.setdefault("surfaces", {}).setdefault(ax, []).append(dict({"1": s["rel"][0], "2": s["rel"][1], "3": s["rel"][2], "pos": a, "neg": {"up": "down", "down": "up", "east": "west"}[a]},
                                                                       **({"flap": -1 if s["pos"][0] > 0 else 1} if ax == "roll" else {})))
    return {"format": 1, "mass": mass, "com": [0.5, 0.5, 0.5], "inertia": list(inertia), "forward": "north", "frame": {"real": True}, "wings": W, "surfaces": S, "engines": E, "wheels": wh, "profile": prof,
            "size": {"span": span + 0.5, "tail": 20.0, "tailH": 4.0, "nose": 12.0, "noseH": 3.0, "tipH": 3.4}, "stand": {"tailStrike": 11.0}, "findings": []}


COLS = [11, 11, 13, 8, 7, 7, 12, 12, 11, 11, 10, 11, 10, 10, 9, 9, 9, 9, 8, 8, 7, 8, 7, 7, 5, 5, 3, 3, 2, 2, 1, 5, 4, 4, 3, 3]      # wing blocks 4, 5, 6 ... blocks out


def reference():
    """The test airliner from the analysis of 2026-12-22: how many wing blocks lie how far out, and the middle and size of its flaps. Inertia as the game says."""
    I = {"pitch": 895684.0, "yaw": 975745.0, "roll": 97381.0}
    wings = [(0.6, s * (4.0 + i), -0.83, 0, 0, 1) + ta.kind(WING) for i, n in enumerate(COLS) for s in (1, -1) for _ in range(n)]
    ail = [[(-5.0 - i % 3, s * (30.0 + i // 3), -0.83, 0, 0, 1) + ta.kind(SYM) for i in range(15)] for s in (1, -1)]
    el = [[(-34.5 + (i % 7 - 3) * 1.5, s * (4.5 + i // 7), 1.17, 0, 0, 1) + ta.kind(SYM) for i in range(49)] for s in (1, -1)]
    return I, wings, ail, el


NEED = ts.Runner().missing()


class Aero(unittest.TestCase):
    def test_blocks(self):
        self.assertEqual(ta.kind(WING)[:2], (0.475, 0.75))
        self.assertEqual(ta.kind(SYM)[:2], (0.0, 1.75))
        self.assertIsNone(ta.kind("minecraft:stone"))

    def test_force_of_one_wing(self):      # flat wing at 80: 0.475 x 80 up, nothing sideways
        F = ta.forces([(0, 0, 0, 0, 0, 1) + ta.kind(WING)], 80, 0, 0)
        self.assertAlmostEqual(F[2], 38.0, 3)
        up = ta.forces([(0, 0, 0, 0, 0, 1) + ta.kind(WING)], 80 * math.cos(0.1), 0, -80 * math.sin(0.1))
        self.assertGreater(up[2], F[2] + 5)

    def test_directions(self):      # a tail steadies the nose, wings brake the rolling, the engine side does not matter
        E = [(-20.0, r, 0, 0, 0, 1) + ta.kind(SYM) for r in (-2, 2)] + [(0.0, r, 0, 0, 0, 1) + ta.kind(WING) for r in range(-9, 10)]
        b = ta.body(E, 100, {"pitch": 3000, "roll": 2000, "yaw": 4000})
        self.assertGreater(b["Ma"], 0)
        self.assertGreater(b["pDamp"], 0.09)
        self.assertGreater(b["qDamp"], 0.09)

    def test_reference_controls(self):
        """The test airliner. Real flights (217 000 samples): full aileron gives a steady roll of 0.14 to 0.15 deg/s per m/s x pressure. The numbers built
        into fms.lua (0.0289 / 0.383) are from before the plane was rebuilt and are no measure for this."""
        I, wings, ail, el = reference()
        self.assertEqual(len(wings), 530)
        turn = (0, 1, 0)
        a = sum(abs(ta.flap(E, (-5.0, 29 * s, -0.83), turn, 20, I)[1]) for E, s in zip(ail, (1, -1)))
        p = ta.body(wings + ail[0] + ail[1], 2108.25, I)["pDamp"]
        self.assertGreater(a / p, 0.11)
        self.assertLess(a / p, 0.18)
        e = sum(abs(ta.flap(E, (-29.0, 3 * s, 1.17), turn, 20, I)[0]) for E, s in zip(el, (1, -1)))
        self.assertLess(abs(math.log(e / 0.125)), math.log(1.25))      # measured in 13 flights: 0.125


class Model(unittest.TestCase):
    def test_from_analysis(self):
        a = json.loads(json.dumps(small()))
        m = tm.from_analysis(a)
        P = m["P"]
        self.assertEqual(round(P["K0"]), 27 * 6)
        self.assertGreater(P["elEff"], 0.01)
        self.assertGreater(P["ailEff"], 0.01)
        self.assertGreater(P["Ma"], 0)
        self.assertAlmostEqual(m["mainF"], -2.0)
        self.assertEqual({"pitch", "roll", "yaw"}, {x for b in m["B"] for x in b["axes"]})
        for b in m["B"]:      # the profile says which side helps: pitch up and roll right must come out positive
            if "pitch" in b["axes"]:
                self.assertGreater(b["dq"], 0)
            if "roll" in b["axes"]:
                self.assertGreater(b["dp"], 0)

    def test_lua_text(self):
        d = {"a": 1, "b": [1.5, -2, 3], "end": "x\"y\\", "t": {1: 4, 2: 5, "pos": "up"}, "no": False}
        r = ts.unlua(ts.lua(d))
        self.assertEqual((r["a"], r["b"], r["end"], r["t"]["pos"], r["t"][1], r["no"]), (1, [1.5, -2, 3], "x\"y\\", "up", 4, False))

    def test_air(self):
        m = tm.from_analysis(small())
        self.assertAlmostEqual(tm.pressure(m, 63), 1.0)
        self.assertEqual(tm.pressure(m, 400), 0.0)
        low = tune.ceiling(m)
        tm.set_air(m, {"base": 1.0, "gravity": 11.0, "points": [{"altitude": 63, "value": 1.0, "slope": -0.0012}, {"altitude": 1000, "value": 0.33, "slope": -0.0004}]})
        self.assertGreater(tune.ceiling(m), low + 100)

    def test_files_are_safe(self):
        """Nothing that says "already flown", "already measured" or which way round the controls are"""
        f = tune.start_files(tm.from_analysis(small()), final=True)
        self.assertEqual({"/aircraft.txt", "/frame.txt", "/fms_learn.txt", "/thrust.txt"}, set(f))
        self.assertEqual(set(ts.unlua(f["/fms_learn.txt"])), {"NP"})
        self.assertEqual(set(ts.unlua(f["/thrust.txt"])), {"scale"})
        a = ts.unlua(f["/aircraft.txt"])
        self.assertIs(a["check"], True)
        self.assertEqual(a["surfaces"]["pitch"][0][1], 1)      # places are numbers, not texts
        self.assertFalse({"sign", "known", "flown", "tuned", "Vapp", "Vr"} & set(a))

    def test_no_routers_no_files(self):
        a = small()
        a["frame"]["real"] = False
        self.assertEqual(tune.tune(a, flights=False)["files"], {})


class Advice(unittest.TestCase):
    def look(self, a):
        F = []
        k, todo = adv.look(tm.from_analysis(a), lambda l, t, f=None: F.append((l, t, f)))
        return F, dict(todo), k

    def test_good_one(self):
        F, todo, _ = self.look(small())
        self.assertEqual(todo, {}, F)

    def test_too_heavy(self):
        F, todo, _ = self.look(small(mass=1800))
        self.assertGreater(todo["wings"], 50)
        self.assertTrue(any("too heavy" in t and "more wing blocks" in f for _, t, f in F))

    def test_no_elevator(self):
        F, todo, _ = self.look(small(elevator=None))
        self.assertIn("newelevator", todo)

    def test_wheels_too_far_back(self):
        F, todo, _ = self.look(small(mass=420, wheel=16))
        self.assertGreater(todo["wheels"], 3)
        self.assertTrue(any("forward" in (f or "") for _, _, f in F))

    def on_tail_wheel(self, u=-3, **kw):
        """small() with the lone wheel at the tail, the main wheels 2 blocks ahead of the balance point, the wheels u blocks high"""
        a = small(**kw)
        for w in a["wheels"]:
            z = -2 if w["main"] else 15
            w["rel"][1], w["rel"][2], w["f"], w["u"] = u, z, -float(z), float(u)
        p = a["profile"]
        p["steerSign"], p["parkPitch"], p["gearOffset"] = -1, 3.0, 1.0 - u
        return a

    def test_tail_wheel(self):      # low legs, strong elevator: nothing to say. High legs: the wheels' drag beats the elevator, and the wheels must change places
        F, todo, _ = self.look(self.on_tail_wheel())
        self.assertNotIn("nosewheel", todo, F)
        a = self.on_tail_wheel(u=-9, elevator=(1, 1))
        F, todo, _ = self.look(a)
        self.assertGreaterEqual(todo["nosewheel"], 2)
        self.assertNotIn("wheels", todo)
        fix = [f for _, t, f in F if "tail wheel" in t]
        self.assertEqual(len(fix), 1)
        self.assertIn("move the main wheels 4 blocks back", fix[0])

    def test_tail_wheel_further_ahead_is_no_help(self):      # with the wings carrying there is no weight left behind the wheels, the drag stays
        m = tm.from_analysis(self.on_tail_wheel(u=-9, elevator=(1, 1)))
        n = adv.tail_need(m)
        self.assertGreater(n, 2)
        self.assertGreater(adv.tail_need(adv.move_wheels(m, 6)), 0.8 * n)
        self.assertLess(adv.tail_need(adv.more_control(m, "pitch", 3)), 0.5 * n)

    def test_nose_wheel(self):
        m = tm.from_analysis(self.on_tail_wheel(u=-9, elevator=(1, 1)))
        q = adv.nose_wheel(m)
        self.assertEqual((q["tail"], q["profile"]["steerSign"], q["mainF"]), (False, 1, -2.0))
        self.assertEqual((m["tail"], m["mainF"]), (True, 2.0))      # (the old one stays as it was)
        for w in q["wheels"]:      # places, distances and the profile say the same
            self.assertAlmostEqual(-w["at"][2], w["f"])
            self.assertEqual(w["f"] < 0, w["main"])
            self.assertIn(w["at"], q["profile"]["mainWheels" if w["main"] else "steerWheels"])
        self.assertEqual(len({w["at"][1] for w in q["wheels"]}), 1)

    def test_weak_engines(self):
        F, todo, _ = self.look(small(thrust=900))
        self.assertGreater(todo["thrust"], 1.2)

    def test_weak_but_flies(self):      # it lifts the nose early and flies off like that: no error, but said
        F, todo, _ = self.look(small(thrust=2500))
        self.assertEqual([l for l, t, f in F if "engines" in t], ["warn"], F)
        self.assertTrue(any("little to spare" in t for l, t, f in F), F)
        F, _, _ = self.look(small(thrust=1500))
        self.assertTrue(any(l == "error" and "too weak" in t for l, t, f in F), F)

    def test_said_twice(self):
        out = tune.without([{"level": "error", "text": "It has no elevator (x), so", "fix": "a"}, {"level": "warn", "text": "other", "fix": None}], [{"text": "Nothing moves the nose up and down (no elevator)."}])
        self.assertEqual([f["text"] for f in out], ["other"])


class Whole(unittest.TestCase):
    def test_stop(self):
        t = time.time()
        r = tune.tune(small(), stop=lambda: True)
        self.assertFalse(r["ok"])
        self.assertLess(time.time() - t, 20 if os.environ.get("CI") else 5)

    def test_without_flights(self):
        r = tune.tune(small(), flights=False)
        self.assertTrue(r["ok"])
        self.assertTrue(any("skipped" in f["text"] for f in r["findings"]))
        json.dumps(r)

    def test_without_lua(self):
        old, ts.find_lua = ts.find_lua, lambda: None
        try:
            r = tune.tune(small())
        finally:
            ts.find_lua = old
        self.assertTrue(r["ok"] and r["files"])
        self.assertTrue(any("Lua" in f["text"] for f in r["findings"]))

    @unittest.skipIf(NEED, NEED)
    def test_flies(self):
        P = []
        r = tune.tune(small(), progress=lambda f, t: P.append(f))
        self.assertTrue(r["ok"], (r["findings"], r["log"]))
        self.assertGreater(len(r["flights"]), 10)
        for k in ("liftoffSpeed", "takeoffRun", "landingRun", "cruiseSpeed", "climbRate", "ceiling", "turnRadius"):
            self.assertIn(k, r["numbers"])
        self.assertTrue(P and min(P) >= 0 and max(P) <= 1)
        self.assertNotIn("known", r["files"]["/fms_learn.txt"])
        json.dumps(r)

    @unittest.skipIf(NEED, NEED)
    def test_repair(self):
        r = tune.tune(small(elevator=None))
        self.assertFalse(r["ok"])
        self.assertTrue(any("takes off and lands" in f["text"] for f in r["findings"]), r["log"])


if __name__ == "__main__":
    unittest.main()
