"""Tests with wing blocks of different kinds and mods on one aircraft. Run: python -m unittest tests.test_wings"""
import io
import json
import math
import os
import re
import struct
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ppimport import analyze_lift as al, tune, tune_aero as ta, tune_model as tm, tune_sim as ts      # noqa: E402
from test_analyze import plane, run      # noqa: E402
from test_tune import small      # noqa: E402

with ts.Runner(lambda: False) as _R:
    NEED = _R.missing()
W12, WING, SAIL, SYM = "createpropulsion:copycat_wing_12", "createpropulsion:wing", "create:white_sail", "simulated:white_symmetric_sail"


def swap(pick, name, sym=False, **props):
    """The fixed wing blocks for which pick(x, z) is true become another block"""
    def go(B, BE):
        for p, (n, pr) in list(B.items()):
            if n == WING and pick(p[0], p[2]):
                B[p] = (name, dict({"axis": "y"} if sym else {"facing": "up"}, **props))
    return go


def both(*L):
    return lambda B, BE: [f(B, BE) for f in L]


def by_hand(m, deg):
    """Lift / (pressure x speed) of all blocks with the elevator holding the nose, worked out block by block, another way than in tune_model"""
    r = math.radians(deg)
    fl = [q for q in m["_flaps"] if q["pitch"]]
    rest = m["_fixed"] + [e for q in m["_flaps"] if not q["pitch"] for e in q["E"]]
    best = None
    top = int(10 * min([q["deg"] for q in fl] or [0]))
    for i in range(-top, top + 1):      # every tenth of a degree the elevator can go
        E = list(rest)
        for q in fl:
            E += ta.turned(q["E"], q["pivot"], q["axis"], i / 10 * (1 if ta.flap(q["E"], q["pivot"], q["axis"], 10, m["I"])[0] >= 0 else -1))
        lift = mom = 0.0
        for f, _, u, nf, _, nu, L, kp, kd in E:
            vf, vu = math.cos(r), -math.sin(r)
            k = L - kp * (vf * nf + vu * nu)
            Ff, Fu = k * nf - kd * vf, k * nu - kd * vu
            lift += Fu * math.cos(r) + Ff * math.sin(r)
            mom += f * Fu - u * Ff
        if best is None or abs(mom) < best[0]:
            best = (abs(mom), lift)
    return best[1]


def model(A):
    keep = {}
    old = tm.build
    tm.build = lambda M, I, fixed, flaps, *a: (keep.update(_fixed=fixed, _flaps=flaps), old(M, I, fixed, flaps, *a))[1]
    try:
        m = tm.from_analysis(A)
    finally:
        tm.build = old
    m.update(keep)
    return m


# ---- a mod file made here: the few classes a wing mod has ----
def clazz(name, sup, ifs, methods, fields=("FACING",)):
    """methods: {name: float | "opposite" | "axis" | "own"}"""
    P, C = [], {}

    def c(*k):
        if k not in C:
            if k[0] == "u":
                b = b"\x01" + struct.pack(">H", len(k[1])) + k[1].encode()
            elif k[0] == "f":
                b = b"\x04" + struct.pack(">f", k[1])
            elif k[0] == "c":
                b = b"\x07" + struct.pack(">H", c("u", k[1]))
            elif k[0] == "n":
                b = b"\x0c" + struct.pack(">HH", c("u", k[1]), c("u", k[2]))
            else:
                b = {"F": b"\x09", "M": b"\x0a"}[k[0]] + struct.pack(">HH", c("c", k[1]), c("n", k[2], k[3]))
            P.append(b)
            C[k] = len(P)
        return C[k]
    head = struct.pack(">HHHH", 1, c("c", name), c("c", sup), len(ifs)) + b"".join(struct.pack(">H", c("c", i)) for i in ifs) + struct.pack(">H", 0)
    body = b""
    for m, v in methods.items():
        if isinstance(v, float):
            code = b"\x13" + struct.pack(">H", c("f", v)) + b"\xae"
        elif v == "opposite":
            code = b"\x2b\xb2" + struct.pack(">H", c("F", name, "FACING", "LX;")) + b"\xb6" + struct.pack(">H", c("M", "net/minecraft/core/Direction", "getOpposite", "()LX;")) + b"\xb0"
        elif v == "axis":
            code = b"\x2b\xb2" + struct.pack(">H", c("F", name, "AXIS", "LX;")) + b"\xb0"
        else:
            code = b"\x2a\xb4" + struct.pack(">H", c("F", name, "width", "F")) + b"\xae"
        at = struct.pack(">HHIH", 4, 4, len(code), 0)
        at = struct.pack(">HHI", 4, 4, len(code)) + code + struct.pack(">HH", 0, 0)
        body += struct.pack(">HHHHHI", 1, c("u", m), c("u", "()F"), 1, c("u", "Code"), len(at)) + at
    head += struct.pack(">H", len(methods)) + body + struct.pack(">H", 0)
    return b"\xca\xfe\xba\xbe" + struct.pack(">HHH", 0, 65, len(P) + 1) + b"".join(P) + head


def mod(path, ns, blocks, classes, nested=False):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w") as z:
        for n in blocks:
            z.writestr("assets/%s/blockstates/%s.json" % (ns, n), "{}")
        for n, k in classes.items():
            z.writestr(n + ".class", k)
    if nested:
        c = io.BytesIO()
        with zipfile.ZipFile(c, "w") as z:
            z.writestr("META-INF/jarjar/inner.jar", b.getvalue())
        b = c
    with open(path, "wb") as f:
        f.write(b.getvalue())


class Table(unittest.TestCase):
    def test_every_mod(self):
        up = {"facing": "up", "axis": "y"}
        for n, L, K in ((SAIL, 0.475, 0.75), ("create:sail_frame", 0.475, 0.75), (WING, 0.475, 0.75), ("createpropulsion:tempered_wing", 0.475, 0.75), ("createpropulsion:copycat_wing", 0.475, 0.75),
                        ("createpropulsion:copycat_wing_8", 0.7125, 0.75), (W12, 0.95, 0.75), (SYM, 0.0, 1.75), ("aeroengineering:adjustable_copycat_sail_top", 0.475, 0.75),
                        ("aeroengineering:adjustable_copycat_symmetric_sail_bottom", 0.0, 1.75), ("create_high_seas:red_sail", 0.0, 0.0)):
            k = al.lift_kind(n, up)
            self.assertEqual((k[:2], k[3]), ((L, K), "up"), n)
        for n in ("create_high_seas:rudder", "minecraft:white_wool", "createpropulsion:copycat_wing_16", "othermod:big_wing"):      # nothing in the air, or not known
            self.assertIsNone(al.lift_kind(n, up), n)

    def test_one_side_or_both(self):
        self.assertEqual(al.lift_kind(WING, {"facing": "down"})[3], "down")
        self.assertEqual(al.lift_kind(SYM, {"axis": "x"})[3], "east")


class Mixed(unittest.TestCase):
    """wing(): 18 columns of 6 blocks, x -9..-1 and 1..9"""
    def test_ordinary_stays_as_it_was(self):
        for change in (None, swap(lambda x, z: x > 4 or x < -4, SAIL), swap(lambda x, z: z < 11, "createpropulsion:copycat_wing")):
            A = run(plane(change=change))
            self.assertEqual((A["liftRead"], A["liftUnknown"], A["liftOpen"]), ({}, [], False))
            m = tm.from_analysis(A)
            f = tune.start_files(m, final=True)
            self.assertNotIn("liftA", f["/aircraft.txt"])
            s = math.sin(math.radians(4))
            self.assertAlmostEqual(tune.lift_seen(m), m["P"]["K0"] * (0.475 + m["P"]["liftS"] * s) / (0.475 + 0.75 * s))

    def test_inner_and_outer(self):
        A = run(plane(change=swap(lambda x, z: abs(x) > 4, W12)))
        self.assertEqual({w["block"]: w["count"] for w in A["wings"] if w["facing"] == "up"}, {WING: 24, W12: 30})      # left and right are parts of their own, the last one counts
        self.assertAlmostEqual(sum(w["count"] * w["lift"] for w in A["wings"] if w["facing"] == "up"), 48 * 0.475 + 60 * 0.95)
        self.assertAlmostEqual(A["aero"]["liftA"], 48 * 0.475 + 60 * 0.95, places=4)
        self.assertAlmostEqual(A["aero"]["roll0"], 0, places=6)
        A0 = run(plane())
        self.assertAlmostEqual(A["aero"]["liftB"], A0["aero"]["liftB"], places=3)      # twice the lift, but no more with the angle
        self.assertLess(A["aero"]["liftoffSpeed"], 0.75 * A0["aero"]["liftoffSpeed"])
        self.law(A)

    def test_left_and_right(self):
        A = run(plane(change=swap(lambda x, z: x > 0, W12)))
        self.assertAlmostEqual(A["aero"]["liftA"], 54 * 0.475 + 54 * 0.95, places=4)
        self.assertGreater(abs(A["aero"]["roll0"]), 0.01)
        self.assertLess(A["aero"]["roll0"], 0)      # the right wing lifts more: it rolls to the left
        self.assertTrue(any("lift unevenly" in f["text"] and "to the left" in f["text"] for f in A["findings"]))

    def test_tail_of_another_kind(self):
        def tail(name, **props):
            def go(B, BE):
                for x in (-3, -2, 2, 3):
                    for z in (20, 21):
                        B[(x, 5, z)] = (name, props)
            return go
        N = {}
        for k, c in (("none", None), ("flat", tail(SYM, axis="y")), ("sail", tail(SAIL, facing="up")), ("down", tail(SAIL, facing="down")), ("brakes", tail("create_high_seas:red_sail", axis="y"))):
            A = run(plane(change=c))
            N[k] = (A["aero"]["neutral"], A["aero"]["liftA"], A["aero"]["trim"])
        self.assertLess(N["flat"][0], N["sail"][0])      # the point where more lift appears moves back, more with symmetric sails (1.75 against 0.75)
        self.assertLess(N["sail"][0], N["none"][0])
        self.assertAlmostEqual(N["flat"][1], N["none"][1], places=4)
        self.assertAlmostEqual(N["sail"][1] - N["none"][1], 8 * 0.475, places=4)
        self.assertAlmostEqual(N["none"][1] - N["down"][1], 8 * 0.475, places=4)
        self.assertGreater(N["down"][2], N["sail"][2])      # a tail that pushes down lifts the nose
        self.assertAlmostEqual(N["brakes"][1], N["none"][1], places=4)

    def test_upright_does_not_lift(self):
        def fin(B, BE):
            for y in range(8, 14):
                for z in range(8, 14):
                    B[(0, y, z)] = (SAIL, {"facing": "east"})
        A, A0 = run(plane(change=fin)), run(plane())
        self.assertAlmostEqual(A["aero"]["liftA"], A0["aero"]["liftA"], places=4)
        self.assertIsNone(tm.from_analysis(A)["ab"])
        self.assertAlmostEqual(tm.from_analysis(A)["P"]["K0"], tm.from_analysis(A0)["P"]["K0"], places=3)

    def law(self, A, near=0.01):
        """What the autopilot is told gives the real lift at every angle, and so the right slowest speed"""
        m = model(A)
        a, b, n = tm.seen(m)
        self.assertAlmostEqual(a + b * math.sin(math.radians(9)), 0.475 + 0.75 * math.sin(math.radians(9)), places=6)
        for deg in (1, 3, 6, 9, 12):
            told, real = n * (a + b * math.sin(math.radians(deg))), by_hand(m, deg)
            self.assertLess(abs(told / real - 1), near, "%d degrees: %.2f told, %.2f real" % (deg, told, real))
        f = tune.start_files(m, final=True)
        self.assertIn("liftA", f["/aircraft.txt"])
        return m

    def test_the_law_fits(self):
        for change in (swap(lambda x, z: True, W12), swap(lambda x, z: abs(x) > 4, SYM, True), swap(lambda x, z: z > 11, SYM, True), both(swap(lambda x, z: abs(x) > 6, SYM, True), swap(lambda x, z: abs(x) < 3, W12))):
            self.law(run(plane(change=change)))
        A = run(plane(change=swap(lambda x, z: True, SYM, True)))      # nothing but symmetric sails: no lift without an angle
        m = self.law(A, 0.03)
        self.assertLess(tm.seen(m)[0], 0.02)

    def test_more_wing_is_tried_with_the_right_numbers(self):
        from ppimport import tune_advice as adv
        m = tm.from_analysis(run(plane(change=swap(lambda x, z: True, SYM, True))))
        a0, _, n0 = tm.seen(m)
        a1, _, n1 = tm.seen(adv.add_wings(m, 40))
        self.assertGreater(n1, n0)
        self.assertTrue(a0 < a1 < 0.475)

    @unittest.skipIf(NEED, NEED)
    def test_they_fly(self):      # takeoff, cruise, landing, short runways, gusts, go-around: with the numbers of each block
        outer = lambda p: abs(p[0]) > 4      # noqa: E731
        # (heavier by as much as the wing carries more, so that it flies as fast as the ordinary one: at 25 m/s gusts carry any light aircraft past a
        # runway that is only 10 % longer than needed, with ordinary wings as well, and it rightly goes back home)
        for name, k, pick, (b, L, K) in (("outer wing twice the lift", 1.4, outer, (W12, 0.95, 0.75)), ("outer wing symmetric", 1.0, outer, (SYM, 0.0, 1.75))):
            a = small(mass=300.0 * k, thrust=9000.0 * k, inertia=tuple(k * i for i in (14000.0, 26000.0, 13000.0)))
            w = a["wings"][0]
            a["wings"].append(dict(w, block=b, lift=L, across=K, blocks=[p for p in w["blocks"] if pick(p)]))
            w["blocks"] = [p for p in w["blocks"] if not pick(p)]
            r = tune.tune(a)
            bad = [f for f in r["flights"] if not f["ok"] and "ngine" not in f["name"]]
            home = [f for f in bad if "15 % less control" in f["name"] and "landed where it had started" in f["result"]]      # (3 or 4 of 10 do, depending on 0.1 % of weight)
            self.assertTrue(len(r["flights"]) > 10 and len(bad) == len(home) < 2, (name, bad, r["findings"]))
            self.assertIn("liftA", r["files"]["/aircraft.txt"])


    @unittest.skipIf(NEED, NEED)
    def test_measured_in_flight(self):
        """Without numbers from the blocks the wing is measured: calm air shows a symmetric one, and gusts never make an ordinary one into something else."""
        def learned(sym, jobs):
            a = small()
            if sym:
                a["wings"][0].update(block=SYM, lift=0.0, across=1.75)
            m = tm.from_analysis(a)
            m["wish"], m["wishFiles"] = {}, {}
            f = tune.start_files(m)
            f["/aircraft.txt"] = re.sub(r"  lift[AB] = [^\n]*\n", "", f["/aircraft.txt"])      # (as if made by an older import program)
            with ts.Runner(None, 2) as R:
                return [r["files"].get("/fms_learn.txt", "") for r in R.map([(m, f, dict(j, keep=tune.KEEP)) for j in jobs])]
        g = [{"gust": x, "seed": s, "need": 1.5} for x, s in ((1.5, 1), (1.5, 2), (3.0, 3), (0.7, 4))]
        for t in learned(False, [{}] + g):
            self.assertIn("NP", t)
            self.assertNotRegex(t, r"\bab = ")
        t = learned(True, [{}])[0]
        self.assertRegex(t, r"\bab = ")
        A, B = (float(x) for x in re.findall(r"[-\d.]+", t[t.index("ab = "):].split("}")[0].replace("[1]", "").replace("[2]", ""))[:2])
        self.assertLess(A, 0.12)
        self.assertGreater(B, 2.8)


class Unknown(unittest.TestCase):
    def test_not_guessed(self):
        A = run(plane(change=swap(lambda x, z: abs(x) > 4, "skymod:carbon_wing")))
        self.assertEqual([(u["block"], u["count"]) for u in A["liftUnknown"]], [("skymod:carbon_wing", 60)])
        self.assertTrue(A["liftOpen"])
        self.assertAlmostEqual(A["aero"]["liftA"], 48 * 0.475, places=4)
        self.assertTrue(any(f["level"] == "warn" and "Lift not known: 60 skymod:carbon_wing" in f["text"] for f in A["findings"]))
        r = tune.tune(json.loads(json.dumps(A)))
        self.assertTrue(r["ok"], r["findings"])
        self.assertEqual(r["flights"], [])
        self.assertEqual(r["files"]["/fms_learn.txt"], "{}\n")      # nothing may stand between the first flight and what it measures
        self.assertNotIn("liftA", r["files"].get("/aircraft.txt", ""))

    def test_nothing_but_unknown(self):
        A = run(plane(change=swap(lambda x, z: True, "createpropulsion:copycat_wing_16")))      # a new one of a known mod: not taken for an ordinary one
        self.assertEqual(A["liftUnknown"][0]["count"], 108)
        self.assertFalse(any(f["level"] == "error" and "wing" in f["text"] for f in A["findings"]), A["findings"])
        self.assertTrue(tune.tune(A)["ok"])

    def test_two_of_them_change_nothing(self):
        A = run(plane(change=swap(lambda x, z: abs(x) == 9 and z == 9, "skymod:carbon_wing")))
        self.assertFalse(A["liftOpen"])
        self.assertIn("NP", tune.start_files(tm.from_analysis(A), final=True)["/fms_learn.txt"])
        self.assertTrue(any(f["level"] == "info" and "Lift not known" in f["text"] for f in A["findings"]))

    def test_flaps_of_unknown_sails(self):      # they are found as controls all the same; the wing stays what is known of it
        def go(B, BE):
            for p, (n, pr) in list(B.items()):
                if n == SYM:
                    B[p] = ("skymod:copycat_symmetric_sail", pr)
        A, A0 = run(plane(change=go)), run(plane())
        self.assertEqual({k: len(v) for k, v in A["profile"]["surfaces"].items()}, {k: len(v) for k, v in A0["profile"]["surfaces"].items()})
        self.assertGreater(A["profile"]["elEff"], 0.3 * A0["profile"]["elEff"])      # (their weight is not known either: 1 instead of 0.25 each, so the tail is heavier)
        self.assertEqual(A["liftUnknown"][0]["block"], "skymod:copycat_symmetric_sail")
        self.assertTrue(tm.from_analysis(A)["B"])

    def test_other_blocks_are_no_wings(self):
        A = run(plane(change=swap(lambda x, z: abs(x) == 9, "skymod:carbon_plate")))
        self.assertEqual(A["liftUnknown"], [])


class FromTheFile(unittest.TestCase):
    I = al.IFACE.decode()

    def fly(self, blocks, classes, use, nested=False):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/mods")
            os.makedirs(d + "/schematics")
            mod(d + "/mods/zz.jar", "skymod", blocks, classes, nested)
            m = plane(change=swap(lambda x, z: abs(x) > 4, "skymod:" + use))
            m["source"]["path"] = d + "/schematics/a.nbt"
            return run(m)

    def test_read(self):
        for nested in (False, True):
            A = self.fly(["carbon_wing"], {"a/CarbonWingBlock": clazz("a/CarbonWingBlock", "b/Block", [self.I], {"sable$getLiftScalar": 0.6, "sable$getParallelDragScalar": 1.25, "sable$getNormal": "opposite"})}, "carbon_wing", nested)
            self.assertEqual(A["liftUnknown"], [])
            self.assertEqual([round(v, 4) for v in A["liftRead"]["skymod:carbon_wing"][:3]], [0.6, 1.25, 0.0689])
            self.assertAlmostEqual(A["aero"]["liftA"], 48 * 0.475 + 60 * 0.6, places=4)
            al.use({})
            m = tm.from_analysis(json.loads(json.dumps(A)))      # (another program reads the saved analysis)
            self.assertAlmostEqual(tm.seen(m)[0] / tm.seen(m)[1], A["aero"]["liftA"] / m["ab"][1], delta=0.1)

    def test_inherited(self):
        s = "com/simibubi/create/content/contraptions/bearing/SailBlock"
        A = self.fly(["red_silk_sail"], {"a/SilkSailBlock": clazz("a/SilkSailBlock", s, [], {"sable$getLiftScalar": 0.3})}, "red_silk_sail")
        self.assertEqual(A["liftRead"]["skymod:red_silk_sail"][:2], (0.3, 0.75))

    def test_cannot_be_read(self):
        for how in ({"sable$getLiftScalar": "own", "sable$getNormal": "opposite"}, {"sable$getNormal": "opposite", "sable$contributeLiftAndDrag": 1.0}, {"sable$getLiftScalar": 0.6, "sable$getNormal": "axis"}):
            A = self.fly(["carbon_wing"], {"a/CarbonWingBlock": clazz("a/CarbonWingBlock", "b/Block", [self.I], how)}, "carbon_wing")
            self.assertEqual((A["liftRead"], A["liftUnknown"][0]["count"]), ({}, 60), how)

    def test_only_looks_like_one(self):      # its mod is there, and no class of it knows anything of lift
        A = self.fly(["carbon_wing"], {"a/CarbonWingBlock": clazz("a/CarbonWingBlock", "b/Block", [], {})}, "carbon_wing")
        self.assertEqual((A["liftRead"], A["liftUnknown"]), ({}, []))

    def test_other_version_of_a_known_mod(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/mods")
            mod(d + "/mods/createpropulsion-9.jar", "createpropulsion", ["wing"], {"a/WingBlock": clazz("a/WingBlock", "b/Block", [self.I], {"sable$getLiftScalar": 0.5, "sable$getNormal": "opposite"})})
            m = plane()
            m["source"]["path"] = d + "/a.nbt"
            A = run(m)
        self.assertAlmostEqual(A["aero"]["liftA"], 108 * 0.5, places=4)

    def test_broken_file(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/mods")
            with open(d + "/mods/x.jar", "wb") as f:
                f.write(b"PK no zip")
            m = plane(change=swap(lambda x, z: x == 9, "skymod:carbon_wing"))
            m["source"]["path"] = d + "/a.nbt"
            A = run(m)
        self.assertNotIn("trace", A)
        self.assertEqual(A["liftUnknown"][0]["count"], 6)


if __name__ == "__main__":
    unittest.main()
