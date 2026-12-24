#!/usr/bin/env python3
"""Random hard trips: fuzz.py FMS FIRST LAST [own|40|60|mix] [-o FILE]   (env ONLY=, OFF=, NOEV=, J=jobs)
own = the owner's plane; 40/60 = made-up aircraft (seed picks one that can fly); mix = two of three trips with the owner's plane.
Nothing is written but FILE (one line per trip). Prints the failures by kind and the numbers."""
import os, subprocess, sys, re, collections
from concurrent.futures import ThreadPoolExecutor
os.nice(15)
D = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(D, "..", ".."); os.chdir(R)
a = sys.argv[1:]; out = None
if "-o" in a: i = a.index("-o"); out = a[i + 1]; del a[i:i + 2]
q = "-q" in a; a = [x for x in a if x != "-q"]
fms, lo, hi = a[0], int(a[1]), int(a[2]); kind = a[3] if len(a) > 3 else "own"
CANT = {40: {27, 29, 37}, 60: {4, 36, 2, 58}}
def plane(n):
    k = kind if kind != "mix" else ("own" if n % 3 else ("40" if n % 2 else "60"))
    if k == "own": return None
    m = int(k); i = n % m + 1
    while i in CANT[m]: i = i % m + 1
    return "tools/sim/planes%d/%d.lua" % (m, i)
def run(n):
    e = dict(os.environ, SIMDIR=R + "/tools/sim", MCDU=os.environ.get("MCDU", R + "/src/mcdu.lua"), SETUP=R + "/src/setup.lua", SEED=str(n), MEMFS="1"); p = plane(n)
    if p: e["PLANE"] = p
    try: o = subprocess.run(["lua5.4", D + "/harness.lua", fms, D + "/scen_fuzz.lua", "/nowhere"], capture_output=True, text=True, encoding="latin-1", timeout=300, env=e)
    except subprocess.TimeoutExpired: return n, p, "FUZZ %d FAIL TIMEOUT" % n
    m = [l for l in o.stdout.splitlines() if l.startswith("FUZZ ")]
    return n, p, m[-1] if m else "FUZZ %d FAIL NOREPORT | %s" % (n, (o.stdout + o.stderr)[-300:].replace("\n", " / "))
with ThreadPoolExecutor(int(os.environ.get("J", "5"))) as ex: res = list(ex.map(run, range(lo, hi + 1)))
f = open(out, "w") if out else None; C = collections.Counter(); K = collections.Counter()
for n, p, l in res:
    t = "%s%s" % ((os.path.basename(os.path.dirname(p)) + "/" + os.path.basename(p) + " ") if p else "", l)
    if f: f.write(t + "\n")
    w = l.split(" "); C[w[2] + " " + (w[3] if len(w) > 3 else "")] += 1
    if w[2] != "OK" and not q: print(t[:int(os.environ.get("W", "420"))])
print("; ".join("%s: %d" % x for x in sorted(C.items())), "of", len(res))
