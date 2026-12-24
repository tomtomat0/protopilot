"""Planes that are driven by propellers: found, sized and flown.   python3 -m unittest tests.test_props   (from the folder importer)"""
import json
import math
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ppimport import analyze as an, analyze_props as props, tune, tune_advice as adv, tune_model as tm, tune_sim as ts      # noqa: E402
import test_analyze as ta      # noqa: E402
import test_tune as tt      # noqa: E402

SAIL = "simulated:white_symmetric_sail"
NEED = ts.Runner().missing()


def drive(control="controller", sails=25, x=0, z=0, source="create:creative_motor", ratio=None):
    """Puts a propeller at the nose, its shaft, and what turns it. ratio "half": a small cog on the controller's side drives a large one"""
    def change(B, BE):
        def put(p, n, be=None, **pr):
            B[p] = (n, pr)
            if be is not None:
                BE[p] = be
        put((x, 5, z - 1), "aeronautics:propeller_bearing", facing="north")
        r = int(math.sqrt(sails)) // 2
        blades = [(x + i, 5 + j) for i in range(-r, r + 1) for j in range(-r, r + 1)][:sails]
        for a, b in blades:
            put((a, b, z - 2), SAIL, axis="z")
        if control == "controller":
            put((x, 5, z), "create:large_cogwheel", axis="z")
            put((x, 4, z), "create:rotation_speed_controller", {"ScrollValue": 64}, axis="x")
            put((x + 1, 4, z), source, facing="west")
        elif control == "clutch":
            put((x, 5, z), "create:clutch", axis="z")
            put((x, 5, z + 1), source, facing="north")
        elif control == "nothing":
            put((x, 5, z), source, facing="north")
    return change


def both(*c):
    def change(B, BE):
        for f in c:
            f(B, BE)
    return change


def plane(change, fwd="north", **k):
    return an.analyze(ta.plane(fwd, leave=("engines",), change=change, **k))


class Find(unittest.TestCase):
    def test_one_propeller_all_four_sides(self):
        for d in ta.RING:
            A = plane(drive(), d)
            self.assertNotIn("trace", A)
            json.dumps(A)
            self.assertEqual(A["forward"], d)
            self.assertEqual(len(A["props"]), 1)
            e = A["props"][0]
            self.assertEqual((e["sails"], e["n"], e["rpm"], e["used"], e["control"]), (25, 1, 256, True, "speed controller"))
            self.assertAlmostEqual(e["thrust"], 125 * 256 * 0.2, 0)
            self.assertAlmostEqual(e["a"], 64, 1)
            p = A["profile"]["engines"][0]
            self.assertEqual(p["prop"]["ctl"]["call"], "setTargetSpeed")
            self.assertEqual(p["prop"]["ctl"]["per"], {"router": [p[1], p[2], p[3]]})
            self.assertEqual([p[1], p[2], p[3]], e["rel"])
            self.assertFalse([f for f in A["findings"] if f["level"] == "error" and "ropeller" in f["text"]])

    def test_too_little_power(self):      # a portable engine gives 2048 su, 25 sails at 256 rpm take 12800
        A = plane(drive(source="simulated:red_portable_engine"))
        e = A["props"][0]
        self.assertEqual(e["rpm"], round(256 * 2048 / 12800))
        self.assertEqual(ta.levels(A, "have power for only"), ["warn"])

    def test_what_is_missing(self):
        for c, text in (("clutch", "can only be switched on and off"), ("nothing", "always turns at full speed"), ("none", "could not follow the shaft")):
            A = plane(drive(c, source="simulated:red_portable_engine"))
            self.assertEqual(ta.levels(A, text), ["error"], c)
            self.assertIn("Rotation Speed Controller", [f["fix"] for f in A["findings"] if text in f["text"]][0])
            self.assertNotIn("engines", A["profile"])
            self.assertEqual(A["thrust"], 0)
        self.assertEqual(ta.levels(plane(drive(sails=0)), "no sails"), ["error"])

    def test_motor_with_a_computer_connection(self):
        A = plane(drive("nothing"))      # a creative motor straight on the shaft
        c = A["profile"]["engines"][0]["prop"]["ctl"]
        self.assertEqual((c["call"], c["kind"], abs(c["hi"])), ("setGeneratedSpeed", "Create_CreativeMotor", 256))

    def test_two_controls_are_two_engines(self):
        A = plane(both(drive(x=-6, z=8, sails=9), drive(x=6, z=8, sails=9)))
        self.assertEqual(len(A["profile"]["engines"]), 2)
        self.assertEqual(sorted(round(e["r"]) for e in A["props"]), [-6, 6])
        for p in A["profile"]["engines"]:      # where the propeller itself is (one ahead of the control and one above it): read for its push
            o, = p["prop"]["out"]
            self.assertEqual([o[1], o[2], o[3]], [p[1], p[2] + 1, p[3] - 1])
            self.assertEqual(round(o["r"]), round(p["prop"]["r"]))

    def test_one_control_two_propellers(self):      # small cogwheels carry the turning over to a second propeller
        def second(B, BE):
            for i in range(7):
                B[(i - 3, 5, 9)] = ("create:cogwheel", {"axis": "z"})
            B[(3, 5, 8)] = ("create:shaft", {"axis": "z"})
            B[(3, 5, 7)] = ("aeronautics:propeller_bearing", {"facing": "north"})
            for i in range(9):
                B[(2 + i % 3, 4 + i // 3, 6)] = (SAIL, {"axis": "z"})
        A = plane(both(drive(x=-3, z=8, sails=9), second))
        self.assertEqual([(p["prop"]["n"], [round(o["r"]) for o in p["prop"]["out"]]) for p in A["profile"]["engines"]], [(2, [-3, 3])])
        self.assertEqual([len(o) for o in A["props"][0]["out"]], [4, 4])

    def test_thrusters_come_first(self):      # with thrusters nothing changes: the propeller is only mentioned
        A = ta.run(ta.plane(change=drive()))
        self.assertFalse(A["props"][0]["used"])
        self.assertTrue(all(isinstance(e, list) for e in A["profile"]["engines"]))
        self.assertAlmostEqual(A["thrust"], 2400, 0)


def small(n=1, sails=36, mass=300.0, rpm=256.0, x=(3, -3), elevator=(7, 5), wings=(14, 6)):
    """test_tune's small aircraft with n propellers of that size, each on a speed controller of its own"""
    a = tt.small(mass, wings, elevator)
    a["engines"] = []
    xs = [0] if n == 1 else list(x)
    a["props"] = [{"pos": [q, 0, 2], "rel": [q, 0, 2], "f": -2.0, "r": float(q), "u": 0.0, "thrust": sails ** 1.5 * rpm * 0.2, "a": math.sqrt(sails) * rpm * 0.05, "tau": 0.125 * math.sqrt(sails), "rpm": rpm, "n": 1, "sails": sails,
                   "used": True, "call": "setTargetSpeed", "control": "speed controller", "big": True, "propellers": [[q, 0, 3]], "rs": [float(q)], "out": [[q, 0, 3, float(q)]]} for q in xs]
    a["profile"]["engines"] = [props.entry(lambda p: list(p), dict(e, r_=[e["f"], e["r"], e["u"]], hi=rpm, kind="Create_RotationSpeedController")) for e in a["props"]]
    return a


class Model(unittest.TestCase):
    def test_thrust_falls(self):
        m = tm.from_analysis(small())
        self.assertAlmostEqual(tm.thrust(m), 11059, 0)
        self.assertAlmostEqual(tm.thrust(m, 38.4, 0.5), 11059 / 4, 0)
        self.assertEqual(tm.thrust(m, 90), 0)
        self.assertLess(tm.ground_top(m), 76.8)
        self.assertLess(tm.air_top(m), 76.8)
        self.assertGreater(tm.air_top(m), tm.level_speed(m, 9))

    def test_files(self):
        f = tune.start_files(tm.from_analysis(small()), final=True)
        self.assertNotIn("/thrust.txt", f)
        self.assertIn("setTargetSpeed", f["/aircraft.txt"])

    def test_too_weak(self):
        got = []
        k, todo = adv.look(tm.from_analysis(small(sails=9)), lambda l, t, f=None: got.append((l, t, f)))
        self.assertTrue([g for g in got if g[0] == "error" and "propellers are too weak" in g[1]], got)
        self.assertEqual([t[0] for t in todo], ["thrust"])


def first_flights(a):
    """Every variant of the model (15 % more or less lift, drag, control; 10 % less thrust) flies there and, with what it learned, once more -> [text of what failed]"""
    m = tm.from_analysis(a)
    with ts.Runner(workers=6) as R:
        W = tune.Work(m, R, lambda f, t: None, lambda t: None)
        out, F = [], W.first()
        for (name, _), r in zip(tune.OFF, F):
            for k in (0, 1):
                bad, _, why = tune.judge(r[k]) if r[k] else (True, 0, "no second flight")
                if bad:
                    out.append("%s, flight %d: %s | %s" % (name, k + 1, why, (r[k] or {}).get("msgs", "")[-300:]))
        g = W.fly([(m, F[0][2], {"gust": 2.0, "seed": s}) for s in (1, 2, 3)], "") if F[0][2] else []      # (long runway; the shortest one is the tuner's business)
        out += ["gusts: %s" % r["msgs"][-300:] for r in g if tune.judge(r)[0]]
    return out


@unittest.skipIf(NEED, str(NEED))
class Fly(unittest.TestCase):
    def test_one(self):
        self.assertEqual(first_flights(small()), [])

    def test_light(self):
        self.assertEqual(first_flights(small(sails=25, mass=250)), [])

    def test_two(self):
        self.assertEqual(first_flights(small(2, 25)), [])


SCHEM = os.environ.get("PROPPLANE", "")      # the schematic eeeesu57.nbt (a player's own build, so it is not here): PROPPLANE=/path/eeeesu57.nbt


def fitted(path, nose=0):
    """The build as it is, and with what it lacks: computer and routers, three wheels, and Compact Flap bearings instead of the mechanical ones.
    nose: that many rows of three wing blocks more on each side, well ahead of the balance point (the build is nose-heavy: its tail carries more than the small elevators can hold down)"""
    from ppimport import reader
    m = reader.load(reader.list_sources(path)[0])
    m["glue"] = an.glue(m)
    n = json.loads(json.dumps(m))
    at = {tuple(b[:3]): b for b in n["blocks"]}

    def put(p, name, be=None, **props):
        n["palette"].append({"name": name, "props": props})
        if p in at:
            at[p][3] = len(n["palette"]) - 1
        else:
            at[p] = [*p, len(n["palette"]) - 1]
            n["blocks"].append(at[p])
        n["be"]["%d,%d,%d" % p] = be or {}
    for x, f in ((8, "west"), (16, "east")):
        for z in (20, 24):
            put((x, 3, z), "compactflap:analog_compact_flap_bearing", {"ScrollValue": 20, "Speed": 64.0}, facing=f, axis_along_first="false")
        put((x, 1, 20), "offroad:wheel_mount", {"CurrentStack": {"id": "offroad:tire", "count": 1}, "ScrollValue": 10}, facing=f)
    put((12, 1, 3), "offroad:wheel_mount", {"CurrentStack": {"id": "offroad:tire", "count": 1}, "ScrollValue": 10}, facing="east")
    put((12, 5, 8), "computercraft:computer_advanced", facing="south", state="on")
    put((13, 5, 8), "ccrelativerouting:peripheral_router", facing="north")
    put((11, 5, 8), "ccrelativerouting:redstone_router", facing="north")
    for i in range(nose):
        for x in (5, 6, 7):
            for q in (x, 24 - x):
                put((q, 4, 9 + i), "create:white_sail", facing="up")
    return m, n


@unittest.skipUnless(os.path.isfile(SCHEM), "PROPPLANE is not set")
class Real(unittest.TestCase):
    def test_as_it_is(self):
        A = an.analyze(fitted(SCHEM)[0])
        e = A["props"][0]
        self.assertTrue(e["used"])
        self.assertEqual((e["pos"], e["control"], e["sails"]), ([12, 2, 15], "speed controller", 54))
        for t in ("no computer", "no elevator", "no wheels"):
            self.assertEqual(ta.levels(A, t), ["error"], t)

    @unittest.skipIf(NEED, str(NEED))
    def test_flies_with_what_it_lacks(self):
        A = an.analyze(fitted(SCHEM, 4)[1])
        self.assertEqual([f["text"] for f in A["findings"] if f["level"] == "error"], [])
        self.assertEqual(first_flights(A), [])


if __name__ == "__main__":
    unittest.main()
