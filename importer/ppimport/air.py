"""The air pressure curve of a world, read from its data packs and the mods. Nothing is written.

Sable (the physics mod) takes data/<any>/dimension_physics/<any>.json from the mods and from the world's data packs; of several for the same
dimension the one with the highest "priority" counts. A file without a pressure_function keeps the default curve."""
import io, json, math, re, zipfile
from pathlib import Path

from . import nbtread

DEFAULT = [(-38.366277, 1.5, -0.006), (63.0, 1.0, -0.004), (263.0, 0.449329, -0.001797), (280.0, 0.41979, -0.001679), (320.0, 0.0, -0.02099)]
_IN = re.compile(r"^data/[^/]+/dimension_physics/.+\.json$")
BIG = 1 << 20


def _pack(p):
    """(text of every physics file in a data pack, folder or zip/jar)"""
    if p.is_dir():
        for f in sorted(p.glob("data/*/dimension_physics/**/*.json")):
            if f.is_file() and f.stat().st_size < BIG:
                yield f.read_text(encoding="utf-8", errors="replace")
    elif p.suffix.lower() in (".zip", ".jar"):
        with zipfile.ZipFile(p) as z:
            for i in z.infolist():
                if _IN.match(i.filename) and i.file_size < BIG:
                    yield z.read(i).decode("utf-8", "replace")


def _texts(packs):
    out = []
    for name, p in packs:
        try:
            out += [(name, t) for t in _pack(p)]
        except (OSError, zipfile.BadZipFile, RuntimeError):
            continue
    return out


def _enabled(world):
    """Names of the data packs that are switched on, or None if that cannot be read"""
    try:
        d = nbtread.plain(nbtread.parse(nbtread.unpack((world / "level.dat").read_bytes())))
        d = d.get("", d) if isinstance(d, dict) else {}
        return set((d.get("Data") or d)["DataPacks"]["Enabled"])
    except Exception:
        return None


def _curve(text, dim):
    j = json.loads(text)
    if not isinstance(j, dict) or j.get("dimension") != dim:
        return None
    pts = []
    for q in j.get("pressure_function") or []:
        a, v, m = float(q["altitude"]), float(q["value"]), float(q.get("slope", 0))
        if not all(map(math.isfinite, (a, v, m))):
            return None
        pts.append({"altitude": a, "value": v, "slope": m})
    pts.sort(key=lambda q: q["altitude"])
    g = j.get("base_gravity")
    return {"base": float(j.get("base_pressure", 1.0)), "gravity": abs(float(g[1])) if isinstance(g, list) and len(g) == 3 else None,
            "points": pts or [{"altitude": a, "value": v, "slope": m} for a, v, m in DEFAULT], "priority": float(j.get("priority", 0))}


def _same(c):
    p = c["points"]
    return abs(c["base"] - 1) < 1e-3 and (c["gravity"] is None or abs(c["gravity"] - 11) < 0.01) and len(p) == len(DEFAULT) and all(
        abs(q["altitude"] - a) < 0.1 and abs(q["value"] - v) < 1e-3 and abs(q["slope"] - m) < 1e-3 for q, (a, v, m) in zip(p, DEFAULT))


def flat(c):
    """The same curve with its base pressure worked into the points, or None: the default one"""
    if not c or _same(c):
        return None
    b = c["base"]
    return {"name": c.get("name") or "", "base": 1.0, "gravity": c.get("gravity"), "points": [{"altitude": q["altitude"], "value": b * q["value"], "slope": b * q["slope"]} for q in c["points"]]}


def clean(q):
    """A curve that came from outside (the page, a remembered setting), checked -> {name, base, gravity, points}, or None"""
    try:
        P = [{k: float(p.get(k) or 0) if k == "slope" else float(p[k]) for k in ("altitude", "value", "slope")} for p in q["points"]]
        g = None if q.get("gravity") is None else float(q["gravity"])
        b = float(1 if q.get("base") is None else q["base"])
    except (TypeError, ValueError, KeyError, AttributeError):
        return None
    P.sort(key=lambda p: p["altitude"])
    if not 2 <= len(P) <= 200 or not all(math.isfinite(v) and abs(v) < 1e5 for p in P for v in p.values()) or not 0 < b < 100 or g is not None and not 0 < g < 1000 or any(a["altitude"] >= c["altitude"] for a, c in zip(P, P[1:])):
        return None
    return {"name": re.sub(r"[\x00-\x1f]", "", str(q.get("name") or ""))[:60], "base": b, "gravity": g, "points": P}


def usual(name=""):
    """The default curve, for a world that was asked and has no other"""
    return {"name": name, "base": 1.0, "gravity": None, "points": [{"altitude": a, "value": v, "slope": m} for a, v, m in DEFAULT]}


def shares(c):
    """[[height, percent of the air at height 63 that is left there, percent with the default curve]]"""
    from .tune_model import pressure, set_air
    m = {"air": None, "P": {}}
    set_air(m, c)
    return [[y, round(100 * pressure(m, y) / (pressure(m, 63) or 1)), round(100 * pressure({}, y))] for y in (150, 250, 320)]


def from_file(name, data):
    """The curve in a file that somebody has: the .json itself, or a data pack or mod with it (.zip, .jar). ValueError says what is wrong"""
    name, texts = str(name), []
    if name.lower().endswith(".json"):
        texts = [data.decode("utf-8", "replace")]
    else:
        try:
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                texts = [z.read(i).decode("utf-8", "replace") for i in z.infolist() if (_IN.match(i.filename) or _IN.search(i.filename.partition("/")[2])) and i.file_size < BIG][:50]
        except (zipfile.BadZipFile, RuntimeError, OSError, NotImplementedError):
            raise ValueError("This file cannot be read. A data pack is a .zip file, a curve alone a .json file.") from None
    best = None
    for t in texts:
        try:
            j = json.loads(t)
            if not isinstance(j, dict) or not ("pressure_function" in j or "base_pressure" in j):
                continue
            c = _curve(json.dumps(dict(j, dimension="?")), "?")
        except (ValueError, TypeError, KeyError, IndexError, AttributeError, RecursionError):
            continue
        rank = (j.get("dimension") in (None, "minecraft:overworld"), c["priority"] if c else 0)
        c = c and clean(dict(c, name=re.sub(r"\.[^.]*$", "", name)))
        if c and (best is None or rank > best[0]):
            best = (rank, c)
    if not best:
        raise ValueError("There is no air pressure curve in this file. It is a data pack with a folder dimension_physics, or the .json file from there.")
    return best[1]


def worlds(places, known=None):
    """places as app_find.find_places() -> [{"name", "path", "game", "air"}], air None: the default one"""
    known = {} if known is None else known
    return [{"name": w["name"], "path": w["path"], "game": p["path"], "air": flat(of({"kind": "sublevel", "path": w["path"]}, known))} for p in places for w in p["worlds"]]


def of(source, known=None):
    """The world's own curve {"name", "base", "gravity", "points"}, or None: the default one, not a world, or not readable"""
    if (source or {}).get("kind") != "sublevel":
        return None
    try:
        q = Path(str(source.get("path") or ""))
        world = next((w for w in [q] + list(q.parents) if (w / "level.dat").is_file()), None)
        if world is None:
            return None
        on, dim = _enabled(world), source.get("dim") or "minecraft:overworld"
        packs = []
        mods = world.parent.parent / "mods"
        if known is None or str(mods) not in known:      # (known: the mods are the same for all worlds of a game)
            T = _texts([("mod " + p.stem, p) for p in sorted(mods.glob("*.jar"))] if mods.is_dir() else [])
            if known is not None:
                known[str(mods)] = T
        else:
            T = known[str(mods)]
        d = world / "datapacks"
        if d.is_dir():
            packs += [("data pack " + p.stem, p) for p in sorted(d.iterdir()) if on is None or "file/" + p.name in on]
        best = None
        for name, t in T + _texts(packs):
            try:
                c = _curve(t, dim)
            except (ValueError, TypeError, KeyError, IndexError):
                continue
            if c and (best is None or c["priority"] >= best["priority"]):
                best = dict(c, name=name)
        if best is None or _same(best):
            return None
        best.pop("priority")
        return best
    except OSError:
        return None
