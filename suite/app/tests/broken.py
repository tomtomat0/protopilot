#!/usr/bin/env python3
"""Shows that the tests notice faults: breaks a copy of the program in one place at a time; the named test must then fail."""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
B = [("ppsuite/install.py", 'return "free" if kind == fcntl.F_UNLCK else "open"', 'return "free"', "test_suite.TestInstall.test_open_world_is_never_touched"),
     ("ppsuite/install.py", "_restore(back, d)\n            raise", "pass\n            raise", "test_suite.TestInstall.test_half_an_install_is_taken_back"),
     ("ppsuite/install.py", 'or now.get("forget") != p["forget"]:', "and False:", "test_suite.TestInstall.test_changed_since_the_player_looked"),
     ("ppsuite/bundle.py", "b * 65536 + a ~= @SUM@", "false", "test_suite.TestOneFile.test_damaged_file_changes_nothing"),
     ("ppsuite/bundle.py", "(n - back) % 32768", "(n - back + 1) % 32768", "test_suite.TestOneFile.test_unpacks_to_the_same_bytes"),
     ("ppsuite/server.py", "        rest = self.allowed()\n        if rest is None:\n            return\n        try:", "        rest = self.path.split('/', 2)[2]\n        try:", "test_suite.TestServer.test_only_the_own_page"),
     ("ppsuite/check.py", '"green" if twr >= 1.4', '"green" if twr >= 0.4', "test_suite.TestChecks.test_quad"),
     ("ppsuite/craft.py", 'a["dir"] = [-v + 0.0 for v in a["dir"]]', "pass", "test_suite.TestReal.test_corrections"),
     ("ppsuite/after.py", "if h >= 10:", "if h >= 1000:", "test_suite.TestWords.test_recording"),
     ("ppsuite/hoversim.py", "off is None or off > PAD", "False", "test_suite.TestJudge.test_a_landing_elsewhere_is_no_success"),
     ("ppsuite/after.py", 'close("restart")', 'close("landed")', "test_suite.TestAfterHovering.test_the_log_stops_and_the_computer_starts_again"),
     ("ppsuite/after.py", "d = far(pads[goal])", "d = 0", "test_suite.TestAfterHovering.test_landing_beside_the_pad"),
     ("ppsuite/words.py", '(r"TURNS SLOWLY"', '(r"TURNS SLOWLI"', "test_suite.TestAfterHovering.test_every_message_of_the_core_is_known"),
     ("ppsuite/hoversim.py", 'for w in (asked or {}).get("warn") or []:', "for w in []:", "test_suite.TestWarnings.test_green_but"),
     ("ppsuite/install.py", 'drop = sorted(drop + [n])', "pass", "test_suite.TestInstall.test_the_old_recording_makes_room"),
     ("ppsuite/hoversim.py", "if len(good) * 2 <= len(FL):", "if False:", "test_suite.TestWarnings.test_two_of_five_is_not_flying"),
     ("ppsuite/check.py", "cards.remove(b)", "pass", "test_suite.TestAgree.test_one_cure_for_two"),
     ("ppsuite/check.py", '            elif c["light"] != "red":\n', "            else:\n", "test_suite.TestAgree.test_same_cause_once"),
     ("ppsuite/kinetics.py", '"tilt adapter" if s.endswith("tilt_adapter")', '"tilt adapter" if s.endswith("tilt_adaptor")', "test_suite.TestSwivel.test_who_turns_it"),
     ("ppsuite/craft.py", "carried < 0.95", "carried < 0.05", "test_suite.TestTruth.test_no_aircraft"),
     ("ppsuite/craft.py", "                rev = True\n", "", "test_suite.TestTruth.test_a_directional_gearshift_goes_both_ways"),
     ("ppsuite/flightlog.py", "if n < LEAST or q[1] not in PHASES:", "if n < LEAST:", "test_replay.TestLog.test_rubbish_between_the_lines"),
     ("ppsuite/flightlog.py", "PAUSE = 1800", "PAUSE = 18", "test_replay.TestLog.test_a_pause_in_the_air_is_the_same_flight"),
     ("ppsuite/flightlog.py", "s = k if not near else k / 4", "s = k", "test_replay.TestLog.test_thinned_out"),
     ("ppsuite/flightlog.py", "MOST = 60000", "MOST = 10 ** 9", "test_replay.TestHuge.test_one_endless_flight"),
     ("ppsuite/flights.py", "> 0.5 * min(t1 - t0", "> 5 * min(t1 - t0", "test_replay.TestPage.test_remembered"),
     ("ppsuite/flights.py", "while len(L) > KEEP or", "while", "test_replay.TestPage.test_room_is_limited"),
     ("ppsuite/measure.py", 'L["miss"] = L["past"] - L["aim"]', 'L["miss"] = L["aim"] - L["past"]', "test_replay.TestMeasure.test_landing"),
     ("ppsuite/measure.py", 'return ("crash", i) if i and abs(', 'return ("air", e) if i and abs(', "test_replay.TestDebrief.test_a_crash"),
     ("ppsuite/debrief.py", "if as_before or hung:", "if False:", "test_replay.TestDebrief.test_the_game_stood_still"),
     ("ppsuite/debrief.py", '(1 if S["up"] else -1)', "1", "test_replay.TestDebrief.test_better_or_worse"),
     ("ppsuite/debrief.py", '"sink": ((1.5, 100), (2, 90), (2.6, 72), (3, 54)', '"sink": ((1.5, 100), (2, 90), (2.6, 52), (3, 74)', "test_replay.TestDebrief.test_worse_is_never_better"),
     ("ppsuite/share.py", 'w["x"], w["z"] = round(w["x"] - x, 1), round(w["z"] - z, 1)', "pass", "test_replay.TestShare.test_the_place_in_the_world_stays_secret"),
     ("ppsuite/share.py", r'.replace("<", "\\u003c")', "", "test_replay.TestShare.test_names_cannot_break_out"),
     ("ppsuite/server.py", 'raise Say("Nothing was forgotten.")', "pass", "test_replay.TestPage.test_remembered"),
     ("web/flight.js", "a + wrap(b - a) * k", "a + (b - a) * k", "page"),
     ("web/flight.js", "if (!this.sparse && h > 0.12", "if (h > 99", "page"),
     ("web/flight.js", "if (v > hi[x]) hi[x] = v;", "", "page"),
     ("web/flight.js", "{ lo = a; cut = true; }", "{}", "page"),
     ("web/world.js", "right: sub(mul(w", "right: add(mul(w", "page"),
     ("web/mesh.js", "if (i >= 0 && hits(", "if (i >= 0 || hits(", "page"),
     ("web/track.js", "Math.min((W - 2 * pad) / w, (H - 2 * pad) / h)", "Math.max((W - 2 * pad) / w, (H - 2 * pad) / h)", "page"),
     ("web/lib.js", "if (!Object.keys(p).length) delete P[k];", "", "page")]
ok = True
for f, a, b, t in B:
    d = Path(tempfile.mkdtemp())
    try:
        shutil.copytree(APP, d / "app", ignore=shutil.ignore_patterns("__pycache__", "dist"))
        s = (d / "app" / f).read_text(encoding="utf-8")
        assert s.count(a) >= 1, "not there any more: " + a
        (d / "app" / f).write_text(s.replace(a, b, 1), encoding="utf-8")
        env = dict(os.environ, PROTOPILOT_ENGINE=str(APP.parent.parent / "importer"), PROTOPILOT_HOVER=str(APP.parent / "hover"), PROTOPILOT_PARTS=str(APP.parent / "parts"))
        cmd = ["node", "test_page.mjs"] if t == "page" else [sys.executable, "-m", "unittest", t]
        r = subprocess.run(cmd, cwd=d / "app" / "tests", env=env, capture_output=True, text=True, timeout=80)
        good = r.returncode != 0 and ("FAIL" in r.stdout + r.stderr or "AssertionError" in r.stdout + r.stderr or "Error" in r.stderr)
        ok &= good
        print("%-7s %s: %s -> %s" % ("noticed" if good else "MISSED", f, a.strip().splitlines()[0][:60], t))
    finally:
        shutil.rmtree(d, True)
sys.exit(not ok)
