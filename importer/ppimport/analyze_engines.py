"""Thrusters (Create: Propulsion) and fuel: how hard every engine pushes and what is in the tanks."""
import json
import os
import re

from .analyze_geo import DIR, OPP, add, short

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", "engines.json")
KINDS = ("thruster", "ion_thruster", "vector_thruster", "liquid_vector_thruster", "solid_fuel_thruster", "creative_thruster", "creative_vector_thruster")
OTHER = (("propeller_bearing", "propeller bearing"), ("smart_propeller", "propeller"), ("andesite_propeller", "propeller"), ("wooden_propeller", "propeller"),
         ("engine_propeller", "jet engine"), ("engine_exhaust_nozzle", "jet engine"), ("engine_combustor", "jet engine"), ("water_thruster", "water thruster"))


def toml(text):
    """The simple part of TOML that mod configs use -> {"section.key": value}"""
    out, sec = {}, ""
    for line in text.splitlines():
        line = line.strip()
        m = re.match(r"\[(.+)\]$", line)
        if m:
            sec = m[1].replace('"', "")
            continue
        m = re.match(r'"?([\w .:-]+?)"?\s*=\s*(.+)$', line)
        if not m or line.startswith("#"):
            continue
        v = m[2].strip()
        if v in ("true", "false"):
            v = v == "true"
        else:
            try:
                v = float(v)
            except ValueError:
                v = v.strip('"')
        out[sec + "." + m[1]] = v
    return out


def config(configs, source):
    """configs: a config folder, a dict {file name: text or {"section.key": value}}, or None = the folder of the game the build comes from"""
    name = "createpropulsion-common.toml"
    if isinstance(configs, dict):
        v = configs.get(name, configs)
        return (toml(v) if isinstance(v, str) else {k: x for k, x in v.items() if not isinstance(x, dict)}), "given"
    paths = [configs] if configs else []
    if not paths and (source or {}).get("path"):
        d = os.path.dirname(os.path.abspath(str(source["path"])))
        while d and d != os.path.dirname(d):
            paths.append(os.path.join(d, "config"))
            d = os.path.dirname(d)
    for p in paths:
        try:
            with open(p if str(p).endswith(".toml") else os.path.join(p, name), encoding="utf8", errors="replace") as f:
                return toml(f.read()), str(p)
        except OSError:
            continue
    if not configs:      # dropped on the page, or a copy of a world: then the game that was played last
        from . import app_find
        for g in app_find.find_places():
            try:
                with open(os.path.join(g["path"], "config", name), encoding="utf8", errors="replace") as f:
                    return toml(f.read()), 'of "%s", the game you played last' % g["name"]
            except OSError:
                continue
    return {}, None


class Rules:
    def __init__(self, cfg):
        with open(DATA, encoding="utf8") as f:
            d = json.load(f)
        self.cfg, self.fuels, self.base = cfg, {k: list(v) for k, v in d["fuels"].items()}, dict(d["base"])

        def val(key, default):
            for k, v in cfg.items():
                if k.split(".")[-1] == key and isinstance(v, float):
                    return v
            return default
        for kind, key in (("thruster", "baseThrust"), ("ion_thruster", "ionThrusterBaseThrust"), ("vector_thruster", "vectorThrusterBaseThrust"),
                          ("liquid_vector_thruster", "liquidVectorThrusterBaseThrust"), ("solid_fuel_thruster", "solidFuelThrusterBaseThrust"),
                          ("creative_thruster", "creativeThrusterBaseThrust"), ("creative_vector_thruster", "creativeVectorThrusterBaseThrust")):
            self.base[kind] = val(key, self.base[kind])
        for k in self.fuels:
            s = "fuelProperties." + k.replace(":", "_").replace("/", "_") + "."
            for full, v in cfg.items():
                if s in full and isinstance(v, float):
                    self.fuels[k][0 if "fficiency" in full else 1] = v
        self.scan = int(val("obstructionScanLength", 10)) or 10
        self.unit = val("thrustUnitsPerKn", 1000.0) / 1000.0
        self.use = val("fuelMbPerTickAtFullThrottle", 1.0)
        self.cube = {1: 1.0, 2: val("multiblock2xThrustMultiplier", 1.25), 3: val("multiblock3xThrustMultiplier", 1.5)}
        self.ion = {1: 1.0, 2: val("ionMultiblock2xThrustMultiplier", 1.3), 3: val("ionMultiblock3xThrustMultiplier", 1.4)}
        self.save = {1: 1.0, 2: val("multiblock2xFuelEfficiency", 0.6), 3: val("multiblock3xFuelEfficiency", 0.4)}


def fluids(nbt):
    """All tanks in the data of one block -> [(fluid, mB)]"""
    out = []

    def go(o, way):
        if isinstance(o, dict):
            i, a = o.get("id") or o.get("FluidName"), o.get("amount", o.get("Amount"))
            if isinstance(i, str) and isinstance(a, (int, float)) and a > 1 and ":" in i and ("fluid" in way.lower() or "tank" in way.lower()):
                out.append((i, float(a)))
            for k, v in o.items():
                if k not in ("components", "Flow", "Items") and not k.startswith("Locked"):
                    go(v, way + "/" + k)
        elif isinstance(o, list):
            for v in o:
                go(v, way)
    go({k: v for k, v in nbt.items() if k != "id"}, "")
    return out


def engines(body, rules):
    """Every engine = one thruster block, or a cube of 2x2x2 or 3x3x3 of them that the game joins. Also: other machines that push."""
    T = {p: short(n) for p, (n, _) in body.all.items() if n.startswith("createpropulsion:") and short(n) in KINDS}
    prop = {p: body.all[p][1] for p in T}
    left, out = set(T), []

    def cube(p, w):
        q = [(p[0] + i, p[1] + j, p[2] + k) for i in range(w) for j in range(w) for k in range(w)]
        return q if all(x in left and T[x] == T[p] and prop[x].get("facing") == prop[p].get("facing") for x in q) else None
    joins = ("thruster", "ion_thruster", "creative_thruster")
    for w in (3, 2, 1):
        for p in sorted(T):
            if p not in left or w > 1 and T[p] not in joins:
                continue
            b = body.be.get(p, {})
            if b.get("Width") and w > 1 and (int(b["Width"]) != w or any(b.get("ControllerOff" + c) for c in "XYZ")):
                continue      # the game stored which cube it is; the leading block has the offsets 0
            q = cube(p, w)
            if q:
                left -= set(q)
                out.append({"kind": T[p], "blocks": q, "width": w, "facing": str(prop[p].get("facing"))})
    fuel = {}
    for p, nbt in body.be.items():
        for i, a in fluids(nbt):
            if i in rules.fuels:
                fuel[i] = fuel.get(i, 0) + a
    main = max(fuel, key=fuel.get) if fuel else None

    def open_(p):      # air, or something without a collision shape such as a lever: the ray of the game goes through
        return p not in body.all or body.table.find(*body.all[p])["mass"] == 0
    for e in out:
        w, f, p = e["width"], e["facing"], e["blocks"][0]
        own = [(i, a) for q in e["blocks"] for i, a in fluids(body.be.get(q, {})) if i in rules.fuels]
        e["fuel"], e["inTank"] = own[0][0] if own else main, sum(a for _, a in own)
        n = w ** 3
        free = rules.scan
        if f in DIR:      # the exhaust leaves from the middle of the nozzle side
            back = DIR[OPP[f]]
            mid = [(sum(q[i] for q in e["blocks"]) / n + 0.5) for i in range(3)]
            q = tuple(int((mid[i] + back[i] * (w / 2 + 0.5)) // 1) for i in range(3))
            free = 0
            while free < rules.scan and open_(add(q, back, free)):
                free += 1
        e["free"], e["scan"] = free, rules.scan
        eff, burn = 100.0, 100.0
        if e["kind"] in ("thruster", "liquid_vector_thruster"):
            eff, burn = rules.fuels.get(e["fuel"]) or rules.fuels.get("minecraft:lava") or (75.0, 100.0)      # nothing in the tanks: counted with lava
            e["use"] = rules.use * n * burn / 100 * rules.save[w] * 20
        join = rules.ion if e["kind"] == "ion_thruster" else rules.cube
        e["full"] = rules.base[e["kind"]] * n * join[w] * eff / 100 * rules.unit
        if e["kind"].startswith("creative"):
            e["full"] = rules.base[e["kind"]] * n
            e["guess"] = "its strength is set by hand on the block"
        e["thrust"] = e["full"] * free / rules.scan
        e["pos"] = tuple(sum(q[i] for q in e["blocks"]) / n for i in range(3))      # middle, as a block place
        if f in DIR:
            e["push"] = tuple(e["pos"][i] + 0.5 + 0.45 * DIR[f][i] for i in range(3))
    other = []
    for p, (n, pr) in body.all.items():
        s = short(n)
        for t, words in OTHER:
            if s.endswith(t) and not n.startswith("createpropulsion:"):
                other.append({"kind": words, "name": n, "pos": p, "facing": pr.get("facing")})
                break
    return out, other, fuel


def tanks(body, rules):
    out = []
    for p, nbt in sorted(body.be.items()):
        for i, a in fluids(nbt):
            if i in rules.fuels or i == "minecraft:water":
                out.append({"pos": list(p), "block": str(body.all.get(p, ("?",))[0]), "fluid": i, "mB": round(a), "burns": i in rules.fuels})
    return out
