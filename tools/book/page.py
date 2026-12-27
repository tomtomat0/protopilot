"""page.py [OUT.html] : the manual and the reference as one page that works without internet (python3 only)"""
import base64, html, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
MIME = {".png": "image/png", ".jpg": "image/jpeg", ".gif": "image/gif"}
slug = lambda s: re.sub(r"[^\w\- ]", "", re.sub(r"[*`]", "", s).lower()).strip().replace(" ", "-")
pic, nr = {}, [0]


def image(alt, src):
    p = ROOT / src; a = html.escape(alt, quote=True); nr[0] += 1
    if p.suffix == ".svg":      # drawn into the page, so that the animation can be stopped; its styles only count for itself
        s = p.read_text(encoding="utf-8"); k = "g%d" % nr[0]; css = re.search(r"<style>(.*?)</style>", s, re.S)
        s = s.replace(css[0], "<style>%s</style>" % re.sub(r"(^|\})\s*([^{}]+)\{", lambda m: m[1] + ",".join("#%s %s" % (k, q.strip()) for q in m[2].split(",")) + "{", css[1]))
        return '<figure class="wide">%s</figure>' % re.sub(r'<svg ([^>]*?) width="\d+" height="\d+"', r'<svg id="%s" \1' % k, s, count=1)
    size = ""
    if p.suffix == ".png": b = p.read_bytes(); size = ' width="%d" height="%d"' % (int.from_bytes(b[16:20], "big"), int.from_bytes(b[20:24], "big"))
    if p.suffix == ".gif": b = p.read_bytes(); size = ' width="%d" height="%d"' % (int.from_bytes(b[6:8], "little"), int.from_bytes(b[8:10], "little"))
    cls = "wide" if p.suffix == ".jpg" or p.stem in ("parts", "wired") else "screen"
    return '<figure class="%s"><img%s alt="%s"%s src="data:%s;base64,%s"></figure>' % (cls, ' class="gif"' if p.suffix == ".gif" else "", a, size, MIME[p.suffix], base64.b64encode(p.read_bytes()).decode())


def inline(s, pre):
    keep = []
    def hold(x): keep.append(x); return "\0%d\0" % (len(keep) - 1)
    s = re.sub(r"`([^`]+)`", lambda m: hold("<code>%s</code>" % html.escape(m[1])), s); s = s.replace("\\*", hold("*"))
    s = html.escape(s, quote=False)
    def link(m):
        u = m[2]
        if u.startswith("REFERENCE.md"): u = "#r-" + u.split("#")[1] if "#" in u else "#reference"
        elif u.startswith("MCDU-GUIDE.md"): u = "#m-" + u.split("#")[1] if "#" in u else "#manual"
        elif u.startswith("FAQ.md"): u = "#f-" + u.split("#")[1] if "#" in u else "#faq"
        elif u.startswith("../../"): u = "https://github.com/tomtomat0/protopilot/" + u[6:]
        elif u.startswith("#"): u = "#" + pre + u[1:]
        return hold('<a href="%s">' % html.escape(u, quote=True)) + m[1] + hold("</a>")
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s); s = re.sub(r"(?<![\w*])\*([^*\n]+?)\*(?![\w*])", r"<em>\1</em>", s)
    while "\0" in s: s = re.sub("\0(\\d+)\0", lambda m: keep[int(m[1])], s)
    return s


def blocks(L, pre, toc):
    o, i = [], 0; I = lambda s: inline(s, pre)
    while i < len(L):
        l = L[i]
        if not l.strip(): i += 1; continue
        m = re.match(r"(#+) (.*)", l)
        if m:
            n, k = len(m[1]), pre + slug(m[2]); toc.append((n, k, re.sub(r"[*`]", "", m[2]))); o.append('<h%d id="%s">%s</h%d>' % (n, k, I(m[2]), n)); i += 1; continue
        m = re.match(r"!\[(.*?)\]\((.*?)\)$", l.strip())
        if m: o.append(image(m[1], m[2])); i += 1; continue
        if l.strip() == "---": o.append("<hr>"); i += 1; continue
        if l.startswith("```"):
            j = i + 1
            while not L[j].startswith("```"): j += 1
            o.append("<pre>%s</pre>" % html.escape("\n".join(L[i + 1:j]))); i = j + 1; continue
        if l.startswith(">"):
            q = []
            while i < len(L) and L[i].startswith(">"): q.append(L[i][1:].lstrip()); i += 1
            o.append("<aside>%s</aside>" % "".join(blocks(q, pre, toc))); continue
        if l.startswith("|"):
            R = []
            while i < len(L) and L[i].startswith("|"): R.append([c.strip() for c in L[i].strip().strip("|").split("|")]); i += 1
            head = "" if not any(R[0]) else "<thead><tr>%s</tr></thead>" % "".join("<th>%s</th>" % I(c) for c in R[0])
            num = ' class="num"' if not head else ""
            o.append('<div class="tab"><table%s>%s<tbody>%s</tbody></table></div>' % (num, head, "".join("<tr>%s</tr>" % "".join("<td>%s</td>" % I(c) for c in r) for r in R[2:]))); continue
        m = re.match(r"(\s*)([-*]|\d+\.) ", l)
        if m:
            tag = "ul" if m[2] in "-*" else "ol"; d = len(m[1]); items = []; first = m[2]
            while i < len(L):
                m = re.match(r"(\s*)([-*]|\d+\.) (.*)", L[i])
                if m and len(m[1]) == d and (m[2] in "-*") == (tag == "ul"): items.append([m[3]]); w = len(m[1]) + len(m[2]) + 1; i += 1; continue
                if not L[i].strip():
                    j = i + 1
                    while j < len(L) and not L[j].strip(): j += 1
                    if j < len(L) and (len(L[j]) - len(L[j].lstrip()) > d or re.match(r"\s{%d}(%s) " % (d, r"[-*]" if tag == "ul" else r"\d+\."), L[j])): items[-1].append(""); i += 1; continue
                    break
                ind = len(L[i]) - len(L[i].lstrip())
                if ind > d: items[-1].append(L[i][min(ind, w):]); i += 1; continue
                break
            st = ' start="%s"' % first[:-1] if tag == "ol" and first != "1." else ""
            def li(q):
                b = blocks(q, pre, toc)
                if b and b[0].startswith("<p>"): b[0] = b[0][3:-4]
                return "<li>%s</li>" % "".join(b)
            o.append("<%s%s>%s</%s>" % (tag, st, "".join(map(li, items)), tag)); continue
        q = [l.strip()]; i += 1
        while i < len(L) and L[i].strip() and not re.match(r"(\s*([-*]|\d+\.) |#|\||>|```|!\[|---$)", L[i]): q.append(L[i].strip()); i += 1
        o.append("<p>%s</p>" % I("\n".join(q)).replace("\n", "<br>" if l.startswith("**") and pre == "m-" else " "))
    return o


def build():
    M, R, Q = [], [], []
    faq = "\n".join(blocks((next(p for p in (ROOT / "publish/FAQ.md", ROOT / "FAQ.md") if p.is_file())).read_text(encoding="utf-8").split("\n"), "f-", Q))
    man = "\n".join(blocks((ROOT / "MCDU-GUIDE.md").read_text(encoding="utf-8").split("\n"), "m-", M)); ref = "\n".join(blocks((ROOT / "REFERENCE.md").read_text(encoding="utf-8").split("\n"), "r-", R))
    for m in re.findall(r'href="#([^"]+)"', man + ref + faq):
        if m not in ("manual", "reference", "faq") and m not in {k for _, k, _ in M + R + Q}: raise SystemExit("a link leads nowhere: " + m)
    nav = "".join('<a href="#%s">%s</a>' % (k, html.escape(t)) for n, k, t in M if n == 2); nr2, g = "", None
    for n, k, t in R[1:]:
        if n == 1: nr2 += ("</details>" if g else "") + "<details><summary>%s</summary>" % html.escape(t); g = 1
        else: nr2 += '<a href="#%s"%s>%s</a>' % (k, ' class="sub"' if n > 2 else "", html.escape(t.split(" (")[0]))
    nq = "".join('<a href="#%s">%s</a>' % (k, html.escape(t)) for n, k, t in Q if n == 2)
    T = (Path(__file__).parent / "page.html").read_text(encoding="utf-8")
    for a, b in (("{{NAV}}", nav), ("{{NAVREF}}", nr2 + "</details>"), ("{{NAVFAQ}}", nq), ("{{FAQ}}", faq), ("{{MANUAL}}", man), ("{{REFERENCE}}", ref)): T = T.replace(a, b)
    return T


if __name__ == "__main__": t = build(); out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "Manual.html"; out.write_text(t, encoding="utf-8", newline="\n"); print(out.name, len(t) // 1024, "KB")
