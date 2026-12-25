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
for n, p in (("program-check", "3-fly"), ("program-install", "5-install"), ("program-replay", "6-replay")):
    Image.open(R / ("app2/dark-%s.png" % p)).convert("RGB").save(OUT / (n + ".jpg"), quality=84, optimize=True)
im = Image.open(R / "film_207.png").convert("RGB"); im = im.crop((60, 150, 1920, 900)); im.thumbnail((1500, 900), Image.LANCZOS); im.save(OUT / "title.jpg", quality=86, optimize=True)
