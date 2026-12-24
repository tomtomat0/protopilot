"""Directions, places and the aircraft as cells: what the other analyze_* modules share."""
import functools
from collections import deque

from .analyze_blockdata import Table

DIR = {"north": (0, 0, -1), "south": (0, 0, 1), "west": (-1, 0, 0), "east": (1, 0, 0), "up": (0, 1, 0), "down": (0, -1, 0)}
NAME = {v: k for k, v in DIR.items()}
OPP = {"north": "south", "south": "north", "west": "east", "east": "west", "up": "down", "down": "up"}
CW = {"north": "east", "east": "south", "south": "west", "west": "north"}      # seen from above
CCW = {v: k for k, v in CW.items()}
AIR = ("minecraft:air", "minecraft:cave_air", "minecraft:void_air")
G = 11.0      # Sable: gravity of every dimension that does not say otherwise


def add(p, d, n=1):
    return (p[0] + d[0] * n, p[1] + d[1] * n, p[2] + d[2] * n)


@functools.lru_cache(maxsize=20000)
def short(name):
    return name.split(":")[-1]


def at(p):
    return "%d %d %d" % (p[0], p[1], p[2])


# ---- CC: Relative Routing: places and sides as a router sees them (its front is "north") ----
def to_world(rel, facing):
    x, y, z = rel
    return {"east": (-z, y, x), "south": (-x, y, -z), "west": (z, y, -x)}.get(facing, (x, y, z))


def to_rel(d, facing):
    x, y, z = d
    return {"east": (z, y, -x), "south": (-x, y, -z), "west": (-z, y, x)}.get(facing, (x, y, z))


def word(side, facing):
    """A side of the world -> the word the router uses for it"""
    return NAME[to_rel(DIR[side], facing)]


def right_of(f):
    return (-f[2], 0, f[0])


# ---- blocks with lift or air drag: (lift, drag across the face, drag any way), Sable BlockSubLevelLiftProvider and the blocks' own values ----
KD = 0.068882026


def lift_kind(name, props):
    """(L, Kp, Kd, direction of the face) or None. The lift pushes towards the face; "across" acts on the speed through the face."""
    ns, _, n = name.partition(":")
    if ns == "create_high_seas":
        if n == "rudder" or n.endswith("_rudder"):
            v, d = (0.0, 1.75, KD), props.get("facing")
        else:
            return None
    elif "symmetric_sail" in n:
        v, d = (0.0, 1.75, KD), {"x": "east", "y": "up", "z": "south"}.get(str(props.get("axis")), props.get("facing"))
    elif ns == "createpropulsion" and "wing" in n.split("_"):
        v, d = ({"copycat_wing_8": 0.7125, "copycat_wing_12": 0.95}.get(n, 0.475), 0.75, KD), props.get("facing")
    elif ns == "create" and (n == "sail_frame" or n.endswith("_sail")) or ns == "aeroengineering" and "copycat_sail" in n:
        v, d = (0.475, 0.75, KD), props.get("facing")
    else:
        return None
    return v + (d,) if d in DIR else None


class Body:
    """All blocks of a model. cells: fixed blocks {(x,y,z): (name, props)}; flaps: what already hangs on bearings as a moving part."""

    def __init__(self, model):
        def cells(q):
            pal = [(str(p.get("name")), p.get("props") or {}) for p in q.get("palette") or []]
            out = {}
            for b in q.get("blocks") or []:
                if 0 <= b[3] < len(pal) and pal[b[3]][0] not in AIR:
                    out[int(b[0]), int(b[1]), int(b[2])] = pal[b[3]]
            return out

        def ents(q):
            out = {}
            for k, v in (q.get("be") or {}).items():
                try:
                    out[tuple(int(float(c)) for c in k.split(","))] = v if isinstance(v, dict) else {}
                except ValueError:
                    pass
            return out
        self.table = Table()
        self.cells, self.be = cells(model), ents(model)
        self.moving = []
        for m in model.get("moving") or []:
            a = m.get("anchor")
            self.moving.append({"anchor": tuple(int(c) for c in a) if a else None, "cells": cells(m), "be": ents(m), "axis": m.get("axis"),
                                "angle": m.get("angle") or 0.0, "type": str(m.get("type")), "facing": m.get("facing"), "bearing": m.get("bearing")})
        self.glue = [tuple(float(c) for c in g) for g in model.get("glue") or []]
        self.all = dict(self.cells)
        for m in self.moving:
            for p, c in m["cells"].items():
                self.all.setdefault(p, c)
        self.unknown = {}

    def weigh(self):
        """-> mass, centre, {x, y, z: moment of inertia about the axis}, share of the mass whose blocks are really known"""
        M, sx, sy, sz, W, sure = 0.0, 0.0, 0.0, 0.0, [], 0.0
        for src in [self.cells] + [m["cells"] for m in self.moving]:
            for p, (n, pr) in src.items():
                r = self.table.find(n, pr)
                m = r["mass"]
                if r["sure"] <= 0.5:
                    self.unknown[n] = self.unknown.get(n, 0) + 1
                if m:
                    W.append((p[0] + 0.5, p[1] + 0.5, p[2] + 0.5, m))
                    M += m
                    sure += m * r["sure"]
                    sx, sy, sz = sx + m * W[-1][0], sy + m * W[-1][1], sz + m * W[-1][2]
        if not M:
            return 0.0, (0.5, 0.5, 0.5), {"x": 1.0, "y": 1.0, "z": 1.0}, 0.0
        c = (sx / M, sy / M, sz / M)
        xx = yy = zz = 0.0
        for x, y, z, m in W:
            a, b, d = (x - c[0]) ** 2 + 1 / 12, (y - c[1]) ** 2 + 1 / 12, (z - c[2]) ** 2 + 1 / 12
            xx, yy, zz = xx + m * (b + d), yy + m * (a + d), zz + m * (a + b)
        return M, c, {"x": xx, "y": yy, "z": zz}, sure / M

    # ---- what a bearing would pick up (Create: Contraption.moveBlock, BlockMovementChecksImpl) ----
    def _towards(self, p, d):
        """Does the block at p hang on its neighbour in the direction d (a name)?"""
        n, pr = self.cells[p]
        s = short(n)
        f = pr.get("facing")
        if "symmetric_sail" in s or s.endswith("_sail") or s == "sail_frame":
            o = self.cells.get(add(p, DIR[d]), ("", {}))[0]
            os_ = short(o)
            mine, his = "symmetric_sail" in s, "symmetric_sail" in os_
            if (os_.endswith("_sail") or os_ == "sail_frame") and mine != his:
                return False
            ax = pr.get("axis") if mine else {"x": "x", "y": "y", "z": "z"}.get("xyz"[[abs(c) for c in DIR.get(f, (0, 1, 0))].index(1)])
            return "xyz"[[abs(c) for c in DIR[d]].index(1)] != ax
        if "face" in pr and f in DIR:
            return d == {"floor": "down", "ceiling": "up"}.get(pr["face"], OPP[f])
        if s in ("ladder", "redstone_wall_torch", "wall_torch", "soul_wall_torch", "nozzle", "hand_crank", "redstone_link") or s.endswith("_wall_sign"):
            return f in OPP and d == OPP[f]
        if s in ("redstone_wire", "repeater", "comparator", "flower_pot", "torch", "redstone_torch", "soul_torch", "rail") or s.endswith(("_carpet", "_pressure_plate", "_rail", "_sign", "_door")):
            return d == "down"
        if "hanging" in pr:
            return d == ("up" if pr["hanging"] == "true" else "down")
        if s in ("fluid_tank", "creative_fluid_tank", "item_vault"):
            return self.cells.get(add(p, DIR[d]), ("",))[0] == n
        return False

    def _glued(self, a, b):
        for g in self.glue:
            if all(g[i] < min(a[i], b[i]) + 0.5 and max(a[i], b[i]) + 0.5 < g[i + 3] for i in range(3)):
                return True
        return False

    def pick_up(self, bearing, facing, limit=20000):
        """The blocks that would turn with a bearing that is not assembled yet"""
        start = add(bearing, DIR[facing])
        if start not in self.cells:
            return {}
        seen, todo, out = {start}, deque([start]), {}

        def go(q):
            if q not in seen and q != bearing and q in self.cells:
                seen.add(q)
                todo.append(q)
        while todo and len(out) < limit:
            p = todo.popleft()
            n, pr = self.cells[p]
            s = short(n)
            if self.table.find(n, pr)["mass"] == 0 and s in ("short_grass", "tall_grass", "water", "lava", "light"):
                continue
            out[p] = (n, pr)
            if s in ("mechanical_bearing", "windmill_bearing", "clockwork_bearing") and pr.get("facing") in DIR:
                go(add(p, DIR[pr["facing"]]))
            if s == "linear_chassis" or s == "secondary_linear_chassis":
                d = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}.get(pr.get("axis"), (0, 1, 0))
                n_ = int(self.be.get(p, {}).get("ScrollValue") or 16)
                for key, sg in (("sticky_top", 1), ("sticky_bottom", -1)):
                    if pr.get(key) == "true":
                        for i in range(1, n_ + 1):
                            q = add(p, d, sg * i)
                            if q not in self.cells:
                                break
                            go(q)
                for v in DIR.values():
                    q = add(p, v)
                    if self.cells.get(q, ("",))[0] == n and self.cells[q][1].get("axis") == pr.get("axis"):
                        go(q)
            for dn, d in DIR.items():
                q = add(p, d)
                if q in seen or q not in self.cells:
                    continue
                o = short(self.cells[q][0])
                sticky = ("slime_block", "honey_block")
                if self._towards(q, OPP[dn]) or self._glued(p, q) or (s in sticky or o in sticky) and {s, o} != set(sticky):
                    go(q)
        return out
