"""python3 -m unittest discover -s tests      (from suite/app). Real material is only read; worlds are made up in a temporary folder."""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import APP, SCHEM, WORLD, Client  # noqa: E402
from ppsuite import after, bundle, check, craft, hoversim, install, scene, settings, store, understand, words, worker  # noqa: E402
from ppimport import reader, tune  # noqa: E402

LUA = shutil.which("lua5.4") or shutil.which("lua")


def setUpModule():
    for n in ("install", "bundle", "server", "craft", "hoversim", "check"):
        p = APP / "ppsuite" / (n + ".py")
        print("%s %s" % (hashlib.md5(p.read_bytes()).hexdigest()[:8], p.name), file=sys.stderr)


def world(d, computer=3, files=None):
    w = Path(d) / "saves" / "My World"
    c = w / "computercraft" / "computer" / str(computer)
    c.mkdir(parents=True)
    (w / "level.dat").write_bytes(b"x")
    (w / "session.lock").write_text("\u2603", encoding="utf-8")
    for n, t in (files or {}).items():
        (c / n).write_text(t)
    return w, c


def snap(d):
    return {p.relative_to(d).as_posix(): p.read_bytes() for p in Path(d).rglob("*") if p.is_file()}


class Hold:
    """Another process holds the lock, as the game does"""
    def __init__(self, w):
        self.p = subprocess.Popen([sys.executable, "-c", "import fcntl,sys\nf=open(sys.argv[1],'r+b')\nfcntl.lockf(f,fcntl.LOCK_EX)\nprint('ok',flush=True)\nsys.stdin.read()", str(w / "session.lock")], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.p.stdout.readline()

    def end(self):
        self.p.communicate(b"")


class TestInstall(unittest.TestCase):
    NEW = {"fms.lua": b"new", "startup.lua": b"go", "aircraft.txt": b"{}"}

    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.w, self.c = world(self.d, files={"fms.lua": "old", "lperf.txt": "learned", "airports.txt": "keep me", "mine.lua": "own"})
        self.src = {"kind": "sublevel", "path": str(self.w), "id": "a"}

    def test_install_and_undo(self):
        was = snap(self.w)
        p = install.plan(self.src, 3, self.NEW)
        self.assertEqual((p["way"], p["forget"]), ("direct", ["lperf.txt"]))
        self.assertEqual({f["name"]: f["state"] for f in p["files"]}, {"fms.lua": "replace", "startup.lua": "new", "aircraft.txt": "new"})
        self.assertEqual(snap(self.w), was, "looking must not change anything")
        r = install.install(p, self.NEW)
        now = snap(self.c)
        self.assertEqual(now, {"fms.lua": b"new", "startup.lua": b"go", "aircraft.txt": b"{}", "airports.txt": b"keep me", "mine.lua": b"own"})
        self.assertEqual((Path(r["backup"]) / "computer" / "lperf.txt").read_text(), "learned")
        self.assertNotIn(str(self.w), r["backup"])
        install.undo(r["backup"])
        self.assertEqual(snap(self.w), was)

    @unittest.skipIf(os.name == "nt", "POSIX locks")
    def test_open_world_is_never_touched(self):
        p = install.plan(self.src, 3, self.NEW)      # closed while looking, opened before writing
        was, h = snap(self.w), Hold(self.w)
        try:
            self.assertEqual(install.in_use(self.w), "open")
            self.assertEqual(install.plan(self.src, 3, self.NEW)["way"], "open")
            with self.assertRaises(install.InstallError):
                install.install(p, self.NEW)
            self.assertEqual(snap(self.w), was)
        finally:
            h.end()
        self.assertEqual(install.in_use(self.w), "free")

    def test_changed_since_the_player_looked(self):
        p = install.plan(self.src, 3, self.NEW)
        (self.c / "startup.lua").write_text("mine")
        with self.assertRaises(install.InstallError):
            install.install(p, self.NEW)
        self.assertEqual((self.c / "startup.lua").read_text(), "mine")

    def test_half_an_install_is_taken_back(self):
        p, was, real = install.plan(self.src, 3, self.NEW), snap(self.c), os.replace
        n = []

        def broken(a, b):
            n.append(b)
            if len(n) == 2:
                raise OSError(28, "No space left on device")
            return real(a, b)
        os.replace = broken
        try:
            with self.assertRaises(install.InstallError):
                install.install(p, self.NEW)
        finally:
            os.replace = real
        self.assertEqual(snap(self.c), was)

    def test_no_way_out_of_the_folder(self):
        for n in ("../../../x.lua", "/../x"):
            with self.assertRaises(Exception):
                f = {n: b"x"}
                install.install(install.plan(self.src, 3, f), f)
        self.assertFalse((self.w / "x.lua").exists())

    def test_full_computer_and_schematic(self):
        self.assertEqual(install.plan(self.src, 3, {"a.lua": b"x" * 990000})["way"], "file")
        self.assertEqual(install.plan({"kind": "schematic", "path": "x.nbt"}, 3, self.NEW)["way"], "file")
        self.assertEqual(install.plan(self.src, None, self.NEW)["way"], "file")

    def test_the_old_recording_makes_room(self):
        """As the one file does in the game. Only when it is needed, and the backup has it"""
        (self.c / "log.csv").write_bytes(b"r" * 300000)
        small = install.plan(self.src, 3, self.NEW)
        self.assertEqual((small["way"], small["forget"]), ("direct", ["lperf.txt"]))
        F = dict(self.NEW, **{"mcdu.lua": b"m" * 800000})
        was, p = snap(self.w), install.plan(self.src, 3, F)
        self.assertEqual((p["way"], p["forget"]), ("direct", ["log.csv", "lperf.txt"]))
        r = install.install(p, F)
        self.assertFalse((self.c / "log.csv").exists())
        install.undo(r["backup"])
        self.assertEqual(snap(self.w), was)
        (self.c / "music.txt").write_bytes(b"x" * 400000)
        p = install.plan(self.src, 3, F)
        self.assertEqual(p["way"], "file")
        self.assertIn("The biggest are music.txt (400 KB).", p["why"])

    def test_only_own_backups(self):
        with self.assertRaises(install.InstallError):
            install.undo(str(self.c))


@unittest.skipUnless(LUA, "no Lua")
class TestOneFile(unittest.TestCase):
    FILES = {"startup.lua": b"print(1)\n" * 50, "fms.lua": bytes(range(256)) * 40 + b"]==] ]===]" + os.urandom(3000), "aircraft.txt": "{ name = \"\u00e9\" }".encode(), "empty.txt": b""}

    def run_it(self, data, have=None, free="1000000"):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        for n, t in (have or {}).items():
            (Path(d) / n).write_bytes(t)
        (Path(d) / "protopilot.lua").write_bytes(data)
        r = subprocess.run([LUA, str(Path(__file__).with_name("cc_mock.lua")), d, "protopilot.lua", free], capture_output=True, text=True, timeout=60)
        return snap(d), r.stdout + r.stderr

    def test_unpacks_to_the_same_bytes(self):
        now, say = self.run_it(bundle.make("Test", self.FILES, install.OLD), {"lperf.txt": b"old", "airports.txt": b"keep"})
        self.assertEqual(now, dict(self.FILES, **{"airports.txt": b"keep"}), say)
        self.assertIn("REBOOT", say)

    def test_damaged_file_changes_nothing(self):
        good = bundle.make("Test", self.FILES, install.OLD)
        for at in range(300, 2600, 230):      # at several places: one damaged byte alone may also be noticed by its length, and then the sum is not tested
            b = bytearray(good)
            b[-at] ^= 0x55
            now, say = self.run_it(bytes(b), {"fms.lua": b"old", "lperf.txt": b"old"})
            self.assertEqual((now["fms.lua"], now["lperf.txt"]), (b"old", b"old"), say)
            self.assertNotIn("REBOOT", say)

    def test_full_computer_says_so(self):
        now, say = self.run_it(bundle.make("Test", self.FILES, install.OLD), {"fms.lua": b"old"}, "100")
        self.assertIn("too full", say)
        self.assertEqual(now["fms.lua"], b"old")

    def test_real_programs_fit(self):
        from ppimport import app_output
        F = app_output.computer_files({"/aircraft.txt": "{}"})
        self.assertLess(len(bundle.make("X", F, install.OLD)), app_output.UPLOAD_MAX)

    def test_plane_and_hover_in_one_fit(self):      # a VTOL that is also a complete plane carries both
        from ppimport import app_output
        from ppsuite import server
        task = type("J", (), {"result": {"program": "both", "files": {"/aircraft.txt": "{}", "/craft.txt": "{}"}}})()
        F = server.App.files(None, task)
        for n in ("fms.lua", "mcdu.lua", "hover.lua", "pp_vert.lua", "setup.lua", "aircraft.txt", "craft.txt"):
            self.assertIn(n, F)
        self.assertLess(sum(map(len, F.values())), 900_000)      # of 1 000 000: it still has to learn and to write logs
        self.assertLess(len(bundle.make("X", F, install.OLD)), app_output.UPLOAD_MAX)

    def test_only_what_it_needs(self):
        from ppimport import app_output
        plane = app_output.computer_files({"/aircraft.txt": "{}"})
        self.assertNotIn("hover.lua", plane)
        self.assertNotIn("pp_vert.lua", plane)
        gone = install.others(plane)
        self.assertIn("hover.lua", gone)
        self.assertIn("pp_vert.lua", gone)
        self.assertNotIn("fms.lua", gone)
        self.assertNotIn("pp_fuel.lua", gone)      # the player's own

    def test_a_packed_program_is_the_same(self):      # setup.lua: kept small on the computer, unpacks itself
        import random
        from ppimport import app_output
        F = app_output.computer_files({"/aircraft.txt": "{}"})
        ran = b"local a = ...; print('ran', a) -- " + bytes(random.Random(1).choices(b"ab ]=[x", k=30000))
        T = """colors = setmetatable({}, { __index = function() return 1 end }); term = {}; write = function() end; shell = { getRunningProgram = function() return arg[1] end }
        fs = { exists = function() return true end, open = function(p) local h = io.open(p, "rb"); return { readAll = function() return h:read("a") end, close = function() h:close() end } end }
        os.queueEvent, os.pullEvent = function() end, function() end
        if arg[2] then load = function(t) return function() local h = io.open(arg[2], "wb"); h:write(t); h:close() end end end
        assert(loadfile(arg[1]))("check")"""
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "t.lua").write_text(T)
            for text in (F["setup.lua"], ran):
                small = bundle.packed("setup.lua", text)
                self.assertLess(len(small), len(text))
                (d / "setup.lua").write_bytes(small)
                subprocess.run([LUA, "t.lua", "setup.lua", "out"], cwd=d, check=True, timeout=60)
                self.assertEqual((d / "out").read_bytes(), text)
            self.assertIn("ran\tcheck", subprocess.run([LUA, "t.lua", "setup.lua"], cwd=d, capture_output=True, text=True, timeout=60).stdout)
            # an add-on: the flight program loads it, so it finds itself, says nothing and waits for no event
            A = """fs = { exists = function() return true end, open = function(p) assert(p == arg[1]); local h = assert(io.open("." .. p, "rb")); return { readAll = function() return h:read("a") end, close = function() h:close() end } end }
            term, print, write, shell = {}, nil, nil, nil; os.queueEvent, os.pullEvent = nil, nil
            load = function(t, n) assert(n == "@" .. arg[1]:sub(2)); return function() local h = io.open("out", "wb"); h:write(t); h:close(); return "module" end end
            assert(loadfile("." .. arg[1]))()"""
            (d / "a.lua").write_text(A)
            F.update({n: q.read_bytes() for n, q in hoversim.core().items()})
            for n in bundle.PARTS + bundle.BOTH:
                (d / n).write_bytes(bundle.packed(n, F[n]))
                if (d / n).read_bytes() != F[n]:
                    subprocess.run([LUA, "a.lua", "/" + n], cwd=d, check=True, timeout=60)
                    self.assertEqual((d / "out").read_bytes(), F[n], n)
        self.assertEqual(bundle.packed("x.lua", b"print(1)"), b"print(1)")
        F = app_output.computer_files({"/aircraft.txt": "{}"})
        room = 1000000 - sum(max(len(v), 500) for v in dict(F, **{n: bundle.packed(n, F[n]) for n in ("setup.lua", "clone.lua") + bundle.PARTS}).values())
        self.assertGreater(room, 60000, "the aircraft must have room for what it learns")


class TestServer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.c = Client()

    @classmethod
    def tearDownClass(cls):
        cls.c.close()

    def test_only_the_own_page(self):
        c, J = self.c, {"Content-Type": "application/json"}
        own = {"Origin": "http://" + c.host}
        self.assertEqual(c.raw("GET", c.base)[0], 200)
        self.assertNotEqual(c.raw("GET", "/wrong/")[0], 200)
        self.assertNotEqual(c.raw("GET", "/")[0], 200)
        self.assertEqual(c.raw("POST", c.base + "api/places", "{}", {**J, **own})[0], 200)
        for h in ({"Origin": "http://evil.example"}, {"Host": "evil.example", **own}):
            self.assertEqual(c.raw("POST", c.base + "api/places", "{}", {**J, **h})[0], 403, h)
            self.assertEqual(c.raw("POST", c.base + "upload", b"x", {"Content-Type": "application/octet-stream", "X-Name": "a.nbt", **h})[0], 403, h)
        self.assertEqual(c.raw("POST", c.base + "api/places", "{}", {"Content-Type": "text/plain", **own})[0], 400)
        self.assertIn("script-src 'self'", c.raw("GET", c.base)[1]["Content-Security-Policy"])

    def test_no_other_files(self):
        for p in ("../ppsuite/server.py", "%2e%2e/protopilot_app.py", "../../README.md", "get/x", "api/places"):
            self.assertEqual(self.c.raw("GET", self.c.base + p)[0], 404, p)

    def test_nothing_from_the_network_in_the_page(self):
        for p in (APP / "web").iterdir():
            t = p.read_text(encoding="utf-8").replace("http://www.w3.org/", "")
            self.assertNotRegex(t, r"https?://", p.name)

    def test_upload(self):
        c = self.c
        h = {"Content-Type": "application/octet-stream", "Origin": "http://" + c.host}
        self.assertEqual(c.raw("POST", c.base + "upload", b"x", {**h, "X-Name": "a.exe"})[0], 400)
        s, _, d = c.raw("POST", c.base + "upload", b"x", {**h, "X-Name": "..%2F..%2Fa.nbt"})
        p = Path(json.loads(d)["path"])
        self.assertEqual((s, p.name, p.parent.parent), (200, "a.nbt", c.app.tmp))
        a, _ = c.wait(c.post("list", path=str(p)))      # rubbish: said in words, the program lives on
        self.assertTrue(a["state"] == "error" or a["sources"][0]["error"], a)

    def test_install_needs_a_yes_and_a_plan(self):
        self.assertEqual(self.c.post("install", plan="x")["_status"], 400)
        self.assertEqual(self.c.post("install", plan="x", yes=True)["_status"], 400)
        self.assertEqual(self.c.post("undo", backup="/etc")["_status"], 400)

    def test_after_long_takeoff(self):
        T = "{ to = { %d, 300 } }"
        r = after.look({"lperf.txt": T % 851}, {"takeoffRun": 289})
        self.assertIn("851 blocks instead of 289", r["advice"][0]["text"])
        self.assertFalse([a for a in r["advice"] if a["light"] == "green"])
        self.assertEqual("green", after.look({"lperf.txt": T % 320}, {"takeoffRun": 289})["advice"][0]["light"])

    def test_after_with_files(self):
        r, _ = self.c.wait(self.c.post("after", files={"logbook.txt": "{ { sink = 3.4, side = 1, dest = \"A\" }, { sink = 3.1, side = -8, dest = \"B\" } }"}))
        self.assertEqual(r["result"]["advice"][0]["change"], {"dVapp": 3})
        self.assertEqual(self.c.post("after", files={"passwords.txt": "x"})["_status"], 400)


class TestWords(unittest.TestCase):
    def test_settings(self):
        S = settings.clean({"style": 9, "cruise": "abc", "line": 350, "runway": float("nan")})
        self.assertEqual((S["style"], S["cruise"], S["line"], S["runway"]), (2, None, 350, None))
        self.assertIn("top = 350", settings.world_files(S)["/terrain.txt"])
        self.assertEqual(settings.plane_fly(settings.clean({})), {})

    def test_corrections_are_cleaned(self):
        f = store.clean_fix({"forward": "up", "kind": "heli", "parts": {"1,2,3": {"ignore": True, "max": -4, "evil": 1}, "x": {"ignore": True}, "4,5,6": {"max": 1e99}}})
        self.assertEqual(f, {"kind": "heli", "parts": {"1,2,3": {"ignore": True}}})

    def test_recording(self):
        row = lambda t, y, p: ",".join(["%.2f" % t, "AIR", "LNAV", "VNAV", "0", "%.1f" % y, "%.1f" % (-60 * t), "60", "0", "0", "1", "0", "0", "0", "80", "0", "0", "0", "1", "0", "0", "0", "0", "%.1f" % p, "0", "0", "0", "0", "60", "200", "0.05", "0.6", "0", "500", "0", "0", "CRZ"])
        log = "\n".join(row(i * 0.1, 200 + 14 * (i // 40 % 2 * 2 - 1), 0) for i in range(900))
        r = after.look({"log.csv": log, "terrain.txt": "{ top = 190 }"}, {"maxSpeed": 70})
        self.assertTrue(any(a["change"] == {"style": -1} for a in r["advice"]), r["advice"])
        self.assertTrue(any("below your terrain line" in a["text"] for a in r["advice"]))
        self.assertGreater(len(r["track"]), 100)


def acts(places, F, **k):
    return [dict({"id": "rotor%d" % i, "at": [i, 0, 0], "type": "aeronautics:propeller_bearing", "pos": list(p), "dir": [0, 0, 1], "max": F, "min": 0, "pexp": 1, "vdep": 36, "tilt": None, "gyro": False, "ctl": {"per": "c", "call": "setTargetSpeed", "pos": [i, 9, 9]}, "ctlBy": "speed controller", "steps": 0, "sure": True, "rpm": 256, "sails": 9, "short": None, "engines": []}, **k) for i, p in enumerate(places)]


class TestJudge(unittest.TestCase):
    def test_a_landing_elsewhere_is_no_success(self):
        r = hoversim.Flight.__new__(hoversim.Flight)
        for d, good in (({"result": "OK", "off": "0.8", "sink": "0.5"}, True), ({"result": "OK", "off": "253", "sink": "0.5", "say1": "9:LOW POWER"}, False), ({"result": "OK", "off": "1", "sink": "4"}, False), ({"result": "OK"}, False), ({"result": "CRASH", "why": "turned over"}, False)):
            r.d = d
            self.assertEqual(hoversim.judge(r)[0], good, d)


class TestChecks(unittest.TestCase):
    A = {"mass": 100.0, "inertia": [500, 900, 500], "computer": {"id": 1, "pos": [0, 0, 0], "advanced": True}, "monitors": [1]}
    R = {"levF": 0, "gasF": 0, "levitite": 0, "balloons": [], "drag": {"f": 5, "r": 5, "u": 5}, "wingSpeed": None}

    def light(self, kind, L, key):
        return {c["key"]: c["light"] for c in check.hover(self.A, dict(self.R, kind=kind, acts=L))[0]}.get(key)

    def test_quad(self):
        four = [(5, 5, 1), (5, -5, 1), (-5, 5, 1), (-5, -5, 1)]
        self.assertEqual(self.light("multi", acts(four, 600), "hover"), "green")
        self.assertEqual(self.light("multi", acts(four, 250), "hover"), "red")
        self.assertEqual(self.light("multi", acts(four, 600), "balance"), "green")
        self.assertEqual(self.light("multi", acts([(p[0] + 7, p[1], 1) for p in four], 600), "balance"), "red")
        self.assertEqual(self.light("multi", acts(four, 600, ctl=None), "control"), "red")

    def test_height_needed(self):
        L = acts([(5, 5, 1), (5, -5, 1), (-5, 5, 1), (-5, -5, 1)], 600)
        self.assertEqual({c["key"]: c["light"] for c in check.hover(self.A, dict(self.R, kind="multi", acts=L), line=350)[0]}["height"], "yellow")


@unittest.skipUnless(SCHEM.is_dir(), "the real schematics are not here")
class TestReal(unittest.TestCase):
    KIND = {"ari_4_helicopter_by_ryukireii": "heli", "ch_condor_1": "heli", "quad_copta": "multi", "kai_7_5_by_ryukireii_1": "vtol", "la_orca_10_0": "airship", "the_ulysses_iv": "airship", "eeeesu57": "plane"}

    def load(self, n):
        return understand.everything(reader.list_sources(str(SCHEM / (n + ".nbt")))[0])

    def test_kinds(self):
        for n, k in self.KIND.items():
            if (SCHEM / (n + ".nbt")).is_file():
                with self.subTest(n):
                    v, m, A, R = self.load(n)
                    self.assertEqual(v["kind"], k)
                    json.dumps(v, allow_nan=False)
                    at = {tuple(c) for c in scene.cells(m)}
                    for p in v["parts"]:
                        self.assertTrue(set(map(tuple, p["cells"])) & at or not p["cells"], (n, p["id"]))

    def test_corrections(self):
        s = reader.list_sources(str(SCHEM / "quad_copta.nbt"))[0]
        v, m, A, R = understand.everything(s)
        k = ",".join(map(str, R["acts"][0]["at"]))
        R2 = understand.everything(s, {"kind": "heli", "parts": {k: {"max": 5000, "flip": True}}})[3]
        self.assertEqual((R2["kind"], R2["acts"][0]["max"], R2["acts"][0]["dir"][2]), ("heli", 5000, -R["acts"][0]["dir"][2]))
        self.assertTrue(understand.everything(s, {"parts": {k: {"ignore": True}}})[3]["acts"][0]["off"])

    @unittest.skipUnless(hoversim.folder() and (hoversim.folder() / "sim.lua").is_file() and hoversim.lua_exe(), "suite/hover or Lua is not here")
    def test_quad_flies_in_the_simulator(self):
        c = Client()
        self.addCleanup(c.close)
        j, a, _ = c.open(SCHEM / "quad_copta.nbt")
        r, _ = c.wait(c.post("tune", open=j, settings={}))      # as it is: clutches, all or nothing
        self.assertEqual((r["view"]["verdict"]["level"], r["view"]["todo"][0]["key"]), ("bad", "control"))
        j, a, _ = c.open(SCHEM / "quad_copta.nbt", fix=self.own_controllers("quad_copta"))      # the cure that the program names: a speed controller for each
        t = c.post("tune", open=j, settings={})
        r, ev = c.wait(t)
        self.assertEqual(r["view"]["flights"][0]["good"], True, r["view"]["flights"])
        pts = [p for e in ev if e["ev"] == "track" for p in e["points"]]
        self.assertGreater(max(p[2] for p in pts), 80)
        self.assertEqual(c.post("plan", job=t["job"])["way"], "file")
        of = c.post("onefile", job=t["job"])
        self.assertEqual(of["_status"], 200, of)
        self.assertIn(b"/craft.txt", c.raw("GET", c.base + of["get"])[2])

    def own_controllers(self, n, only=lambda a: True):
        R = self.load(n)[3]
        return {"parts": {",".join(map(str, a["at"])): {"ctl": {"per": "Create_RotationSpeedController_%d" % i, "call": "setTargetSpeed", "lo": 0, "hi": 256, "unit": "rpm"}} for i, a in enumerate(R["acts"]) if only(a)}}

    def test_wheels_and_typewriter_reach_the_craft_file(self):
        """MANUAL reads the typewriter through the router, runways need the number of wheels"""
        v, m, A, R = self.load("quad_copta")
        C, _ = hoversim.prepare(R, A, m)
        self.assertNotIn("wheels", C)
        self.assertNotIn("typewriter", C)
        m2 = dict(m, palette=list(m["palette"]) + [{"name": "offroad:wheel_mount", "props": {}}])
        m2["blocks"] = list(m["blocks"]) + [[90 + i, 0, 0, len(m["palette"])] for i in range(4)]
        A2 = dict(A, typewriters=[[30, 5, 5], [12, 6, 7]], frame={"real": True, "router": [10, 5, 5], "facing": "north"})
        C, _ = hoversim.prepare(R, A2, m2)
        self.assertEqual(C["wheels"], 4)
        self.assertEqual(sorted(map(abs, C["typewriter"])), [1, 2, 2])      # the nearer one, seen from the router

    def test_the_hover_program_brings_voice_and_display(self):
        self.assertLessEqual({"hoverparts.lua", "pp_voice.lua", "pp_voice.dat", "pp_hud.lua"}, set(hoversim.program()))
        self.assertLess(sum(p.stat().st_size for p in hoversim.program().values()), 640000)      # the computer has 1 MB

    def test_without_lua(self):
        was, hoversim.lua_exe = hoversim.lua_exe, lambda: None
        try:
            v, m, A, R = self.load("quad_copta")
            C, w = hoversim.prepare(R, A, m)
            r = hoversim.run(C, settings.clean({}), lambda *a: None, None, lambda: False)
            self.assertEqual((r["verdict"]["level"], r["flights"]), ("careful", []))
        finally:
            hoversim.lua_exe = was


CAN_FLY = bool(hoversim.folder() and (hoversim.folder() / "sim.lua").is_file() and hoversim.lua_exe())


def tuned(src, fix=None, **more):
    from ppsuite import worker
    return worker.tune(dict({"source": src, "fix": fix}, **more), lambda *a, **k: None, lambda: False)["view"]


@unittest.skipUnless(CAN_FLY, "suite/hover or Lua is not here")
class TestWarnings(unittest.TestCase):
    """What the flight program warns of must be seen, also when every flight went well: in plain words, with a cure"""
    def example(self, n):
        return reader.list_sources(str(Path(__file__).parent / "data" / ({"heli": "Scout Helicopter"}.get(n, "pp_" + n) + ".nbt")))[0]

    def test_green_but(self):
        V = tuned(self.example("vquad"))
        self.assertEqual(V["verdict"]["level"], "good")
        w = [f for f in V["findings"] if f.get("core")]
        self.assertEqual(len(w), 1)
        self.assertIn("may tip over", w[0]["text"])
        self.assertIn("Six engines", w[0]["fix"])
        c = {c["key"]: c for c in understand.everything(self.example("vquad"))[0]["cards"]}      # and step 3 says the same before any flight
        self.assertEqual((c["spare"]["light"], c["spare"]["text"], c["yaw"]["light"]), ("yellow", w[0]["text"], "green"))

    def test_smart_propellers_hold_it_level(self):
        """Step 3 said that nothing can correct a lean, and then it flew 5 of 5"""
        v = understand.everything(self.example("heli"))[0]
        self.assertEqual(v["verdict"]["light"], "green", [c for c in v["cards"] if c["light"] != "green"])

    def test_a_warning_that_nobody_translated_still_comes_through(self):
        C = {"act": [1]}
        was = hoversim.fly
        try:
            r = hoversim.Flight.__new__(hoversim.Flight)
            r.d, r.name = {"result": "OK", "off": "1", "sink": "1", "warn1": "SOMETHING NEW: LOOK OUT"}, "First flight"
            hoversim.fly = lambda *a, **k: [r]
            F = hoversim.run(C, settings.clean({}), lambda *a: None, None, lambda: False)["findings"]
        finally:
            hoversim.fly = was
        self.assertEqual([f["text"] for f in F], ["Something new: LOOK OUT."])


    def test_two_of_five_is_not_flying(self):
        def verdict(*good):
            L = []
            for i, g in enumerate(good):
                r = hoversim.Flight.__new__(hoversim.Flight)
                r.d, r.name = {"result": "OK", "off": "1" if g else "20", "sink": "1"}, hoversim.FLIGHTS[i][0]
                L.append(r)
            was, hoversim.fly = hoversim.fly, lambda *a, **k: L
            try:
                return hoversim.run({"act": [1]}, settings.clean({}), lambda *a: None, None, lambda: False)["verdict"]["level"]
            finally:
                hoversim.fly = was
        self.assertEqual([verdict(1, 1, 1, 1, 1), verdict(1, 1, 1, 0, 0), verdict(1, 1, 0, 0, 0), verdict(0, 1, 1, 1, 1)], ["good", "careful", "bad", "bad"])


class TestAgree(unittest.TestCase):
    """Two judges (the sums of this program and the flight program), one list"""
    def cards(self, **k):
        return [check.card(a, l, a, "my text", v, "my cure") for a, (l, v) in k.items()]

    def test_same_cause_once(self):
        C = check.agree(self.cards(hover=("green", 1), yaw=("red", "not separate"), computer=("red", None)), {"why": "CANNOT STEER: no way to turn or to move sideways. Add a side propeller at the nose or tail", "warn": []})
        self.assertEqual([(c["key"], c["light"], c["text"]) for c in C if c["light"] == "red"], [("yaw", "red", "my text"), ("computer", "red", "my text")])

    def test_what_only_the_flight_program_sees(self):
        C = check.agree(self.cards(computer=("red", None), hover=("green", 1), balance=("green", 1)), {"why": "NOSE HEAVY: the centre of mass is 2.5 blocks ahead of the lift, more than the engines can balance", "warn": ["NO SPARE LIFT: IF THE LIFT ENGINE FAILS IT CRASHES"]})
        self.assertEqual([(c["key"], c["light"]) for c in C], [("balance", "red"), ("computer", "red"), ("spare", "yellow"), ("hover", "green")])
        self.assertIn("2.5 blocks", C[0]["text"])
        self.assertIn("towards the tail", C[0]["fix"])

    def test_one_cure_for_two(self):
        C = check.agree(self.cards(forward=("red", "missing"), yaw=("red", "missing"), hover=("red", 1)), None)
        self.assertEqual([c["key"] for c in C], ["hover", "yaw"])
        self.assertIn("one left and one right", C[1]["fix"])

    def test_it_would_take_off(self):
        """The flight program can do it: then no red card may say that it is impossible"""
        C = check.agree(self.cards(tilt=("red", "missing"), control=("red", "missing")), {"why": None, "warn": []})
        self.assertEqual([(c["key"], c["light"]) for c in C], [("control", "red"), ("tilt", "yellow")])


@unittest.skipUnless(SCHEM.is_dir() and CAN_FLY, "the real schematics are not here")
class TestTruth(unittest.TestCase):
    """What is said about real aircraft against their blocks"""
    def src(self, n):
        return reader.list_sources(str(SCHEM / (n + ".nbt")))[0]

    def red(self, n):
        v = understand.everything(self.src(n))[0]
        keys = [c["key"] for c in v["cards"]]
        self.assertEqual(len(keys), len(set(keys)), keys)
        return [c["key"] for c in v["cards"] if c["light"] == "red"], {c["key"]: c for c in v["cards"]}

    def test_what_to_build(self):
        for n, want in (("ari_4_helicopter_by_ryukireii", ["computer"]), ("ch_condor_1", ["hover", "computer"]), ("rin_1_1a_tilt_rotor_by_ryukireii", ["forward", "computer"]), ("kai_7_5_by_ryukireii_1", ["yaw", "computer"]), ("the_ulysses_iv", ["yaw", "computer"]),
                        ("quad_copta", ["control", "computer"]), ("la_orca_10_0", [])):
            with self.subTest(n):
                self.assertEqual(self.red(n)[0], want)

    def test_step_4_says_the_same(self):
        for n in ("rin_1_1a_tilt_rotor_by_ryukireii", "kai_7_5_by_ryukireii_1", "the_ulysses_iv"):
            with self.subTest(n):
                red, C = self.red(n)
                V = tuned(self.src(n))
                self.assertEqual([(t["key"], t["text"], t["fix"]) for t in V["todo"]], [(k, C[k]["text"], C[k]["fix"]) for k in red])
                self.assertEqual((V["verdict"]["level"], V["findings"]), ("bad", []))

    def test_a_directional_gearshift_goes_both_ways(self):
        """ari: the tail propeller hangs on one with two redstone links. It was called "on or off", "only turns one way" """
        m, A = understand.load(self.src("ari_4_helicopter_by_ryukireii"))
        R = craft.recognise(m, A)
        a = R["acts"][0]
        self.assertEqual((a["at"], a["neg"]["pos"], a["min"], a["steps"]), ([1, 2, 7], [2, 2, 6], -a["max"], 1))
        self.assertNotEqual(a["ctl"]["link"], a["neg"]["link"])
        C, w = hoversim.prepare(R, A, m)
        q = next(q for q in C["act"] if q["id"] == a["id"])
        self.assertNotEqual(q["ctl"], q["neg"])
        self.assertEqual(len([x for x in w if x.startswith("Propeller 1 ")]), 2)

    def test_the_cures_fly(self):
        """What the list says must help. Built into the description, not into the blocks"""
        def controller(i):
            return {"per": "Create_RotationSpeedController_%d" % i, "call": "setTargetSpeed", "lo": -256, "hi": 256, "unit": "rpm"}

        def two(C, L):
            for i, r in enumerate((-4, 4)):
                C["act"].append({"id": "new%d" % i, "type": "create:x", "pos": {"f": 0, "r": r, "u": 0}, "dir": {"f": 1, "r": 0, "u": 0}, "max": 256, "min": -256, "pexp": 1, "vdep": 10, "tq": 0, "tau": 0.31, "steps": 0, "ctl": controller(90 + i)})

        def own(C, L):
            L["prop2"].pop("follow")
            L["prop2"]["ctl"] = controller(90)
        was, hoversim.FLIGHTS = hoversim.FLIGHTS, hoversim.FLIGHTS[:2]
        try:
            for n, f in (("rin_1_1a_tilt_rotor_by_ryukireii", two), ("kai_7_5_by_ryukireii_1", two), ("the_ulysses_iv", own)):
                with self.subTest(n):
                    m, A = understand.load(self.src(n))
                    R, S = craft.recognise(m, A), settings.clean({})
                    C = settings.craft_limits(hoversim.prepare(R, A, m)[0], S, R, A)
                    f(C, {a["id"]: a for a in C["act"]})
                    r = hoversim.run(C, S, lambda *a, **k: None, None, lambda: False)
                    self.assertEqual([x["result"] for x in r["flights"]], ["landed on its pad"] * 2)
        finally:
            hoversim.FLIGHTS = was

    def test_no_aircraft(self):
        for n, name in (("aaaship", "Boat or hovercraft"), ("small_boat_by_me", "Boat or hovercraft"), ("smallboatbymev2", "Boat or hovercraft"), ("ryujin_hovercraft_by_smokeyblade", "Boat or hovercraft"), ("monorailtrainv1", "Train"), ("stationpart3small", "Track or station"),
                        ("terraindeleter", "Machine"), ("bombo", "Not an aircraft?")):
            if (SCHEM / (n + ".nbt")).is_file():
                with self.subTest(n):
                    v = understand.everything(self.src(n))[0]
                    self.assertEqual((v["kindName"], v["verdict"]["light"], [c["light"] for c in v["cards"]]), (name, "gray", ["gray"]))
                    self.assertRaises(ValueError, tuned, self.src(n))
        v = understand.everything(self.src("small_boat_by_me"), {"kind": "airship"})[0]      # the player says that it shall fly
        self.assertEqual((v["kind"], v["thing"], v["cards"][0]["key"], v["cards"][0]["light"]), ("airship", None, "lift", "red"))


class TestMissing(unittest.TestCase):
    """What is not there yet, and where it can go"""
    @unittest.skipUnless(SCHEM.is_dir(), "no schematics here")
    def test_places_for_what_is_missing(self):
        n = 0
        for name in ("quad_copta", "su57", "pp_heli", "hayabusashinkansenv2"):
            f = SCHEM / (name + ".nbt")
            if not f.is_file():
                continue
            n += 1
            view, model, A, R = understand.everything(reader.list_sources(str(f))[0])
            miss, C = {m["key"]: m for m in view.get("missing") or []}, scene.cells(model)
            if name in ("pp_heli", "hayabusashinkansenv2"):      # it has all, or it is a train
                self.assertEqual(miss, {}, name)
                continue
            self.assertEqual(miss["computer"]["name"], "Advanced Computer")
            at = [tuple(m["at"]) for m in miss.values()]
            self.assertEqual(len(set(at)), len(at))
            for p in at:
                self.assertNotIn(p, C, "%s: that place is taken" % name)
                self.assertTrue(any((p[0] + d[0], p[1] + d[1], p[2] + d[2]) in C or (p[0] + d[0], p[1] + d[1], p[2] + d[2]) in at for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))), "%s: nothing to put it on" % name)
            c = next(c for c in view["cards"] if c["key"] == "computer")
            self.assertRegex(c["fix"], r"Advanced Computer \(mod CC: Tweaked\).*A free place is marked in the picture")
        self.assertTrue(n)

    @unittest.skipUnless(SCHEM and (SCHEM / "su57.nbt").is_file(), "no schematic here")
    def test_each_thing_is_said_once(self):
        view = understand.everything(reader.list_sources(str(SCHEM / "su57.nbt"))[0])[0]
        red = [c for c in view["cards"] if c["light"] == "red"]
        self.assertEqual(len({c["title"] for c in red}), len(red))
        for w in ("no elevator", "no ailerons", "no rudder", "no wheels"):
            self.assertLessEqual(sum(w in c["text"] for c in view["cards"]), 1, w)

    def test_quick_the_second_time(self):
        """Pictures and lists of schematics are kept until the file changes"""
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            for n in ("Scout Helicopter", "pp_vquad"):
                shutil.copyfile(APP / "tests" / "data" / (n + ".nbt"), d / (n + ".nbt"))

            def look():
                E = []
                reader._cache.clear()
                L = worker.do({"cmd": "list", "path": str(d)}, lambda *a, **k: None, lambda: False)["sources"]
                worker.do({"cmd": "thumbs", "sources": [[i, s] for i, s in enumerate(L)]}, lambda ev, **k: E.append(k), lambda: False)
                return L, sorted(E, key=lambda e: e["index"])
            a, load, calls = look(), understand.load, []
            understand.load = lambda *q: calls.append(q) or load(*q)
            try:
                self.assertEqual(json.dumps(look()), json.dumps(a))
                self.assertEqual(calls, [])
                shutil.copyfile(d / "pp_vquad.nbt", d / "Scout Helicopter.nbt")      # another aircraft under the same name
                os.utime(d / "Scout Helicopter.nbt", (2e9, 2e9))
                b = look()
                self.assertEqual(len(calls), 1)
                self.assertEqual(b[0][0]["blocks"], b[0][1]["blocks"])
            finally:
                understand.load = load

    def test_the_time_that_is_left(self):
        """It is known after a few flights, and it goes down with every flight"""
        w = tune.Work.__new__(tune.Work)
        w.pace0, w.want, w.cap = None, 34, None
        self.assertIsNone(w.left(1, 2.0))
        T = [w.left(n, 2.0 * n) for n in range(2, 35)]
        self.assertEqual((T[0], T[-1]), (64, 0))
        self.assertEqual(T, sorted(T, reverse=True))
        w.pace0 = 6.0
        self.assertEqual(w.left(0, 0), 204)      # from the last time
        self.assertLess(w.left(20, 40), 2.7 * 14)      # but what is measured now counts more


class TestSwivel(unittest.TestCase):
    """What turns a swivel bearing. Only a tilt adapter sets an angle"""
    def cells(self, turner, props):
        S = lambda n, **p: (n, p)
        return {(0, 0, 0): S("simulated:swivel_bearing", facing="east"), (0, 1, 0): S("create:cogwheel", axis="x"), (1, 1, 0): S(turner, **props), (2, 1, 0): S("create:shaft", axis="x"), (3, 1, 0): S("create:andesite_encased_shaft", axis="x")}

    def test_who_turns_it(self):
        from ppsuite import kinetics
        for block, props, kind in (("createpropulsion:tilt_adapter", {"axis": "x"}, "tilt adapter"), ("simulated:directional_gearshift", {"facing": "up", "axis_along_first": "true"}, "gearshift"), ("create:shaft", {"axis": "x"}, "shaft")):
            with self.subTest(block):
                self.assertEqual(kinetics.swivel_drive(self.cells(block, props), {}, (0, 0, 0))["kind"], kind)
        self.assertEqual(kinetics.swivel_drive({(0, 0, 0): ("simulated:swivel_bearing", {"facing": "east"})}, {}, (0, 0, 0))["kind"], "")


class TestAfterHovering(unittest.TestCase):
    LOG = """2026-12-22 22:09:43;5.2;TAKEOFF;7114;66;5291;TAKEOFF
2026-12-22 22:09:49;11.0;TUNE;7114;69;5291;FIRST FLIGHT: TEST MOVEMENTS
2026-12-22 22:10:00;22.1;AIR;7126;68;5307;%s
2026-12-22 22:11:59;141.3;PARKED;7114;66;5291;LANDED"""

    def test_the_log_of_the_real_game(self):
        r = after.look({"/hover_log.txt": self.LOG % "TEST MOVEMENTS DONE", "hover_tune.txt": "{ kF = 1.02, tuned = true, eta = { 1, 1, 1 } }"}, {})
        f = {x["name"]: x["value"] for x in r["facts"]}
        self.assertEqual((f["Ended with a landing"], f["Highest entry"], f["Lift it measured"]), ("1 of 1", "Y 69", "102 %"))
        self.assertEqual([a["light"] for a in r["advice"]], ["green"])

    def test_it_drifted_away(self):
        r = after.look({"hover_log.txt": self.LOG % "TEST MOVEMENTS STOPPED: LANDING"}, {})
        self.assertIn("step 2", r["advice"][0]["text"])
        r = after.look({"hover_log.txt": self.LOG % "TEST MOVEMENTS STOPPED"}, {})      # that was the pilot
        self.assertIn("let them finish", r["advice"][0]["text"])

    # Flights of the real program (hover.lua, its own H.writeLog) in its simulator: tests/data/hover_flights.json
    def flight(self, name, exp=None, **more):
        F = json.loads((Path(__file__).parent / "data" / "hover_flights.json").read_text(encoding="utf-8"))[name]
        r = after.look(dict(F, **more), exp or {})
        return {x["name"]: x for x in r["facts"]}, r["advice"]

    def test_real_flights(self):
        """name: how it ended, light of the first advice, words that must be in it"""
        for name, end, light, text in (("good", "landed", "green", "Nothing to change"), ("failed", "landed", "red", "stopped pushing"), ("fell", "engines switched off", "red", "tip over"), ("tips", "it did not get off the ground", "red", "tip over"),
                                       ("too_heavy", "it did not get off the ground", "red", "Full power did not lift it"), ("no_progress", "landed", "yellow", "did not get any closer"), ("stops_in_the_air", "the recording stops in the air", "yellow", "crashed"),
                                       ("stay_straight", "the recording stops in the air", "yellow", "crashed"), ("restart", "landed", "yellow", "started anew in the air"), ("restart_crash", "the recording stops in the air", "yellow", "crashed"), ("weak", "landed", "yellow", "62 %")):
            with self.subTest(name):
                f, a = self.flight(name)
                self.assertEqual((f["How it ended"]["value"], a[0]["light"]), (end, light))
                self.assertIn(text, a[0]["text"])
                for x in a:
                    self.assertNotRegex(x["text"].replace("REPEAT TEST FLIGHT", ""), r"[A-Z]{4,} [A-Z]{4,}|\.\.|None", "the capitals of the small screen")

    def test_refused(self):
        f, a = self.flight("refused")
        self.assertEqual((f["Last try"]["value"], len(a), a[0]["light"]), ("refused to take off", 1, "red"))
        self.assertIn("propellers that push forward", a[0]["text"])

    def test_landing_beside_the_pad(self):
        self.assertEqual(self.flight("good")[0]["Landed"]["value"], "on the pad B")
        f, a = self.flight("good", **{"hover_cfg.txt": "{ pads = { B = { x = 100, z = 40, y = 64 }, HOME = { x = 0, z = 0 } } }"})
        self.assertEqual(f["Landed"]["value"], "20 blocks from the pad B")
        self.assertIn("20 blocks beside the pad B", a[0]["text"])
        self.assertIn("from where it took off", self.flight("good", **{"hover_cfg.txt": ""})[0]["Landed"]["value"])

    def test_the_nozzles(self):
        f, a = self.flight("stay_straight")
        self.assertEqual(f["Nozzles"]["value"], "stay straight")
        self.assertTrue(any("began to spin" in x["text"] for x in a))

    def test_the_log_stops_and_the_computer_starts_again(self):
        """No LANDED, and then a fresh start: that was a crash"""
        F = json.loads((Path(__file__).parent / "data" / "hover_flights.json").read_text(encoding="utf-8"))["failed"]["hover_log.txt"].splitlines()
        i = next(i for i, l in enumerate(F) if "FAILED" in l)
        f, a = self.flight("failed", **{"hover_log.txt": "\n".join(F[:i + 1] + ["2026-12-23 05:00:00;0.1;PARKED;90;64;15;Protopilot hover H1.0 ready"])})
        self.assertEqual((f["How it ended"]["value"], a[0]["light"]), ("without a landing", "red"))
        self.assertIn("crashed", a[0]["text"])

    def test_only_the_last_flight_counts(self):
        F = json.loads((Path(__file__).parent / "data" / "hover_flights.json").read_text(encoding="utf-8"))
        r = after.look({"hover_log.old": F["too_heavy"]["hover_log.txt"], "hover_log.txt": F["good"]["hover_log.txt"]}, {})
        f = {x["name"]: x["value"] for x in r["facts"]}
        self.assertEqual((f["Flights in the recording"], f["Ended with a landing"], [a["light"] for a in r["advice"]]), ("2", "1 of 2", ["green"]))

    def test_other_weight(self):
        self.assertFalse([a for a in self.flight("good", {"weight": 302.5})[1] if "weighs" in a["text"]])
        self.assertTrue(any("weighs 21 % more" in a["text"] for a in self.flight("good", {"weight": 250})[1]))
        self.assertTrue(any("from another aircraft" in a["text"] for a in self.flight("good", {"weight": 5000})[1]))

    def test_never_flown(self):
        r = after.look({"hover_log.txt": "2026-12-23 05:00:00;0.1;PARKED;90;64;15;Protopilot hover H1.0 ready"}, {})
        self.assertIn("not tried to take off", r["advice"][0]["text"])

    def test_every_message_of_the_core_is_known(self):
        """hover.lua is still growing: each refusal and each warning in it must have its plain sentence here"""
        s = (hoversim.folder() / "hover.lua").read_text(encoding="utf-8")
        s = s[s.index("function H.caps"):]
        L = re.findall(r'why = (?:why or r\.oneWay and |fmt\()?"([A-Z][^"]+)"', s) + re.findall(r'warn\[#warn \+ 1\] = (?:fmt\()?"([A-Z][^"]+)"', s) + re.findall(r'H\.refuse\("([^"]+)"', s)
        self.assertGreater(len(L), 25)
        fill = lambda t: re.sub(r"%s", "NOSE", re.sub(r"%d|%\.1f", "12", t)).replace("%%", "%")
        for t in L:
            t = fill(t)
            if t.startswith("NO SPARE LIFT"):
                t += "THE LIFT ENGINE FAILS IT CRASHES"
            if t.startswith("WEAK"):
                t = t.replace("NOSE", "PITCH")
            if t.startswith("CANNOT HOLD"):
                t = t.replace("can NOSE", "can roll")
            if t.startswith("CANNOT TRAVEL") or t.startswith("NOT CONNECTED"):
                t += "a, b. Check their wires and modems"
            with self.subTest(t):
                self.assertTrue(words.core(t))

    def test_broken_lines(self):
        self.assertTrue(after.look({"hover_log.txt": "nonsense;1\n;;;;;;"}, {})["advice"])


class TestAir(unittest.TestCase):
    def test_a_world_with_its_own_air(self):
        """The curve of a data pack comes as {"altitude", "value", "slope"}: every aircraft that is no plane failed there (KeyError: 0)"""
        P = [{"altitude": 63.0, "value": 1.0, "slope": -0.0008}, {"altitude": 320.0, "value": 0.84}, {"altitude": 1000.0, "value": 0.0, "slope": -0.0004}]
        self.assertAlmostEqual(check.pressure(63, P), 1.0)
        self.assertAlmostEqual(check.pressure(320, P), 0.84)
        self.assertEqual(check.pressure(2000, P), 0.0)
        self.assertTrue(0.84 < check.pressure(200, P) < 1.0)


    def test_the_player_chooses_it_for_a_schematic(self):
        """A schematic does not say in which world it will fly: the air comes from the settings, and the page gets it from a file or a world"""
        high = {"name": "S", "base": 1, "gravity": 11, "points": [{"altitude": 63, "value": 1, "slope": -0.0008}, {"altitude": 320, "value": 0.84, "slope": -0.0005}, {"altitude": 1000, "value": 0, "slope": -0.001}]}
        self.assertEqual(settings.clean({"air": high})["air"]["points"][1]["value"], 0.84)
        self.assertIsNone(settings.clean({"air": {"points": "x"}})["air"])
        c = Client()
        try:
            with tempfile.TemporaryDirectory() as t:
                p = Path(t) / "server.json"
                p.write_text(json.dumps({"dimension": "minecraft:overworld", "pressure_function": high["points"]}))
                r = c.upload(p)
                self.assertEqual((r["_status"], r["own"], r["air"]["name"]), (200, True, "server"))
                p.write_text("{}")
                r = c.upload(p)
                self.assertEqual(r["_status"], 400)
                self.assertIn("no air pressure curve", r["error"])
            self.assertEqual(c.post("airs")["_status"], 200)
            # curves of the player, for all aircraft: no world is needed
            r = c.post("airkeep", air=high, name="Main")
            self.assertEqual([m["name"] for m in r["mine"]], ["Main"])
            self.assertEqual(r["mine"][0]["at"][2][1:], [84, 0])
            other = dict(high, points=high["points"][:2] + [{"altitude": 900, "value": 0, "slope": -0.001}])
            self.assertEqual([m["name"] for m in c.post("airkeep", air=other, name="Main")["mine"]], ["Main 2", "Main"])
            self.assertEqual([m["name"] for m in c.post("airkeep", air=high)["mine"]], ["Main", "Main 2"])      # the same again: no second one
            self.assertEqual([m["name"] for m in c.post("airkeep", air=high, name="Server")["mine"]], ["Server", "Main 2"])
            self.assertEqual([m["name"] for m in c.post("airdrop", name="Main 2")["mine"]], ["Server"])
            self.assertEqual([m["name"] for m in c.post("airs")["mine"]], ["Server"])
            self.assertEqual(c.post("airkeep", air={"points": "x"})["_status"], 400)
        finally:
            c.close()

    def test_it_changes_what_a_schematic_can_do(self):
        f = SCHEM / "airliner.nbt"
        if not f.is_file():
            self.skipTest("no schematics")
        src = reader.list_sources(str(f))[0] if hasattr(reader, "list_sources") else {"kind": "schematic", "path": str(f), "name": "a"}
        high = {"name": "S", "points": [{"altitude": 63, "value": 1, "slope": -0.0008}, {"altitude": 320, "value": 0.84, "slope": -0.0005}, {"altitude": 1000, "value": 0, "slope": -0.001}]}
        a, b = understand.everything(src)[0], understand.everything(src, air=settings.clean({"air": high})["air"])[0]
        self.assertIsNone(a["air"])
        self.assertEqual(b["air"]["at"][2][1:], [84, 0])


class TestMotors(unittest.TestCase):
    """The four small craft that flew in the real game: a computer sets the speed of Create's motors itself, whatever they are set to in the file"""

    def test_kinds_and_controls(self):
        from ppimport import analyze
        for name, kind, lifting in (("pquad", "multi", 4), ("vquad", "multi", 4), ("heli", "heli", 4), ("airship", "airship", 0)):
            with self.subTest(name):
                m = reader.load(reader.list_sources(str(Path(__file__).parent / "data" / ({"heli": "Scout Helicopter"}.get(name, "pp_" + name) + ".nbt")))[0])
                R = craft.recognise(m, analyze.analyze(m))
                self.assertEqual(R["kind"], kind)
                self.assertEqual(len([a for a in R["acts"] if a["dir"][2] > 0.7]), lifting)
                for a in R["acts"]:
                    if "propeller" in a["type"]:
                        self.assertEqual((a["max"], a["ctl"]["per"], a["ctl"]["call"], abs(a["ctl"]["hi"])), (256.0, "Create_CreativeMotor", "setGeneratedSpeed", 256))

    def test_which_way_they_push(self):
        """Against the blocks, not against the simulator (it believes the description): motor and propeller face the same way, then a NEGATIVE speed pushes that way (measured in the game)"""
        from ppimport import analyze, analyze_parts
        from ppimport.analyze_geo import DIR
        for name in ("pquad", "heli", "airship"):
            for nose in (None, "north", "east", "south", "west"):
                m = reader.load(reader.list_sources(str(Path(__file__).parent / "data" / ({"heli": "Scout Helicopter"}.get(name, "pp_" + name) + ".nbt")))[0])
                fix = {"forward": nose}; m["fix"] = {"forward": nose}
                A = analyze.analyze(m)
                turn = analyze_parts.frame(A["com"], A["forward"])[1]
                for a in craft.recognise(m, A, fix)["acts"]:
                    face = next(b for b in m["blocks"] if list(b[:3]) == list(a["at"]))
                    f = m["palette"][face[3]]["props"].get("facing")
                    if not f:
                        continue      # (a smart propeller stands on its motor, it has no facing)
                    with self.subTest("%s %s %s" % (name, nose, a["id"])):
                        along = sum(x * y for x, y in zip(turn(DIR[f]), a["dir"]))
                        self.assertAlmostEqual(abs(along), 1)
                        self.assertEqual(a["ctl"]["hi"], -256 if along > 0 else 256)

    @unittest.skipUnless(hoversim.lua_exe(), "needs Lua 5.4")
    def test_the_description_flies(self):
        """What the program writes about the four that fly in the real game must fly in the simulator too, also in the air of another server"""
        from ppimport import analyze
        air = [{"altitude": 63.0, "value": 1.0, "slope": -0.0006}, {"altitude": 320.0, "value": 0.84, "slope": -0.0009}, {"altitude": 635.0, "value": 0.0, "slope": -0.004}]
        for name in ("pquad", "vquad", "heli", "airship"):
            with self.subTest(name):
                m = reader.load(reader.list_sources(str(Path(__file__).parent / "data" / ({"heli": "Scout Helicopter"}.get(name, "pp_" + name) + ".nbt")))[0])
                A = analyze.analyze(m)
                fix = {"forward": "north"} if name == "airship" else None
                C, _ = hoversim.prepare(craft.recognise(m, A, fix), A, m)
                if name == "airship":      # both seen in the game: the balloon brakes high up (it leaned 30 degrees), and a small signal already gives much hot air (it shot up 30 blocks too high)
                    self.assertGreater(C["drag"]["pos"]["u"], 2)
                    self.assertAlmostEqual(C["lift"]["burn"][0]["cap"], 0.44, 2)
                r = hoversim.run(C, {"line": None}, lambda *a: None, lambda *a: None, lambda *a: False, air=air)
                said = [f["result"] for f in r["flights"]]
                self.assertTrue(r["flights"][0]["good"], said)
                self.assertGreaterEqual(sum(f["good"] for f in r["flights"]), 4, said)      # (in gusts the helicopter may come down a few blocks beside its pad)
                self.assertFalse([x for x in said if "landed" not in x], said)
                self.assertGreater(r["numbers"]["ceiling"], 400)




@unittest.skipUnless(WORLD.is_dir() and LUA, "set PP_WORLD to a COPY of a world with a plane")
class TestPlane(unittest.TestCase):
    """The way of a player with a plane in a closed world, over the server: look, tune with own wishes, install, put back"""
    def test_whole_way(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        w = Path(d) / "saves" / "World"
        shutil.copytree(WORLD, w)
        if (WORLD.parent.parent / "config").is_dir():      # the strength of the engines is a setting of the mod
            shutil.copytree(WORLD.parent.parent / "config", Path(d) / "config")
        c = Client()
        self.addCleanup(c.close)
        a, _ = c.wait(c.post("list", path=str(w)))
        j, o, S = c.open(w, max(range(len(a["sources"])), key=lambda i: a["sources"][i]["blocks"] or 0))
        self.assertEqual(o["view"]["kind"], "plane")
        n = sum(p["role"] == "engine" for p in o["view"]["parts"])
        e = next(p for p in o["view"]["parts"] if p["role"] == "engine")
        x, _ = c.wait(c.post("open", open=j, fix={"parts": {",".join(map(str, e["key"])): {"ignore": True}}}))
        self.assertLess(sum(p["role"] == "engine" and not p["off"] for p in x["view"]["parts"]), n)
        o2 = c.post("open", open=j, fix={})
        c.wait(o2)
        t = c.post("tune", open=o2["job"], settings={"style": -1, "cruise": 95, "line": 350, "runway": 900})
        r, ev = c.wait(t, 280)
        self.assertTrue(r["ok"], r["view"]["findings"])
        T, flown = [p for e in ev if e["ev"] == "track" for p in e["points"]], []
        for p in T:
            if not flown or p[0] < flown[-1][-1][0]:
                flown.append([])
            flown[-1].append(p)
        self.assertGreaterEqual(len(flown), 2)      # the tuner begins again when its first settings are not good enough; the flight above the line is the last
        self.assertGreater(min(p[2] for p in flown[-1] if p[8] == "CRZ"), 388)      # line 350 + 40
        p = c.post("plan", job=t["job"])
        self.assertEqual(p["way"], "direct", p)
        was = snap(w)
        i = c.post("install", plan=p["plan"], yes=True)
        self.assertEqual(i["_status"], 200, i)
        f = Path(i["folder"])
        self.assertRegex((f / "apset.txt").read_text(), r"vCrz = 95")
        self.assertRegex((f / "terrain.txt").read_text(), r"top = 350")
        self.assertTrue(i["folder"].startswith(d))
        self.assertEqual({k for k, v in snap(w).items() if was.get(k) != v and not k.startswith("computercraft/computer/%s/" % p["computer"])}, set())
        self.assertEqual(c.post("undo", backup=i["backup"])["_status"], 200)
        self.assertEqual(snap(w), was)


class Leftovers(unittest.TestCase):
    def test_sweep_takes_only_dead_ones(self):
        import subprocess, tempfile
        from unittest import mock
        from ppsuite import server
        with tempfile.TemporaryDirectory() as t:
            q = subprocess.Popen([sys.executable, "-c", "pass"]); q.wait()
            for n, pid in (("dead", q.pid), ("alive", os.getpid()), ("foreign", None)):
                d = Path(t) / ("protopilot-app-" + n); d.mkdir(); (d / "x").write_text("x")
                if pid:
                    (d / server.PID).write_text(str(pid))
            with mock.patch.object(tempfile, "gettempdir", lambda: t):
                server.sweep()
            left = sorted(p.name for p in Path(t).iterdir())
            self.assertEqual(left, sorted(["protopilot-app-alive", "protopilot-app-foreign"] + (["protopilot-app-dead"] if os.name == "nt" else [])))

    @unittest.skipIf(os.name == "nt" or not hasattr(os, "geteuid") or os.geteuid() == 0, "rights work differently here")
    def test_folder_without_the_right_to_read(self):
        import tempfile
        from ppimport import app_find, reader
        with tempfile.TemporaryDirectory() as t:
            w = Path(t) / "saves" / "World"; w.mkdir(parents=True); w.chmod(0)
            try:
                with self.assertRaises(ValueError) as e:
                    app_find.look(t)
                self.assertIn("not allowed to read", str(e.exception))
                self.assertIn("not allowed", reader.list_sources(str(w))[0]["error"])
            finally:
                w.chmod(0o755)


if __name__ == "__main__":
    unittest.main()
