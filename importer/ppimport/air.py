"""The air pressure curve of a world, read from its data packs and the mods. Nothing is written.

Sable (the physics mod) takes data/<any>/dimension_physics/<any>.json from the mods and from the world's data packs; of several for the same
dimension the one with the highest "priority" counts. A file without a pressure_function keeps the default curve."""
import json, math, re, zipfile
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


def of(source):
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
        if mods.is_dir():
            packs += [("mod " + p.stem, p) for p in sorted(mods.glob("*.jar"))]
        d = world / "datapacks"
        if d.is_dir():
            packs += [("data pack " + p.stem, p) for p in sorted(d.iterdir()) if on is None or "file/" + p.name in on]
        best = None
        for name, p in packs:
            try:
                for t in _pack(p):
                    try:
                        c = _curve(t, dim)
                    except (ValueError, TypeError, KeyError, IndexError):
                        continue
                    if c and (best is None or c["priority"] >= best["priority"]):
                        best = dict(c, name=name)
            except (OSError, zipfile.BadZipFile, RuntimeError):
                continue
        if best is None or _same(best):
            return None
        best.pop("priority")
        return best
    except OSError:
        return None
