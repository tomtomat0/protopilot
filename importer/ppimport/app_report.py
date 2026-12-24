"""The report as text and as one HTML file that needs nothing else"""
import html as H
import textwrap

from . import VERSION, app_picture

MARK = {"error": "FIX THIS", "warn": "CAREFUL", "info": "GOOD TO KNOW"}


def _wrap(s, first="", rest=None):
    rest = " " * len(first) if rest is None else rest
    out = []
    for i, line in enumerate(str(s).splitlines() or [""]):
        out += textwrap.wrap(line, 100, initial_indent=first if i == 0 else rest, subsequent_indent=rest) or [""]
    return "\n".join(out)


def _source(v):
    s = v.get("source") or {}
    a = ["world" if s.get("kind") == "sublevel" else "schematic"]
    if s.get("blocks"):
        a.append("%s blocks" % s["blocks"])
    if s.get("size"):
        a.append("size %s blocks (east-west, up, north-south)" % " x ".join(str(round(q)) for q in s["size"]))
    return ", ".join(a)


def text(v):
    L = ["PROTOPILOT IMPORT: " + v["name"], "From a " + _source(v), "", "DOES IT FLY?   " + v["verdict"]["title"].upper(), _wrap(v["verdict"]["text"]), ""]
    if v["findings"]:
        L += ["WHAT TO FIX AND WHAT TO KNOW" + ("     (numbers like [1] are places in the pictures of report.html)" if any(f["marks"] for f in v["findings"]) else ""), ""]
        for f in v["findings"]:
            L.append(_wrap(f["text"], "[%s] " % MARK[f["level"]], "    "))
            if f["fix"]:
                L.append(_wrap(f["fix"], "    What to do: "))
        L.append("")
    if v["numbers"]:
        L += ["WHAT IT CAN DO", ""] + ["  %-32s %8s %s" % (n["label"], n["value"], n["unit"]) + ("  (%s)" % n["help"].rstrip(".") if n["key"] == "ceiling" and "own air" in n["help"] else "") for n in v["numbers"]] + [""]
    if v["flights"]:
        L += ["SIMULATED FLIGHTS", ""] + ["  %-32s %s" % (f["name"], f["result"]) for f in v["flights"]] + [""]
    if v["set"]:
        L += ["SET AUTOMATICALLY", ""] + ["  %s: %s%s" % (s["label"], s["value"], " (%s)" % s["sure"] if s["sure"] and s["sure"] != "sure" else "") for s in v["set"]] + [""]
    if v["later"]:
        L += ["STILL MEASURED IN THE GAME", ""] + [_wrap(u["what"] + (": " + u["why"] if u["why"] else ""), "  - ") for u in v["later"]] + [""]
    if v["notes"]:
        L += ["ASSUMPTIONS", ""] + [_wrap(n, "  - ") for n in v["notes"]] + [""]
    L.append("Made by Protopilot Import " + VERSION + ". 1 block is 1 metre; 1 block/s is 3.6 km/h.")
    return "\n".join(L) + "\n"


CSS = """:root{color-scheme:light dark;--bg:#f5f6f4;--card:#fff;--ink:#1c2321;--soft:#5a6562;--line:#d9dedb;--bad:#b3261e;--care:#8a5a00;--good:#1c7044}
@media(prefers-color-scheme:dark){:root{--bg:#141817;--card:#1d2321;--ink:#e8ecea;--soft:#a3aeaa;--line:#343c39;--bad:#ff8a80;--care:#f0b94a;--good:#6fd39c}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.55 system-ui,-apple-system,"Segoe UI",sans-serif}main{max-width:860px;margin:0 auto;padding:28px 16px 60px}
h1{font-size:1.7rem;margin:0 0 4px;overflow-wrap:anywhere}h2{font-size:1.15rem;margin:34px 0 10px}p{margin:6px 0}.soft{color:var(--soft)}.verdict{border-left:6px solid;padding:10px 16px;background:var(--card);margin:20px 0}
.verdict b{font-size:1.5rem;display:block}.bad{border-color:var(--bad)}.bad b{color:var(--bad)}.careful{border-color:var(--care)}.careful b{color:var(--care)}.good{border-color:var(--good)}.good b{color:var(--good)}
.pics{display:grid;gap:14px}.pics figure{margin:0;background:var(--card);border:1px solid var(--line);padding:10px}.pics svg{width:100%;height:auto;max-height:420px;display:block}figcaption{color:var(--soft);font-size:.9rem;margin-top:6px}
.f{background:var(--card);border:1px solid var(--line);padding:12px 14px;margin:8px 0;overflow-wrap:anywhere}.f strong.error{color:var(--bad)}.f strong.warn{color:var(--care)}.f strong.info{color:var(--soft)}
table{border-collapse:collapse;width:100%}td{padding:7px 8px 7px 0;border-bottom:1px solid var(--line);vertical-align:top}td.n{text-align:right;font-variant-numeric:tabular-nums;font-weight:650;white-space:nowrap}li{margin:4px 0}
.dot{display:inline-block;min-width:1.5em;text-align:center;border-radius:1em;background:#d00000;color:#fff;font-weight:700}"""


def html(v):
    e = lambda s: H.escape(str(s))
    o = ['<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>', e(v["name"]), " - Protopilot</title><style>", CSS, "</style></head><body><main>",
         "<h1>", e(v["name"]), '</h1><p class="soft">Protopilot Import, from a ', e(_source(v)), "</p>",
         '<div class="verdict %s"><b>%s</b>%s</div>' % (v["verdict"]["level"], e(v["verdict"]["title"]), e(v["verdict"]["text"]))]
    if v["picture"]:
        marks = list({m["n"]: (m["n"], m) for f in v["findings"] for m in f["marks"]}.values())
        nose = "nose to the left" if v["picture"]["frame"]["known"] else "it is not known where the nose is"
        o += ['<div class="pics"><figure>', app_picture.svg(v["picture"], "top", marks), "<figcaption>From above, ", nose, "</figcaption></figure><figure>", app_picture.svg(v["picture"], "side", marks), "<figcaption>From the side</figcaption></figure></div>"]
    if v["findings"]:
        o.append("<h2>What to fix and what to know</h2>")
        for f in v["findings"]:
            o.append('<div class="f"><strong class="%s">%s</strong> %s<p>%s</p>%s</div>' % (f["level"], MARK[f["level"]].capitalize(), " ".join('<span class="dot">%d</span>' % m["n"] for m in f["marks"]), e(f["text"]), "<p><b>What to do:</b> %s</p>" % e(f["fix"]) if f["fix"] else ""))
    if v["numbers"]:
        o.append("<h2>What it can do</h2><table>")
        o += ['<tr><td>%s<br><span class="soft">%s</span></td><td class="n">%s %s</td></tr>' % (e(n["label"]), e(n["help"]), e(n["value"]), e(n["unit"])) for n in v["numbers"]] + ["</table>"]
    if v["flights"]:
        o.append("<h2>Simulated flights</h2><table>")
        o += ["<tr><td>%s</td><td>%s</td></tr>" % (e(f["name"]), e(f["result"])) for f in v["flights"]] + ["</table>"]
    if v["set"]:
        o.append("<h2>Set automatically</h2><table>")
        o += ["<tr><td>%s</td><td>%s%s</td></tr>" % (e(s["label"]), e(s["value"]), ' <span class="soft">(%s)</span>' % s["sure"] if s["sure"] and s["sure"] != "sure" else "") for s in v["set"]] + ["</table>"]
    if v["later"]:
        o += ["<h2>Still measured in the game</h2><ul>"] + ["<li>%s%s</li>" % (e(u["what"]), ": " + e(u["why"]) if u["why"] else "") for u in v["later"]] + ["</ul>"]
    if v["notes"]:
        o += ["<h2>Assumptions</h2><ul>"] + ["<li>%s</li>" % e(n) for n in v["notes"]] + ["</ul>"]
    o.append('<p class="soft">1 block is 1 metre; 1 block/s is 3.6 km/h. INSTALL.txt says how the files get into the game.</p></main></body></html>')
    return "".join(o)
