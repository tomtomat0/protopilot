"""The long jobs of the desktop program, each in a process of its own (see ppimport/app_worker.py: same line-by-line talk with the parent)."""
import os
import re
import sys
from pathlib import Path

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import ppsuite  # noqa: E402,F401  (finds the engine)
from ppimport import app_worker as base, app_view, reader  # noqa: E402

from ppimport.app_picture import size as model_size  # noqa: E402
from ppsuite import VERSION, after, check, craft, flightlog, flights, hoversim, landpage, scene, settings as st, store, understand  # noqa: E402


def do(task, emit, stop):
    cmd = task["cmd"]
    if cmd == "list":
        folder = os.path.isdir(str(task.get("path")))
        name = "list|%s|%s" % (built(), task.get("path"))
        was = store.quick(name) if folder else None
        if isinstance(was, dict):
            reader._cache.update({k: tuple(v) for k, v in was.items() if isinstance(v, list) and len(v) == 2})      # (it is only used while the time of the file is the same)
        n = dict(reader._cache)
        r = base.do(task, emit, stop)
        if folder and reader._cache != n:
            store.quick(name, reader._cache)
        return r
    if cmd == "thumbs":
        for i, src in sorted(task["sources"], key=lambda q: (q[1].get("blocks") or 0) > 9000):      # the big ones last: they take a second each
            if stop():
                raise base.Stopped()
            name = None
            if src.get("kind") == "schematic" and src.get("saved"):
                try:
                    q = os.stat(src["path"])
                    name = "thumb|%s|%s|%s|%d|%d" % (built(), src["path"], src.get("index"), q.st_mtime_ns, q.st_size)
                    was = store.quick(name)
                    if isinstance(was, dict) and was.get("scene"):
                        emit("thumb", index=i, **was)
                        continue
                except (OSError, KeyError, TypeError):
                    name = None
            try:
                model, A = understand.load(src)
                R = craft.recognise(model, A)
                sc = scene.build(model, 9000, A.get("forward") or "west")
                for l in sc["looks"]:
                    l[2] = "glass" if "glass" in l[2] else ""      # names are not needed on a card
                r = dict(scene=sc, kind=R["kind"], kindName=(R.get("thing") or {}).get("name") or craft.KIND_NAME[R["kind"]], forward=A.get("forward"), blocks=sc["blocks"], size=sc["size"], mass=A.get("mass"), computer=bool(A.get("computer")))
                if name:
                    store.quick(name, r)
                emit("thumb", index=i, **r)
            except Exception as e:      # one broken schematic must not stop the others
                emit("thumb", index=i, error=base.explain(e))
        return {}
    if cmd == "open":
        emit("progress", text="Reading the blocks ...")
        view, model, A, R = understand.everything(task["source"], task.get("fix"), (task.get("settings") or {}).get("line"), (task.get("settings") or {}).get("air"))
        view["source"] = {k: task["source"].get(k) for k in ("kind", "name", "path", "id", "dim", "saved")}
        return {"view": view}
    if cmd == "tune":
        return tune(task, emit, stop)
    if cmd == "after":
        return flown(task, emit, stop)
    if cmd in ("landmap", "landsites"):
        return landpage.work(task, emit, stop)
    raise ValueError("unknown task " + str(cmd))


def built():
    """Changes with every change of the program: then the pictures are made anew"""
    n = [VERSION]
    for m in (reader, craft, scene, check, understand):
        try:
            n.append("%d" % os.stat(m.__file__).st_mtime)
        except (OSError, AttributeError, TypeError):
            pass
    return "-".join(n)


def flown(task, emit, stop):
    """What the autopilot wrote down: the summary of the last flight, and every flight for the replay and the debriefing"""
    F, logs = dict(task.get("files") or {}), [p for p in task.get("logs") or [] if os.path.isfile(p)]

    def check():
        if stop():
            raise base.Stopped()
    if logs:
        end = b""
        for p in sorted(logs, key=flightlog.begins, reverse=True):      # the end of it all, also when it goes over from one file to the next
            if len(end) < 1500000:
                with open(p, "rb") as f:
                    f.seek(max(0, os.path.getsize(p) - 1500000 + len(end)))
                    end = f.read() + end
        F["log.csv"] = end.decode("utf-8", "replace")
    r = after.look(F, task.get("expected") or {})
    if task.get("out"):
        r.update(flights.work(logs, F, task["out"], task.get("key"), emit, check))
    return r


def tune(task, emit, stop):
    import time
    t0 = time.time()
    S = st.clean(task.get("settings"))
    emit("progress", text="Reading the blocks ...", share=0.01)
    model, A = understand.load(task["source"], task.get("fix"), S["air"])
    lua = hoversim.lua_exe() if task.get("flights", True) else None
    if lua and len(lua) > 1:      # (a command that begins with a Java: see ppimport/gamelua.py)
        emit("progress", slow=True)
    if (task.get("name") or "").strip():
        A.setdefault("profile", {})["name"] = st.name(task["name"])
    R = craft.recognise(model, A, task.get("fix"))

    now = {}

    def clock(done, of, left):
        now.update(done=done, of=of, left=None if left is None else round(left))

    def progress(*a, **k):
        if stop():
            raise base.Stopped()
        if len(a) == 3 and isinstance(a[1], int) and a[1] >= 1:      # (hoversim says it with the number of the flight)
            now.update(done=a[0], of=a[1])
        emit("progress", **base.progress_event(a, k), **now)
        now.clear()
    show = lambda pts: emit("track", points=pts)
    if R.get("thing"):
        raise ValueError("I see no aircraft here (%s). If it is one, say in step 2 what kind." % R["thing"]["name"].rstrip("?").lower())
    def plane():
        from ppimport import tune as tuner
        T = tuner.tune(A, progress=progress, stop=stop, flights=task.get("flights", True), wish={"fly": st.plane_fly(S), "files": st.world_files(S), "line": S["line"]}, show=show, clock=clock, pace=pace(lua))
        if stop():
            raise base.Stopped()
        if T.get("pace"):
            pace(lua, T["pace"])
        T["files"] = dict(T.get("files") or {}, **st.world_files(S))
        names = understand.parts(model, A, R)      # "[1]" means nothing on this page: say the names of step 2
        for f in (A.get("findings") or []) + (T.get("findings") or []):
            if isinstance(f, dict):
                f.setdefault("fix", None)
                f.setdefault("parts", [])
                understand.speak([f], names)
                f["text"] = re.sub(r" \(block a block \(x [^)]*\)\)", "", f["text"])      # (a plain block has no name)
        view = app_view.build(model, A, T, seconds=time.time() - t0, flights=task.get("flights", True))
        files = app_view.usable_files(A, T["files"])
        files.update(st.world_files(S))
        return {"program": "plane", "view": view, "files": files, "ok": T.get("ok"), "raw": T.get("numbers") or {}, "limits": st.compare(S, view["numbers"], A)}
    if R["kind"] in ("plane", "unknown"):
        return plane()
    C, wire = hoversim.prepare(R, A, model)
    st.craft_limits(C, S, R, A)
    whole = craft.both(R, A) is True and hoversim.core() is not None
    if whole and (A.get("profile") or {}).get("gearOffset"):
        C["gear"] = A["profile"]["gearOffset"]      # both parts must agree on how high it stands (the tyres count)
    air = (A.get("air") or {}).get("points")
    H = hoversim.run(C, S, progress, show, stop, flights=task.get("flights", True), air=air)
    if stop():
        raise base.Stopped()
    files = {"/craft.txt": hoversim.craft_text(C)}
    files.update(hoversim.settings_files(S))
    cards, n = check.hover(A, R, air, S["line"])
    cards = check.agree(cards, H["asked"])
    P = understand.parts(model, A, R)
    understand.lacks(cards, model, A, R, P)
    understand.speak(cards, P)
    size = model_size(model)
    n = dict(n, **H["numbers"], pad=max(size[0], size[2]) + 4)      # 2 blocks to spare on each side (a rule of thumb of this program)
    red = [c for c in cards if c["light"] == "red" and c["key"] != "computer" and not (c["key"] == "control" and c["value"] == "missing")]      # (a speed controller that is missing can still be connected)
    if not H["flights"] and red:      # nothing was flown, and the sums already say no
        H["verdict"] = {"level": "bad", "title": "Not ready to fly yet", "text": "It cannot fly as it is. This is what to build."}
    bad = H["verdict"]["level"] == "bad"
    todo = [c for c in cards if c["light"] == "red"]
    weak = not red and any(not f["good"] for f in H["flights"])
    if weak:      # it flew, but not always well: then the weak points are the most likely reasons
        todo = [c for c in cards if c["light"] == "yellow" and c["fix"] and c["key"] not in ("spare", "swivel", "height", "power", "computer")] + todo
    if bad or weak:      # the list says it already
        H["findings"] = [f for f in H["findings"] if not (f.get("core") and (red or f.get("title") in [c["title"] for c in todo])) and not (red and f["level"] == "error" and "refused to take off" in f["text"])]
    if wire and H["verdict"]["level"] == "good":
        H["verdict"] = {"level": "careful", "title": "It flies, once it is connected", "text": H["verdict"]["text"] + " First connect the parts below to the computer."}
    view = {"name": C["name"], "kind": R["kind"], "source": model.get("source"), "verdict": H["verdict"], "numbers": hoversim.plain_numbers(n), "flights": H["flights"], "findings": H["findings"], "todo": [{k: c[k] for k in ("key", "light", "title", "text", "fix")} for c in todo], "todoSure": not weak, "computer": understand_id(model, A), "files": sorted(files),
            "ready": H["program"] is not None and H["verdict"]["level"] != "bad", "log": H.get("log", ""), "wiring": wire}
    out = {"program": "hover", "view": view, "files": files, "ok": H["ok"], "raw": n, "limits": []}
    if view["ready"] and whole:
        return together(out, plane(), view)
    return out


def together(H, P, W):
    """A VTOL that is a whole plane too: the plane program with the hover core in it. H, P: the results as a hovering craft and as a plane"""
    V, name = P["view"], lambda t, L: [dict(f, name="%s: %s" % (t, f["name"])) for f in L]
    if "/aircraft.txt" not in P["files"] or V["verdict"]["level"] == "bad":      # then only what hovers
        why = next((f["text"] for f in V.get("findings") or [] if f.get("level") == "error"), V["verdict"]["text"])
        W["findings"].append({"level": "warn", "text": "It has wings, wheels and engines that push it, but as a plane it does not fly well enough yet: %s So it gets the program for hovering craft only." % (why.rstrip(". ") + "."), "fix": None})
        return H
    worst = max((W["verdict"], V["verdict"]), key=lambda v: ("good", "careful", "bad").index(v["level"]))
    have = {n["label"] for n in V["numbers"]}
    skip = re.compile(r"do not push ahead \(up\)")
    view = dict(V, kind=W["kind"], verdict=dict(worst, text="Straight up and down: %s On its wings: %s" % (W["verdict"]["text"], V["verdict"]["text"])),
                numbers=V["numbers"] + [n for n in W["numbers"] if n["label"] not in have], flights=name("Straight up and down", W["flights"]) + name("On its wings", V["flights"]),
                findings=W["findings"] + [f for f in V["findings"] if not skip.search(f["text"])], todo=W["todo"], todoSure=W["todoSure"], wiring=W["wiring"], ready=V["ready"], both=True,
                log="\n".join(t for t in (W["log"], V.get("log")) if t))
    return {"program": "both", "view": view, "files": dict(H["files"], **P["files"]), "ok": P["ok"] and H["ok"], "raw": dict(H["raw"], **P["raw"]), "limits": P["limits"]}


def pace(lua, new=None):
    """Seconds this computer needs for one simulated flight, remembered for the first guess of the time that is left"""
    k = "java" if lua and len(lua) > 1 else "lua"
    try:
        P = {a: float(b) for a, b in (store.prefs().get("pace") or {}).items()}
        if new:
            P[k] = round(0.5 * P[k] + 0.5 * new if k in P else new, 3)
            store.prefs(pace=P)
        return P.get(k)
    except (AttributeError, TypeError, ValueError):
        return None


def understand_id(model, A):
    c = A.get("computer") or {}
    return c.get("id") if (model.get("source") or {}).get("kind") == "sublevel" else None


if __name__ == "__main__":
    base.main(do)
