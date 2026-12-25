"""diagrams.py OUTDIR : the drawings of the manual, as animated SVG (they move by themselves in every browser and on GitHub)"""
import math, sys
from pathlib import Path
OUT = Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
BG, INK, DIM, CY, AM, GR, RD, VI, GND, LINE = "#131824", "#eef4ff", "#a0b0cd", "#22d3ee", "#fbbf24", "#34d399", "#ff5470", "#a78bfa", "#2a3a33", "#33415f"
CSS = "text{font-family:system-ui,-apple-system,'Segoe UI',Roboto,'Noto Sans',sans-serif;fill:%s}.d{fill:%s}.b{font-weight:700}.m{font-family:ui-monospace,Consolas,'DejaVu Sans Mono',monospace}" % (INK, DIM)
PLANE = "M46 0C46 -4 38 -7 30 -7L-26 -7L-40 -24L-48 -24L-42 -5L-46 -1L-40 4L30 6C40 6 46 4 46 0Z"      # seen from the side, nose to the right
WING = "M10 1L-14 12L-22 12L-8 1Z"


def T(x, y, s, size=17, cls="", anchor="start", fill=None, extra=""):
    s = s.replace("&", "&amp;").replace("<", "&lt;")
    return '<text x="%g" y="%g" font-size="%g" class="%s" text-anchor="%s"%s%s>%s</text>' % (x, y, size, cls, anchor, ' style="fill:%s"' % fill if fill else "", " " + extra if extra else "", s)


def save(name, w, h, title, body, defs=""):
    (OUT / name).write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" role="img" aria-label="%s"><title>%s</title><style>%s</style><defs>%s</defs><rect width="%d" height="%d" rx="14" fill="%s"/>%s</svg>\n'
                            % (w, h, w, h, title, title, CSS, defs, w, h, BG, "".join(body)), encoding="utf-8")


def jet(sc=1, fill=INK): return '<g transform="scale(%g)"><path d="%s" fill="%s"/><path d="%s" fill="#8fa3c4"/></g>' % (sc, PLANE, fill, WING)


def smooth(P, n=24):
    """points of a soft curve through P"""
    o = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(n):
            t = k / n; o.append(tuple(.5 * (2 * p1[j] + (p2[j] - p0[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t + (3 * p1[j] - p0[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in (0, 1)))
    return o + [P[-1]]


def path(Q, close=False): return "M" + "L".join("%.1f %.1f" % q for q in Q) + ("Z" if close else "")


def fly(Q, dur, what, n=60, rot=True, hold=.06):
    """moves `what` along the points Q; the tilt follows the path"""
    L = [0]
    for a, b in zip(Q, Q[1:]): L.append(L[-1] + math.dist(a, b))
    P, A = [], []
    for k in range(n + 1):
        d = L[-1] * k / n; i = min(max(next((j for j, l in enumerate(L) if l >= d), len(L) - 1), 1), len(L) - 1); u = (d - L[i - 1]) / max(L[i] - L[i - 1], 1e-9)
        P.append((Q[i - 1][0] + (Q[i][0] - Q[i - 1][0]) * u, Q[i - 1][1] + (Q[i][1] - Q[i - 1][1]) * u)); A.append(math.degrees(math.atan2(Q[i][1] - Q[i - 1][1], Q[i][0] - Q[i - 1][0])))
    A = [sum(A[max(0, k - 2):k + 3]) / len(A[max(0, k - 2):k + 3]) for k in range(len(A))]
    kt = ";".join("%.4f" % (hold + (1 - 2 * hold) * k / n) for k in range(n + 1)); kt = "0;" + kt + ";1"; P = [P[0]] + P + [P[-1]]; A = [A[0]] + A + [A[-1]]
    a = '<animateTransform attributeName="transform" type="translate" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/>' % (dur, kt, ";".join("%.1f %.1f" % p for p in P))
    r = '<animateTransform attributeName="transform" type="rotate" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/>' % (dur, kt, ";".join("%.1f" % v for v in A)) if rot else ""
    m = len(P) // 2
    return '<g transform="translate(%.1f %.1f)">%s<g transform="rotate(%.1f)">%s%s</g></g>' % (P[m][0], P[m][1], a, A[m] if rot else 0, r, what)


def show(t0, t1, body, low=.28):
    """bright between t0 and t1 (parts of the round), else dim"""
    e = .012; K = [0, max(t0 - e, .001), max(t0, .002), min(t1, .998), min(t1 + e, .999), 1]; V = [low, low, 1, 1, low, low]
    if t0 <= 0: K, V = [0, t1, t1 + e, 1], [1, 1, low, low]
    if t1 >= 1: K, V = [0, t0 - e, t0, 1], [low, low, 1, 1]
    return lambda dur: '<g>%s<animate attributeName="opacity" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/></g>' % (body, dur, ";".join("%.4f" % k for k in K), ";".join("%g" % v for v in V))


# 1. a whole flight -------------------------------------------------------------------------------------------------
def flight():
    w, h, g, D = 1100, 380, 300, 16
    Q = [(60, g - 8), (150, g - 8), (200, g - 9)] + smooth([(200, g - 9), (300, 190), (390, 110), (470, 96)]) + [(640, 96)] + smooth([(640, 96), (710, 110), (770, 150), (850, 196)], 16) + smooth([(850, 196), (960, 262), (1000, g - 11), (1050, g - 8)], 16)
    b = ['<rect x="0" y="%d" width="%d" height="%d" fill="%s"/>' % (g, w, h - g - 14, GND), '<rect x="0" y="%d" width="%d" height="28" rx="14" fill="%s"/>' % (h - 28, w, GND)]
    for x0, x1, n in ((40, 250, "HOME"), (930, 1080, "LAKE")): b.append('<rect x="%d" y="%d" width="%d" height="8" fill="#56607a"/>' % (x0, g, x1 - x0)); b.append(T((x0 + x1) / 2, g + 30, n, 16, "m b", "middle", VI))
    b.append('<path d="%s" fill="none" stroke="%s" stroke-width="3" stroke-dasharray="3 8" stroke-linecap="round"/>' % (path(Q), CY))
    S = [(0, .20, 40, 226, "1", "Takeoff", "full power, straight on"), (.20, .42, 180, 92, "2", "Climb", "up to cruise height"), (.42, .60, 480, 62, "3", "Cruise", "follows the route"), (.60, .75, 750, 92, "4", "Descent", "slows down, lines up"), (.75, .90, 900, 176, "5", "Final approach", "down the glideslope"), (.90, 1, 640, 338, "6", "Touchdown", "nose up, then rolls to a stop")]
    for t0, t1, x, y, n, a, c in S:
        b.append(show(t0, t1, '<circle cx="%g" cy="%g" r="14" fill="%s"/>' % (x, y - 6, "#ff4d8d") + T(x, y, n, 17, "b", "middle", "#fff") + T(x + 24, y - 4, a, 20, "b") + T(x + 24, y + 16, c, 15, "d"), .4)(D))
    b.append(fly(Q, D, jet(.72))); save("flight.svg", w, h, "A flight from takeoff to landing: takeoff, climb, cruise, descent, final approach, touchdown", b)


# 3D ----------------------------------------------------------------------------------------------------------------
class V3:
    def __init__(s, cx, cy, k, az=24, el=34): s.c = (cx, cy, k); s.a, s.e = math.radians(az), math.radians(el)
    def __call__(s, p):      # x = right wing, y = up, z = ahead
        x, y, z = p; X = x * math.cos(s.a) + z * math.sin(s.a); Z = -x * math.sin(s.a) + z * math.cos(s.a)
        return s.c[0] + s.c[2] * X, s.c[1] - s.c[2] * (y * math.cos(s.e) + Z * math.sin(s.e))
    def poly(s, P, fill, st="#0b1020", extra="", inner=""): return '<polygon points="%s" fill="%s" stroke="%s" stroke-width="1.2" stroke-linejoin="round"%s>%s</polygon>' % (s.pts(P), fill, st, extra, inner)
    def pts(s, P): return " ".join("%.1f,%.1f" % s(p) for p in P)


def body3(v):
    """a small plane from behind: tail first is nearest, so draw from the front to the back"""
    A, B, C = "#dfe7f5", "#b7c4dd", "#8b9bbb"; o = []
    r, z0, z1 = .55, -5.2, 5.4
    ring = lambda z, q: [(q * math.sin(k * math.pi / 4 + math.pi / 8), q * math.cos(k * math.pi / 4 + math.pi / 8) + .05, z) for k in range(8)]
    F, R = ring(z1, .28), ring(4.4, r); K = ring(z0, .26); M = ring(-2.6, r)
    def tube(P, Q):
        for i in range(8):
            j = (i + 1) % 8; n = (i + .5) * math.pi / 4 + math.pi / 8; vis = math.cos(n) * math.sin(v.e) * 1 + 0
            if math.cos(n) > -.45: o.append(v.poly([P[i], P[j], Q[j], Q[i]], A if math.cos(n) > .6 else B if math.sin(n) > 0 else C))
    wing = lambda s: v.poly([(s * .4, 0, 1.5), (s * 5.6, .12, .55), (s * 5.6, .12, -.45), (s * .4, 0, -.9)], A)
    tube(F, R); o += [wing(-1)]; tube(R, M); o += [wing(1)]
    for s in (-1, 1): o.append(v.poly([(s * 1.35, -.12, .9), (s * 1.95, -.12, .9), (s * 1.95, -.12, -1.3), (s * 1.35, -.12, -1.3)], C)); o.append(v.poly([(s * 1.35, .1, .9), (s * 1.95, .1, .9), (s * 1.95, .1, -1.3), (s * 1.35, .1, -1.3)], B))
    tube(M, K); return o


def flap(v, hinge, chord, sign, dur=4.2, deg=30, col=AM):
    """hinge = two points; chord = vector to the rear; sign = direction of the rear edge (vector up or right)"""
    def at(a): d = math.radians(a * deg); return [hinge[0], hinge[1]] + [tuple(p[i] + chord * (-math.cos(d) if i == 2 else 0) + chord * math.sin(d) * sign[i] for i in range(3)) for p in (hinge[1], hinge[0])]
    a = '<animate attributeName="points" dur="%gs" repeatCount="indefinite" calcMode="spline" keyTimes="0;.12;.3;.8;.95;1" keySplines="0 0 1 1;.4 0 .2 1;0 0 1 1;.4 0 .2 1;0 0 1 1" values="%s"/>' % (dur, ";".join(v.pts(at(q)) for q in (0, 0, 1, 1, 0, 0)))
    return v.poly(at(1), col, "#0b1020", "", a), at


def arrow(v, p, d, dur=4.2):
    (x, y), (x2, y2) = v(p), v(tuple(p[i] + d[i] for i in range(3))); L = math.dist((x, y), (x2, y2)); ux, uy = (x2 - x) / L, (y2 - y) / L
    P = "M%.1f %.1fL%.1f %.1fM%.1f %.1fL%.1f %.1fL%.1f %.1f" % (x, y, x2, y2, x2 - 10 * ux - 7 * uy, y2 - 10 * uy + 7 * ux, x2, y2, x2 - 10 * ux + 7 * uy, y2 - 10 * uy - 7 * ux)
    return '<path d="%s" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"><animate attributeName="opacity" dur="%gs" repeatCount="indefinite" keyTimes="0;.12;.3;.8;.95;1" values="0;0;1;1;0;0"/></path>' % (P, CY, dur)


def tailplane(v, C="#dfe7f5"):
    fin = v.poly([(0, .3, -3.6), (0, 2.1, -4.9), (0, 2.1, -5.25), (0, .3, -4.95)], "#c9d5ea")
    return [v.poly([(s * .15, .1, -3.9), (s * 2.1, .1, -4.6), (s * 2.1, .1, -4.95), (s * .15, .1, -4.85)], C) for s in (-1, 1)], fin


def flaps():
    w, h, D = 1100, 400, 4.2; b = []
    for i, (t, l1, l2) in enumerate((("NOSE UP", "The rear edges at the tail", "go UP."), ("ROLL RIGHT", "Right wing: rear edge UP.", "Left wing: rear edge DOWN."), ("NOSE RIGHT", "The rear edge of the rudder", "goes to the RIGHT."))):
        x = 20 + 360 * i; b.append('<rect x="%d" y="20" width="340" height="360" rx="10" fill="#1b2233"/>' % x); b.append(T(x + 170, 54, t, 21, "m b", "middle", CY)); b.append(T(x + 170, 336, l1, 17, "", "middle")); b.append(T(x + 170, 360, l2, 17, "", "middle"))
        v = V3(x + 166, 192, 27); b += body3(v); tp, fin = tailplane(v); b += tp
        if i == 0:
            for s in (-1, 1): p, at = flap(v, [(s * .2, .1, -4.87), (s * 2.1, .1, -4.97)], .95, (0, 1, 0)); b.append(p)
            b.append(fin); b += [arrow(v, (s * 1.5, .75, -5.9), (0, 1.5, 0)) for s in (-1, 1)]
        elif i == 1:
            b.append(fin)
            for s in (-1, 1): p, at = flap(v, [(s * 3.4, .07, -.68), (s * 5.55, .12, -.47)], .95, (0, s, 0)); b.append(p); b.append(arrow(v, (s * 4.5, .1 + s * .7, -1.6), (0, s * 1.6, 0)))
        else:
            b.append(fin); p, at = flap(v, [(0, .45, -4.98), (0, 2.1, -5.27)], .95, (1, 0, 0)); b.append(p); b.append(arrow(v, (.75, 1.5, -6), (1.7, 0, 0)))
    save("flaps.svg", w, h, "How the flaps must move in the setup, seen from behind: nose up, roll right, nose right", b)


def layout():
    w, h = 1100, 520; v = V3(520, 268, 66, 0, 90); b = []
    A, B, C = "#dfe7f5", "#c3cfe4", "#8b9bbb"; R = 90      # from above, the nose to the left
    P = lambda x, z: (560 - z * 62, 262 + x * 40)
    def pg(L, f, e=""): return '<polygon points="%s" fill="%s" stroke="#0b1020" stroke-width="1.5"%s/>' % (" ".join("%.1f,%.1f" % P(*q) for q in L), f, e)
    for s in (-1, 1): b += [pg([(s * .5, 1.5), (s * 5.4, .5), (s * 5.4, -.6), (s * .5, -1.1)], A), pg([(s * 3.3, -.86), (s * 5.35, -.61), (s * 5.35, -1.0), (s * 3.3, -1.3)], AM), pg([(s * .2, -4.1), (s * 2.1, -4.7), (s * 2.1, -5.05), (s * .2, -5.0)], A), pg([(s * .25, -5.0), (s * 2.1, -5.05), (s * 2.1, -5.4), (s * .25, -5.45)], AM), pg([(s * 1.5, 1.0), (s * 2.1, 1.0), (s * 2.1, -1.3), (s * 1.5, -1.3)], C)]
    b.append('<path d="M%.0f %.0f C%.0f %.0f %.0f %.0f %.0f %.0f L%.0f %.0f L%.0f %.0f L%.0f %.0f L%.0f %.0f C%.0f %.0f %.0f %.0f %.0f %.0fZ" fill="%s" stroke="#0b1020" stroke-width="1.5"/>' % (*P(0, 6), *P(-.6, 5.9), *P(-.62, 5), *P(-.62, 4.2), *P(-.62, -2.8), *P(0, -5.3), *P(.62, -2.8), *P(.62, 4.2), *P(.62, 5), *P(.6, 5.9), *P(0, 6), B))
    b.append(pg([(-.06, -4.2), (.06, -4.2), (.06, -5.1), (-.06, -5.1)], "#fff")); b.append(pg([(-.1, -5.1), (.1, -5.1), (.1, -5.7), (-.1, -5.7)], AM))
    for q, c, r in (((-.0, 1.35), "#4c9950", 0), ((0, 1.0), "#d9c65a", 0), ((0, .65), "#a33", 0)): x, y = P(*q); b.append('<rect x="%.1f" y="%.1f" width="20" height="20" fill="%s" stroke="#0b1020" stroke-width="1.5"/>' % (x - 10, y - 10, c))
    for q in ((0, 4.2), (-1.0, -.35), (1.0, -.35)): x, y = P(*q); b.append('<ellipse cx="%.1f" cy="%.1f" rx="12" ry="6" fill="#0b1020" stroke="%s" stroke-width="2.5"/>' % (x, y, VI))
    x, y = P(0, .1); b.append('<circle cx="%.1f" cy="%.1f" r="9" fill="#fff" stroke="#0b1020" stroke-width="2"/><path d="M%.1f %.1fv-9a9 9 0 0 1 9 9zM%.1f %.1fv9a9 9 0 0 1 -9 -9z" fill="#0b1020"/>' % (x, y, x, y, x, y))
    def tag(p, at, t, s, an="start"):
        x, y = P(*p); X, Y = at; q = 12 if an == "start" else -12 if an == "end" else 0; b.append('<path d="M%.1f %.1fL%.1f %.1f" stroke="%s" stroke-width="2"/><circle cx="%.1f" cy="%.1f" r="4.5" fill="%s"/>' % (x, y, X, Y, CY, x, y, CY)); b.append(T(X + q, Y + 1, t, 18, "b", an)); b.append(T(X + q, Y + 21, s, 15, "d", an))
    tag((-.1, 1.0), (430, 60), "Computer + 2 routers", "touching, or joined by wired modems", "end"); tag((-4.5, -.95), (690, 48), "One flap on each wing", "leans the plane (ailerons)"); tag((-1.2, -5.25), (925, 112), "Flaps at the tail", "nose up/down"); tag((.02, -5.6), (925, 330), "Rudder", "nose left/right"); tag((1.8, -1.2), (690, 440), "Engines", "one on each side, or more"); tag((0, 4.2), (230, 400), "Nose wheel", "one that steers is best", "end"); tag((1.0, -.35), (470, 470), "Main wheels", "a little behind the balance point", "end")
    b.append(T(68, 262, "NOSE", 16, "m b", "start", VI)); x, y = P(0, .1); b.append('<path d="M%.1f %.1fL330 170" stroke="%s" stroke-width="2"/>' % (x, y, DIM)); b.append(T(320, 164, "Balance point", 18, "b", "end")); b.append(T(320, 184, "(centre of mass)", 15, "d", "end"))
    save("layout.svg", w, h, "A plane from above: where computer, routers, flaps, engines and wheels go", b)


HILLS = [(0, 300), (120, 296), (210, 250), (280, 178), (330, 150), (385, 186), (440, 262), (520, 288), (600, 280), (690, 214), (740, 200), (800, 236), (870, 292), (980, 300)]


def terrain():
    w, h, D = 1100, 700, 11; b = []
    for k, (t, s) in enumerate((("With only a terrain line", "It flies the whole way above one height: the highest mountain you told it, plus 40 m."), ("With a terrain map", "It knows every hill, flies lower and goes round peaks that are too high."))):
        y0 = 340 * k; H = smooth([(60 + x, y0 + y) for x, y in HILLS], 10); b.append('<g transform="translate(0 %d)"></g>' % y0)
        b.append(T(40, y0 + 42, t, 21, "b", fill=CY)); b.append(T(40, y0 + 66, s, 16, "d"))
        b.append('<path d="%s" fill="%s" stroke="#4d6b5b" stroke-width="2"/>' % (path([(20, y0 + 322)] + [(20, y0 + 300)] + H + [(1080, y0 + 300), (1080, y0 + 322)], True), GND))
        for x0, x1 in ((40, 150), (960, 1070)): b.append('<rect x="%d" y="%d" width="%d" height="7" fill="#8391b3"/>' % (x0, y0 + 299, x1 - x0))
        if k == 0:
            b.append('<path d="M150 %dH980" stroke="%s" stroke-width="2.5" stroke-dasharray="10 7"/>' % (y0 + 148, RD)); b.append(T(1062, y0 + 153, "your line", 15, "b", "end", RD)); Q = [(60, y0 + 291), (110, y0 + 291)] + smooth([(110, y0 + 291), (190, y0 + 190), (260, y0 + 108), (330, y0 + 100)]) + [(740, y0 + 100)] + smooth([(740, y0 + 100), (820, y0 + 118), (900, y0 + 210), (985, y0 + 288), (1040, y0 + 291)])
        else:
            Q = [(60, y0 + 291), (110, y0 + 291)] + smooth([(110, y0 + 291), (200, y0 + 218), (300, y0 + 116), (392, y0 + 118), (520, y0 + 190), (640, y0 + 178), (790, y0 + 164), (880, y0 + 226), (985, y0 + 288), (1040, y0 + 291)])
        b.append('<path d="%s" fill="none" stroke="%s" stroke-width="3" stroke-dasharray="3 8" stroke-linecap="round"/>' % (path(Q), CY)); b.append(fly(Q, D, jet(.55)))
    b.append(T(550, 690, "Not to scale. The plane cannot see hills by itself: you tell it, or you load the map.", 15, "d", "middle")); save("terrain.svg", w, h, "Terrain line and terrain map compared", b)


def hill():
    w, h, D = 1100, 330, 9; g = 270; b = ['<rect x="0" y="%d" width="%d" height="%d" fill="%s"/>' % (g, w, 30, GND), '<rect x="0" y="%d" width="%d" height="40" rx="14" fill="%s"/>' % (h - 44, w, GND)]
    H = smooth([(330, g), (400, g - 24), (455, g - 106), (490, g - 124), (530, g - 100), (590, g - 22), (660, g)]); b.append('<path d="%s" fill="#3a5146" stroke="#5a7a69" stroke-width="2"/>' % path(H, True)); b.append('<rect x="700" y="%d" width="370" height="8" fill="#8391b3"/>' % g); b.append(T(1040, g + 36, "RUNWAY", 16, "m b", "end", VI))
    b.append('<path d="M176 %.0fL760 %d" stroke="%s" stroke-width="2.5" stroke-dasharray="9 7"/>' % (g - 4 - 584 * .155, g - 4, RD)); b.append(T(44, g - 86, "Normal angle:", 17, "b", fill=RD)); b.append(T(44, g - 64, "hits the hill", 15, "d"))
    Q = [(60, 62)] + [(200, 62)] + smooth([(200, 62), (290, 66), (380, 92)]) + smooth([(380, 92), (560, 152), (770, 226), (862, g - 11)]) + [(1010, g - 8)]
    b.append('<path d="%s" fill="none" stroke="%s" stroke-width="3" stroke-dasharray="3 8" stroke-linecap="round"/>' % (path(Q), CY)); b.append(T(590, 112, "Steeper: passes 15 m above the top", 19, "b", fill=CY)); b.append(T(590, 136, "and touches down further along the runway", 15, "d")); b.append(fly(Q, D, jet(.62)))
    save("hill.svg", w, h, "A hill before the runway: the plane comes in steeper and passes above it", b)


def tcas():
    w, h, D = 1100, 380, 10; m = 196; b = []
    A = [(70, m - 12), (330, m - 12)] + smooth([(330, m - 12), (440, m - 44), (545, m - 82), (660, m - 82), (800, m - 30), (870, m - 12)]) + [(1030, m - 12)]
    B = [(1030, m + 12), (770, m + 12)] + smooth([(770, m + 12), (660, m + 44), (555, m + 82), (440, m + 82), (300, m + 30), (230, m + 12)]) + [(70, m + 12)]
    for Q, c in ((A, CY), (B, VI)): b.append('<path d="%s" fill="none" stroke="%s" stroke-width="3" stroke-dasharray="3 8" stroke-linecap="round"/>' % (path(Q), c))
    mir = lambda s: '<g transform="scale(1 -1)">%s</g>' % s; b.append(fly(A, D, jet(.72, "#d8fbff"))); 
    R = [(x, y) for x, y in B]; b.append(fly_left(R, D, jet(.72, "#e6deff")))
    def say(t0, t1, x, y, s, c, an): return show(t0, t1, T(x, y, "“" + s + "”", 24, "b", an, c), 0)(D)
    b += [say(.24, .34, 550, 40, "Traffic, traffic", AM, "middle"), say(.36, .56, 60, 70, "Climb, climb", CY, "start"), say(.36, .56, 1040, 330, "Descend, descend", VI, "end"), say(.66, .84, 550, 40, "Clear of conflict", GR, "middle")]
    b.append('<path d="M550 %dV%d" stroke="%s" stroke-width="2" stroke-dasharray="4 5"/>' % (m - 66, m + 66, AM)); b.append(T(562, m + 6, "40 m", 18, "b", fill=AM)); b.append(T(550, 366, "The higher one climbs, the lower one descends. Then both go back to their own height.", 16, "d", "middle"))
    save("tcas.svg", w, h, "Two aircraft meet: one climbs, one descends", b)


def fly_left(Q, D, what):
    """the same for a plane that flies to the left: drawn in a mirror"""
    M = [(-x, y) for x, y in Q]; return '<g transform="scale(-1 1)">%s</g>' % fly(M, D, what)


def runway():
    w, h, D = 1100, 300, 8; b = []; y = 150
    b.append('<rect x="250" y="%d" width="600" height="64" rx="3" fill="#4a546e"/><path d="M345 %dH755" stroke="#fff" stroke-width="4" stroke-dasharray="34 22"/>' % (y - 32, y))
    for x, t, r in ((296, "09", 0), (804, "27", 0)): b.append('<g transform="translate(%d %d) rotate(%d)">%s</g>' % (x, y + (0), r, T(0, 9, t, 28, "b", "middle", "#fff")))
    b.append(T(250, y + 78, "FAR/09", 21, "m b", "start", CY)); b.append(T(250, y + 102, "land and take off flying EAST (090)", 16, "d")); b.append(T(850, y + 78, "FAR/27", 21, "m b", "end", VI)); b.append(T(850, y + 102, "land and take off flying WEST (270)", 16, "d", "end"))
    for x, s, c in ((120, 1, CY), (980, -1, VI)): b.append('<path d="M%d %dh%d m%d -11 l%d 11 l%d 11" fill="none" stroke="%s" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"><animateTransform attributeName="transform" type="translate" dur="1.8s" repeatCount="indefinite" values="0 0;%d 0;0 0"/></path>' % (x - s * 40, y, s * 80, -s * 13, s * 13, -s * 13, c, s * 14))
    b.append(T(550, 58, "One runway, two names", 21, "b", "middle")); b.append(T(550, 84, "The number is the direction you fly in, divided by 10.", 16, "d", "middle")); save("runway.svg", w, h, "One runway has two names, one for each direction", b)


def hover():
    w, h, D = 1100, 360, 12; g = 290; b = ['<rect x="0" y="%d" width="%d" height="%d" fill="%s"/>' % (g, w, 30, GND), '<rect x="0" y="%d" width="%d" height="44" rx="14" fill="%s"/>' % (h - 44, w, GND), '<rect x="430" y="%d" width="240" height="7" fill="%s"/>' % (g, AM)]
    q = '<path d="M-52 -12H52" stroke="%s" stroke-width="5" stroke-linecap="round"/><rect x="-22" y="-12" width="44" height="22" rx="4" fill="%s"/><path d="M-18 10V22M18 10V22" stroke="%s" stroke-width="4"/>' % (DIM, INK, DIM)
    for x in (-50, 50): q += '<ellipse cx="%d" cy="-20" rx="28" ry="3.5" fill="%s" opacity=".85"><animate attributeName="rx" dur=".22s" repeatCount="indefinite" values="28;8;28"/></ellipse><path d="M%d -20V-12" stroke="%s" stroke-width="3"/>' % (x, CY, x, DIM)
    c = 550; P = [(c, g - 24), (c, g - 24), (c, g - 76), (c, g - 76), (c + 26, g - 76), (c - 26, g - 76), (c, g - 76), (c, g - 76), (c, g - 92), (c, g - 76), (c, g - 76), (c, g - 76)]; A = [0, 0, 0, 0, 12, -12, 0, 0, 0, 0, 0, 0]; K = [0, .08, .24, .32, .42, .54, .62, .68, .76, .84, .9, 1]
    kt = ";".join("%g" % k for k in K); b.append('<g transform="translate(%d %d)"><animateTransform attributeName="transform" type="translate" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/><g><animateTransform attributeName="transform" type="rotate" dur="%gs" repeatCount="indefinite" keyTimes="%s" values="%s"/>%s</g></g>' % (c, g - 76, D, kt, ";".join("%g %g" % p for p in P), D, kt, ";".join(map(str, A)), q))
    for s in (-1, 1): b.append('<path d="M%d %dH%d" stroke="%s" stroke-width="2.5"/><path d="M%d %dv-150" stroke="%s" stroke-width="2" stroke-dasharray="6 6"/>' % (c + s * 86, g - 118 + 60, c + s * 330, GR, c + s * 330, g, GR)); b.append(T(c + s * 208, g - 70, "15 blocks free", 18, "b", "middle", GR))
    S = [(.08, .30, "1", "Climbs 3 blocks"), (.30, .64, "2", "Leans a little each way"), (.64, .86, "3", "Learns how strong it is"), (.86, 1, "4", "Hovers and waits for you")]
    for i, (t0, t1, n, t) in enumerate(S): x = 44 + 262 * i; b.append(show(t0, t1, '<circle cx="%d" cy="42" r="14" fill="#ff4d8d"/>' % x + T(x, 48, n, 17, "b", "middle", "#fff") + T(x + 23, 48, t, 18, "b"), .4)(D))
    save("hover.svg", w, h, "The first flight of a helicopter: it climbs 3 blocks and makes small test movements", b)


for f in (flight, flaps, layout, terrain, hill, tcas, runway, hover): f()
print(sorted((p.name, p.stat().st_size) for p in OUT.glob("*.svg")))
