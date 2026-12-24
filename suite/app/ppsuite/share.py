"""One flight as a page of its own: replay, instruments, curves and debriefing in a single file. It needs no network and no program, and it does not tell where in the world the flight was."""
import copy
import html
import json
import re

START = "share.js"
USE = re.compile(r"^import \{([^}]*)\} from '\./([a-z0-9_\-]+\.js)';[ \t]*$", re.M)
GIVE = re.compile(r"^export (?=(?:async )?(?:const|let|function|class) )", re.M)
NAME = re.compile(r"^export (?:async )?(?:const|let|function|class) ([\w$]+)", re.M)


def bundle(web, start=START):
    """The modules of the page in one script, each in a scope of its own"""
    done, out = set(), []

    def add(name, above=()):
        if name in above:
            raise ValueError("modules need each other in a circle: " + " > ".join(above + (name,)))
        if name in done:
            return
        t = (web / name).read_text(encoding="utf-8")
        head = []
        for names, other in USE.findall(t):
            add(other, above + (name,))
            head.append("const {%s} = M[%s];" % (re.sub(r"(\w+) as (\w+)", r"\1: \2", names), json.dumps(other)))
        given = NAME.findall(t)
        body = GIVE.sub("", USE.sub("", t))
        if re.search(r"^\s*(import|export)\b", body, re.M):
            raise ValueError(name + ": a kind of import or export that this program does not know")
        out.append("M[%s] = (() => {\n%s\n%s\nreturn {%s};\n})();" % (json.dumps(name), "\n".join(head), body, ", ".join(given)))
        done.add(name)
    add(start)
    return "'use strict'; const M = {};\n" + "\n".join(out)


def private(r, d):
    """Copies without the place in the world: everything counts from the first point of the flight. Heights stay"""
    r, d = copy.deepcopy(r), dict(d)
    x, y, z = d["at"]
    d["at"] = [0, y, 0]
    for w in r.get("runways") or []:
        w["x"], w["z"] = round(w["x"] - x, 1), round(w["z"] - z, 1)
    for k in ("id", "new"):
        r.pop(k, None)
    return r, d


def file_name(r):
    t = re.sub(r"[^\w\-]+", "-", "%s %s" % (r.get("name") or "flight", r.get("when") or "")).strip("-")[:90]
    return "Flight-%s.html" % (t or "1")


def page(r, d, web):
    r, d = private(r, d)
    css = "\n".join((web / n).read_text(encoding="utf-8") for n in ("theme.css", "style.css", "flight.css"))
    data = json.dumps({"report": r, "data": d}, separators=(",", ":")).replace("<", "\\u003c").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")
    js = bundle(web).replace("</script", "<\\/script")
    return """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:">
<title>%s</title>
<style>
%s
</style>
</head>
<body>
<main id="main" class="full"><p class="dim">This page needs JavaScript.</p></main>
<script type="application/json" id="flight">%s</script>
<script>
%s
</script>
</body>
</html>
""" % (html.escape("%s, %s" % (r.get("name") or "Flight", r.get("when") or "")), css, data, js)
