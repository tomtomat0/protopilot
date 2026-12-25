"""gif.py OUTDIR SHOTDIR(a) (b) (h) : short animations of the real screens, with a tap marker"""
import sys; from cells import *
OUT, A, B, H = map(Path, sys.argv[1:5]); K = 2


def find(p, s):      # middle of a word on the screen -> (column, row)
    for y, r in enumerate(load(p)):
        t = "".join(chr(c) if 32 <= c < 127 else "~" for c, _, _ in r); x = t.rfind(s) if y > 14 else t.find(s)
        if x >= 0: return x + (len(s) + 1) / 2, y + 1
    raise SystemExit("no %r on %s" % (s, p))


def ring(im, at, step):
    x, y = (5 + (at[0] - .5) * 6) * K, (5 + (at[1] - .5) * 9) * K; s = 4; o = Image.new("RGBA", (im.width * s, im.height * s)); d = ImageDraw.Draw(o)
    r = (17, 11, 15, 22)[step]; a = (255, 255, 200, 90)[step]
    d.ellipse([(v + q * r) * s for q, v in ((-1, x), (-1, y), (1, x), (1, y))], outline=(255, 77, 141, a), width=4 * s)
    if step < 2: d.ellipse([(v + q * (5 if step == 0 else 8)) * s for q, v in ((-1, x), (-1, y), (1, x), (1, y))], fill=(255, 77, 141, a))
    im = im.convert("RGBA"); im.alpha_composite(o.resize(im.size, Image.LANCZOS)); return im.convert("RGB")


def make(name, steps):
    """steps: (file, seconds, None | word | (col, row))"""
    F, T = [], []
    for p, t, tap in steps:
        im = draw(p, GAME if str(p).endswith(".scr") else EASY, K); F.append(im); T.append(int(t * 1000))
        if tap:
            at = find(p, tap) if isinstance(tap, str) else tap
            for q, ms in ((0, 500), (1, 160), (2, 90), (3, 90)): F.append(ring(im, at, q)); T.append(ms)
    pal = Image.new("RGB", (F[0].width, sum(i.height for i in F[::max(1, len(F) // 12)]))); y = 0
    for i in F[::max(1, len(F) // 12)]: pal.paste(i, (0, y)); y += i.height
    pal = pal.quantize(64, dither=0); Q = [i.quantize(palette=pal, dither=0) for i in F]
    Q[0].save(OUT / name, save_all=True, append_images=Q[1:], duration=T, loop=0, optimize=False, disposal=1); print(name, len(Q), "%.0f s" % (sum(T) / 1000), (OUT / name).stat().st_size // 1024, "KB")


a = lambda n: A / ("shot_" + n); b = lambda n: B / ("shot_" + n); h = lambda n: H / (n + ".scr")
if __name__ == "__main__":
    make("save-runway.gif", [(a("start_new"), 1.6, "SAVE RUNWAY"), (a("form"), 1.8, "+500"), (a("form"), .05, "+500"), (a("form_long"), 2.4, "SAVE"), (a("runway_saved"), 3, None)])
    f = sorted(A.glob("shot_f[0-9]*"))
    make("first-flight.gif", [(a("where_to"), 1.5, "LAKE"), (a("how_high"), 1.6, "FLAT"), (a("ready"), 1.6, "TAKE OFF"), (a("ready_again"), .9, "TAP AGAIN")] + [(p, .42 if i > 8 else .3, None) for i, p in enumerate(f)] + [(a("landed"), 4, None)])
    m = sorted(B.glob("shot_m[0-9]*"), key=lambda p: int(p.name[6:])); print(len(m))
    if len(sys.argv) > 5: n = int(sys.argv[5]); g = m[:n]; g = g[::max(1, len(g) // 60)]; make("map-flight.gif", [(p, .18, None) for p in g] + [(g[-1], 2.5, None)])
    make("zone.gif", [(b("map_route"), 1.4, (24, 9)), (b("map_spot"), 1.6, "NO-FLY ZONE"), (b("zone_new"), 1.8, "SMALLER"), (b("zone_moved"), 1.8, "SAVE"), (b("zone_saved"), 1.8, None), (b("zone_round"), 3.5, None)])
    make("hover.gif", [(h("fly_parked"), 1.6, "TAKE OFF"), (h("fly_takeoff"), 1.2, None), (h("fly_tune"), 2, None), (h("fly_hover"), 1.4, "PLACES"), (h("places"), 1.6, (45, 6)), (h("fly_enroute"), 2, None), (h("fly_landing"), 2.4, None)])
    if (A / "shot_keys").exists(): make("search.gif", [(a("list"), 1.8, "SEARCH"), (a("keys"), 1.2, (34.5, 5)), (a("c"), 1, (28.5, 5)), (a("ca"), 1.8, "CASTLE"), (a("chosen"), 3, None)])
