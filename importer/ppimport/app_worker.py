"""One long job in a process of its own, so that STOP works at once and a crash in a part does not take the program with it.
The parent writes one line of JSON (the task) to our input and keeps it open; we answer with one line of JSON per event.
When the input closes (the program was closed or killed) this process ends as well."""
import importlib
import importlib.util
import json
import os
import signal
import sys
import threading
import time
import traceback
from pathlib import Path


def part(name):
    """reader, analyze or tune. PPIMPORT_PARTS = a Python file with stand-ins for all three (only for the tests)."""
    fake = os.environ.get("PPIMPORT_PARTS")
    if fake:
        if "ppimport_fake_parts" not in sys.modules:
            spec = importlib.util.spec_from_file_location("ppimport_fake_parts", fake)
            m = importlib.util.module_from_spec(spec)
            sys.modules["ppimport_fake_parts"] = m
            spec.loader.exec_module(m)
        return sys.modules["ppimport_fake_parts"]
    try:
        return importlib.import_module("ppimport." + name)
    except ImportError as e:
        if str(e.name).startswith("ppimport"):
            raise RuntimeError("A part of this program is missing (%s). Unpack the whole download again." % e.name) from e
        raise


class Stop:
    """tune() may ask it in any way: stop(), stop.is_set(), if stop"""

    def __init__(self):
        self.flag = False

    def __call__(self):
        return self.flag

    is_set = __call__
    __bool__ = __call__


class Stopped(Exception):
    pass


def plain(o):
    """json.dump for data that came from elsewhere: what it does not know becomes text or a list"""
    if isinstance(o, (bytes, bytearray)):
        return "<%d bytes>" % len(o)
    if isinstance(o, (set, frozenset, tuple)):
        return list(o)
    if hasattr(o, "tolist"):
        return o.tolist()
    return str(o)


def finite(o):
    """No NaN and no infinity: a browser cannot read them"""
    if isinstance(o, float):
        return o if o == o and abs(o) != float("inf") else None
    if isinstance(o, dict):
        return {k if isinstance(k, (str, int, float, bool)) or k is None else str(k): finite(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [finite(v) for v in o]
    return o


def progress_event(a, k):
    """tune(progress=...) may be called with a text, a share (0..1), step and number of steps, or a dict: all of them are understood"""
    ev, nums = {}, []
    vals = list(a) + list(k.values())
    for v in vals:
        if isinstance(v, dict):
            for x in v.values():
                vals.append(x)
        elif isinstance(v, bool) or v is None:
            pass
        elif isinstance(v, (int, float)):
            nums.append(float(v))
        elif isinstance(v, str) and v.strip():
            ev["text"] = (ev["text"] + ": " if "text" in ev else "") + v.strip()
    if len(nums) >= 2 and nums[1] >= 1 and nums[0] <= nums[1]:
        ev["share"] = nums[0] / nums[1]
    elif nums and 0 <= nums[0] <= 1:
        ev["share"] = nums[0]
    elif nums and nums[0] <= 100:
        ev["share"] = nums[0] / 100
    return ev


def explain(e):
    """An error in words for a player"""
    if isinstance(e, PermissionError):
        return "This computer does not let me read the file. " + str(e.filename or "")
    if isinstance(e, FileNotFoundError):
        return "A file is gone: " + str(e.filename or e) + "\nWas the world or schematic moved, renamed or deleted?"
    if isinstance(e, MemoryError):
        return "This one is too big for the memory of this computer."
    if isinstance(e, (ValueError, RuntimeError)) and str(e):
        return str(e)
    return "This did not work, and it is not your fault: the program met something it does not know (%s: %s)." % (type(e).__name__, str(e)[:300] or "no details")


def do(task, emit, stop):
    from . import app_picture, app_view
    cmd = task["cmd"]
    reader = part("reader")
    if cmd == "list":
        emit("progress", text="Looking for aircraft and schematics ...")
        found = list(reader.list_sources(task["path"]) or [])
        if not found and os.path.isdir(task["path"]):      # one by one: a folder in a folder must not hide anything
            for d, _, names in os.walk(task["path"]):
                for n in sorted(names):
                    if n.lower().endswith(".nbt") and len(found) < 3000 and not os.path.exists(os.path.join(task["path"], "level.dat")):
                        found += reader.list_sources(os.path.join(d, n)) or []
        found.sort(key=lambda q: (bool(q.get("error")), -(q.get("blocks") or 0)))      # the biggest first, what cannot be read last
        return {"sources": found}
    if cmd == "pictures":
        for i, src in task["sources"]:
            if stop():
                raise Stopped()
            try:
                model = reader.load(src)
                emit("picture", index=i, picture=app_picture.picture(model, None, 110), size=app_picture.size(model), blocks=len(model.get("blocks") or []))
                del model
            except Exception as e:      # one broken schematic must not stop the others
                emit("picture", index=i, error=explain(e))
        return {}
    if cmd == "run":
        t0 = time.time()
        analyze, tune = part("analyze"), part("tune")      # (missing? said before the long work)
        emit("progress", stage="read", text="Reading the blocks ...")
        model = reader.load(task["source"])
        if (task.get("name") or "").strip():
            model["source"] = dict(model.get("source") or {}, name=task["name"].strip())
        n = len(model.get("blocks") or []) + sum(len(m.get("blocks") or []) for m in model.get("moving") or [])
        emit("progress", text="Read %d blocks" % n)
        emit("picture", picture=app_picture.picture(model, None, 160))
        emit("progress", stage="analyse", text="Finding engines, wheels, wings and flaps ...")
        analysis = analyze.analyze(model)
        try:
            from . import air
            analysis["air"] = air.flat(air.clean(task["air"])) if task.get("air") else air.of(model.get("source"))
        except Exception as e:      # then the mod's default air counts
            analysis["air"] = None
            emit("progress", text="The air curve of the world could not be read: %s" % explain(e))
        if analysis["air"]:
            emit("progress", text=("I count with your air curve (%s)" if task.get("air") else "This world has its own air (%s)") % analysis["air"]["name"])
        emit("progress", text="Weight, balance and parts are known")
        emit("progress", stage="tune", text="Tuning the autopilot ..." if task.get("flights", True) else "Preparing the autopilot (no test flights) ...")

        def progress(*a, **k):
            if stop():
                raise Stopped()
            emit("progress", **progress_event(a, k))
        kw = {"progress": progress, "stop": stop}
        if not task.get("flights", True):
            try:
                import inspect
                names = inspect.signature(tune.tune).parameters
            except (TypeError, ValueError):
                names = {}
            for name in ("flights", "fly", "simulate"):
                if name in names:
                    kw[name] = False
                    break
            else:
                os.environ["PPIMPORT_NO_FLIGHTS"] = "1"
        tuned = tune.tune(analysis, **kw)
        if stop():
            raise Stopped()
        emit("progress", stage="report", text="Writing the report ...")
        view = app_view.build(model, analysis, tuned, seconds=time.time() - t0, flights=task.get("flights", True))
        return {"view": view, "files": app_view.usable_files(analysis, tuned.get("files")), "analysis": analysis, "tuned": {k: v for k, v in tuned.items() if k != "files"}}
    raise ValueError("unknown task " + str(cmd))


def main(do=do):
    # The parts may print: that must not get between our lines. So our lines get a channel of their own.
    out = os.fdopen(os.dup(1), "w", encoding="utf-8", newline="\n")
    os.dup2(2, 1)
    sys.stdout = sys.stderr
    if hasattr(os, "nice"):
        try:
            os.nice(10)
        except OSError:
            pass
    lock, stop = threading.Lock(), Stop()

    def emit(ev, **k):
        k["ev"] = ev
        line = json.dumps(finite(k), default=plain, ensure_ascii=True, allow_nan=False)
        with lock:
            out.write(line + "\n")
            out.flush()
    inp = os.fdopen(os.dup(0), "r", encoding="utf-8")
    null = os.open(os.devnull, os.O_RDONLY)
    os.dup2(null, 0)      # programs started by the parts must not read from the parent
    task = json.loads(inp.readline())

    def watch():
        try:
            inp.read()      # returns when the parent closes the line or dies
        except (OSError, ValueError):
            pass
        stop.flag = True
        time.sleep(1.5)
        kill_group()
        os._exit(3)

    def kill_group():
        if os.name == "posix" and os.getpgrp() == os.getpid():      # our own group only: with the simulated flights we started
            os.killpg(os.getpid(), signal.SIGTERM)
    threading.Thread(target=watch, daemon=True).start()
    try:
        res = do(task, emit, stop)
        emit("result", result=res)
    except Stopped:
        emit("stopped")
    except BaseException as e:
        traceback.print_exc()
        emit("error", text=explain(e), detail=traceback.format_exc()[-4000:])
    out.flush()
    os._exit(0)


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    main()
