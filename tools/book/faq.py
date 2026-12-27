"""faq.py SHOTDIR : the picture of FAQ.md, from the screens of tools/sim/scen_faq.lua"""
import sys; from cells import *
R, K = Path(sys.argv[1]), 2
a = marks(draw(R / "shot_app", EASY, K), [(30.2, 2, "1"), (35, 16.6, "1"), (18.2, 3, "2"), (26, 14, "3")], K)
b = marks(draw(R / "shot_touch", EASY, K), [(12.4, 9, "4")], K)
o = Image.new("RGB", (a.width + b.width + 16, a.height), (255, 255, 255)); o.paste(a, (0, 0)); o.paste(b, (a.width + 16, 0))
p = ROOT / "docs/guide/faq-final.png"; o.quantize(96, dither=0).save(p, optimize=True); print(p.name, o.size, p.stat().st_size // 1024, "KB")
