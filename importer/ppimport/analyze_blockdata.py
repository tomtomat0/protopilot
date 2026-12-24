#!/usr/bin/env python3
"""Block weights for the analyzer: builds data/blockdata.json from a folder of mods and looks blocks up in it.

Rebuild for another list of mods (nothing is changed in the mods folder, it is only read):

    python -m ppimport.analyze_blockdata  "<the game's mods folder>"  [--out FILE] [--datapacks FOLDER ...]

Where the numbers come from: the physics mod (Sable) gives every block the weight 1 unless a data file says otherwise. These files lie in
the mods as data/<mod>/physics_block_properties/*.json and name either one block or a tag (a list of blocks). They are applied in the order
of their "priority", later ones win; files of the same priority are applied in the order of a Java HashMap, which is reproduced here.
The lists of vanilla Minecraft and NeoForge that those tags use are kept in data/base_block_tags.json (made with --base client.jar neoforge.jar).
"""
import io, json, os, re, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "data")
TAG = re.compile(r"^data/([^/]+)/tags/block/(.+)\.json$")
PROP = re.compile(r"^data/([^/]+)/physics_block_properties/(.+)\.json$")
KEYS = {"sable:mass": "m", "sable:volume": "v", "sable:inertia": "i", "sable:friction": "f",
        "sable:floating_material": "fm", "sable:floating_scale": "fs", "sable:fragile": None, "sable:restitution": None}


# ------------------------------------------------------------------------------------------------ building the table
def _jstr(s):                                  # java.lang.String.hashCode
    h = 0
    for c in s:
        h = (31 * h + ord(c)) & 0xffffffff
    return h


def _hash_order(ids):
    """ids 'ns:path' in the order in which a java.util.HashMap<ResourceLocation, ..> filled in this order gives them back"""
    n, size = len(ids), 16
    while n > size * 0.75:
        size *= 2
    def bucket(i):
        ns, p = i.split(":", 1)
        h = (31 * _jstr(ns) + _jstr(p)) & 0xffffffff
        return (h ^ (h >> 16)) & (size - 1)
    return sorted(ids, key=bucket)             # (stable: within one bucket the order of filling)


def _load(z, name):
    try:
        return json.loads(z.read(name).decode("utf-8-sig"))
    except Exception:
        return None


def _packs(paths):
    """(label, ZipFile) of every jar, inner jars directly before the jar that carries them"""
    for p in paths:
        try:
            z = zipfile.ZipFile(p)
        except Exception:
            continue
        label = os.path.basename(p)
        for n in z.namelist():
            if n.startswith("META-INF/jarjar/") and n.endswith(".jar"):
                try:
                    yield label + "!" + n.rsplit("/", 1)[1], zipfile.ZipFile(io.BytesIO(z.read(n)))
                except Exception:
                    pass
        yield label, z


def _modorder(paths):
    """the mods in the order in which the game puts their data on top of each other: by mod id, but never before a mod they say they need first"""
    info = {}
    for p in paths:
        mid, after = os.path.basename(p).lower(), []
        try:
            t = zipfile.ZipFile(p).read("META-INF/neoforge.mods.toml").decode("utf8", "replace")
            m = re.search(r'^\s*modId\s*=\s*"([^"]+)"', t, re.M)
            mid = m.group(1) if m else mid
            for b in t.split("[[dependencies")[1:]:
                d, o = re.search(r'modId\s*=\s*"([^"]+)"', b), re.search(r'ordering\s*=\s*"([^"]+)"', b)
                if d and o and o.group(1).upper() == "AFTER":
                    after.append(d.group(1))
        except Exception:
            pass
        info[p] = (mid, after)
    by, out, seen = {v[0]: k for k, v in info.items()}, [], set()
    def visit(p):
        if p in seen:
            return
        seen.add(p)
        for d in sorted(info[p][1]):
            if d in by:
                visit(by[d])
        out.append(p)
    for p in sorted(paths, key=lambda q: info[q][0]):
        visit(p)
    return out


class _Folder:                                 # a datapack that is a folder, with the two calls of ZipFile that are used
    def __init__(self, d): self.d = d
    def namelist(self):
        return [os.path.relpath(os.path.join(r, f), self.d).replace(os.sep, "/") for r, _, fs in os.walk(self.d) for f in fs]
    def read(self, n):
        with open(os.path.join(self.d, n), "rb") as f:
            return f.read()


def _collect(packs, tags):
    """tags: id -> list of (replace, [values], [remove]) in pack order; returns the property files"""
    props, spaces = {}, {}
    for label, z in packs:
        for n in z.namelist():
            m = TAG.match(n)
            if m:
                j = _load(z, n)
                if isinstance(j, dict):
                    val = lambda l: [v if isinstance(v, str) else v.get("id", "") for v in l or []]
                    tags.setdefault(m.group(1) + ":" + m.group(2), []).append([bool(j.get("replace")), val(j.get("values")), val(j.get("remove"))])
                continue
            m = PROP.match(n)
            if m:
                j = _load(z, n)
                if isinstance(j, dict):
                    props[m.group(1) + ":" + m.group(2)] = j
                continue
            m = re.match(r"^assets/([^/]+)/blockstates/[^/]+\.json$", n)
            if m:
                spaces[m.group(1)] = spaces.get(m.group(1), 0) + 1
    return props, spaces


def _resolver(tags):
    done = {}
    def get(t, way=()):
        if t in done:
            return done[t]
        if t in way:
            return []
        out = {}
        for rep, val, rem in tags.get(t, []):
            if rep:
                out = {}
            for v in val:
                if v.startswith("#"):
                    out.update(dict.fromkeys(get(v[1:], way + (t,))))
                elif v:
                    out[v if ":" in v else "minecraft:" + v] = None
            for v in rem:
                for b in (get(v[1:], way + (t,)) if v.startswith("#") else [v]):
                    out.pop(b, None)
        if not way:
            done[t] = list(out)
        return list(out)
    return get


def build(mods, datapacks=(), base=None):
    """the table for a folder of mods, as a dict"""
    jars = [os.path.join(mods, f) for f in sorted(os.listdir(mods)) if f.lower().endswith(".jar")]
    if base is None:
        with open(os.path.join(DATA, "base_block_tags.json"), encoding="utf8") as f:
            base = json.load(f)
    tags = {k: [[False, v, []]] for k, v in base["tags"].items()}
    packs = list(_packs(_modorder(jars)))
    for d in datapacks:
        packs.append((os.path.basename(d), _Folder(d) if os.path.isdir(d) else zipfile.ZipFile(d)))
    props, spaces = _collect(packs, tags)
    if not any(k.startswith("sable:") for k in props):
        raise ValueError("no Sable mod in " + mods + ": this is not a mods folder with Create Aeronautics")
    tag = _resolver(tags)
    order = sorted(_hash_order(list(props)), key=lambda i: props[i].get("priority", 1000))
    blocks = {}
    for i in order:
        d, sel = props[i], props[i].get("selector", "")
        pick = lambda p: {KEYS[k]: v for k, v in (p or {}).items() if KEYS.get(k)}
        step = [pick(d.get("properties")), [[c, pick(p)] for c, p in (d.get("overrides") or {}).items() if pick(p)]]
        if not step[0] and not step[1]:
            continue
        for b in tag(sel[1:]) if sel.startswith("#") else [sel]:
            blocks.setdefault(b, []).append(step)
    classes, names = [], {}
    for b in sorted(blocks):
        now, cond = {}, []                       # what one block ends up with: base values, then values under a condition, in order
        for p, ov in blocks[b]:
            for k, v in p.items():
                now[k] = v
                for c in cond:
                    c[1].pop(k, None)
            cond += [[c, dict(v)] for c, v in ov]
        c = [now, [x for x in cond if x[1]]]
        if c not in classes:
            classes.append(c)
        ns, nm = b.split(":", 1)
        names.setdefault(ns, {})[nm] = classes.index(c)
    return {"format": 1, "about": "weights of blocks, made by analyze_blockdata.py; blocks of a known mod that are not listed weigh 1",
            "mods": len(jars), "spaces": sorted(set(spaces) | {"minecraft"}), "classes": classes, "blocks": names,
            "tags": {t: sorted(tag(t)) for t in KEEP}}


# lists that the analyzer uses for other things than the weight
KEEP = ["create:windmill_sails", "aeronautics:airtight", "aeronautics:envelope", "aeronautics:levitite", "create:seats"]


def build_base(client, neoforge):
    """vanilla + NeoForge tags that are not in any mod"""
    tags = {}
    _collect([(p, zipfile.ZipFile(p)) for p in (client, neoforge)], tags)
    out = {}
    for t, L in sorted(tags.items()):
        v = []
        for rep, val, rem in L:
            v = ([] if rep else v) + [x for x in val if x not in v]
        if not re.search(r"mineable|needs_|incorrect_for|enderman|spawnable|infiniburn|_replaceable|ores/|overworld|dragon|wither", t):
            out[t] = v
    return {"about": "block tags of Minecraft 1.21.1 and NeoForge 21.1", "tags": out}


# ------------------------------------------------------------------------------------------------ looking up
# Blocks without a collision shape weigh nothing (Sable leaves them out). The shape is code, not data, so this is a list of names:
# exact for vanilla, a guess by the name for other mods.
_AIRY = re.compile(r"(^|_)(torch|button|lever|sign|banner|rail|pressure_plate|sapling|tulip|flower|mushroom|roots|fungus|vines?|vines_plant|sprouts|kelp|kelp_plant"
                   r"|seagrass|tripwire|tripwire_hook|redstone_wire|fire|portal|wheat|carrots|potatoes|beetroots|fern|grass|coral|coral_fan|wall_fan|crop|bush|air|bubble_column)$")
_AIRY_VAN = set("""dandelion poppy blue_orchid allium azure_bluet oxeye_daisy cornflower lily_of_the_valley torchflower wither_rose sunflower lilac rose_bush peony
 short_grass tall_grass fern large_fern dead_bush seagrass tall_seagrass kelp kelp_plant sugar_cane cobweb string tripwire tripwire_hook redstone_wire water lava fire soul_fire
 light structure_void nether_portal end_portal end_gateway vine glow_lichen sculk_vein weeping_vines weeping_vines_plant twisting_vines twisting_vines_plant cave_vines cave_vines_plant
 hanging_roots spore_blossom small_dripleaf big_dripleaf_stem pink_petals melon_stem pumpkin_stem attached_melon_stem attached_pumpkin_stem nether_wart sweet_berry_bush
 pitcher_crop torchflower_crop powder_snow rail powered_rail detector_rail activator_rail lever frogspawn crimson_roots warped_roots nether_sprouts crimson_fungus warped_fungus
 brown_mushroom red_mushroom torch wall_torch soul_torch soul_wall_torch redstone_torch redstone_wall_torch air cave_air void_air""".split())
_SOLID = re.compile(r"mushroom_block|flower_pot|chorus_flower|grass_block|dead_.*coral_block|coral_block|mangrove_roots|hanging_sign|rose_quartz|torch_lamp|sail|bogey|track")
# made without a collision shape in the code of their mod
_AIRY_MODS = {"create:rope", "create:pulley_magnet"}


def airy(name, props=None):
    """(weighs nothing because nothing can bump into it, how sure 0..1)"""
    ns, _, n = name.partition(":")
    if ns == "minecraft":
        if n == "snow":
            return str((props or {}).get("layers", "1")) == "1", 1
        return (n in _AIRY_VAN or bool(_AIRY.search(n)) and not _SOLID.search(n)), 1
    if name in _AIRY_MODS:
        return True, 0.9
    if _AIRY.search(n) and not _SOLID.search(n):
        return True, 0.6
    return False, 1


class Table:
    def __init__(self, data=None):
        if data is None:
            with open(os.path.join(DATA, "blockdata.json"), encoding="utf8") as f:
                data = json.load(f)
        self.d, self.spaces = data, set(data["spaces"])
        self.tags = {k: set(v) for k, v in data.get("tags", {}).items()}
        self.cache = {}

    def find(self, name, props=None):
        """{'mass','volume','inertia','floating','sure'}; sure < 1: the block's mod is not in the table, or its shape is a guess"""
        key = (name, tuple(sorted((str(a), str(b)) for a, b in (props or {}).items())))
        r = self.cache.get(key)
        if r is None:
            r = self.cache[key] = self._find(name, props or {})
        return r

    def _find(self, name, props):
        ns, _, n = name.partition(":")
        void, sure = airy(name, props)
        if ns not in self.spaces:
            sure = min(sure, 0.5)
        c = self.d["blocks"].get(ns, {}).get(n)
        v = {}
        if c is not None:
            base, cond = self.d["classes"][c]
            v = dict(base)
            for test, p in cond:
                if all(str(props.get(k)) == w for k, _, w in (t.partition("=") for t in test.split(","))):
                    v.update(p)
        return {"mass": 0.0 if void else float(v.get("m", 1.0)), "volume": float(v.get("v", 1.0)), "inertia": v.get("i"),
                "floating": v.get("fm"), "floatScale": v.get("fs", 1.0), "sure": sure}


def main(a):
    if "--base" in a:
        i = a.index("--base")
        out, d = os.path.join(DATA, "base_block_tags.json"), build_base(a[i + 1], a[i + 2])
    else:
        packs, i = [], a.index("--datapacks") if "--datapacks" in a else len(a)
        for x in a[i + 1:]:
            if x.startswith("--"):
                break
            packs.append(x)
        out = a[a.index("--out") + 1] if "--out" in a else os.path.join(DATA, "blockdata.json")
        d = build(a[0], packs)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf8") as f:
        json.dump(d, f, separators=(",", ":"), ensure_ascii=False)
    print("written:", out, os.path.getsize(out), "bytes")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
    else:
        main(sys.argv[1:])
