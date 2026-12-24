"""The aircraft for the 3D view: every block that can be seen, as numbers the page draws. Colours and shapes come from the game's own models (data/looks.json.gz)."""
import base64
import functools
import gzip
import json
import struct

from ppimport import app_picture as pic

from . import HERE

SEE_THROUGH = ("glass", "ice", "slime_block", "honey_block")
FULL = [0, 0, 0, 16, 16, 16]


@functools.lru_cache(1)
def table():
    try:
        return json.loads(gzip.decompress((HERE / "data" / "looks.json.gz").read_bytes()))
    except OSError:
        return {}


def look(name, props=None):
    """-> (colour "#rrggbb", box in sixteenths of a block)"""
    v = table().get(name)
    short = name.split(":")[-1]
    if v is None:
        return pic.block_look(name)[0], FULL
    c, S = (v, None) if isinstance(v, int) else v
    col = "#%06x" % c
    if "sail" in short or "envelope" in short:      # their frame is brown, the eye sees the cloth
        dye = next((d for d in sorted(pic.DYES, key=len, reverse=True) if short.startswith(d + "_")), None)
        if dye:
            col = pic._mix(pic.DYES[dye], col, 0.15)
    box = FULL
    for cond, b in S or []:
        if all(str((props or {}).get(k)) == q for k, q in cond.items()):
            box = b
            break
    return col, box


def cells(model):
    """{(x,y,z): (name, props, which: -1 fixed or the number of the moving part)}"""
    out = {}
    for w, m in [(-1, model)] + list(enumerate(model.get("moving") or [])):
        P = [(str(p.get("name")), p.get("props") or {}) for p in m.get("palette") or model.get("palette") or []]
        for b in m.get("blocks") or []:
            if 0 <= b[3] < len(P) and P[b[3]][0].split(":")[-1] not in pic.AIR:
                out.setdefault((int(b[0]), int(b[1]), int(b[2])), (*P[b[3]], w))
    return out


# for a picture from one side only (web/iso.js looks along the diagonal): which way that diagonal goes for each direction of the nose
EYE = {"west": (1, 1, 1), "north": (-1, 1, 1), "east": (-1, 1, -1), "south": (1, 1, -1)}


def build(model, limit=60000, nose=None):
    """{"lo": lowest corner, "size", "looks": [[colour, box, name]], "cells": base64 of int16 x,y,z,look (from the lowest corner), "n", "left": blocks not drawn}
    nose: only for a still picture seen from the front
    Blocks with six full neighbours cannot be seen and are left out."""
    C = cells(model)
    if not C:
        return None
    lo = [min(p[i] for p in C) for i in range(3)]
    hi = [max(p[i] for p in C) for i in range(3)]
    looks, index, solid, of, known = [], {}, set(), {}, {}
    for p, (n, pr, w) in C.items():
        i = known.get((n, id(pr)))      # (the blocks of one kind share their properties, and C keeps these alive)
        if i is None:
            k = (n, json.dumps(pr, sort_keys=True))
            if k not in index:
                col, box = look(n, pr)
                index[k] = len(looks), box == FULL and not any(s in n for s in SEE_THROUGH)
                looks.append([col, box, n])
            i = known[(n, id(pr))] = index[k]
        of[p] = i[0]
        if i[1]:
            solid.add(p)
    seen = [(x, y, z) for x, y, z in C if not ((x + 1, y, z) in solid and (x - 1, y, z) in solid and (x, y + 1, z) in solid and (x, y - 1, z) in solid and (x, y, z + 1) in solid and (x, y, z - 1) in solid)]
    seen.sort()
    if nose is not None and len(seen) > limit:      # a small picture of something big: only what stands in front
        e, front = EYE.get(nose, EYE["west"]), {}
        for p in seen:
            d = p[0] * e[0] + p[1] + p[2] * e[2]
            front.setdefault((p[0] * e[0] - p[1], p[2] * e[2] - p[1]), []).append((d, p))
        seen = sorted(p for L in front.values() for _, p in sorted(L)[-2:])
    step = 1
    while len(seen) / step > limit:      # a giant: every second, third ... block only
        step += 1
    keep = seen[::step]
    flat = [v for p in keep for v in (p[0] - lo[0], p[1] - lo[1], p[2] - lo[2], of[p])]
    same, merged, to = {}, [], []      # looks that are the same thing in the picture
    for c, b, n in looks:
        k = (c, tuple(b), n)
        if k not in same:
            same[k] = len(merged)
            merged.append([c, b, n])
        to.append(same[k])
    flat[3::4] = [to[v] for v in flat[3::4]]
    return {"lo": lo, "size": [hi[i] - lo[i] + 1 for i in range(3)], "looks": merged, "cells": base64.b64encode(struct.pack("<%dh" % len(flat), *flat)).decode(),
            "n": len(keep), "blocks": len(C), "left": len(seen) - len(keep)}
