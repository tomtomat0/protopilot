"""Wing blocks of different kinds in the desktop program.   python3 -m unittest tests.test_wings_app"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import APP  # noqa: E402
from ppsuite import check, craft, hoversim, understand  # noqa: E402

for p in (APP.parent.parent / "importer" / "tests",):
    sys.path.insert(0, str(p))
from test_analyze import plane, run  # noqa: E402
from test_wings import SAIL, SYM, W12, swap  # noqa: E402


def built(change=None):
    m = plane(change=change)
    A = run(m)
    A["air"] = None
    return m, A, craft.recognise(m, A)


class Wings(unittest.TestCase):
    def test_middle_of_the_lift(self):
        _, A, R = built()
        x0 = understand.lift_centre(A)
        self.assertAlmostEqual(x0[0], 0.5)
        _, B, _ = built(swap(lambda x, z: x > 0, W12))      # the right half carries twice as much: the middle moves to the right
        L, K = 0.087 * 0.75 + 0.475, 0.087 * 0.75 + 0.95
        self.assertAlmostEqual(understand.lift_centre(B)[0], 0.5 + 5 * (K - L) / (K + L), delta=0.02)
        _, S, _ = built(swap(lambda x, z: True, SYM, True))      # symmetric sails count as well
        self.assertAlmostEqual(understand.lift_centre(S)[2], x0[2], delta=0.01)

    def page(self, change):
        """What the page says about it: name of the card -> (light, everything written on it)"""
        m, A, R = built(change)
        K, F = understand.quick(A)
        return A, {c["key"]: (c["light"], "%s %s" % (c["text"], c.get("fix") or "")) for c in check.plane(dict(A, findings=understand.both(A, F)), {"quick": K})}

    def test_upside_down(self):
        """Wings the wrong way round: turning them is the cure, not 95 more of them, and nothing may promise a flight"""
        def over(B, BE):
            for p, (n, pr) in list(B.items()):
                if n == "createpropulsion:wing" and pr.get("facing") == "up":
                    B[p] = (n, dict(pr, facing="down"))
        A, C = self.page(over)
        self.assertEqual(C["wings"][0], "red", C["wings"])
        self.assertIn("Turn them", C["wings"][1])
        self.assertNotIn("Add ", C["wings"][1])

    def test_all_unknown(self):
        A, C = self.page(swap(lambda x, z: True, "skymod:carbon_wing"))
        self.assertTrue(A["liftOpen"])
        self.assertEqual(C["wings"][0], "yellow", C["wings"])
        for k in ("wings", "balance", "thrust"):
            self.assertNotRegex(C[k][1], r"Add \d+|Move|lift off (only )?at", k)

    def test_where_a_finding_belongs(self):
        for t, k in (("It falls on its tail: the balance point (x 0, y 5, z 11) lies 2.0 blocks behind of all wheels.", "wheels"), ("The balance point is 4.7 blocks behind the wing.", "balance"), ("The main wheels are 6 blocks behind the balance point: the elevators cannot lift the nose at all", "wheels"),
                     ("No fuel was found in the tanks. The thrust was counted with lava.", "fuel"), ("The engines have little to spare: needed to roll at the lift-off speed", "thrust"), ("Nothing rolls it left and right (no ailerons).", "roll")):
            self.assertEqual(check.about(t), k, t)

    def test_nothing_but_air(self):
        m, A, _ = built()
        m = dict(m, blocks=[], moving=[])
        self.assertEqual(craft.recognise(m, dict(A, com=None))["balloons"], [])

    def test_engines_and_no_wheels(self):
        """Without wheels nobody knows when the tail touches: both calculations must still name about the same speed, and a word about the engines belongs to the engines"""
        _, A, _ = built()
        A = dict(A, wheels=[], stand=dict(A["stand"], tailStrike=None))
        K, _ = understand.quick(A)
        self.assertEqual(K["alphaLift"], 8.0)
        A["findings"] = [{"level": "warn", "text": "The engines have little to spare: 1200 kN, and 1115 kN are needed just to roll at the lift-off speed (47 m/s).", "fix": "x"},
                         {"level": "error", "text": "The engines are too weak: rolling with full power it gets no faster than about 38 m/s.", "fix": "y"}]
        C = {c["key"]: c for c in check.plane(A, {"quick": K})}
        self.assertIn("too weak", C["thrust"]["text"])
        self.assertNotIn("little to spare", C["thrust"]["text"] + C["wings"]["text"])

    def test_upright_sails_do_not_count(self):
        def fin(B, BE):
            for y in range(8, 14):
                for z in range(16, 22):
                    B[(0, y, z)] = (SAIL, {"facing": "east"})
        (m, A, R), (m0, A0, R0) = built(fin), built()
        for i in range(3):
            self.assertAlmostEqual(understand.lift_centre(A)[i], understand.lift_centre(A0)[i], places=3)
        C, C0 = (hoversim.prepare(r, a, q)[0]["wings"] for r, a, q in ((R, A, m), (R0, A0, m0)))
        self.assertEqual((C["area"], C0["area"]), (108, 108))
        for i in "fru":      # (the fin's weight moves the balance point a little)
            self.assertAlmostEqual(C["pos"][i], C0["pos"][i], delta=0.6)

    def test_shown_to_the_player(self):
        m, A, R = built(swap(lambda x, z: x > 6, "skymod:carbon_wing"))
        P = [p for p in understand.parts(m, A, R) if p["role"] == "wing"]
        U = [p for p in P if p["name"] == "Lift not known"]
        self.assertEqual((len(U), U[0]["block"], len(U[0]["cells"])), (1, "skymod:carbon_wing", 18))
        self.assertTrue(all(f[1] for p in P for f in p["facts"]))
        cards = check.plane(A, {"quick": understand.quick(A)[0]})
        w = [c for c in cards if c["key"] == "wings"][0]
        self.assertIn("skymod:carbon_wing", w["text"])
        self.assertEqual(w["light"], "yellow")
        self.assertTrue(any(c["key"] == "wings" and "skymod" in c["text"] for c in check.hover(A, R)[0]))


if __name__ == "__main__":
    unittest.main()
