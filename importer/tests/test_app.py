"""Tests of the program itself (page, command line, saving) with small stand-ins for the parts that read, analyse and tune.
This file is also the stand-in: PPIMPORT_PARTS points to it, see ppimport/app_worker.py. Nothing opens a window, every server is stopped again."""
import contextlib
import http.client
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
ROOT = HERE.parent.parent
sys.path.insert(0, str(ROOT))


# ---------------------------------------------------------------- the stand-ins (forms as in CONTRACT.md)
def list_sources(path):
    if "damaged" in str(path):
        raise ValueError("This world cannot be read: the file is damaged.")
    mk = lambda i, kind, name: {"kind": kind, "path": str(path), "id": i, "name": name, "dim": "minecraft:overworld", "blocks": 60, "size": [21, 6, 15], "hint": "engines: 2"}
    return [mk("plane-1", "sublevel", "Test <Plane>"), mk("plane-2", "schematic", None), mk("broken", "schematic", "Broken"), mk("slow", "sublevel", "Slow"), mk("kill", "sublevel", "Kill"), mk("odd", "sublevel", "Odd"), mk("bad", "sublevel", "Bad")]


def load(source):
    if source["id"] == "broken":
        raise KeyError("Palette")
    pal = [{"name": "minecraft:white_wool", "props": {}}, {"name": "createpropulsion:thruster", "props": {}}, {"name": "computercraft:computer_advanced", "props": {}}, {"name": "minecraft:air", "props": {}}]
    b = [[x, 70, 0, 0] for x in range(100, 121)] + [[110, 71, z, 0] for z in range(-7, 8)] + [[118, 70, -1, 1], [118, 70, 1, 1], [104, 71, 0, 2], [0, 0, 0, 3]]
    return {"format": 1, "source": source, "palette": pal, "blocks": b, "be": {"104,71,0": {"id": "computercraft:computer_advanced", "ComputerId": 7}},
            "moving": [{"id": "m1", "type": "x", "anchor": [120, 71, 0], "pos": [], "axis": "z", "angle": None, "palette": [pal[0]], "blocks": [[120, 72, 0, 0], [120, 73, 0, 0]], "be": {}}], "saved": {}, "warnings": [], "notes": ["Read as saved."]}


def analyze(model):
    f = [{"level": "warn", "text": "The engine at 118, 70, 1 has no fuel.", "fix": "Fill its tank."}, {"level": "info", "text": "It has 2 engines.", "fix": None}]
    if model["source"]["id"] == "bad":
        f.append({"level": "error", "text": "There is no flap at the tail.", "fix": "Build one."})
    return {"format": 1, "source": model["source"], "mass": 60.0, "com": [110, 70, 0], "forward": "west", "size": {"span": 7}, "computer": {"pos": [104, 71, 0]},
            "profile": {"name": "TEST", "engines": [[1, 2, 3], [1, 2, 5]], "mainWheels": [[1, 1, 1]], "rrOff": [0, 0, 2], "mass": 60.0,
                        "surfaces": {"pitch": [{"1": 1, "2": 2, "3": 3, "pos": "up"}], "roll": [{"1": 1, "2": 2, "3": 9, "pos": "up"}] if model["source"]["id"] != "plane-2" else [], "yaw": []}},
            "unknown": [{"key": "wheelPark", "why": "Only the game knows it."}], "confidence": {"mass": 0.3}, "findings": f}


def tune(analysis, progress=None, stop=None):
    i = analysis["source"]["id"]
    if i == "kill":
        os._exit(9)
    print("a part that prints to the screen")
    if i == "slow":      # does not ask for stop at all, and has a helper program that must end as well
        p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
        progress("helper %d" % p.pid)
        time.sleep(60)
    progress(0.5, "Flight 1 of 2")
    progress({"done": 2, "total": 2, "text": "Flight 2 of 2"})
    files = {"/aircraft.txt": "{ name = \"TEST\" }\n", "/frame.txt": "{ k = 0 }\n"}
    if i == "odd":
        files = {"/../../evil.txt": "x"}
    return {"format": 1, "ok": i != "bad", "simModel": {}, "files": files, "numbers": {"liftoffSpeed": 41.26, "takeoffRun": 312, "climbRate": float("nan"), "wingLoad_deg": 3.0},
            "flights": [{"name": "Take off", "result": "ok", "numbers": {}}], "findings": [], "log": "fine"}


# ---------------------------------------------------------------- the tests
if __name__ != "ppimport_fake_parts":
    from ppimport import app_find, app_output, app_picture, app_report, app_view
    from ppimport.app_jobs import Job
    from ppimport.app_server import make


def alive(pid):
    try:
        os.kill(pid, 0)
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


class Base(unittest.TestCase):
    def setUp(self):
        os.environ["PPIMPORT_PARTS"] = str(HERE)
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(os.path.realpath(self.tmp.name))
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(os.environ.pop, "PPIMPORT_PARTS", None)


class PageTest(Base):
    def setUp(self):
        super().setUp()
        self.app, self.server, self.url = make(open_things=False)
        self.port = self.server.server_address[1]
        t = threading.Thread(target=self.server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
        t.start()

        def end():
            self.app.stop_all()
            self.server.shutdown()
            self.server.server_close()
            t.join(5)
        self.addCleanup(end)

    def raw(self, method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=20)
        try:
            c.request(method, path, body, headers or {})
            r = c.getresponse()
            return r.status, r.read(), dict(r.getheaders())
        finally:
            c.close()

    def ask(self, name, want=200, **q):
        code, body, _ = self.raw("POST", "/%s/api/%s" % (self.app.token, name), json.dumps(q), {"Content-Type": "application/json"})
        self.assertEqual(code, want, body)
        return json.loads(body)

    def follow(self, job, until=20):
        n, ev, end = 0, [], time.time() + until
        while time.time() < end:
            a = self.ask("job", job=job, after=n)
            n = a["next"]
            ev += a["events"]
            if a["state"] != "running":
                return a, ev
        self.fail("the job does not end")

    def listed(self):
        job = self.ask("list", path=str(self.dir))["job"]
        a, _ = self.follow(job)
        self.assertEqual(a["state"], "done", a)
        return job, {s["id"]: i for i, s in enumerate(a["sources"])}, a

    def test_page_and_protection(self):
        code, body, h = self.raw("GET", "/%s/" % self.app.token)
        self.assertEqual(code, 200)
        self.assertIn(b"Protopilot Import", body)
        self.assertIn("default-src 'none'", h["Content-Security-Policy"])
        for f in ("app.js", "style.css"):
            code, body, _ = self.raw("GET", "/%s/%s" % (self.app.token, f))
            self.assertEqual(code, 200)
            self.assertNotIn(b"http://", body)      # nothing from outside
            self.assertNotIn(b"https://", body)
        self.assertEqual(self.raw("GET", "/")[0], 404)
        self.assertEqual(self.raw("GET", "/wrong/")[0], 404)
        self.assertEqual(self.raw("GET", "/%s/../app_cli.py" % self.app.token)[0], 404)
        self.assertEqual(self.raw("GET", "/%s/" % self.app.token, headers={"Host": "evil.example:%d" % self.port})[0], 403)
        js = {"Content-Type": "application/json"}
        self.assertEqual(self.raw("POST", "/%s/api/places" % self.app.token, "{}", dict(js, Origin="http://evil.example"))[0], 403)
        self.assertEqual(self.raw("POST", "/%s/api/places" % self.app.token, "{}", {"Content-Type": "text/plain"})[0], 400)
        self.assertEqual(self.raw("POST", "/wrong/api/places", "{}", js)[0], 404)
        self.assertEqual(self.raw("POST", "/%s/api/places" % self.app.token, "[1]", js)[0], 500)
        self.ask("nothing", 404)
        self.ask("places")

    def test_whole_way(self):
        lst, at, a = self.listed()
        self.assertNotIn("path", a["sources"][0])
        pj = self.ask("pictures", list=lst, which=[at["plane-1"], at["broken"], at["plane-2"], 99])["job"]
        _, ev = self.follow(pj)
        pics = {e["index"]: e for e in ev}
        self.assertEqual(set(pics), {at["plane-1"], at["broken"], at["plane-2"]})      # the broken one did not stop the others
        self.assertIn("error", pics[at["broken"]])
        self.assertEqual(pics[at["plane-1"]]["size"], [21, 4, 15])
        job = self.ask("run", list=lst, index=at["plane-1"], flights=True)["job"]
        a, ev = self.follow(job)
        self.assertEqual(a["state"], "done", a)
        self.assertIn(0.5, [e.get("share") for e in ev])
        v = a["view"]
        self.assertEqual(v["verdict"]["level"], "careful")
        self.assertEqual(v["computer"], 7)
        eng = [f for f in v["findings"] if "fuel" in f["text"]][0]
        self.assertEqual([m["n"] for m in eng["marks"]], [1])
        self.assertEqual([n["label"] for n in v["numbers"]][:2], ["Takeoff speed", "Rolls before takeoff"])
        self.assertEqual(v["numbers"][0]["value"], "41")
        place = self.dir / "out" / "my plane"
        s = self.ask("save", job=job, path=str(place))
        self.assertEqual(s["path"], str(place))
        got = sorted(str(p.relative_to(place)) for p in place.rglob("*") if p.is_file())
        for f in ("INSTALL.txt", "report.html", "report.txt") + tuple(app_output.PARTS_DIR + "/" + f for f in ("aircraft.txt", "frame.txt", "fms.lua", "mcdu.lua", "setup.lua", "startup.lua")):
            self.assertIn(str(Path(f)), got)
        self.assertIn("setup check", s["install"])
        self.assertIn("number 7", s["install"])
        h = (place / "report.html").read_text(encoding="utf-8")
        self.assertIn("Test &lt;Plane&gt;" if v["name"].startswith("Test") else "TEST", h)
        self.assertNotIn("<script", h)
        again = self.ask("save", 400, job=job, path=str(place))      # never over something
        self.assertTrue(again["better"].endswith("my plane (2)"))
        self.assertEqual(list(place.parent.iterdir()), [place])      # nothing half finished lies around
        self.ask("open", 400, saved=s["saved"])      # with --no-browser no window opens

    def test_half_known_plane_gets_the_setup(self):
        """Without the wing flaps the file aircraft.txt must not get onto the computer: the autopilot would start and could not steer"""
        lst, at, _ = self.listed()
        job = self.ask("run", list=lst, index=at["plane-2"])["job"]
        a, _ = self.follow(job)
        self.assertFalse(a["view"]["ready"])
        s = self.ask("save", job=job, path=str(self.dir / "half"))
        self.assertFalse((self.dir / "half" / app_output.PARTS_DIR / "aircraft.txt").exists())
        self.assertIn("The setup starts by itself", s["install"])

    def test_not_into_the_game(self):
        lst, at, _ = self.listed()
        job = self.ask("run", list=lst, index=at["plane-1"])["job"]
        self.follow(job)
        world = self.dir / "mc" / "saves" / "World"
        world.mkdir(parents=True)
        (world / "level.dat").write_bytes(b"x")
        (self.dir / "mc" / "options.txt").write_text("")
        (self.dir / "link").symlink_to(world, target_is_directory=True)
        copy = self.dir / "copied world"
        copy.mkdir()
        (copy / "level.dat").write_bytes(b"x")
        for p in (world / "computercraft" / "computer" / "7", self.dir / "mc" / "saves" / "new", self.dir / "mc" / "schematics", self.dir / "link" / "x", copy / "out", self.dir / "x" / ".." / "mc" / "saves" / "y"):
            e = self.ask("save", 400, job=job, path=str(p))
            self.assertIn("never writes there", e["error"], p)
        self.assertEqual([p.name for p in world.iterdir()], ["level.dat"])
        self.ask("save", 400, job=job, path="")

    def test_stop_at_once(self):
        lst, at, _ = self.listed()
        job = self.ask("run", list=lst, index=at["slow"])["job"]
        pid, n, end = None, 0, time.time() + 60
        while not pid and time.time() < end:
            a = self.ask("job", job=job, after=n)
            n = a["next"]
            pid = next((int(e["text"].split()[1]) for e in a["events"] if str(e.get("text")).startswith("helper")), None)
        self.assertTrue(pid)
        t = time.time()
        self.ask("stop", job=job)
        self.assertEqual(self.ask("job", job=job)["state"], "stopped")
        self.assertLess(time.time() - t, 4 if os.name == "nt" else 1)      # (taskkill takes a second or two on a busy PC)
        if os.path.exists("/proc"):
            end = time.time() + 5
            while alive(pid) and time.time() < end:
                time.sleep(0.05)
            self.assertFalse(alive(pid), "the helper program still runs")
        self.ask("save", 400, job=job, path=str(self.dir / "x"))

    def test_failures_do_not_end_the_program(self):
        a, _ = self.follow(self.ask("list", path=str(self._mk("damaged")))["job"])
        self.assertEqual((a["state"], a["error"]), ("failed", "This world cannot be read: the file is damaged."))
        self.ask("list", 400, path=str(self.dir / "nowhere"))
        lst, at, _ = self.listed()
        a, _ = self.follow(self.ask("run", list=lst, index=at["broken"])["job"])
        self.assertEqual(a["state"], "failed")
        self.assertIn("not your fault", a["error"])
        self.assertIn("KeyError", a["detail"])
        a, _ = self.follow(self.ask("run", list=lst, index=at["kill"])["job"])
        self.assertEqual(a["state"], "failed")
        self.assertIn("stopped in the middle", a["error"])
        job = self.ask("run", list=lst, index=at["odd"])["job"]
        self.follow(job)
        self.ask("save", 400, job=job, path=str(self.dir / "odd"))
        self.assertFalse((self.dir / "odd").exists())
        self.ask("run", 400, list=lst, index=99)
        self.ask("run", 404, list="nope", index=0)
        a, _ = self.follow(self.ask("run", list=lst, index=at["bad"])["job"])
        self.assertEqual(a["view"]["verdict"]["level"], "bad")
        self.ask("places")

    def _mk(self, n):
        (self.dir / n).mkdir()
        return self.dir / n

    def test_quit(self):
        self.ask("quit")


class CliTest(Base):
    def run_it(self, *a):
        p = subprocess.run([sys.executable, str(ROOT / "protopilot_import.py")] + list(a), capture_output=True, text=True, encoding="utf-8", timeout=60)
        return p.returncode, p.stdout, p.stderr

    def test_relative_path(self):
        """The work is done in another folder: "plane.nbt" has to arrive there with its whole path."""
        import contextlib
        import io
        from unittest import mock
        from ppimport import app_cli
        seen = []
        was = os.getcwd()
        os.chdir(self.dir)
        try:
            with mock.patch.object(app_cli, "_work", lambda task, quiet: seen.append(task["path"]) or {"sources": []}), contextlib.redirect_stdout(io.StringIO()):
                app_cli.main(["list", "plane.nbt", "--json"])
        finally:
            os.chdir(was)
        self.assertEqual(seen, [os.path.join(os.path.realpath(self.dir), "plane.nbt")])

    def test_list_and_import(self):
        code, out, _ = self.run_it("list", str(self.dir))
        self.assertEqual(code, 0)
        self.assertIn("plane-1", out)
        code, out, _ = self.run_it("list", str(self.dir), "--json")
        self.assertEqual(len(json.loads(out)), 7)
        o = self.dir / "o"
        code, out, err = self.run_it("import", str(self.dir), "--id", "plane-1", "--out", str(o))
        self.assertEqual(code, 0, err)
        self.assertIn("DOES IT FLY?", out)
        self.assertTrue((o / "INSTALL.txt").exists())
        code, out, err = self.run_it("import", str(self.dir), "--id", "plane-1", "--out", str(o))
        self.assertNotEqual(code, 0)
        self.assertIn("o (2)", err)
        code, out, err = self.run_it("import", str(self.dir), "--id", "bad", "--no-flights", "--json")
        self.assertEqual(code, 2)
        self.assertEqual(json.loads(out)["view"]["verdict"]["level"], "bad")
        code, out, err = self.run_it("import", str(self.dir))
        self.assertIn("Use --id", err)

    def test_server_without_browser(self):
        p = subprocess.Popen([sys.executable, str(ROOT / "protopilot_import.py"), "--no-browser"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            url = ""
            while "http://" not in url:
                url = p.stdout.readline()
                self.assertTrue(url)
            host, _, rest = url.strip()[7:].partition("/")
            c = http.client.HTTPConnection(host, timeout=10)
            c.request("POST", "/" + rest + "api/quit", "{}", {"Content-Type": "application/json"})
            self.assertEqual(c.getresponse().status, 200)
            c.close()
            self.assertEqual(p.wait(10), 0)
        finally:
            if p.poll() is None:
                p.kill()
            p.stdout.close()
            p.stderr.close()


class PartsTest(Base):
    def test_find(self):
        h = self.dir / "home"
        for w in ("One", "Two"):
            (h / ".minecraft" / "saves" / w).mkdir(parents=True)
            (h / ".minecraft" / "saves" / w / "level.dat").write_bytes(b"x")
        pl = h / ".var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher"
        pl.mkdir(parents=True)
        (pl / "prismlauncher.cfg").write_text("[General]\nInstanceDir=%s\n" % (self.dir / "inst"))
        g = self.dir / "inst" / "abc" / "minecraft"
        (g / "schematics" / "sub").mkdir(parents=True)
        (g / "schematics" / "sub" / "a.nbt").write_bytes(b"x")
        (self.dir / "inst" / "abc" / "instance.cfg").write_text("name=My Pack\n")
        P = app_find.find_places(h, {}, "linux")
        self.assertEqual({p["name"] for p in P}, {"Minecraft Launcher", "My Pack"})
        (h / "AppData/Roaming/.minecraft/saves/W").mkdir(parents=True)
        (h / "AppData/Roaming/.minecraft/saves/W/level.dat").write_bytes(b"x")
        self.assertEqual(len(app_find.find_places(h, {}, "win32")), 1)
        (h / "Library/Application Support/minecraft/saves/W").mkdir(parents=True)
        (h / "Library/Application Support/minecraft/saves/W/level.dat").write_bytes(b"x")
        self.assertEqual(len(app_find.find_places(h, {}, "darwin")), 1)
        self.assertEqual(app_find.look('"%s"' % (g / "schematics/sub/a.nbt"))["label"], "a.nbt")
        self.assertEqual(app_find.look(str(h / ".minecraft/saves/One"))["label"], "One")
        self.assertEqual(len(app_find.look(str(h / ".minecraft"))["places"][0]["worlds"]), 2)
        self.assertEqual(app_find.look(str(self.dir / "inst"))["places"][0]["name"], "My Pack")
        (self.dir / "empty").mkdir()
        for bad in ("", str(self.dir / "nothing"), str(self.dir / "empty")):
            with self.assertRaises(ValueError):
                app_find.look(bad)

    def test_picture_turns_the_nose_to_the_left(self):
        pal = [{"name": "minecraft:stone"}, {"name": "minecraft:gold_block"}]
        # nose block (gold) ahead, one block (stone) at the right wing
        for f, nose, right in (("west", (-5, 0, 0), (0, 0, -3)), ("east", (5, 0, 0), (0, 0, 3)), ("north", (0, 0, -5), (3, 0, 0)), ("south", (0, 0, 5), (-3, 0, 0))):
            m = {"palette": pal, "blocks": [[*nose, 1], [*right, 0], [0, 0, 0, 0]], "moving": []}
            p = app_picture.picture(m, f)
            self.assertEqual((p["top"]["w"], p["top"]["h"]), (6, 4))
            self.assertEqual(app_picture.mark(p, nose)["u"], 0.5)
            self.assertEqual(app_picture.mark(p, right)["v"], 0.5)      # the right wing is at the top
            for g in ("top", "side"):
                self.assertEqual(sum(p[g]["runs"][1::2]), p[g]["w"] * p[g]["h"])
        self.assertIsNone(app_picture.picture({"palette": [], "blocks": []}))
        self.assertIsNone(app_picture.mark(p, (900, 0, 0)))

    def test_drag_rounds(self):
        d = app_output.program_dir()
        cf = app_output.computer_files({"/aircraft.txt": "x", "/air/y.json": "{}"})
        R = app_output.rounds(cf)
        self.assertGreater(sum((d / f).stat().st_size for f in app_output.PROGRAMS), app_output.UPLOAD_MAX)      # why there are rounds
        for g in R:
            self.assertLess(sum(len(cf[n]) for n in g), app_output.UPLOAD_MAX)
        self.assertEqual(sorted(sum(R, [])), sorted(n for n in cf if "/" not in n))
        self.assertEqual(R[-1][-1], "startup.lua")

    def test_smaller_files_are_the_same_program(self):
        from ppimport.slim import slim
        import shutil
        d, cf = app_output.program_dir(), app_output.computer_files({})
        self.assertIn(b"pairs2", cf["fms.lua"])      # setup.lua looks for it
        self.assertLess(len(cf["fms.lua"]), 0.8 * (d / "fms.lua").stat().st_size)
        hard = b"""  local a = '--[[ no \\' comment' -- comment "here"
\tlocal b = "x\\\\" --[==[ long
 ]] still ]==] local c = [[ text
   -- keeps ]]   \nlocal d=a--[[x]]..b\nreturn a, b, c, d   """
        self.assertEqual(slim(hard).count(b"\n"), hard.count(b"\n"))
        self.assertIn(b"text\n   -- keeps ]]", slim(hard))
        if not shutil.which("luac"):
            self.skipTest("no luac here to compare the compiled programs")

        def code(t):
            with tempfile.TemporaryDirectory() as q:
                (Path(q) / "x.lua").write_bytes(t)
                subprocess.run(["luac", "-o", "x.out", "x.lua"], cwd=q, check=True)
                return (Path(q) / "x.out").read_bytes()
        self.assertEqual(code(slim(hard)), code(hard))
        for n in cf:
            if n.endswith(".lua"):
                self.assertEqual(code(cf[n]), code((d / n).read_bytes()), n)      # line numbers are compared too

    def test_view_understands_other_forms(self):
        self.assertEqual(app_view.number("vlo", {"value": 40, "unit": "m/s"})["unit"], "m/s")
        self.assertIsNone(app_view.number("x", None))
        self.assertEqual(app_view.later(["tailArm: not known", ["elEff", "why"], {"key": "mass"}])[1], {"what": "How strongly the tail flaps act", "why": "why"})
        self.assertEqual(app_view.positions({"text": "at (1, -2, 3) and 4,5,6"}), [[1, -2, 3], [4, 5, 6]])
        self.assertEqual(app_view.positions({"text": "speed 1.5, 2, 3", "pos": {"x": 1, "y": 2, "z": 3}}), [[1, 2, 3]])
        m = load({"id": "a", "kind": "schematic", "name": "A"})
        v = app_view.build(m, {"source": m["source"], "computer": None}, {"ok": True, "files": {}})
        self.assertIsNone(v["computer"])      # the number in a schematic is worth nothing
        self.assertFalse(v["ready"])
        self.assertEqual(v["verdict"]["title"], "It should fly")
        self.assertIn("The setup starts by itself", app_output.install_text(v, app_output.computer_files({})))
        app_report.html(v), app_report.text(v)


if __name__ == "__main__":
    unittest.main()
