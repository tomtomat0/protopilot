"""Schematics: Minecraft's structure format (.nbt) as Create writes it, with Sable's addition "sub_levels" (aircraft that
stood in the copied area; each is a structure of its own with uuid, position and orientation)."""
import struct
from array import array
from collections import Counter

try:
    from . import nbtread as nbt, reader_files as fs, reader_parts as parts
    from .reader_world import AIR, extends
except ImportError:
    import nbtread as nbt
    import reader_files as fs
    import reader_parts as parts
    from reader_world import AIR, extends

MAX_BLOCKS = 3000000

# A block without extra data always looks the same in the file, in one of two orders. Reading those directly is ~10 times faster.
_POS, _STATE = b"\x09\x00\x03pos\x03\x00\x00\x00\x03", b"\x03\x00\x05state"
_A, _B = struct.Struct(">11s3i8si1s"), struct.Struct(">8si11s3i1s")


class Blocks:
    """The list "blocks" of a structure as plain numbers, x y z state one after another."""

    def __init__(self, want_data):
        self.a, self.data, self.want = array("i"), {}, want_data

    def read(self, r, count):
        a, b, big = self.a, r.b, r.skip
        if count > 40000000:
            raise nbt.NbtError("%d blocks: too large" % count)
        end = len(b) - _A.size
        r.skip = big if self.want else big | {"nbt"}
        for _ in range(count):
            p = r.p
            if p <= end:
                t = _A.unpack_from(b, p)
                if t[0] == _POS and t[4] == _STATE and t[6] == b"\0":
                    a.extend((t[1], t[2], t[3], t[5]))
                    r.p = p + 36
                    continue
                t = _B.unpack_from(b, p)
                if t[0] == _STATE and t[2] == _POS and t[6] == b"\0":
                    a.extend((t[3], t[4], t[5], t[1]))
                    r.p = p + 36
                    continue
            c = r.compound()
            q, s = c.get("pos"), c.get("state")
            if not isinstance(q, list) or len(q) != 3 or not isinstance(s, int):
                continue
            a.extend((int(q[0]), int(q[1]), int(q[2]), s))
            if c.get("nbt"):
                self.data[tuple(q)] = c["nbt"]
        r.skip = big
        return self


def parse(path, want_data=True):
    def once():
        def read(r, n):
            return Blocks(want_data).read(r, n)
        root = nbt.parse(nbt.unpack(fs.read(path)), () if want_data else ("entities",), {"blocks": read})
        if not isinstance(root.get("blocks"), Blocks) or not (root.get("palette") or root.get("palettes")):
            raise nbt.NbtError("this is not a schematic (it has no list of blocks)")
        return root
    return fs.retry(once)


def states(struct_):
    p = struct_.get("palette") or (struct_.get("palettes") or [[]])[0]
    return [s if isinstance(s, dict) else {} for s in p]


def summary(struct_):
    """(blocks, size, Counter of names, number of blocks that only extend a big thruster), air not counted."""
    if not isinstance(struct_.get("blocks"), Blocks):
        return 0, None, Counter(), 0
    a, pal, names, solid = struct_["blocks"].a, states(struct_), Counter(), set()
    for s, n in Counter(a[3::4]).items():
        if 0 <= s < len(pal) and pal[s].get("Name") not in AIR:
            names[str(pal[s].get("Name"))] += n
            solid.add(s)
    n = sum(names.values())
    if not n:
        return 0, None, names, 0
    if len(solid) == len(set(a[3::4])):
        size = [max(a[i::4]) - min(a[i::4]) + 1 for i in range(3)]
    else:
        st = a[3::4]
        size = []
        for i in range(3):
            v = [x for x, s in zip(a[i::4], st) if s in solid]
            size.append(max(v) - min(v) + 1)
    return n, size, names, sum(extends(b) for b in struct_["blocks"].data.values())


def body(struct_, name=None):
    out = {"palette": [], "blocks": [], "be": {}, "entities": [], "uuid": parts.uuid_text(struct_.get("uuid")), "orientation": None, "name": name}
    raw = struct_.get("blocks")
    if isinstance(raw, Blocks):
        pal, src = parts.Palette(), states(struct_)
        index = [None if s.get("Name") in AIR or not s.get("Name") else pal.add(s) for s in src]
        a = raw.a
        if sum(n for s, n in Counter(a[3::4]).items() if 0 <= s < len(index) and index[s] is not None) > MAX_BLOCKS:
            raise fs.ReadError("This build has more than %d million blocks: too large to work on." % (MAX_BLOCKS // 1000000))
        it, n, cells = iter(a), len(index), {}
        for x, y, z, s in zip(it, it, it, it):
            if 0 <= s < n and index[s] is not None:
                cells[x, y, z] = index[s]                         # a later entry for the same place wins, as in the game
            elif cells:
                cells.pop((x, y, z), None)
        out["blocks"] = [[x, y, z, i] for (x, y, z), i in cells.items()]
        out["palette"], out["cells"] = pal.list, cells
        out["be"] = {k: v for k, v in raw.data.items() if k in cells}
    for e in struct_.get("entities") or []:
        d = e.get("nbt") if isinstance(e, dict) else None
        q = e.get("pos") if d else None
        if d and d.get("id") and isinstance(q, list) and len(q) == 3:
            out["entities"].append((str(d["id"]), [float(v) for v in q], d))
    o = struct_.get("orientation")
    if isinstance(o, dict) and all(isinstance(o.get(c), float) for c in "xyzw"):
        out["orientation"] = tuple(o[c] for c in "xyzw")
    return out


def bodies(root):
    """The structure itself first, then the aircraft (sublevels) stored in it. Only the outside one has no uuid."""
    subs = [s for s in root.get("sub_levels") or [] if isinstance(s, dict)]
    out = [body(root)] + [body(s) for s in subs]
    if subs:
        out[0]["orientation"] = (0.0, 0.0, 0.0, 1.0)
    return out
