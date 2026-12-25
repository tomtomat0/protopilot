"""blocks.py : real block models of the installed game, drawn from an angle. Only for making the pictures of the manual (needs the game's files)."""
import sys, json
from pathlib import Path
R0 = Path(__file__).resolve().parents[2]; sys.path[:0] = [str(R0 / "trailer"), str(R0 / "tools" / "book")]
import numpy as np
from PIL import Image
from assets import quads, loadtex, rd, ns

TEX = {}


def tx(t):
    if isinstance(t, Image.Image): return np.asarray(t.convert("RGBA"))
    if t not in TEX:
        im = loadtex(t); TEX[t] = np.asarray(im) if im else np.full((16, 16, 4), (255, 0, 255, 255), np.uint8)
    return TEX[t]


def scene(B, yaw=30, pitch=26, scale=92, extra=(), ss=3, pad=30):
    """B = [(x, y, z, name, props)]; extra = [(corner00, corner01, corner11, corner10, image)] pictures on faces. Returns (picture, project)"""
    q = []
    for x, y, z, n, p in B:
        for t, v, uv, d in quads(n, p):
            q.append((t, np.asarray(v, float) / 16 + (x, y, z), np.asarray(uv, float) / 16))
    for c in extra: q.append((c[4], np.asarray(c[:4], float), np.array([(0, 0), (0, 1), (1, 1), (1, 0)], float)))
    a, b = np.radians(yaw), np.radians(pitch)
    r = np.array([np.cos(a), 0, -np.sin(a)]); f = np.array([-np.sin(a) * np.cos(b), -np.sin(b), -np.cos(a) * np.cos(b)]); u = np.cross(r, f)
    P = np.concatenate([v for _, v, _ in q]); sx, sy = P @ r, P @ u; x0, y1 = sx.min(), sy.max(); s = scale * ss
    W, H = int((sx.max() - x0) * s) + 2 * pad * ss, int((y1 - sy.min()) * s) + 2 * pad * ss
    prj = lambda v: np.stack([(np.asarray(v) @ r - x0) * s + pad * ss, (y1 - np.asarray(v) @ u) * s + pad * ss, np.asarray(v) @ f], -1)
    C, Z = np.zeros((H, W, 4), float), np.full((H, W), 1e9); L = np.array([.45, 1., .62]); L /= np.linalg.norm(L)
    for t, v, uv in q:
        n = np.cross(v[1] - v[0], v[3] - v[0]); m = np.linalg.norm(n)
        if m < 1e-9: continue
        n /= m
        if n @ f > 0: n = -n
        sh = .50 + .55 * max(0, n @ L); p = prj(v); E1, E2 = p[1] - p[0], p[3] - p[0]; det = E1[0] * E2[1] - E1[1] * E2[0]
        if abs(det) < 1: continue
        lo, hi = np.floor(p[:, :2].min(0)).astype(int), np.ceil(p[:, :2].max(0)).astype(int) + 1; lo = np.maximum(lo, 0)
        X, Y = np.meshgrid(np.arange(lo[0], min(hi[0], W)) + .5, np.arange(lo[1], min(hi[1], H)) + .5); dx, dy = X - p[0, 0], Y - p[0, 1]
        i, j = (dx * E2[1] - dy * E2[0]) / det, (E1[0] * dy - E1[1] * dx) / det; z = p[0, 2] + i * E1[2] + j * E2[2]
        w = uv[0] + i[..., None] * (uv[1] - uv[0]) + j[..., None] * (uv[3] - uv[0]); T = tx(t); h_, w_ = T.shape[:2]
        c = T[np.clip((w[..., 1] * h_).astype(int), 0, h_ - 1), np.clip((w[..., 0] * w_).astype(int), 0, w_ - 1)]; yy, xx = Y.astype(int), X.astype(int)
        ok = (i >= 0) & (i <= 1) & (j >= 0) & (j <= 1) & (z < Z[yy, xx] - 1e-6) & (c[..., 3] > 100); e = 1 if isinstance(t, Image.Image) else sh
        Z[yy[ok], xx[ok]] = z[ok]; C[yy[ok], xx[ok], :3] = np.minimum(255, c[ok][:, :3] * e); C[yy[ok], xx[ok], 3] = 255
    im = Image.fromarray(C.astype(np.uint8), "RGBA"); a = np.asarray(im).astype(float); a[..., :3] *= a[..., 3:] / 255      # shrink without dark edges
    im = Image.merge("RGBA", [Image.fromarray(a[..., k].astype(np.uint8)).resize((W // ss, H // ss), Image.BOX) for k in range(4)]); a = np.asarray(im).astype(float); al = np.maximum(a[..., 3:], 1) / 255; a[..., :3] = np.minimum(255, a[..., :3] / al)
    return Image.fromarray(a.astype(np.uint8), "RGBA"), lambda v: tuple(prj(np.asarray(v, float))[:2] / ss)
