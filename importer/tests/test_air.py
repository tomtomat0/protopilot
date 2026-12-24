import json, os, sys, tempfile, unittest, zipfile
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


if __name__ == "__main__":
    unittest.main()
