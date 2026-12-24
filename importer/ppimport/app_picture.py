"""The aircraft drawn from its blocks: from above and from its left side, nose to the left. A picture is a small grid of colours."""

DYES = {"white": "#e4e8e9", "light_gray": "#9a9c95", "gray": "#53595c", "black": "#2b2d33", "brown": "#7b5233", "red": "#ab3530", "orange": "#e8812a", "yellow": "#f2c640",
        "lime": "#7cc028", "green": "#5b7a24", "cyan": "#1f9296", "light_blue": "#4bb2d8", "blue": "#3d48a3", "purple": "#7f33ab", "magenta": "#bd4bb3", "pink": "#ec95b2"}
# the first word that is in the block's name decides
STUFF = [("glass", "#a9d3e3"), ("oak", "#a88754"), ("spruce", "#74542f"), ("birch", "#cdb97e"), ("jungle", "#a4775a"), ("acacia", "#ad6137"), ("mangrove", "#77352f"), ("cherry", "#e0b0ac"),
         ("bamboo", "#c4ad50"), ("crimson", "#6c3049"), ("warped", "#2f6e6c"), ("andesite", "#8c8d8b"), ("brass", "#d1a04b"), ("copper", "#c06f50"), ("zinc", "#a4b5a6"), ("gold", "#f3cf4c"), ("iron", "#cfcfcf"),
         ("steel", "#787c84"), ("quartz", "#e8e2d9"), ("lapis", "#28508f"), ("redstone", "#a51b0b"), ("diamond", "#6ce0db"), ("emerald", "#30bd5b"), ("netherite", "#46424a"), ("sandstone", "#d9cb9c"),
         ("sand", "#d9cd9f"), ("brick", "#935946"), ("deepslate", "#525257"), ("blackstone", "#2e282f"), ("stone", "#828282"), ("concrete", "#8d9196"), ("wool", "#e4e8e9"), ("sail", "#e4e2d8"),
         ("envelope", "#e4e2d8"), ("wood", "#a88754"), ("plank", "#a88754"), ("seat", "#ab3530"), ("casing", "#a08a68"), ("shaft", "#93938f"), ("cog", "#9c8560")]
# what the player should find again in the picture: (role, colour, words in the name)
ROLES = [("engine", "#e5383b", ("thruster", "propeller_bearing", "jet_engine", "rocket")), ("flap", "#22a45d", ("flap_bearing",)), ("wheel", "#1b1b1f", ("wheel_mount", "tire", "landing_gear")),
         ("computer", "#f5b700", ("computer_normal", "computer_advanced", "computer_command")), ("router", "#8a4fff", ("peripheral_router", "redstone_router"))]
ROLE_NAMES = {"engine": "Engine", "flap": "Flap bearing", "wheel": "Wheel", "computer": "Computer", "router": "Router"}
AIR = ("air", "cave_air", "void_air", "structure_void")


def block_look(name):
    """(colour, role or None) of a block, by its name"""
    short = str(name).split(":")[-1].split("[")[0].lower()
    for role, col, words in ROLES:
        if any(w in short for w in words):
            return col, role
    for dye in sorted(DYES, key=len, reverse=True):
        if short.startswith(dye + "_") or short.endswith("_" + dye) or "_" + dye + "_" in short:
            if "glass" in short:
                return _mix(DYES[dye], "#a9d3e3", 0.5), None
            return DYES[dye], None
    for word, col in STUFF:
        if word in short:
            return col, None
    return "#9b9fa6", None


def _rgb(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def _hex(c):
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(round(v)))) for v in c)


def _mix(a, b, t):
    return _hex([x + (y - x) * t for x, y in zip(_rgb(a), _rgb(b))])


def all_blocks(model):
    """(x, y, z, name) of every block, also those that hang on bearings"""
    names = [p.get("name", "") if isinstance(p, dict) else str(p) for p in model.get("palette") or []]
    for b in model.get("blocks") or []:
        yield b[0], b[1], b[2], names[b[3]] if 0 <= b[3] < len(names) else ""
    for m in model.get("moving") or []:
        mn = [p.get("name", "") if isinstance(p, dict) else str(p) for p in m.get("palette") or []] or names
        for b in m.get("blocks") or []:
            yield b[0], b[1], b[2], mn[b[3]] if 0 <= b[3] < len(mn) else ""


def bounds(model):
    lo, hi = None, None
    for x, y, z, n in all_blocks(model):
        if n.split(":")[-1] in AIR:
            continue
        if lo is None:
            lo, hi = [x, y, z], [x, y, z]
        else:
            for i, v in enumerate((x, y, z)):
                if v < lo[i]:
                    lo[i] = v
                elif v > hi[i]:
                    hi[i] = v
    return (lo, hi) if lo else None


def size(model):
    b = bounds(model)
    return [int(b[1][i] - b[0][i] + 1) for i in range(3)] if b else None


def frame(lo, hi, forward):
    """How block places become picture places: u from the nose back, v from the right wing to the left one, w down from the top"""
    f = forward if forward in ("east", "west", "north", "south") else "west"
    return {"lo": [int(v) for v in lo], "hi": [int(v) for v in hi], "forward": f, "known": f == forward}


def uvw(fr, x, y, z):
    lo, hi, f = fr["lo"], fr["hi"], fr["forward"]
    w = hi[1] - y
    if f == "west":
        return x - lo[0], z - lo[2], w
    if f == "east":
        return hi[0] - x, hi[2] - z, w
    if f == "north":
        return z - lo[2], hi[0] - x, w
    return hi[2] - z, x - lo[0], w


def picture(model, forward=None, limit=160):
    """{"frame", "step", "legend", "colors", "top": {"w","h","runs"}, "side": ...}; runs = [colour, how many, colour, ...], row by row, 0 = nothing"""
    b = bounds(model)
    if not b:
        return None
    fr = frame(b[0], b[1], forward)
    d = [b[1][i] - b[0][i] + 1 for i in range(3)]
    along, across = (d[0], d[2]) if fr["forward"] in ("east", "west") else (d[2], d[0])
    step = max(1, int(-(-max(along, across, d[1]) // limit)))
    W, H, V = int(-(-along // step)), int(-(-across // step)), int(-(-d[1] // step))
    top, side, looks, roles = {}, {}, {}, set()
    for x, y, z, n in all_blocks(model):
        lk = looks.get(n)
        if lk is None:
            lk = looks[n] = (None, None) if n.split(":")[-1] in AIR else block_look(n)
        if lk[0] is None:
            continue
        u, v, w = uvw(fr, x, y, z)
        u, v, w = int(u // step), int(v // step), int(w // step)
        r = 1 if lk[1] else 0
        roles.add(lk[1])
        # the important parts shine through, otherwise what is nearest to the eye counts
        k, q = (u, v), (r, -w)
        if k not in top or q > top[k][0]:
            top[k] = (q, lk)
        k, q = (u, w), (r, v)
        if k not in side or q > side[k][0]:
            side[k] = (q, lk)
    colors, index = [None], {}

    def grid(cells, w, h, depth):
        runs, last, count = [], None, 0
        for j in range(h):
            for i in range(w):
                c = cells.get((i, j))
                if c is None:
                    n = 0
                else:
                    (_, near), (col, role) = c
                    if not role:      # further away = a little darker, in five steps
                        t = min(max(-near if cells is top else depth - 1 - near, 0) / max(depth, 1), 1)
                        col = _mix(col, "#101418", round(t * 5) / 5 * 0.4)
                    n = index.get(col)
                    if n is None:
                        n = index[col] = len(colors)
                        colors.append(col)
                if n == last:
                    count += 1
                else:
                    if count:
                        runs += [last, count]
                    last, count = n, 1
        return {"w": w, "h": h, "runs": runs + ([last, count] if count else [])}
    t, s = grid(top, W, H, V), grid(side, W, V, H)
    legend = [{"name": ROLE_NAMES[r], "color": c} for r, c, _ in ROLES if r in roles]
    return {"frame": fr, "step": step, "legend": legend, "colors": colors, "top": t, "side": s}


def mark(pic, pos):
    """A block's place in the picture (middle of its cell), or None if it is far outside"""
    if not pic:
        return None
    fr = pic["frame"]
    if any(pos[i] < fr["lo"][i] - 3 or pos[i] > fr["hi"][i] + 3 for i in range(3)):
        return None
    u, v, w = uvw(fr, *pos)
    s = pic["step"]
    return {"u": round(u / s + 0.5 / s, 2), "v": round(v / s + 0.5 / s, 2), "w": round(w / s + 0.5 / s, 2)}


def svg(pic, view, marks=(), css="pic"):
    """One of the two views as SVG text, for the report"""
    g = pic[view]
    W, H = g["w"], g["h"]
    pad = 2
    out = ['<svg class="%s" viewBox="%s %s %s %s" role="img" aria-label="The aircraft %s" shape-rendering="crispEdges">' % (css, -pad, -pad, W + 2 * pad, H + 2 * pad, "from above" if view == "top" else "from the side")]
    paths, at = {}, 0
    for i in range(0, len(g["runs"]), 2):
        c, n = g["runs"][i], g["runs"][i + 1]
        while n > 0:
            x, y = at % W, at // W
            m = min(n, W - x)
            if c:
                paths.setdefault(c, []).append("M%d %dh%dv1h-%dz" % (x, y, m, m))
            at += m
            n -= m
    for c, p in paths.items():
        out.append('<path fill="%s" d="%s"/>' % (pic["colors"][c], "".join(p)))
    r = max(W, H) / 55 + 0.7
    for n, m in marks:
        x, y = m["u"], m["v"] if view == "top" else m["w"]
        out.append('<g shape-rendering="auto"><circle cx="%.2f" cy="%.2f" r="%.2f" fill="#d00000" stroke="#fff" stroke-width="%.2f"/><text x="%.2f" y="%.2f" font-size="%.2f" fill="#fff" text-anchor="middle" font-family="sans-serif" font-weight="700">%s</text></g>'
                   % (x, y, r, r / 6, x, y + r * 0.42, r * 1.25, n))
    return "".join(out) + "</svg>"
