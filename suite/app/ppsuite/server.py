"""The page of Protopilot Suite. Same protections as ppimport/app_server.py: only 127.0.0.1, a secret word in every address, Host and Origin are checked."""
import io
import json
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import threading
import webbrowser
from pathlib import Path
from urllib.parse import quote, unquote

from ppimport import air, app_find, app_output
from ppimport import app_server as base
from ppimport.app_jobs import Job
from ppimport.app_worker import explain
from ppimport.slim import slim

from . import APP, HERE, VERSION, after, bundle, example, flights, hoversim, install, landpage, settings, share, store, window

Say = base.Say
WEB = APP / "web"
TYPES = {".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".svg": "image/svg+xml"}
MAX_UP = 48 * 1024 * 1024
TEXTS = 3 * 1024 * 1024
MAX_LOG = 1536 * 1024 * 1024      # a flight recording: it is read in pieces and never as a whole
TAIL = 1500000


PID = "protopilot.pid"


def sweep():
    """Folders that an earlier start left behind (it was killed): only those with the mark of this program in them, and only when that program is gone"""
    try:
        L = list(Path(tempfile.gettempdir()).glob("protopilot-app-*"))
    except OSError:
        return
    for d in L:
        try:
            if d.is_symlink() or not (d / PID).is_file():
                continue
            pid = int((d / PID).read_text().strip())
            if os.name == "nt":      # (asking for a process there is no harmless question: only what is three days old)
                if time.time() - (d / PID).stat().st_mtime < 3 * 86400:
                    continue
            else:
                try:
                    os.kill(pid, 0)
                    continue
                except ProcessLookupError:
                    pass
        except (OSError, ValueError):
            continue
        shutil.rmtree(d, ignore_errors=True)


class App(landpage.Pages, base.App):
    def __init__(self, open_things=True):
        base.App.__init__(self, open_things)
        landpage.Pages.__init__(self)
        sweep()
        self.tmp = Path(tempfile.mkdtemp(prefix="protopilot-app-"))
        (self.tmp / PID).write_text(str(os.getpid()))
        self.plans, self.downloads = {}, {}
        self.ups, self.outs = {}, {}      # uploaded recordings {word: (name, path)}, results of the flight reader {job: (folder, its uploads, key)}

    def close(self):
        self.stop_all()
        self.close_lands()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self, task, replace):
        with self.lock:
            for j in self.jobs.values():
                if j.state == "running" and j.task["cmd"] in replace:
                    j.stop()
            old = [k for k, j in self.jobs.items() if j.state != "running" and j.task["cmd"] != "list"]
            for k in old[:-14]:
                del self.jobs[k]
            j = Job(task, "ppsuite.worker", [APP])
            self.jobs[j.id] = j
            return j

    # ---- 1 choose
    def do_places(self, q):
        know = store.prefs()
        P = know.get("pace") if isinstance(know.get("pace"), dict) else {}
        pace = max([v for v in P.values() if isinstance(v, (int, float))] or [0])      # seconds for one simulated flight on this computer
        return {"places": app_find.find_places(), "version": VERSION, "presets": settings.PRESETS, "theme": know.get("theme"), "pace": round(pace * settings.USUAL) or None}

    def do_airs(self, q):
        """The air of every world on this computer, to choose from: a schematic does not say where it will fly"""
        L = air.worlds(app_find.find_places())
        return {"mine": self.mine(), "worlds": [dict(w, own=bool(w["air"]), air=dict(w["air"] or air.usual(), name=w["name"]), at=air.shares(w["air"])) for w in L]}

    def mine(self):
        L = [air.clean(c) for c in store.airs()]
        return [{"name": c["name"], "air": c, "at": air.shares(air.flat(c))} for c in L if c]

    def do_airkeep(self, q):
        """Remembers a curve for every aircraft, or gives it another name"""
        c = air.clean(q.get("air"))
        if not c:
            raise Say("This curve cannot be used.")
        n = re.sub(r"[\x00-\x1f]", "", str(q.get("name") or "")).strip()[:60]
        store.airs(keep=c, name=n or None)
        return {"mine": self.mine()}

    def do_airdrop(self, q):
        """Forgets one. Aircraft that use it keep their copy"""
        store.airs(drop=str(q.get("name") or ""))
        return {"mine": self.mine()}

    def do_airset(self, q):
        """Gives a world on this computer the air of a curve (none: the usual one)"""
        w = next((w for p in app_find.find_places() for w in p["worlds"] if w["path"] == q.get("world")), None)
        if not w:
            raise Say("Choose a world from the list.")
        c = None
        if q.get("air") is not None:
            c = air.clean(q["air"])
            if not c:
                raise Say("This curve cannot be used.")
        try:
            air.put(w["path"], c)
        except ValueError as e:
            raise Say(str(e))
        except OSError:
            raise Say("I could not write into this world.")
        return dict(self.do_airs(q), open=install.in_use(w["path"]) == "open")

    def do_prefs(self, q):
        return store.prefs(theme=q.get("theme") if q.get("theme") in ("light", "dark") else None)

    def do_list(self, q):
        p = app_find.clean_path(q.get("path"))
        if not p or not Path(p).exists():
            raise Say("There is nothing at this place any more.")
        return {"job": self.start({"cmd": "list", "path": p}, ("list", "thumbs")).id}

    def do_thumbs(self, q):
        L = self.job(q.get("list"), "list")
        if L.state != "done":
            raise Say("The list is not ready yet.")
        S = L.result["sources"]
        todo = [(i, S[i]) for i in q.get("which") or [] if isinstance(i, int) and not isinstance(i, bool) and 0 <= i < len(S)]
        return {"job": self.start({"cmd": "thumbs", "sources": todo}, ("thumbs",)).id}

    def upload(self, name, data):
        """A schematic dropped on the page -> the path of a copy"""
        n = re.sub(r"[^\w .\-]", "_", Path(str(name).replace("\\", "/")).name)[:80].lstrip(".")
        if n.lower().endswith((".json", ".zip", ".jar")):      # not an aircraft: the air of a server
            try:
                c = air.from_file(n, data)
            except ValueError as e:
                raise Say(str(e))
            return {"air": c, "own": bool(air.flat(c)), "at": air.shares(c)}
        if not n.lower().endswith(".nbt"):
            raise Say("This is not a schematic. Create schematics end in .nbt.")
        if not data:
            raise Say("The file is empty.")
        d = self.tmp / secrets.token_hex(4)
        d.mkdir()
        (d / n).write_bytes(data)
        return {"path": str(d / n), "label": n}

    def do_job(self, q):
        j = self.job(q.get("job"))
        try:
            n = max(0, int(q.get("after") or 0))
        except (TypeError, ValueError):
            n = 0
        if j.state == "running" and n >= len(j.events):
            with j.changed:
                j.changed.wait(1.0)
        a = j.since(n)
        cmd = j.task["cmd"]
        if a["state"] == "done":
            r = j.result
            if cmd == "list":
                a["sources"] = [{k: s.get(k) for k in ("id", "kind", "name", "dim", "blocks", "size", "hint", "error", "world", "saved")} for s in r["sources"]]
            elif cmd == "open":
                a["view"], a["fix"], a["settings"] = r["view"], j.task["fix"], store.load(j.task["source"]).get("settings") or {}
                a["installed"] = (store.load(j.task["source"]).get("installed") or {}).get("when")
            elif cmd == "tune":
                a.update(view=r["view"], program=r["program"], limits=r["limits"], ok=r["ok"])
            elif cmd in ("landmap", "landsites"):
                a["result"] = r
            elif cmd == "after":
                a["result"] = r
                for w in self.outs.get(j.id, (None, (), None))[1]:      # read: the copies are not needed any more
                    self.unload(w)
        return a

    # ---- 2 and 3 look, correct, check
    def source(self, q):
        """The aircraft a request is about: from a list, or the one that is open"""
        if q.get("list"):
            L = self.job(q["list"], "list")
            i = q.get("index")
            if L.state != "done" or not isinstance(i, int) or isinstance(i, bool) or not 0 <= i < len(L.result["sources"]):
                raise Say("Choose an aircraft from the list first.")
            return L.result["sources"][i]
        return self.job(q.get("open"), "open").task["source"]

    def do_open(self, q):
        s = self.source(q)
        known = store.load(s)
        fix = store.clean_fix(q["fix"]) if "fix" in q else store.clean_fix(known.get("fix"))
        if "fix" in q:
            store.save(s, fix=fix)
        S = settings.clean(q.get("settings") or known.get("settings"))
        return {"job": self.start({"cmd": "open", "source": s, "fix": fix, "settings": S}, ("open", "thumbs", "tune")).id}

    # ---- 4 tune
    def do_tune(self, q):
        O = self.job(q.get("open"), "open")
        S = settings.clean(q.get("settings"))
        store.save(O.task["source"], settings=S)
        return {"job": self.start({"cmd": "tune", "source": O.task["source"], "fix": O.task["fix"], "settings": S, "name": str(q.get("name") or "")[:40], "flights": q.get("flights") is not False}, ("tune", "thumbs")).id}

    # ---- 5 install
    def files(self, j):
        """{name: bytes} for the computer in the aircraft"""
        r = j.result
        if r["program"] in ("plane", "both"):
            F = app_output.computer_files(r["files"])
            if "setup.lua" in F:      # (needed once, but it took 65 KB of the 1 MB for good: about 46 KB were left for all the aircraft learns and records, now 85)
                F["setup.lua"] = bundle.packed("setup.lua", F["setup.lua"])
            if r["program"] == "both":      # both programs would not fit as they are
                F.update({n: slim(p.read_bytes()) for n, p in hoversim.core().items()})
            for n in ("clone.lua",) + bundle.PARTS + (bundle.BOTH if r["program"] == "both" else ()):
                if n in F:
                    F[n] = bundle.packed(n, F[n])
            return F
        P = hoversim.program()
        if not P:
            raise Say("The flight program for this kind of aircraft is not in this download yet.")
        out = {n: p.read_bytes() for n, p in P.items()}
        out.update({app_output.lua_name(n): t.encode("utf-8") for n, t in r["files"].items()})
        return out

    def tuned(self, q):
        j = self.job(q.get("job"), "tune")
        if j.state != "done":
            raise Say("Do the test flights first (step 4).")
        return j

    def do_plan(self, q):
        j = self.tuned(q)
        F = self.files(j)
        p = install.plan(j.task["source"], j.result["view"].get("computer"), F, install.OLD + install.others(F))
        i = secrets.token_hex(8)
        self.plans = dict(list(self.plans.items())[-5:])
        self.plans[i] = (p, F, j)
        run = install.OLD + install.others(F)
        return {"plan": i, "kb": round(sum(map(len, F.values())) / 1000), "forgetLine": "rm " + " ".join(run), **{k: p.get(k) for k in ("way", "why", "world", "computer", "folder", "files", "forget", "exists")}}

    def do_install(self, q):
        """Writes into the world. Needs the plan the player saw and their yes."""
        if q.get("yes") is not True:
            raise Say("Nothing was written: press INSTALL and confirm.")
        got = self.plans.pop(str(q.get("plan")), None)
        if not got or got[0]["way"] != "direct":
            raise Say("Look at the list again first.")
        p, F, j = got
        try:
            r = install.install(p, F)
        except install.InstallError as e:
            raise Say(str(e))
        import time
        store.save(j.task["source"], installed={"when": time.strftime("%Y-%m-%d %H:%M"), "folder": r["folder"], "backup": r["backup"], "numbers": j.result["raw"]})
        return r

    def do_undo(self, q):
        try:
            return install.undo(str(q.get("backup") or ""))
        except install.InstallError as e:
            raise Say(str(e))

    def do_onefile(self, q):
        """One file for the player to drag into the game: to download, or saved in a folder"""
        j = self.tuned(q)
        F = self.files(j)
        name = j.result["view"]["name"]
        data = bundle.make(name, F, install.OLD + install.others(F))
        if len(data) > app_output.UPLOAD_MAX:
            raise Say("The file is too big for the game (%d KB, it takes 512)." % (len(data) // 1000))
        store.save(j.task["source"], tuned={"numbers": j.result["raw"]})
        if q.get("folder"):
            d = app_output.default_place(name)
            try:
                d = app_output.check(d)
                d.mkdir(parents=True)
                (d / "protopilot.lua").write_bytes(data)
            except (OSError, app_output.OutputError) as e:
                raise Say("The folder could not be written: %s" % e)
            i = secrets.token_hex(6)
            self.saved[i] = d
            return {"path": str(d / "protopilot.lua"), "saved": i, "canOpen": self.open_things, "kb": round(len(data) / 1000)}
        i = secrets.token_urlsafe(9)
        self.downloads = {i: ("protopilot.lua", data)}
        return {"get": "get/" + i, "name": "protopilot.lua", "kb": round(len(data) / 1000)}

    def do_run(self, q):      # belongs to the old page
        raise Say("Unknown request", 404)

    do_save = do_pictures = do_run

    def do_show(self, q):
        return super().do_open(q)

    # ---- 6 after the flight
    def uplog(self, name, n, read):
        """One file of the autopilot, of any size, straight to the disk -> a word for it"""
        name = re.sub(r"\s*\(\d+\)(?=\.)", "", str(name).replace("\\", "/").split("/")[-1].lower())      # "log (1).csv" is log.csv
        if not name.endswith(".csv") and name not in after.WANT:
            return {"skip": name}
        if n > shutil.disk_usage(self.tmp).free * 0.4:
            raise Say("There is not enough room on this computer to read this recording.")
        w = secrets.token_hex(8)
        p = self.tmp / ("up-" + w)
        try:
            with open(p, "wb") as f:
                while n > 0:
                    b = read(min(n, 1 << 20))
                    if not b:
                        raise ConnectionError("the page went away")
                    f.write(b)
                    n -= len(b)
        except BaseException:
            p.unlink(missing_ok=True)
            raise
        for old in list(self.ups)[:-30]:
            self.unload(old)
        self.ups[w] = (name, p)
        return {"up": w}

    def unload(self, w):
        hit = self.ups.pop(w, None)
        if hit:
            hit[1].unlink(missing_ok=True)

    def shelf(self, s):
        """Under which key the flights of the open aircraft are remembered. A schematic that was only dropped on the page has no place of its own"""
        p = str(s.task["source"].get("path") or "") if s else ""
        return store.key(s.task["source"]) if s and not p.startswith(str(self.tmp)) else None

    def do_after(self, q):
        F, logs, used, s = {}, [], [], None
        if q.get("open"):
            s = self.job(q["open"], "open")

        def tail(p):
            with open(p, "rb") as f:
                f.seek(max(0, os.path.getsize(p) - TAIL))
                return f.read().decode("utf-8", "replace")
        if isinstance(q.get("up"), list) or isinstance(q.get("files"), dict):
            for w in (q.get("up") or [])[:20] if isinstance(q.get("up"), list) else []:
                hit = self.ups.get(str(w))
                if hit:
                    used.append(str(w))
                    if hit[0].endswith(".csv") or hit[0] == "log.old":
                        logs.append(str(hit[1]))
                    else:
                        F[hit[0]] = tail(hit[1])
            for n, t in list((q.get("files") or {}).items())[:20]:
                n = str(n).replace("\\", "/").split("/")[-1].lower()
                if n in after.WANT and isinstance(t, str):
                    if n in ("log.csv", "log.old"):
                        w = self.uplog(n, len(t.encode("utf-8", "replace")), io.BytesIO(t.encode("utf-8", "replace")).read)["up"]
                        used.append(w)
                        logs.append(str(self.ups[w][1]))
                    else:
                        F[n] = t[-TAIL:]
        elif s:
            w = install.world_of(s.task["source"].get("path"))
            c = s.result["view"].get("computer") if s.state == "done" else None
            if not w or c is None:
                raise Say("I cannot read the computer of this aircraft from here. Drag its files onto this page instead. " + after.FILES)
            d = install.folder(w, c)
            for n in after.WANT:      # only reading: this is fine while the world is open
                try:
                    p = d / n
                    if p.is_file() and not p.is_symlink():
                        if n in ("log.csv", "log.old"):
                            logs.append(str(p))
                        else:
                            F[n] = tail(p)
                except OSError:
                    pass
        if not F and not logs:
            raise Say("There is no flight recording on this computer yet. " + after.SWITCH + " Fly once, then come back.")
        known = store.load(s.task["source"]) if s else {}
        t = self.jobs.get(str(q.get("tuned")))
        exp = t.result["raw"] if t and t.task["cmd"] == "tune" and t.state == "done" else (known.get("installed") or {}).get("numbers") or (known.get("tuned") or {}).get("numbers") or {}
        out = self.tmp / ("flights-" + secrets.token_hex(6))
        out.mkdir()
        key = self.shelf(s)
        j = self.start({"cmd": "after", "files": F, "logs": logs, "out": str(out), "key": key, "expected": exp}, ("after",))
        for i in [i for i, k in self.jobs.items() if i in self.outs and k.state != "running"][:-2]:
            shutil.rmtree(self.outs.pop(i)[0], ignore_errors=True)
        self.outs[j.id] = (out, used, key)
        return {"job": j.id}

    def do_example(self, q):
        """Six flights made of numbers, to see what this step does before the first flight"""
        return self.do_after({"files": example.files()})

    def do_flights(self, q):
        """What the program remembers about the flights of the open aircraft"""
        return flights.shown(self.shelf(self.job(q.get("open"), "open")))

    def do_forget(self, q):
        if q.get("yes") is not True:
            raise Say("Nothing was forgotten.")
        return {"flights": flights.forget(self.shelf(self.job(q.get("open"), "open")))}

    def one(self, q):
        """-> the debriefing and the data of one flight"""
        o = self.outs.get(str(q.get("job")))
        places = [o[0]] if o else []
        key = o[2] if o else self.shelf(self.job(q["open"], "open")) if q.get("open") else None
        if key:
            places.append(flights.shelf(key))
        r, d = flights.load(places, q.get("id"))
        if not d:
            raise Say("This flight is no longer known. Read the recording again.", 404)
        return r, d

    def do_flight(self, q):
        r, d = self.one(q)
        return {"report": r, "data": d}

    def do_export(self, q):
        """One flight as a page that needs nothing else"""
        r, d = self.one(q)
        data = share.page(r, d, WEB).encode("utf-8")
        i = secrets.token_urlsafe(9)
        name = share.file_name(r)
        self.downloads = {i: (name, data)}
        return {"get": "get/" + i, "name": name, "kb": round(len(data) / 1000)}

    def do_quit(self, q):
        threading.Timer(0.3, self.server.shutdown).start()
        return {}


class Handler(base.Handler):
    server_version = "Protopilot"

    def do_GET(self):
        rest = self.allowed()
        if rest is None:
            return
        if rest.startswith("get/"):
            hit = self.app.downloads.get(rest[4:])
            if hit:
                self.send_response(200)
                for k, v in (("Content-Type", "application/octet-stream"), ("Content-Length", str(len(hit[1]))), ("Content-Disposition", "attachment; filename*=UTF-8''" + quote(hit[0])), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff")):
                    self.send_header(k, v)
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(hit[1])
                return
        if rest == "manual.html":      # one file with its pictures, styles and script inside: it may use these, and nothing else
            p = next((d / "Manual.html" for d in (APP, APP.parent.parent) if (d / "Manual.html").is_file()), None)
            b = p.read_bytes() if p else b"The manual is missing. Unpack the whole download again."
            self.send_response(200 if p else 404)
            for k, v in (("Content-Type", ("text/html" if p else "text/plain") + "; charset=utf-8"), ("Content-Length", str(len(b))), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"), ("Referrer-Policy", "no-referrer"),
                         ("Content-Security-Policy", "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; form-action 'none'; frame-ancestors 'none'; base-uri 'none'"), ("Cross-Origin-Resource-Policy", "same-origin")):
                self.send_header(k, v)
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(b)
            return
        name = rest or "index.html"
        p = WEB / name
        if not re.fullmatch(r"[a-z0-9_\-]+\.(html|js|css|svg)", name) or not p.is_file() or rest == "" and not self.path.split("?")[0].endswith("/"):
            self.reply(404, b"Not here", "text/plain")
            return
        data = p.read_bytes()
        t = store.prefs().get("theme") if name == "index.html" else None
        self.reply(200, data.replace(b'<html lang="en">', b'<html lang="en" data-theme="%s">' % t.encode()) if t in ("light", "dark") else data, TYPES[p.suffix])      # (at once in the right colours)

    do_HEAD = do_GET

    def do_POST(self):
        rest = self.allowed()
        if rest is None:
            return
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = -1
        kind = self.headers.get("Content-Type") or ""
        up, log = rest in ("upload", "uplog"), rest == "uplog"
        most = MAX_LOG if log else MAX_UP if up else TEXTS * 2
        if not 0 <= n <= most or not (up and kind == "application/octet-stream" or rest.startswith("api/") and kind.startswith("application/json")):
            self.close_connection = True
            self.reply(400, {"error": "This file is too big." if up and n > most else "Bad request"})
            return
        try:
            if log:
                self.reply(200, self.app.uplog(unquote(self.headers.get("X-Name") or ""), n, self.rfile.read))
                return
            data = self.rfile.read(n)
            if up:
                self.reply(200, self.app.upload(unquote(self.headers.get("X-Name") or ""), data))
                return
            q = json.loads(data or b"{}")
            if not isinstance(q, dict):
                raise ValueError("Bad request")
            self.reply(200, self.app.api(rest[4:], q))
        except Say as e:
            if log:      # (the rest of the file was not read)
                self.close_connection = True
            self.reply(e.code, dict(e.more, error=str(e)))
        except app_output.OutputError as e:
            self.reply(400, {"error": str(e)})
        except (BrokenPipeError, ConnectionError):
            self.close_connection = True
        except Exception as e:      # the program keeps running whatever happens
            self.reply(500, {"error": explain(e)})


def make(open_things=True, port=0):
    app = App(open_things)
    server = base.Server(("127.0.0.1", port), type("H", (Handler,), {"app": app}))
    app.server = server
    return app, server, "http://127.0.0.1:%d/%s/" % (server.server_address[1], app.token)


def show(url, server, w):
    """The page in a window of its own; when it is closed, the program ends. Without any browser that can do that: a tab, and it says so"""
    if not os.environ.get("PROTOPILOT_TAB") and w.open(url):
        w.wait()
        server.shutdown()
        return
    if not webbrowser.open(url):
        tell("Protopilot runs, but found no browser to show its page. Open this address yourself:\n\n" + url)


def tell(text):
    """Started by a double click there is no black window to read: then a message on the screen"""
    try:
        print(text, flush=True)
        if sys.stdout and sys.stdout.isatty():
            return
    except (OSError, ValueError, AttributeError):      # started without a window: there is no place to write to
        pass
    if os.name == "nt":
        import ctypes
        ctypes.windll.user32.MessageBoxW(None, text, "Protopilot", 0x40)
    else:
        for c in (["zenity", "--info", "--title=Protopilot", "--no-markup", "--text=" + text], ["kdialog", "--title", "Protopilot", "--msgbox", text], ["notify-send", "Protopilot", text]):
            if shutil.which(c[0]):
                subprocess.Popen(c, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return


def serve(browser=True, port=0):
    try:
        app, server, url = make(browser, port)
    except OSError as e:
        tell("The page could not be opened%s: %s. %s" % (" on port %d" % port if port else "", e.strerror or e, "Leave out --port, then I take a free one." if port else "Is another program blocking it?"))
        return 1
    def say(t):
        try:
            print(t, flush=True)
        except (OSError, ValueError, AttributeError):      # started without a window: there is no place to write to
            pass
    say("Protopilot runs. Its page:\n\n    %s\n\nDoes no window open? Copy this address into your browser. To end the program: close its window, or press Ctrl+C here." % url)
    w = window.Window()
    if browser:
        threading.Thread(target=show, args=(url, server, w), daemon=True).start()

    def ended(*_):
        raise KeyboardInterrupt
    for name in ("SIGTERM", "SIGHUP", "SIGBREAK"):
        if hasattr(signal, name):
            signal.signal(getattr(signal, name), ended)
    try:
        server.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        w.close()
        app.close()
        server.server_close()
        say("Protopilot has ended.")
    return 0
