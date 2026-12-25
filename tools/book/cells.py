"""Draws screens of the flight computer with the letters and colours of the game. Input: files of tools/sim/lib_taps.lua (code:text:back per cell) or .scr files of suite/hover/uitest.lua"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
EASY = [0xe8f2ff, 0xfbbf24, 0xe57fd8, 0x7dd3fc, 0xfde047, 0x34d399, 0xf2b2cc, 0x14213a, 0x7f93b3, 0x22d3ee, 0xa78bfa, 0x1d3f8f, 0x7a1d33, 0x0f6b4f, 0xf43f5e, 0x060a14]
GAME = [0xF0F0F0, 0xF2B233, 0xE57FD8, 0x99B2F2, 0xDEDE6C, 0x7FCC19, 0xF2B2CC, 0x4C4C4C, 0x999999, 0x4C99B2, 0xB266E5, 0x3366CC, 0x7F664C, 0x57A64E, 0xCC4C4C, 0x111111]
_f = Image.open(ROOT / "trailer" / "term_font.png").convert("RGBA").split()[3]
GLYPH = {c: _f.crop((1 + c % 16 * 8, 1 + c // 16 * 11, 7 + c % 16 * 8, 10 + c // 16 * 11)) for c in range(256)}


def rgb(v): return (v >> 16 & 255, v >> 8 & 255, v & 255)


def load(p):
    p = Path(p)
    if p.suffix == ".scr":
        L = p.read_text("latin-1").split("\n")
        return [[(ord(a), int(b, 16), int(c, 16)) for a, b, c in zip(*L[i:i + 3])] for i in range(0, 57, 3)]
    return [[(int(a), int(b, 16), int(c, 16)) for a, b, c in (q.split(":") for q in l.split())] for l in p.read_text().splitlines()]


def draw(p, pal=EASY, k=3, frame=True):
    R = load(p) if not isinstance(p, list) else p
    w, h = max(map(len, R)), len(R)
    im = Image.new("RGB", (w * 6, h * 9), rgb(pal[15]))
    for y, r in enumerate(R):
        for x, (c, a, b) in enumerate(r):
            im.paste(rgb(pal[b]), (x * 6, y * 9, x * 6 + 6, y * 9 + 9))
            if c not in (0, 32):
                im.paste(rgb(pal[a]), (x * 6, y * 9), GLYPH[c])
    im = im.resize((im.width * k, im.height * k), 0)
    if not frame:
        return im
    m = 5 * k      # the golden edge of an advanced monitor
    o = Image.new("RGB", (im.width + 2 * m, im.height + 2 * m), (0xc9, 0xb0, 0x4a))
    d = ImageDraw.Draw(o)
    d.rectangle((0, 0, o.width - 1, k - 1), fill=(0xe9, 0xd6, 0x7c)); d.rectangle((0, 0, k - 1, o.height - 1), fill=(0xe9, 0xd6, 0x7c))
    d.rectangle((0, o.height - k, o.width - 1, o.height - 1), fill=(0x8d, 0x78, 0x2c)); d.rectangle((o.width - k, 0, o.width - 1, o.height - 1), fill=(0x8d, 0x78, 0x2c))
    d.rectangle((m - k, m - k, o.width - m + k - 1, o.height - m + k - 1), fill=(0x06, 0x0a, 0x14)); o.paste(im, (m, m))
    return o


FONT = "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"


def marks(im, M, k=3):
    """Numbered dots: M = [(column, row, text)], 1 = first cell"""
    s = 4; r = int(5.2 * k); o = Image.new("RGBA", (im.width * s, im.height * s)); d = ImageDraw.Draw(o); f = ImageFont.truetype(FONT, int(r * 1.25) * s)
    for x, y, t in M:
        X, Y = (5 * k + (x - 0.5) * 6 * k) * s, (5 * k + (y - 0.5) * 9 * k) * s
        d.ellipse((X - (r + 3) * s, Y - (r + 3) * s, X + (r + 3) * s, Y + (r + 3) * s), fill=(6, 10, 20, 255)); d.ellipse((X - r * s, Y - r * s, X + r * s, Y + r * s), fill=(255, 77, 141, 255)); d.text((X, Y), str(t), fill="white", font=f, anchor="mm")
    o = o.resize(im.size, Image.LANCZOS); im = im.convert("RGBA"); im.alpha_composite(o); return im.convert("RGB")
