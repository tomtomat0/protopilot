"""stills.py OUTDIR SHOTROOT : single screens, some with numbered dots, and the desktop program's pictures"""
import sys; from cells import *
OUT, R = Path(sys.argv[1]), Path(sys.argv[2])


def one(out, p, M=None, k=2):
    im = draw(R / p, GAME if p.endswith(".scr") else EASY, k)
    if M: im = marks(im, M, k)
    im.quantize(64, dither=0).save(OUT / out, optimize=True); print(out, (OUT / out).stat().st_size // 1024, "KB")


one("screen.png", "a/shot_cruise", [(35, 1, 1), (19.5, 2, 2), (24, 3, 3), (25, 8, 4), (40, 5, 5), (37, 9.8, 6), (20, 16.6, 7), (13, 17.6, 8)], 3)
one("map.png", "b/shot_map_route", [(26, 5, 1), (28, 8.5, 2), (33, 9, 3), (46, 4, 4), (45, 6, 5), (45, 10, 6), (45, 12, 7), (45, 14, 8), (30, 17, 9)], 3)
for n, p in (("how-high", "a/shot_how_high"), ("landed", "a/shot_landed"), ("logbook", "a/shot_logbook"), ("altitude", "a/shot_alt_page"), ("vertical", "b/shot_vertical"), ("systems", "b/shot_systems"),
             ("area", "c/shot_area"), ("round", "c/shot_round"), ("then", "c/shot_then_list"), ("divert", "c/shot_divert"), ("zones", "b/shot_zone_list"), ("hover-map", "h/map.scr"), ("hover-tune", "h/tune_done.scr")):
    if (R / p).exists(): one(n + ".png", p)
    else: print("missing", p)
one("hover-fly.png", "h/fly_hover.scr", [(12, 2, 1), (24, 6, 2), (29.5, 5, 3), (39.6, 12, 4), (12, 17.6, 5)], 3)
for n, p in (("program-install", "5-install"), ("program-replay", "6-replay")):
    Image.open(R / ("app2/dark-%s.png" % p)).convert("RGB").save(OUT / (n + ".jpg"), quality=84, optimize=True)
im = Image.open(R / "film_207.png").convert("RGB"); im = im.crop((60, 150, 1920, 900)); im.thumbnail((1500, 900), Image.LANCZOS); im.save(OUT / "title.jpg", quality=86, optimize=True)


def shots():      # the desktop program step by step (tools/book/program.mjs), with made-up worlds
    P = R / "pr"
    if not P.is_dir(): return print("missing", P)
    for n, p, w in (("program-1-choose", "1-press", 1000), ("program-3-missing", "3x", 1000), ("program-4-flies", "4b-press", 1000), ("program-6-flights", "6b", 1000), ("program-map", "7b", 1000)):
        im = Image.open(P / (p + ".png")).convert("RGB")
        if n == "program-1-choose": im = im.crop((0, 0, im.width, 440))
        im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS); im.save(OUT / (n + ".jpg"), quality=84, optimize=True); print(n, (OUT / (n + ".jpg")).stat().st_size // 1024, "KB")
    F = [Image.open(P / (p + ".png")).convert("RGB").resize((900, 580), Image.LANCZOS) for p in ("1", "1-press", "2", "2-press", "4b", "4b-press", "5", "5-press")]
    pal = F[4].copy(); big = Image.new("RGB", (900, 580 * 4))
    for i, k in enumerate((1, 3, 5, 7)): big.paste(F[k], (0, 580 * i))
    pal = big.quantize(128); F = [f.quantize(palette=pal, dither=0) for f in F]
    F[0].save(OUT / "program-tour.gif", save_all=True, append_images=F[1:], duration=[1200, 1300, 1800, 1300, 2600, 1300, 2600, 1800], loop=0, optimize=True); print("tour", (OUT / "program-tour.gif").stat().st_size // 1024, "KB")


shots()
