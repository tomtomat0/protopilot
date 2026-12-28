"""Puts the autopilot into the computer of an aircraft in a single-player world. Only when nobody has the world open, only after the player said yes,
and never without a copy of what was there before. Everything else (server, open world, schematic) goes by one file that is dragged onto the computer."""
import errno
import hashlib
import os
import re
import secrets
import shutil
import struct
import sys
import time
from contextlib import contextmanager
from pathlib import Path

from ppimport import app_output

from . import store

# what an earlier Protopilot on this computer knew about another aircraft (the same list as in ppimport/app_output.py)
OLD = ("aircraft.*", "craft.*", "frame.*", "fms_*.*", "lperf.*", "thrust.*", "resume.*", "apset.*", "tail.*", "hover_*.*")
DISK = app_output.DISK


class InstallError(ValueError):
    pass


def world_of(path):
    """The world folder a source belongs to, or None"""
    p = Path(os.path.realpath(str(path or "")))
    for q in [p] + list(p.parents):
        if (q / "level.dat").is_file():
            return q
    return None


# ------------------------------------------------------------------------------------------------ is the game using the world?
def in_use(world):
    """"free", "open" or "unknown". Minecraft holds a lock on session.lock as long as the world is open; this only asks, it does not take the lock."""
    p = Path(world) / "session.lock"
    if not p.exists():
        return "free"
    if os.name == "nt":      # there the lock also stops reading
        try:
            with open(p, "rb") as f:
                f.read(1)
            return "free"
        except PermissionError:
            return "open"
        except OSError:
            return "unknown"
    try:
        import fcntl
        mac = sys.platform == "darwin"
        ask = struct.pack("qqihh", 0, 0, 0, fcntl.F_WRLCK, 0) if mac else struct.pack("hhqqi4x", fcntl.F_WRLCK, 0, 0, 0, 0)
        with open(p, "rb") as f:
            r = fcntl.fcntl(f.fileno(), fcntl.F_GETLK, ask)
        kind = struct.unpack("qqihh", r)[3] if mac else struct.unpack("hhqqi4x", r)[0]
        return "free" if kind == fcntl.F_UNLCK else "open"
    except (ImportError, OSError, struct.error):
        return "unknown"


@contextmanager
def hold(world):
    """Takes the lock of the world as the game would, so that it cannot be opened while files are written"""
    p = Path(world) / "session.lock"
    if in_use(world) != "free":
        raise InstallError("The world is open in the game. Save and quit to the title screen first.")
    if not p.exists():
        yield
        return
    f = open(p, "r+b")
    try:
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.lockf(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as e:
            if e.errno in (errno.EACCES, errno.EAGAIN, errno.EDEADLK):
                raise InstallError("The world was opened in the game a moment ago. Save and quit to the title screen first.")
            raise InstallError("I cannot make sure that the world is closed, so I do not write into it. Take the one file instead.")
        yield
    finally:
        if os.name == "nt":
            try:
                import msvcrt
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
            except OSError:
                pass
        f.close()


# ------------------------------------------------------------------------------------------------ what would be written
def folder(world, computer):
    return Path(world) / "computercraft" / "computer" / str(int(computer))


OURS = ("fms.lua", "mcdu.lua", "setup.lua", "hover.lua", "hoverui.lua", "hoverlink.lua", "hoverparts.lua", "pp_vert.lua", "pp_airline.lua")


def others(files):
    """Programs of Protopilot that this aircraft does not need: they go when it was built into another kind, for the room. (Never pp_fuel.lua: that one is the player's own.)"""
    return tuple(n for n in OURS if n not in files)


def matches(name, patterns=OLD):
    import fnmatch
    return any(fnmatch.fnmatchcase(name, p) for p in patterns)


def plan(source, computer, files, old=OLD):
    """files: {name on the computer: bytes}. old: what is taken away (() = nothing, for a single file more). -> {"way": "direct"|"file", "why", ...}. Looks only."""
    if (source or {}).get("kind") != "sublevel":
        return {"way": "file", "why": "This is a schematic, so I do not know which computer in the game it will be."}
    w = world_of(source.get("path"))
    if not w:
        return {"way": "file", "why": "I cannot find the world this aircraft is in."}
    if computer is None:
        return {"way": "file", "world": w.name, "why": "The computer in this aircraft has no number yet. It gets one when you switch it on for the first time."}
    d = folder(w, computer)
    if d.is_symlink() or d.exists() and not d.is_dir():
        return {"way": "file", "world": w.name, "why": "The folder of the computer is not an ordinary folder, so I leave it alone."}
    new, keep = [], 0
    for n, b in sorted(files.items()):
        n = app_output.lua_name(n)
        p = d / n
        state = "new"
        if p.is_file():
            state = "same" if p.stat().st_size == len(b) and p.read_bytes() == b else "replace"
        new.append({"name": n, "size": len(b), "state": state})
    names = {x["name"] for x in new}
    drop = sorted(p.name for p in d.iterdir() if p.is_file() and matches(p.name, old) and p.name not in names) if d.is_dir() else []
    if d.is_dir():
        keep = sum(p.stat().st_size + 500 for p in d.rglob("*") if p.is_file() and str(p.relative_to(d)).replace(os.sep, "/") not in names and p.name not in drop)
    total = keep + sum(x["size"] + 500 for x in new)
    for n in ("log.old", "log.csv"):      # as the one file does: the old flight recording makes room (it stays in the backup)
        if total > DISK * 0.98 and (d / n).is_file() and n not in names and n not in drop:
            total -= (d / n).stat().st_size + 500
            drop = sorted(drop + [n])
    r = {"way": "direct", "world": w.name, "worldPath": str(w), "computer": int(computer), "folder": str(d), "files": new, "forget": drop, "old": old, "why": None, "exists": d.is_dir()}
    use = in_use(w)
    if total > DISK * 0.98:
        r.update(way="file", why="The computer in the game is too full: %d KB are needed and it holds %d KB.%s" % (total // 1000, DISK // 1000, _largest(d, names, drop)))
    elif use == "open":
        r.update(way="open", why="The world is open in the game right now. Save and quit to the title screen, then press CHECK AGAIN. Or take the one file: that works while you play.")
    elif use == "unknown":
        r.update(way="file", why="I cannot make sure that the world is closed, so I do not write into it.")
    elif not os.access(d if d.is_dir() else w, os.W_OK):
        r.update(way="file", why="I may not write into this world.")
    return r


def _largest(d, names, drop):
    """What to delete: the biggest files that would stay"""
    L = sorted(((p.stat().st_size, str(p.relative_to(d)).replace(os.sep, "/")) for p in d.rglob("*") if p.is_file()), reverse=True) if d.is_dir() else []
    L = ["%s (%d KB)" % (n, s // 1000) for s, n in L if s >= 5000 and n not in names and n not in drop][:4]
    return " Delete files on it that you do not need. The biggest are %s." % ", ".join(L) if L else ""


def backups():
    return store.home() / "backups"


def install(p, files):
    """Does what plan() said. -> {"folder", "backup": path or None}"""
    w = Path(p["worldPath"])
    if world_of(w) != Path(os.path.realpath(w)):
        raise InstallError("The world is not there any more.")
    d = folder(w, p["computer"])
    with hold(w):
        now = plan({"kind": "sublevel", "path": str(w)}, p["computer"], files, p.get("old", OLD))
        if {x["name"]: x["state"] for x in now.get("files", [])} != {x["name"]: x["state"] for x in p["files"]} or now.get("forget") != p["forget"]:
            raise InstallError("Something changed on the computer since I looked. Look at the list again.")
        back = None
        if d.is_dir() and any(d.iterdir()):
            back = backups() / ("%s - computer %d - %s-%s" % (app_output.safe_name(w.name), p["computer"], time.strftime("%Y-%m-%d %H.%M.%S"), secrets.token_hex(2)))
            try:
                back.parent.mkdir(parents=True, exist_ok=True)
                shutil.copytree(d, back / "computer", symlinks=True)
                (back / "from.txt").write_text(str(d), encoding="utf-8")
            except (OSError, shutil.Error) as e:
                raise InstallError("I could not make the backup in %s (%s), so nothing was changed. Is the disk full, or may I not write there? The one file works without it." % (back.parent, getattr(e, "strerror", None) or type(e).__name__))
            for q in d.rglob("*"):      # really all of it?
                if q.is_file() and not q.is_symlink() and _sum(q) != _sum(back / "computer" / q.relative_to(d)):
                    raise InstallError("The backup is not the same as the original, so nothing was changed. Is the disk full?")
        try:
            order = sorted(files, key=lambda n: (app_output.lua_name(n) == "startup.lua", n))      # the startup file last: half an install must not start
            tmp = []
            d.mkdir(parents=True, exist_ok=True)
            for n in order:
                q = d / app_output.lua_name(n)
                if d.resolve() not in q.parent.resolve().parents and q.parent.resolve() != d.resolve():
                    raise InstallError("A file would leave the folder of the computer: " + n)
                q.parent.mkdir(parents=True, exist_ok=True)
                t = q.with_name("." + q.name + ".part")
                t.write_bytes(files[n])
                tmp.append((t, q))
            for t, q in tmp:
                os.replace(t, q)
            for n in p["forget"]:
                (d / n).unlink(missing_ok=True)
        except (OSError, InstallError) as e:
            for t, _ in tmp:
                t.unlink(missing_ok=True)
            if back:
                _restore(back, d)
            raise InstallError("Writing did not work (%s). I put everything back as it was." % (e.strerror if isinstance(e, OSError) else e))
    return {"folder": str(d), "backup": str(back) if back else None}


def _sum(p):
    return hashlib.sha256(Path(p).read_bytes()).digest()


def _restore(back, d):
    """The folder becomes exactly the backup again"""
    aside = d.with_name(d.name + ".old-" + secrets.token_hex(3))
    if d.exists():
        os.rename(d, aside)
    shutil.copytree(back / "computer", d, symlinks=True)
    shutil.rmtree(aside, ignore_errors=True)


def undo(back):
    """Back to how the computer was before an install"""
    b = Path(os.path.realpath(back))
    if b.parent != Path(os.path.realpath(backups())) or not (b / "from.txt").is_file():
        raise InstallError("This is not one of my backups.")
    d = Path((b / "from.txt").read_text(encoding="utf-8"))
    w = world_of(d)
    if not w or not re.fullmatch(r"\d+", d.name) or d.parent != w / "computercraft" / "computer":
        raise InstallError("The world of this backup is not there any more. The files are in %s." % b)
    with hold(w):
        _restore(b, d)
    return {"folder": str(d)}
