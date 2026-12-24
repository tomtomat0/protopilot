"""Made-up land for the tests: the same hills once as a memory of Distant Horizons and once as region files."""
import lzma
import math
import sqlite3
import struct
import zlib
from pathlib import Path

from ppsuite import unpack

N = 64
AIR, STONE, GRASS, LEAF, LOG, WATER, WEED, IRON = range(8)
NAMES = ["AIR", "minecraft:stone_STATE_", "minecraft:grass_block_STATE_{snowy:false}", "minecraft:oak_leaves_STATE_{distance:1}", "minecraft:oak_log_STATE_{axis:y}", "minecraft:water_STATE_{level:0}", "minecraft:short_grass_STATE_", "minecraft:iron_block_STATE_"]


class Land:
    """column(x, z) -> [(what, bottom, top)] from the top down, heights as Y (top = first free Y), or None = not known"""
    base, height = -64, 384

    def ground(self, x, z):
        return int(70 + 40 * math.sin(x / 90) * math.cos(z / 110) + 6 * math.sin(x / 13 + z / 17))

    def tree(self, x, z, g):
        return (x // 5 * 7 + z // 5 * 13) % 11 == 0 and x % 5 < 3 and z % 5 < 3 and g > 66

    def known(self, x, z):
        return True

    def same(self, px, pz):
        """A name for a section of 64 x 64 that looks like others with this name (saves the tests time), or None"""

    def column(self, x, z):
        if not self.known(x, z):
            return None
        g = self.ground(x, z)
        if g < 63:
            return [(WATER, g, 63), (STONE, self.base, g)]
        if self.tree(x, z, g):
            return [(LEAF, g + 4, g + 7), (LOG if x % 5 == z % 5 == 1 else AIR, g, g + 4), (GRASS, g - 1, g), (STONE, self.base, g - 1)]
        if (x * 3 + z) % 7 == 0:
            return [(WEED, g, g + 1), (GRASS, g - 1, g), (STONE, self.base, g - 1)]
        return [(GRASS, g - 1, g), (STONE, self.base, g - 1)]


def varint(v):
    out = bytearray()
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)
    return bytes(out)


def zz(v):
    return v << 1 if v >= 0 else (-v << 1) - 1


def layers(c, L):
    """What Distant Horizons writes for a column: [(name, bottom, thickness)] counted from the bottom of the world, with the air above"""
    if c is None:
        return []
    top = L.base + L.height
    out = [(AIR, c[0][2] - L.base, top - c[0][2])] if c and c[0][2] < top else [] if c else [(AIR, 0, L.height)]
    for i, (w, a, b) in enumerate(c):
        out.append((w, a - L.base, b - a))
        if i + 1 < len(c) and c[i + 1][2] < a:
            out.append((AIR, c[i + 1][2] - L.base, a - c[i + 1][2]))
    return out


def data2(C):
    """Columns -> the packed numbers of version 2"""
    P = [(w, b, h) for c in C for w, b, h in c]
    out = [varint(len(c)) for c in C]
    last, jumps, heads = 0, [], []
    for w, b, h in P:
        j = b + h - last
        heads.append(varint(w << 2 | (2 if w == AIR else 0) | (1 if j else 0)))
        if j:
            jumps.append(varint(zz(j)))
        last = b
    return b"".join(out + heads + [varint(h) for _, _, h in P] + jumps) + b"\xf0" * sum(w == AIR for w, _, _ in P)


def data1(C):
    return b"".join(struct.pack(">H", len(c)) + b"".join(struct.pack(">Q", w | h << 32 | b << 44) for w, b, h in c) for c in C)


def zstd_plain(b):
    """Zstandard without packing: every reader takes it"""
    out, P = struct.pack("<IBI", 0xFD2FB528, 0xA0, len(b)), [b[i:i + 100000] for i in range(0, len(b), 100000)] or [b""]
    for i, p in enumerate(P):
        out += struct.pack("<I", len(p) << 3 | (i == len(P) - 1))[:3] + p
    return out


def lz4_plain(b):
    out, P = struct.pack("<IBBB", 0x184D2204, 0x60, 0x40, 0), [b[i:i + 60000] for i in range(0, len(b), 60000)]
    for p in P:
        out += struct.pack("<I", len(p) | 1 << 31) + p
    return out + struct.pack("<I", 0)


def zstd(b):
    try:
        from compression import zstd as Z
        return Z.compress(b)
    except ImportError:
        return zstd_plain(b)


PACK = {0: bytes, 1: lz4_plain, 2: zstd, 3: lzma.compress, 4: zstd}


def mapping(names=NAMES):
    out = struct.pack(">i", len(names))
    for n in names:
        t = ("minecraft:plains_DH-BSW_" + n).encode()
        out += struct.pack(">H", len(t)) + t
    return out


def distant(path, L, box, form=2, mode=4, top=4, odd=None):
    """A database with the land of box (x0, z0, x1, z1 in sections of 64). top: how many rougher levels. odd(level, x, z, row): changes a row"""
    db = sqlite3.connect(path)
    db.execute("CREATE TABLE FullData (DetailLevel TINYINT NOT NULL, PosX INT NOT NULL, PosZ INT NOT NULL, MinY INT NOT NULL, DataChecksum INT NOT NULL, Data BLOB NULL, ColumnGenerationStep BLOB NULL, ColumnWorldCompressionMode BLOB NULL, Mapping BLOB NULL, "
               "DataFormatVersion TINYINT NULL, CompressionMode TINYINT NULL, ApplyToParent BIT NULL, LastModifiedUnixDateTime BIGINT NOT NULL, CreatedUnixDateTime BIGINT NOT NULL, ApplyToChildren BIT NULL, NorthAdjData BLOB NULL, SouthAdjData BLOB NULL, EastAdjData BLOB NULL, WestAdjData BLOB NULL, PRIMARY KEY (DetailLevel, PosX, PosZ))")
    S, twins, done, pack, f = {}, {}, {}, PACK.get(mode, bytes), data1 if form == 1 else data2
    for px in range(box[0], box[2]):
        for pz in range(box[1], box[3]):
            k = L.same(px, pz)
            S[px, pz] = twins.get(k) or [[layers(L.column(px * N + x, pz * N + z), L) for z in range(N)] for x in range(N)]
            if k:
                twins[k] = S[px, pz]
    for l in range(top + 1):
        for (px, pz), C in S.items():
            if not any(c for r in C for c in r):
                continue
            row = done.get(id(C))
            if not row:
                row = {"Data": pack(f([C[x][z] for x in range(N) for z in range(N)]) if form == 1 else f([C[x][z] for x in range(1, 63) for z in range(1, 63)])), "Mapping": pack(mapping()), "DataFormatVersion": form, "CompressionMode": mode, "ApplyToParent": 0}
                if form == 2:
                    row.update({"NorthAdjData": pack(f([C[x][0] for x in range(N)])), "SouthAdjData": pack(f([C[x][63] for x in range(N)])), "EastAdjData": pack(f([C[63][z] for z in range(N)])), "WestAdjData": pack(f([C[0][z] for z in range(N)]))})
                done[id(C)] = row
            row = dict(row)
            if odd and odd(l, px, pz, row) is False:
                continue
            row.update(DetailLevel=l, PosX=px, PosZ=pz, MinY=0, DataChecksum=1, LastModifiedUnixDateTime=1, CreatedUnixDateTime=1)
            db.execute("INSERT INTO FullData (%s) VALUES (%s)" % (", ".join(row), ", ".join("?" * len(row))), list(row.values()))
        T, flat = {}, {id(C) for C in twins.values()}
        for px, pz in {(x >> 1, z >> 1) for x, z in S}:      # four columns become one: the one with the highest block stands for them
            four = [S.get((px * 2 + a, pz * 2 + b)) for a in (0, 1) for b in (0, 1)]
            if id(four[0]) in flat and all(C is four[0] for C in four):
                T[px, pz] = four[0]
                continue
            q = T[px, pz] = [[[] for _ in range(N)] for _ in range(N)]
            for i, C in enumerate(four):
                for x in range(0, N, 2) if C else ():
                    for z in range(0, N, 2):
                        q[(i >> 1) * 32 + x // 2][(i & 1) * 32 + z // 2] = max((C[x + a][z + b] for a in (0, 1) for b in (0, 1)), key=lambda c: next((b + h for w, b, h in c if w not in (AIR, WEED)), 0) + (1 if c else 0))
        S = T
        done = {k: v for k, v in done.items() if k in flat}      # (an id may come back when a list is gone)
    db.commit()
    db.close()


# ------------------------------------------------------------------------------------------------ region files
def tag(kind, name, body):
    n = name.encode()
    return bytes([kind]) + struct.pack(">H", len(n)) + n + body


def longs(V, bits):
    per, out = 64 // bits, []
    for i in range(0, 256, per):
        q = 0
        for k, v in enumerate(V[i:i + per]):
            q |= v << bits * k
        out.append(q)
    return struct.pack(">i%dQ" % len(out), len(out), *out)


def chunk(L, cx, cz):
    H = {"MOTION_BLOCKING": [], "MOTION_BLOCKING_NO_LEAVES": [], "OCEAN_FLOOR": [], "WORLD_SURFACE": []}
    for z in range(16):
        for x in range(16):
            c = L.column(cx * 16 + x, cz * 16 + z)
            if c is None:
                return None
            c = [q for q in c if q[0] != AIR]
            f = lambda no: next((t for w, _, t in c if w not in no), L.base) - L.base
            for k, no in (("MOTION_BLOCKING", (WEED,)), ("MOTION_BLOCKING_NO_LEAVES", (WEED, LEAF)), ("OCEAN_FLOOR", (WEED, WATER)), ("WORLD_SURFACE", ())):
                H[k].append(f(no))
    bits = (L.height + 1).bit_length() if L.height & L.height + 1 else L.height.bit_length()
    return b"\x0a\x00\x00" + tag(8, "Status", struct.pack(">H", 14) + b"minecraft:full") + tag(3, "yPos", struct.pack(">i", L.base // 16)) + tag(10, "Heightmaps", b"".join(tag(12, k, longs(v, bits)) for k, v in H.items()) + b"\0") + b"\0"


def lz4_java(b):
    p = unpack_lz4_literals(b)
    return b"LZ4Block" + bytes([0x26]) + struct.pack("<iiI", len(p), len(b), 0) + p + b"LZ4Block" + bytes([0x16]) + struct.pack("<iiI", 0, 0, 0)


def unpack_lz4_literals(b):
    n, out = len(b), bytearray([0xF0 if len(b) >= 15 else len(b) << 4])
    if n >= 15:
        n -= 15
        while n >= 255:
            out.append(255)
            n -= 255
        out.append(n)
    return bytes(out) + b


HOW = {1: lambda b: zlib.compressobj(1, zlib.DEFLATED, 31), 2: zlib.compress, 3: bytes, 4: lz4_java}


def regions(folder, L, box, how=2):
    """Region files with the land of box (sections of 64)"""
    F, folder = {}, Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    for cx in range(box[0] * 4, box[2] * 4):
        for cz in range(box[1] * 4, box[3] * 4):
            d = chunk(L, cx, cz)
            if d:
                if how == 1:
                    q = HOW[1](d)
                    d = q.compress(d) + q.flush()
                else:
                    d = HOW[how](d)
                F.setdefault((cx >> 5, cz >> 5), {})[(cz & 31) * 32 + (cx & 31)] = struct.pack(">iB", len(d) + 1, how) + d
    for (x, z), C in F.items():
        head, body, at = [0] * 1024, b"", 2
        for i, d in C.items():
            n = -(-len(d) // 4096)
            head[i] = at << 8 | n
            body += d.ljust(n * 4096, b"\0")
            at += n
        (folder / ("r.%d.%d.mca" % (x, z))).write_bytes(struct.pack(">1024I", *head) + b"\0" * 4096 + body)


def instance(d, L, box, server=True):
    """A whole game folder: a world with both, and a server"""
    g = Path(d) / "game"
    w = g / "saves" / "My World"
    (w / "data").mkdir(parents=True)
    (w / "level.dat").write_bytes(b"x")
    distant(str(w / "data" / "DistantHorizons.sqlite"), L, box)
    regions(w / "region", L, box)
    if server:
        s = g / "Distant_Horizons_server_data" / "My+Server%21" / "abc@minecraft@@overworld"
        s.mkdir(parents=True)
        distant(str(s / "DistantHorizons.sqlite"), L, box)
    return g, w
