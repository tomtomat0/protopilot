"""A Lua for the simulated flights without installing one. Whoever plays with CC: Tweaked has everything already: the launcher brought a Java, and the
mod carries a complete Lua engine (Cobalt) in its jar. Nothing is downloaded; the engine is copied into the program's own folder, the game is only read."""
import glob, json, os, shutil, subprocess, sys, zipfile
from pathlib import Path

from . import app_find

HERE = os.path.dirname(os.path.abspath(__file__))
RUN = os.path.join(HERE, "lua", "java")      # PPLua.class: starts a script with the engine (source beside it)
FLAGS = ["-XX:+UseSerialGC", "-Xms64m", "-Xmx700m", "-XX:-UsePerfData"]


def data():
    if os.environ.get("PROTOPILOT_DATA"):
        return Path(os.environ["PROTOPILOT_DATA"])
    h = Path.home()
    if sys.platform.startswith("win"):
        return Path(os.environ.get("LOCALAPPDATA") or h / "AppData" / "Local") / "Protopilot"
    if sys.platform == "darwin":
        return h / "Library" / "Application Support" / "Protopilot"
    return Path(os.environ.get("XDG_DATA_HOME") or h / ".local" / "share") / "protopilot"


def _quiet():
    return {"creationflags": 0x08000000} if os.name == "nt" else {}


def javas(home=None, env=None, platform=None):
    """Every Java that may be here: the usual one, those of the launchers, those installed for all programs."""
    h, env, pl = Path(home or Path.home()), os.environ if env is None else env, platform or sys.platform
    exe = "java.exe" if pl.startswith("win") else "java"
    bases = []
    for name, base, kind in app_find._roots(h, env, pl):
        b = Path(base)
        bases += [b / "java", b / "runtime"] if kind != "many" else [b.parent / "meta" / "java_versions", b.parent / "Install" / "runtime", b.parent / "runtimes" / "minecraft", b.parent / "java"]
    if pl.startswith("win"):
        loc = Path(env.get("LOCALAPPDATA") or h / "AppData" / "Local")
        bases += [Path(p) for p in glob.glob(glob.escape(str(loc / "Packages")) + "/Microsoft.4297127D64EC6*/LocalCache/Local/runtime")]
        for pf in (env.get("ProgramFiles", "C:\\Program Files"), env.get("ProgramFiles(x86)", "C:\\Program Files (x86)")):
            bases += [Path(pf) / n for n in ("Minecraft Launcher/runtime", "Java", "Eclipse Adoptium", "Microsoft", "Zulu", "BellSoft", "Amazon Corretto")]
    elif pl == "darwin":
        bases.append(Path("/Library/Java/JavaVirtualMachines"))
    else:
        bases.append(Path("/usr/lib/jvm"))
    out = [os.path.join(env["JAVA_HOME"], "bin", exe)] if env.get("JAVA_HOME") else []
    if shutil.which("java"):
        out.append(shutil.which("java"))
    for b in bases:
        if b.is_dir():
            for deep in ("*", "*/*/*", "*/*", "*/*/*/*"):      # <base>/21/bin/java, <base>/java-runtime-delta/windows-x64/java-runtime-delta/bin/java
                for tail in ("bin", "Contents/Home/bin", "jre.bundle/Contents/Home/bin"):
                    out += sorted(glob.glob(os.path.join(glob.escape(str(b)), deep, tail, exe)), reverse=True)
    seen, res = set(), []
    for p in out:
        q = os.path.realpath(p)
        if q not in seen and os.path.isfile(p):
            seen.add(q)
            res.append(p)
    return res


def engines(games=None):
    """The Lua engines inside the CC: Tweaked jars of all games on this computer: (version, jar, name inside)"""
    if games is None:
        games = [p["path"] for p in app_find.find_places()]
    out = []
    for g in games:
        for jar in glob.glob(os.path.join(glob.escape(str(g)), "mods", "*[cC][cC]*[tT]weaked*.jar")):
            try:
                with zipfile.ZipFile(jar) as z:
                    for n in z.namelist():
                        b = n.rsplit("/", 1)[-1]
                        if b.startswith("cobalt-") and b.endswith(".jar"):
                            v = tuple(int(x) for x in b[7:-4].split(".") if x.isdigit())
                            out.append((v, jar, n))
            except (OSError, zipfile.BadZipFile):
                continue
    return sorted(out, reverse=True)


def works(cmd):
    try:
        v = subprocess.run(cmd, capture_output=True, text=True, timeout=20, stdin=subprocess.DEVNULL, **_quiet())
    except (OSError, subprocess.SubprocessError):
        return False
    return v.returncode == 0 and "PPLua" in v.stdout


def command(java, jar):
    return [java, *FLAGS, "-cp", os.pathsep.join([jar, RUN]), "PPLua"]


def find(games=None, fresh=False):
    """The command that runs a Lua script this way, or None. What was found is remembered."""
    if not os.path.isfile(os.path.join(RUN, "PPLua.class")):
        return None
    note = data() / "engine" / "java.json"
    if not fresh:
        try:
            d = json.loads(note.read_text(encoding="utf-8"))
            if os.path.isfile(d["java"]) and os.path.isfile(d["jar"]):
                return command(d["java"], d["jar"])
        except (OSError, ValueError, KeyError, TypeError):
            pass
    js = None
    for v, jar, inside in engines(games)[:4]:
        to = data() / "engine" / inside.rsplit("/", 1)[-1]
        try:
            to.parent.mkdir(parents=True, exist_ok=True)
            with zipfile.ZipFile(jar) as z:
                b = z.read(inside)
            if not to.is_file() or to.stat().st_size != len(b):
                to.write_bytes(b)
        except (OSError, zipfile.BadZipFile, KeyError):
            continue
        js = javas() if js is None else js
        for j in js:
            if works(command(j, str(to))):
                try:
                    note.write_text(json.dumps({"java": j, "jar": str(to)}), encoding="utf-8")
                except OSError:
                    pass
                return command(j, str(to))
    return None
