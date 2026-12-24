"""Tests of the reader with small files made here. Run: python3 -m unittest importer/tests/test_reader.py"""
import gzip
import json
import math
import os
import random
import struct
import sys
import tempfile
import unittest
import zipfile
import zlib

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from ppimport import nbtread, reader, reader_files, reader_parts, reader_schematic      # noqa: E402


# ---- a small NBT writer: Python value -> tag. Kinds that Python does not know are written as (tag, value). ----

def tag(v):
    if isinstance(v, tuple):
        return v
    if isinstance(v, bool):
        return 1, int(v)
    if isinstance(v, int):
        return 3, v
    if isinstance(v, float):
        return 6, v
    if isinstance(v, str):
        return 8, v
    if isinstance(v, dict):
        return 10, v
    if isinstance(v, list):
        return 9, v
    raise TypeError(v)


def payload(t, v):
    if t in (1, 2, 3, 4, 5, 6):
        return struct.pack(">" + " bhiqfd"[t], v)
    if t == 8:
        b = v.encode()
        return struct.pack(">H", len(b)) + b
    if t == 7:
        return struct.pack(">i", len(v)) + bytes(v)
    if t == 11:
        return struct.pack(">i%di" % len(v), len(v), *v)
    if t == 12:
        return struct.pack(">i%dq" % len(v), len(v), *v)
    if t == 9:
        k = [tag(x) for x in v]
        return bytes([k[0][0] if k else 0]) + struct.pack(">i", len(k)) + b"".join(payload(*x) for x in k)
    out = b""
    for n, x in v.items():
        a, b = tag(x)
        out += bytes([a]) + payload(8, n) + payload(a, b)
    return out + b"\0"


def nbt(v):
    return b"\x0a\0\0" + payload(10, v)


def signed(v):
    return v - (1 << 64) if v >> 63 else v


def section(cells, names):
    """cells: {(x, y, z): number in names}, 0 = air."""
    bits = max(4, (len(names) - 1).bit_length())
    per, data = 64 // bits, [0] * -(-4096 // (64 // bits))
    for (x, y, z), k in cells.items():
        i = y << 8 | z << 4 | x
        data[i // per] |= k << (i % per) * bits
    return {"block_states": {"palette": names, "data": (12, [signed(v) for v in data])}}


UUID, UUID2 = [1, -2, 3, -4], [5, 6, 7, 8]
AIR, STONE = {"Name": "minecraft:air"}, {"Name": "minecraft:stone"}
BEARING = {"Name": "create:mechanical_bearing", "Properties": {"facing": "east"}}
P0 = 10000 * 128 * 16                    # the first plot, in blocks
VEC = {"x": 0.0, "y": 0.0, "z": 0.0}


def sublevel(uuid=UUID, cells=None, names=None, bes=(), idx=11, cx=64, cz=64, **more):
    cells = {(1, 2, 3): 1, (2, 2, 3): 2} if cells is None else cells
    chunk = {"sections": {str(idx): section(cells, names or [AIR, STONE, BEARING])}, "block_entities": list(bes)}
    key = (cx & 0xFFFFFFFF) | (cz & 0xFFFFFFFF) << 32
    return {"uuid": (11, uuid), "plot": {"plot_x": 0, "plot_z": 0, "log_size": 7, "data_version": 1, "chunks": {str(signed(key)): chunk}},
            "pose": {"rotation_point": {"x": 1.5, "y": 2.5, "z": 3.5}, "position": VEC, "orientation": {"x": 0.0, "y": 0.0, "z": 0.0, "w": 1.0}}, **more}


def storage(entries, sector=4096):
    head, body, at = bytearray(4096), b"", 4096 // sector
    for i, raw in entries.items():
        block = raw if raw == b"!" else b"\0" + gzip.compress(nbt(raw) if isinstance(raw, dict) else raw)
        block = struct.pack(">i", len(block)) + block
        block += b"\0" * (-len(block) % sector)
        struct.pack_into(">I", head, i * 4, at << 8 | len(block) // sector)
        body += block
        at += len(block) // sector
    return bytes(head) + body


def region(chunks):
    head, body, at = bytearray(8192), b"", 2
    for i, (kind, c) in chunks.items():
        raw = {1: gzip.compress, 2: zlib.compress, 3: bytes}[kind](nbt(c))
        block = struct.pack(">iB", len(raw) + 1, kind) + raw
        block += b"\0" * (-len(block) % 4096)
        struct.pack_into(">I", head, i * 4, at << 8 | len(block) // 4096)
        body += block
        at += len(block) // 4096
    return bytes(head) + body


def packed(x, y, z):
    return 4, signed((x & 0x3FFFFFF) << 38 | (z & 0x3FFFFFF) << 12 | y & 0xFFF)


def contraption(pos, rel, angle=0.0, uuid=(9, 9, 9, 9), blocks=((0, 0, 0), (1, 0, 0), (2, -1, 0))):
    return {"id": "create:stationary_contraption", "Pos": [float(v) for v in pos], "UUID": (11, list(uuid)), "Axis": "X", "Angle": (5, angle),
            "ControllerRelative": (11, list(rel)),
            "Contraption": {"Type": "create:bearing", "Anchor": (11, list(pos)),
                            "Blocks": {"Palette": [{"Name": "create:white_sail"}], "BlockList": [{"Pos": packed(*b), "State": 0} for b in blocks]}}}


def structure(cells, palette, entities=(), nbts=None, **more):
    nbts = nbts or {}
    blocks = []
    for n, ((x, y, z), s) in enumerate(cells.items()):
        b = {"pos": [x, y, z], "state": s} if n % 2 else {"state": s, "pos": [x, y, z]}
        if (x, y, z) in nbts:
            b["nbt"] = nbts[x, y, z]
        blocks.append(b)
    return {"size": [9, 9, 9], "palette": palette, "blocks": blocks, "entities": [{"pos": [float(v) for v in p], "nbt": e} for p, e in entities], "DataVersion": 3955, **more}


class Folder(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, name, data):
        p = os.path.join(self.dir, *name.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)
        return p

    def world(self, entries=None, name="saves/W", file="r.1.-2.0.slvls"):
        self.put(name + "/level.dat", b"")
        self.put("%s/sublevels/%s" % (name, file), storage(entries or {0: sublevel()}))
        return os.path.join(self.dir, *name.split("/"))


class Nbt(unittest.TestCase):
    def test_all_kinds(self):
        v = {"a": (1, -3), "b": (2, -300), "c": 7, "d": (4, -(1 << 40)), "e": (5, 0.5), "f": 0.25, "g": (7, [1, 255]), "h": "ü", "i": [1, 2],
             "j": {"k": []}, "l": (11, [1, -1]), "m": (12, [1 << 40, -1]), "n": [{"x": 1}, {}]}
        r = nbtread.parse(nbt(v))
        self.assertEqual(r, {"a": -3, "b": -300, "c": 7, "d": -(1 << 40), "e": 0.5, "f": 0.25, "g": b"\x01\xff", "h": "ü", "i": [1, 2],
                             "j": {"k": []}, "l": [1, -1], "m": [1 << 40, -1], "n": [{"x": 1}, {}]})
        self.assertEqual(nbtread.plain(r)["g"], [1, -1])
        self.assertIsNone(nbtread.plain({"x": float("nan")})["x"])
        for k in v:                                       # whatever is jumped over, the rest stays the same
            self.assertEqual(nbtread.parse(nbt(v), skip=(k,)), {a: b for a, b in r.items() if a != k})

    def test_compression(self):
        raw = nbt({"a": 1})
        for packed_ in (raw, gzip.compress(raw), zlib.compress(raw)):
            self.assertEqual(nbtread.unpack(packed_), raw)
        # LZ4: 5 letters, then 11 more taken from 5 back, then an end of 5 letters
        block = bytes([5 << 4 | 7]) + b"abcde" + b"\x05\x00" + bytes([5 << 4]) + b"vwxyz"
        want = b"abcde" + (b"abcde" * 3)[:11] + b"vwxyz"
        self.assertEqual(nbtread.unpack(b"LZ4Block\x25" + struct.pack("<iii", len(block), len(want), 0) + block + b"LZ4Block\x15" + bytes(12)), want)

    def test_damaged(self):
        raw = nbt({"a": [1, 2, 3], "b": {"c": "text"}, "d": (12, [1, 2])})
        for n in range(len(raw)):
            with self.assertRaises(nbtread.NbtError):
                nbtread.parse(raw[:n])
        with self.assertRaises(nbtread.NbtError):
            nbtread.unpack(gzip.compress(raw)[:-12])
        with self.assertRaises(nbtread.NbtError):
            nbtread.parse(b"\x0a\0\0" + b"\x0a\0\1a" * 5000)


class World(Folder):
    def test_heights_and_places(self):
        """Sections are counted from the bottom of the world; machines know their own place."""
        be = {"id": "x:y", "x": P0 + 64 * 16 + 1, "y": 7 * 16 + 2, "z": P0 + 64 * 16 + 3, "keepPacked": (1, 0), "raw": (7, [1, 2])}
        w = self.world({5: sublevel(bes=[be], display_name="Bird")})
        s, = reader.list_sources(w)
        self.assertEqual((s["kind"], s["name"], s["blocks"], s["size"], s["dim"]), ("sublevel", "Bird", 2, [2, 1, 1], "minecraft:overworld"))
        self.assertEqual(s["hint"], "1 bearing")
        m = reader.load(s)
        self.assertEqual(sorted(b[:3] for b in m["blocks"]), [[P0 + 1025, 114, P0 + 1027], [P0 + 1026, 114, P0 + 1027]])
        self.assertEqual(m["be"]["%d,114,%d" % (P0 + 1025, P0 + 1027)]["raw"], [1, 2])
        self.assertEqual(m["saved"]["com"], [1.5, 2.5, 3.5])
        self.assertEqual({p["name"]: p["props"] for p in m["palette"]}["create:mechanical_bearing"], {"facing": "east"})
        json.dumps(m, allow_nan=False)
        self.assertTrue(any("not assembled" in n for n in m["notes"]))

    def test_bottom_of_other_dimensions(self):
        self.put("W/level.dat", b"")
        for d in ("", "DIM-1/", "dimensions/mod/deep/moon/"):
            self.put("W/%ssublevels/r.0.0.0.slvls" % d, storage({0: sublevel()}))
        self.put("W/dimensions/mod/deep/moon/region/r.0.0.mca", region({0: (2, {"yPos": -2})}))
        got = {s["dim"]: min(b[1] for b in reader.load(s)["blocks"]) for s in reader.list_sources(self.dir + "/W")}
        self.assertEqual(got, {"minecraft:overworld": 114, "minecraft:the_nether": 178, "mod:deep/moon": 146})

    def test_palette_sizes_and_full_sections(self):
        rnd = random.Random(1)
        for n in (2, 16, 17, 33, 300):
            names = [AIR] + [{"Name": "m:b%d" % i} for i in range(1, n)]
            cells = {(rnd.randrange(16), rnd.randrange(16), rnd.randrange(16)): rnd.randrange(1, n) for _ in range(500)}
            m = reader.load(reader.list_sources(self.world({0: sublevel(cells=cells, names=names)}, name="w%d" % n))[0])
            got = {(b[0] - P0 - 1024, b[1] - 112, b[2] - P0 - 1024): m["palette"][b[3]]["name"] for b in m["blocks"]}
            self.assertEqual(got, {k: "m:b%d" % v for k, v in cells.items()})
        r = sublevel()
        next(iter(r["plot"]["chunks"].values()))["sections"] = {"0": {"block_states": {"palette": [STONE]}}, "1": {"block_states": {"palette": [AIR]}}}
        s, = reader.list_sources(self.world({0: r}, name="full"))
        self.assertEqual((s["blocks"], s["size"], len(reader.load(s)["blocks"])), (4096, [16, 16, 16], 4096))

    def test_negative_chunk_and_missing_keys(self):
        w = self.world({0: sublevel(cx=-1, cz=-1), 1: {"uuid": (11, UUID2)}, 2: {}})
        a, b, c = reader.list_sources(w)
        self.assertEqual([a["blocks"], b["blocks"], c["blocks"]], [2, 0, 0])
        self.assertEqual(min(x[0] for x in reader.load(a)["blocks"]), P0 - 15)
        self.assertTrue(reader.load(b)["warnings"])
        self.assertTrue(reader.load(c)["warnings"])

    def test_moving_parts(self):
        at = (P0 + 1027, 114, P0 + 1027)                  # next to the bearing at x 1026, which looks east
        for kind in (1, 2, 3):
            w = self.world(name="w%d" % kind)
            left = contraption((P0 + 1040, 114, P0 + 1027), (-1, 0, 0), uuid=(1, 1, 1, 1))
            chunk = {"Entities": [contraption(at, (-1, 0, 0), 30.0), {"id": "minecraft:item", "Pos": [0.0, 0.0, 0.0]}, left]}
            self.put("w%d/entities/r.40002.40002.mca" % kind, region({0: (kind, chunk)}))
            m = reader.load(reader.list_sources(w)[0])
            p, = m["moving"]
            self.assertEqual((p["anchor"], p["origin"], p["axis"], p["angle"], p["facing"]), ([P0 + 1026, 114, P0 + 1027], list(at), "x", 30.0, "east"))
            self.assertEqual([b[:3] for b in p["blocks"]], [list(at), [at[0] + 1, 114, at[2]], [at[0] + 2, 113, at[2]]])
            self.assertEqual(p["palette"], [{"name": "create:white_sail", "props": {}}])
            self.assertTrue(any("leftover" in x for x in m["warnings"]))

    def test_part_missing_is_said(self):
        be = {"id": "create:mechanical_bearing", "x": P0 + 1026, "y": 114, "z": P0 + 1027, "Running": (1, 1)}
        m = reader.load(reader.list_sources(self.world({0: sublevel(bes=[be])}))[0])
        self.assertTrue(any("switched on" in x for x in m["warnings"]))
        w = self.world({0: sublevel(bes=[be])}, name="broken")
        self.put("broken/entities/r.40002.40002.mca", region({0: (2, {"Entities": []})})[:8200])
        self.assertTrue(any("could not be read" in x for x in reader.load(reader.list_sources(w)[0])["warnings"]))

    def test_part_on_swivel_bearing(self):
        s = math.sin(math.radians(20))
        swivel = [AIR, STONE, {"Name": "simulated:swivel_bearing", "Properties": {"facing": "up", "assembled": "true"}}]
        plate = [AIR, STONE, {"Name": "simulated:swivel_bearing_link_block", "Properties": {"facing": "up"}}]
        be = {"id": "simulated:swivel_bearing", "x": P0 + 1026, "y": 114, "z": P0 + 1027, "SubLevelID": (11, UUID2), "SwivelPlate": (11, [P0 + 2048 + 1030, 117, P0 + 1024])}
        main = sublevel(names=swivel, bes=[be], loading_dependencies=[(11, UUID2)])
        far = {"id": "x:y", "x": P0 + 2048 + 1030, "y": 117, "z": P0 + 1024}
        child = sublevel(UUID2, {(6, 5, 0): 2, (7, 5, 0): 1}, plate, [far], loading_dependencies=[(11, UUID)])
        child["plot"]["plot_x"] = 1
        child["pose"]["orientation"] = {"x": 0.0, "y": s, "z": 0.0, "w": math.cos(math.radians(20))}
        w = self.world({0: main, 3: child})
        a = next(x for x in reader.list_sources(w) if x["id"].startswith("00000001"))
        p, = reader.load(a)["moving"]
        self.assertEqual((p["type"], p["anchor"], p["axis"], p["bearing"]), ("sable:sublevel", [P0 + 1026, 114, P0 + 1027], "y", "simulated:swivel_bearing"))
        self.assertAlmostEqual(p["angle"], 40.0, 4)
        self.assertEqual(sorted(b[:3] for b in p["blocks"]), [[P0 + 1026, 114, P0 + 1027], [P0 + 1027, 114, P0 + 1027]])

    def test_moved_removed_and_old_copies(self):
        w = self.world({0: sublevel()})
        s, = reader.list_sources(w)
        os.remove(s["path"])
        self.put("saves/W/sublevels/r.7.7.0.slvls", storage({9: sublevel()}))
        self.assertEqual(reader.load(s)["source"]["index"], 9)                    # the game moved it
        self.put("saves/W/sublevels/r.7.7.0.slvls", storage({}))
        with self.assertRaises(reader.ReadError):
            reader.load(s)
        self.put("saves/W/sublevels/r.7.7.0.slvls", storage({1: sublevel(), 2: sublevel()}))
        self.put("saves/W/sublevels/r.7.7.slvlr", storage({0: {"pointers": (11, [2])}}, 128))
        new, old = reader.list_sources(w)
        self.assertNotIn("old copy", new["hint"])
        self.assertIn("old copy", old["hint"])
        self.assertNotEqual(new["id"], old["id"])
        self.assertEqual(reader.load({k: old[k] for k in ("kind", "path", "id")})["source"]["index"], 1)

    def test_data_in_separate_file(self):
        w = self.world({4: b"!"})
        p = os.path.join(w, "sublevels", "r.1.-2.0.slvls")
        with open(p, "r+b") as f:                                                  # 16 = the data is in a file of its own
            f.seek(4096)
            f.write(struct.pack(">iB", 1, 16))
        self.assertIn("missing", reader.list_sources(w)[0]["error"])
        self.put("saves/W/sublevels/r.1.-2.r/4.slvl", gzip.compress(nbt(sublevel())))
        reader._cache.clear()
        s, = reader.list_sources(w)
        self.assertEqual(len(reader.load(s)["blocks"]), 2)

    def test_damaged_files_do_not_stop_the_list(self):
        w = self.world({0: sublevel()})
        good = storage({0: sublevel(), 1: sublevel(UUID2)})
        rnd = random.Random(2)
        reader_files.time.sleep, sleep = lambda s: None, reader_files.time.sleep
        try:
            for i in range(120):
                b = bytearray(good)
                if i % 2:
                    b = b[:rnd.randrange(len(b))]
                for _ in range(i % 5):
                    if b:
                        b[rnd.randrange(len(b)) if i % 3 else rnd.randrange(min(len(b), 4200))] = rnd.randrange(256)
                self.put("saves/W/sublevels/r.3.3.%d.slvls" % i, bytes(b))
            out = reader.list_sources(w)
            self.assertTrue(any(s["path"].endswith("r.1.-2.0.slvls") and s["blocks"] == 2 for s in out))
            self.assertTrue(any(s.get("error") for s in out))
            for s in out:
                try:
                    reader.load(s)
                except reader.ReadError as e:
                    self.assertTrue(str(e))
        finally:
            reader_files.time.sleep = sleep


class Schematic(Folder):
    def test_plain(self):
        cells = {(0, 0, 0): 1, (1, 0, 0): 0, (2, 1, 0): 2, (3, 1, 0): 1}
        big = {"id": "createpropulsion:thruster_block_entity", "ControllerOffX": 1, "ControllerOffY": 0, "ControllerOffZ": 0}
        pal = [AIR, {"Name": "createpropulsion:thruster"}, BEARING]
        p = self.put("schematics/my plane.nbt", gzip.compress(nbt(structure(cells, pal, nbts={(3, 1, 0): big}))))
        s, = reader.list_sources(p)
        self.assertEqual((s["name"], s["blocks"], s["size"], s["hint"]), ("my plane", 3, [4, 2, 1], "1 thruster, 1 bearing"))
        m = reader.load(s)
        self.assertEqual({tuple(b[:3]): m["palette"][b[3]]["name"].split(":")[1] for b in m["blocks"]}, {(0, 0, 0): "thruster", (2, 1, 0): "mechanical_bearing", (3, 1, 0): "thruster"})
        self.assertEqual(m["be"], {"3,1,0": big})
        self.assertTrue(any("not assembled" in n for n in m["notes"]))
        self.assertEqual(reader.list_sources(os.path.join(self.dir, "schematics")), [s])
        self.assertEqual(reader.list_sources(self.dir), [s])

    def test_assembled_part_and_palettes(self):
        e = contraption((500, 70, 500), (-1, 0, 0))
        st = structure({(2, 1, 0): 0}, [BEARING], [((3, 1, 0), e)])
        st["palettes"] = [st.pop("palette"), [STONE]]
        m = reader.load(reader.list_sources(self.put("a.nbt", gzip.compress(nbt(st))))[0])
        p, = m["moving"]
        self.assertEqual((p["anchor"], p["blocks"][0][:3]), ([2, 1, 0], [3, 1, 0]))
        self.assertFalse(m["warnings"])

    def test_aircraft_inside_a_schematic(self):
        """Sable stores sublevels in "sub_levels"; a part whose plate looks another way is turned to fit."""
        plate = {"Name": "simulated:swivel_bearing_link_block", "Properties": {"facing": "south"}}
        swivel = {"Name": "simulated:swivel_bearing", "Properties": {"facing": "east"}}
        big = structure({(x, 0, 0): 0 for x in range(5)} | {(5, 0, 0): 1}, [STONE, swivel], nbts={(5, 0, 0): {"SubLevelID": (11, UUID2), "SwivelPlate": (11, [0, 0, 0])}},
                        uuid=(11, UUID), position=VEC, orientation={"x": 0.0, "y": 0.0, "z": 0.0, "w": 1.0})
        h = math.sqrt(0.5)
        small = structure({(0, 0, 0): 0, (0, 0, 1): 1}, [plate, {"Name": "m:rod", "Properties": {"axis": "z", "facing": "south"}}],
                          uuid=(11, UUID2), position=VEC, orientation={"x": 0.0, "y": h, "z": 0.0, "w": h})
        root = structure({(0, 0, 0): 0}, [STONE], sub_levels=[small, big])
        out = reader.list_sources(self.put("b.nbt", gzip.compress(nbt(root))))
        self.assertEqual([s["blocks"] for s in out], [6, 1])
        m = reader.load(out[0])
        self.assertEqual(len(m["blocks"]), 6)
        p, = m["moving"]
        self.assertEqual([b[:3] for b in p["blocks"]], [[5, 0, 0], [6, 0, 0]])           # its south became east
        self.assertEqual(p["palette"][1]["props"], {"axis": "x", "facing": "east"})
        self.assertAlmostEqual(p["angle"], 0.0, 4)
        self.assertEqual(len(reader.load(out[1])["blocks"]), 1)

    def test_broken_and_foreign_files(self):
        good = gzip.compress(nbt(structure({(0, 0, 0): 0}, [STONE])))
        for i, b in enumerate((b"", b"hello", good[:-9], gzip.compress(nbt({"a": 1})), gzip.compress(b""))):
            self.put("schematics/%d.nbt" % i, b)
        self.put("schematics/ok.nbt", good)
        out = reader.list_sources(self.dir)
        self.assertEqual([bool(s.get("error")) for s in out], [True] * 5 + [False])
        for s in out[:5]:
            self.assertIn("could not be read", s["hint"])
            with self.assertRaises(reader.ReadError):
                reader.load(s)
        self.assertTrue(reader.list_sources(self.dir + "/nothing here")[0]["error"])
        self.assertTrue(reader.list_sources(self.put("x.litematic", b"1"))[0]["error"])
        self.assertTrue(reader.list_sources(self.put("x.zip", b"1"))[0]["error"])

    def test_big_blocks_are_read_right(self):
        rnd = random.Random(3)
        cells = {(rnd.randrange(200), rnd.randrange(60), rnd.randrange(200)): rnd.randrange(2) for _ in range(20000)}
        nbts = {k: {"id": "a"} for k in list(cells)[::7]}
        s = reader_schematic.parse(self.put("c.nbt", nbt(structure(cells, [STONE, BEARING], nbts=nbts))))
        b = reader_schematic.body(s)
        self.assertEqual({tuple(x[:3]): x[3] for x in b["blocks"]}, cells)
        self.assertEqual(set(b["be"]), set(nbts))


class Places(Folder):
    def test_game_folder_and_zip(self):
        self.world(name="minecraft/saves/One")
        self.world(name="minecraft/saves/Two")
        self.put("minecraft/schematics/sub/s.nbt", gzip.compress(nbt(structure({(0, 0, 0): 0}, [STONE]))))
        out = reader.list_sources(self.dir)
        self.assertEqual([(s["kind"], s.get("world")) for s in out], [("sublevel", "One"), ("sublevel", "Two"), ("schematic", None)])
        self.assertEqual(out, reader.list_sources(os.path.join(self.dir, "minecraft")))
        self.assertEqual([s["world"] for s in reader.list_sources(self.dir + "/minecraft/saves")], ["One", "Two"])
        self.assertEqual(len(reader.list_sources(out[0]["path"])), 1)
        self.assertEqual(reader.list_sources(out[0]["path"])[0]["world"], "One")
        for top in ("minecraft", "minecraft/saves", "minecraft/saves/One", "minecraft/schematics"):
            root = os.path.join(self.dir, *top.split("/"))
            for inside in ("", "folder/"):
                z = os.path.join(self.dir, "z.zip")
                with zipfile.ZipFile(z, "w") as f:
                    for d, _, names in os.walk(root):
                        for n in names:
                            f.write(os.path.join(d, n), inside + os.path.relpath(os.path.join(d, n), root))
                got = reader.list_sources(z)
                want = reader.list_sources(root)
                self.assertEqual([(s["kind"], s["id"], s["blocks"]) for s in got], [(s["kind"], s["id"], s["blocks"]) for s in want], (top, inside))
                for s in got:
                    self.assertTrue(reader.load(s)["blocks"])
                os.remove(z)

    def test_nothing_is_written(self):
        w = self.world()
        def look():
            return sorted((d, n, os.stat(os.path.join(d, n)).st_mtime_ns, os.stat(os.path.join(d, n)).st_size) for d, _, f in os.walk(w) for n in f)
        before = look()
        reader.load(reader.list_sources(w)[0])
        self.assertEqual(before, look())


class Turning(unittest.TestCase):
    def test_directions(self):
        for d, v in reader_parts.DIRS.items():
            got = reader_parts._turn(reader_parts._face(d), (0, 1, 0))
            for a, b in zip(got, v):
                self.assertAlmostEqual(a, b, 9)

    def test_packed_place(self):
        for p in ((0, 0, 0), (-1, -5, 7), (100000, 300, -100000)):
            self.assertEqual(reader_parts.place(packed(*p)[1]), p)


if __name__ == "__main__":
    unittest.main()
