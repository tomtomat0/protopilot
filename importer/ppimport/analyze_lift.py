"""Which blocks carry in the air, and how much: every mod has its own numbers.

The rule is Sable's (BlockSubLevelLiftProvider.contributeLiftAndDrag, 2.0.6). Every wing block has three numbers, L (lift, there without any angle), Kp (what
it carries more with more angle) and Kd (plain drag), and a side it looks to. They are written in the mods' program code: no setting, tag or datapack changes
them, so a table of the mods is enough, and for a mod that is not in it the numbers are read from its file in the mods folder. (That file is only read, as
bytes: nothing in it is run.) A block that looks like a wing and whose numbers cannot be found is "lift not known". It is never counted as an ordinary one.

lift_kind(name, props) -> (L, Kp, Kd, direction) or None;  look(names, spaces, source) finds out about blocks the table does not have."""
import io, os, re, struct, zipfile

KD = 0.068882026
SAIL, FLAT, DRAG = (0.475, 0.75, KD), (0.0, 1.75, KD), (0.0, 0.0, KD)
# mod: [(which blocks, numbers, the property that says where it looks)]. "facing": the lift goes that way; "axis": both sides are alike. None: nothing in the air
TABLE = {
    "create": [(r"sail_frame|\w*_?sail", SAIL, "facing")],                                                 # Sable gives Create's sails its own normal values (SailBlockMixin)
    "simulated": [(r"\w*symmetric_sail", FLAT, "axis")],                                                   # SymmetricSailBlock
    "createpropulsion": [(r"copycat_wing_8", (0.7125, 0.75, KD), "facing"), (r"copycat_wing_12", (0.95, 0.75, KD), "facing"),      # CopycatWingBlock: 1.5 and 2 times the lift, the same drag
                         (r"wing|tempered_wing|copycat_wing", SAIL, "facing")],                            # WingBlock
    "aeroengineering": [(r"\w*copycat_symmetric_sail(_top|_bottom)?", FLAT, "axis"), (r"\w*copycat_sail(_top|_bottom)?", SAIL, "facing")],
    "create_high_seas": [(r"\w*_?sail", DRAG, "axis"), (r"\w*_?rudder", None, "axis")],                    # BoatSailBlock: only drag here (the mod's own wind is not counted). RudderBlock: works in water only
}
TABLE = {ns: [(re.compile(p), v, how) for p, v, how in L] for ns, L in TABLE.items()}
WORDS = re.compile(r"(^|_)(wings?|winglets?|sails?|airfoils?|aerofoils?|ailerons?|rudders?|stabili[sz]ers?|elevons?|flaperons?|canards?|fins?)(_|\d|$)")
AX = {"x": "east", "y": "up", "z": "south"}
DIRS = ("north", "south", "west", "east", "up", "down")
OPEN = set()      # wing blocks of the aircraft at hand whose numbers nobody knows
READ = {}      # block: (L, Kp, Kd, "facing" or "axis"), read from the mods folder for the aircraft at hand


def use(read, unknown=()):
    """The numbers an analysis has read ("liftRead" in it) count from now on, and what it could not find out ("liftUnknown")"""
    READ.clear()
    OPEN.clear()
    OPEN.update(u["block"] for u in unknown or ())
    READ.update({k: tuple(v) for k, v in (read or {}).items()})


def listed(name):
    """(numbers or None, property) from the table; None if the table does not know the block"""
    ns, _, n = name.partition(":")
    return next(((v, how) for p, v, how in TABLE.get(ns, ()) if p.fullmatch(n)), None)


def lift_kind(name, props):
    """(L, Kp, Kd, direction of the face) or None. The lift pushes towards the face; Kp acts on the speed through the face."""
    r = READ.get(name)
    k = (r[:3], r[3]) if r else listed(name)
    if not k or not k[0]:
        return None
    d = AX.get(str(props.get("axis"))) if k[1] == "axis" else props.get("facing")
    if d not in DIRS:      # (a block that names its side the other way)
        d = props.get("facing") if k[1] == "axis" else None if k[0][0] else AX.get(str(props.get("axis")))
    return tuple(k[0]) + (d,) if d in DIRS else None


def flap_kind(name, props):
    """The same for what hangs on a flap bearing. A block whose lift is not known still makes a control surface of it: which one shows its place, and how strong it
    is the autopilot measures in flight. Until then it counts as the usual sail of that shape. (Never so for the wings.)"""
    if name not in OPEN:
        return lift_kind(name, props)
    d = AX.get(str(props.get("axis"))) or props.get("facing")
    return (FLAT if "axis" in props else SAIL) + (d,) if d in DIRS else None


# ------------------------------------------------------------------------------------------------ the numbers in a mod's class files
IFACE = b"dev/ryanhcode/sable/api/block/BlockSubLevelLiftProvider"
BASE = {IFACE.decode(): SAIL + (None,), "com/simibubi/create/content/contraptions/bearing/SailBlock": SAIL + ("facing",),
        "dev/simulated_team/simulated/content/blocks/symmetric_sail/SymmetricSailBlock": FLAT + ("axis",)}
ASK = {"sable$getLiftScalar": 0, "sable$getParallelDragScalar": 1, "sable$getDirectionlessDragScalar": 2}


class Odd(Exception):
    pass


def klass(b):
    """{name, super, interfaces, methods: {name: code}, pool} of a class file"""
    if b[:4] != b"\xca\xfe\xba\xbe":
        raise Odd("no class file")
    n, = struct.unpack_from(">H", b, 8)
    pool, p, i = [None] * n, 10, 1
    while i < n:
        t = b[p]
        if t == 1:
            l, = struct.unpack_from(">H", b, p + 1)
            pool[i] = b[p + 3:p + 3 + l].decode("utf-8", "replace")
            p += 3 + l
        elif t in (3, 4):
            pool[i] = struct.unpack_from(">i" if t == 3 else ">f", b, p + 1)[0]
            p += 5
        elif t in (5, 6):
            p, i = p + 9, i + 1
        elif t in (7, 8, 16, 19, 20):
            pool[i] = ("ref", struct.unpack_from(">H", b, p + 1)[0])
            p += 3
        elif t in (9, 10, 11, 12, 17, 18):
            pool[i] = ("two",) + struct.unpack_from(">HH", b, p + 1)
            p += 5
        elif t == 15:
            p += 4
        else:
            raise Odd("unknown constant")
        i += 1
    name = lambda k: pool[pool[k][1]] if k else None
    _, me, up, ni = struct.unpack_from(">HHHH", b, p)
    p += 8
    ifs = [name(k) for k in struct.unpack_from(">%dH" % ni, b, p)]
    p += 2 * ni
    M = {}
    for part in (0, 1):      # fields, then methods
        m, = struct.unpack_from(">H", b, p)
        p += 2
        for _ in range(m):
            _, nm, _, na = struct.unpack_from(">HHHH", b, p)
            p += 8
            for _ in range(na):
                an, l = struct.unpack_from(">HI", b, p)
                if part and pool[an] == "Code":
                    M[pool[nm]] = b[p + 14:p + 14 + struct.unpack_from(">I", b, p + 10)[0]]
                p += 6 + l
    return {"name": name(me), "super": name(up), "interfaces": ifs, "methods": M, "pool": pool}


def constant(c, code):
    """The number a method gives back, if it is no more than "return 0.475f" """
    v, p = None, 0
    if code[:1] and 11 <= code[0] <= 13:
        v, p = float(code[0] - 11), 1
    elif code[:1] == b"\x12":
        v, p = c["pool"][code[1]], 2
    elif code[:1] == b"\x13":
        v, p = c["pool"][code[1] << 8 | code[2]], 3
    if not isinstance(v, float) or code[p:] != b"\xae" or not -100 < v < 100:
        raise Odd("its lift is worked out, not a fixed number")
    return v


def called(c, code):
    """Names of the fields and methods a piece of code uses (every pair of bytes that points at one: enough to look for a word)"""
    out = set()
    for i in range(len(code) - 2):
        if code[i] in (178, 180, 182, 183, 184, 185):
            k = code[i + 1] << 8 | code[i + 2]
            r = c["pool"][k] if k < len(c["pool"]) else None
            t = c["pool"][r[2]] if isinstance(r, tuple) and r[0] == "two" and r[2] < len(c["pool"]) else None
            if isinstance(t, tuple) and t[0] == "two" and isinstance(c["pool"][t[1]], str):
                out.add(c["pool"][t[1]])
    return out


def numbers(C, name, deep=0):
    """(L, Kp, Kd, "facing" | "axis") of a class, with what it inherits; None = no wing block; Odd = one that cannot be read"""
    if name in BASE:
        return BASE[name]
    c = C.get(name)
    if c is None or deep > 8:
        return None
    base = next((r for r in [numbers(C, n, deep + 1) for n in [c["super"]] + c["interfaces"] if n] if r), None)
    if base is None:
        return None
    if "sable$contributeLiftAndDrag" in c["methods"]:
        raise Odd("it works its lift out by a rule of its own")
    v = list(base)
    for m, i in ASK.items():
        if m in c["methods"]:
            v[i] = round(constant(c, c["methods"][m]), 7)
    w = c["methods"].get("sable$getNormal")
    if w is not None:
        u = called(c, w)
        if "getOpposite" in u and any("FACING" in s for s in u):
            v[3] = "facing"
        elif v[0] == 0 and any("AXIS" in s for s in u):
            v[3] = "axis"
        elif v[0] == 0 and any("FACING" in s for s in u):
            v[3] = "facing"
        else:
            raise Odd("the side it lifts to cannot be read")
    return tuple(v)


def snake(name):
    n = re.sub(r"Block$", "", name.split("/")[-1].split("$")[-1])
    return re.sub(r"(?<=[a-z])(?=[A-Z0-9])|(?<=[A-Z0-9])(?=[A-Z][a-z])", "_", n).lower()


def wings_in(jar):
    """{block name as the class is called: numbers, or a text why not}. Only classes that speak of Sable's lift, or stand on one that does."""
    raw, C, out = {}, {}, {}
    for i in jar.infolist():
        if i.filename.endswith(".class") and i.file_size < 400000 and "module-info" not in i.filename:
            b = jar.read(i)
            if IFACE in b or b"/SailBlock" in b or b"/SymmetricSailBlock" in b or b"sable$getLiftScalar" in b:
                raw[i.filename] = b
    for b in raw.values():
        try:
            c = klass(b)
            C[c["name"]] = c
        except (Odd, struct.error, IndexError, TypeError, KeyError):
            pass
    for n in C:
        try:
            v = numbers(C, n)
        except Odd as e:
            v = str(e)
        if v and (isinstance(v, str) or v[3]):
            out[snake(n)] = v
    return out


def mods_folder(source, places=None):
    """The mods folder of the game the build comes from, else of the game played last"""
    d = os.path.dirname(os.path.abspath(str((source or {}).get("path") or ""))) if (source or {}).get("path") else ""
    L = []
    while d and d != os.path.dirname(d):
        L.append(os.path.join(d, "mods"))
        d = os.path.dirname(d)
    for m in L:
        if os.path.isdir(m) and any(f.endswith(".jar") for f in os.listdir(m)):
            return m
    if places is None:
        from . import app_find
        places = [g["path"] for g in app_find.find_places()]
    return next((m for g in places for m in [os.path.join(str(g), "mods")] if os.path.isdir(m) and any(f.endswith(".jar") for f in os.listdir(m))), None)


def jar_of(folder, ns):
    """The mod file (also one packed into another) that brings the blocks of this name space, or None"""
    want = "assets/%s/" % ns

    def inside(z, deep):
        L = z.infolist()
        if any(i.filename.startswith(want + "blockstates/") for i in L):
            return z
        if deep < 2:
            for i in L:
                if i.filename.endswith(".jar") and i.file_size < 150e6:
                    try:
                        r = inside(zipfile.ZipFile(io.BytesIO(z.read(i))), deep + 1)
                    except (zipfile.BadZipFile, OSError, RuntimeError, NotImplementedError):
                        r = None
                    if r:
                        return r
        return None
    key = ns.replace("_", "")
    for f in sorted(os.listdir(folder), key=lambda f: (key not in re.sub(r"[^a-z0-9]", "", f.lower()), f)):
        if f.endswith(".jar"):
            try:
                r = inside(zipfile.ZipFile(os.path.join(folder, f)), 0)
            except (zipfile.BadZipFile, OSError, RuntimeError, NotImplementedError):
                continue
            if r:
                return r
    return None


def look(cells, spaces, source=None, places=None):
    """cells: {place: (name, props)}; spaces: the mods whose blocks are all known. -> (read, open): the numbers found in the mods folder, and the wing blocks
    without any: [{"block", "count", "places", "why"}]"""
    N = {}
    for p, (n, pr) in cells.items():
        N.setdefault(n, []).append(p)
    ask = {}
    for n in N:
        ns, _, s = n.partition(":")
        if listed(n) is None and ns != "minecraft" and (ns not in spaces or ns in TABLE and WORDS.search(s)):
            ask.setdefault(ns, []).append(n)
    read, left, folder = {}, [], mods_folder(source, places) if ask else None
    have = {n.partition(":")[0] for n in N if listed(n) and listed(n)[0]} - {"create"}      # known mods: does the game this build comes from have another version of them, with other numbers?
    home = mods_folder(source, []) if have else None
    for ns in sorted(have) if home else ():
        try:
            j = jar_of(home, ns)
            W = wings_in(j) if j else {}
        except (zipfile.BadZipFile, OSError, RuntimeError, NotImplementedError):
            W = {}
        for n in N:
            t = listed(n) if n.startswith(ns + ":") else None
            v = W.get(n.partition(":")[2]) or (W.get("symmetric_sail") if ns == "simulated" else None)
            if t and t[0] and isinstance(v, tuple) and max(abs(a - b) for a, b in zip(t[0], v)) > 1e-6:
                read[n] = v
    for ns, L in ask.items():
        try:
            j = jar_of(folder, ns) if folder else None
            W = wings_in(j) if j else None
        except (zipfile.BadZipFile, OSError, RuntimeError, NotImplementedError):
            W = None
        for n in L:
            s = n.partition(":")[2]
            if W is None:      # no file: only the name can tell that it may be a wing
                if WORDS.search(s):
                    left.append((n, "its mod is not in the mods folder"))
                continue
            v = next((W[k] for k in sorted(W, key=len, reverse=True) if s == k or s.endswith("_" + k)), None)      # (white_big_sail: the class is BigSail)
            if v is None and W and WORDS.search(s):      # named otherwise than its class: clear only if all wings of the mod are alike
                k = set(W.values())
                v = k.pop() if len(k) == 1 else "which of the mod's numbers belong to it cannot be told"
            if isinstance(v, tuple):
                read[n] = v
            elif v:
                left.append((n, v))
    return read, [{"block": n, "count": len(N[n]), "places": [list(p) for p in sorted(N[n])[:2000]], "why": w} for n, w in sorted(left, key=lambda t: -len(N[t[0]]))]
