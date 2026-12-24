// A small picture of an aircraft on a plain canvas: for the cards, and instead of the 3D view on a computer without WebGL.
import { grid, cellAt, rgb } from './mesh.js';

// quarter turns that bring the nose to the lower left of the picture
const TURN = { west: 0, north: 1, east: 2, south: 3 };
export function turned(p, size, q) {
  const [x, y, z] = p, X = size[0], Z = size[2];
  return q === 0 ? [x, y, z] : q === 1 ? [z, y, X - x] : q === 2 ? [X - x, y, Z - z] : [Z - z, y, x];
}
// one flat face list, sorted from far to near: [colour, 8 numbers]
export function faces(scene, forward) {
  const g = grid(scene), q = TURN[forward] ?? 0, L = [], S = g.size, n = g.cells.length / 4;
  const flat = p => { const [x, y, z] = turned(p, S, q); return [(x - z) * -0.866, (x + z) * 0.42 - y]; };
  // which sides look at the eye (the eye is at high x, high y, high z after the turn)
  const near = [[1, 0, 0], [0, 1, 0], [0, 0, 1]].map(d => { const o = turned([0, 0, 0], [0, 0, 0], q); for (const e of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) { const t = turned(e, [0, 0, 0], q).map((v, i) => v - o[i]); if (t.every((v, i) => Math.abs(v - d[i]) < 1e-9)) return e; } return d; });
  for (let i = 0; i < n; i++) {
    const [x, y, z, l] = g.cells.subarray(4 * i, 4 * i + 4), b = g.looks[l][1], lo = [x + b[0] / 16, y + b[1] / 16, z + b[2] / 16], hi = [x + b[3] / 16, y + b[4] / 16, z + b[5] / 16];
    const c = rgb(g.looks[l][0]), t = turned([x + 0.5, y + 0.5, z + 0.5], S, q), depth = t[0] + t[1] * 1.0 + t[2];
    near.forEach((d, k) => {
      const j = cellAt(g, x + d[0], y + d[1], z + d[2]); if (j >= 0 && g.full[g.cells[4 * j + 3]] && g.full[l]) return;
      const a = d[0] ? 0 : d[1] ? 1 : 2, at = d[a] > 0 ? hi[a] : lo[a], u = (a + 1) % 3, w = (a + 2) % 3;
      const P = [[0, 0], [1, 0], [1, 1], [0, 1]].map(([e, f]) => { const p = [0, 0, 0]; p[a] = at; p[u] = e ? hi[u] : lo[u]; p[w] = f ? hi[w] : lo[w]; return flat(p); });
      const s = [0.72, 1, 0.55][k]; L.push([depth, `rgb(${c.map(v => Math.round(v * s)).join(',')})`, P]);
    });
  }
  return L.sort((a, b) => a[0] - b[0]);
}
export function draw(canvas, scene, forward, pad = 6) {
  const L = faces(scene, forward); let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
  for (const [, , P] of L) for (const [x, y] of P) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
  const W = canvas.width, H = canvas.height, k = Math.min((W - 2 * pad) / Math.max(x1 - x0, 1), (H - 2 * pad) / Math.max(y1 - y0, 1), 22), c = canvas.getContext('2d');
  const ox = W / 2 - k * (x0 + x1) / 2, oy = H / 2 - k * (y0 + y1) / 2; c.clearRect(0, 0, W, H); c.lineWidth = 0.6;
  for (const [, col, P] of L) { c.fillStyle = c.strokeStyle = col; c.beginPath(); P.forEach(([x, y], i) => i ? c.lineTo(ox + k * x, oy + k * y) : c.moveTo(ox + k * x, oy + k * y)); c.closePath(); c.fill(); c.stroke(); }
  return L.length;
}
