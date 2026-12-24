"""Where Minecraft lives on this computer. Only looks at folder names, never opens a game file, never writes."""
import os
import re
import sys
from pathlib import Path


def _roots(home, env, platform):
    """(launcher name, folder, kind); kind: game = one game folder, many = a folder full of instances"""
    h = Path(home)
    out = []

    def multi(name, base):
        out.append((name, base, "launcher"))
    if platform.startswith("win"):
        app = Path(env.get("APPDATA") or h / "AppData" / "Roaming")
        loc = Path(env.get("LOCALAPPDATA") or h / "AppData" / "Local")
        out.append(("Minecraft Launcher", app / ".minecraft", "game"))
        for n in ("PrismLauncher", "PolyMC", "MultiMC"):
            multi(n.replace("Launcher", " Launcher"), app / n)
        for b in (loc / "Programs" / "PrismLauncher", loc / "Programs" / "MultiMC", h / "MultiMC", h / "Desktop" / "MultiMC", h / "Downloads" / "MultiMC", Path(env.get("SystemDrive", "C:") + "\\") / "MultiMC"):
            multi("MultiMC" if "Multi" in b.name else "Prism Launcher", b)
        for b in (app / "ModrinthApp", app / "com.modrinth.theseus"):
            out.append(("Modrinth", b / "profiles", "many"))
        out.append(("ATLauncher", app / "ATLauncher" / "instances", "many"))
        out.append(("GDLauncher", app / "gdlauncher_carbon" / "data" / "instances", "many"))
    elif platform == "darwin":
        app = h / "Library" / "Application Support"
        out.append(("Minecraft Launcher", app / "minecraft", "game"))
        for n in ("PrismLauncher", "PolyMC", "MultiMC"):
            multi(n.replace("Launcher", " Launcher"), app / n)
        multi("MultiMC", Path("/Applications/MultiMC.app/Data"))
        for b in (app / "ModrinthApp", app / "com.modrinth.theseus"):
            out.append(("Modrinth", b / "profiles", "many"))
        out.append(("GDLauncher", app / "gdlauncher_carbon" / "data" / "instances", "many"))
    else:
        data = Path(env.get("XDG_DATA_HOME") or h / ".local" / "share")
        conf = Path(env.get("XDG_CONFIG_HOME") or h / ".config")
        flat = h / ".var" / "app"
        out.append(("Minecraft Launcher", h / ".minecraft", "game"))
        out.append(("Minecraft Launcher (Flatpak)", flat / "com.mojang.Minecraft" / ".minecraft", "game"))
        out.append(("Minecraft Launcher (Flatpak)", flat / "com.mojang.Minecraft" / "data" / "minecraft", "game"))
        for n in ("PrismLauncher", "PolyMC", "multimc", "MultiMC"):
            multi({"PrismLauncher": "Prism Launcher", "PolyMC": "PolyMC"}.get(n, "MultiMC"), data / n)
        multi("MultiMC", h / "MultiMC")
        multi("Prism Launcher (Flatpak)", flat / "org.prismlauncher.PrismLauncher" / "data" / "PrismLauncher")
        multi("PolyMC (Flatpak)", flat / "org.polymc.PolyMC" / "data" / "PolyMC")
        for b in (data / "ModrinthApp", conf / "com.modrinth.theseus", flat / "com.modrinth.ModrinthApp" / "data" / "ModrinthApp"):
            out.append(("Modrinth", b / "profiles", "many"))
        out.append(("ATLauncher", data / "atlauncher" / "instances", "many"))
        out.append(("GDLauncher", data / "gdlauncher_carbon" / "data" / "instances", "many"))
        out.append(("GDLauncher (Flatpak)", flat / "io.gdevs.GDLauncherCarbon" / "data" / "gdlauncher_carbon" / "data" / "instances", "many"))
    for b in (h / "curseforge", h / "Documents" / "curseforge", h / "Documents" / "Curse", h / "Twitch"):
        out.append(("CurseForge", b / "minecraft" / "Instances", "many"))
        out.append(("CurseForge", b / "Minecraft" / "Instances", "many"))
    return out


def _dirs(p):
    try:
        with os.scandir(p) as it:
            return sorted((Path(e.path) for e in it if e.is_dir()), key=lambda q: q.name.lower())
    except OSError:
        return []


def _instances_of(base):
    """The folder with the instances of Prism, PolyMC or MultiMC: the settings file can name another place."""
    base = Path(base)
    found = [base / "instances"]
    for cfg in ("prismlauncher.cfg", "polymc.cfg", "multimc.cfg"):
        try:
            text = (base / cfg).read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        m = re.search(r"^InstanceDir=(.+)$", text, re.M)
        if m:
            p = Path(m.group(1).strip().strip('"').replace("\\\\", "\\"))
            found.append(p if p.is_absolute() else base / p)
    return found


def _nice_name(inst):
    """What the launcher calls the instance (instance.cfg), else the name of its folder."""
    try:
        m = re.search(r"^name=(.+)$", (inst / "instance.cfg").read_text(encoding="utf-8", errors="replace"), re.M)
        if m and m.group(1).strip():
            return m.group(1).strip()
    except OSError:
        pass
    return inst.name


def game_dir(p):
    """The game folder at or directly inside p, or None."""
    p = Path(p)
    for q in (p, p / ".minecraft", p / "minecraft"):
        if (q / "saves").is_dir() or (q / "schematics").is_dir():
            return q
    return None


def worlds(game):
    out = []
    for w in _dirs(Path(game) / "saves"):
        try:
            t = (w / "level.dat").stat().st_mtime
        except OSError:
            continue
        out.append({"name": w.name, "path": str(w), "played": int(t)})
    out.sort(key=lambda w: -w["played"])
    return out


def describe_game(launcher, name, game):
    game = Path(game)
    ws = worlds(game)
    sch = game / "schematics"
    n = 0
    if sch.is_dir():
        for _, _, files in os.walk(sch):
            n += sum(f.lower().endswith(".nbt") for f in files)
            if n > 5000:
                break
    return {"launcher": launcher, "name": name, "path": str(game), "worlds": ws, "schematics": str(sch) if n else None, "schematicCount": n}


def locked(p, deep=2):
    """The first folder in p (p itself, or up to two levels down) that this user may not look into, or None"""
    try:
        L = sorted(q for q in Path(p).iterdir() if q.is_dir() and not q.is_symlink())
    except PermissionError:
        return str(p)
    except OSError:
        return None
    if not os.access(p, os.X_OK):
        return str(p)
    for q in L[:200] if deep else []:
        r = locked(q, deep - 1)
        if r:
            return r
    return None


def find_places(home=None, env=None, platform=None):
    """Every game folder with a world or a schematic in it, the last played one first."""
    home = home or Path.home()
    env = os.environ if env is None else env
    platform = platform or sys.platform
    out, seen = [], set()

    def add(launcher, name, p):
        g = game_dir(p)
        if not g:
            return
        try:
            key = os.path.realpath(g)
        except OSError:
            key = str(g)
        if key in seen:
            return
        seen.add(key)
        d = describe_game(launcher, name, g)
        if d["worlds"] or d["schematics"]:
            out.append(d)
    for launcher, base, kind in _roots(home, env, platform):
        try:
            if kind == "game":
                add(launcher, launcher, base)
            else:
                for folder in (_instances_of(base) if kind == "launcher" else [base]):
                    for inst in _dirs(folder):
                        add(launcher, _nice_name(inst), inst)
        except OSError:
            continue
    out.sort(key=lambda d: -max([w["played"] for w in d["worlds"]] or [0]))
    return out


def clean_path(text):
    """A path as people type or paste it: quotes, file:// and ~ are fine."""
    s = str(text or "").strip()
    if len(s) > 1 and s[0] == s[-1] and s[0] in "\"'":
        s = s[1:-1].strip()
    if s.lower().startswith("file://"):
        from urllib.parse import unquote, urlparse
        from urllib.request import url2pathname
        s = url2pathname(unquote(urlparse(s).path)) if os.name == "nt" else unquote(urlparse(s).path)
    return os.path.expandvars(os.path.expanduser(s)) if s else ""


def look(text):
    """What is at a path the player typed. {"places": [...]} to choose from, or {"path": p, "label": ...} to list at once.
    Raises ValueError with words for the player."""
    s = clean_path(text)
    if not s:
        raise ValueError("Type or paste the path of a world, a schematic (.nbt) or a Minecraft folder first.")
    p = Path(s)
    if not p.exists():
        raise ValueError("There is nothing at this place: " + s + "\nCheck the path. In your file manager you can usually copy it from the address bar.")
    p = p.resolve()
    if p.is_file():
        if p.suffix.lower() == ".nbt":
            return {"path": str(p), "label": p.name}
        if p.name.startswith("level.dat"):
            return {"path": str(p.parent), "label": p.parent.name}
        raise ValueError("This file is not a schematic. Create schematics end in .nbt; for a world, choose its folder.")
    if (p / "level.dat").exists():
        return {"path": str(p), "label": p.name}
    if p.name.lower() == "schematics" and not (p / "saves").is_dir():      # (it may have a folder "schematics" in it as well)
        return {"path": str(p), "label": p.name}
    g = game_dir(p)
    if g:
        d = describe_game("Your choice", _nice_name(p) if g != p else (p.parent.name if p.name in ("minecraft", ".minecraft") else p.name), g)
        if d["worlds"] or d["schematics"]:
            return {"places": [d]}
    if p.name.lower() == "saves":
        d = describe_game("Your choice", p.parent.name, p.parent)
        if d["worlds"]:
            return {"places": [d]}
    places = []
    for folder in [p] + _instances_of(p):
        for inst in _dirs(folder):
            q = game_dir(inst)
            if q and not any(x["path"] == str(q) for x in places):
                d = describe_game("Your choice", _nice_name(inst), q)
                if d["worlds"] or d["schematics"]:
                    places.append(d)
    if places:
        return {"places": places}
    for _, _, files in os.walk(p):
        if any(f.lower().endswith(".nbt") for f in files):
            return {"path": str(p), "label": p.name}
    shut = locked(p)
    if shut:
        raise ValueError("I am not allowed to read the folder %s.\nGive your user the right to read it, or copy it to another place and choose the copy." % shut)
    raise ValueError("I found no world and no schematic in this folder.\nA world is a folder with a file called level.dat in it. Schematics are files that end in .nbt, usually in the folder \"schematics\" of the game.")
