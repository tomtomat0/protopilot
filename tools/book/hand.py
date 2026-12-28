"""hand.py SHOTDIR : the picture of "Fly it yourself" in MCDU-GUIDE.md, from the screens of tools/sim/scen_handui.lua (SHOTDIR=dir)"""
import sys; from cells import *
R, K = Path(sys.argv[1]), 2
a, b = draw(R / "shot_beside_the_line", EASY, K), draw(R / "shot_manual_flight", EASY, K)
o = Image.new("RGB", (a.width + b.width + 16, a.height), (255, 255, 255)); o.paste(a, (0, 0)); o.paste(b, (a.width + 16, 0))
p = ROOT / "docs/guide/by-hand.png"; o.quantize(96, dither=0).save(p, optimize=True); print(p.name, o.size, p.stat().st_size // 1024, "KB")
