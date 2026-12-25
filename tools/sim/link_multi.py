#!/usr/bin/env python3
"""Several simulated aircraft in one world, in lock step, with the radio between them. link_multi.py CASE [LINK=0] [-v]
Every aircraft is a process of its own running the real programs (harness.lua + scen_link_multi.lua); 4 times a simulated second they hand over where they are and what
their modems sent. At most 4 of them compute at the same time. The judge is this program: it knows only the true places, not what the add-on believes."""
import os, sys, subprocess, math, shutil, time, json
D = os.path.dirname(os.path.abspath(__file__)); R = os.path.normpath(os.path.join(D, "..", ".."))
FMS = os.environ.get("FMS", R + "/src/fms.lua"); PPDIR = os.environ.get("PPDIR", R + "/src")
RUN = os.environ.get("RUN", R + "/work/link/run")

def run(name, craft, dur, link=True, loss=0.0, verbose=False, seed=1):
    import random; rnd = random.Random(seed)
    d = f"{RUN}/{name}_{'on' if link else 'off'}"; shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    ps = []
    for i, c in enumerate(craft):
        k = str(c.get("LID", i + 1)); env = dict(os.environ, MEMFS="1", SIMDIR=D, LID=k, LDIR=d, PPDIR=PPDIR, MCDU=R + "/src/mcdu.lua")
        env.pop("PP", None)
        if link: env["PP"] = "link,radio"
        for a, b in c.items(): env[a] = str(b)
        for e in ("in", "out"): os.mkfifo(f"{d}/{k}.{e}")
        p = subprocess.Popen(["lua5.4", D + "/harness.lua", FMS, D + "/scen_link_multi.lua", "/nowhere"], env=env, cwd=R, stdout=open(f"{d}/{k}.txt", "w"), stderr=subprocess.STDOUT)
        ps.append(dict(id=k, p=p, c=c, live=True, tr=[]))
        ps[-1]["out"] = open(f"{d}/{k}.out", "r"); ps[-1]["in"] = open(f"{d}/{k}.in", "w")
    t = 0.0
    def read(a):
        a["pk"] = []
        while True:
            l = a["out"].readline()
            if not l or l.startswith("E"): a["live"] = False; return
            if l[0] == "S":
                w = l.split(); a["tr"].append((float(w[1]), float(w[2]), float(w[3]), float(w[4]), float(w[5]), float(w[6]), float(w[7]), float(w[8]), w[9] == "1", w[10], w[11], w[12], w[13]))
            elif l[0] == "P": a["pk"].append(l[2:].strip())
            elif l[0] == ".": return
    for a in ps: read(a)
    while t < dur and any(a["live"] for a in ps):
        t += 0.25; msgs = {a["id"]: a["pk"] for a in ps}; L = [a for a in ps if a["live"]]
        for i in range(0, len(L), 4):
            for a in L[i:i + 4]:
                o = []
                for b in ps:
                    if b is not a and b["live"] and msgs[b["id"]]:
                        q, s = a["tr"][-1], b["tr"][-1]; dist = math.dist(q[1:4], s[1:4])
                        o += [f"P {dist:.1f} {m}\n" for m in msgs[b["id"]] if rnd.random() >= loss]
                try: a["in"].write("".join(o) + ".\n"); a["in"].flush()
                except BrokenPipeError: a["live"] = False
            for a in L[i:i + 4]:
                if a["live"]: read(a)
        if all(a["tr"][-1][9] == "PARKED" and len(a["tr"]) > 400 and a["tr"][-1][0] > a["c"].get("MINT", 60) for a in ps if a["live"]) and t > max(a["c"].get("MINT", 60) for a in ps): break
    for a in ps:
        try: a["in"].write("Q\n"); a["in"].flush(); a["in"].close()
        except Exception: pass
        try:
            while a["out"].readline(): pass
        except Exception: pass
        a["p"].wait(30)
    return judge(name, ps, link, d, verbose)

def judge(name, ps, link, d, verbose):
    """smallest distance of each pair while at least one of them flies; 'hit' = closer than 60 m seen from above and 15 m in height; on the runway: both on the ground, one rolling, closer than 80 m"""
    res = dict(name=name, link=link, pairs=[], hits=0)
    for i in range(len(ps)):
        for j in range(i + 1, len(ps)):
            A, B = {round(q[0] * 4): q for q in ps[i]["tr"]}, {round(q[0] * 4): q for q in ps[j]["tr"]}
            best = (1e9, 0, 0, 0); vmin = (1e9, 0); hit = None; gnd = 1e9; prev = None
            for k in sorted(set(A) & set(B)):
                a, b = A[k], B[k]; r = (b[1] - a[1], b[2] - a[2], b[3] - a[3])
                if prev is not None and prev[0] == k - 1:
                    p = prev[1]
                    for f in (0, .25, .5, .75, 1):
                        x, y, z = (p[n] + (r[n] - p[n]) * f for n in range(3)); h = math.hypot(x, z); s = math.sqrt(h * h + y * y)
                        if max(abs(r[0] - p[0]), abs(r[2] - p[2])) > 200: break
                        if not (a[8] and b[8]):
                            if s < best[0]: best = (s, h, abs(y), k / 4)
                            if h < 300 and abs(y) < vmin[0]: vmin = (abs(y), k / 4)
                            if h < 60 and abs(y) < 15 and not hit: hit = k / 4
                        elif max(math.hypot(a[4], a[6]), math.hypot(b[4], b[6])) > 3:
                            gnd = min(gnd, h)
                            if h < 80 and not hit: hit = k / 4
                prev = (k, r)
            res["pairs"].append(dict(a=ps[i]["id"], b=ps[j]["id"], d=round(best[0]), h=round(best[1]), v=round(best[2]), t=best[3], vmin=None if vmin[0] > 1e8 else round(vmin[0]), gnd=None if gnd > 1e8 else round(gnd), hit=hit))
            if hit: res["hits"] += 1
    res["air"] = []
    for a in ps:
        txt = open(f"{d}/{a['id']}.txt").read(); a["txt"] = txt
        low = min((q[2] for q in a["tr"] if not q[8]), default=None)
        res["air"].append(dict(id=a["id"], end=a["tr"][-1][9] if a["tr"] else "?", t=a["tr"][-1][0] if a["tr"] else 0, crash="crashed=true" in txt or "PROGRAM STOPPED" in txt, ga=sum(1 for l in txt.splitlines() if "GOING AROUND" in l), err="ADD-ON ERROR" in txt or "DIED" in txt, low=low, landed=next((q[0] for n, q in enumerate(a["tr"]) if q[9] == "ROLLOUT"), None), moved=sum(1 for q in a["tr"] if q[12].startswith("ALT") or q[12] == "TURN") / 4, queue=sum(1 for q in a["tr"] if q[12] == "QUEUE") / 4))
    worst = min(res["pairs"], key=lambda q: q["d"], default=None)
    print(f"{name:12} radio {'ON ' if link else 'OFF'}  hits {res['hits']}  closest in flight {worst['d'] if worst else '-'} m (sideways {worst['h']}, height {worst['v']}, t={worst['t']:.0f}, {worst['a']}-{worst['b']})  on the ground {min((q['gnd'] for q in res['pairs'] if q['gnd'] is not None), default='-')} m  | " + "  ".join(f"{a['id']}:{a['end']}{' CRASH' if a['crash'] else ''}{' ERR' if a['err'] else ''} ga{a['ga']} land {a['landed'] and round(a['landed'])}" for a in res["air"]), flush=True)
    if verbose:
        for a in ps: print(a["txt"])
        for q in res["pairs"]: print(q)
    res["ps"] = ps
    return res

# ------------------------------------------------------------------ the cases
HOME = "HOME 0 0 0 -2000 63"      # lands northwards on HOME/36, southwards on HOME/18
FAR = "FAR 0 -40000 0 -42000 63"
W = HOME + ";" + FAR + ";EAST 30000 -20000 32000 -20000 63;WEST -30000 -20000 -32000 -20000 63"
LINE = HOME + ";NORD 0 -4000 0 -6000 63;FAR 0 -40000 0 -42000 63;SUD 0 32000 0 30000 63"
def ten(n=7, seed=5):
    import random; r = random.Random(seed); L = []
    for i in range(n):
        b = math.radians(i * 360 / n + r.uniform(-15, 15)); d = r.uniform(24000, 34000); x, z = d * math.sin(b), -1000 - d * math.cos(b)
        L.append(dict(AIR=f"{x:.0f} {z:.0f} 150 {(math.degrees(b) + 180 + r.uniform(-20, 20)) % 360:.0f} 95", DEST="HOME/36" if r.random() < 0.7 else "HOME/18", CRZ=150, RWYS=W, VACATE=25, MINT=1500))
    for i in range(3): L.append(dict(GND=f"{300 + i * 100} -300 0", DEST=("FAR/36", "EAST/09", "WEST/27")[i], CRZ=150, RWYS=W, CMDS=f"{40 + 60 * i}:auto", MINT=1500))
    return L, 3600
OLD = {"PPDIR": os.environ["OLDPP"]} if os.environ.get("OLDPP") else {}
CASES = {
 # two courses that cross at the same height, both in the middle at the same time
 "cross": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W)], 330),
 "headon": lambda: ([dict(AIR="0 -2000 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="0 -38000 150 180 95", DEST="HOME/18", CRZ=150, RWYS=W)], 330),
 "land20": lambda: ([dict(AIR="-200 30000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, VACATE=30), dict(AIR="-2000 32000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, VACATE=30)], 1800),
 # one stands far down the runway, facing the one that is landing, and wants to take off 7 s before the touchdown
 "tofinal": lambda: ([dict(GND="0 -1500 180", DEST="FAR/18", CRZ=150, RWYS=W, CMDS="118:auto", MINT=500), dict(AIR="0 12000 150 0 90", DEST="HOME/36", CRZ=150, RWYS=W, MINT=500, VACATE=20)], 900),
 # the same way round, from the middle of the runway
 "tosame": lambda: ([dict(GND="0 -1100 0", DEST="FAR/36", CRZ=150, RWYS=W.replace("0 -2000", "0 -3000"), CMDS="118:auto", MINT=500), dict(AIR="0 12000 150 0 90", DEST="HOME/36", CRZ=150, RWYS=W.replace("0 -2000", "0 -3000"), MINT=500, VACATE=20)], 900),
 # behind one that has just left
 "tobehind": lambda: ([dict(GND="0 -200 0", DEST="FAR/36", CRZ=150, RWYS=W, CMDS="20:auto", MINT=400), dict(GND="0 -40 0", DEST="FAR/36", CRZ=150, RWYS=W, CMDS="26:auto", MINT=400)], 620),
 # somebody stands on the runway: in the way (until he drives off), far enough down, beside it, beside it with the wing over it
 "blocked": lambda: ([dict(GND="0 -600 0", RWYS=W, MINT=900, MOVEAT=420), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=900)], 1200),
 "far": lambda: ([dict(GND="0 -1900 0", RWYS=W, MINT=300), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=300)], 900),
 # stands just behind the place where the landing should end (real test 24 Dec 2026: rolled into it)
 "just": lambda: ([dict(GND="0 -1150 0", RWYS=W, MINT=700, MOVEAT=420), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=700)], 1200),
 "beside": lambda: ([dict(GND="95 -500 0", RWYS=W, MINT=300), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=300)], 900),
 "wing": lambda: ([dict(GND="50 -500 0", RWYS=W, MINT=700, MOVEAT=420), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=700)], 1200),
 # comes onto the runway when the other one is already on final
 "enters": lambda: ([dict(GND="-300 -500 0", RWYS=W, MINT=900, MOVEAT=175), dict(AIR="0 22000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=900)], 700),
 # the radio of one stops at the worst moment
 **{f"lost{w}{t}": (lambda w=w, t=t: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W, **({"RADIOOFF": t} if w == 1 else {})), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W, **({"RADIOOFF": t} if w == 2 else {}))], 260)) for w in (1, 2) for t in (112, 125, 140)},
 # lands, and its radio stops on short final: it stands on the runway and says nothing
 "lostland": lambda: ([dict(AIR="0 16000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, RADIOOFF=165, MINT=900), dict(AIR="0 26000 150 0 95", DEST="HOME/36", CRZ=150, RWYS=W, MINT=900)], 1000),
 # three meet at one point at the same height; near the top of what they can climb to; where there is room neither above nor below (hills, 100 above the sea)
 "three": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W), dict(AIR="11250 -8750 150 315 95", HDGM=1, CRZ=150, RWYS=W, CMDS="8:ap hdg 315;8.2:ap alt 150")], 260),
 "high": lambda: ([dict(AIR="0 0 200 0 95", DEST="FAR/36", CRZ=200, RWYS=W), dict(AIR="-20000 -20000 200 90 95", DEST="EAST/09", CRZ=200, RWYS=W)], 260),
 "noroom": lambda: ([dict(AIR="0 0 215 0 95", DEST="FAR/36", CRZ=215, RWYS=W, LAND="land hills", CMDS="8:vnav"), dict(AIR="-20000 -20000 215 90 95", DEST="EAST/09", CRZ=215, RWYS=W, LAND="land hills", CMDS="8:vnav")], 260),
 # one climbs, one descends (like TCAS). floor: the lower one may not go below the terrain line, the other one does it all; mixed*: one of them has the version before this rule (OLDPP = its folder);
 # through: one climbs through the height of the other; under: 12 m between the planned heights, the higher number is the lower one
 "floor": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W, CMDS="6:terrain 98"), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W, CMDS="6:terrain 98")], 260),
 "mixed1": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W, **OLD), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W)], 260),
 "mixed2": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W, **OLD)], 260),
 "through": lambda: ([dict(AIR="0 -540 100 0 95", DEST="FAR/36", CRZ=100, RWYS=W, CMDS="140:ap alt 200"), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W)], 300),
 "under": lambda: ([dict(AIR="0 0 162 0 95", DEST="FAR/36", CRZ=162, RWYS=W), dict(AIR="-20000 -20000 150 90 95", DEST="EAST/09", CRZ=150, RWYS=W)], 260),
 # overtaking on the same way: 95 behind 75
 "overtake": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="0 -1500 150 0 78", DEST="FAR/36", CRZ=150, RWYS=W, CMDS="8:spd 84")], 260),
 # false alarms: a flight along the runway while others are parked clear of it; courses that cross with 60 m between the heights; passing 1.2 km beside
 "toside": lambda: ([dict(GND="0 -40 0", DEST="FAR/36", CRZ=150, RWYS=W, CMDS="20:auto", MINT=100), dict(GND="95 -700 0", RWYS=W, MINT=100), dict(GND="-110 -300 90", RWYS=W, MINT=100)], 120),
 "apart": lambda: ([dict(AIR="0 0 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="-20000 -20000 210 90 95", DEST="EAST/09", CRZ=210, RWYS=W)], 200),
 "past": lambda: ([dict(AIR="0 -2000 150 0 95", DEST="FAR/36", CRZ=150, RWYS=W), dict(AIR="1200 -34000 150 180 95", HDGM=1, CRZ=150, RWYS=W, CMDS="8:ap hdg 180;8.2:ap alt 150")], 200),
 # two runways in one line, one airport behind the other (real test 24 Dec 2026): both take off towards each other in the same second; both on final, head-on
 "facetake": lambda: ([dict(GND="0 -100 0", DEST="FAR/36", CRZ=150, RWYS=LINE, CMDS="20:auto", MINT=120), dict(GND="0 -5900 180", DEST="SUD/18", CRZ=150, RWYS=LINE, CMDS="20:auto", MINT=120)], 200),
 "facetake2": lambda: ([dict(GND="0 -100 0", DEST="FAR/36", CRZ=150, RWYS=LINE, CMDS="20:auto", MINT=120), dict(GND="0 -5900 180", DEST="SUD/18", CRZ=150, RWYS=LINE, CMDS="26:auto", MINT=120)], 200),
 "facefinal": lambda: ([dict(AIR="0 12000 150 0 95", DEST="NORD/36", CRZ=150, RWYS=LINE, MINT=600), dict(AIR="0 -18000 150 180 95", DEST="HOME/18", CRZ=150, RWYS=LINE, MINT=600)], 1300),
 # ten: seven come from all sides at the same height within a minute, three want to leave
 "ten": lambda: ten(),
}
def landed(r, k): return next(a["landed"] for a in r["air"] if a["id"] == str(k))
def moved(r): return sum(a["moved"] for a in r["air"])
def queue(r): return sum(a["queue"] for a in r["air"])
def closest(r): return min(max(q["h"] / 60, q["v"] / 25) if q["d"] < 1e8 else 9 for q in r["pairs"])
def up(r, k): return next((q[0] for q in next(a for a in r["ps"] if a["id"] == str(k))["tr"] if not q[8]), None)
def both(r): return all(a["moved"] > 10 for a in r["air"])
# what has to be true with the radio on, besides: no hit, no crash, no error
EXPECT = {
 "land20": lambda r: landed(r, 2) and landed(r, 2) - landed(r, 1) > 60, "tofinal": lambda r: up(r, 1) and landed(r, 2) and up(r, 1) > landed(r, 2) + 5, "tosame": lambda r: up(r, 1) and landed(r, 2) and (up(r, 1) > landed(r, 2) + 5 or landed(r, 2) > up(r, 1) + 60),      # (it stands on that runway already: the one that arrives circles until it is gone)
    
 "tobehind": lambda r: up(r, 1) and up(r, 2) and up(r, 2) - up(r, 1) > 12, "blocked": lambda r: landed(r, 2) and landed(r, 2) > 420 and queue(r) > 30, "far": lambda r: landed(r, 2) and landed(r, 2) < 215,
 "just": lambda r: landed(r, 2) and landed(r, 2) > 420,
 "beside": lambda r: landed(r, 2) and landed(r, 2) < 215, "wing": lambda r: landed(r, 2) and landed(r, 2) > 420, "enters": lambda r: r["air"][1]["ga"] >= 1 and not landed(r, 2), "lostland": lambda r: not landed(r, 2) and queue(r) > 300,
 "toside": lambda r: up(r, 1) and up(r, 1) < 45, "apart": lambda r: moved(r) == 0, "past": lambda r: moved(r) == 0, "ten": lambda r: all(landed(r, k) for k in range(1, 11)),
 "facetake": lambda r: up(r, 1) and not up(r, 2), "facetake2": lambda r: up(r, 1) and up(r, 2) and up(r, 2) - up(r, 1) > 20, "facefinal": lambda r: landed(r, 1) and landed(r, 2),
 "cross": both, "headon": both, "under": both, "mixed1": lambda r: moved(r) > 10, "mixed2": lambda r: moved(r) > 10, "floor": lambda r: min(a["low"] for a in r["air"]) > 140,
 "high": lambda r: moved(r) > 10, "noroom": lambda r: moved(r) > 10,
}
def main():
    a = [x for x in sys.argv[1:] if not x.startswith("-")]; v = "-v" in sys.argv; names = a or list(CASES); bad = []
    loss = float(os.environ.get("LOSS", 0))
    for n in names:
        for link in ((True,) if "-on" in sys.argv else (False,) if "-off" in sys.argv else (False, True)):
            c, dur = CASES[n](); r = run(n, c, dur, link, loss, verbose=v)
            if link:
                w = [] if not r["hits"] else ["HIT"]; w += ["CRASH"] if any(q["crash"] for q in r["air"]) else []; w += ["ERROR"] if any(q["err"] for q in r["air"]) else []
                if n in EXPECT and not EXPECT[n](r): w.append("NOT AS EXPECTED")
                print(f"  {n}: {'PASS' if not w else 'FAIL ' + ', '.join(w)}   (changed its height or heading {moved(r):.0f} s, circled {queue(r):.0f} s)", flush=True)
                if w: bad.append(n)
    print("ALL PASS" if not bad else "FAILED: " + " ".join(bad)); sys.exit(1 if bad else 0)
if __name__ == "__main__": main()
