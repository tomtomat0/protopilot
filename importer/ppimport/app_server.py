"""The page in the browser. Listens on 127.0.0.1 only; every address begins with a secret word that changes at each start."""
import hmac
import json
import os
import secrets
import signal
import subprocess
import sys
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from . import VERSION, app_find, app_output
from .app_jobs import Job
from .app_worker import explain

WEB = Path(__file__).resolve().parent / "web"
FILES = {"": ("index.html", "text/html"), "app.js": ("app.js", "text/javascript"), "style.css": ("style.css", "text/css")}
CSP = "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"


class Say(Exception):
    """Something the player should read"""

    def __init__(self, text, code=400, **more):
        super().__init__(text)
        self.code, self.more = code, more


class App:
    def __init__(self, open_things=True):
        self.token = secrets.token_urlsafe(18)
        self.jobs = {}
        self.lock = threading.Lock()
        self.saved = {}
        self.open_things = open_things      # False with --no-browser: then no window is opened at all
        self.server = None

    # ---- jobs
    def start(self, task, replace):
        """A new job; the running ones of these kinds are stopped first"""
        with self.lock:
            for j in self.jobs.values():
                if j.state == "running" and j.task["cmd"] in replace:
                    j.stop()
            old = [k for k, j in self.jobs.items() if j.state != "running"]      # only the last few are kept
            for k in old[:-12]:
                del self.jobs[k]
            j = Job(task)
            self.jobs[j.id] = j
            return j

    def job(self, i, kind=None):
        j = self.jobs.get(str(i))
        if not j or kind and j.task["cmd"] != kind:
            raise Say("This is no longer known. Start again at step 1.", 404)
        return j

    def stop_all(self):
        with self.lock:
            for j in self.jobs.values():
                if j.state == "running":
                    j.stop()
            for j in self.jobs.values():
                j.gone()

    # ---- what the page asks for
    def api(self, name, q):
        fn = getattr(self, "do_" + name, None)
        if not fn:
            raise Say("Unknown request", 404)
        return fn(q)

    def do_places(self, q):
        return {"places": app_find.find_places(), "version": VERSION}

    def do_look(self, q):
        try:
            return app_find.look(q.get("path"))
        except ValueError as e:
            raise Say(str(e))

    def do_list(self, q):
        p = app_find.clean_path(q.get("path"))
        if not p or not Path(p).exists():
            raise Say("There is nothing at this place any more.")
        return {"job": self.start({"cmd": "list", "path": p}, ("list", "pictures", "run")).id}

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
        if a["state"] == "done":
            r = j.result
            if j.task["cmd"] == "list":
                a["sources"] = [{k: s.get(k) for k in ("id", "kind", "name", "dim", "blocks", "size", "hint", "error", "world", "saved")} for s in r["sources"]]
            elif j.task["cmd"] == "run":
                a["view"] = r["view"]
                a["place"] = str(app_output.default_place(r["view"]["name"]))
        return a

    def do_stop(self, q):
        self.job(q.get("job")).stop()
        return {}

    def do_pictures(self, q):
        L = self.job(q.get("list"), "list")
        if L.state != "done":
            raise Say("The list is not ready yet.")
        S = L.result["sources"]
        todo = [(i, S[i]) for i in q.get("which") or [] if isinstance(i, int) and 0 <= i < len(S)]
        return {"job": self.start({"cmd": "pictures", "sources": todo}, ("pictures",)).id}

    def do_run(self, q):
        L = self.job(q.get("list"), "list")
        i = q.get("index")
        if L.state != "done" or not isinstance(i, int) or not 0 <= i < len(L.result["sources"]):
            raise Say("Pick an aircraft from the list first.")
        return {"job": self.start({"cmd": "run", "source": L.result["sources"][i], "flights": q.get("flights") is not False, "name": str(q.get("name") or "")[:20]}, ("run", "pictures")).id}

    def do_save(self, q):
        j = self.job(q.get("job"), "run")
        if j.state != "done":
            raise Say("There is no result to save yet.")
        try:
            p = app_output.save(q.get("path"), j.result["view"], j.result["files"])
        except app_output.OutputError as e:
            raise Say(str(e), better=e.better)
        i = secrets.token_hex(6)
        self.saved[i] = p
        return {"path": str(p), "saved": i, "install": (p / "INSTALL.txt").read_text(encoding="utf-8"), "canOpen": self.open_things}

    def do_open(self, q):
        """Shows a folder that was saved a moment ago in the file manager. Only those: the page cannot open anything else."""
        p = self.saved.get(q.get("saved"))
        if not p or not self.open_things:
            raise Say("I cannot open this folder from here. Its place is written above.")
        try:
            if os.name == "nt":
                os.startfile(str(p))
            else:
                subprocess.Popen(["open" if sys.platform == "darwin" else "xdg-open", str(p)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            raise Say("The file manager did not open. The place is written above.")
        return {}

    def do_quit(self, q):
        threading.Timer(0.3, self.server.shutdown).start()
        return {}


class Handler(BaseHTTPRequestHandler):
    server_version = "ProtopilotImport"
    sys_version = ""
    protocol_version = "HTTP/1.1"
    timeout = 60
    app = None

    def log_message(self, *a):
        pass

    def reply(self, code, body, kind="application/json"):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode("utf-8")
        self.send_response(code)
        for k, v in (("Content-Type", kind + "; charset=utf-8"), ("Content-Length", str(len(body))), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"),
                     ("Referrer-Policy", "no-referrer"), ("Content-Security-Policy", CSP), ("Cross-Origin-Resource-Policy", "same-origin")):
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def allowed(self):
        """The part of the address after the secret word, or None (then the answer is already sent)"""
        port = self.server.server_address[1]
        mine = ("127.0.0.1:%d" % port, "localhost:%d" % port)
        origin = self.headers.get("Origin")
        path = self.path.split("?")[0].lstrip("/")
        word, _, rest = path.partition("/")
        if self.headers.get("Host") not in mine or origin and origin not in ["http://" + m for m in mine]:
            self.close_connection = True
            self.reply(403, {"error": "Only for the page on this computer."})
        elif not hmac.compare_digest(word.encode(), self.app.token.encode()):
            self.close_connection = True
            self.reply(404, b"This address is old. Start Protopilot Import again and use the page that opens then.", "text/plain")
        else:
            return rest
        return None

    def do_GET(self):
        rest = self.allowed()
        if rest is None:
            return
        if rest not in FILES or rest == "" and not self.path.split("?")[0].endswith("/"):
            self.reply(404, b"Not here", "text/plain")
            return
        name, kind = FILES[rest]
        self.reply(200, (WEB / name).read_bytes(), kind)

    do_HEAD = do_GET

    def do_POST(self):
        rest = self.allowed()
        if rest is None:
            return
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = -1
        if not 0 <= n <= 200000 or not (self.headers.get("Content-Type") or "").startswith("application/json") or not rest.startswith("api/"):
            self.close_connection = True
            self.reply(400, {"error": "Bad request"})
            return
        try:
            q = json.loads(self.rfile.read(n) or b"{}")
            if not isinstance(q, dict):
                raise ValueError("Bad request")
            self.reply(200, self.app.api(rest[4:], q))
        except Say as e:
            self.reply(e.code, dict(e.more, error=str(e)))
        except (BrokenPipeError, ConnectionError):
            self.close_connection = True
        except Exception as e:      # the program keeps running whatever happens
            self.reply(500, {"error": explain(e)})


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = os.name == "posix"

    def handle_error(self, request, client_address):
        pass      # a browser that hangs up in the middle is no news


def make(open_things=True, port=0):
    app = App(open_things)
    server = Server(("127.0.0.1", port), type("H", (Handler,), {"app": app}))
    app.server = server
    return app, server, "http://127.0.0.1:%d/%s/" % (server.server_address[1], app.token)


def serve(browser=True, port=0):
    app, server, url = make(browser, port)
    print("Protopilot Import runs. Its page:\n\n    %s\n\nDoes no browser open? Copy this address into one. To end the program: close this window or press Ctrl+C." % url, flush=True)
    if browser:
        threading.Thread(target=webbrowser.open, args=(url,), daemon=True).start()

    def ended(*_):
        raise KeyboardInterrupt
    for name in ("SIGTERM", "SIGHUP", "SIGBREAK"):      # the window is closed, the computer shuts down: end the running work as well
        if hasattr(signal, name):
            signal.signal(getattr(signal, name), ended)
    try:
        server.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        app.stop_all()
        server.server_close()
        print("Protopilot Import has ended.")
    return 0
