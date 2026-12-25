"""What is missing for the autopilot and where it can go: the names of the blocks as the game writes them, a free place for each, and the mods this game does not have."""
import re
import zipfile
from pathlib import Path

from ppimport.analyze_geo import DIR, short

from . import scene

BLOCKS = {"computer": ("Advanced Computer", "CC: Tweaked"), "peripheral": ("Peripheral Router", "CC: Relative Routing"), "redstone": ("Redstone Router", "CC: Relative Routing")}
NO_FLOOR = re.compile(r"sail|wheel|propeller|rotor|bearing|thruster|burner|seat|door|ladder|rail|button|lever|pane|bars|flap|envelope|computer|router|monitor|modem|cable|carpet|typewriter|glass|levitite|tank|exhaust")
SIT, HANDS = re.compile(r"(^|_)seat$"), re.compile(r"linked_typewriter|throttle_lever|steering_wheel|joystick")
OPEN = 40      # blocks: a computer farther from the pilot than this helps nobody


def words(n):
    return "%d block%s" % (n, "" if n == 1 else "s")


def beside(p, q, F):
    """Where the block p is, seen from the block q: "2 blocks behind and 1 block left of" """
    d = [p[i] - q[i] for i in range(3)]
    L = [(d[0] * F[0] + d[2] * F[2], "ahead", "behind"), (-d[0] * F[2] + d[2] * F[0], "right", "left"), (d[1], "above", "below")]
    say = ["%s %s" % (words(abs(int(n))), a if n > 0 else b) for n, a, b in L if n]
    t = " and ".join([", ".join(say[:-1]), say[-1]] if len(say) > 1 else say)
    return t + (" of" if re.search(r"(ahead|right|left)$", t) else "")


def swept(p, parts):
    """Is this block where a propeller turns, or in the hot jet behind an engine?"""
    m = [c + 0.5 for c in p]
    for e in parts:
        if e["role"] != "engine" or not e.get("dir"):
            continue
        d = [m[i] - e["at"][i] for i in range(3)]
        along = sum(d[i] * e["dir"][i] for i in range(3))
        off = sum(v * v for v in d) - along * along
        r = (e.get("radius") or 0.5) + 1.0
        if off < r * r and (abs(along) < 2.5 if e.get("radius") else -9 < along < 1):
            return True
    return False


def computer(C, A, parts, sides):
    """A free block with a floor below it, near the pilot and with free sides for the routers -> (x, y, z), what it is near, or None"""
    F = DIR.get(A.get("forward"), (0, 0, -1))
    seats, hands = [p for p, c in C.items() if SIT.search(short(c[0]))], [p for p, c in C.items() if HANDS.search(short(c[0]))]
    com = tuple(int(v // 1) for v in A.get("com") or [sum(p[i] for p in C) / len(C) for i in range(3)])
    # the pilot's seat is the one in front, or the one at the controls
    pilot = min(seats, key=lambda s: (min([sum(abs(s[i] - h[i]) for i in range(3)) for h in hands] or [0]) > 6, -(s[0] * F[0] + s[2] * F[2]))) if seats else hands[0] if hands else None
    near, name = pilot or com, "the seat" if seats else "the controls" if hands else "the centre of mass"
    best = None
    for q, (n, _, w) in C.items():
        p = (q[0], q[1] + 1, q[2])
        far = sum(abs(p[i] - near[i]) for i in range(3))
        if w != -1 or p in C or NO_FLOOR.search(short(n)) or far > OPEN and pilot:
            continue
        if any((s[0], s[1] + k, s[2]) == p for s in seats for k in (1, 2)) or swept(p, parts):      # (the pilot needs that room)
            continue
        free = sum((p[0] + d[0], p[1] + d[1], p[2] + d[2]) not in C for d in DIR.values())
        roof = any((p[0], p[1] + k, p[2]) in C for k in range(1, 6))
        s = far + (0 if roof else 4) + (0 if free > sides else 12) + 0.3 * abs((p[0] - com[0]) * F[2] - (p[2] - com[2]) * F[0]) + (3 if far < 2 else 0)
        if best is None or (s, p) < best[:2]:
            best = (s, p)
    return (best[1], near, name) if best else None


def routers(C, at, facing, want):
    """Free sides of the computer, never its front (the screen) -> {what: place}"""
    f = DIR.get(facing, (0, 0, 0))
    order = [(f[2], 0, -f[0]), (-f[2], 0, f[0]), (-f[0], 0, -f[2]), (0, -1, 0), (0, 1, 0)] if any(f) else [d for d in DIR.values()]
    free = [q for d in order for q in [tuple(at[i] + d[i] for i in range(3))] if q not in C]
    return dict(zip(want, free))


def missing(model, A, kind, parts):
    """[{"key", "name", "mod", "at": lowest corner of a free block or None, "where": words}] : what the autopilot lacks"""
    c, plane, out = A.get("computer"), kind == "plane", []
    have = {r["kind"] for r in A.get("routers") or [] if r.get("used")}
    want = [k for k in ("peripheral", "redstone") if plane and k not in have]
    if c and not want:
        return []
    C, F = scene.cells(model), DIR.get(A.get("forward"), (0, 0, -1))

    def put(key, at, where):
        out.append({"key": key, "name": BLOCKS[key][0], "mod": BLOCKS[key][1], "at": list(at) if at else None, "where": where})
    if c:
        at, face = tuple(c["pos"]), c.get("facing")
    else:
        hit = computer(C, A, parts, len(want) + 1)
        at, face = hit[0] if hit else None, None
        put("computer", at, "%s %s" % (beside(at, hit[1], F), hit[2]) if hit and at != tuple(hit[1]) else "")
        face = next((n for n, d in DIR.items() if d == tuple(-v for v in F)), None)      # its screen looks at the pilot, who looks ahead
    spots = routers(C, at, face, want) if at else {}
    for k in want:
        q = spots.get(k)
        put(k, q, "%s the computer" % beside(q, at, F) if q else "")
    return out


def tell(cards, M):
    """The cards for the computer and the routers say the block names and the free places"""
    by = {m["key"]: m for m in M}
    a = lambda m: "%s %s (mod %s)" % ("an" if m["name"][0] in "AEIOU" else "a", m["name"], m["mod"])
    for c in cards:
        if c["key"] == "computer" and "computer" in by:
            m = by["computer"]
            c["fix"] = "Put %s into the aircraft and glue it on%s." % (a(m), ". A free place is marked in the picture, %s" % m["where"] if m["where"] else "")
        L = [by[k] for k in ("peripheral", "redstone") if k in by]
        if c["key"] == "routers" and L:
            two = len(L) == 2
            c["fix"] = "Put %s next to the computer. %s must touch it (or be joined to it by wired modem) and face the same way%s.%s" % (" and ".join(a(m) for m in L), "Both" if two else "It", "" if two else " as the other router",
                                                                                                    " Free places are marked in the picture." if all(m["at"] for m in L) else " The computer has no free side for that: take a block away beside it.")
    return cards


# ------------------------------------------------------------------------------------------------ the mods of this game
MODS = {"computercraft": ("CC: Tweaked", r"cc[-_ ]?tweaked|computercraft", "It brings the computer."), "cc_sable": ("CC: Sable", r"cc[-_ ]?sable", "From it the computer knows height, position and attitude."),
        "ccrelativerouting": ("CC: Relative Routing", r"relative[-_ ]?routing", "Through it the computer reaches engines and flaps.")}


def game_of(path):
    """The folder of the game that a world or a schematic belongs to, or None"""
    p = Path(str(path or "/"))
    for q in list(p.parents)[:4]:
        if (q / "mods").is_dir() and ((q / "saves").is_dir() or (q / "schematics").is_dir()):
            return q
    return None


def no_mods(path, plane=True):
    """[(name, what it is for)] of the mods the autopilot needs and this game does not have. Nobody knows: []"""
    g = game_of(path)
    try:
        jars = [p for p in (g / "mods").iterdir() if p.name.lower().endswith(".jar")] if g else []
    except OSError:
        return []
    want = {k: v for k, v in MODS.items() if (plane or k != "ccrelativerouting") and not any(re.search(v[1], p.name.lower()) for p in jars)}
    if not jars or not want:
        return []
    for p in jars:      # a file that was given another name
        try:
            with zipfile.ZipFile(p) as z:
                t = "".join(z.read(n).decode("utf-8", "replace") for n in z.namelist() if n in ("META-INF/neoforge.mods.toml", "META-INF/mods.toml"))
        except (OSError, zipfile.BadZipFile):
            continue
        for i in re.findall(r"^\s*\[\[mods\]\].*?^\s*modId\s*=\s*[\"']([\w-]+)", t, re.S | re.M):
            want.pop(i, None)
        if not want:
            break
    return [(v[0], v[2]) for v in want.values()]
