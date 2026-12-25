"""tutorial.py OUTDIR SETUPSHOTS : the pictures that only the server tutorial needs. SETUPSHOTS = pages of `setup check` (tools/sim/harness.lua, SETUPSHOT)"""
import sys
from pathlib import Path
OUT, SHOTS = Path(sys.argv[1]), Path(sys.argv[2]); sys.argv = [sys.argv[0], str(OUT), str(SHOTS), str(SHOTS), str(SHOTS)]
import gif; from cells import *
import importlib.util
src = (Path(__file__).parent / "diagrams.py").read_text(encoding="utf-8").split("def flight():")[0]; D = {}; exec(compile(src, "diagrams.py", "exec"), D)
T, save, INK, DIM, CY, AM, GR, RD, LINE, GND = (D[k] for k in ("T", "save", "INK", "DIM", "CY", "AM", "GR", "RD", "LINE", "GND"))
PINK = "#ff4d8d"


def box(x, y, w, h, fill="#1b2334", line=LINE, r=10, extra=""): return '<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="%s" stroke="%s" stroke-width="2"%s/>' % (x, y, w, h, r, fill, line, extra)


def on(t0, t1, body, dur, off=0):
    """seen between t0 and t1 (parts of the round)"""
    e = .008; K, V = [0], [off if t0 > 0 else 1]
    if t0 > 0: K += [t0 - e, t0]; V += [off, 1]
    if t1 < 1: K += [t1 - e, t1]; V += [1, off]
    K.append(1); V.append(V[-1])
    return '<g opacity="%g">%s<animate attributeName="opacity" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/></g>' % (V[0], body, dur, ";".join("%.3f" % k for k in K), ";".join("%g" % v for v in V))


def download():
    B = [T(30, 44, "On the page of the latest release, scroll down to", 19, "b"), T(494, 44, "Assets", 19, "b", fill=CY), T(568, 44, "and click your file", 19, "b")]
    R = [("Protopilot.exe", "Windows", "double-click it"), ("Protopilot-linux.tar.gz", "Linux", "unpack, double-click Protopilot-linux"), ("Protopilot-VERSION.zip", "Mac", "unpack it, README.md inside")]
    for i, (f, o, h) in enumerate(R):
        y = 72 + i * 74; B += [box(30, y, 330, 56), '<path d="M50 %gv18m-7 -7l7 7l7 -7M42 %gh16" fill="none" stroke="%s" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>' % (y + 15, y + 42, CY), T(74, y + 35, f, 18, "m b"),
              '<path d="M372 %gh44m-9 -8l9 8l-9 8" fill="none" stroke="%s" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>' % (y + 28, AM), T(434, y + 25, o, 19, "b"), T(434, y + 47, h, 16, "d")]
    B.append(T(30, 316, "“Source code” is not what you need.", 16, "d")); save("tut-download.svg", 800, 336, "Which file to download: Protopilot.exe for Windows, the tar.gz for Linux, the zip for Mac", B)


def mods():
    B = []; M = ["Create + Create Aeronautics", "CC: Tweaked", "CC: Relative Routing", "CC: Sable"]
    for x, h, s in ((30, "On the server", "the owner puts them into mods/"), (420, "On the PC of every player", "the same four, the same versions")):
        B += [box(x, 24, 350, 264), T(x + 22, 60, h, 21, "b"), T(x + 22, 84, s, 15, "d")]
        for i, m in enumerate(M): y = 104 + i * 44; B += [box(x + 18, y, 314, 36, "#24304a", "#24304a", 7), '<path d="M%g %gl6 7l12 -14" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>' % (x + 32, y + 18, GR), T(x + 64, y + 24, m, 17, "b")]
    B += [T(400, 164, "=", 30, "b", "middle", AM), T(30, 326, "Only on your PC, and only for a map of the land:", 16, "d"), T(394, 326, "Distant Horizons", 16, "b")]
    save("tut-mods.svg", 800, 350, "The four mods are needed on the server and on the PC of every player", B)


def craft(x, y, s):
    """a small plane of blocks, from the side, nose to the right"""
    P = ["......................", "T.....................", "TT.......CCC..........", "BBBBBBBBBBBBBBBBBBBN..", ".BBBBBBWWWWWWBBBBBNN..", "....w.........w......."]; C = {"T": "#b9cdf0", "B": "#8f7a4e", "C": "#7dd3fc", "N": "#c9a45c", "W": "#dfe7f5", "w": "#4a5570"}
    return "".join('<rect x="%g" y="%g" width="%g" height="%g" fill="%s" stroke="#131824" stroke-width="1"/>' % (x + i * s, y + j * s, s, s, C[c]) for j, r in enumerate(P) for i, c in enumerate(r) if c != ".")


def click(x, y): return '<g><path d="M%g %gl0 26l7 -6l5 11l6 -3l-5 -11l9 -1z" fill="#fff" stroke="#131824" stroke-width="2"/><circle cx="%g" cy="%g" r="13" fill="none" stroke="%s" stroke-width="4"/></g>' % (x, y, x, y, PINK)


def quill():
    d = 14; s = 20; x, y = 170, 100; X0, Y0, X1, Y1 = x - 20, y - 4, x + 20 * s + 14, y + 6 * s + 6
    B = ['<rect x="0" y="%g" width="800" height="120" fill="%s"/>' % (y + 6 * s, GND), craft(x, y, s)]
    dot = lambda a, b: '<rect x="%g" y="%g" width="16" height="16" fill="none" stroke="%s" stroke-width="4"/>' % (a - 8, b - 8, CY)
    B += [on(.08, .96, dot(X0, Y1), d), on(.30, .96, dot(X1, Y0), d), on(.32, .96, '<rect x="%g" y="%g" width="%g" height="%g" fill="%s" fill-opacity=".10" stroke="%s" stroke-width="3" stroke-dasharray="9 6"/>' % (X0, Y0, X1 - X0, Y1 - Y0, CY, CY), d),
          on(.05, .20, click(X0, Y1), d), on(.27, .42, click(X1, Y0), d), on(.52, .62, click(400, 150), d)]
    B += [on(.64, .96, box(230, 116, 340, 104, "#0d121d", AM) + T(250, 146, "Schematic Name:", 16, "d") + box(250, 156, 224, 40, "#1b2334", LINE, 6) + T(262, 182, "Skylark", 18, "m b") + box(486, 156, 66, 40, "#0f6b4f", "#0f6b4f", 6) + T(519, 182, "Save", 16, "b", "middle"), d), on(.80, .92, click(519, 178), d)]
    for a, b, n, t in ((0, .25, "1", "Right-click one corner, low down"), (.25, .48, "2", "Right-click the opposite corner, up in the air: hold Ctrl"), (.48, .64, "3", "Everything inside the box? Right-click again"), (.64, 1, "4", "Type a name and save")):
        B.append(on(a, b, '<circle cx="46" cy="42" r="18" fill="%s"/>' % PINK + T(46, 49, n, 20, "b", "middle") + T(76, 49, t, 21, "b"), d))
    save("tut-quill.svg", 800, 300, "Save the aircraft with the Schematic and Quill: two corners, check the box, name, save", B)


# ---- the computer's own window: white on black, as the game writes it
def page(L):
    R = [[(32, 0, 15)] * 51 for _ in range(19)]
    for y, parts in enumerate(L):
        x = 0
        for s, c in parts:
            for ch in s: R[y][x] = (ord(ch), c, 15); x += 1
    return R


def cursor(R, y, x): Q = [list(r) for r in R]; Q[y][x] = (95, 0, 15); return Q


def drag():
    W, Y, G = 0, 4, 5; K = 2; ver = [("CraftOS 1.9", Y)]; F, D_ = [], []
    def add(im, t): F.append(im); D_.append(int(t * 1000))
    def canvas(R, icon=None, cap=""):
        a = draw(R, GAME, K); im = Image.new("RGB", (a.width + 190, a.height + 46), (0x13, 0x18, 0x24)); im.paste(a, (190, 46)); d = ImageDraw.Draw(im); f = ImageFont.truetype(FONT, 17); g = ImageFont.truetype(FONT, 13)
        d.text((14, 13), cap, font=f, fill=(0xee, 0xf4, 0xff)); d.rounded_rectangle((14, 60, 172, 200), 8, fill=(0x1b, 0x23, 0x34), outline=(0x33, 0x41, 0x5f), width=2); d.text((26, 70), "Downloads", font=g, fill=(0xa0, 0xb0, 0xcd))
        x, y = icon or (66, 104)
        d.rounded_rectangle((x, y, x + 44, y + 54), 5, fill=(0x22, 0xd3, 0xee) if icon else (0x7d, 0xd3, 0xfc)); d.text((x + 8, y + 18), "LUA", font=g, fill=(6, 10, 20)); d.text((x - 32, y + 58), "protopilot.lua", font=g, fill=(0xee, 0xf4, 0xff))
        if icon: d.polygon([(x + 34, y + 40), (x + 34, y + 66), (x + 41, y + 60), (x + 47, y + 71), (x + 53, y + 68), (x + 47, y + 57), (x + 56, y + 56)], fill=(255, 255, 255), outline=(6, 10, 20))
        return im
    a = page([ver, [("> ", Y)]]); add(canvas(cursor(a, 1, 2), None, "Open the computer in the aircraft"), 1.8)
    c = "Drag the file onto the game window"
    for i in range(9): u = i / 8; add(canvas(cursor(a, 1, 2), (int(66 + 330 * u), int(104 + 70 * u)), c), .5 if i == 0 else .09)
    add(canvas(cursor(a, 1, 2), (396, 174), c), .6)
    b = page([ver, [("> ", Y)], [("Transferring protopilot.lua", W)], [("> ", Y)]]); add(canvas(cursor(b, 3, 2), None, c), 1.4)
    c = "Type  protopilot  and press Enter"
    for i in range(1, 11): q = page([ver, [("> ", Y)], [("Transferring protopilot.lua", W)], [("> ", Y), ("protopilot"[:i], W)]]); add(canvas(cursor(q, 3, 2 + i), None, c), .13)
    add(F[-1], .9); base = [ver, [("> ", Y)], [("Transferring protopilot.lua", W)], [("> ", Y), ("protopilot", W)]]; c = "It unpacks itself and starts"
    for i in range(1, 7, 2): add(canvas(page(base + [[("Unpacking " + "." * i, W)]]), None, c), .4)
    N = ["aircraft.txt", "clone.lua", "fms.lua", "mcdu.lua", "setup.lua", "startup.lua"]
    add(canvas(page(base + [[("Unpacking ........", W)]] + [[("  " + n, W)] for n in N]), None, c), .7)
    add(canvas(page(base + [[("Unpacking ........", W)]] + [[("  " + n, W)] for n in N] + [[("Protopilot for Skylark is ready. It starts in 3 seco", G)][:1] if False else [("Protopilot for Skylark is ready. It starts in 3", G)], [("seconds.", G)]]), None, c), 3)
    pal = F[-1].copy(); pal.paste(F[5].crop((0, 0, pal.width, pal.height // 2)), (0, pal.height // 2)); pal = pal.quantize(128, method=1, dither=0); Q = [i.quantize(palette=pal, dither=0) for i in F]
    Q[0].save(OUT / "tut-drag.gif", save_all=True, append_images=Q[1:], duration=D_, loop=0, optimize=False, disposal=1); print("tut-drag.gif", len(Q), "%.0f s" % (sum(D_) / 1000), (OUT / "tut-drag.gif").stat().st_size // 1024, "KB")


def setup():
    f = sorted(SHOTS.glob("shot_s*")); keep = gif.draw; gif.draw = lambda p, pal, k=2, **q: keep(p, GAME, k, **q)
    gif.make("tut-setup.gif", [(f[0], 2.6, "PUSH"), (f[1], 3.6, "ALL RIGHT"), (f[2], 3.6, "ALL RIGHT"), (f[3], 3.6, "ALL RIGHT")]); gif.draw = keep


for q in (download, mods, quill, drag, setup): q()
