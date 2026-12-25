"""The recording of a plane: reading, splitting into flights, measuring, the debriefing, the replay data, the page to share. The flights are made of numbers (ppsuite/example.py), so the tests know what must come out."""
import json
import math
import os
import re
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from common import APP, Client
from ppsuite import after, debrief, example, flightlog, flights, measure, share, store

HOME = measure.airports(after.table(example.AIRPORTS))
GUIDE = APP.parent.parent / "REFERENCE.md"


def one(columns=41, saved=HOME, strips=(), **k):
    L = list(flightlog.read(example.text(example.flight(**k), columns).split("\n")))
    assert len(L) == 1, len(L)
    return L[0], debrief.report(L[0], strips, saved)


def section(r, key):
    return next((s for s in r["sections"] if s["key"] == key), None)


def words(r):
    return " ".join([r["say"], *r["notes"], *[l["text"] for s in r["sections"] for l in s["lines"]], *[c["text"] for c in r["change"]]])


class TestLog(unittest.TestCase):
    def read(self, *parts):
        info = {}
        return list(flightlog.read("".join(parts).split("\n"), None, info)), info

    def test_two_flights(self):
        a, b = example.text(example.flight()), example.text(example.flight(t0=1790009000, sink=2.5))
        L, info = self.read(a, b)
        self.assertEqual([round(f.c["t"][0]) // 1000 for f in L], [1790000, 1790009])
        self.assertEqual(info["bad"], 0)
        self.assertGreater(info["rows"], 6000)

    def test_fewer_columns(self):
        for n in (23, 37):
            f, r = one(n)
            self.assertAlmostEqual(r["measures"]["sink"], 1.5, delta=0.11)
            self.assertEqual(r["size"]["span"], None)      # that came with the last columns
            json.dumps(flights.data(f), allow_nan=False)

    def test_rubbish_between_the_lines(self):
        good = example.text(example.flight()).split("\n")
        bad = ["", "time,phase,lat", "1,2,3", "nan" + good[500][13:], good[500].replace("AIR", "GONE"), good[700][:60], "\x00\x01\x02" * 40, "é" * 90, ",".join(["AIR"] * 41), good[900].replace(good[900].split(",")[4], "9e99")]
        L, info = self.read("\n".join(good[:1000] + bad + good[1000:]))
        self.assertEqual(len(L), 1)
        self.assertGreaterEqual(info["bad"], 8)
        self.assertEqual(debrief.report(L[0], (), HOME)["grade"]["letter"], "A")

    def test_nothing_to_read(self):
        d = tempfile.mkdtemp()
        try:
            for i, t in enumerate((b"", b"\n\n\n", b"no log at all", b"\x00" * 9000000, example.text(example.flight(end=6)).encode(), example.text(example.flight())[:900].encode())):      # (without a line end, only the start of a takeoff, only standing)
                p = Path(d) / "log.csv"
                p.write_bytes(t)
                self.assertEqual(flights.work([str(p)], {}, d)["flights"], [], i)
        finally:
            shutil.rmtree(d)

    def test_a_pause_in_the_air_is_the_same_flight(self):
        R = example.flight()
        a, b = R[:1500], R[1900:]      # the computer was off for 40 seconds, the aircraft flew on
        self.assertEqual(len(self.read(example.text(a), example.text(b))[0]), 1)
        late = [[r[0] + 7200] + r[1:] for r in b]      # two hours later that is something else
        self.assertEqual(len(self.read(example.text(a), example.text(late))[0]), 2)
        f = self.read(example.text(a), example.text(b))[0][0]
        self.assertEqual(len(flights.data(f)["gaps"]), 1)
        self.assertRegex(words(debrief.report(f, (), HOME)), "a gap of 40 s")

    def test_a_flight_in_two_files(self):
        """The computer can keep log.old beside log.csv: the flight goes over from one to the other"""
        T = example.text(example.flight(sink=2.4)).split("\n")
        d = Path(tempfile.mkdtemp())
        try:
            (d / "a").write_text("\n".join(T[1400:]))      # log.csv, given first
            (d / "b").write_text("\n".join(T[:1400]) + "\n")
            r = flights.work([str(d / "a"), str(d / "b")], {"airports.txt": example.AIRPORTS}, d)
            self.assertEqual([(f["name"], f["whole"]) for f in r["flights"]], [("HOME/09 → HOME/09", True)])
        finally:
            shutil.rmtree(d)

    def test_few_lines_in_steady_flight(self):
        """A recorder that writes less while nothing happens must not change the verdict"""
        R = example.flight(hold=6, sink=2.4)
        few = [r for i, r in enumerate(R) if r[1] != "AIR" or r[14] < 25 or i % 20 == 0 or r[1] != R[i - 1][1]]
        self.assertLess(len(few), 0.5 * len(R))
        a, b = [debrief.report(list(flightlog.read(example.text(q).split("\n")))[0], (), HOME) for q in (R, few)]
        self.assertEqual([s["key"] for s in a["sections"]], [s["key"] for s in b["sections"]])
        self.assertLess(abs(a["grade"]["points"] - b["grade"]["points"]), 3)
        for k in a["measures"]:
            self.assertAlmostEqual(a["measures"][k], b["measures"][k], delta=3 if k == "points" else 0.6, msg=k)

    def test_thinned_out(self):
        f, r = one(hold=4)
        for most in (300, 1500):
            I = flightlog.thin(f, most)
            self.assertLessEqual(len(I), most)
            self.assertEqual((I[0], I[-1], I == sorted(set(I))), (0, len(f) - 1, True))
            low = sum(1 for i in I if f.c["ra"][i] < 25) / sum(1 for v in f.c["ra"] if v < 25)
            self.assertGreater(low, 1.8 * sum(1 for i in I if f.c["ra"][i] >= 25) / sum(1 for v in f.c["ra"] if v >= 25))      # near the ground every moment counts
            y = lambda u: next((f.c["y"][a] + (f.c["y"][b] - f.c["y"][a]) * (u - f.u[a]) / (f.u[b] - f.u[a]) for a, b in zip(I, I[1:]) if f.u[a] <= u <= f.u[b]))
            self.assertLess(max(abs(y(f.u[i]) - f.c["y"][i]) for i in range(0, len(f), 7)), 4 if most < 1000 else 1)


class TestMeasure(unittest.TestCase):
    """What was put into the flight must come out again"""
    def test_landing(self):
        for sink, side, miss in ((1.0, 0.0, 0), (1.5, 2.5, 60), (2.4, -4.0, -120), (3.4, 7.0, 180), (5.0, -9.0, 20)):
            f, r = one(sink=sink, side=side, miss=miss)
            m = r["measures"]
            self.assertAlmostEqual(m["sink"], sink, delta=0.11)
            self.assertAlmostEqual(m["side"], abs(side), delta=0.15)
            self.assertAlmostEqual(m["miss"], abs(miss), delta=14)
            v = {n["name"]: n["value"] for n in section(r, "landing")["numbers"]}
            if abs(side) >= 1:
                self.assertRegex(v["Beside the centreline"], "right" if side > 0 else "left")
            if abs(miss) > 20:
                self.assertRegex(v["From the aim point"], "late" if miss > 0 else "early")

    def test_takeoff(self):
        for offset in (0.0, 6.0, -14.0):
            f, r = one(offset=offset)
            self.assertAlmostEqual(r["measures"]["offset"], abs(offset), delta=0.3)
            self.assertAlmostEqual(r["measures"]["run"], 78 ** 2 / 18, delta=12)      # from standing to 78 m/s with 9 m/s2
            v = {n["name"]: n["value"] for n in section(r, "takeoff")["numbers"]}
            self.assertEqual((v["Nose up at"], v["Off the ground at"]), ("70 m/s", "78 m/s"))

    def test_on_the_way(self):
        for hold in (1, 4, 8):
            self.assertAlmostEqual(one(hold=hold)[1]["measures"]["hold"], hold, delta=0.5)
        self.assertLess(one()[1]["measures"]["slope"], 1.5)
        self.assertGreater(one(high=25)[1]["measures"]["slope"], 9)

    def test_size_for_the_picture(self):
        s = one()[1]["size"]
        self.assertAlmostEqual(s["span"], example.SPAN, delta=0.5)
        self.assertAlmostEqual(s["length"], example.LENGTH, delta=1)

    def test_runways_without_airports(self):
        """The landing itself shows where the centreline is"""
        f, _ = one(side=3, offset=9)
        q = measure.centreline(f, measure.touchdowns(f)[0])
        self.assertAlmostEqual(q["crs"], 90, delta=0.4)
        r = debrief.report(f, [q], ())
        self.assertNotIn("miss", r["measures"])      # where the runway begins, nobody can know
        self.assertRegex(words(r), "airports.txt")
        self.assertEqual(r["to"], "runway 09")


class TestDebrief(unittest.TestCase):
    def test_a_good_flight(self):
        r = one()[1]
        self.assertEqual((r["grade"]["letter"], r["change"], r["bad"], r["whole"], r["name"]), ("A", [], [], True, "HOME/09 → HOME/09"))
        self.assertEqual([s["key"] for s in r["sections"]], ["takeoff", "climb", "cruise", "approach", "landing", "rollout"])
        self.assertEqual([e["name"] for e in r["events"]], ["Takeoff", "Nose up", "Off the ground", "Approach", "Flare", "Touchdown", "Stopped"])
        self.assertGreater(len(r["good"]), 2)

    def test_what_to_change(self):
        for k, key, where, change in ((dict(sink=3.4), "sink", "Vapp", {"dVapp": 3}), (dict(offset=16), "offset", "CONTROLS CHECK", None), (dict(tail=0.5), "tail", "Vapp", {"dVapp": 3}), (dict(hold=14), "hold", "Test flights", {"style": -1}), (dict(side=9), "side", "AIRPORTS", None), (dict(high=25), "slope", "APPROACH", None)):
            r = one(**k)[1]
            c = next((c for c in r["change"] if c["key"] == key), None)
            self.assertIsNotNone(c, (key, [q["key"] for q in r["change"]]))
            self.assertIn(where, c["where"])
            self.assertEqual(c["change"], change)
            self.assertNotEqual(r["grade"]["letter"], "A", key)
            self.assertTrue(any(l["light"] in ("yellow", "red") and l["u"] is not None for s in r["sections"] for l in s["lines"]))      # it can be shown in the replay

    def test_worse_is_never_better(self):
        for k, V in (("sink", (1, 1.8, 2.4, 3, 4, 6)), ("side", (0, 3, 6, 12, 20)), ("offset", (0, 5, 10, 16, 22)), ("high", (0, 10, 20, 30)), ("hold", (1, 5, 10, 20))):
            P = [one(**{k: v})[1]["grade"]["points"] for v in V]
            self.assertEqual(P, sorted(P, reverse=True), k)
            self.assertLess(P[-1], P[0] - 8, k)

    def test_the_limits_fit_the_aircraft(self):
        """The same fault weighs more on a slow small aircraft where it is counted in seconds or per cent, and less where it needs room"""
        ref, small, fast = debrief.limits(80, 79, 82, 1600), debrief.limits(20, 27, 23, 1600), debrief.limits(140, 79, 82, 1600)
        self.assertTrue(all(abs(v - 1) < 0.03 for v in ref.values()), ref)      # the plane with which the limits were set keeps them
        S = debrief.score
        self.assertLess(S("ap_speed", 5, small), S("ap_speed", 5, ref) - 20)      # 5 m/s of 20 is a lot, 5 of 140 is nothing
        self.assertGreater(S("ap_speed", 5, fast), S("ap_speed", 5, ref) + 5)
        self.assertGreater(S("ro_left", 80, small), 90)      # 80 m left are 4 seconds for the small one, less than 1 for the fast one
        self.assertLess(S("ro_left", 80, fast), 50)
        self.assertGreater(S("miss", 250, fast), S("miss", 250, ref) + 15)
        self.assertLess(S("side", 7, small), S("side", 7, ref))
        self.assertGreater(S("bank", 5, small), 90)      # short wings
        self.assertEqual(S("sink", 3.2, small), S("sink", 3.2, fast))      # a wheel does not know how big the aircraft is
        for k in debrief.CURVE:
            for by in (debrief.limits(), small, fast, debrief.limits(5, None, None, 100), debrief.limits(400, 190, 390, 9000)):
                P = [S(k, 0.25 * i, by) for i in range(1600)]
                self.assertIn(P, (sorted(P), sorted(P, reverse=True)), k)

    def test_slow_and_fast_aircraft(self):
        """Good flights of both are good, bad ones are not"""
        for v, vapp in ((27, 25), (88, 80), (145, 132)):
            good = one(v=v, vapp=vapp)[1]["grade"]
            self.assertIn(good["letter"], "AB", (v, good))
            for k in (dict(sink=4.2), dict(side=14), dict(offset=24)) + ((dict(high=32),) if v > 50 else ()):      # (the slow one has minutes to get back down in this example)
                bad = one(v=v, vapp=vapp, **k)[1]["grade"]
                self.assertIn(bad["letter"], "CDE", (v, k, bad))
                self.assertLess(bad["points"], good["points"] - 5, (v, k))

    def test_the_last_lines_are_missing(self):
        """The computer went down with the aircraft before it could write that"""
        R = [list(r) for r in example.flight()]
        i = next(i for i, r in enumerate(R) if r[1] == "AIR" and i > 900)
        for fall, end in ((14.0, "crash"), (2.0, "air")):
            x = [list(r) for r in R[:i]]
            for k in range(60):
                r = list(x[-1])
                r[0] += 0.1
                r[13], r[14], r[5] = -fall, 80 - 1.0 * k, x[0][5] + 80 - 1.0 * k      # from 80 m down to 21 m
                x.append(r)
            r = debrief.report(list(flightlog.read(example.text(x).split("\n")))[0], (), HOME)
            self.assertEqual(r["end"], end)
            if end == "crash":
                self.assertEqual(r["grade"]["letter"], "E")
                self.assertRegex(words(r), r"The recording stops 2\d m above the ground, while it was coming down at 14 m/s")

    def test_the_landing_is_told_as_it_was(self):
        t = words(one(sink=3.4, side=6.5)[1])
        self.assertRegex(t, r"touched down hard, with 3\.4 m/s \(under 2 is soft, 3 and more is hard\)")
        self.assertRegex(t, r"6\.5 m to the right of the centreline")
        self.assertNotRegex(t, r"\b(None|nan|inf)\b")

    def test_a_crash(self):
        R = example.flight()
        i = next(i for i, r in enumerate(R) if r[1] == "APPROACH") + 300
        x = [list(r) for r in R[:i]]
        for k in range(12):      # into a hill: it stops within a second and hangs there, on its side
            r = list(x[-1])
            r[0], r[7], r[11], r[13] = r[0] + 0.1, 0.0, 70.0, 0.0
            x.append(r)
        f = list(flightlog.read(example.text(x).split("\n")))[0]
        r = debrief.report(f, (), HOME)
        self.assertEqual((r["end"], r["grade"]["letter"]), ("crash", "E"))
        self.assertIn("Crash", [e["name"] for e in r["events"]])
        self.assertIsNone(section(r, "landing"))

    def test_a_takeoff_broken_off(self):
        R = [list(r) for r in example.flight() if r[1] in ("PARKED", "TAKEOFF")][:80]
        x = R[-1]
        for k in range(120):
            x = list(x)
            x[0], x[7], x[1] = x[0] + 0.1, max(0.0, x[7] - 0.8), "ROLLOUT"
            x[4] += x[7] * 0.1
            R.append(x)
        f = list(flightlog.read(example.text(R).split("\n")))[0]
        r = debrief.report(f, (), HOME)
        self.assertEqual((r["end"], r["grade"], r["name"]), ("broken off", None, "HOME/09: takeoff broken off"))
        self.assertRegex(r["say"], "did not fly")

    def test_it_went_round(self):
        for off, kind in ((0.0, "mark"), (30.0, "bad")):      # somebody ordered it, or it was far beside the runway
            R = example.flight()
            i = next(i for i, r in enumerate(R) if r[1] == "APPROACH" and r[14] < 45)
            j = next(i for i, r in enumerate(R) if i > 1000 and abs(r[8] - 270) < 1)
            a = [r[:21] + [off] + r[22:] if r[1] == "APPROACH" else r for r in R[:i]]
            up = [[a[-1][0] + 0.1 * k, "AIR", "LNAV", "VNAV", a[-1][4] + 8 * k, a[-1][5] + 0.5 * k] + a[-1][6:13] + [5.0, a[-1][14] + 0.5 * k] + a[-1][15:36] + ["CLB"] + a[-1][37:] for k in range(1, 121)]
            d = up[-1][0] + 60 - R[j][0]
            L = list(flightlog.read(example.text(a + up + [[r[0] + d] + r[1:] for r in R[j:]]).split("\n")))
            self.assertEqual(len(L), 1)
            r = debrief.report(L[0], (), HOME)
            self.assertEqual([e["kind"] for e in r["events"] if e["name"] == "Go-around"], [kind])
            self.assertRegex(r["say"], "It went round once before it landed")
            self.assertRegex(words(r), r"At 45 m it broke off the landing and went round" + (": it was 30 m beside the centreline" if off else r"\."))
            self.assertAlmostEqual(r["measures"]["sink"], 1.5, delta=0.11)      # the landing is that of the second try

    def test_the_game_stood_still(self):
        R = [list(r) for r in example.flight()]
        a = [r for r in R[:1400]]
        still = [[a[-1][0] + 0.1 * k] + a[-1][1:7] + [0.0] + a[-1][8:13] + [0.0] + a[-1][14:] for k in range(1, 50)]
        rest = [[r[0] + 5] + r[1:] for r in R[1400:]]
        r = debrief.report(list(flightlog.read(example.text(a + still + rest).split("\n")))[0], (), HOME)
        self.assertRegex(words(r), "game stood still for a moment")
        self.assertEqual(r["grade"]["letter"], "A")      # nobody flew badly there

    def test_part_of_a_flight(self):
        """The computer in the plane keeps only the last minutes: that is the normal case"""
        T = example.text(example.flight(sink=2.9)).split("\n")
        r = debrief.report(list(flightlog.read(T[2000:]))[0], (), HOME)
        self.assertRegex(words(r), "takeoff is missing")
        self.assertIsNone(section(r, "takeoff"))
        self.assertAlmostEqual(r["measures"]["sink"], 2.9, delta=0.11)
        r = debrief.report(list(flightlog.read(T[:2000]))[0], (), HOME)
        self.assertRegex(words(r), "landing is missing")
        self.assertEqual((r["end"], r["whole"]), ("air", False))

    @unittest.skipUnless(GUIDE.is_file(), "no guide here")
    def test_the_words_of_the_guide(self):
        """Where to change something is written as on the screens of the aircraft"""
        t = GUIDE.read_text(encoding="utf-8").upper()
        src = (APP / "ppsuite" / "debrief.py").read_text(encoding="utf-8")
        W = {w.strip(" .()") for s in re.findall(r'"((?:PERF|AIRPORTS|HILLTOP)[^"]*)"', src) for w in re.split(r">|;|,| and | on the runway's | page| shows how much runway the takeoff needs", s)}
        W = {w for w in W if w}
        self.assertGreater(len(W), 15)
        for w in W:
            self.assertIn(w.upper(), t, w)

    @unittest.skipUnless(GUIDE.is_file(), "no guide here")
    def test_the_manual_is_fresh(self):
        """Manual.html is made from the two texts and the pictures, and is what the button Manual shows"""
        import runpy
        book = APP.parent.parent / "tools" / "book" / "page.py"
        self.assertEqual(runpy.run_path(str(book))["build"](), (APP.parent.parent / "Manual.html").read_text(encoding="utf-8"), "run tools/book/page.py")

    def test_better_or_worse(self):
        L = [one(t0=1790000000 + 4000 * i, sink=s)[1] for i, s in enumerate((3.4, 3.2, 3.0, 2.0, 1.8, 1.6))]
        up, down = debrief.trend(L), debrief.trend(L[::-1])
        W = lambda T: next(s["way"] for s in T["series"] if s["key"] == "sink")
        self.assertEqual((W(up), W(down)), ("better", "worse"))
        self.assertEqual(next(s["way"] for s in up["series"] if s["key"] == "side"), "same")
        self.assertRegex(" ".join(t["text"] for t in up["say"]), r"Touchdown: better, from 3\.2 m/s to 1\.8 m/s")
        self.assertRegex(" ".join(t["text"] for t in debrief.trend(L[:3])["say"]), "it lands hard. It keeps happening")
        self.assertEqual(debrief.trend([])["series"], [])

    def test_hovering_with_places(self):
        """Lines without a message only say where it was"""
        L = ["2026-12-23 05:00:%02d;%d;%s;%d;%d;0;%s" % (t, t, "PARKED" if t > 40 else "AIR", 5 * t, 64 + min(t, 41 - t, 20), {1: "TAKEOFF", 41: "LANDED"}.get(t, "")) for t in range(1, 42)]
        d = tempfile.mkdtemp()
        try:
            q = flights.work([], {"hover_log.txt": "\n".join(L)}, d)["flights"]
            r, w = flights.load([d], q[0]["id"])
            self.assertEqual((len(q), r["notes"], w["n"], [t for _, t in w["say"]]), (1, [], 41, ["TAKEOFF", "LANDED"]))
        finally:
            shutil.rmtree(d)

    def test_hovering(self):
        D = json.loads((APP / "tests" / "data" / "hover_flights.json").read_text(encoding="utf-8"))
        want = {"good": "A", "failed": "D", "fell": "E", "too_heavy": None, "no_progress": "C", "tips": None, "refused": None}
        d = tempfile.mkdtemp()
        try:
            for n, F in D.items():
                r = flights.work([], F, d)
                self.assertEqual(len(r["flights"]), 1, n)
                q = r["flights"][0]
                if n in want:
                    self.assertEqual((q["grade"] or {}).get("letter"), want[n], n)
                rep, w = flights.load([d], q["id"])
                self.assertEqual((w["kind"], len(w["x"]), w["u"] == sorted(w["u"])), ("hover", w["n"], True))
                self.assertNotRegex(words(rep), r"\b(None|nan)\b")
                self.assertRegex(" ".join(rep["notes"]), "straight line")
        finally:
            shutil.rmtree(d)


class TestHuge(unittest.TestCase):
    def test_a_recording_of_100_megabytes(self):
        """It goes to the disk in pieces, is read by a process of its own, and the page gets a few hundred kilobytes. Meanwhile the program answers"""
        c, d = Client(), tempfile.mkdtemp()
        try:
            p = Path(d) / "log.csv"
            with open(p, "w") as f:
                n = 0
                while f.tell() < 101e6:
                    f.write(example.text(example.flight(t0=1790000000 + 1000 * n, sink=1.5 + n % 3)))
                    n += 1
            with open(p, "rb") as f:
                s, _, a = c.raw("POST", c.base + "uplog", f, {"Content-Type": "application/octet-stream", "X-Name": "log.csv", "Content-Length": str(p.stat().st_size), "Origin": "http://" + c.host})
            self.assertEqual(s, 200, a)
            r = c.post("after", up=[json.loads(a)["up"]])
            slow, seen, done = 0, 0, None
            t0 = time.time()
            while not done and time.time() - t0 < 400:      # (a few seconds at home, minutes on a busy build machine)
                t = time.time()
                c.post("prefs")
                slow = max(slow, time.time() - t)
                a = c.post("job", job=r["job"], after=seen)
                seen += len(a["events"])
                done = a if a["state"] != "running" else None
                time.sleep(0.05)
            self.assertIsNotNone(done, "still reading")
            self.assertEqual(done["state"], "done", done)
            self.assertLess(slow, 4 if os.environ.get("CI") else 1)      # (GitHub's machines are busy with four test files at once)
            self.assertGreater(seen, 20)      # it says how far it is
            L = done["result"]["flights"]
            self.assertEqual(len(L), n)
            self.assertAlmostEqual(L[0]["measures"]["sink"], 1.5 + (n - 1) % 3, delta=0.11)
            f = c.post("flight", job=r["job"], id=L[0]["id"])
            self.assertLess(len(json.dumps(f)), 1_500_000)
            self.assertLessEqual(f["data"]["n"], flights.ROWS)
            self.assertEqual(list(Path(c.app.tmp).glob("up-*")), [])      # the copy is gone
        finally:
            c.close()
            shutil.rmtree(d)

    def test_one_endless_flight(self):
        """Ten hours in the air do not fill the memory"""
        R = [r for r in example.flight() if r[1] == "AIR"][1000:1700]
        S = flightlog.Splitter()
        for k in range(500):
            for r in R:
                q = flightlog.row(",".join("%s" % v for v in r))
                q["t"] += k * len(R) / 10
                for i, c in ((4, "x"), (6, "z")):
                    q[c] += k * (R[-1][i] - R[0][i] + R[1][i] - R[0][i])
                self.assertIsNone(S.feed(q))
        self.assertGreater(S.cur.u[-1], 34900)
        self.assertLessEqual(len(S.cur), 70000)


class TestPage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.c = Client()

    @classmethod
    def tearDownClass(cls):
        cls.c.close()

    def up(self, name, data):
        s, _, a = self.c.raw("POST", self.c.base + "uplog", data, {"Content-Type": "application/octet-stream", "X-Name": name, "Origin": "http://" + self.c.host})
        return s, json.loads(a)

    def test_files_by_name(self):
        T = example.text(example.flight()).split("\n")
        L = [self.up(n, "\n".join(t).encode())[1] for n, t in (("log (1).csv", T[1200:]), ("log.old", T[:1200] + [""]))] + [self.up(n, t)[1] for n, t in (("airports.txt", example.AIRPORTS.encode()), ("photo.png", b"x"), ("../../x/lperf.txt", b"{}"))]
        self.assertEqual([("up" in q) for q in L], [True, True, True, False, True])
        r = self.c.post("after", up=[q["up"] for q in L if "up" in q])
        a, ev = self.c.wait(r)
        self.assertEqual(a["state"], "done", a)
        self.assertEqual([(f["name"], f["whole"]) for f in a["result"]["flights"]], [("HOME/09 → HOME/09", True)])
        self.assertTrue(a["result"]["airports"])
        self.assertEqual(self.c.post("after", up=["0" * 16])["_status"], 400)      # unknown

    def test_only_the_own_page(self):
        s, _, _ = self.c.raw("POST", "/wrong/uplog", b"x", {"Content-Type": "application/octet-stream", "X-Name": "log.csv"})
        self.assertNotEqual(s, 200)
        s, _, _ = self.c.raw("POST", self.c.base + "uplog", b"x", {"Content-Type": "text/plain", "X-Name": "log.csv"})
        self.assertEqual(s, 400)
        for i in ("../../etc/passwd", "1/../2", "", None, "9" * 40, {"a": 1}):
            self.assertEqual(self.c.post("flight", id=i)["_status"], 404)

    def test_the_example(self):
        a, _ = self.c.wait(self.c.post("example"))
        L = a["result"]["flights"]
        self.assertEqual(len(L), 6)
        self.assertGreater(L[0]["grade"]["points"], L[-1]["grade"]["points"] + 20)
        self.assertTrue(all(s["way"] == "better" for s in a["result"]["trend"]["series"]))

    def test_remembered(self):
        """The flights of an aircraft that was opened from the disk stay, until the player says no"""
        c, d = self.c, tempfile.mkdtemp()
        try:
            shutil.copy(APP / "tests" / "data" / "pp_vquad.nbt", d)
            o, _, _ = c.open(d)
            first, both = example.text(example.flight()), example.text(example.flight()) + example.text(example.flight(t0=1790008000))
            part = "\n".join(first.split("\n")[1500:])
            for t, n, new in ((part, 1, 1), (first, 1, 0), (part, 1, 0), (both, 2, 1), (example.text(example.flight(t0=1790016000)), 3, 1)):      # the same flight with more and then with less of it stays one flight
                a, _ = c.wait(c.post("after", open=o, files={"log.csv": t, "airports.txt": example.AIRPORTS}))
                self.assertEqual(len(a["result"]["flights"]), n)
                self.assertEqual(sum(f["new"] for f in a["result"]["flights"]), new)
                self.assertTrue(n == 1 and new or all(f["whole"] for f in a["result"]["flights"]))
            other = Client()      # the program was started again
            try:
                o2, _, _ = other.open(d)
                r = other.post("flights", open=o2)
                self.assertEqual(len(r["flights"]), 3)
                self.assertGreater(len(other.post("flight", open=o2, id=r["flights"][0]["id"])["data"]["u"]), 500)
                self.assertEqual(other.post("forget", open=o2)["_status"], 400)      # not without a yes
                self.assertEqual(other.post("forget", open=o2, yes=True)["flights"], 3)
                self.assertEqual(other.post("flights", open=o2)["flights"], [])
            finally:
                other.close()
        finally:
            shutil.rmtree(d)

    def test_room_is_limited(self):
        r = one()[1]
        k = "testroom"
        try:
            for i in range(flights.KEEP + 5):
                flights.remember(k, dict(r, id=str(1000 + i)), {"n": 1})
            L = flights.remembered(k)
            self.assertEqual((len(L), min(L)), (flights.KEEP, "1005"))
        finally:
            shutil.rmtree(flights.shelf(k), ignore_errors=True)

    def test_the_recording_in_the_world_is_only_read(self):
        from ppsuite import install
        c, d = self.c, Path(tempfile.mkdtemp())
        old = install.world_of, install.folder
        try:
            shutil.copy(APP / "tests" / "data" / "pp_vquad.nbt", d)
            o, _, _ = c.open(d)
            (d / "7").mkdir()
            p = d / "7" / "log.csv"
            p.write_text(example.text(example.flight()))
            was = p.read_bytes(), p.stat().st_mtime_ns, sorted(q.name for q in p.parent.iterdir())
            install.world_of, install.folder = lambda *_: d, lambda w, i: d / "7"
            c.app.jobs[o].result["view"]["computer"] = 7
            a, _ = c.wait(c.post("after", open=o))
            self.assertEqual(len(a["result"]["flights"]), 1)
            self.assertEqual((p.read_bytes(), p.stat().st_mtime_ns, sorted(q.name for q in p.parent.iterdir())), was)
        finally:
            install.world_of, install.folder = old
            shutil.rmtree(d)

    def test_light_or_dark(self):
        self.assertNotIn(b"data-theme", self.c.raw("GET", self.c.base)[2])
        self.c.post("prefs", theme="light")
        self.assertIn(b'<html lang="en" data-theme="light">', self.c.raw("GET", self.c.base)[2])
        self.c.post("prefs", theme='"><script>')
        self.assertNotIn(b"data-theme", self.c.raw("GET", self.c.base)[2])

    def test_every_colour_exists_twice(self):
        t = (APP / "web" / "theme.css").read_text(encoding="utf-8")
        dark, light, system = [dict(re.findall(r"(--[\w-]+):\s*([^;]+);", b)) for b in re.findall(r"\{([^{}]*)\}", t)]
        self.assertEqual(light, system)
        self.assertEqual(set(dark) - {"--mono", "--head"}, set(light))
        used = set(re.findall(r"var\((--[\w-]+)\)", "".join((APP / "web" / n).read_text(encoding="utf-8") for n in ("style.css", "flight.css"))))
        self.assertEqual(used - set(dark), set())
        tones = set(re.findall(r"tone\('([\w-]+)'\)", "".join(p.read_text(encoding="utf-8") for p in (APP / "web").glob("*.js"))))
        self.assertEqual({"--" + n for n in tones} - set(dark), set())


class TestShare(unittest.TestCase):
    def page(self, **k):
        f, r = one(**k)
        return share.page(r, flights.data(f), APP / "web"), r

    def test_one_file_that_needs_nothing(self):
        t, r = self.page()
        self.assertNotRegex(t, r"(src|href)\s*=\s*[\"'](?!data:)")
        self.assertNotRegex(re.sub(r"http://www\.w3\.org/\S+", "", t), r"https?://")
        self.assertIn("default-src 'none'", t)
        self.assertNotRegex(t, r"@import|\burl\(")
        self.assertLess(len(t), 900_000)
        self.assertEqual(len(re.findall(r"</script>", t)), 2)

    def test_the_place_in_the_world_stays_secret(self):
        t, r = self.page()
        d = json.loads(re.search(r'id="flight">(.*?)</script>', t, re.S)[1])
        self.assertEqual((d["data"]["at"][0], d["data"]["at"][2]), (0, 0))
        w, a = d["report"]["runways"][0], r["runways"][0]
        self.assertEqual((w["x"], w["z"]), (-60.0, 0.0))      # the runway begins 60 m behind the place where it stood
        self.assertNotEqual((a["x"], a["z"]), (w["x"], w["z"]))
        self.assertNotIn("%.0f" % example.PLACE["z"], json.dumps(d["report"]["runways"]))
        self.assertNotIn(str(Path.home()), t)

    def test_names_cannot_break_out(self):
        saved = measure.airports({"</script><b>&/09": {"x": 1000, "z": 2000, "crs": 90, "len": 1600, "elev": 63}})
        f, r = one(saved=saved)
        t = share.page(r, flights.data(f), APP / "web")
        self.assertNotIn("</script><b>", t)
        self.assertRegex(share.file_name(r), r"^Flight-[\w\-]+\.html$")

    @unittest.skipUnless(shutil.which("node"), "no node")
    def test_the_script_is_whole(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "a.js"
            p.write_text(share.bundle(APP / "web"), encoding="utf-8")
            r = subprocess.run(["node", "--check", str(p)], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
