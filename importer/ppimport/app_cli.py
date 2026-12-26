"""The same without the page: list, import"""
import argparse
import json
import os
import sys

from . import VERSION, app_find, app_output, app_report
from .app_jobs import Job
from .app_worker import finite, plain

SMALL = 50      # builds with fewer blocks are loose parts, mostly of something bigger


def _follow(job, quiet):
    n = 0
    last = None
    try:
        while True:
            a = job.since(n)
            n = a["next"]
            for e in a["events"]:
                t = e.get("text")
                if not quiet and e["ev"] == "progress" and t and t != last:
                    last = t
                    share = " (%d %%)" % round(100 * e["share"]) if e.get("share") is not None else ""
                    print("  %5.0f s  %s%s" % (e["t"], t, share), file=sys.stderr, flush=True)
            if a["state"] != "running":
                return a
            with job.changed:
                if job.state == "running" and n >= len(job.events):
                    job.changed.wait(0.5)
    except KeyboardInterrupt:
        job.stop()
        job.gone()
        return job.since(n)


def _work(task, quiet):
    j = Job(task)
    a = _follow(j, quiet)
    if a["state"] == "done":
        return j.result
    if a["state"] == "stopped":
        raise SystemExit("Stopped.")
    raise SystemExit("ERROR: " + (a["error"] or "unknown"))


def _sources(path, quiet):
    p = app_find.clean_path(path)
    p = os.path.abspath(p) if p else p      # the work is done by another process, in another folder: "x.nbt" was not found there
    return _work({"cmd": "list", "path": p}, quiet)["sources"]


def _dump(o):
    print(json.dumps(finite(o), default=plain, indent=1, ensure_ascii=False))


def main(argv=None):
    ap = argparse.ArgumentParser(prog="protopilot_import.py", description="Makes a configured autopilot for an aircraft from a Minecraft world or a Create schematic. Without a command it opens a page in your browser.")
    ap.add_argument("--version", action="version", version="Protopilot Import " + VERSION)
    ap.add_argument("--no-browser", action="store_true", help="do not open the browser, only say the address of the page")
    ap.add_argument("--port", type=int, default=0, help="port of the page (default: a free one)")
    sub = ap.add_subparsers(dest="cmd")
    s = sub.add_parser("places", help="show the Minecraft folders found on this computer")
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("list", help="show the aircraft in a world, a folder or a schematic")
    s.add_argument("path")
    s.add_argument("--all", action="store_true", help="also builds under %d blocks" % SMALL)
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("import", help="analyse and tune one aircraft and save the files for its computer")
    s.add_argument("path")
    s.add_argument("--id", help="which one (see list); not needed if there is only one")
    s.add_argument("--name", help="what the autopilot calls it (up to 20 letters)")
    s.add_argument("--out", help="folder to make; without it only the report is shown")
    s.add_argument("--air", metavar="FILE", help="air pressure curve for the test flights: .json, text with \"pressure_function\", data pack (.zip) or mod (.jar)")
    s.add_argument("--no-flights", action="store_true", help="skip the simulated test flights (quicker)")
    s.add_argument("--json", action="store_true", help="print the whole result as JSON")
    a = ap.parse_args(argv)
    for f in (sys.stdout, sys.stderr):      # a Windows console with an old code page must not stop the program
        try:
            f.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    if not a.cmd:
        from .app_server import serve
        return serve(not a.no_browser, a.port)
    if a.cmd == "places":
        P = app_find.find_places()
        if a.json:
            _dump(P)
        else:
            for p in P:
                print("%s: %s\n    %s\n    %d worlds, %d schematics" % (p["launcher"], p["name"], p["path"], len(p["worlds"]), p["schematicCount"]))
            if not P:
                print("No Minecraft folder found. Give the path of a world or a schematic yourself.")
        return 0
    if a.cmd == "list":
        S = _sources(a.path, a.json)
        if a.json:
            _dump(S)
        else:
            small = [q for q in S if not q.get("error") and (q.get("blocks") or 0) < SMALL] if not a.all else []
            for q in S:
                if q in small:
                    continue
                if q.get("error"):
                    print("%s\n    CANNOT BE READ: %s" % (q.get("name") or q.get("id"), q["error"]))
                    continue
                print("%s\n    %s, %s blocks%s%s" % (q.get("id"), q.get("name") or "no name", q.get("blocks") or "?", ", size %s" % " x ".join(str(round(v)) for v in q["size"]) if q.get("size") else "", ", " + q["hint"] if q.get("hint") else ""))
            print("%d found%s." % (len(S), ", %d of them under %d blocks and not shown (--all shows them)" % (len(small), SMALL) if small else ""), file=sys.stderr)
        return 0
    out = None
    if a.out:
        try:
            out = app_output.check(a.out)      # said before the long work, not after it
        except app_output.OutputError as e:
            raise SystemExit("ERROR: %s%s" % (e, "\nThis one is free: " + e.better if e.better else ""))
    curve = None
    if a.air:
        from . import air
        try:
            with open(a.air, "rb") as f:
                curve = air.from_file(os.path.basename(a.air), f.read())
        except (OSError, ValueError) as e:
            raise SystemExit("ERROR: the air curve cannot be used: %s" % e)
    S = _sources(a.path, a.json)
    if a.id is None:
        hit = S
    else:
        hit = [q for q in S if str(q.get("id")) == a.id] or [q for q in S if str(q.get("id")).startswith(a.id)] or [q for q in S if str(q.get("name") or "").lower() == a.id.lower()]
    if len(hit) != 1:
        raise SystemExit("ERROR: %s Use --id with one of these:\n%s" % ("Nothing found with this id." if not hit else "%d aircraft fit." % len(hit), "\n".join("  %s  %s  (%s)" % (q.get("id"), q.get("name") or "", q.get("path")) for q in (hit or S)[:40]) or "  (nothing here)"))
    if hit[0].get("error"):
        raise SystemExit("ERROR: this one cannot be read: %s" % hit[0]["error"])
    r = _work({"cmd": "run", "source": hit[0], "flights": not a.no_flights, "name": (a.name or "")[:20], "air": curve}, a.json)
    v = r["view"]
    if out:
        try:
            out = app_output.save(out, v, r["files"])
        except app_output.OutputError as e:
            raise SystemExit("ERROR: %s" % e)
    if a.json:
        _dump({"view": {k: q for k, q in v.items() if k != "picture"}, "analysis": r["analysis"], "tuned": r["tuned"], "files": r["files"], "out": str(out) if out else None})
    else:
        print(app_report.text(v))
        if out:
            print("Saved: %s\nNext: read INSTALL.txt there." % out)
    return 0 if v["verdict"]["level"] != "bad" else 2
