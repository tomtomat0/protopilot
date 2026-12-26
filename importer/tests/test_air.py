import io, json, os, sys, tempfile, unittest, zipfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from ppimport import air

C = {"dimension": "minecraft:overworld", "priority": 5, "base_pressure": 1.0, "base_gravity": [0, -11, 0], "pressure_function": [{"altitude": 0, "value": 1, "slope": 0}, {"altitude": 1000, "value": 0, "slope": -0.001}]}


class Air(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.w = Path(self.t.name) / "saves" / "W"
        (self.w / "sublevels").mkdir(parents=True)
        (self.w / "level.dat").write_bytes(b"")
        self.src = {"kind": "sublevel", "path": str(self.w / "sublevels" / "r.0.0.0.slvls"), "dim": "minecraft:overworld"}

    def tearDown(self):
        self.t.cleanup()

    def pack(self, name, j):
        f = self.w / "datapacks" / name / "data" / "x" / "dimension_physics" / "a.json"
        f.parent.mkdir(parents=True)
        f.write_text(j if isinstance(j, str) else json.dumps(j))

    def test_none(self):
        self.assertIsNone(air.of(self.src))
        self.assertIsNone(air.of({"kind": "schematic", "path": "x"}))
        self.assertIsNone(air.of(None))

    def test_highest_priority_wins(self):
        self.pack("a", dict(C, priority=9, base_pressure=0.5))
        self.pack("b", C)
        self.assertEqual(air.of(self.src)["base"], 0.5)

    def test_other_dimension_broken_and_default(self):
        self.pack("a", dict(C, dimension="minecraft:the_nether"))
        self.pack("b", "{ broken")
        self.pack("c", dict(C, pressure_function=[{"altitude": "x"}]))
        self.pack("d", {"dimension": "minecraft:overworld"})
        self.assertIsNone(air.of(self.src))

    def test_zip_and_jar(self):
        (self.w.parent.parent / "mods").mkdir()
        with zipfile.ZipFile(self.w.parent.parent / "mods" / "m.jar", "w") as z:
            z.writestr("data/x/dimension_physics/a.json", json.dumps(C))
        self.assertEqual(air.of(self.src)["name"], "mod m")
        (self.w.parent.parent / "mods" / "bad.jar").write_bytes(b"no zip")
        self.assertEqual(len(air.of(self.src)["points"]), 2)

    def test_a_mod_is_read_once_until_it_changes(self):
        d = self.w.parent.parent / "mods"
        d.mkdir()

        def jar(v, extra=""):
            with zipfile.ZipFile(d / "m.jar", "w") as z:
                z.writestr("data/m/dimension_physics/o.json", json.dumps(dict(C, base_pressure=v)))
                z.writestr("x.txt", extra)
        jar(0.5)
        n, real = [], air._pack
        air._pack = lambda q: n.append(q) or real(q)
        try:
            self.assertEqual([air.of(self.src)["base"] for _ in range(3)], [0.5] * 3)
            self.assertEqual(len(n), 1)
            jar(0.7, "another size")
            self.assertEqual(air.of(self.src)["base"], 0.7)
            (d / "m.jar").unlink()
            self.assertIsNone(air.of(self.src))
        finally:
            air._pack = real

    def test_flat_and_clean(self):
        self.assertIsNone(air.flat(None))
        self.assertIsNone(air.flat(air.usual("W")))
        self.pack("b", dict(C, base_pressure=0.5))
        c = air.flat(air.of(self.src))
        self.assertEqual((c["base"], c["points"][0]["value"]), (1.0, 0.5))
        self.assertEqual(air.clean(json.loads(json.dumps(c))), c)
        for bad in (None, 5, {}, {"points": 3}, {"points": [{"altitude": 1, "value": 1}]}, {"points": [{"altitude": 1, "value": float("nan")}, {"altitude": 2, "value": 1}]},
                    {"points": [{"altitude": 1, "value": 1}] * 2}, dict(c, base=0), dict(c, gravity=-3), dict(c, points=c["points"] * 200)):
            self.assertIsNone(air.clean(bad), bad)

    def test_from_a_file(self):
        self.assertEqual(air.from_file("Server.json", json.dumps(C).encode())["name"], "Server")
        for top in ("", "pack/"):      # some data packs have a folder around them
            z = io.BytesIO()
            with zipfile.ZipFile(z, "w") as q:
                q.writestr(top + "data/x/dimension_physics/nether.json", json.dumps(dict(C, dimension="minecraft:the_nether", priority=99)))
                q.writestr(top + "data/x/dimension_physics/a.json", json.dumps(dict(C, base_pressure=0.7)))
            self.assertEqual(air.from_file("p.zip", z.getvalue())["base"], 0.7)
        for n, d in (("a.json", b"{}"), ("a.json", b"\xff\x00"), ("a.zip", b"no zip"), ("a.json", b"[" * 100000)):
            with self.assertRaises(ValueError):
                air.from_file(n, d)

    SNIP = '''"pressure_function": [
  { "altitude": -64.0,  "value": 1.161082, "slope": -0.001365 },
  { "altitude": 63.0,   "value": 1.0,      "slope": -0.001176 },
  { "altitude": 1000.0, "value": 0.0,      "slope": -0.004203 }
]'''

    def test_a_piece_as_people_copy_it(self):
        want = [(-64.0, 1.161082), (63.0, 1.0), (1000.0, 0.0)]
        k = self.SNIP.index("[")
        for t in (self.SNIP, self.SNIP + ",", "\ufeff" + self.SNIP, "```json\n" + self.SNIP + "\n```", self.SNIP[k:], self.SNIP[k + 1:-1], "{" + self.SNIP + "}", '"base_pressure": 1.0,\n' + self.SNIP + ",\n", self.SNIP.replace("},\n]", "}\n]").replace(" }\n]", " },\n]")):
            c = air.from_file("Your curve.json", t.encode())
            self.assertEqual([(q["altitude"], q["value"]) for q in c["points"]], want, t)
        for t in ("", "hello", '"pressure_function": [', '"pressure_function": []', '"altitude": 3'):
            with self.assertRaises(ValueError):
                air.from_file("x.json", t.encode())

    def test_put(self):
        dp = self.w / "datapacks"
        c = air.from_file("a.json", self.SNIP.encode())
        self.assertTrue(air.put(self.w, c))
        self.assertEqual(air.of(self.src)["points"], c["points"])
        self.assertTrue(air.put(self.w, dict(c, points=c["points"][1:])))
        self.assertEqual(len(air.of(self.src)["points"]), 2)
        self.assertEqual([p.name for p in dp.iterdir()], ["protopilot_air"])
        self.assertFalse(air.put(self.w, None))      # back to normal: nothing is left behind
        self.assertIsNone(air.of(self.src))
        self.assertEqual(list(dp.iterdir()), [])
        # a pack of somebody else with a high priority stays, and ours wins; normal air then has to be written down
        self.pack("theirs", dict(C, priority=50))
        air.put(self.w, c)
        self.assertEqual(air.of(self.src)["points"], c["points"])
        self.assertTrue(air.put(self.w, None))
        self.assertIsNone(air.of(self.src))
        self.assertFalse(air.put(self.w, air.clean(dict(C, points=C["pressure_function"], gravity=11))))      # what theirs says already
        self.assertEqual([p.name for p in dp.iterdir()], ["theirs"])
        # a folder of that name that is not ours is left alone
        (dp / "protopilot_air").mkdir()
        (dp / "protopilot_air" / "mine.txt").write_text("x")
        air.put(self.w, c)
        self.assertEqual(sorted(p.name for p in dp.iterdir()), ["protopilot_air", "protopilot_air_2", "theirs"])
        air.put(self.w, air.clean(dict(C, points=C["pressure_function"], gravity=11)))
        self.assertEqual((dp / "protopilot_air" / "mine.txt").read_text(), "x")
        with self.assertRaises(ValueError):
            air.put(self.w / "no", c)

    def test_worlds(self):
        self.pack("a", C)
        L = air.worlds([{"path": "G", "worlds": [{"name": "W", "path": str(self.w)}, {"name": "gone", "path": str(self.w) + "x"}]}])
        self.assertEqual([(w["name"], w["air"] is not None) for w in L], [("W", True), ("gone", False)])
        self.assertEqual(air.shares(None)[2], [320, 0, 0])


if __name__ == "__main__":
    unittest.main()
