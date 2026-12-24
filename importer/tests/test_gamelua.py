"""The Lua inside CC: Tweaked, the Java of the launchers, and the start files"""
import json, os, shutil, subprocess, sys, tempfile, unittest, zipfile
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "importer"))
from ppimport import app_find, gamelua as g, tune_sim as ts  # noqa: E402


def jar(p, inner=("META-INF/jarjar/cobalt-0.9.10.jar",)):
    p.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(p, "w") as z:
        for n in inner:
            z.writestr(n, "x" * 10)


class Find(unittest.TestCase):
    def setUp(self):
        self.d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.d, True)

    def java(self, rel, exe="java"):
        p = self.d / rel / exe
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("x")
        return str(p)

    def names(self, platform, env=None):
        with mock.patch.object(shutil, "which", lambda n: None):
            return g.javas(self.d, env or {}, platform)

    def test_windows(self):
        a, l, pf = self.d / "AppData" / "Roaming", self.d / "AppData" / "Local", self.d / "PF"
        want = {self.java("AppData/Roaming/.minecraft/runtime/java-runtime-delta/windows-x64/java-runtime-delta/bin", "java.exe"), self.java("AppData/Roaming/PrismLauncher/java/java-runtime-delta/bin", "java.exe"),
                self.java("AppData/Local/Packages/Microsoft.4297127D64EC6_8wekyb3d8bbwe/LocalCache/Local/runtime/java-runtime-delta/windows-x64/java-runtime-delta/bin", "java.exe"),
                self.java("AppData/Roaming/ModrinthApp/meta/java_versions/zulu21/bin", "java.exe"), self.java("curseforge/minecraft/Install/runtime/java-runtime-delta/windows-x64/java-runtime-delta/bin", "java.exe"),
                self.java("PF/Eclipse Adoptium/jdk-21/bin", "java.exe")}
        got = {os.path.realpath(p) for p in self.names("win32", {"APPDATA": str(a), "LOCALAPPDATA": str(l), "ProgramFiles": str(pf), "ProgramFiles(x86)": str(self.d / "PF86")})}
        self.assertEqual(got, {os.path.realpath(p) for p in want})

    def test_mac_and_linux(self):
        m = self.java("Library/Application Support/minecraft/runtime/java-runtime-delta/mac-os-arm64/java-runtime-delta/jre.bundle/Contents/Home/bin")
        self.assertIn(m, self.names("darwin"))
        p = self.java(".local/share/PrismLauncher/java/java-runtime-delta/bin")
        f = self.java(".var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher/java/java-runtime-delta/bin")
        got = self.names("linux")
        self.assertIn(p, got), self.assertIn(f, got)

    def test_engines(self):
        jar(self.d / "a" / "mods" / "cc-tweaked-1.21.1-forge-1.122.0.jar"), jar(self.d / "b" / "mods" / "cc-tweaked-1.20.1-fabric-1.110.jar", ("META-INF/jars/cobalt-0.7.3.jar",)), jar(self.d / "c" / "mods" / "other.jar")
        (self.d / "c" / "mods" / "cc-tweaked-broken.jar").write_text("no zip")
        self.assertEqual([e[0] for e in g.engines([self.d / n for n in "abc"])], [(0, 9, 10), (0, 7, 3)])

    def test_nothing_here(self):
        with mock.patch.dict(os.environ, {"PROTOPILOT_DATA": str(self.d)}):
            self.assertIsNone(g.find([self.d / "none"]))

    @unittest.skipUnless(g.engines(), "no CC: Tweaked on this computer")
    def test_runs_scripts(self):
        with mock.patch.dict(os.environ, {"PROTOPILOT_DATA": str(self.d / "data with space")}):
            c = g.find()
            self.assertTrue(c and json.loads((self.d / "data with space" / "engine" / "java.json").read_text())["jar"])
            s, o = self.d / "a b.lua", self.d / "out.txt"
            s.write_text('local f = assert(io.open(arg[1], "w")); f:write("one\\n", 2, "\\n\\228\\0x"); f:close(); local t = {}; for l in io.lines(arg[1]) do t[#t + 1] = l end\n'
                         'local r = io.open(arg[1], "rb"); local a = r:read("a"); r:close(); print(#t, t[1], t[2], #a, a:byte(-3), os.getenv("PPX"), select("#", ...), io.open("/no/such")); io.write("w\\n"); os.exit(3)', encoding="utf-8")
            p = subprocess.run([*c, str(s), str(o), ""], capture_output=True, text=True, env=dict(os.environ, PPX="yes"))
            self.assertEqual((p.returncode, p.stdout.split("\n")[0].split("\t")[:7], p.stdout.split("\n")[1]), (3, ["3", "one", "2", "9", "228", "yes", "2"], "w"), p.stderr)
            s.write_text("error('boom')")
            p = subprocess.run([*c, str(s)], capture_output=True, text=True)
            self.assertTrue(p.returncode == 1 and "boom" in p.stderr, p)
            self.assertEqual(g.find([]), c)      # remembered

    def test_own_lua_first(self):
        with mock.patch.dict(os.environ, {"PROTOPILOT_LUA_EXE": ""}), mock.patch.object(g, "find", lambda *a: ["java"]), mock.patch.object(shutil, "which", lambda n: None):
            self.assertEqual(ts.find_lua(), ["java"])


@unittest.skipIf(os.name == "nt", "shell scripts")
class Start(unittest.TestCase):
    APP = ROOT / "suite" / "app"

    def run_with(self, pythons):
        d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, d, True)
        (d / "bin").mkdir()
        for t in ("sh", "dirname", "uname", "env"):
            os.symlink(shutil.which(t), d / "bin" / t)
        for n, good in pythons.items():
            (d / "bin" / n).write_text('#!/bin/sh\ncase "$1" in -c) exit %d;; esac\necho "STARTED %s $*"\n' % (0 if good else 1, n))
            (d / "bin" / n).chmod(0o755)
        s = (self.APP / "start.sh").read_text().replace("/opt/homebrew", str(d)).replace("/usr/local", str(d)).replace("/Library", str(d))
        (d / "start.sh").write_text(s)
        return subprocess.run([shutil.which("sh"), str(d / "start.sh"), "--port", "1"], env={"PATH": str(d / "bin")}, input="\n", capture_output=True, text=True)

    def test_start(self):
        self.assertIn("STARTED python3 protopilot_app.py --port 1", self.run_with({"python3": True}).stdout)
        self.assertIn("STARTED python3.12 protopilot_app.py", self.run_with({"python3": False, "python3.12": True}).stdout)
        r = self.run_with({"python3": False})
        self.assertTrue(r.returncode == 1 and "Install the package python3" in r.stdout and "STARTED" not in r.stdout, r)

    def test_windows_file(self):
        b = (self.APP / "Start on Windows.bat").read_bytes()
        self.assertTrue(b.count(b"\r\n") == b.count(b"\n") and b.isascii())
        t = b.decode().lower().replace("\r", "")
        labels = {l[1:].split()[0] for l in t.split("\n") if l.startswith(":")}
        import re
        used = set(re.findall(r"goto (\w+)", t)) | set(re.findall(r"call :(\w+)", t))
        self.assertEqual(used, labels)
        self.assertEqual((self.APP / "Start on Mac.command").read_bytes(), (self.APP / "start.sh").read_bytes())


if __name__ == "__main__":
    unittest.main()
