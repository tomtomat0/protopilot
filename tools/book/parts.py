"""parts.py OUT.png SCREENDIR : the blocks an aircraft needs, with names"""
import sys; from blocks import *; from cells import draw, EASY
from PIL import ImageDraw, ImageFont
F = lambda n, b=1: ImageFont.truetype("/usr/share/fonts/noto/NotoSans-%s.ttf" % ("Bold" if b else "Regular"), n)
f = dict(facing="south"); B = [(0, 0, 0, "ccrelativerouting:peripheral_router", f), (1, 0, 0, "computercraft:computer_advanced", dict(facing="south", state="on")), (2, 0, 0, "ccrelativerouting:redstone_router", f)]
N = {(0, 0): "ru", (1, 0): "lru", (2, 0): "lu", (0, 1): "rd", (1, 1): "lrd", (2, 1): "ld"}
for (x, y), s in N.items(): B.append((x, 1 + y, 0, "computercraft:monitor_advanced", dict(facing="south", orientation="north", state=s)))
m = 2.1 / 16; Z = 1.002; scr = draw(sys.argv[2] + "/shot_ready", EASY, 6, False)
im, P = scene(B, yaw=24, pitch=20, scale=190, extra=[((m, 3 - m, Z), (m, 1 + m, Z), (3 - m, 1 + m, Z), (3 - m, 3 - m, Z), scr)])
W, H = im.width + 600, im.height + 40; ox, oy = 310, 20
o = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(o); d.rounded_rectangle((0, 0, W - 1, H - 1), 22, fill=(19, 24, 36, 255)); o.alpha_composite(im, (ox, oy))
def tag(v, at, t, s, al):
    x, y = P(v); x += ox; y += oy; X, Y = at; d.line((x, y, X, Y), fill=(34, 211, 238, 255), width=3); d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(34, 211, 238, 255), outline=(6, 10, 20, 255), width=2)
    an = "rs" if al == "r" else "ls"; q = -12 if al == "r" else 12; d.text((X + q, Y + 2), t, font=F(25), fill="white", anchor=an)
    for k, l in enumerate(s.split("\n")): d.text((X + q, Y + 30 + 25 * k), l, font=F(19, 0), fill=(160, 176, 205, 255), anchor=an)
tag((0.5, 0.45, 1), (292, H - 175), "Peripheral router", "reaches the engines\nand other machines", "r")
tag((2.72, 0.45, 1), (W - 272, H - 175), "Redstone router", "moves the flaps", "l")
tag((1.5, 0.12, 1), (292, H - 66), "Advanced computer", "the golden one", "r")
tag((3 - .06, 2.4, 1), (W - 272, 150), "Advanced monitor", "3 wide, 2 high: your\ntouch screen (optional)", "l")
o.convert("RGBA").save(sys.argv[1]); print(o.size)
