"""python3 -m unittest tests/test_land.py      (from suite/app). The heights of the land, on made-up worlds. PP_LAND = the folder of a real, closed world with both sources: is only read."""
import base64
import math
import os
import random
import shutil
import sqlite3
import struct
import sys
import tempfile
import time
import unittest
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import Client  # noqa: E402  (this one also finds the program)
import landmade as made  # noqa: E402
from ppsuite import heights as H, install, landpage, strips, unpack  # noqa: E402

REAL = Path(os.environ.get("PP_LAND") or "/nowhere")


def snap(d):
    return {p.relative_to(d).as_posix(): (p.stat().st_mtime_ns, p.read_bytes()) for p in Path(d).rglob("*") if p.is_file()}


class Flat(made.Land):
    """Flat grass at Y 63 with what a test puts there: things = [(x0, z0, x1, z1, top)]"""

    def __init__(self, things=(), y=63, unknown=None):
        self.things, self.y, self.unknown = things, y, unknown

    def ground(self, x, z):
        return next((q[4] for q in self.things if q[0] <= x < q[2] and q[1] <= z < q[3]), self.y)

    def tree(self, x, z, g):
        return False

    def column(self, x, z):
        return [(made.GRASS, self.ground(x, z) - 1, self.ground(x, z)), (made.STONE, self.base, self.ground(x, z) - 1)] if self.known(x, z) else None

    def same(self, px, pz):
        a, b = px * 64, pz * 64
        if type(self) is Flat and not self.unknown and not any(q[0] < a + 64 and q[2] > a and q[1] < b + 64 and q[3] > b for q in self.things):
            return "flat"

    def known(self, x, z):
        return not (self.unknown and self.unknown(x, z))


class Case(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)

    def dh(self, L, box, name="a.sqlite", **k):
        p = str(Path(self.d) / name)
        made.distant(p, L, box, **k)
        return {"kind": "server", "how": "dh", "name": "Test land", "path": p, "world": None}

    def mca(self, L, box, name="region", **k):
        p = Path(self.d) / name
        made.regions(p, L, box, **k)
        return {"kind": "world", "how": "region", "name": "Test land", "path": str(p), "world": None}

    def land(self, s):
        L = H.Land(s, helpers=1)
        self.addCleanup(L.close)
        return L


class TestUnpack(unittest.TestCase):
    def text(self):
        r = random.Random(4)
        return b" ".join(b"hill %d of %d at %s" % (i, r.randrange(300), r.choice([b"north", b"south", b"the lake"])) for i in range(400))

    def test_zstandard_by_hand(self):
        d = self.text()
        self.assertEqual(unpack.zstd_slow(made.zstd_plain(d)), d)
        self.assertEqual(unpack.zstd_slow(struct.pack("<IBB", 0xFD2FB528, 0x20, 7) + struct.pack("<I", 7 << 3 | 2 | 1)[:3] + b"x"), b"x" * 7)
        gold = base64.b64decode(GOLD)
        self.assertEqual(unpack.zstd_slow(gold), b"".join(b"X%d Z%d Y%d;" % (i * 7, i * i % 97, 60 + i % 13) for i in range(300)))

    def test_zstandard_against_the_real_one(self):
        try:
            from compression import zstd as Z
        except ImportError:
            self.skipTest("only from Python 3.14 on")
        r = random.Random(1)
        for i in range(60):
            d = bytes(int(r.expovariate(r.choice((.01, .1, 1)))) & 255 for _ in range(r.randrange(1, 9000)))
            d += d[:r.randrange(len(d))] + d[len(d) // 2:]
            self.assertEqual(unpack.zstd_slow(Z.compress(d, level=r.choice((-3, 1, 3, 12, 19)))), d)

    def test_damaged_never_crashes(self):
        r, gold = random.Random(2), base64.b64decode(GOLD)
        lz = made.lz4_plain(b"hello " * 50)
        for i in range(400):
            for data, f in ((gold, unpack.zstd_slow), (gold, unpack.zstd), (lz, unpack.lz4), (made.lzma.compress(b"abc" * 99), unpack.xz)):
                q = bytearray(data)
                for _ in range(r.randrange(1, 4)):
                    q[r.randrange(len(q))] = r.randrange(256)
                try:
                    f(bytes(q[:r.randrange(len(q))] if i % 3 == 0 else q))
                except unpack.Broken:
                    pass

    def test_lz4(self):
        # letters "abcd", then 4 back 20 long, then the last letters
        self.assertEqual(bytes(unpack.lz4_block(b"\x4fabcd\x04\x00\x01" + b"\x50wxyz!")), b"abcd" + b"abcd" * 5 + b"wxyz!")
        self.assertEqual(bytes(unpack.lz4_block(b"\x1fa\x01\x00\xff\x00" + b"\x10b")), b"a" * (1 + 19 + 255) + b"b")
        block = b"\x4fabcd\x04\x00\x01" + b"\x50wxyz!"
        frame = struct.pack("<IBBB", 0x184D2204, 0x40, 0x40, 0) + struct.pack("<I", len(block)) + block + struct.pack("<I", 0)
        self.assertEqual(unpack.lz4(frame), b"abcd" * 6 + b"wxyz!")
        for bad in (b"\x4fab", b"\x10a\x05\x00", frame[:-9]):
            with self.assertRaises(unpack.Broken):
                unpack.lz4_block(bad) if bad is not frame[:-9] else unpack.lz4(bad)


GOLD = "KLUv/WCXDr0lAPqDXA8PoCU5BgNEc1KEFBm4/6YG+gDuAOsAVNbt6KSnEWIXI6peRSIdiRJ7EIV1GqrpJxTRg5BhnyCzboGQeuYyXbJwrOPNZI+bwk42ef1q6nqometDM9dtpq6nTF4XmcJeMZMdw1iPMBidUqYfClIPKGZ9Tgy7mUTPkpouJWG9SBI7jkiPEapOIoj9Qk56iMv6hLFbhuqJQdkFY6jXRWRHC6IeFpadKqb6UUj0QBGuz8RMN4nKnhFiXSJieoWlY8r1SEAgF/ioEwKCuMAk/Q4QhAs8PRwgSAsc2McAAVpgsm4FCM4CJ/UkQGAW2KYLAYKywCW9BhCQBbboKIBgLHD2EEAgFpg6BSAICxz9AEGwwKEHQHndhnJEQsz1ihDXMYTI6xFCFHbKyX6Y1gMmRp9LmW6WSD0rzbpUGvaijI6TNT0mwzpJJvaLlB4iqfqEROyWJz0Ry7ogYq/DUB0NKXsYDnUqjOxHSNQDoWWfwalughI9A8N1CZzpFbCyYy7WI2M64Um/O7ke7o762Em3uulJF9iFjqzXXFJHOZseciWd4iz6hcsewvXJoxta6HkWXc6ol1l2LLPoUVbSicym31hSD2NkfcQCu4VNz2AkXYId9Uq5jljSAyum05VYP6vKHqxm+lSF60YVPaemukxZ9pIi6hiVPaKGOoWi7JehekjCPhhWZT2sxk5VofpRUfZANdRnKrKbFFHPKMsuUVO9Qi3RMQ/XI2c6IVX2OxLr4Simj9HSrUiuJ9FRFyKSXkNPR6HAHkJknYKS+gWy6SHQJX3SohvO2fNm6nJz9LI5dKw5etRMnWjOfjMWPcyU9JGx6RaT1DMMWZcwB/bKpyMKSQ+Uo04ncv1Mlh5MYvqUiHUjqew5MtNlJFwvEYmOIVM9Qiw7BZmoX2YPGUN9MCi7XYTqaTF2sSjrVXHSkQKxBwVVpwmRfhKJPUiE9Ymo6RbiiJ65YZc064UhqOOFkOlxIaKThbB+FSJ7qBDYh0IEQbDJpG4YxKbnBSnpckEselmQ7FhBelSQ6ERBQr8JEj1MEOojQbJbBLHoGYKUdAlBbHplUkdMsh6YgZ0un36WJD1YHvWplOtGufScjOkyKdZLsrJj5EyPyHCdQi7RL6d6SLTsg0jU7TCyp+FQF0PKXoWhOhKOPQjLOg2e9BNE7EGQqk+gSLeAJ/bMw7pkTS+8iI53hj3uzDrZIfWrk+mhbui2bnOTPeUKu8jl9Yqr6xhurke45zplXT+0vB7QCvucTXYz23qWYXQpk+lFhtRxzKzHmGEnsYh+YTU9hIX1CXZit5SeWFRdsBB7XZ10DIEhqBEgCIIQSPj1fwOxXiQSsA4RIAjinjHcsPj9n5YMZ0eL1rLVUQ8YPMYVdNUzmQJx2RmrXxgetxh67gBUs9SgFqTnfoxraF9ur+3V2JQC2gAyzixNasEWrcxbYpFotsKIYwRzZTLePjh0X4dsjuZGX/1QTQxydYB2AraBYHD1eNJI7WKF3hNzc5ZZQK/08qk21SkqphjcEnBLNDlPvqPiKcJvpRpD2NJvb0aIt3H8p6hpVZWK/wRY9zWzjxXK0U9FzzKVpRplTyo1yY8sKiGD9Cl23BuxHI3WVwE="


class TestReading(Case):
    BOX = (-3, -2, 3, 2)      # sections of 64: also west and north of zero

    def test_both_sources_say_the_same(self):
        L = made.Land()
        a, b = self.land(self.dh(L, self.BOX)), self.land(self.mca(L, self.BOX))
        r, seen = random.Random(3), set()
        for _ in range(3000):
            x, z = r.randrange(-192, 192), r.randrange(-128, 128)
            c = [q for q in L.column(x, z) if q[0] not in (made.AIR, made.WEED)]
            self.assertEqual(a.height(x, z), c[0][2], (x, z))
            self.assertEqual(b.height(x, z), c[0][2], (x, z))
            A, B = [q.tile(0, x // 64, z // 64) for q in (a, b)]
            i = z % 64 * 64 + x % 64
            g = next(q[2] for q in c if q[0] not in (made.LEAF, made.LOG))
            self.assertEqual(A.low[i], g)
            self.assertIn(B.low[i], (g, g + 4))      # (the game counts a trunk as ground)
            self.assertEqual((A.wet[i], B.wet[i]), (c[0][0] == made.WATER,) * 2)
            seen.add(c[0][0])
        self.assertEqual(seen, {made.GRASS, made.LEAF, made.WATER})
        self.assertIsNone(a.height(5000, 5000))
        self.assertIsNone(b.height(5000, 5000))
        self.assertEqual(a.grid(-192, -128, 12, 8, 32), b.grid(-192, -128, 12, 8, 32))
        self.assertEqual(a.grid(-256, -128, 4, 2, 128)[0], None)      # half of it is known
        self.assertAlmostEqual(a.r.area(), 6 * 4 * 4096 / 1e6)
        self.assertAlmostEqual(b.r.area(), 6 * 4 * 4096 / 1e6)

    def test_every_way_of_packing(self):
        L = made.Land()
        want = self.land(self.mca(L, (0, 0, 1, 1), "r2")).tile(0, 0, 0).top
        for form, mode in ((2, 0), (2, 1), (2, 2), (2, 3), (2, 4), (1, 0), (1, 1), (1, 3)):
            t = self.land(self.dh(L, (0, 0, 1, 1), "%d%d.sqlite" % (form, mode), form=form, mode=mode)).tile(0, 0, 0)
            self.assertEqual(t.top, want, (form, mode))
        for how in (1, 3, 4):
            self.assertEqual(self.land(self.mca(L, (0, 0, 1, 1), "how%d" % how, how=how)).tile(0, 0, 0).top, want, how)
        q, unpack.QUICK = unpack.QUICK, None      # an older Python
        try:
            self.assertEqual(self.land(self.dh(L, (0, 0, 1, 1), "slow.sqlite")).tile(0, 0, 0).top, want)
        finally:
            unpack.QUICK = q

    def test_unknown_packing_is_said_and_the_region_files_help(self):
        s = self.dh(made.Land(), (0, 0, 1, 1), mode=9)
        a = self.land(s)
        self.assertIsNone(a.height(5, 5))
        self.assertGreater(a.bad, 0)
        self.assertIn("does not know", a.r.why)
        r = self.mca(made.Land(), (0, 0, 1, 1))
        w = Path(self.d) / "w"
        w.mkdir()
        shutil.move(r["path"], w / "region")
        b = self.land(dict(s, how="both", region=str(w / "region"), world=str(w), kind="world"))
        self.assertEqual(b.height(5, 5), max(q[2] for q in made.Land().column(5, 5) if q[0] not in (made.AIR, made.WEED)))

    def test_very_low_and_very_high(self):
        class L(made.Land):
            base, height = -128, 1024

            def ground(self, x, z):
                return -100 if x < 20 else 700 if x < 40 else 0

            def tree(self, x, z, g):
                return False

            def column(self, x, z):
                g = self.ground(x, z)
                return [(made.STONE, self.base, g)]
        a, b = self.land(self.dh(L(), (-2, 0, 2, 2))), self.land(self.mca(L(), (-2, 0, 2, 2)))
        a.r.base = -128      # (a server does not say how deep its world is; for a world the region files say it)
        for q in (a, b):
            self.assertEqual([q.height(x, 3) for x in (-60, 19, 20, 39, 40)], [-100, -100, 700, 700, 0])
        self.assertEqual(H.world_bottom(Path(self.d) / "region"), -128)
        m = H.read(H.write(None, b, [], (-128, 0, 128, 128))["data"])
        self.assertEqual(H.look(m, 25, 3), 446)      # (= 446 or more)
        self.assertEqual(H.look(m, -60, 3), -62)

    def test_depth_of_a_server_by_its_sea(self):
        class L(made.Land):
            base = 0
        self.assertEqual(self.land(self.dh(L(), (0, 0, 4, 4))).r.base, 0)
        self.assertEqual(self.land(self.dh(made.Land(), (0, 0, 4, 4), "b.sqlite")).r.base, -64)
        self.assertEqual(self.land(self.dh(Flat(), (0, 0, 2, 2), "c.sqlite")).r.base, -64)      # no sea: as in a normal world

    def test_half_known(self):
        L = Flat(unknown=lambda x, z: x >= 48 or 0 <= z < 16 and x < 16)
        for a in (self.land(self.dh(L, (0, 0, 2, 1))), self.land(self.mca(L, (0, 0, 2, 1)))):
            self.assertEqual([a.height(x, 20) for x in (0, 47, 48, 100)], [63, 63, None, None])
            self.assertIsNone(a.height(3, 3))
            self.assertEqual(a.grid(0, 0, 4, 2, 32), [None, None, None, None, 63, None, None, None])
            self.assertEqual(a.grid(0, 0, 4, 2, 32, share=0.4), [63, 63, None, None, 63, 63, None, None])

    def test_what_the_rough_sections_do_not_know_yet(self):
        old, new = Flat(), Flat([(10, 10, 12, 12, 200)])
        s = self.dh(old, (0, 0, 2, 2))
        n = self.dh(new, (0, 0, 1, 1), "new.sqlite")
        a, b = sqlite3.connect(s["path"]), sqlite3.connect(n["path"])
        r = b.execute("SELECT Data, NorthAdjData, WestAdjData FROM FullData WHERE DetailLevel = 0 AND PosX = 0 AND PosZ = 0").fetchone()
        a.execute("UPDATE FullData SET Data = ?, NorthAdjData = ?, WestAdjData = ?, ApplyToParent = 1 WHERE DetailLevel = 0 AND PosX = 0 AND PosZ = 0", r)
        a.commit()
        a.close()
        b.close()
        L = self.land(s)
        self.assertEqual(L.grid(0, 0, 1, 1, 128), [200])
        self.assertEqual(L.highest()[:3], (200, 10, 10))
        self.assertEqual(L.height(100, 100, 4), 63)

    def test_rough_sections_missing(self):
        s = self.dh(made.Land(), (0, 0, 4, 4), odd=lambda l, x, z, r: l != 2 and not (l == 3))
        t = self.dh(made.Land(), (0, 0, 4, 4), "all.sqlite")
        self.assertEqual(self.land(s).tile(2, 0, 0).top, self.land(t).tile(2, 0, 0).top)

    def test_things_in_the_air(self):
        class L(Flat):
            def column(self, x, z):
                c = Flat.column(self, x, z)
                if 20 <= x < 30 and 20 <= z < 26:
                    return [(made.IRON, 160, 164)] + c      # something small, 97 m up
                if x >= 64 and z < 64:
                    return [(made.STONE, 150, 170)] + c      # an island
                if 40 <= x < 44 and z < 4:
                    return [(made.STONE, 80, 90)] + c      # a bridge 17 m up
                return c
        a = self.land(self.dh(L(), (0, 0, 2, 1)))
        self.assertEqual([a.height(x, z) for x, z in ((25, 22), (80, 30), (41, 2), (5, 5))], [63, 170, 90, 63])

    def test_damaged(self):
        def odd(l, x, z, r):
            if l == 0 and x == 0:
                r["Data"] = r["Data"][:len(r["Data"]) // 2]
            if l == 0 and x == 1:
                r["Mapping"] = made.zstd(b"\0\0\0\x05\0")
            if l == 0 and x == 2:
                r["Data"] = made.zstd(b"\xff" * 5000)
            if l == 0 and x == 3:
                r["Data"] = None
        a = self.land(self.dh(made.Land(), (0, 0, 5, 1), odd=odd))
        self.assertEqual([a.height(x * 64 + 9, 9) is None for x in range(5)], [True, True, True, True, False])
        self.assertGreaterEqual(a.bad, 3)
        s = self.dh(made.Land(), (0, 0, 6, 6), "cut.sqlite")
        b = Path(s["path"]).read_bytes()
        Path(s["path"]).write_bytes(b[:len(b) * 2 // 3])
        try:      # what is there can be read, or it is said that it cannot: but no other error
            L = self.land(s)
            [L.height(x * 64 + 9, z * 64 + 9) for x in range(6) for z in range(6)]
        except H.LandError:
            pass
        Path(s["path"]).write_bytes(b"no database at all" * 3000)
        with self.assertRaises(H.LandError):
            H.Land(s)
        db = sqlite3.connect(str(Path(self.d) / "old.sqlite"))
        db.execute("CREATE TABLE DhFullData (DhSectionPos TEXT)")
        db.commit()
        db.close()
        with self.assertRaisesRegex(H.LandError, "older version"):
            H.Land(dict(s, path=str(Path(self.d) / "old.sqlite")))
        m = self.mca(made.Land(), (0, 0, 8, 8))
        p = Path(m["path"]) / "r.0.0.mca"
        q = bytearray(p.read_bytes())
        q[8192 + 5:8192 + 60] = b"\x99" * 55      # the first chunk
        q[4:8] = b"\xff\xff\xff\x01"      # the second lies outside of the file
        p.write_bytes(q[:-5000])
        M = self.land(m)
        self.assertIsNone(M.height(3, 3))
        self.assertIsNone(M.height(20, 3))
        self.assertIsNotNone(M.height(3, 100))
        self.assertGreaterEqual(M.bad, 2)

    def test_nothing_is_written_there(self):
        g, w = made.instance(self.d, made.Land(), (0, 0, 2, 2))
        p = w / "data" / "DistantHorizons.sqlite"
        # as while the game runs: the newest pages lie in the -wal file
        db = sqlite3.connect(str(p))
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("UPDATE FullData SET DataChecksum = 2 WHERE PosX = 0")
        db.commit()
        was = snap(g)
        for s in H.together(H.sources(g)) + H.sources(g):
            L = self.land(s)
            L.grid(0, 0, 4, 4, 32)
            L.highest()
            self.assertEqual(L.height(70, 70), next(q[2] for q in made.Land().column(70, 70) if q[0] not in (made.AIR, made.WEED)))
        self.assertEqual(snap(g), was)
        db.close()

    def test_sources(self):
        g, w = made.instance(self.d, made.Land(), (0, 0, 2, 2))
        (g / "saves" / "Empty" / "region").mkdir(parents=True)
        (g / "saves" / "Empty" / "level.dat").write_bytes(b"x")
        S = H.sources(g)
        self.assertEqual(sorted((s["kind"], s["how"], s["name"], s["km2"]) for s in S), [("server", "dh", "My Server!", 0.0), ("world", "dh", "My World", 0.0), ("world", "region", "My World", 0.0)])
        T = H.together(S)
        self.assertEqual(sorted((s["how"], s["name"]) for s in T), [("both", "My World"), ("dh", "My Server!")])
        self.assertEqual(H.sources(Path(self.d) / "nowhere"), [])

    def test_the_memory_of_region_files(self):
        s = self.mca(made.Land(), (0, 0, 8, 8))
        a = self.land(s).tile(3, 0, 0)
        L = self.land(s)
        L.r.parts = None      # it must not read again
        self.assertEqual(L.tile(3, 0, 0).top, a.top)
        p = Path(s["path"]) / "r.0.0.mca"
        os.utime(p, (1, 1))
        self.assertNotEqual(H.Regions(s["path"]).whole(0, 0, False), a)
        self.assertIs(H.Regions(s["path"]).whole(0, 0, False), False)

    def test_several_processes(self):
        s = self.dh(made.Land(), (0, 0, 9, 8), top=0)
        a, b = H.Land(s, helpers=2), self.land(s)
        self.addCleanup(a.close)
        L = b.r.have(0)
        self.assertEqual({(x, z): q for x, z, q in a.many(0, L, 32)}, {(x, z): q for x, z, q in b.many(0, L, 32)})


class TestFile(Case):
    def test_code(self):
        for y in range(-70, 500):
            v = H.code(y)
            self.assertTrue(1 <= v <= 255)
            if -63 <= y <= 446:
                self.assertIn(H.BOTTOM + 2 * v - y, (0, 1), y)
        self.assertIsNone(H.code(None))

    def test_runs(self):
        r = random.Random(5)
        for slack in (0, 1, 4):
            V, v = [], 60
            for _ in range(5000):
                v = max(1, min(255, v + r.randrange(-3, 4)))
                V += [0 if r.random() < 0.1 else v] * r.choice((1, 1, 2, 400 if r.random() < 0.01 else 3))
            b = H.pack(V, slack)
            W = b"".join(b[i:i + 1] * b[i + 1] for i in range(0, len(b), 2))
            self.assertEqual(len(W), len(V))
            self.assertTrue(all(b[1::2]))
            for a, c in zip(V, W):      # never too low, and unknown stays unknown
                self.assertTrue(a == c == 0 or a and a <= c <= a + slack, (a, c, slack))

    def test_file(self):
        L, land = made.Land(), self.land(self.dh(made.Land(), (-8, -6, 8, 6), top=5))
        p = Path(self.d) / "heights.dat"
        r = H.write(p, land, [{"x": 100, "z": -50, "crs": 90, "len": 300}], name="Mein Süßer Server! 2")
        data = p.read_bytes()
        self.assertEqual(data, r["data"])
        self.assertLessEqual(len(data), 60000)
        M = H.read(data)
        self.assertEqual([m["cell"] for m in M], [32, 128])
        self.assertRegex(M[0]["name"], r"^[A-Z0-9_-]{1,24}$")
        for m in M:
            self.assertEqual((m["x0"] % m["cell"], m["z0"] % m["cell"]), (0, 0))
        q = random.Random(6)
        for _ in range(2000):
            x, z = q.randrange(-512, 512), q.randrange(-384, 384)
            top = next(c[2] for c in L.column(x, z) if c[0] not in (made.AIR, made.WEED))
            self.assertGreaterEqual(H.look(M, x, z), top)
        for _ in range(60):      # and not higher than the highest place of the square
            x, z = q.randrange(-16, 16) * 32, q.randrange(-12, 12) * 32
            top = max(next(c[2] for c in L.column(x + a, z + b) if c[0] not in (made.AIR, made.WEED)) for a in range(32) for b in range(32))
            self.assertEqual(H.look(M, x + 5, z + 5), top + top % 2)
        self.assertIsNone(H.look(M, 90000, 0))
        self.assertFalse(list(Path(self.d).glob(".heights*")))

    def test_too_much_land_becomes_rougher(self):
        class Rough:
            """Land that cannot be packed well, without a file"""
            source = {"name": "big"}

            def box(self):
                return (-60000, -60000, 60000, 60000)

            def grid(self, x0, z0, w, h, cell, step=None, share=0.9):
                q = random.Random(x0 * 7 + z0)
                return [q.randrange(60, 300) for _ in range(w * h)]
        R = [{"x": x * 9000, "z": z * 9000, "crs": 0, "len": 500} for x in range(5) for z in range(3)]
        for runs in (R[:1], R[:3], R):
            r = H.write(None, Rough(), runs)
            self.assertLessEqual(r["bytes"], 60000)
            self.assertTrue(r["short"])
            H.read(r["data"])
        self.assertGreater(H.write(None, Rough(), R[:1])["maps"][0]["known"], 1000)

    def test_nothing_known(self):
        with self.assertRaisesRegex(H.LandError, "Distant Horizons on"):
            H.write(None, self.land(self.dh(Flat(), (0, 0, 1, 1))), [{"x": 900000, "z": 0, "crs": 0, "len": 500}])

    def test_not_a_map(self):
        for b in (b"hello\n", b"PPH1 32 0 0 2 1 2 X\n\x05\x01", b"PPH1 32 0 0 2 1 9 X\n\x05\x02", b"PPH1 32 0 0 2 1 2 X\n\x05\x00"):
            with self.assertRaises(ValueError):
                H.read(b)


class TestRunways(Case):
    R = {"x": 1000.0, "z": 3000.0, "crs": 0, "len": 600, "elev": 63}      # the aircraft comes from the south, flying north

    def test_hill_before_a_runway(self):
        land = self.land(self.dh(Flat([(960, 4000, 1040, 4100, 143), (600, 3400, 650, 3450, 90)]), (0, 32, 32, 100), top=5))
        A = strips.approach(land, self.R)
        self.assertEqual(len(A["hills"]), 1, A)      # the one beside the way in does not count
        q = A["hills"][0]
        self.assertTrue(990 <= q["d"] <= 1110 and q["h"] == 80 and q["y"] == 143, q)
        self.assertAlmostEqual(A["gs"], math.degrees(math.atan((80 + 15 - 3) / (1000 + 80))), delta=0.15)
        self.assertGreater(A["known"], 0.99)
        self.assertEqual(strips.say(A)[0], "yellow")
        B = strips.approach(land, strips.turned(self.R))      # from the other side nothing stands there
        self.assertEqual(B["hills"], [])
        self.assertEqual(B["gs"], 2.5)

    def test_low_things_and_steep_ones(self):
        land = self.land(self.dh(Flat([(990, 3300, 1010, 3310, 69)]), (0, 40, 32, 60), top=3))
        self.assertEqual(strips.approach(land, self.R, 1000)["hills"], [])      # 6 m high 300 m before it: the usual way passes over it
        land = self.land(self.dh(Flat([(900, 3300, 1100, 3400, 163)]), (0, 40, 32, 60), "b.sqlite", top=3))
        A = strips.approach(land, self.R, 1000)
        self.assertGreater(A["gs"], 12)
        self.assertEqual(strips.say(A)[0], "red")

    def test_unknown_land(self):
        land = self.land(self.dh(Flat(unknown=lambda x, z: z > 3700), (10, 42, 21, 64), top=3))
        A = strips.approach(land, self.R)
        self.assertLess(A["known"], 0.5)
        self.assertEqual(strips.say(A)[0], "gray")
        self.assertEqual(strips.say(strips.approach(land, dict(self.R, x=90000, elev=None)))[0], "gray")

    def test_sites(self):
        class L(made.Land):      # hills, with one flat valley from north to south and a lake
            def ground(self, x, z):
                if 700 <= x < 780 and 100 <= z < 1000:
                    return 71
                if x < 250:
                    return 55
                return made.Land.ground(self, x, z) + 20

            def tree(self, x, z, g):
                return False
        land = self.land(self.dh(L(), (0, 0, 17, 17), top=3))
        S = H.sites(land, (0, 0, 1088, 1088), 700, 30)
        self.assertTrue(S)
        s = S[0]
        self.assertTrue(all(700 <= q["x"] <= 780 and 90 <= q["z"] <= 1010 for q in (s["a"], s["b"])), s)
        self.assertEqual((s["move"], s["water"], s["elev"]), (0, 0, 71))
        self.assertAlmostEqual(math.hypot(s["a"]["x"] - s["b"]["x"], s["a"]["z"] - s["b"]["z"]), 700, delta=2)
        self.assertEqual([q["cost"] for q in S], sorted(q["cost"] for q in S))
        n = 0      # the blocks to move are counted, not guessed
        t = S[-1]
        dx, dz = strips.ways(t["a"]["crs"])
        if t["move"]:
            for x in range(0, 1088):
                for z in range(0, 1088):
                    u, w = x + 0.5 - t["a"]["x"], z + 0.5 - t["a"]["z"]
                    if 0 <= u * dx + w * dz <= 700 and abs(w * dx - u * dz) <= 15:
                        c = L().column(x, z)
                        n += abs(next(q[2] for q in c if q[0] not in (made.AIR, made.WEED)) - t["elev"])
            self.assertAlmostEqual(n, t["move"], delta=0.03 * n)

    def test_no_place(self):
        self.assertEqual(H.sites(self.land(self.dh(Flat(), (0, 0, 2, 2))), (0, 0, 128, 128), 1000), [])


class TestPage(Case):
    def setUp(self):
        super().setUp()
        self.g, self.w = made.instance(self.d, Flat([(300, 300, 340, 340, 120)]), (0, 0, 10, 10))
        self.pc = self.w / "computercraft" / "computer" / "4"
        self.pc.mkdir(parents=True)
        for n, t in (("fms.lua", "x"), ("aircraft.txt", "mine"), ("lperf.txt", "learned"), ("airports.txt", '{["LAKE/36"]={x=320,z=280,crs=360,len=200,elev=63}}')):
            (self.pc / n).write_text(t)
        (self.w / "session.lock").write_text("\u2603", encoding="utf-8")
        self.c = Client()
        self.addCleanup(self.c.close)
        L = self.c.post("lands", path=str(self.g))
        self.S = {s["name"]: s for s in L["games"][0]["sources"]}
        self.assertNotIn("path", str(L).lower())

    def test_world_from_the_list_to_the_computer(self):
        c, i = self.c, self.S["My World"]["id"]
        a = c.post("land", id=i)
        self.assertTrue(a["known"])
        self.assertEqual((a["top"]["y"], a["computers"][0]["computer"], a["computers"][0]["runways"][0]["name"]), (120, 4, "LAKE/36"))
        t = c.post("landtiles", id=i, l=0, tiles=[[4, 4], [5, 5], [99, 99]])["tiles"]
        self.assertIsNone(t[2]["h"])
        h = struct.unpack("<4096h", base64.b64decode(t[1]["h"]))
        self.assertEqual((h[0], h[63]), (120, 63))
        j = c.post("landmap", id=i, computer=4)
        r, ev = c.wait(j)
        self.assertEqual(r["state"], "done", r)
        self.assertEqual((r["result"]["top"], r["result"]["line"]), (120, 120))
        w = {q["name"]: q for q in r["result"]["ways"]}
        self.assertEqual(w["LAKE/36"]["light"], "red", w)      # a 57 m high rock 20 m before it
        self.assertEqual(set(w), {"LAKE/36", "LAKE/18"})
        was = snap(self.w)
        p = c.post("landplan", job=j["job"], computer=4)
        self.assertEqual((p["way"], p["forget"]), ("direct", []))
        self.assertEqual(c.post("landgive", plan=p["plan"])["_status"], 400)      # not without the yes
        self.assertEqual(snap(self.w), was)
        r = c.post("landgive", plan=p["plan"], yes=True)
        self.assertEqual(r["_status"], 200, r)
        now = snap(self.w)
        self.assertEqual({k for k in now if now[k] != was.get(k)}, {"computercraft/computer/4/heights.dat"})
        self.assertEqual(set(was) - set(now), set())      # aircraft.txt and what it learned stay
        self.assertEqual(H.look(H.read((self.pc / "heights.dat").read_bytes()), 310, 310), 120)
        self.assertEqual(c.post("undo", backup=r["backup"])["_status"], 200)
        self.assertEqual(set(snap(self.w)), set(was))
        g = c.post("landfile", job=j["job"])
        s, head, data = c.raw("GET", c.base + g["get"])
        self.assertEqual((s, data[:5]), (200, b"PPH1 "))
        self.assertIn("heights.dat", head["Content-Disposition"])

    def test_helicopter_with_pads(self):
        """no fms.lua and no runway: its pads are in hover_cfg.txt"""
        c, i, pc = self.c, self.S["My World"]["id"], self.w / "computercraft" / "computer" / "7"
        pc.mkdir()
        (pc / "hover_cfg.txt").write_text('{ terr = 90, pads = { HOME = { x = 100, y = 64, z = 120 }, HILL = { x = 500, y = 70, z = 480 }, BAD = { x = "a" } } }')
        C = {q["computer"]: q["runways"] for q in c.post("land", id=i)["computers"]}
        self.assertEqual({r["name"]: (r["x"], r["z"], r["pad"]) for r in C[7]}, {"HOME": (100, 120, True), "HILL": (500, 480, True)})
        self.assertEqual([r["name"] for r in C[4]], ["LAKE/36"])
        j = c.post("landmap", id=i, computer=7)
        r, ev = c.wait(j)
        self.assertEqual((r["state"], r["result"]["ways"], r["result"]["top"]), ("done", [], 120))
        p = c.post("landplan", job=j["job"], computer=7)
        self.assertEqual(c.post("landgive", plan=p["plan"], yes=True)["_status"], 200)
        self.assertTrue((pc / "heights.dat").is_file())
        self.assertFalse((self.pc / "heights.dat").exists())
        r = c.post("landairports", id=i, text='{ pads = { ROOF = { x = 1, y = 80, z = 2 } } }')
        self.assertEqual([q["name"] for q in r["runways"]], ["ROOF"])
        self.assertEqual(c.post("landairports", id=i, text="{ pads = { } }")["_status"], 400)

    @unittest.skipIf(os.name == "nt", "the lock is another one there")
    def test_open_world_is_left_alone(self):
        import subprocess
        i = self.S["My World"]["id"]
        j = self.c.post("landmap", id=i, computer=4)
        self.assertEqual(self.c.wait(j)[0]["state"], "done")
        p = self.c.post("landplan", job=j["job"], computer=4)
        q = subprocess.Popen([sys.executable, "-c", "import fcntl,sys\nf=open(sys.argv[1],'r+b')\nfcntl.lockf(f,fcntl.LOCK_EX)\nprint('ok',flush=True)\nsys.stdin.read()", str(self.w / "session.lock")], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        q.stdout.readline()
        try:
            self.assertTrue(self.c.post("land", id=i)["open"])
            self.assertEqual(self.c.post("landplan", job=j["job"], computer=4)["way"], "open")
            self.assertEqual(self.c.post("landgive", plan=p["plan"], yes=True)["_status"], 400)
            self.assertFalse((self.pc / "heights.dat").exists())
        finally:
            q.communicate(b"")

    def test_server(self):
        c, i = self.c, self.S["My Server!"]["id"]
        a = c.post("land", id=i)
        self.assertEqual((a["computers"], a["open"], a["kind"]), ([], False, "server"))
        self.assertEqual(c.post("landairports", id=i, text="nonsense")["_status"], 400)
        self.assertEqual(c.post("landairports", id=i, text='{["SEA/09"]={x=100,z=100,crs=90,len=300}}')["runways"][0]["name"], "SEA/09")
        self.assertEqual(c.post("land", id=i)["computers"][0]["runways"][0]["name"], "SEA/09")
        j = c.post("landmap", id=i)
        r = c.wait(j)[0]
        self.assertEqual([w["name"] for w in r["result"]["ways"]], ["SEA/09", "SEA/27"])
        self.assertEqual(c.post("landplan", job=j["job"], computer=4)["way"], "file")

    def test_place_for_a_runway(self):
        j = self.c.post("landsites", id=self.S["My World"]["id"], area=[0, 0, 640, 640], length=300)
        r = self.c.wait(j)[0]
        self.assertEqual(r["state"], "done", r)
        self.assertEqual(r["result"]["sites"][0]["move"], 0)
        self.assertIn(r["result"]["sites"][0]["sayA"][0], ("green", "yellow", "gray"))

    def test_nonsense(self):
        c, i = self.c, self.S["My World"]["id"]
        for name, q in (("land", {"id": "x"}), ("land", {}), ("landtiles", {"id": i, "l": 99, "tiles": []}), ("landtiles", {"id": i, "l": 1, "tiles": [["a", 2]]}), ("landsites", {"id": i, "area": [0, 0, 1], "length": 300}), ("landsites", {"id": i, "area": [0, 0, 9, 9], "length": 1e9}),
                        ("landsites", {"id": i, "area": [0, 0, 9, 9], "length": "a"}), ("landplan", {"job": "x"}), ("landgive", {"plan": "x", "yes": True}), ("landfile", {"job": None})):
            self.assertIn(c.post(name, **q)["_status"], (400, 404), (name, q))

    def test_nothing_known_yet(self):
        for p in (self.w / "region").glob("*"):
            p.unlink()
        db = sqlite3.connect(str(self.w / "data" / "DistantHorizons.sqlite"))
        db.execute("DELETE FROM FullData")
        db.commit()
        db.close()
        c = self.c
        L = c.post("lands", path=str(self.g))
        i = next(s["id"] for s in L["games"][0]["sources"] if s["name"] == "My World")
        a = c.post("land", id=i)
        self.assertEqual((a["known"], a["first"]), (False, "Fly or walk there once with Distant Horizons on."))


@unittest.skipUnless((REAL / "level.dat").is_file(), "PP_LAND is not set")
class TestReal(unittest.TestCase):
    def test_both_sources_of_a_real_world(self):
        S = [s for s in H.sources(REAL.parent.parent, False) if s["world"] and Path(s["world"]) == REAL]
        a, b = [H.Land(next(s for s in S if s["how"] == h)) for h in ("dh", "region")]
        n = same = near = 0
        for p in a.r.have(0)[:3000]:
            A, B = a.r.tile(0, *p), b.r.tile(0, *p)
            for u, v in zip(H.squares(A, 32), H.squares(B, 32)) if A and B else ():
                if u[1] >= 922 and v[1] >= 922:
                    n, same, near = n + 1, same + (u[0] == v[0]), near + (abs(u[0] - v[0]) <= 2)
        print("\n%d squares of 32 m, the same height in %.2f %%, within 2 blocks in %.2f %%" % (n, 100 * same / n, 100 * near / n), file=sys.stderr)
        self.assertGreater(n, 100)
        self.assertGreaterEqual(near / n, 0.99)


if __name__ == "__main__":
    unittest.main()
