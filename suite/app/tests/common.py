"""Shared by the tests: finds the program, the real test material (read only, skipped when it is not there) and talks to a running server."""
import atexit
import http.client
import json
import os
import shutil
import sys
import tempfile
import threading
import time
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(APP))
sys.dont_write_bytecode = True
if "PROTOPILOT_DATA" not in os.environ:      # never the player's own memory
    os.environ["PROTOPILOT_DATA"] = tempfile.mkdtemp(prefix="pp-data-")
    atexit.register(shutil.rmtree, os.environ["PROTOPILOT_DATA"], True)
import ppsuite  # noqa: E402,F401

SCHEM = Path(os.environ.get("PP_SCHEMATICS") or "/nowhere")      # a folder with schematics of real aircraft (only read)
WORLD = Path(os.environ.get("PP_WORLD") or "/nowhere")      # a COPY of a world with aircraft; the running game's own is not for tests


class Client:
    def __init__(self):
        from ppsuite import server
        self.app, self.server, self.url = server.make(open_things=False)
        self.host = "127.0.0.1:%d" % self.server.server_address[1]
        self.base = "/" + self.app.token + "/"
        threading.Thread(target=self.server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True).start()

    def close(self):
        self.server.shutdown()
        self.app.close()
        self.server.server_close()

    def raw(self, method, path, body=None, headers=None):
        c = http.client.HTTPConnection(self.host, timeout=60)
        c.request(method, path, body, headers or {})
        r = c.getresponse()
        d = r.read()
        c.close()
        return r.status, dict(r.getheaders()), d

    def post(self, name, /, **q):
        s, h, d = self.raw("POST", self.base + "api/" + name, json.dumps(q), {"Content-Type": "application/json", "Origin": "http://" + self.host})
        r = json.loads(d)
        r["_status"] = s
        return r

    def upload(self, path):
        s, h, d = self.raw("POST", self.base + "upload", Path(path).read_bytes(), {"Content-Type": "application/octet-stream", "X-Name": Path(path).name, "Origin": "http://" + self.host})
        return dict(json.loads(d), _status=s)

    def wait(self, r, limit=240):
        """Follows a job to its end -> (last answer, all events)"""
        assert "job" in r, r
        n, ev, t = 0, [], time.time()
        while time.time() - t < limit:
            a = self.post("job", job=r["job"], after=n)
            assert a["_status"] == 200, a
            ev += a["events"]
            n += len(a["events"])
            if a["state"] != "running":
                return a, ev
        raise AssertionError("job takes too long")

    def open(self, path, index=0, **q):
        l = self.post("list", path=str(path))
        a, _ = self.wait(l)
        assert a["state"] == "done", a
        o = self.post("open", list=l["job"], index=index, **q)
        b, _ = self.wait(o)
        return o["job"], b, a["sources"]
