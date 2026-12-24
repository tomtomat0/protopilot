// The aircraft as triangles, and finding the block under the pointer. No page and no graphics in here: also used by the tests.
export const DIRS = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];
// the four corners of each side of a box: 0 = low, 1 = high edge
const CORNERS = [
  [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]], [[0, 0, 1], [0, 1, 1], [0, 1, 0], [0, 0, 0]],
  [[0, 1, 0], [0, 1, 1], [1, 1, 1], [1, 1, 0]], [[0, 0, 1], [0, 0, 0], [1, 0, 0], [1, 0, 1]],
  [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]], [[0, 1, 0], [1, 1, 0], [1, 0, 0], [0, 0, 0]]];

export function rgb(hex) { const v = parseInt(hex.slice(1), 16); return [v >> 16 & 255, v >> 8 & 255, v & 255]; }

export function decode(scene) {
  const raw = atob(scene.cells), n = raw.length >> 1, a = new Int16Array(n);
  for (let i = 0; i < n; i++) a[i] = raw.charCodeAt(2 * i) | raw.charCodeAt(2 * i + 1) << 8;
  return a;
}

export function key(size, x, y, z) { return (y * (size[2] + 2) + z) * (size[0] + 2) + x; }

// {cells, size, looks, at: Map(place -> index of the cell), full: which looks fill their block}
export function grid(scene) {
  const cells = decode(scene), size = scene.size, at = new Map();
  for (let i = 0; i < cells.length; i += 4) at.set(key(size, cells[i], cells[i + 1], cells[i + 2]), i / 4);
  const full = scene.looks.map(l => l[1][0] <= 0 && l[1][1] <= 0 && l[1][2] <= 0 && l[1][3] >= 16 && l[1][4] >= 16 && l[1][5] >= 16);
  const clear = scene.looks.map(l => /glass|(^|_|:)ice/.test(l[2]));
  return { cells, size, looks: scene.looks, at, full, clear };
}

export function cellAt(g, x, y, z) {
  if (x < 0 || y < 0 || z < 0 || x >= g.size[0] || y >= g.size[1] || z >= g.size[2]) return -1;
  const i = g.at.get(key(g.size, x, y, z));
  return i === undefined ? -1 : i;
}

// -> {pos: Float32Array x,y,z; tint: Uint8Array r,g,b,side; index: Uint32Array, faces}. Sides that touch a full block are left out.
export function mesh(g, tintOf) {
  const n = g.cells.length / 4, pos = [], tint = [], index = [];
  const col = g.looks.map(l => rgb(l[0]));
  let v = 0;
  for (let i = 0; i < n; i++) {
    const x = g.cells[4 * i], y = g.cells[4 * i + 1], z = g.cells[4 * i + 2], l = g.cells[4 * i + 3], b = g.looks[l][1];
    const c = tintOf ? tintOf(i, col[l]) : col[l];
    if (!c) continue;
    for (let d = 0; d < 6; d++) {
      const D = DIRS[d], edge = d % 2 ? b[d >> 1] <= 0 : b[(d >> 1) + 3] >= 16;
      if (edge) {
        const q = cellAt(g, x + D[0], y + D[1], z + D[2]);
        if (q >= 0) { const lq = g.cells[4 * q + 3]; if (g.full[lq] && (!g.clear[lq] || g.clear[l]) && !(tintOf && !tintOf(q, col[lq]))) continue; }
      }
      for (const k of CORNERS[d]) {
        pos.push(x + b[k[0] * 3] / 16, y + b[k[1] * 3 + 1] / 16, z + b[k[2] * 3 + 2] / 16);
        tint.push(c[0], c[1], c[2], d);
      }
      index.push(v, v + 1, v + 2, v, v + 2, v + 3);
      v += 4;
    }
  }
  return { pos: new Float32Array(pos), tint: new Uint8Array(tint), index: new Uint32Array(index), faces: index.length / 6 };
}

// The first block a ray meets: walks from block to block, tests the real shape of each
export function pick(g, o, d, far = 4000) {
  let t = 0;
  for (let k = 0; k < 3; k++) {      // to the edge of the whole aircraft first (shapes may stand out a little)
    const lo = -1, hi = g.size[k] + 1;
    if (Math.abs(d[k]) < 1e-9) { if (o[k] < lo || o[k] > hi) return -1; continue; }
    const a = Math.min((lo - o[k]) / d[k], (hi - o[k]) / d[k]);
    t = Math.max(t, a);
  }
  const p = o.map((v, k) => v + d[k] * (t + 1e-6)), c = p.map(Math.floor);
  const s = d.map(Math.sign), next = d.map((v, k) => v === 0 ? Infinity : ((v > 0 ? c[k] + 1 : c[k]) - p[k]) / v), step = d.map(v => v === 0 ? Infinity : Math.abs(1 / v));
  for (let n = 0; n < 1500; n++) {
    const i = cellAt(g, c[0], c[1], c[2]);
    if (i >= 0 && hits(g.looks[g.cells[4 * i + 3]][1], c, o, d)) return i;
    const k = next[0] < next[1] ? (next[0] < next[2] ? 0 : 2) : (next[1] < next[2] ? 1 : 2);
    if (next[k] > far) return -1;
    c[k] += s[k]; next[k] += step[k];
    if (c[k] < -2 || c[k] > g.size[k] + 2) return -1;
  }
  return -1;
}

function hits(b, c, o, d) {
  let a = -Infinity, e = Infinity;
  for (let k = 0; k < 3; k++) {
    const lo = c[k] + b[k] / 16 - 0.05, hi = c[k] + b[k + 3] / 16 + 0.05;
    if (Math.abs(d[k]) < 1e-9) { if (o[k] < lo || o[k] > hi) return false; continue; }
    const t0 = (lo - o[k]) / d[k], t1 = (hi - o[k]) / d[k];
    a = Math.max(a, Math.min(t0, t1)); e = Math.min(e, Math.max(t0, t1));
  }
  return e >= Math.max(a, 0);
}

// ---- things drawn over the aircraft: arrows, balls, rings, boxes -> the same form as mesh(), with a colour of its own per thing
export class Solid {
  constructor() { this.pos = []; this.nor = []; this.col = []; this.index = []; }
  vert(p, n, c) { this.pos.push(...p); this.nor.push(...n); this.col.push(...c); return this.pos.length / 3 - 1; }
  tube(a, b, r0, r1, c, seg = 14) {
    const d = unit(sub(b, a)), [u, w] = around(d), A = [], B = [];
    for (let i = 0; i < seg; i++) {
      const t = 2 * Math.PI * i / seg, n = add(mul(u, Math.cos(t)), mul(w, Math.sin(t)));
      A.push(this.vert(add(a, mul(n, r0)), n, c)); B.push(this.vert(add(b, mul(n, r1)), n, c));
    }
    for (let i = 0; i < seg; i++) { const j = (i + 1) % seg; this.index.push(A[i], B[i], B[j], A[i], B[j], A[j]); }
    for (const [p, n, R, f] of [[a, mul(d, -1), r0, 0], [b, d, r1, 1]]) {
      if (R < 1e-3) continue;
      const m = this.vert(p, n, c), L = [];
      for (let i = 0; i < seg; i++) { const t = 2 * Math.PI * i / seg; L.push(this.vert(add(p, mul(add(mul(u, Math.cos(t)), mul(w, Math.sin(t))), R)), n, c)); }
      for (let i = 0; i < seg; i++) { const j = (i + 1) % seg; f ? this.index.push(m, L[i], L[j]) : this.index.push(m, L[j], L[i]); }
    }
  }
  arrow(a, d, len, r, c) {
    const u = unit(d), h = Math.min(len * 0.4, r * 5), m = add(a, mul(u, len - h));
    this.tube(a, m, r, r, c); this.tube(m, add(a, mul(u, len)), r * 2.6, 0, c);
  }
  ball(p, r, c, c2) {      // two colours in quarters: the usual sign for a centre of mass
    const N = 10, M = 20, L = [];
    for (let i = 0; i <= N; i++) for (let j = 0; j <= M; j++) {
      const a = Math.PI * i / N, b = 2 * Math.PI * j / M, n = [Math.sin(a) * Math.cos(b), Math.cos(a), Math.sin(a) * Math.sin(b)];
      L.push([add(p, mul(n, r)), n]);
    }
    for (let i = 0; i < N; i++) for (let j = 0; j < M; j++) {
      const q = c2 && ((i < N / 2) !== (j % 10 < 5)) ? c2 : c, o = i * (M + 1) + j, I = [o, o + 1, o + M + 2, o + M + 1].map(k => this.vert(L[k][0], L[k][1], q));
      this.index.push(I[0], I[1], I[2], I[0], I[2], I[3]);
    }
  }
  ring(p, d, R, r, c, seg = 48) {
    const [u, w] = around(unit(d));
    let a = null;
    for (let i = 0; i <= seg; i++) { const t = 2 * Math.PI * i / seg, q = add(p, mul(add(mul(u, Math.cos(t)), mul(w, Math.sin(t))), R)); if (a) this.tube(a, q, r, r, c, 6); a = q; }
  }
  disc(p, d, R, c, seg = 40) {
    const n = unit(d), [u, w] = around(n), m = this.vert(p, n, c), L = [];
    for (let i = 0; i < seg; i++) { const t = 2 * Math.PI * i / seg; L.push(this.vert(add(p, mul(add(mul(u, Math.cos(t)), mul(w, Math.sin(t))), R)), n, c)); }
    for (let i = 0; i < seg; i++) this.index.push(m, L[i], L[(i + 1) % seg]);
  }
  box(lo, hi, c) {
    for (let d = 0; d < 6; d++) {
      const I = CORNERS[d].map(k => this.vert([k[0] ? hi[0] : lo[0], k[1] ? hi[1] : lo[1], k[2] ? hi[2] : lo[2]], DIRS[d], c));
      this.index.push(I[0], I[1], I[2], I[0], I[2], I[3]);
    }
  }
  done() { return { pos: new Float32Array(this.pos), nor: new Float32Array(this.nor), col: new Float32Array(this.col), index: new Uint32Array(this.index) }; }
}

export const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const mul = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const unit = a => { const l = Math.hypot(...a) || 1; return mul(a, 1 / l); };
function around(d) { const u = unit(cross(d, Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0])); return [u, cross(d, u)]; }

// ---- the camera: turns about a point. yaw 0 = looks north (-z), pitch > 0 = looks down
export function camera(c, aspect) {
  const cy = Math.cos(c.yaw), sy = Math.sin(c.yaw), cp = Math.cos(c.pitch), sp = Math.sin(c.pitch);
  const look = [sy * cp, -sp, -cy * cp], right = [cy, 0, sy], up = cross(right, look), eye = sub(c.at, mul(look, c.dist));
  const f = 1 / Math.tan(c.fov / 2), n = Math.max(0.1, c.dist / 200), F = c.dist * 4 + 600;
  const V = [right[0], up[0], -look[0], 0, right[1], up[1], -look[1], 0, right[2], up[2], -look[2], 0, -dot(right, eye), -dot(up, eye), dot(look, eye), 1];
  const P = [f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, (F + n) / (n - F), -1, 0, 0, 2 * F * n / (n - F), 0];
  const M = new Float32Array(16);
  for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) { let s = 0; for (let k = 0; k < 4; k++) s += P[k * 4 + j] * V[i * 4 + k]; M[i * 4 + j] = s; }
  return { M, eye, look, right, up, f, aspect };
}
// a place in the window (-1..1, up positive) -> the direction the eye looks there
export function ray(v, x, y) { return unit(add(v.look, add(mul(v.right, x * v.aspect / v.f), mul(v.up, y / v.f)))); }
// a place in space -> window (-1..1), or null behind the eye
export function project(v, p) {
  const M = v.M, w = M[3] * p[0] + M[7] * p[1] + M[11] * p[2] + M[15];
  return w <= 0 ? null : [(M[0] * p[0] + M[4] * p[1] + M[8] * p[2] + M[12]) / w, (M[1] * p[0] + M[5] * p[1] + M[9] * p[2] + M[13]) / w];
}

// the smallest distance from which the whole box is in the picture
export function fit(c, size, aspect, edge = 0.86) {
  let a = 2, b = 3000; const P = [0, 1, 2, 3, 4, 5, 6, 7].map(i => size.map((v, k) => i >> k & 1 ? v : 0));
  for (let n = 0; n < 40; n++) { const d = (a + b) / 2, v = camera({ ...c, dist: d }, aspect); P.every(p => { const q = project(v, p); return q && Math.abs(q[0]) < edge && Math.abs(q[1]) < edge; }) ? b = d : a = d; }
  return Math.max(b, 6);
}
