"""cover.py OUT.png DUMPDIR : a monitor of 6 x 3 blocks with a column of blocks before it, without and with the setting. DUMPDIR = files of scen_screens.lua (CASE=cover DUMP=dir). Needs the game's files (block texture)"""
import sys
from pathlib import Path
R0 = Path(__file__).resolve().parents[2]; sys.path[:0] = [str(R0 / "trailer"), str(R0 / "tools" / "book")]
from cells import *
from assets import loadtex
OUT, D = Path(sys.argv[1]), Path(sys.argv[2])
B, K = 128, 2      # pixels per block, per dot (text size 1: a letter is 6 x 9 dots = 12 x 18 pixels = 3/32 x 9/64 blocks)


def page(p):      # the 51 x 19 letters of the page, cut out of the monitor of 5 x 3
    R = load(D / p); y0 = next(y for y, r in enumerate(R) if any(c not in (0, 32) for c, _, _ in r)); x0 = next(x for x in range(len(R[0])) if any(R[y][x][2] != 15 for y in range(y0, y0 + 2)))
    P = [r[x0:x0 + 51] for r in R[y0:y0 + 19]]; assert len(P) == 19 and len(P[0]) == 51
    t = "TOP 5x3"
    for r in P:
        s = "".join(chr(c) for c, _, _ in r); i = s.find(t)
        if i >= 0: r[i + 4] = (ord("6"), *r[i + 4][1:])
    return P


def mon(p, col):
    im = draw(page(p), EASY, K, False); o = Image.new("RGB", (6 * B, 3 * B), (0xc9, 0xb0, 0x4a)); d = ImageDraw.Draw(o)
    d.rectangle((0, 0, 6 * B - 1, 3), fill=(0xe9, 0xd6, 0x7c)); d.rectangle((0, 3 * B - 4, 6 * B - 1, 3 * B - 1), fill=(0x8d, 0x78, 0x2c)); d.rectangle((16, 16, 6 * B - 17, 3 * B - 17), fill=rgb(EASY[15]))
    o.paste(im, (20 + col * 12, 20)); t = loadtex("create:block/andesite_casing").convert("RGB").resize((B, B), 0)
    for y in range(3): o.paste(t, (0, y * B))
    return o


a, b = mon("free", 5), mon("covered", 9); g = 36      # columns as FR.monAdd counts them on 6 x 3: 61 x 19 letters, (61 - 51) / 2 = 5; one block hides 9 of them
im = Image.new("RGB", (a.width * 2 + g, a.height), (255, 255, 255)); im.paste(a, (0, 0)); im.paste(b, (a.width + g, 0))
im.quantize(96, dither=0).save(OUT, optimize=True); print(OUT, im.size, OUT.stat().st_size // 1024, "KB")
