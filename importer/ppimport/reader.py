"""Protopilot Import, part A: finding and reading aircraft in world saves and Create schematics. Only ever READS.

list_sources(path) -> [source]   path: a world, a game folder, a schematics folder, one .nbt or .slvls file, or a zip of one of those
load(source)       -> model      see importer/CONTRACT.md; raises ReadError with a text for the player

Beyond the contract a source also has: "index" (place in the storage file), "world", "saved" (time of the file) and, for something
that could not be read, "error". A moving part also has: "origin" (place of its block 0,0,0), "bearing" (block name of the anchor),
"facing" (its direction) and "contraption" (kind); "on" = id of the moving part it sits on, if it does. A part that is a sublevel of its own
(on a swivel bearing) has the type "sable:sublevel". "blocks" is the position at angle 0; the game shows the part turned by "angle" degrees
around the positive direction of "axis" (right-handed), through the middle of the block "origin"."""
import os
import time
from collections import Counter

try:
    from . import nbtread as nbt, reader_files as fs, reader_parts as parts, reader_schematic as schem, reader_world as world
except ImportError:                  # run from inside the folder
    import nbtread as nbt
    import reader_files as fs
    import reader_parts as parts
    import reader_schematic as schem
    import reader_world as world

ReadError = fs.ReadError
MAX_SCHEMATICS = 3000
MAX_FOLDERS = 1000              # somebody may point at a whole disk


# ---- what is it? ----

# (word for one, word for several, test on the block name without its mod)
_KINDS = [
    ("thruster", "thrusters", lambda n: "thruster" in n and "mount" not in n),
    ("jet engine block", "jet engine blocks", lambda n: n in _JET),
    ("propeller", "propellers", lambda n: n.endswith("propeller")),
    ("propeller bearing", "propeller bearings", lambda n: "propeller_bearing" in n),
    ("bearing", "bearings", lambda n: n.endswith("bearing") or n == "compact_swivel_flap"),
    ("wheel", "wheels", lambda n: n.endswith("wheel_mount")),
    ("hot air burner", "hot air burners", lambda n: n in ("adjustable_burner", "hot_air_burner")),
    ("steam vent", "steam vents", lambda n: n == "steam_vent"),
    ("envelope block", "envelope blocks", lambda n: "envelope" in n),
    ("levitation block", "levitation blocks", lambda n: "levitite" in n),
    ("wing or sail block", "wing or sail blocks", lambda n: n.endswith("_sail") or n == "sail_frame" or "wing" in n.split("_")),
    ("shaft engine", "shaft engines", lambda n: n.endswith(("steam_engine", "diesel_engine", "portable_engine"))),
    ("computer", "computers", lambda n: n.startswith("computer_") or n in ("turtle_normal", "turtle_advanced")),
    ("seat", "seats", lambda n: n.endswith("_seat") or n == "seat"),
    ("track block", "track blocks", lambda n: n.startswith("track") or n.endswith("_track")),
]
_JET = {"engine_" + n for n in ("fan", "compressor", "combustor", "turbine", "afterburner", "exhaust_cone", "exhaust_nozzle", "casing", "gearbox", "encased_fluid_pipe")}


def hint(names, joined=0):
    """Block names with their numbers -> plain words, for example "2 thrusters, 3 wheels, computer".
    joined: thruster blocks that only make another thruster bigger (3 x 3 blocks are one thruster)."""
    out = []
    found = Counter()
    for name, n in names.items():
        s = parts.short(name)
        for i, k in enumerate(_KINDS):
            if k[2](s):
                found[i] += n
                break
    if found[0]:
        found[0] = max(1, found[0] - joined)
    for i, k in enumerate(_KINDS):
        n = found[i]
        if n:
            out.append(k[0] if n == 1 and k[0] == "computer" else "%d %s" % (n, k[0] if n == 1 else k[1]))
    if out:
        return ", ".join(out)
    top = [parts.short(n).replace("_", " ") for n, _ in names.most_common(3)]
    return "nothing that flies or drives was recognised; mostly " + ", ".join(top) if top else "empty"


def _source(kind, path, ident, name=None, dim=None, blocks=None, size=None, text="", **more):
    s = {"kind": kind, "path": path, "id": ident, "name": name or None, "dim": dim, "blocks": blocks, "size": size, "hint": text}
    s.update(more)
    return s


def _broken(kind, path, ident, why, **more):
    return _source(kind, path, ident, fs.base(path), text="could not be read: %s" % why, error=str(why), **more)


def _why(e):
    if isinstance(e, PermissionError):
        return "no permission to read the file"
    if isinstance(e, FileNotFoundError):
        return "the file is gone (moved, or the game is saving)"
    if isinstance(e, MemoryError):
        return "it needs more memory than there is"
    return str(e) or type(e).__name__


# ---- lists ----

def _dimensions(folder):
    """[(name of the dimension, its folder)] of a world, only those with sublevels."""
    out = []
    for sub, dim in ((None, "minecraft:overworld"), ("DIM-1", "minecraft:the_nether"), ("DIM1", "minecraft:the_end")):
        d = fs.join(folder, sub) if sub else folder
        if fs.isdir(fs.join(d, "sublevels")):
            out.append((dim, d))

    def deeper(d, space, path, depth):
        for n in fs.names(d):
            e = fs.join(d, n)
            if n == "sublevels" and path:
                out.append(("%s:%s" % (space, "/".join(path)), d))
            elif depth and n not in ("region", "entities", "poi", "data", "sublevels") and fs.isdir(e):
                deeper(e, space, path + [n], depth - 1)
    root = fs.join(folder, "dimensions")
    for space in fs.names(root):
        deeper(fs.join(root, space), space, [], 4)
    return out


def _dim_of(folder):
    """Name of the dimension kept in this folder, guessed from its place."""
    n = fs.base(folder)
    if n == "DIM-1":
        return "minecraft:the_nether"
    if n == "DIM1":
        return "minecraft:the_end"
    p = folder.replace("\\", "/").rstrip("/").split("/")
    if "dimensions" in p and len(p) - p.index("dimensions") > 2:
        i = p.index("dimensions")
        return "%s:%s" % (p[i + 1], "/".join(p[i + 2:]))
    return "minecraft:overworld"


def _world_name(folder):
    p = folder.replace("\\", "/").rstrip("/")
    for cut in ("/dimensions/", "/DIM-1", "/DIM1"):
        if cut in p + "/":
            p = p[:(p + "/").index(cut)]
    return fs.base(p) or None


_cache = {}


def _list_storage(path, dim, world_name):
    """All sublevels of one storage file."""
    q = world.region_name(path)
    ptr = fs.join(fs.parent(path), "r.%s.%s.slvlr" % q[:2]) if q else path
    stamp = (fs.mtime(path), fs.mtime(ptr), dim)
    if q and path in _cache and _cache[path][0] == stamp and ".zip!" not in path:
        return [dict(s) for s in _cache[path][1]]
    when = stamp[0]
    more = {"world": world_name, "saved": when}
    try:
        data = fs.read(path)
    except Exception as e:
        return [_broken("sublevel", path, fs.base(path), _why(e), dim=dim, **more)]
    if len(data) < 4096:
        return [_broken("sublevel", path, fs.base(path), "the file is cut off (is the game saving?)", dim=dim, **more)] if data else []
    entries = world.entry_indices(data)
    used = world.used_entries(fs.parent(path), q[0], q[1]) if q and entries else None
    out, good = [], True
    for i, span in entries:
        where = {"index": i, **more}
        box = [data]

        def once(i=i, span=span):
            try:
                return nbt.parse(world.entry_bytes(path, box[0], i, span), world.LOAD_SKIP)
            except Exception:                       # look again in the file as it is now
                box[0] = fs.read(path)
                now = dict(world.entry_indices(box[0])).get(i)
                return nbt.parse(world.entry_bytes(path, box[0], i, now), world.LOAD_SKIP) if now else None
        try:
            root = fs.retry(once)
            if root is None:
                good = False
                continue
            n, size, names, joined = world.summary(root)
        except Exception as e:
            good = False
            out.append(_broken("sublevel", path, "%s#%d" % (fs.base(path), i), _why(e), dim=dim, **where))
            continue
        ident = world.uuid_text(root.get("uuid")) or "%s#%d" % (fs.base(path), i)
        text = hint(names, joined)
        old = used is not None and q and (int(q[2]), i) not in used
        if old:
            ident += "~%s#%d" % (fs.base(path), i)
            text += " (an old copy the game no longer uses)"
        if any(parts.short(k) == parts.SWIVEL_PLATE for k in names):
            text += "; hangs on a swivel bearing of another build"
        deps = [world.uuid_text(d) for d in root.get("loading_dependencies") or []]
        if deps:
            text += "; connected to %d other build%s" % (len(deps), "" if len(deps) == 1 else "s")
        out.append(_source("sublevel", path, ident, root.get("display_name"), dim, n, size, text, **where))
    if good:
        if len(_cache) > 2000:
            _cache.clear()
        _cache[path] = (stamp, [dict(s) for s in out])
    return out


def _list_dimension(folder, dim, world_name):
    d, out = fs.join(folder, "sublevels"), []
    for n in fs.names(d):
        if n.endswith(".slvls"):
            p = fs.join(d, n)
            try:
                if fs.size(p) <= 0:
                    continue
            except (OSError, KeyError):
                continue
            out += _list_storage(p, dim, world_name)
    return out


def _list_world(folder):
    out = []
    for dim, d in _dimensions(folder):
        out += _list_dimension(d, dim, fs.base(folder))
    return _order(out)


def _order(sources):
    return sorted(sources, key=lambda s: (s["blocks"] is None, -(s["blocks"] or 0), str(s["id"])))


def _group(bodies):
    """Bodies of a schematic that belong together: [(number of the biggest one, set of numbers)], biggest first."""
    links = parts.swivels(bodies)
    left, out = set(i for i, b in enumerate(bodies) if b["blocks"]), []
    while left:
        i = max(left, key=lambda k: (len(bodies[k]["blocks"]), -k))
        have, todo = {i}, [i]
        while todo:
            k = todo.pop()
            for l in links:
                for a, b in ((l[0], l[1]), (l[1], l[0])):
                    if a == k and b not in have:
                        have.add(b)
                        todo.append(b)
        out.append((i, have))
        left -= have
    return out, links


def _list_schematic(path):
    name = fs.base(path)
    stem = name[:-4] if name.lower().endswith(".nbt") else name
    stamp = fs.mtime(path)
    if path in _cache and _cache[path][0] == stamp and ".zip!" not in path:
        return [dict(s) for s in _cache[path][1]]
    try:
        root = schem.parse(path)
        if not root.get("sub_levels"):
            n, size, names, joined = schem.summary(root)
            out = [_source("schematic", path, stem, stem, None, n, size, hint(names, joined), saved=stamp)]
        else:
            bodies = schem.bodies(root)
            out, groups = [], _group(bodies)[0]
            for k, (i, have) in enumerate(groups):
                b, names, joined = bodies[i], Counter(), 0
                for j in have:
                    joined += sum(world.extends(d) for d in bodies[j]["be"].values())
                    pal = bodies[j]["palette"]
                    for s, n in Counter(c[3] for c in bodies[j]["blocks"]).items():
                        names[pal[s]["name"]] += n
                size = [max(c[a] for c in b["blocks"]) - min(c[a] for c in b["blocks"]) + 1 for a in range(3)]
                text = hint(names, joined) + ("; the part of the schematic that is not an aircraft of its own" if i == 0 and len(groups) > 1 else "")
                if len(have) > 1:
                    text += "; with %d part(s) on swivel bearings" % (len(have) - 1)
                out.append(_source("schematic", path, stem if k == 0 else "%s#%d" % (stem, i), stem if k == 0 else "%s (part %d)" % (stem, k + 1),
                                   None, len(b["blocks"]), size, text, index=i, saved=stamp))
            if not out:
                out = [_source("schematic", path, stem, stem, None, 0, None, "empty", saved=stamp)]
    except Exception as e:
        return [_broken("schematic", path, stem, _why(e), saved=stamp)]
    _cache[path] = (stamp, [dict(s) for s in out])
    return out


def _list_schematics(folder, depth=6, left=None):
    out, left = [], left if left is not None else [MAX_SCHEMATICS, MAX_FOLDERS]
    left[1] -= 1
    for n in fs.names(folder):
        p = fs.join(folder, n)
        if n.lower().endswith(".nbt") and fs.isfile(p):
            if left[0] <= 0:
                break
            left[0] -= 1
            out += _list_schematic(p)
        elif depth and left[1] > 0 and not n.startswith(".") and fs.isdir(p) and not os.path.islink(p):
            out += _list_schematics(p, depth - 1, left)
    return out


def _is_world(d):
    return fs.isfile(fs.join(d, "level.dat")) or fs.isdir(fs.join(d, "sublevels")) or fs.isdir(fs.join(d, "region"))


def list_sources(path):
    """Everything in path that could be an aircraft, biggest first within each world; the schematics come last.
    Never raises for damaged files: they are listed with "error" and a hint that says why."""
    path = os.path.expanduser(os.fspath(path))
    if path.lower().endswith(".zip") and fs.isfile(path) or path.lower().endswith(".zip") and os.path.isfile(path):
        if not fs.isdir(path):
            return [_broken("schematic", path, fs.base(path), "this is not a working zip file")]
        path += "!"
        for _ in range(4):                                        # often there is one more folder around everything
            inner = fs.names(path)
            if len(inner) != 1 or inner[0] in ("saves", "schematics", "sublevels") or not fs.isdir(fs.join(path, inner[0])) or _is_world(path):
                break
            path = fs.join(path, inner[0])
    if fs.isfile(path):
        if path.lower().endswith(".slvls"):
            d = fs.parent(fs.parent(path))
            return _order(_list_storage(path, _dim_of(d), _world_name(d)))
        if path.lower().endswith((".nbt", ".schematic", ".schem", ".litematic")) and not path.lower().endswith(".nbt"):
            return [_broken("schematic", path, fs.base(path), "only Create schematics (.nbt) can be read, not this kind of file")]
        if fs.base(path) == "level.dat":
            return list_sources(fs.parent(path))
        return _list_schematic(path)
    if not fs.isdir(path):
        return [_broken("schematic", path, fs.base(path) or path, "there is no such file or folder")]
    if os.path.isdir(path) and not os.access(path, os.R_OK | os.X_OK):
        return [_broken("sublevel", path, fs.base(path) or path, "I am not allowed to read this folder")]
    if fs.base(path) == "sublevels":
        d = fs.parent(path.rstrip("/\\"))
        return _order(_list_dimension(d, _dim_of(d), _world_name(d)))
    if fs.base(path) == "schematics":
        return _list_schematics(path)
    if _is_world(path):
        return _list_world(path)
    out, found = [], False
    game = path
    for sub in ("", "minecraft", ".minecraft"):
        d = fs.join(path, sub) if sub else path
        if fs.isdir(fs.join(d, "saves")) or fs.isdir(fs.join(d, "schematics")):
            game, found = d, True
            break
    worlds = fs.join(game, "saves") if fs.isdir(fs.join(game, "saves")) else game
    for n in fs.names(worlds):
        w = fs.join(worlds, n)
        if fs.isdir(w) and _is_world(w):
            found = True
            out += _list_world(w)
    if fs.isdir(fs.join(game, "schematics")):
        out += _list_schematics(fs.join(game, "schematics"))
    elif not found:
        out += _list_schematics(path)
    return out


# ---- one build ----

def load(source):
    """The complete model of one source of list_sources. Raises ReadError when it cannot be read."""
    if not isinstance(source, dict) or not source.get("path"):
        raise ReadError("Nothing was chosen.")
    try:
        return (_load_sublevel if source.get("kind") == "sublevel" else _load_schematic)(source)
    except ReadError:
        raise
    except MemoryError:
        raise ReadError("%s needs more memory than there is." % (source.get("name") or fs.base(source["path"]))) from None
    except RecursionError:
        raise ReadError("The file is damaged.") from None
    except Exception as e:
        raise ReadError("%s could not be read: %s. If the game is saving right now, try again in a moment." % (fs.base(source["path"]), _why(e))) from e


def _model(source, body, moving, saved, warnings, notes):
    src = {k: v for k, v in source.items() if k != "error"}
    if body["blocks"]:
        src["blocks"] = len(body["blocks"])
        src["size"] = [max(b[a] for b in body["blocks"]) - min(b[a] for b in body["blocks"]) + 1 for a in range(3)]
    for m in moving:
        m.pop("held", None)
    free = [p for p, i in parts._cells(body).items() if parts.is_bearing(body["palette"][i]["name"])]
    held = {tuple(m["anchor"]) for m in moving}
    running = [p for p in free if p not in held and (body["be"].get(p) or {}).get("Running") == 1
               or p not in held and body["palette"][parts._cells(body)[p]]["props"].get("assembled") == "true"]
    idle = [p for p in free if p not in held and p not in running]
    if running:
        warnings.append("%d bearing(s) are switched on but the part that turns on them was not found (at %s). Fins, flaps or propellers may be missing."
                        % (len(running), "; ".join(parts._at(p) for p in sorted(running)[:6])))
    if idle:
        notes.append("%d bearing(s) are not assembled (at %s): what would turn on them is given as normal blocks next to the bearing."
                     % (len(idle), "; ".join(parts._at(p) for p in sorted(idle)[:6])))
    if not body["blocks"]:
        warnings.append("There are no blocks in this build.")
    return {"format": 1, "source": nbt.plain(src), "palette": body["palette"], "blocks": body["blocks"],
            "be": {parts.key(p): nbt.plain(v) for p, v in body["be"].items()}, "moving": moving, "saved": saved,
            "warnings": warnings, "notes": notes}


def _find(source):
    """(path, index, root) of a sublevel, also when the game has moved it to another storage file since the list was made."""
    path, index = source["path"], source.get("index")
    ident = str(source.get("id") or "")
    want, _, old = ident.partition("~")
    is_uuid = want.count("-") == 4

    def one(p, i=None, strict=True):
        data = fs.read(p)
        for k, span in world.entry_indices(data):
            if i is not None and k != i:
                continue
            try:
                root = nbt.parse(world.entry_bytes(p, data, k, span), world.LOAD_SKIP)
            except nbt.NbtError:
                if i is not None or not strict:
                    raise
                continue
            if not is_uuid or world.uuid_text(root.get("uuid")) == want:
                return p, k, root
        return None
    if index is None and "#" in (old or want):
        index = int((old or want).rsplit("#", 1)[1])
    first = None
    try:
        got = fs.retry(one, path, index) if fs.isfile(path) else None
        if got:
            return got
    except nbt.NbtError as e:
        first = e
    if is_uuid and not old:
        folder = fs.parent(path)
        for n in [fs.base(path)] + fs.names(folder):
            if n.endswith(".slvls"):
                try:
                    got = one(fs.join(folder, n)) if fs.isfile(fs.join(folder, n)) else None
                except (OSError, nbt.NbtError):
                    continue
                if got:
                    return got
    if first:
        raise first
    raise ReadError("This build is no longer in the world (it was removed or taken apart). Make the list again.")


def _sublevel_body(root, dim_folder, dim, warnings, notes, bottom=None):
    pal, blocks, be = parts.Palette(), [], {}
    x0, z0, side, warn = world.plot_chunks(root)
    if warn:
        warnings.append(warn)
    chunks = []
    for ck, c in ((root.get("plot") or {}).get("chunks") or {}).items():
        cx, cz = world.chunk_pos(ck)
        bes = [b for b in c.get("block_entities") or [] if all(isinstance(b.get(k), int) for k in "xyz")]
        secs = []
        for sy, s in world.sections(c):
            names, idx = world.section_states(s.get("block_states") or {})
            if names:
                index = [None if p.get("Name") in world.AIR else pal.add(p) for p in names]
                if any(i is not None for i in index):
                    secs.append((sy, index, idx))
        chunks.append((cx, cz, secs, bes))
    # Height: the machines know their own height, so they tell which section is the lowest of the dimension.
    votes = Counter()
    for cx, cz, secs, bes in chunks:
        have = {sy: (index, idx) for sy, index, idx in secs}
        for b in bes:
            i = (b["y"] & 15) << 8 | (b["z"] & 15) << 4 | b["x"] & 15
            for sy, (index, idx) in have.items():
                k = idx[i] if idx else 0
                if k < len(index) and index[k] is not None:
                    votes[(b["y"] >> 4) - sy] += 1
    if votes and (votes.most_common(1)[0][1] >= 3 or bottom is None):
        usual = world.bottom_section(dim_folder, dim)[0] if len(votes) > 1 else None
        low = max(votes, key=lambda k: (votes[k], k == usual))
    elif bottom is not None:
        low = bottom
    else:
        low, known = world.bottom_section(dim_folder, dim)
        if not known:
            notes.append("The lowest height of the dimension %s is not known: the heights of the blocks may all be off by the same amount." % dim)
    for cx, cz, secs, bes in chunks:
        bx, bz = (x0 + cx) * 16, (z0 + cz) * 16
        for sy, index, idx in secs:
            by = (sy + low) * 16
            if idx is None:
                blocks += [[bx + (i & 15), by + (i >> 8), bz + (i >> 4 & 15), index[0]] for i in range(4096)]
                continue
            n = len(index)
            for i, v in enumerate(idx):
                k = index[v] if v < n else None
                if k is not None:
                    blocks.append([bx + (i & 15), by + (i >> 8), bz + (i >> 4 & 15), k])
        for b in bes:
            be[b["x"], b["y"], b["z"]] = b
    out = {"palette": pal.list, "blocks": blocks, "be": be, "entities": [], "uuid": world.uuid_text(root.get("uuid")), "name": root.get("display_name") or None,
           "orientation": None, "low": low}
    o = (root.get("pose") or {}).get("orientation")
    if isinstance(o, dict) and all(isinstance(o.get(k), float) for k in "xyzw"):
        out["orientation"] = tuple(o[k] for k in "xyzw")
    lost = [k for k in be if k not in parts._cells(out)]
    for k in lost:
        del be[k]
    if blocks:
        xs, zs = [b[0] >> 4 for b in blocks], [b[2] >> 4 for b in blocks]
        found, warn = world.plot_entities(dim_folder, x0, z0, side, (min(xs), max(xs), min(zs), max(zs)))
        warnings += warn
        out["entities"] = [(str(e.get("id")), [float(v) for v in e["Pos"]], e) for e in found if isinstance(e.get("Pos"), list) and len(e["Pos"]) == 3]
    return out


def _vec(d, names="xyz"):
    v = [d.get(k) for k in names] if isinstance(d, dict) else [None]
    return [float(x) for x in v] if all(isinstance(x, (int, float)) for x in v) else None


def _load_sublevel(source):
    path, index, root = _find(source)
    folder = fs.parent(fs.parent(path))
    dim = source.get("dim") or _dim_of(folder)
    warnings, notes = [], []
    main = _sublevel_body(root, folder, dim, warnings, notes)
    pose = root.get("pose") or {}
    saved = {"mass": None, "com": _vec(pose.get("rotation_point")), "inertia": None, "position": _vec(pose.get("position")),
             "orientation": _vec(pose.get("orientation"), "xyzw"), "time": fs.mtime(path)}
    if saved["com"]:
        notes.append("saved.com is the centre of mass the game stored for the fixed blocks alone, without the moving parts. The mass itself is not stored in the world.")
    if saved["time"] and ".zip!" not in path.lower():
        notes.append("As the world was saved at %s; anything built after that is not in it yet." % time.strftime("%Y-%m-%d %H:%M", time.localtime(saved["time"])))
    # Builds joined to this one lie in storage files of the same region.
    bodies, names, seen = [main], [None], {main["uuid"]}
    todo = _wanted(root, main)
    if todo:
        q = world.region_name(path)
        store = {}
        for n in fs.names(fs.parent(path)):
            if n.endswith(".slvls") and (not q or n.startswith("r.%s.%s." % q[:2])):
                p = fs.join(fs.parent(path), n)
                try:
                    data = fs.read(p)
                    for i, span in world.entry_indices(data):
                        r = nbt.parse(world.entry_bytes(p, data, i, span), world.LOAD_SKIP)
                        store.setdefault(world.uuid_text(r.get("uuid")), r)
                except Exception as e:
                    warnings.append("Joined builds in %s could not be read (%s)." % (n, _why(e)))
        while todo and len(bodies) < 64:
            u = todo.pop(0)
            if u in seen:
                continue
            seen.add(u)
            if u not in store:
                warnings.append("A build that is joined to this one was not found in the world's files. It is missing here.")
                continue
            b = _sublevel_body(store[u], folder, dim, warnings, notes, main["low"])
            bodies.append(b)
            todo += _wanted(store[u], b)
    moving, warn, more = parts.contraptions(main)
    warnings += warn
    notes += more
    extra, used, warn, more = parts.attach(bodies, 0, parts.swivels(bodies))
    moving += extra
    warnings += warn
    notes += more
    for i, b in enumerate(bodies):
        if i not in used and b["blocks"]:
            notes.append("Another build of %d blocks%s is joined to this one in some other way (rope, spring, coupling); it is not part of the model."
                         % (len(b["blocks"]), " (%s)" % b["name"] if b["name"] else ""))
    src = dict(source, path=path, index=index, name=source.get("name") or main["name"], dim=dim)
    return _model(src, main, moving, saved, warnings, notes)


def _wanted(root, body):
    out = [world.uuid_text(d) for d in root.get("loading_dependencies") or []]
    out += [world.uuid_text(d.get("SubLevelID")) for d in body["be"].values() if "SwivelPlate" in d]
    return [u for u in out if u]


def _load_schematic(source):
    path = source["path"]
    root = schem.parse(path)
    bodies = schem.bodies(root)
    del root["blocks"]
    warnings, notes = [], []
    groups, links = _group(bodies)
    if not groups:
        return _model(source, bodies[0], [], {"mass": None, "com": None, "inertia": None}, warnings, notes)
    ident = str(source.get("id") or "")
    pick = source.get("index")
    if pick is None:
        tail = ident.rsplit("#", 1)[-1] if "#" in ident else ""
        pick = int(tail) if tail.isdigit() else groups[0][0]
    if not (isinstance(pick, int) and 0 <= pick < len(bodies) and bodies[pick]["blocks"]):
        raise ReadError("This part is no longer in the schematic. Make the list again.")
    main = bodies[pick]
    moving, warn, more = parts.contraptions(main)
    warnings += warn
    notes += more
    extra, used, warn, more = parts.attach(bodies, pick, links)
    moving += extra
    warnings += warn
    notes += more
    if len(bodies) > 1:
        rest = [len(b["blocks"]) for i, b in enumerate(bodies) if i not in used and b["blocks"]]
        if rest:
            notes.append("The schematic also holds %d other build(s) that do not hang on this one (%s blocks); they are left out." % (len(rest), ", ".join(map(str, rest[:8]))))
        if pick:
            notes.append("The aircraft is stored as a build of its own inside the schematic; the coordinates are its own, not those of the whole schematic.")
    return _model(source, main, moving, {"mass": None, "com": None, "inertia": None}, warnings, notes)
