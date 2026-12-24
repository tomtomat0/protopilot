"""The real heights of the land: from what Distant Horizons has seen (own worlds and servers), or from the region files of a world. Everything here only reads.

Distant Horizons 3 keeps the land in a small database, table FullData. Checked against version 3.3.3:
  DetailLevel n, PosX, PosZ   a section of 64 x 64 columns, a column is 2^n blocks wide. When it puts four columns together it leaves the air out, so the
                              highest block of a rough section is the highest one there really is: rough sections are quick to read and still right
  Data, NorthAdjData ...      the columns x 1..62, z 1..62 in the first, the four edges in the others (DataFormatVersion 2; version 1 has all in the first)
    version 2                 varints: the number of layers of each column; for each layer (name * 4 | light * 2 | jump); its thickness; the jumps (zigzag);
                              then the light. Layers go from the top down and the next begins where the last one ended: jump = how much higher or lower
    version 1                 for each column a short with the number of layers, then a long each: name 32 bits, thickness 12, bottom 12, light 8
  Mapping                     the names: number, then text with its length: biome_DH-BSW_block_STATE_{...}
  CompressionMode             0 none, 1 LZ4, 2 and 4 Zstandard, 3 XZ
Heights are counted from the bottom of the world.

A height is always the Y one stands on (F3): the highest block + 1."""
import hashlib
import heapq
import math
import os
import re
import sqlite3
import struct
import sys
import time
import zlib
from array import array
from bisect import bisect_right
from collections import Counter, OrderedDict
from itertools import islice
from pathlib import Path
from urllib.parse import unquote

from ppimport import nbtread as nbt

from . import store, unpack

NONE = -32768                 # not known
FAR = 15000000                # blocks: farther out the mods keep the aircraft, that is no land
LOOSE = 40                    # blocks of air under something that floats
SMALL = 3000                  # square metres: a bigger thing in the air is an island and stays
N = 64


class LandError(ValueError):
    pass


# ------------------------------------------------------------------------------------------------ what a block is
SOLID, NOTHING, TREE, WATER = 0, 1, 2, 3
_NOTHING = re.compile(r"(^|_)(air|void|light)$|^(short_|tall_|sea)?grass$|(^|_)(fern|sapling|flower|tulip|orchid|bluet|daisy|roots|sprouts|bush|torch|carpet|rail|button|lever|sign|banner|pressure_plate|petals|vine|vines|tripwire|cobweb|redstone_wire|"
                      r"poppy|dandelion|allium|cornflower|lily_of_the_valley|wither_rose|sunflower|lilac|peony|rose|dripleaf|spore_blossom|sugar_cane|wheat|carrots|potatoes|beetroots|fire|snow|lily_pad|glow_lichen|sculk_vein|clover|sprout|reeds|cattail|shrub|weed|grass_plant)$|"
                      r"^(red_mushroom|brown_mushroom|dead_bush|tall_grass|short_grass|large_fern)$")
_NOT = re.compile(r"mangrove_roots|muddy|_block$|flowering_azalea_leaves")
_TREE = re.compile(r"(_leaves|leaves|_log|_wood|_stem|_hyphae|_branch|_trunk|mushroom_block|wart_block|mushroom_stem|mangrove_roots|cactus|bamboo|shroomlight|bee_nest|cocoa|azalea)$")
_WATER = re.compile(r"(^|_)(water|lava|kelp|kelp_plant|seagrass|bubble_column)$")
_kinds = {}


def kind(name):
    """What the layer with this text of the database is"""
    k = _kinds.get(name)
    if k is None:
        b = name.split("_DH-BSW_", 1)[-1].split("_STATE_", 1)[0].lower()
        b = b.split(":", 1)[-1]
        k = WATER if _WATER.search(b) else NOTHING if b in ("air", "") or _NOTHING.search(b) and not _NOT.search(b) else TREE if _TREE.search(b) else SOLID
        if len(_kinds) > 60000:
            _kinds.clear()
        _kinds[name] = k
    return k


class Tile:
    """64 x 64 columns, row by row from north to south: top (what an aircraft can hit), low (without trees), wet"""
    __slots__ = ("top", "low", "wet")

    def __init__(self):
        self.top, self.low, self.wet = array("h", BLANK), array("h", BLANK), bytearray(N * N)


BLANK = array("h", [NONE]) * (N * N)


def shrink(t, k, out, ox, oz):
    """The tile t, k times as rough, into a part of out"""
    n = N // k
    for z in range(n):
        for x in range(n):
            cells = [(z * k + v) * N + x * k + u for v in range(k) for u in range(k)]
            T = [t.top[i] for i in cells]
            m = max(T)
            if m != NONE:
                j = (oz + z) * N + ox + x
                out.top[j], out.low[j], out.wet[j] = m, max(t.low[i] for i in cells), 2 * sum(t.wet[i] for i in cells) >= len(cells)


# ------------------------------------------------------------------------------------------------ Distant Horizons
_token = re.compile(rb"[\x80-\xff]*[\x00-\x7f]").findall


class _Varint(dict):
    def __missing__(self, t):
        if len(t) > 5:
            raise unpack.Broken("damaged")
        v = 0
        for c in reversed(t):
            v = v << 7 | c & 127
        if len(self) < 40000:
            self[t] = v
        return v


_varint = _Varint()
MID = [z * N + x for x in range(1, 63) for z in range(1, 63)]
ALL = [z * N + x for x in range(N) for z in range(N)]
EDGES = (list(range(N)), [63 * N + x for x in range(N)], [z * N + 63 for z in range(N)], [z * N for z in range(N)])      # north, south, east, west


def names(b):
    """Mapping -> [what it is] by number"""
    try:
        n, p, out = struct.unpack_from(">i", b)[0], 4, []
        for _ in range(n):
            q = p + 2 + (b[p] << 8 | b[p + 1])
            out.append(kind(b[p + 2:q].decode("utf-8", "replace")))
            p = q
        if p > len(b):
            raise unpack.Broken("cut off")
        return out
    except (struct.error, IndexError) as e:
        raise unpack.Broken("cut off") from e


def layers(b, n, form):
    """The data of n columns -> (layers of each column, name, thickness and top of each layer)"""
    try:
        if form == 1:
            p, cnt, V = 0, [], []
            for _ in range(n):
                k = b[p] << 8 | b[p + 1]
                V += struct.unpack_from(">%dQ" % k, b, p + 2)
                cnt.append(k)
                p += 2 + 8 * k
            hs = [v >> 32 & 4095 for v in V]
            return cnt, [v & 0x7FFFFFFF for v in V], hs, [(v >> 44 & 4095) + h for v, h in zip(V, hs)]
        V = map(_varint.__getitem__, _token(b))
        cnt = list(islice(V, n))
        m = sum(cnt)
        if len(cnt) < n or m > len(b):
            raise unpack.Broken("cut off")
        ids, hs, T, y = list(islice(V, m)), list(islice(V, m)), [], 0
        if len(hs) < m:
            raise unpack.Broken("cut off")
        for i, h in zip(ids, hs):
            if i & 1:
                d = next(V)
                y += d >> 1 ^ -(d & 1)
            T.append(y)
            y -= h
        return cnt, [i >> 2 for i in ids], hs, T
    except (struct.error, IndexError, StopIteration) as e:
        raise unpack.Broken("cut off") from e


def surface(b, n, form, K, order, tile, base, loose):
    """Fills the columns of one part into the tile"""
    cnt, ids, hs, T = layers(b, n, form)
    try:
        C = [K[i] for i in ids]
    except IndexError as e:
        raise unpack.Broken("a name is missing") from e
    top, low, wet = tile.top, tile.low, tile.wet
    first, s, begins = [], 0, []
    lim = 4096
    for at, c in zip(order, cnt):
        begins.append(s)
        k, e = s, s + c
        s = e
        while k < e and C[k] == NOTHING:
            k += 1
        first.append(k)
        if k == e:      # nothing at all: not known, or a place without any ground
            if c and hs[e - 1]:
                top[at] = low[at] = base
            continue
        y = T[k]
        if not 0 <= y <= lim or not hs[k]:
            raise unpack.Broken("damaged")
        top[at] = y + base
        if C[k] == TREE:
            while k < e and C[k] in (TREE, NOTHING):
                k += 1
            if k == e:
                low[at] = base
                continue
            y = max(T[k], 0)
        low[at] = y + base
        wet[at] = C[k] == WATER
    # something that floats: thin, with much air under it
    for m, h in enumerate(hs):
        if h >= LOOSE and C[m] == NOTHING:
            c = bisect_right(begins, m) - 1
            k = first[c]
            if k < m and T[k] - T[m] <= 24 and NOTHING not in C[k:m]:
                e = begins[c] + cnt[c]
                while m < e and C[m] == NOTHING:
                    m += 1
                loose[order[c]] = (T[m] if m < e else 0) + base


def drop(tile, loose, size):
    """Small things high above everything around them are taken out"""
    if not loose or len(loose) * size * size > SMALL:
        return
    rest = sorted(t for i, t in enumerate(tile.top) if t != NONE and i not in loose)
    high = (rest[len(rest) // 2] if rest else min(loose.values())) + 30
    for i, y in loose.items():
        if tile.top[i] >= high:
            tile.top[i] = tile.low[i] = y


class Distant:
    """A database of Distant Horizons"""
    exact = True      # rough tiles hold the true highest block
    levels = 9

    def __init__(self, path, base=None):
        self.path, self.base, self.bad, self.why = str(path), base, 0, None
        self.db, self.when = None, 0
        self.open()
        if base is None:
            self.base = self.guess()

    def open(self):
        self.close()
        try:
            self.when = os.stat(self.path).st_mtime
            # immutable: no lock, no -wal and no -shm file is made or touched, also while the game writes
            self.db = sqlite3.connect(Path(os.path.abspath(self.path)).as_uri() + "?mode=ro&immutable=1", uri=True, check_same_thread=False)
            self.db.execute("PRAGMA cache_size=-8000")
            have = {r[1] for r in self.db.execute("PRAGMA table_info(FullData)")}
        except (sqlite3.Error, OSError) as e:
            raise LandError("The memory of Distant Horizons cannot be read here: the file is damaged or in use.") from e
        need = {"DetailLevel", "PosX", "PosZ", "Data", "Mapping", "DataFormatVersion", "CompressionMode"}
        if not need <= have:
            raise LandError("This memory of Distant Horizons is of an older version that I cannot read. Start the game once with Distant Horizons 2.1 or newer.")
        self.edges = {"NorthAdjData", "SouthAdjData", "EastAdjData", "WestAdjData"} <= have
        self.pending = {}
        if "ApplyToParent" in have:      # seen a moment ago, not yet in the rough sections
            for l, x, z in self.ask("SELECT DetailLevel, PosX, PosZ FROM FullData WHERE ApplyToParent = 1 LIMIT 20000"):
                for k in range(l + 1, min(l + 8, 10)):
                    self.pending.setdefault((k, x >> k - l, z >> k - l), []).append((l, x, z))

    def close(self):
        if self.db:
            self.db.close()
        self.db = None

    def fresh(self):
        """The game writes on: look again when the file has changed"""
        try:
            if os.stat(self.path).st_mtime != self.when:
                self.open()
                return True
        except OSError:
            pass
        return False

    def ask(self, q, a=()):
        for again in (True, False):
            try:
                return self.db.execute(q, a).fetchall()
            except sqlite3.DatabaseError as e:      # (written at this very moment, or damaged)
                self.why = str(e)
                if not again:
                    self.bad += 1
                    return []
                try:
                    db = sqlite3.connect(Path(os.path.abspath(self.path)).as_uri() + "?mode=ro&immutable=1", uri=True, check_same_thread=False)
                    self.db.close()
                    self.db = db
                except sqlite3.Error:
                    return []

    def have(self, l, x0=None, z0=None, x1=None, z1=None):
        """[(PosX, PosZ)] of the sections of a level, all or between two places (blocks)"""
        s = N << l
        a = [-FAR if v is None else v for v in (x0, z0)] + [FAR if v is None else v for v in (x1, z1)]
        lo, hi = (a[0] // s, a[1] // s), ((a[2] - 1) // s, (a[3] - 1) // s)
        return self.ask("SELECT PosX, PosZ FROM FullData WHERE DetailLevel = ? AND PosX BETWEEN ? AND ? AND PosZ BETWEEN ? AND ?", (l, lo[0], hi[0], lo[1], hi[1]))

    def guess(self):
        """The bottom of the world. The database does not say it, but the sea stands at 63"""
        W = Counter()
        for l in (3, 2, 1):
            for x, z in self.have(l)[:24]:
                t = self.tile(l, x, z, 0)
                if t:
                    W.update(h for h, w in zip(t.low, t.wet) if w)
            if sum(W.values()) > 400:
                h, n = W.most_common(1)[0]
                return 63 - h if n > 0.5 * sum(W.values()) and (63 - h) % 16 == 0 else -64
        return -64

    def one(self, l, x, z, base):
        """A section as it stands in the file, or None"""
        q = "Data, Mapping, DataFormatVersion, CompressionMode" + (", NorthAdjData, SouthAdjData, EastAdjData, WestAdjData" if self.edges else "")
        R = self.ask("SELECT %s FROM FullData WHERE DetailLevel = ? AND PosX = ? AND PosZ = ?" % q, (l, x, z))
        if not R or R[0][0] is None or R[0][1] is None:
            return None
        r = R[0]
        un = unpack.MODES.get(r[3])
        if not un or r[2] not in (1, 2):
            self.bad += 1
            self.why = "packed in a way that this program does not know"
            return None
        try:
            K, t, loose = names(un(r[1])), Tile(), {}
            if r[2] == 1:
                surface(un(r[0]), N * N, 1, K, ALL, t, base, loose)
            else:
                surface(un(r[0]), len(MID), 2, K, MID, t, base, loose)
                for b, order in zip(r[4:], EDGES):
                    if b:
                        surface(un(b), N, 2, K, order, t, base, loose)
            drop(t, loose, 1 << l)
            return t
        except (unpack.Broken, OverflowError, TypeError) as e:
            self.bad += 1
            self.why = str(e)
            return None

    def tile(self, l, x, z, base=None, down=True):
        """The land of a section, or None"""
        base = self.base if base is None else base
        t = self.one(l, x, z, base)
        new = self.pending.get((l, x, z), ())
        if not t and down and l and not new:      # it is not there, or damaged: put it together from finer ones
            new = [(l - 1, u, v) for u in (2 * x, 2 * x + 1) for v in (2 * z, 2 * z + 1)]
        for k, u, v in sorted(new, key=lambda q: -q[0]):
            f = self.one(k, u, v, base)
            if f:
                t = t or Tile()
                s = 1 << l - k
                if s <= N:
                    shrink(f, s, t, (u - x * s) * (N // s), (v - z * s) * (N // s))
        return t

    def area(self):
        """Square kilometres that are known"""
        s = N
        r = self.ask("SELECT COUNT(*) FROM FullData WHERE DetailLevel = 0 AND PosX BETWEEN ? AND ? AND PosZ BETWEEN ? AND ?", (-FAR // s, FAR // s, -FAR // s, FAR // s))
        return (r[0][0] if r else 0) * s * s / 1e6

    def key(self):
        return ("dh", self.path, self.base)


# ------------------------------------------------------------------------------------------------ region files
def lz4_java(b):
    """How the game packs chunks with LZ4: parts with a head of 21 bytes"""
    out, p = bytearray(), 0
    while p + 21 <= len(b) and b[p:p + 8] == b"LZ4Block":
        how, n, raw = b[p + 8] & 0xF0, *struct.unpack_from("<ii", b, p + 9)
        p += 21
        if n < 0 or p + n > len(b) or raw < 0 or raw > unpack.MOST:
            raise unpack.Broken("cut off")
        if not raw:
            break
        out += b[p:p + n] if how == 0x10 else unpack.lz4_block(b[p:p + n])
        p += n
    return bytes(out)


PACK = {1: lambda b: zlib.decompress(b, 31), 2: zlib.decompress, 3: bytes, 4: lz4_java}
MAPS = [b"\x0c\x00" + bytes([len(n)]) + n for n in (b"MOTION_BLOCKING", b"MOTION_BLOCKING_NO_LEAVES", b"OCEAN_FLOOR")]


def longs(d, name, near):
    p = d.find(name, near)
    if p < 0:
        return None
    p += len(name)
    n = struct.unpack_from(">i", d, p)[0]
    return struct.unpack_from(">%dQ" % n, d, p + 4) if 0 < n < 200 else None


def heights256(L):
    """A height map of a chunk -> 256 numbers, row by row"""
    if len(L) == 36:      # before 1.16 the numbers run on from one long into the next
        v = 0
        for q in reversed(L):
            v = v << 64 | q
        return [v >> 9 * i & 511 for i in range(256)]
    bits = next((b for b in range(4, 33) if -(-256 // (64 // b)) == len(L)), 0)
    if not bits:
        raise unpack.Broken("damaged")
    m, S = (1 << bits) - 1, range(0, 64 // bits * bits, bits)
    return [v >> s & m for v in L for s in S][:256]


class Regions:
    """The region files of a world"""
    exact = False
    levels = 7

    def __init__(self, folder):
        self.folder, self.bad, self.why, self.pending = Path(folder), 0, None, {}
        self.path, self.files, self.heads, self.base = str(folder), {}, OrderedDict(), -64
        self.fresh()
        if not self.files:
            raise LandError("There is no land in this world yet.")

    def fresh(self):
        F = {}
        try:
            with os.scandir(self.folder) as it:
                for e in it:
                    m = re.fullmatch(r"r\.(-?\d{1,6})\.(-?\d{1,6})\.mca", e.name)
                    if m and abs(int(m[1])) * 512 < FAR and abs(int(m[2])) * 512 < FAR and e.stat().st_size > 8192:
                        F[int(m[1]), int(m[2])] = (e.path, e.stat().st_mtime)
        except OSError as e:
            raise LandError("I cannot read the folder of this world.") from e
        new, self.files = F != self.files, F
        if new:
            self.heads.clear()
        return new

    def close(self):
        self.heads.clear()

    def have(self, l, x0=None, z0=None, x1=None, z1=None):
        s = N << l
        a = [-FAR if v is None else v for v in (x0, z0)] + [FAR if v is None else v for v in (x1, z1)]
        out = set()
        for x, z in self.files:
            if x * 512 < a[2] and x * 512 + 512 > a[0] and z * 512 < a[3] and z * 512 + 512 > a[1]:
                if s >= 512:
                    out.add((x * 512 // s, z * 512 // s))
                else:
                    k = 512 // s
                    out.update((x * k + u, z * k + v) for u in range(k) for v in range(k) if (x * k + u) * s < a[2] and (x * k + u + 1) * s > a[0] and (z * k + v) * s < a[3] and (z * k + v + 1) * s > a[1])
        return sorted(out)

    def head(self, x, z):
        h = self.heads.get((x, z))
        if h is None:
            h = b""
            if (x, z) in self.files:
                try:
                    with open(self.files[x, z][0], "rb") as f:
                        h = f.read(4096)
                except OSError:
                    pass
            h = self.heads[x, z] = struct.unpack(">1024I", h) if len(h) == 4096 else ()
            if len(self.heads) > 400:
                self.heads.popitem(last=False)
        return h

    def chunk(self, f, x, z, e):
        """The unpacked data of a chunk"""
        f.seek((e >> 8) * 4096)
        b = f.read((e & 255) * 4096)
        n, how = struct.unpack_from(">iB", b)
        if how & 128:
            with open(self.folder / ("c.%d.%d.mcc" % (x, z)), "rb") as g:
                b = g.read()
        else:
            if n < 2 or n + 4 > len(b):
                raise unpack.Broken("cut off")
            b = b[5:4 + n]
        return PACK[how & 127](b)

    def maps(self, d, what):
        """The height maps of a chunk [256 numbers, Y] or None"""
        near = max(d.find(b"\x0a\x00\x0aHeightmaps"), 0)
        L = [longs(d, n, near) for n in MAPS[:what]]
        if L[0] is None:
            return None
        p = d.find(b"\x03\x00\x04yPos")
        base = 16 * struct.unpack_from(">i", d, p + 7)[0] if p >= 0 else 0
        if not -4096 <= base <= 4096:
            raise unpack.Broken("damaged")
        return base, [q and heights256(q) for q in L]

    def memory(self, x, z):
        """Where the program keeps what it has read of a region file, and the mark that says whether the file is still the same"""
        p, t = self.files[x, z]
        return store.home() / "land" / hashlib.sha256(os.path.realpath(self.folder).encode("utf-8", "replace")).hexdigest()[:16] / ("%d.%d" % (x, z)), struct.pack("<dq", t, _size(p))

    def whole(self, x, z, read=True):
        """One region as a tile of level 3: read once, then remembered (about 5 KB each)"""
        if (x, z) not in self.files:
            return None
        p, mark = self.memory(x, z)
        try:
            b = p.read_bytes()
            if b[:16] == mark:
                if len(b) == 16:
                    return None
                b = zlib.decompress(b[16:])
                t, n = Tile(), 2 * N * N
                t.top, t.low, t.wet = array("h", b[:n]), array("h", b[n:2 * n]), bytearray(b[2 * n:])
                if len(t.wet) == N * N:
                    return t
        except (OSError, zlib.error, ValueError):
            pass
        if not read:
            return False
        bad = self.bad
        t = self.parts(3, x, z)
        if self.bad == bad:
            try:
                p.parent.mkdir(parents=True, exist_ok=True)
                q = p.with_name(p.name + ".%d" % os.getpid())
                q.write_bytes(mark + (zlib.compress(t.top.tobytes() + t.low.tobytes() + bytes(t.wet), 1) if t else b""))
                os.replace(q, p)
            except OSError:      # (a full disk: then it is read again the next time)
                pass
        return t

    def tile(self, l, x, z, base=None, only=None):
        """only: the tops of a tile that is there already; what it knows need not be read again"""
        if l < 3 or l == 3 and only and only.count(NONE) < N * N // 4 and self.files.get((x, z)) and self.whole(x, z, False) is False:
            return self.parts(l, x, z, only)
        if l == 3:
            return self.whole(x, z)
        k = 1 << l - 3
        L = [(x * k + u, z * k + v) for u in range(k) for v in range(k) if (x * k + u, z * k + v) in self.files] if k * k <= len(self.files) else [q for q in self.files if q[0] // k == x and q[1] // k == z]
        if l == 4 and not only or len(L) <= 4:
            T = [(q, self.whole(*q)) for q in L]
        else:      # very rough: put together from what is remembered, or only a part is read
            T = []
            for q in L:
                t = self.whole(*q, False)
                if t is False:
                    return self.parts(l, x, z, only)
                T.append((q, t))
        out = None
        for (u, v), t in T:
            if t:
                out = out or Tile()
                if k <= N:
                    shrink(t, k, out, (u - x * k) * (N // k), (v - z * k) * (N // k))
        return out

    def parts(self, l, x, z, only=None, what=3):
        """what 1: only the highest (quicker). only: the tops of a tile that is there already; what it knows is not read again"""
        s = 1 << l
        side = 4 * s if l < 4 else 64      # chunks looked at per side: of very rough squares only a part is read
        step = s * 4 // side
        t, got, n = Tile(), False, 16 // s if s < 16 else 1
        by = {}
        for u in range(side):
            for v in range(side):
                if only and not any(NONE in only[(v * n + b) * N + u * n:(v * n + b) * N + u * n + n] for b in range(n)):
                    continue
                cx, cz = x * 4 * s + u * step + step // 2, z * 4 * s + v * step + step // 2
                by.setdefault((cx >> 5, cz >> 5), []).append((cx, cz, u, v))
        for (rx, rz), L in by.items():
            H = self.head(rx, rz)
            if not H:
                continue
            L = [(H[(cz & 31) * 32 + (cx & 31)], cx, cz, u, v) for cx, cz, u, v in L]
            try:
                f = open(self.files[rx, rz][0], "rb")
            except OSError:
                continue
            with f:
                for e, cx, cz, u, v in sorted(L):
                    if not e:
                        continue
                    for again in (True, False):
                        try:
                            m = self.maps(self.chunk(f, cx, cz, e), what if s < 16 else 1)
                            break
                        except (unpack.Broken, zlib.error, struct.error, OSError, KeyError, ValueError) as q:      # (perhaps written at this moment)
                            m = None
                            if not again:
                                self.bad += 1
                                self.why = str(q)
                    if not m:
                        continue
                    base, (T, G, O) = m[0], (m[1] + [None, None])[:3]
                    got = True
                    G = G or T
                    if n == 1:
                        i = v * N + u
                        t.top[i] = t.low[i] = max(T) + base
                        continue
                    for b in range(n):
                        for a in range(n):
                            i = (v * n + b) * N + u * n + a
                            if s == 1:
                                j = b * 16 + a
                                t.top[i], t.low[i], t.wet[i] = T[j] + base, G[j] + base, bool(O) and G[j] > O[j]
                            else:
                                J = [(b * s + d) * 16 + a * s + c for d in range(s) for c in range(s)]
                                t.top[i], t.low[i] = max(T[j] for j in J) + base, max(G[j] for j in J) + base
                                t.wet[i] = bool(O) and 2 * sum(G[j] > O[j] for j in J) >= len(J)
        return t if got else None

    def area(self):
        """Square kilometres that are known: the heads are quick to read, of very many files a part is counted"""
        L = list(self.files)
        P = L[::max(len(L) // 300, 1)]
        return sum(sum(map(bool, self.head(*p))) for p in P) * 256 / 1e6 * len(L) / max(len(P), 1)

    def key(self):
        return ("region", self.path, None)


class Both:
    """A world of one's own: what Distant Horizons remembers, and from the region files what it has not seen"""
    exact, levels = False, 9

    def __init__(self, path, folder, base=None):
        self.d, self.r = Distant(path, base), Regions(folder)
        self.path, self.base, self.pending = path, self.d.base, {}

    bad = property(lambda s: s.d.bad + s.r.bad, lambda s, v: setattr(s.d, "bad", v - s.r.bad))
    why = property(lambda s: s.d.why or s.r.why)

    def fresh(self):
        return self.d.fresh() | self.r.fresh()

    def close(self):
        self.d.close()
        self.r.close()

    def have(self, l, *box):
        return sorted({*self.d.have(l, *box), *self.r.have(l, *box)})

    def tile(self, l, x, z):
        t = self.d.tile(l, x, z)
        if t and NONE not in t.top:
            return t
        s = N << l
        if not self.r.have(l, x * s, z * s, x * s + s, z * s + s):
            return t
        q = self.r.tile(l, x, z, only=t and t.top)
        if not t or not q:
            return t or q
        for i, h in enumerate(t.top):
            if h == NONE:
                t.top[i], t.low[i], t.wet[i] = q.top[i], q.low[i], q.wet[i]
        return t

    def area(self):
        return max(self.d.area(), self.r.area())

    def key(self):
        return ("both", (self.path, self.r.path), self.base)


# ------------------------------------------------------------------------------------------------ what there is
def _size(p):
    try:
        return os.stat(p).st_size
    except OSError:
        return 0


def world_bottom(folder):
    """The lowest Y of a world, as a chunk of it says, or None"""
    try:
        R = Regions(folder)
        for (x, z), (p, _) in list(R.files.items())[:6]:
            with open(p, "rb") as f:
                for i, e in enumerate(R.head(x, z)):
                    if e:
                        d = R.chunk(f, x * 32 + i % 32, z * 32 + i // 32, e)
                        q = d.find(b"\x03\x00\x04yPos")
                        if q >= 0:
                            return 16 * struct.unpack_from(">i", d, q + 7)[0]
                        break
    except (LandError, OSError, struct.error, zlib.error, unpack.Broken, KeyError):
        pass
    return None


def region_folder(world):
    for q in (Path(world) / "region", Path(world) / "dimensions" / "minecraft" / "overworld" / "region"):
        if q.is_dir():
            return q
    return None


def server_name(folder):
    """The folder of a server is its name in the way of web addresses"""
    n = unquote(str(folder).replace("+", " ")).strip()
    return re.sub(r"[\x00-\x1f]", "", n)[:40] or "Server"


def sources(instance, area=True):
    """Everything of a game folder whose land can be read: [{"kind": "world"|"server", "how": "dh"|"region", "name", "path", "world": folder or None, "time": last change, "km2"}], the newest first"""
    g, out = Path(instance), []

    def add(kind_, how, name, path, world, t):
        out.append({"kind": kind_, "how": how, "name": name, "path": str(path), "world": str(world) if world else None, "time": int(t), "km2": None})
    for w in _dirs(g / "saves"):
        if not (w / "level.dat").is_file():
            continue
        r = region_folder(w)
        for d in (w / "data" / "DistantHorizons.sqlite", w / "dimensions" / "minecraft" / "overworld" / "data" / "DistantHorizons.sqlite"):
            if _size(d) > 20000:
                add("world", "dh", w.name, d, w, os.stat(d).st_mtime)
                break
        if r and any(q.suffix == ".mca" and _size(q) > 8192 for q in _files(r)):
            add("world", "region", w.name, r, w, os.stat(r).st_mtime)
    for s in _dirs(g / "Distant_Horizons_server_data"):
        L = [p / "DistantHorizons.sqlite" for p in _dirs(s) if p.name.endswith("overworld")]
        L = [p for p in L if _size(p) > 20000]
        for p in L:
            add("server", "dh", server_name(s.name) + (" (%d)" % (L.index(p) + 1) if len(L) > 1 else ""), p, None, os.stat(p).st_mtime)
    for s in out if area else []:
        try:
            s["km2"] = round(known(s), 1)
        except LandError as e:
            s["km2"], s["error"] = 0, str(e)
    out.sort(key=lambda s: -s["time"])
    return out


def _dirs(p):
    try:
        return sorted(q for q in p.iterdir() if q.is_dir())
    except OSError:
        return []


def _files(p):
    try:
        yield from p.iterdir()
    except OSError:
        return


def together(S):
    """The list as a player wants it: each world once, with everything that is known about it"""
    out = []
    for s in S:
        w = next((o for o in out if s["world"] and o["world"] == s["world"]), None)
        if not w:
            out.append(dict(s))
        else:
            d, r = (s, w) if s["how"] == "dh" else (w, s)
            w.update(how="both", path=d["path"], region=r["path"], time=max(s["time"], w["time"]), km2=max(s["km2"] or 0, w["km2"] or 0) or None)
    return out


def known(source):
    s = Distant(source["path"], -64) if source["how"] == "dh" else Regions(source["path"]) if source["how"] == "region" else Both(source["path"], source["region"], -64)
    try:
        return s.area()
    finally:
        s.close()


def reader(source):
    """source: one of sources(), or a key"""
    how, path, base = source if isinstance(source, tuple) else (source["how"], source["path"], None)
    if how == "region":
        return Regions(path)
    if how == "both" and isinstance(source, tuple):
        return Both(*path, base)
    if base is None and isinstance(source, dict) and source.get("world"):
        r = region_folder(source["world"])
        base = world_bottom(r) if r else None
        if how == "both":
            try:
                return Both(path, source["region"], base)
            except LandError:      # one of the two cannot be read: the other one is better than nothing
                try:
                    return Distant(path, base)
                except LandError:
                    return Regions(source["region"])
    return Distant(path, base)


# ------------------------------------------------------------------------------------------------ the land
_mine = {}


def _part(job):
    """In a helper process: [(tile, squares or the tile itself)]"""
    key, l, L, cells = job
    r = _mine.get(key)
    if not r:
        _mine.clear()
        r = _mine[key] = reader(key)
    out = []
    for x, z in L:
        t = r.tile(l, x, z)
        out.append((x, z, t and (flats(t, -cells) if cells < 0 else squares(t, cells) if cells else (t.top.tobytes(), t.low.tobytes(), bytes(t.wet)))))
    return out, r.bad


def squares(t, n):
    """A tile as squares of n x n columns: [highest or None, how many columns are known], row by row"""
    out = []
    for z in range(0, N, n):
        R = [t.top[(z + v) * N:(z + v + 1) * N] for v in range(n)]
        for x in range(0, N, n):
            q = [h for r in R for h in r[x:x + n] if h != NONE]
            out.append((max(q) if q else None, len(q)))
    return out


def flats(t, n):
    """The same for building: [lowest ground, highest ground, highest of all, wet?] or None where less than 3/4 is known"""
    out = []
    for z in range(0, N, n):
        for x in range(0, N, n):
            I = [(z + v) * N + x + u for v in range(n) for u in range(n) if t.low[(z + v) * N + x + u] != NONE]
            if 4 * len(I) < 3 * n * n:
                out.append(None)
            else:
                G = [t.low[i] for i in I]
                out.append((min(G), max(G), max(t.top[i] for i in I), 3 * sum(t.wet[i] for i in I) > len(I)))
    return out


class Land:
    """land = Land(source); land.height(x, z); land.grid(...). Reads only what is asked for."""

    def __init__(self, source, helpers=None, keep=700):
        self.source = source
        self.r = reader(source)
        self.keep, self.tiles = keep, OrderedDict()
        self.helpers = min(4, max((os.cpu_count() or 2) - 1, 1)) if helpers is None else helpers

    def close(self):
        self.r.close()

    def fresh(self):
        if self.r.fresh():
            self.tiles.clear()

    @property
    def bad(self):
        return self.r.bad

    def tile(self, l, x, z):
        k = (l, x, z)
        if k in self.tiles:
            self.tiles.move_to_end(k)
            return self.tiles[k]
        t = self.tiles[k] = self.r.tile(l, x, z)
        if len(self.tiles) > self.keep:
            self.tiles.popitem(last=False)
        return t

    def height(self, x, z, l=0):
        """The highest ground at this block, or None"""
        s = N << l
        t = self.tile(l, x // s, z // s)
        h = t.top[(z % s >> l) * N + (x % s >> l)] if t else NONE
        return None if h == NONE else h

    def many(self, l, L, cells=0, step=None):
        """Many tiles -> (x, z, squares or Tile) one after the other; from 150 on several processes read"""
        L = list(L)
        heavy = len(L) * (1 if self.r.exact else 4 ** min(l, 4))
        if heavy < 150 or self.helpers < 2:
            for i, (x, z) in enumerate(L):
                t = self.r.tile(l, x, z)
                if t:
                    yield x, z, flats(t, -cells) if cells < 0 else squares(t, cells) if cells else t
                if step and i % 8 == 0:
                    step(i / len(L))
            return
        import multiprocessing
        from concurrent.futures import ProcessPoolExecutor, as_completed
        n = max(min(len(L) // (self.helpers * 4), 64), 1)
        jobs = [(self.r.key(), l, L[i:i + n], cells) for i in range(0, len(L), n)]
        with ProcessPoolExecutor(self.helpers, multiprocessing.get_context("spawn"), initializer=_quiet, initargs=(list(sys.path),)) as pool:
            F, bad = [pool.submit(_part, j) for j in jobs], 0
            for i, f in enumerate(as_completed(F)):
                R, b = f.result()
                bad = max(bad, b)
                for x, z, q in R:
                    if q and not cells:
                        t = Tile.__new__(Tile)
                        t.top, t.low, t.wet = array("h", q[0]), array("h", q[1]), bytearray(q[2])
                        q = t
                    if q:
                        yield x, z, q
                if step:
                    step((i + 1) / len(F))
            self.r.bad += bad

    def grid(self, x0, z0, w, h, cell, step=None, share=0.9):
        """The highest ground of squares of cell x cell blocks (16, 32, 64, 128 ...), row by row from the north-west corner: Y or None.
        A square of which less than 90 % is known is not known."""
        # Land becomes known in chunks of 16 blocks and a rough section still has the highest block, so columns of 8 or 16 blocks tell the same as fine ones
        l = max(min(cell.bit_length() - 3, 4), 0) if cell <= 1024 else cell.bit_length() - 5
        n = cell >> l
        s, per = N << l, N // n
        T, C = [None] * (w * h), [0] * (w * h)
        if x0 % cell or z0 % cell or cell & cell - 1 or cell < 1:
            raise ValueError("the corner must be a multiple of the square")
        for x, z, q in self.many(l, self.r.have(l, x0, z0, x0 + w * cell, z0 + h * cell), n, step):
            ox, oz = (x * s - x0) // cell, (z * s - z0) // cell
            for j in range(max(-oz, 0), min(per, h - oz)):
                for i in range(max(-ox, 0), min(per, w - ox)):
                    T[(oz + j) * w + ox + i], C[(oz + j) * w + ox + i] = q[j * per + i]
        full = share * n * n
        return [t if c >= full else None for t, c in zip(T, C)]

    def box(self):
        """x0, z0, x1, z1 of everything that is known (roughly), or None"""
        l = 4 if self.r.exact else 3
        P = self.r.have(l)
        s = N << l
        return (min(p[0] for p in P) * s, min(p[1] for p in P) * s, max(p[0] for p in P) * s + s, max(p[1] for p in P) * s + s) if P else None

    def middle(self):
        """Where most of the land is known: x, z and the size of that place"""
        P = self.r.have(3)
        if not P:
            P = self.r.have(0)
            s = N
        else:
            s = N << 3
        if not P:
            return None
        big = 8192 // s
        C = Counter((x // big, z // big) for x, z in P)
        q = max(C, key=lambda k: (sum(C.get((k[0] + a, k[1] + b), 0) for a in (-1, 0, 1) for b in (-1, 0, 1)), k))
        Q = [p for p in P if abs(p[0] // big - q[0]) < 2 and abs(p[1] // big - q[1]) < 2]
        X, Z = sorted(p[0] for p in Q), sorted(p[1] for p in Q)
        return (X[len(X) // 2] * s + s // 2, Z[len(Z) // 2] * s + s // 2, max(X[-1] - X[0], Z[-1] - Z[0]) * s + s)

    def highest(self, box=None, limit=6.0):
        """The highest ground (in a box): (Y, x, z, sure?) or None. From rough to fine, and only where it can still be higher"""
        r = self.r
        if isinstance(r, Both):      # (going through all region files takes minutes)
            d = Land.__new__(Land)
            d.r, d.keep, d.tiles = r.d, 700, OrderedDict()
            q = d.highest(box, limit)
            return q and (*q[:3], q[3] and r.r.area() < 1.1 * r.d.area())
        box = box or (-FAR, -FAR, FAR, FAR)
        end, Q, k, L, l = time.time() + limit, [], 0, [], 5
        if r.exact:      # the roughest level that has (nearly) everything
            f = next((f for f in (3, 0) if r.have(f, *box)), None)
            if f is None:
                return None
            P = set(r.have(f, *box))
            for l in range(7, f - 1, -1):
                L = {(x >> l - f, z >> l - f) for x, z in P}
                if len(L) > 3 and len(L - set(r.have(l, *box))) <= len(L) // 20 or l == f:
                    break
        else:
            L = r.have(l, *box)

        def put(l, x, z):
            nonlocal k
            t, s = self.tile(l, x, z), 1 << l
            best = None
            for i, h in enumerate(t.top if t else ()):
                if h != NONE and (best is None or h > best[0]):
                    X, Z = (x * N + i % N) * s, (z * N + i // N) * s
                    if X + s > box[0] and X < box[2] and Z + s > box[1] and Z < box[3]:
                        best = h, X, Z
            if best:
                k += 1
                heapq.heappush(Q, (-best[0], l, k, x, z, best))
        late = False
        for x, z in L:
            put(l, x, z)
            if time.time() > end:
                late = True
                break
        if not Q or not r.exact:
            return (*Q[0][5], False) if Q else None
        end = max(end, time.time() + 1)
        rough = Q[0][5]
        while Q:
            _, l, _, x, z, best = heapq.heappop(Q)
            if l <= 1:
                return (*best, not late)
            if time.time() > end:
                break
            n = len(Q)
            for u in (0, 1):
                for v in (0, 1):
                    put(l - 1, 2 * x + u, 2 * z + v)
            if len(Q) == n:      # nothing finer is known
                return (*best, not late)
        return (*rough, False)


def sites(*a, **k):
    from . import strips
    return strips.sites(*a, **k)


def approach(*a, **k):
    from . import strips
    return strips.approach(*a, **k)


def _quiet(paths):
    for p in paths:
        if p not in sys.path:
            sys.path.append(p)
    try:
        os.nice(5)      # the game may be running
    except (AttributeError, OSError):
        pass


# ------------------------------------------------------------------------------------------------ the map for the flight computer
MOST = 60000
BOTTOM = -64


def code(y):
    """Y -> the number in the file, always rounded up"""
    return None if y is None else min(max((y - BOTTOM + 1) // 2, 1), 255)


def pack(V, slack=0):
    """Numbers -> runs. slack: a run may stand up to that much too high (never too low), that makes it shorter"""
    out, i, n = bytearray(), 0, len(V)
    while i < n:
        lo = hi = V[i]
        j = i + 1
        while j < n and j - i < 255:
            v = V[j]
            if v == lo == hi or v and lo and max(hi, v) - min(lo, v) <= slack:
                lo, hi = min(lo, v), max(hi, v)
                j += 1
            else:
                break
        out += bytes((hi, j - i))
        i = j
    return bytes(out)


def name_of(s):
    return re.sub(r"[^A-Z0-9_-]+", "-", str(s).upper()).strip("-")[:24] or "LAND"


def one_map(land, box, cell, name, step=None):
    """-> (bytes, what was made) of one map"""
    x0, z0 = box[0] // cell * cell, box[1] // cell * cell
    w, h = max(-(-(box[2] - x0) // cell), 1), max(-(-(box[3] - z0) // cell), 1)
    G = [code(y) or 0 for y in land.grid(x0, z0, w, h, cell, step)]
    # (rows and columns at the rim of which nothing is known cost nothing to leave out)
    rows = [j for j in range(h) if any(G[j * w:(j + 1) * w])]
    if not rows:
        return b"", None
    cols = [i for i in range(w) if any(G[i::w])]
    G = [G[j * w + i] for j in range(rows[0], rows[-1] + 1) for i in range(cols[0], cols[-1] + 1)]
    x0, z0, w, h = x0 + cols[0] * cell, z0 + rows[0] * cell, cols[-1] - cols[0] + 1, rows[-1] - rows[0] + 1
    return (x0, z0, w, h, G), cell


def text_of(m, slack):
    (x0, z0, w, h, G), cell, name = m
    b = pack(G, slack)
    return ("PPH1 %d %d %d %d %d %d %s\n" % (cell, x0, z0, w, h, len(b), name)).encode("ascii") + b


def around(runways, r):
    """Boxes of r metres around the runways; those that lie on each other become one"""
    B = []
    for q in runways:
        a = math.radians(q.get("crs") or 0)
        n = q.get("len") or 0
        X, Z = (q["x"], q["x"] + n * math.sin(a)), (q["z"], q["z"] - n * math.cos(a))
        B.append([int(min(X) - r), int(min(Z) - r), int(max(X) + r), int(max(Z) + r)])
    size = lambda b: (b[2] - b[0]) * (b[3] - b[1])
    again = True
    while again:
        again = False
        for i in range(len(B)):
            for j in range(i + 1, len(B)):
                u = [min(B[i][0], B[j][0]), min(B[i][1], B[j][1]), max(B[i][2], B[j][2]), max(B[i][3], B[j][3])]
                if size(u) <= 1.05 * (size(B[i]) + size(B[j])):
                    B[i] = u
                    del B[j]
                    again = True
                    break
            if again:
                break
    return B


# cell and reach around the runways, reach of the rough map, how much too high a run may stand near and far (steps of 2 m)
PLANS = [(32, 6000, None, 0, 0), (32, 3500, None, 0, 1), (64, 6000, None, 0, 1), (64, 6000, None, 1, 2), (64, 4000, None, 1, 3), (64, 3000, None, 1, 4), (64, 3000, 16000, 1, 4), (64, 3000, 10000, 2, 5), (64, 2000, 8000, 2, 6), (128, 6000, 8000, 2, 6), (128, 3000, 5000, 3, 8), (128, 2000, 2000, 4, 12)]


def write(path, land, runways=(), area=None, name=None, most=MOST, step=None):
    """The file /heights.dat for the flight computer (see CONTRACT). runways: [{"x", "z", "crs", "len"}]; area: x0, z0, x1, z1 in blocks, or None = 20 km around the
    runways, without runways where most of the land is known. path None: only the bytes. -> {"bytes", "data", "maps": [...], "short": words or None}"""
    R = list(runways)
    name = name_of(name or (land.source.get("name") if isinstance(land.source, dict) else "LAND"))
    wish = area
    if not area:
        if R:
            B = around(R, 20000)
            area = [min(b[0] for b in B), min(b[1] for b in B), max(b[2] for b in B), max(b[3] for b in B)]
        else:
            m = land.middle()
            if not m:
                raise LandError("Nothing is known about this land yet. " + FIRST)
            area = [int(m[0] - 20000), int(m[1] - 20000), int(m[0] + 20000), int(m[1] + 20000)]
    k = land.box()
    if k:
        area = [max(area[0], k[0]), max(area[1], k[1]), min(area[2], k[2]), min(area[3], k[3])]
    if not k or area[0] >= area[2] or area[1] >= area[3]:
        raise LandError("Nothing is known about the land there yet. " + FIRST)
    grids, done, tell = {}, [0.0], step or (lambda p: None)

    def get(box, cell):
        key = (tuple(box), cell)
        if key not in grids:
            a, b = done[0], done[0] + (1 - done[0]) * 0.4      # (nobody knows how many tries it takes: each reading gets a part of what is left)
            m = one_map(land, box, cell, name, lambda p: tell(a + (b - a) * p))
            done[0] = b
            grids[key] = (*m, name) if m[1] else None
        return grids[key]
    best = None
    # a map of n squares takes at least a tenth of a byte for each: do not read what cannot fit
    for i, (cell, reach, far, s1, s2) in enumerate(PLANS):
        near = [b for b in around(R, reach)]
        far_ = area
        if far is not None and R:
            B = around(R, far)
            far_ = [max(area[0], min(b[0] for b in B)), max(area[1], min(b[1] for b in B)), min(area[2], max(b[2] for b in B)), min(area[3], max(b[3] for b in B))]
        squares_ = sum((b[2] - b[0]) * (b[3] - b[1]) for b in near) / cell ** 2
        if squares_ > most * 4 and i < len(PLANS) - 1:
            continue
        out, maps, coarse, total = [], [], 128, 0
        for b in near:
            m = get(b, cell)
            if m:
                out.append(text_of(m, s1))
                maps.append((m, cell))
                total += len(out[-1])
                if total > most:
                    break
        if total > most:
            continue
        if far_[0] < far_[2] and far_[1] < far_[3]:
            while (far_[2] - far_[0]) * (far_[3] - far_[1]) / coarse ** 2 > 400000:
                coarse *= 2
            m = get(far_, coarse)
            if m:
                out.append(text_of(m, s2))
                maps.append((m, coarse))
        data = b"".join(out)
        if not data:
            continue
        best = data, maps, i, coarse
        if len(data) <= most:
            break
    if not best:
        raise LandError("Nothing is known about the land there yet. " + FIRST)
    data, maps, i, coarse = best
    while len(data) > most:      # (only with very many airports: the rough map alone, rougher and rougher)
        coarse *= 2
        m = get(area, coarse)
        if not m or coarse > 4096:
            raise LandError("This area is too big for the computer in the game.")
        data, maps = text_of(m, 6), [(m, coarse)]
        i = len(PLANS)
    if path is not None:
        p = Path(path)
        t = p.with_name("." + p.name + ".part")
        t.write_bytes(data)
        os.replace(t, p)
    say = []
    if i > 3:
        say.append("The land near your runways is in the map with squares of %d m" % maps[0][1] + (", farther away only up to %d km from them." % (PLANS[min(i, len(PLANS) - 1)][2] // 1000) if i < len(PLANS) and PLANS[i][2] else "."))
    if coarse > 128:
        say.append("The land far away is in the map with squares of %d m." % coarse)
    tell(1)
    return {"bytes": len(data), "data": data, "short": " ".join(say) or None,
            "maps": [{"cell": c, "x0": m[0][0], "z0": m[0][1], "w": m[0][2], "h": m[0][3], "known": sum(map(bool, m[0][4])), "top": max(m[0][4]) * 2 + BOTTOM} for m, c in maps]}


FIRST = "Fly or walk there once with Distant Horizons on."


def read(data):
    """What the flight computer does with the file: [{"cell", "x0", "z0", "w", "h", "name", "v": numbers}]. For the tests and for the page"""
    out, p = [], 0
    while p < len(data):
        q = data.index(b"\n", p)
        m = re.fullmatch(rb"PPH1 (\d+) (-?\d+) (-?\d+) (\d+) (\d+) (\d+) ([A-Z0-9_-]{1,24})", data[p:q])
        if not m:
            raise ValueError("not a map")
        cell, x0, z0, w, h, n = (int(v) for v in m.groups()[:6])
        b, v = data[q + 1:q + 1 + n], bytearray()
        if len(b) < n or n & 1:
            raise ValueError("cut off")
        for i in range(0, n, 2):
            if not b[i + 1]:
                raise ValueError("empty run")
            v += b[i:i + 1] * b[i + 1]
        if len(v) != w * h:
            raise ValueError("wrong number of squares")
        out.append({"cell": cell, "x0": x0, "z0": z0, "w": w, "h": h, "name": m[7].decode(), "v": bytes(v)})
        p = q + 1 + n
    return out


def look(maps, x, z):
    """The highest ground there may be at this place (Y), or None"""
    for m in maps:
        i, j = math.floor((x - m["x0"]) / m["cell"]), math.floor((z - m["z0"]) / m["cell"])
        if 0 <= i < m["w"] and 0 <= j < m["h"]:
            v = m["v"][j * m["w"] + i]
            if v:
                return BOTTOM + 2 * v
    return None
