"""links.py : do the links between the manuals land on a heading? (as GitHub names them)"""
import re, sys; from pathlib import Path
R = Path(__file__).resolve().parents[2]; F = {"FAQ.md": R / "publish/FAQ.md", "TUTORIAL.md": R / "publish/TUTORIAL.md", "README.md": R / "publish/README.md", "MCDU-GUIDE.md": R / "MCDU-GUIDE.md", "REFERENCE.md": R / "REFERENCE.md"}
def slug(h): return re.sub(r"[^\w\- ]", "", re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", h).strip().lower().replace("`", "")).replace(" ", "-")
H = {n: {slug(m[1]) for m in re.finditer(r"^#{1,6} (.+)$", p.read_text("utf-8"), re.M)} for n, p in F.items()}; bad = n0 = 0
for n, p in F.items():
    for m in re.finditer(r"\]\(([^)\s]+)\)", p.read_text("utf-8")):
        u = m[1]; n0 += 1
        if u.startswith(("http", "../..")): continue
        f, _, a = u.partition("#"); f = f or n
        if f in H: ok = not a or a in H[f]
        else: ok = (R / f).exists() or (R / "publish" / f).exists() or (R / "repo/protopilot" / f).exists()
        if not ok: bad += 1; print("BAD", n, u)
print(n0, "links,", bad, "bad"); sys.exit(bad > 0)
