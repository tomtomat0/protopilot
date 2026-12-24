// One recorded flight for the replay: where everything is at any moment, and which colour. No page and no graphics in here: also used by the tests.
// The names and the order of the colours were checked for colour-blind eyes: neighbours in a flight stay apart. "Ground" is grey on purpose.
export const PHASES = {
  PARKED: ['Ground', 'ground'], TAXI: ['Ground', 'ground'], CHECK: ['Ground', 'ground'], TAKEOFF: ['Takeoff', 'ground'], ROLLOUT: ['Rollout', 'ground'], CLB: ['Climb', 'climb'], CRZ: ['Cruise', 'cruise'], DES: ['Descent', 'descent'], AIR: ['In the air', 'cruise'],
  APPROACH: ['Approach', 'approach'], FLARE: ['Flare', 'flare'], MANUAL: ['By hand', 'hand'], TUNE: ['Test movements', 'descent'], SETTLE: ['Touching down', 'flare'], EMERG: ['Emergency', 'hand'], HOVER: ['Hovering', 'cruise'],
};
export const phaseName = p => PHASES[p]?.[0] || 'In the air';
export const phaseKind = p => PHASES[p]?.[1] || 'cruise';

export const wrap = a => { const v = ((a + 180) % 360 + 360) % 360 - 180; return v; };
const lerp = (a, b, k) => a + (b - a) * k, turn = (a, b, k) => a + wrap(b - a) * k;
// a curve through two points that leaves and arrives in the given directions (per second), over h seconds
export function curve(a, b, da, db, h, k) { const q = k * k, c = q * k; return a * (2 * c - 3 * q + 1) + b * (3 * q - 2 * c) + h * (da * (c - 2 * q + k) + db * (c - q)); }

const TURNS = ['hdg', 'trk'], PLAIN = ['v', 'pitch', 'roll', 'vs', 'ra', 'ele', 'ail', 'rud', 'thr', 'xtk', 'tail'], STEPS = ['spdT', 'hT'];
export class Flight {
  constructor(d) {
    this.d = d; this.n = d.n; this.end = d.u[d.n - 1] || 0; this.sparse = d.kind === 'hover'; this.at0 = d.at;
    this.has = k => Array.isArray(d[k]); this.i = 0;
    this.spans = (d.phase || []).map(([a, p], i, L) => ({ a, b: (L[i + 1]?.[0] ?? d.n) - 1, u0: d.u[a], u1: L[i + 1] ? d.u[L[i + 1][0]] : this.end, phase: p, name: phaseName(p), kind: phaseKind(p) }));
  }
  index(u) {      // the last row at or before u; usually close to the last answer
    const U = this.d.u; let i = this.i; if (U[i] <= u && (i + 1 >= this.n || U[i + 1] > u)) return i; if (U[i + 1] <= u && (i + 2 >= this.n || U[i + 2] > u)) return this.i = i + 1;
    let a = 0, b = this.n - 1; while (a < b) { const m = (a + b + 1) >> 1; if (U[m] <= u) a = m; else b = m - 1; } return this.i = a;
  }
  span(i) { const S = this.spans; let a = 0, b = S.length - 1; while (a < b) { const m = (a + b + 1) >> 1; if (S[m].a <= i) a = m; else b = m - 1; } return S[a]; }
  word(k, i) { const S = this.d[k]; if (!S) return null; let w = null; for (const [a, v] of S) { if (a > i) break; w = v; } return w; }
  speed(i) {      // m/s along x, y, z at row i
    const d = this.d, t = d.trk[i] * Math.PI / 180, vs = d.vs ? d.vs[i] : 0, h = Math.sqrt(Math.max(d.v[i] * d.v[i] - vs * vs, 0)); return [Math.sin(t) * h, vs, -Math.cos(t) * h];
  }
  at(u) {
    const d = this.d; u = Math.max(0, Math.min(this.end, u)); const i = this.index(u), j = Math.min(i + 1, this.n - 1), h = d.u[j] - d.u[i], k = h > 0 ? (u - d.u[i]) / h : 0, s = { u, i };
    const way = Math.hypot(d.x[j] - d.x[i], d.y[j] - d.y[i], d.z[j] - d.z[i]);
    if (!this.sparse && h > 0.12 && h < 12 && way > 1 && Math.abs(way - h * (d.v[i] + d.v[j]) / 2) < 0.2 * way + 2) { const A = this.speed(i), B = this.speed(j); s.x = curve(d.x[i], d.x[j], A[0], B[0], h, k); s.y = curve(d.y[i], d.y[j], A[1], B[1], h, k); s.z = curve(d.z[i], d.z[j], A[2], B[2], h, k); }
    else { s.x = lerp(d.x[i], d.x[j], k); s.y = lerp(d.y[i], d.y[j], k); s.z = lerp(d.z[i], d.z[j], k); }
    for (const c of PLAIN) { const L = d[c]; s[c] = !L || L[i] == null ? null : L[j] == null ? L[i] : lerp(L[i], L[j], k); }
    for (const c of TURNS) s[c] = d[c] ? turn(d[c][i], d[c][j], k) : 0;
    for (const c of STEPS) s[c] = d[c] ? d[c][i] : null;
    s.Y = s.y + d.at[1]; s.phase = this.span(i)?.phase || 'AIR'; s.lat = this.word('lat', i); s.vert = this.word('vert', i); return s;
  }
  range(k) { const L = this.d[k]; if (!L) return null; let a = Infinity, b = -Infinity; for (const v of L) if (v != null) { if (v < a) a = v; if (v > b) b = v; } return a <= b ? [a, b] : null; }
  ground(i) { const d = this.d; return d.ra && d.ra[i] != null ? d.y[i] - d.ra[i] : null; }
}

export const clock = s => `${Math.floor(Math.max(s, 0) / 60)}:${String(Math.floor(Math.max(s, 0) % 60)).padStart(2, '0')}`;
export function hex(c) { const v = parseInt(c.slice(1), 16); return [(v >> 16 & 255) / 255, (v >> 8 & 255) / 255, (v & 255) / 255]; }
// colours in between, k = 0..1 over the list
export function ramp(L, k) { const q = Math.max(0, Math.min(1, k)) * (L.length - 1), i = Math.min(Math.floor(q), L.length - 2); return L[i].map((v, n) => v + (L[i + 1][n] - v) * (q - i)); }
// round numbers for a scale from a to b with about n lines
export function ticks(a, b, n = 4) { const raw = Math.max(b - a, 1e-9) / Math.max(n, 1), p = 10 ** Math.floor(Math.log10(raw)), s = [1, 2, 5, 10].map(k => k * p).find(k => k >= raw - 1e-12), out = []; for (let v = Math.ceil(a / s - 1e-9) * s; v <= b + 1e-9 * s; v += s) out.push(Math.abs(v) < 1e-9 ? 0 : v); return out; }

// what the ribbon is coloured by: {of(i) -> [r, g, b], legend}
export function paint(f, mode, T) {
  if (mode === 'phase') { const c = {}; for (const [k, v] of Object.entries(T.phase)) c[k] = hex(v); const seen = []; for (const s of f.spans) { let q = seen.find(q => q.kind === s.kind); if (!q) seen.push(q = { kind: s.kind, long: -1, colour: T.phase[s.kind] }); if (s.u1 - s.u0 > q.long) { q.long = s.u1 - s.u0; q.name = s.kind === 'ground' ? 'Ground' : s.name; } } return { of: i => c[f.span(i)?.kind] || c.cruise, legend: { phases: seen } }; }
  const k = mode === 'height' ? 'y' : 'v', r = f.range(k) || [0, 1], off = mode === 'height' ? f.d.at[1] : 0, L = T.ramp.map(hex); let lo = r[0], hi = Math.max(r[1], r[0] + 1), cut = false;
  if (k === 'v' && !f.sparse) { const A = []; for (const s of f.spans) if (s.kind !== 'ground') for (let i = s.a; i <= s.b; i++) A.push(f.d.v[i]); const half = 0.4 * (A.sort((p, q) => p - q)[A.length >> 1] || 0), a = A.find(v => v >= half) ?? Infinity; if (a < hi - 1 && a > lo + 1) { lo = a; cut = true; } }      // on the ground it is slower than ever in the air: the colours are for the air (and not for the moments after a crash)
  return { of: i => ramp(L, (f.d[k][i] - lo) / (hi - lo)), legend: { lo: (cut ? '≤ ' : '') + Math.round(lo + off), hi: Math.round(hi + off), unit: mode === 'height' ? '' : 'm/s', name: mode === 'height' ? 'Height (Y)' : 'Speed' } };
}

// the smallest and largest value per column of pixels: a long flight as a line of the right shape, however many rows it has
export function columns(U, V, u0, u1, W) {
  const lo = new Float64Array(W).fill(Infinity), hi = new Float64Array(W).fill(-Infinity), k = (W - 1) / Math.max(u1 - u0, 1e-9); let px = -1, pv = null;
  for (let i = 0; i < U.length; i++) {
    const v = V[i]; if (v == null || U[i] < u0 || U[i] > u1) { pv = v == null ? null : pv; continue; } const x = Math.round((U[i] - u0) * k);
    if (pv != null && x > px + 1) for (let q = px + 1; q < x; q++) { const w = pv + (v - pv) * (q - px) / (x - px); if (w < lo[q]) lo[q] = w; if (w > hi[q]) hi[q] = w; }
    if (v < lo[x]) lo[x] = v; if (v > hi[x]) hi[x] = v; px = x; pv = v;
  }
  return { lo, hi };
}
