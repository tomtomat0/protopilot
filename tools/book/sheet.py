import sys; from cells import *
fs = sys.argv[2:]; c = 3; k = 2; I = [draw(f, GAME if f.endswith(".scr") else EASY, k) for f in fs]; W, H = I[0].width + 8, I[0].height + 26
o = Image.new("RGB", (W * c, H * -(-len(I) // c)), (40, 40, 40)); d = ImageDraw.Draw(o); f = ImageFont.truetype(FONT, 14)
for n, i in enumerate(I): o.paste(i, (n % c * W, n // c * H + 20)); d.text((n % c * W + 4, n // c * H + 2), Path(fs[n]).stem.replace("shot_", ""), fill="white", font=f)
o.save(sys.argv[1])
