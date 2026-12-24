"""Starts, watches and stops the worker processes."""
import collections
import json
import os
import secrets
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class Job:
    def __init__(self, task, module="ppimport.app_worker", path=(), env=None):
        self.id = secrets.token_hex(6)
        self.task = task
        self.state = "running"      # running, done, failed, stopped
        self.events = []            # what happened, for the page: progress and pictures
        self.result = None
        self.error = None
        self.detail = None
        self.t0 = time.time()
        self.t1 = None
        self.changed = threading.Condition()
        self.err = collections.deque(maxlen=60)
        kw = {}
        if os.name == "posix":
            kw["start_new_session"] = True      # a group of its own: stopping it also stops the simulated flights
        else:
            kw["creationflags"] = 0x08000000 | 0x00000200      # no black window, its own group
        env = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONUNBUFFERED="1", PYTHONPATH=os.pathsep.join([str(ROOT), *map(str, path)]), PYTHONDONTWRITEBYTECODE="1", **(env or {}))
        self.p = subprocess.Popen([sys.executable, "-m", module], cwd=str(ROOT), env=env, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, encoding="utf-8", errors="replace", **kw)
        threading.Thread(target=self._errors, daemon=True).start()
        threading.Thread(target=self._read, daemon=True).start()
        try:
            self.p.stdin.write(json.dumps(task) + "\n")
            self.p.stdin.flush()
        except OSError:
            pass

    def _errors(self):
        for line in self.p.stderr:
            self.err.append(line.rstrip())

    def _end(self, state, result=None, error=None, detail=None):
        with self.changed:
            if self.state == "running":
                self.state, self.result, self.error, self.detail, self.t1 = state, result, error, detail, time.time()
            self.changed.notify_all()

    def _read(self):
        for line in self.p.stdout:
            try:
                e = json.loads(line)
            except ValueError:
                continue
            ev = e.pop("ev", None)
            if ev == "result":
                self._end("done", result=e["result"])
            elif ev == "error":
                self._end("failed", error=e["text"], detail=e.get("detail"))
            elif ev == "stopped":
                self._end("stopped")
            else:
                e["ev"] = ev
                e["t"] = round(time.time() - self.t0, 1)
                with self.changed:
                    if self.state == "running":
                        self.events.append(e)
                        self.changed.notify_all()
        self.p.wait()
        time.sleep(0.05)
        self._end("failed", error="The work stopped in the middle, perhaps because this computer ran out of memory. Close other programs and try again.",
                  detail="exit code %s\n%s" % (self.p.returncode, "\n".join(self.err)))

    def stop(self):
        """At once: the page does not wait for the process to agree."""
        self._end("stopped")
        self.kill()

    def kill(self):
        """First kindly: the closed line tells the worker to stop, it then clears away its temporary files. Two seconds later by force."""
        try:
            self.p.stdin.close()
        except OSError:
            pass
        if self.p.poll() is None:
            t = threading.Timer(2.0, self._hard)
            t.daemon = True
            t.start()

    def _hard(self):
        try:
            if os.name == "posix":
                os.killpg(self.p.pid, signal.SIGKILL)      # the whole group, also what the worker started
            elif self.p.poll() is None:
                subprocess.run(["taskkill", "/T", "/F", "/PID", str(self.p.pid)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=0x08000000)
        except OSError:
            pass

    def gone(self, timeout=3):
        """Waits until the process has really ended (when the program closes)"""
        try:
            self.p.wait(timeout)
        except subprocess.TimeoutExpired:
            self._hard()

    def wait(self, timeout=None):
        end = None if timeout is None else time.time() + timeout
        with self.changed:
            while self.state == "running":
                left = None if end is None else end - time.time()
                if left is not None and left <= 0:
                    break
                self.changed.wait(0.5 if left is None else min(left, 0.5))
        return self.state

    def since(self, n):
        with self.changed:
            return {"id": self.id, "state": self.state, "events": self.events[n:], "next": len(self.events), "error": self.error, "detail": self.detail,
                    "seconds": round((self.t1 or time.time()) - self.t0, 1)}
