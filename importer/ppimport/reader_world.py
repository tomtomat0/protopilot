"""World saves: the storage files of Sable (sublevels) and Minecraft's region files. Checked against Sable 2.0.6
(SubLevelStorageFile, SubLevelSerializer, ServerLevelPlot).

<dimension>/sublevels/r.X.Z.N.slvls  up to 1024 sublevels: header of 1024 numbers (start sector << 8 | sectors, 4096 bytes each),
                                     then length, one byte of kind (16 = the data is in the folder r.X.Z.r, file <index>.slvl), gzip NBT
<dimension>/sublevels/r.X.Z.slvlr    which of them the game still uses ("pointers": N << 16 | index), sectors of 128 bytes
A sublevel's sections are numbered from the bottom of the dimension, NOT from height 0 (overworld: section 0 is at y -64)."""
import struct
from collections import Counter

try:
    from . import nbtread as nbt, reader_files as fs
except ImportError:
    import nbtread as nbt
    import reader_files as fs

AIR = {"minecraft:air", "minecraft:cave_air", "minecraft:void_air", "minecraft:structure_void", "air"}
ORIGIN = 10000                       # first plot of Sable, in plots
LOAD_SKIP = ("block_ticks", "fluid_ticks", "heightmaps", "BlockLight", "SkyLight")


def region_name(path):
    """r.X.Z.N.slvls -> (X, Z, N) as text, or None."""
    q = fs.base(path).split(".")
    return (q[1], q[2], q[3]) if len(q) == 5 and q[0] == "r" and q[4] == "slvls" else None


def entry_indices(data):
    n = min(len(data), 4096) // 4
    return [(i, v) for i, v in enumerate(struct.unpack_from(">%dI" % n, data)) if v]


def entry_bytes(path, data, index, span):
    """The NBT bytes of one sublevel of a storage file."""
    p = (span >> 8) * 4096
    if p < 4096 or p + 5 > len(data):
        raise nbt.NbtError("the entry lies outside of the file (is the game saving?)")
    n, kind = struct.unpack_from(">iB", data, p)
    if kind & 16:
        q = fs.base(path).split(".")
        ext = fs.join(fs.parent(path), ".".join(q[:3]) + ".r", "%d.slvl" % index)
        if not fs.isfile(ext):
            raise nbt.NbtError("its separate data file %s is missing" % fs.base(ext))
        return nbt.unpack(fs.read(ext))
    if n < 2 or p + 4 + n > len(data):
        raise nbt.NbtError("the entry is cut off (is the game saving?)")
    return nbt.unpack(data[p + 5:p + 4 + n])


def uuid_text(v):
    if isinstance(v, (list, tuple)) and len(v) == 4 and all(isinstance(x, int) for x in v):
        h = "".join("%08x" % (x & 0xFFFFFFFF) for x in v)
        return "-".join((h[:8], h[8:12], h[12:16], h[16:20], h[20:]))
    return None


def used_entries(folder, x, z):
    """{(N, index)} of the sublevels in region X, Z the game still uses; None if that is not known."""
    p = fs.join(folder, "r.%s.%s.slvlr" % (x, z))
    if not fs.isfile(p):
        return None
    try:
        data, out = fs.read(p), set()
        for _, v in entry_indices(data):
            o = (v >> 8) * 128
            n, kind = struct.unpack_from(">iB", data, o)
            if kind & 16:
                return None
            for t in nbt.parse(nbt.unpack(data[o + 5:o + 4 + n])).get("pointers", []):
                out.add((t >> 16, t & 0xFFFF))
        return out
    except Exception:
        return None


def section_states(states):
    """(palette, list of 4096 palette numbers) or (palette, None) when the whole section is one block."""
    pal = states.get("palette") or []
    data = states.get("data")
    if not pal or not data or len(pal) == 1:
        return pal, None
    bits = max(4, (len(pal) - 1).bit_length())
    if -(-4096 // (64 // bits)) != len(data):
        bits = next((b for b in range(4, 33) if -(-4096 // (64 // b)) == len(data)), 0)
        if not bits:
            raise nbt.NbtError("a part of the blocks is damaged")
    per, mask, out = 64 // bits, (1 << bits) - 1, []
    zero = [0] * per
    shifts = range(0, per * bits, bits)
    for v in data:
        out += [(v >> s) & mask for s in shifts] if v else zero
    return pal, out


def chunk_pos(key):
    k = int(key) & 0xFFFFFFFFFFFFFFFF
    x, z = k & 0xFFFFFFFF, k >> 32
    return x - (1 << 32) if x >> 31 else x, z - (1 << 32) if z >> 31 else z


def sections(chunk):
    s = chunk.get("sections") or {}
    if isinstance(s, dict):
        return [(int(k), v) for k, v in s.items()]
    return [(v.get("Y", i), v) for i, v in enumerate(s)]


def summary(root):
    """(blocks, size, Counter of names, number of blocks that only extend a big thruster) of a sublevel."""
    lo, hi, names = [1 << 40] * 3, [-1 << 40] * 3, Counter()
    for key, c in ((root.get("plot") or {}).get("chunks") or {}).items():
        cx, cz = chunk_pos(key)
        for sy, s in sections(c):
            pal, idx = section_states(s.get("block_states") or {})
            if not pal:
                continue
            solid = [p.get("Name") not in AIR for p in pal]
            if idx is None:
                if solid[0]:
                    names[pal[0]["Name"]] += 4096
                    _grow(lo, hi, cx * 16, sy * 16, cz * 16, 15)
                continue
            for k, n in Counter(idx).items():
                if k < len(pal) and solid[k]:
                    names[pal[k]["Name"]] += n
            at = [i for i, v in enumerate(idx) if v < len(solid) and solid[v]]
            if at:
                xs, zs = {i & 15 for i in at}, {i >> 4 & 15 for i in at}
                _grow(lo, hi, cx * 16 + min(xs), sy * 16 + (at[0] >> 8), cz * 16 + min(zs), 0)
                _grow(lo, hi, cx * 16 + max(xs), sy * 16 + (at[-1] >> 8), cz * 16 + max(zs), 0)
    n = sum(names.values())
    more = sum(extends(b) for c in ((root.get("plot") or {}).get("chunks") or {}).values() for b in c.get("block_entities") or [])
    return n, [hi[i] - lo[i] + 1 for i in range(3)] if n else None, names, more


def extends(b):
    """Is this block entity a part of a thruster of several blocks, but not the one that leads it? (Create Propulsion)"""
    return "ControllerOffX" in b and "thruster" in str(b.get("id")) and any(b.get(k) for k in ("ControllerOffX", "ControllerOffY", "ControllerOffZ"))


def _grow(lo, hi, x, y, z, d):
    for i, v in enumerate((x, y, z)):
        lo[i] = min(lo[i], v)
        hi[i] = max(hi[i], v + d)


def bottom_section(dim_folder, dim):
    """The lowest section of a dimension: from one of its land files, else the usual value. -> (section, known?)"""
    folder = fs.join(dim_folder, "region")
    tried = 0
    for n in fs.names(folder):
        if not n.endswith(".mca") or tried >= 6:
            continue
        try:
            p = fs.join(folder, n)
            if fs.size(p) < 8192 or fs.size(p) > 64 << 20:
                continue
            tried += 1
            for _, c in region_chunks(p, None, 1, ("block_entities", "sections", "structures", "Heightmaps")):
                if "yPos" in c:
                    return c["yPos"], True
        except Exception:
            continue
    return {"minecraft:overworld": (-4, True), "minecraft:the_nether": (0, True), "minecraft:the_end": (0, True)}.get(dim, (0, False))


def region_chunks(path, wanted=None, most=None, skip=()):
    """(index, chunk NBT) of a region file (.mca). wanted: set of indices, or None for all."""
    head = fs.read(path, 4096)
    if len(head) < 4096:
        return
    want = [(i, v) for i, v in entry_indices(head) if wanted is None or i in wanted]
    if not want:
        return
    data, n = fs.read(path), 0
    for i, v in want:
        p = (v >> 8) * 4096
        if p < 8192 or p + 5 > len(data):
            raise nbt.NbtError("%s is cut off (is the game saving?)" % fs.base(path))
        ln, kind = struct.unpack_from(">iB", data, p)
        if kind & 128:
            q = fs.base(path).split(".")
            ext = fs.join(fs.parent(path), "c.%d.%d.mcc" % (int(q[1]) * 32 + i % 32, int(q[2]) * 32 + i // 32))
            raw = fs.read(ext)
        else:
            raw = data[p + 5:p + 4 + ln]
            if len(raw) < ln - 1:
                raise nbt.NbtError("%s is cut off (is the game saving?)" % fs.base(path))
        yield i, nbt.parse(nbt.unpack(raw), skip)
        n += 1
        if most and n >= most:
            return


def plot_chunks(root):
    """(first chunk x, first chunk z, chunks along a side) of the plot of a sublevel, and a warning or None."""
    plot = root.get("plot") or {}
    log = plot.get("log_size", 7)
    px, pz = plot.get("plot_x", 0), plot.get("plot_z", 0)
    ox, oz, warn = ORIGIN, ORIGIN, None
    votes = Counter()
    for key, c in (plot.get("chunks") or {}).items():
        cx, cz = chunk_pos(key)
        for b in c.get("block_entities") or []:
            if "x" in b and "z" in b:
                votes[(b["x"] >> 4) - cx, (b["z"] >> 4) - cz] += 1
    x0, z0 = (ox + px) << log, (oz + pz) << log
    if votes:
        (vx, vz), n = votes.most_common(1)[0]
        if (vx, vz) != (x0, z0) and n * 2 > sum(votes.values()):
            warn = "The place of this sublevel was taken from its machines (chunk %d, %d) because the usual rule gives another one." % (vx, vz)
            x0, z0 = vx, vz
    return x0, z0, 1 << log, warn


def plot_entities(dim_folder, x0, z0, side, box):
    """All entities stored at the plot, within box (lowest and highest chunk x and z), and warnings."""
    out, warn = [], []
    folder = fs.join(dim_folder, "entities")
    ax, bx = max(x0, box[0] - 2), min(x0 + side - 1, box[1] + 2)
    az, bz = max(z0, box[2] - 2), min(z0 + side - 1, box[3] + 2)
    for rx in range(ax >> 5, (bx >> 5) + 1):
        for rz in range(az >> 5, (bz >> 5) + 1):
            p = fs.join(folder, "r.%d.%d.mca" % (rx, rz))
            if not fs.isfile(p):
                continue
            want = {(x & 31) + (z & 31) * 32 for x in range(max(ax, rx * 32), min(bx, rx * 32 + 31) + 1)
                    for z in range(max(az, rz * 32), min(bz, rz * 32 + 31) + 1)}
            try:
                for _, c in fs.retry(lambda: list(region_chunks(p, want))):
                    out += [e for e in c.get("Entities") or [] if isinstance(e, dict)]
            except Exception as e:
                warn.append("The file with the moving parts (%s) could not be read: %s. Fins, flaps or propellers may be missing." % (fs.base(p), e))
    return out, warn
