"""Writes the finished folder. Never into a world or a game folder, never over something that is already there."""
import os
import re
import secrets
import shutil
from pathlib import Path

from . import app_report
from .slim import slim

ROOT = Path(__file__).resolve().parent.parent
PROGRAMS = ("fms.lua", "mcdu.lua", "setup.lua", "startup.lua")
# the add-ons (radio link, timetable, voice, head-up display): installed with the rest when the download has them
ADDONS = ("pp_radio.lua", "pp_link.lua", "pp_airline.lua", "pp_voice.lua", "pp_voice.dat", "pp_hud.lua", "clone.lua")
PARTS_DIR = "for the computer in the plane"
UPLOAD_MAX = 512 * 1024      # CC: Tweaked takes no more than this in one go, all files together (its setting upload_max_size)
DISK = 1000000               # and a computer holds this much (computer_space_limit)
# what an earlier Protopilot on the same computer learned about the plane it was on
OLD = ("aircraft.*", "frame.*", "fms_*.*", "lperf.*", "thrust.*", "resume.*", "apset.*")


class OutputError(ValueError):
    """What is wrong with the place, in words for the player; .better = a place that would do"""

    def __init__(self, text, better=None):
        super().__init__(text)
        self.better = better


def program_dir():
    """The Lua programs: in a download next to this program, in the project in src/ (the same order as in tune_sim.py: what was tuned is what is saved)"""
    for d in (ROOT / "protopilot", ROOT.parent / "src", ROOT.parent / "protopilot"):
        if all((d / f).is_file() for f in PROGRAMS):
            return d
    raise OutputError("The autopilot programs (%s) are missing. Unpack the whole download again." % ", ".join(PROGRAMS))


def guide_file():
    """The manual, if it is there"""
    for d in (program_dir(), ROOT.parent):
        if (d / "Manual.html").is_file():
            return d / "Manual.html"
    return None


def forbidden(path):
    """Why nothing may be written here, or None. Looks through links: the real place counts."""
    p = Path(os.path.realpath(path))
    for q in [p] + list(p.parents):
        n = q.name.lower()
        try:
            world = (q / "level.dat").exists()
            game = n in (".minecraft", "saves") or (q / "saves").is_dir() and ((q / "options.txt").exists() or (q / "mods").is_dir() or (q / "versions").is_dir())
        except OSError:
            world = game = False
        if world or game:
            return ("This place is inside %s (%s). This program never writes there, so that it cannot damage a world or the game.\n"
                    "Choose another place, for example your desktop. INSTALL.txt then says how the files get into the game." % ("a Minecraft world" if world or n == "saves" else "a Minecraft folder", q))
    return None


def safe_name(s):
    s = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "", str(s)).strip(" .")
    s = re.sub(r"\s+", " ", s)[:60].strip(" .")
    return s if s and not re.fullmatch(r"(?i)con|prn|aux|nul|com\d|lpt\d", s) else "Aircraft"


def free(path):
    """This path, or the first of  path (2), path (3) ...  that does not exist"""
    p, n = Path(path), 2
    while os.path.lexists(p):
        p = Path(path).with_name("%s (%d)" % (Path(path).name, n))
        n += 1
    return p


def default_place(name):
    base = ROOT.parent if ROOT.name == "engine" else ROOT      # (beside the start file, not hidden among the parts of the program)
    if forbidden(base) or not os.access(base, os.W_OK):
        base = Path.home() / "Desktop"
        if not base.is_dir() or forbidden(base):
            base = Path.home()
    return free(base / ("Protopilot for " + safe_name(name)))


def check(path):
    """The place as a Path, or OutputError"""
    s = os.path.expandvars(os.path.expanduser(str(path or "").strip().strip("\"'")))
    if not s:
        raise OutputError("Say where to save: the path of a folder that does not exist yet.")
    p = Path(s)
    if not p.is_absolute():
        p = Path.cwd() / p
    p = Path(os.path.normpath(p))
    why = forbidden(p)
    if why:
        raise OutputError(why)
    if os.path.lexists(p) and not (p.is_dir() and not p.is_symlink() and not any(p.iterdir())):
        raise OutputError("There is already something at this place: %s\nI do not overwrite it. Take another name." % p, better=str(free(p)))
    q = p.parent
    while not q.exists():
        q = q.parent
    if not q.is_dir() or not os.access(q, os.W_OK):
        raise OutputError("I may not write at this place: %s\nChoose another one, for example your desktop." % q)
    return p


def lua_name(n):
    """'/air/x.json' -> 'air/x.json'; nothing may leave the folder"""
    parts = [q for q in str(n).replace("\\", "/").split("/") if q not in ("", ".")]
    if not parts or any(q == ".." or re.search(r'[<>:"|?*\x00-\x1f]', q) for q in parts):
        raise OutputError("The tuning made a file with a name I cannot use: %r" % n)
    return "/".join(parts)


def computer_files(files):
    """{name: bytes}: everything for the ComputerCraft computer"""
    out = {}
    d = program_dir()
    for f in PROGRAMS + ADDONS:
        if f in PROGRAMS or (d / f).is_file():
            t = (d / f).read_bytes()
            out[f] = slim(t) if f.endswith(".lua") else t      # the same program without comments: the computer's disk is small
    for n, t in (files or {}).items():
        out[lua_name(n)] = t.encode("utf-8") if isinstance(t, str) else bytes(t)
    return out


def rounds(files):
    """In which groups the files can be dragged onto the computer. The startup file and the plane's own file come last."""
    order = sorted((n for n in files if "/" not in n), key=lambda n: (n == "startup.lua", n == "aircraft.txt", -len(files[n])))
    out, room = [], 0
    for n in order:
        s = len(files[n])
        if not out or s >= room:
            out.append([])
            room = UPLOAD_MAX - 2048
        out[-1].append(n)
        room -= s
    return out


def install_text(view, files):
    """INSTALL.txt. Says what src/startup.lua and src/setup.lua really do: with a ready /aircraft.txt (check = true) it only looks at the nose and the flaps once."""
    R, sub = rounds(files), sorted({n.split("/")[0] for n in files if "/" in n})
    num, src = view.get("computer"), view.get("source") or {}
    world = None
    if src.get("kind") == "sublevel":
        q = Path(str(src.get("path") or ""))
        for w in [q] + list(q.parents):
            if w.parent.name.lower() == "saves":
                world = w.name
    ready = view.get("ready")
    run = next((n["value"] for n in view.get("numbers") or [] if n["key"] == "firstFlightRunway"), None)
    L = ["PROTOPILOT FOR " + view["name"].upper(), "=" * (15 + len(view["name"])), ""]
    if view["verdict"]["level"] == "bad":
        L += ["STOP: this plane is NOT READY TO FLY YET. Read report.html first, change the plane in the game, then run", "Protopilot Import again. You can install the files already, but do not take off.", ""]
    L += ["What you need on the plane, touching each other or joined by wired modems: a computer (best an ADVANCED one, golden), a PERIPHERAL ROUTER and", "a REDSTONE ROUTER, both facing the same way. It has to be the same plane, built the same way, as the one you picked.", "",
          "Everything for the computer is in the folder \"%s\"." % PARTS_DIR, "Take ONE of the two ways. Drag and drop always works, also on a server.", "", "",
          "WAY 1: DRAG AND DROP (while you play; the only way on a server)", "-" * 63, "",
          "1. Park the plane. Right-click the computer in it%s. You should see a line that begins with  >" % (" (the one that touches both routers)" if view.get("computers", 0) > 1 else ""),
          "   Is Protopilot running on it already? Hold Ctrl+T until it says \"Protopilot has stopped.\"",
          "2. Was Protopilot on this computer before? Type this line and press Enter, so that it forgets the old plane:",
          "      rm " + " ".join(OLD),
          "   (Saved runways stay. \"No matching files\" is fine.)",
          "3. Drag the files from the folder onto the window of the game, in %d rounds. The game takes no more than 512 KB at once," % len(R),
          "   all four programs together are refused (\"Your files are too large\"):"]
    for i, g in enumerate(R):
        L.append("      Round %d:  %s" % (i + 1, ", ".join(g)))
    L += ["   Wait after each round until the  >  is back. Does it ask \"Overwrite? (yes/no)\"? Type  yes"]
    for d in sub:
        L += ["   Then type  mkdir %s  and  cd %s , drag the files from the folder \"%s\", and type  cd /" % (d, d, d)]
    L += ["4. Hold Ctrl+R until the computer restarts.", "", "",
          "WAY 2: COPY THE FILES (only in single player, only while the world is closed)", "-" * 76, "",
          "1. In the game: Save and Quit to Title. While the world is open, the game does not notice the files or mixes them up.",
          "2. Every computer has a number and a folder with that number:",
          "      <your Minecraft folder>/saves/%s/computercraft/computer/%s" % (world or "<world>", num if num is not None else "<number>")]
    if num is not None:
        L += ["   The save says that the computer in this plane has the number %d. To be sure, type  id  on it in the game." % num]
    else:
        L += ["   To find the number: right-click the computer in the game and type  id"]
    L += ["   No folder with this number? Then the computer was never used: make the folder yourself, or take way 1.",
          "3. Was Protopilot on this computer before? Delete these files there, if you see them: %s" % ", ".join(("aircraft.txt", "frame.txt", "fms_learn.txt", "fms_cfg.txt", "fms_perf.txt", "lperf.txt", "thrust.txt", "resume.txt", "apset.txt")),
          "4. Copy everything that is IN the folder \"%s\" there (not the folder itself)." % PARTS_DIR,
          "5. Open the world. Right-click the computer. Is it on already, hold Ctrl+R until it restarts.", "", ""]
    if ready:
        L += ["WHAT YOU SEE THEN", "-" * 17, "",
              "The computer already knows how your plane is built. Only one thing nobody has seen yet: how its flaps move. A flap that",
              "moves the wrong way can crash the plane, so a short check starts by itself (about a minute, only once):", "",
              "1. Park on flat ground with free space ahead. Engines with fuel, flap bearings with power (turning shafts).",
              "2. Right-click the computer. It looks if all parts are where the file says. \"The file does not fit this plane\" means that",
              "   the plane was changed since the import, or that the computer stands in another place: import it again.",
              "3. Tap PUSH. The engines push for a moment, to see where the nose is.",
              "4. It moves the flaps in up to three groups: NOSE UP, ROLL RIGHT, NOSE RIGHT. The drawing shows what you should see. Look at",
              "   the plane from outside, then tap ALL RIGHT, or what else you saw. It corrects flaps that move the wrong way by itself.",
              "5. It restarts, and the autopilot is there. What was tuned for your plane is kept.",
              "To do the check again: hold Ctrl+T until Protopilot stops, type  setup check", ""]
    else:
        L += ["WHAT YOU SEE THEN", "-" * 17, "",
              "The setup starts by itself, because not everything about the plane could be read from its blocks. It takes about two",
              "minutes: it finds the parts, pushes the engines for a moment, moves the flaps and asks if that looks right.",
              "Park on flat ground with free space ahead, engines with fuel, flap bearings with power (turning shafts).",
              "Look closely at the flaps: a wrong answer there can crash the plane.", ""]
    L += ["THE FIRST FLIGHT", "-" * 16, "",
          "1. Stand at the start of your runway, looking along it: SAVE RUNWAY, set the Length with - and +, SAVE.",
          "   " + ("It needs at least %s blocks for the first flight, and longer is better." % run if run else "Use the longest runway you have."),
          "2. ROUND TRIP FROM HERE, then TAKE OFF twice. It takes off, flies round and lands by itself.",
          "3. On its first long straight stretch it makes small movements for half a minute: it measures how it answers. That is normal.", ""]
    if view.get("later"):
        L += ["What this program could not know, and the plane measures in the game:"]
        L += ["  - " + u["what"] + (": " + u["why"] if u["why"] else "") for u in view["later"]] + [""]
    L += ["Built something different on the plane? Run Protopilot Import again, or type  setup  on the computer."]
    if any(n == "Manual.html" for n in view.get("extra", [])):
        L += ["Everything about flying is in Manual.html: double-click it."]
    return "\n".join(L) + "\n"


def save(path, view, files):
    """Writes the folder and gives its path back. First under another name, so that there is never half a folder."""
    p = check(path)
    cf = computer_files(files)
    total = sum(len(b) + 500 for b in cf.values())
    guide = guide_file()
    view = dict(view, extra=["Manual.html"] if guide else [])
    tmp = p.with_name("." + p.name[:40] + "." + secrets.token_hex(4) + ".part")
    try:
        (tmp / PARTS_DIR).mkdir(parents=True)
        for n, b in cf.items():
            q = tmp / PARTS_DIR / n
            q.parent.mkdir(parents=True, exist_ok=True)
            q.write_bytes(b)
        text = install_text(view, cf)
        if total > DISK * 0.95:
            text += "\nNOTE: the files need %d KB. A computer holds %d KB unless the server allows more.\n" % (total // 1000, DISK // 1000)
        (tmp / "INSTALL.txt").write_bytes(text.replace("\n", "\r\n").encode("utf-8"))
        (tmp / "report.txt").write_text(app_report.text(view), encoding="utf-8", newline="\r\n")
        (tmp / "report.html").write_text(app_report.html(view), encoding="utf-8")
        if guide:
            shutil.copyfile(guide, tmp / "Manual.html")
        if p.is_dir():
            p.rmdir()      # it was empty; fails if something came in meanwhile
        elif os.path.lexists(p):
            raise OutputError("There is already something at this place: %s" % p, better=str(free(p)))
        os.rename(tmp, p)
    except OSError as e:
        shutil.rmtree(tmp, ignore_errors=True)
        raise OutputError("The folder could not be written: %s" % (e.strerror or e))
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    return p
