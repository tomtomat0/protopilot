"""Turning one stored build (a sublevel or a schematic) and its entities into blocks, block entities and MOVING parts.

A body = {"palette": [{"name", "props"}], "blocks": [[x,y,z,i]], "be": {(x,y,z): nbt}, "entities": [(id, [x,y,z], nbt)],
          "uuid": text or None, "orientation": (x,y,z,w) or None, "name": text or None}"""
import math

try:
    from .nbtread import plain
except ImportError:
    from nbtread import plain

DIRS = {"down": (0, -1, 0), "up": (0, 1, 0), "north": (0, 0, -1), "south": (0, 0, 1), "west": (-1, 0, 0), "east": (1, 0, 0)}
DIR_NAMES = {v: k for k, v in DIRS.items()}
SWIVEL_PLATE = "swivel_bearing_link_block"


class Palette:
    """Block states of a build, each kept once."""

    def __init__(self):
        self.list, self.at = [], {}

    def add(self, state):
        name = str(state.get("Name") or state.get("name") or "minecraft:air")
        props = state.get("Properties") or state.get("props") or {}
        props = {str(k): str(v) for k, v in sorted(props.items())} if isinstance(props, dict) else {}
        key = (name, tuple(props.items()))
        i = self.at.get(key)
        if i is None:
            i = self.at[key] = len(self.list)
            self.list.append({"name": name, "props": props})
        return i


def short(name):
    return name.split(":", 1)[-1]


def is_bearing(name):
    return short(name).endswith("bearing") or short(name) == "compact_swivel_flap"


def place(v):
    """A block position as NBT writes it (list, or X/Y/Z, or one packed number) -> (x, y, z) or None."""
    if isinstance(v, (list, tuple)) and len(v) == 3:
        return tuple(int(math.floor(x)) for x in v)
    if isinstance(v, dict):
        k = ("X", "Y", "Z") if "X" in v else ("x", "y", "z")
        if all(isinstance(v.get(c), (int, float)) for c in k):
            return tuple(int(math.floor(v[c])) for c in k)
    if isinstance(v, int):
        return _sign(v >> 38, 26), _sign(v, 12), _sign(v >> 12, 26)
    return None


def _sign(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


def key(p):
    return "%d,%d,%d" % tuple(p)


def contraptions(body):
    """The machines on bearings, pistons and so on: entities that carry blocks. -> (moving, warnings, notes)"""
    out, warnings, notes, seen = [], [], [], set()
    cells = {(b[0], b[1], b[2]): b[3] for b in body["blocks"]}
    todo = list(body["entities"])
    while todo:
        kind, pos, e = todo.pop(0)
        for p in e.get("Passengers") or []:
            if isinstance(p, dict) and p.get("id"):
                todo.append((p["id"], pos, p))
        c = e.get("Contraption")
        if not isinstance(c, dict) or not pos:
            continue
        try:
            part = _contraption(kind, pos, e, c, cells, body["palette"])
        except Exception as x:
            warnings.append("A moving part (%s) at %s could not be read (%s). It is missing here." % (kind, _at(pos), x))
            continue
        if not part["blocks"]:
            continue
        a = tuple(part["anchor"])
        if part.pop("held") and a not in cells:
            warnings.append("A moving part of %d blocks at %s was left out: the bearing it belongs to is gone, so it is a leftover."
                            % (len(part["blocks"]), _at(pos)))
            continue
        if part["id"] in seen:
            continue
        seen.add(part["id"])
        if any(m["anchor"] == part["anchor"] and m["origin"] == part["origin"] for m in out):
            warnings.append("Two moving parts hang on the same bearing at %s; only the first one was used." % _at(a))
            continue
        out.append(part)
    return out, warnings, notes


def _at(p):
    return "(%s)" % ", ".join("%d" % math.floor(v) for v in p)


def _contraption(kind, pos, e, c, cells, palette):
    # An entity that turns around a bearing stands on the lower corner of its first block; one that rides on a cart stands
    # in the middle of the block's floor.
    ride = "InitialOrientation" in e
    org = tuple(int(math.floor(v - (0.5 if ride and i != 1 else 0) + 0.5)) for i, v in enumerate(pos))
    rel = place(e["ControllerRelative"]) if "ControllerRelative" in e else None
    held = rel is not None
    anchor = tuple(int(math.floor(pos[i] + 1e-3)) + rel[i] for i in range(3)) if held else org
    bl = c.get("Blocks") or {}
    pal, blocks, be = Palette(), [], {}
    if isinstance(bl, dict):
        states, items = bl.get("Palette") or [], bl.get("BlockList") or []
    else:
        states, items = [], bl
    index = [pal.add(s) for s in states]
    for b in items:
        p = place(b.get("Pos"))
        s = b.get("State")
        if p is None or s is None:
            continue
        i = pal.add(s) if isinstance(s, dict) else index[s]
        q = [org[0] + p[0], org[1] + p[1], org[2] + p[2]]
        blocks.append(q + [i])
        d = b.get("Data") or b.get("NBT") or b.get("UpdateTag")
        if d:
            be[key(q)] = plain(d)
    st = palette[cells[anchor]] if anchor in cells else None
    ax = str(e.get("Axis") or e.get("GantryAxis") or "").lower()
    if ax in DIRS:
        ax = "xyz"[[abs(v) for v in DIRS[ax]].index(1)]
    ang = e.get("Angle")
    from_uuid = e.get("UUID")
    out = {"id": "-".join("%08x" % (v & 0xFFFFFFFF) for v in from_uuid) if isinstance(from_uuid, list) else "%s@%s" % (kind, key(org)),
           "type": kind, "anchor": list(anchor), "pos": [float(v) for v in pos], "axis": ax if ax in ("x", "y", "z") else None,
           "angle": float(ang) if isinstance(ang, (int, float)) and math.isfinite(ang) else None,
           "palette": pal.list, "blocks": blocks, "be": be,
           "origin": list(org), "bearing": st["name"] if st else None, "facing": st["props"].get("facing") if st else None,
           "contraption": str(c.get("Type") or "") or None, "held": held}
    return out


# ---- parts that are sublevels of their own, on a swivel bearing (Simulated) ----

def _mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def _inv(a):
    return -a[0], -a[1], -a[2], a[3]


def _turn(q, v):
    x, y, z, _ = _mul(_mul(q, (v[0], v[1], v[2], 0.0)), _inv(q))
    return x, y, z


def _face(d):
    """Minecraft's Direction.getRotation(): turns "up" into the direction."""
    s = math.sqrt(0.5)
    x90 = (s, 0.0, 0.0, s)
    z = {"south": (0.0, 0.0, 0.0, 1.0), "north": (0.0, 0.0, 1.0, 0.0), "west": (0.0, 0.0, s, s), "east": (0.0, 0.0, -s, s)}
    if d == "down":
        return 1.0, 0.0, 0.0, 0.0
    return _mul(x90, z[d]) if d in z else (0.0, 0.0, 0.0, 1.0)


def _matrix(q):
    cols = [_turn(q, v) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]
    return tuple(tuple(int(round(cols[c][r])) for c in range(3)) for r in range(3))


ONE = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


def _app(m, v):
    return tuple(m[r][0] * v[0] + m[r][1] * v[1] + m[r][2] * v[2] for r in range(3))


def _mm(a, b):
    return tuple(tuple(sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3)) for r in range(3))


def _tr(m):
    return tuple(zip(*m))


def swivels(bodies):
    """Which body hangs on which: [(parent number, child number, bearing position, plate position, facing, angle, m)]
    m turns the child's axes into the parent's at angle 0. bodies need "uuid"."""
    ids = {b["uuid"]: i for i, b in enumerate(bodies) if b.get("uuid")}
    out = []
    for i, a in enumerate(bodies):
        for p, d in a["be"].items():
            j = ids.get(uuid_text(d.get("SubLevelID"))) if isinstance(d, dict) and "SwivelPlate" in d else None
            q = place(d.get("SwivelPlate")) if j is not None else None
            if j is None or j == i or q is None:
                continue
            fa, fb = _facing(a, p), _facing(bodies[j], q)
            if not fa or not fb:
                continue
            qa, qb, ang = _face(fa), _face(fb), None
            oa, ob = a.get("orientation"), bodies[j].get("orientation")
            if oa and ob:
                loc = _mul(_inv(_mul(oa, qa)), _mul(ob, qb))
                ang = math.degrees(2 * math.atan2(loc[1], loc[3]))
                ang = (ang + 180) % 360 - 180
            elif isinstance(d.get("TargetAngle"), float):
                ang = d["TargetAngle"]
            out.append((i, j, p, q, fa, ang, _matrix(_mul(qa, _inv(qb)))))
    return out


def _cells(body):
    if "cells" not in body:
        body["cells"] = {(b[0], b[1], b[2]): b[3] for b in body["blocks"]}
    return body["cells"]


def _facing(body, p):
    i = _cells(body).get(tuple(p))
    f = body["palette"][i]["props"].get("facing") if i is not None else None
    return f if f in DIRS else None


def uuid_text(v):
    if isinstance(v, (list, tuple)) and len(v) == 4 and all(isinstance(x, int) for x in v):
        h = "".join("%08x" % (x & 0xFFFFFFFF) for x in v)
        return "-".join((h[:8], h[8:12], h[12:16], h[16:20], h[20:]))
    return None


def _turn_props(props, m):
    """Turn the facing, axis and side entries of a block with the axes m."""
    out = dict(props)
    for k, v in props.items():
        if v in DIRS and k.endswith("facing"):
            out[k] = DIR_NAMES[_app(m, DIRS[v])]
        elif k == "axis" and v in ("x", "y", "z"):
            u = _app(m, [int(c == v) for c in "xyz"])
            out[k] = "xyz"[[abs(c) for c in u].index(1)]
        elif k in DIRS:
            out[DIR_NAMES[_app(m, DIRS[k])]] = v
    return out


def attach(bodies, main, links):
    """Every body that hangs on bodies[main] (directly or through others) as moving parts in main's frame at angle 0.
    -> (moving, numbers of the bodies used, warnings, notes)"""
    place_of = {main: (ONE, (0, 0, 0))}          # position in main = m * p + t
    moving, warnings, notes, todo = [], [], [], [main]
    turned = False
    while todo:
        i = todo.pop(0)
        mi, ti = place_of[i]
        for a, b, p, q, face, ang, m in links:
            if a == i and b not in place_of:                     # b is the turning side
                j, here, there, r, sign = b, p, q, m, 1
            elif b == i and a not in place_of:                   # seen from the plate: the bearing's side turns the other way
                j, here, there, r, sign = a, q, p, _tr(m), -1
            else:
                continue
            mj = _mm(mi, r)
            h = _app(mi, here)
            anchor = tuple(h[k] + ti[k] for k in range(3))
            w = _app(mj, there)
            tj = tuple(anchor[k] - w[k] for k in range(3))
            place_of[j] = (mj, tj)
            todo.append(j)
            body = bodies[j]
            f = _app(mi, DIRS[face] if a == i else _app(_tr(m), DIRS[face]))
            n = [abs(v) for v in f].index(1)
            if ang is not None:
                ang = sign * ang * (1 if f[n] > 0 else -1)       # around the positive direction of the axis
            turned = turned or mj != ONE

            def move(v, mj=mj, tj=tj):
                u = _app(mj, v)
                return [u[k] + tj[k] for k in range(3)]
            moving.append({
                "id": body.get("uuid") or "sublevel %d" % j, "type": "sable:sublevel", "anchor": list(anchor), "pos": [float(v) for v in anchor],
                "axis": "xyz"[n], "angle": ang, "palette": [{"name": s["name"], "props": _turn_props(s["props"], mj) if mj != ONE else s["props"]} for s in body["palette"]],
                "blocks": [move(v[:3]) + [v[3]] for v in body["blocks"]], "be": {key(move(k)): plain(v) for k, v in body["be"].items()},
                "origin": list(anchor), "bearing": bodies[a]["palette"][_cells(bodies[a])[tuple(p)]]["name"], "facing": DIR_NAMES[f],
                "contraption": "sublevel"})
            sub, w, _ = contraptions(body)
            warnings += w
            for s in sub:                                        # parts that turn on the turning part
                s.update(anchor=move(s["anchor"]), origin=move(s["origin"]), blocks=[move(v[:3]) + [v[3]] for v in s["blocks"]],
                         be={key(move([int(c) for c in k.split(",")])): v for k, v in s["be"].items()}, pos=[float(v) for v in move(s["pos"])])
                if mj != ONE:
                    s["palette"] = [{"name": x["name"], "props": _turn_props(x["props"], mj)} for x in s["palette"]]
                    if s["axis"]:
                        u = _app(mj, [int(c == s["axis"]) for c in "xyz"])
                        k = [abs(c) for c in u].index(1)
                        s["axis"] = "xyz"[k]
                        s["angle"] = s["angle"] * u[k] if s["angle"] is not None else None
                    if s["facing"] in DIRS:
                        s["facing"] = DIR_NAMES[_app(mj, DIRS[s["facing"]])]
                s["on"] = moving[-1]["id"] if "on" not in s else s["on"]
                moving.append(s)
    if len(place_of) > 1:
        notes.append("%d part(s) on swivel bearings are sublevels of their own in the game; they are given as moving parts, put back to angle 0." % (len(place_of) - 1))
    if turned:
        notes.append("At least one of them had to be turned by a quarter or half turn to fit; the direction of its blocks was turned along where that is stored in the usual way.")
    return moving, set(place_of), warnings, notes
