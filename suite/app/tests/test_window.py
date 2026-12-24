"""The window of its own: which browser, how it is started, and that closing it ends the program. No real window is opened."""
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

APP = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(APP), str(APP.parent.parent / "importer")]
sys.dont_write_bytecode = True
from ppsuite import window  # noqa: E402


@unittest.skipIf(os.name == "nt", "the pretended browsers here are shell scripts")
class TestWindow(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.d = Path(self.t.name)
        (self.d / "bin").mkdir()
        self.env = {"PATH": str(self.d / "bin"), "PROTOPILOT_DATA": str(self.d / "data"), "HOME": str(self.d), "BROWSER": str(self.d / "bin" / "tab")}
        self.fake("tab", 'echo "$1" > "%s/tab"' % self.d)

    def tearDown(self):
        self.t.cleanup()

    def fake(self, name, does):
        p = self.d / "bin" / name
        p.write_text("#!/bin/sh\nPATH=/usr/bin:/bin\nprintf '%%s\\n' \"$@\" > '%s/%s.args'\n%s\n" % (self.d, name, does), encoding="utf-8")
        p.chmod(0o755)

    def start(self):
        return subprocess.Popen([sys.executable, str(APP / "protopilot_app.py")], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True)

    def test_closing_the_window_ends_the_program(self):
        self.fake("chromium", "exec sleep 4")
        t = time.time()
        p = self.start()
        out = p.communicate(timeout=20)[0]
        self.assertEqual(p.returncode, 0, out)
        self.assertGreater(time.time() - t, 3.5)
        a = (self.d / "chromium.args").read_text().split("\n")
        self.assertTrue(a[0].startswith("--app=http://127.0.0.1:"), a)
        self.assertIn("--user-data-dir=%s" % (self.d / "data" / "protopilot-window"), a)
        self.assertFalse((self.d / "tab").exists())

    def test_ending_the_program_closes_the_window(self):
        self.fake("chromium", "echo $$ > '%s/pid'; exec sleep 60" % self.d)
        p = self.start()
        for _ in range(100):
            if (self.d / "pid").exists() and (self.d / "pid").read_text().strip():
                break
            time.sleep(0.1)
        time.sleep(3)      # (it looks for 2.5 s whether the window stays)
        p.terminate()
        p.communicate(timeout=20)
        with self.assertRaises(ProcessLookupError):
            os.kill(int((self.d / "pid").read_text()), 0)

    def test_a_browser_that_cannot_start_is_passed_over(self):
        self.fake("chromium", "exit 1")
        self.fake("firefox", "exec sleep 4")
        p = self.start()
        p.communicate(timeout=20)
        a = (self.d / "firefox.args").read_text()
        self.assertIn("--profile", a)
        d = self.d / "data" / "protopilot-window"
        self.assertIn("nav-bar", (d / "chrome" / "userChrome.css").read_text())
        self.assertIn("legacyUserProfileCustomizations", (d / "user.js").read_text())

    def test_no_browser_for_a_window_a_tab_then(self):
        p = self.start()
        for _ in range(80):
            if (self.d / "tab").exists():
                break
            time.sleep(0.1)
        self.assertTrue((self.d / "tab").read_text().startswith("http://127.0.0.1:"))
        self.assertIsNone(p.poll())      # a tab says nothing when it is closed: it runs on until Quit
        p.terminate()
        p.communicate(timeout=20)

    def test_twice_open_two_profiles(self):
        a, f = window.lock(self.d)
        b, g = window.lock(self.d)
        self.assertNotEqual(a, b)
        f.close()
        c, h = window.lock(self.d)
        self.assertEqual(a, c)
        g.close(), h.close()

    def test_windows_finds_edge_first(self):
        there = {os.path.join("C:\\PF86", r"Microsoft\Edge\Application\msedge.exe"), os.path.join("C:\\PF", r"Google\Chrome\Application\chrome.exe"), os.path.join("C:\\PF", r"Mozilla Firefox\firefox.exe")}
        with mock.patch.object(window, "NT", True), mock.patch.object(window, "MAC", False), mock.patch.dict(os.environ, {"ProgramFiles(x86)": "C:\\PF86", "ProgramFiles": "C:\\PF", "ProgramW6432": "C:\\PF", "PROTOPILOT_DATA": "D"}), mock.patch.object(window.os.path, "isfile", lambda p: p in there):
            q = window.found()
        self.assertEqual([k for k, _, _ in q], ["chromium", "chromium", "firefox"])
        self.assertIn("msedge", q[0][1][0])


class TestStartFiles(unittest.TestCase):
    def test_windows_file(self):
        b = (APP / "Start on Windows.bat").read_bytes()
        self.assertEqual(b.count(b"\n"), b.count(b"\r\n"))      # with bare line ends cmd loses its labels
        b.decode("ascii")
        s = b.decode().lower()
        import re
        labels = set(re.findall(r"^:(\w+)", s, re.M))
        for g in re.findall(r"(?:goto|call) :?(\w+)", s):
            self.assertIn(g, labels)

    def test_desktop_file(self):
        self.assertIn("Terminal=false", (APP / "Protopilot.desktop").read_text())


if __name__ == "__main__":
    unittest.main()
