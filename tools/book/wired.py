"""wired.py OUT.png SCREENDIR : routers and monitor joined to the computer by wired modems"""
import sys; from blocks import *; from cells import draw, EASY
from PIL import ImageDraw, ImageFont
F = lambda n, b=1: ImageFont.truetype("/usr/share/fonts/noto/NotoSans-%s.ttf" % ("Bold" if b else "Regular"), n)
f = dict(facing="south"); M = ("computercraft:wired_modem_full", dict(modem="true", peripheral="true"))
def cable(*on): return ("computercraft:cable", dict({k: "false" for k in ("north", "south", "east", "west", "up", "down")}, **{k: "true" for k in on}, cable="true", modem="none", waterlogged="false"))
B = [(0, 0, 0, "computercraft:computer_advanced", dict(facing="south", state="on")), (1, 0, 0, *M), (2, 0, 0, *cable("west", "east", "up")), (3, 0, 0, *cable("west", "east")), (4, 0, 0, *M), (5, 0, 0, "ccrelativerouting:peripheral_router", f), (4, 1, 0, "ccrelativerouting:redstone_router", f),
     (2, 1, 0, *cable("down", "up")), (2, 2, 0, *cable("down", "up")), (2, 3, 0, *M)]
N = {(0, 0): "ru", (1, 0): "lru", (2, 0): "lu", (0, 1): "rd", (1, 1): "lrd", (2, 1): "ld"}
for (x, y), s in N.items(): B.append((3 + x, 3 + y, 0, "computercraft:monitor_advanced", dict(facing="south", orientation="north", state=s)))
m = 2.1 / 16; Z = 1.002; scr = draw(sys.argv[2] + "/shot_ready", EASY, 6, False)
im, P = scene(B, yaw=20, pitch=16, scale=118, extra=[((3 + m, 5 - m, Z), (3 + m, 3 + m, Z), (6 - m, 3 + m, Z), (6 - m, 5 - m, Z), scr)])
W, H = 1258, im.height + 40; ox, oy = 262, 20
o = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(o); d.rounded_rectangle((0, 0, W - 1, H - 1), 22, fill=(19, 24, 36, 255)); o.alpha_composite(im, (ox, oy))
def tag(v, at, t, s, al):
    x, y = P(v); x += ox; y += oy; X, Y = at; d.line((x, y, X, Y), fill=(34, 211, 238, 255), width=3); d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(34, 211, 238, 255), outline=(6, 10, 20, 255), width=2)
    an = "rs" if al == "r" else "ls"; q = -12 if al == "r" else 12; d.text((X + q, Y + 2), t, font=F(25), fill="white", anchor=an)
    for k, l in enumerate(s.split("\n")): d.text((X + q, Y + 30 + 25 * k), l, font=F(19, 0), fill=(160, 176, 205, 255), anchor=an)
tag((.15, .6, 1), (250, H - 236), "Computer", "", "r")
tag((1.5, .9, 1), (440, 330), "Wired modem", "a full block: right-click\nit until it lights red", "r")
tag((2.5, 1.6, .7), (440, 180), "Networking cable", "as long as you like", "r")
tag((5.9, .5, 1), (1040, H - 120), "Both routers", "touch a modem, and\nface the same way", "l"); tag((4.8, 1.7, 1), (1040, H - 120), "", "", "l")
tag((5.94, 3.6, 1), (1040, 240), "Monitor", "touches a modem:\nshows and takes taps", "l")
o.save(sys.argv[1]); print(o.size, im.size)
