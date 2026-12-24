// The simple aircraft of the replay, made of numbers: an airliner for planes, a multicopter for everything that hovers.
// Nose to -z, right wing to +x. x is measured in wing spans (-0.5 to 0.5), y and z in lengths. Parts that move carry their hinge and a number (see CRAFT_V in world.js).
import { add, sub, mul, cross, unit } from './mesh.js';

class Shape {
  constructor() { this.pos = []; this.nor = []; this.col = []; this.hinge = []; this.index = []; }
  point(p, n, c, h) { this.pos.push(...p); this.nor.push(...n); this.col.push(...c); this.hinge.push(...(h || [0, 0, 0, 0])); return this.pos.length / 3 - 1; }
  tri(a, b, c, col, h) { const n = unit(cross(sub(b, a), sub(c, a))), i = this.point(a, n, col, h); this.point(b, n, col, h); this.point(c, n, col, h); this.index.push(i, i + 1, i + 2); }
  quad(a, b, c, d, col, h) { this.tri(a, b, c, col, h); this.tri(a, c, d, col, h); }
  // a body of rings along z: [z, radius, height of its middle]; k = how much narrower x is than y; colour(ring, angle)
  tube(R, k, colour, at = [0, 0], n = 20, h) {
    const first = this.pos.length / 3;
    R.forEach(([z, r, y = 0], j) => { const a = R[Math.max(j - 1, 0)], b = R[Math.min(j + 1, R.length - 1)], s = -(b[1] - a[1]) / Math.max(b[0] - a[0], 1e-6); for (let i = 0; i <= n; i++) { const q = i / n * 2 * Math.PI, c = Math.cos(q), v = Math.sin(q); this.point([at[0] + c * r * k, at[1] + y + v * r, z], unit([c / k, v, s]), colour(j, v, z), h); } });
    for (let j = 0; j + 1 < R.length; j++) for (let i = 0; i < n; i++) { const a = first + j * (n + 1) + i, b = a + n + 1; this.index.push(a, b, b + 1, a, b + 1, a + 1); }
  }
  // a wing from section to section; a section is [front, back, thickness], front and back are points
  wing(S, col, h, tip) {
    const ring = ([f, b, t]) => { const v = sub(b, f), up = this.flat ? [t, 0, 0] : [0, t, 0]; return [f, add(add(f, mul(v, 0.28)), up), add(add(f, mul(v, 0.7)), mul(up, 0.7)), b, sub(add(f, mul(v, 0.7)), mul(up, 0.4)), sub(add(f, mul(v, 0.28)), mul(up, 0.6))]; }, R = S.map(ring);
    for (let j = 0; j + 1 < R.length; j++) for (let i = 0; i < 6; i++) { const k = (i + 1) % 6; this.quad(R[j][i], R[j + 1][i], R[j + 1][k], R[j][k], col, h); }
    for (const e of [R[0], R.at(-1)]) for (let i = 1; i < 5; i++) this.tri(e[0], e[i], e[i + 1], tip || col, h);
  }
  box(a, b, col, h) { const P = (x, y, z) => [x ? b[0] : a[0], y ? b[1] : a[1], z ? b[2] : a[2]]; for (const F of [[[0, 0, 0], [0, 1, 0], [0, 1, 1], [0, 0, 1]], [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]], [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], [[0, 1, 0], [1, 1, 0], [1, 1, 1], [0, 1, 1]], [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0]], [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]]]) this.quad(...F.map(p => P(...p)), col, h); }
  disc(c, r, k, col, h, n = 24) { const P = i => [c[0] + Math.cos(i / n * 2 * Math.PI) * r * k, c[1], c[2] + Math.sin(i / n * 2 * Math.PI) * r]; for (let i = 0; i < n; i++) this.tri(c, P(i), P(i + 1), col, h); }
  done() { return { pos: new Float32Array(this.pos), nor: new Float32Array(this.nor), col: new Float32Array(this.col), hinge: new Float32Array(this.hinge), index: new Uint32Array(this.index) }; }
}
const WHITE = [0.90, 0.92, 0.95], BELLY = [0.62, 0.67, 0.74], WING = [0.74, 0.78, 0.84], FLAP = [0.96, 0.70, 0.16], BLUE = [0.15, 0.42, 0.78], DARK = [0.10, 0.13, 0.17], GLASS = [0.12, 0.18, 0.26], METAL = [0.45, 0.49, 0.55];

// ratio = span / length, gear = how far the wheels are below the middle, in lengths
export function airliner(ratio = 1.15, gear = 0.089) {
  const s = new Shape(), k = 1 / ratio, r = 0.047, low = -Math.max(gear, r + 0.02);
  const body = [[-0.500, 0.001, -0.012], [-0.494, 0.011, -0.011], [-0.480, 0.020, -0.008], [-0.460, 0.029, -0.005], [-0.432, 0.038, -0.002], [-0.395, 0.0445, 0], [-0.35, r, 0], [-0.15, r, 0], [0.05, r, 0], [0.17, r, 0], [0.25, 0.043, 0.004], [0.33, 0.034, 0.012], [0.41, 0.021, 0.022], [0.47, 0.010, 0.030], [0.50, 0.003, 0.033]];
  s.tube(body, k, (j, v, z) => z > -0.470 && z < -0.436 && v > 0.42 ? GLASS : v < -0.45 ? BELLY : z > 0.30 && v > -0.2 ? BLUE : WHITE, [0, 0], 28);
  for (const d of [-1, 1]) {      // a row of windows, a wing with its aileron, an engine, a tailplane with its elevator, a leg
    for (let z = -0.38; z < 0.24; z += 0.019) { const x = d * (r + 0.0006) * k; s.quad([x * 0.975, 0.0085, z], [x * 0.975, 0.0085, z + 0.0095], [x * 0.93, 0.0175, z + 0.0095], [x * 0.93, 0.0175, z], GLASS); }
    const at = (u, y) => [d * (0.03 * k + (0.5 - 0.03 * k) * u), y], front = u => -0.115 + 0.235 * u, back = u => 0.075 + 0.105 * u, y = u => -0.022 + 0.045 * u, sec = (u, a, b, t) => [[...at(u, y(u)), a], [...at(u, y(u)), b], t], hinge = u => back(u) - 0.026;
    s.wing([sec(0, front(0), back(0) + 0.02, 0.014), sec(0.33, front(0.33), back(0.33), 0.009), sec(0.62, front(0.62), back(0.62), 0.006)], WING);
    s.wing([sec(0.62, front(0.62), hinge(0.62), 0.006), sec(0.95, front(0.95), hinge(0.95), 0.0035)], WING); s.wing([sec(0.95, front(0.95), back(0.95), 0.0035), sec(1, front(1) + 0.012, back(1), 0.0025)], BLUE);
    s.wing([sec(0.625, hinge(0.625), back(0.625), 0.0035), sec(0.945, hinge(0.945), back(0.945), 0.0025)], FLAP, [...at(0.8, y(0.8)), hinge(0.8), d < 0 ? 1 : 2]);
    const e = 0.34, ex = at(e, 0)[0], ez = front(e) - 0.055; s.tube([[ez, 0.016], [ez + 0.004, 0.020], [ez + 0.035, 0.022], [ez + 0.085, 0.017], [ez + 0.108, 0.010]], k, j => j < 2 ? METAL : WHITE, [ex, y(e) - 0.029], 18); s.tube([[ez + 0.003, 0.0165], [ez + 0.005, 0.002]], k, () => DARK, [ex, y(e) - 0.029], 18); s.wing([[[ex - 0.002 * k, y(e) - 0.012, ez + 0.03], [ex - 0.002 * k, y(e) - 0.012, ez + 0.1], 0.004], [[ex + 0.002 * k, y(e) - 0.008, ez + 0.03], [ex + 0.002 * k, y(e) - 0.008, ez + 0.1], 0.004]], METAL);
    const t = (u, a, b, h) => [[d * k * (0.016 + 0.165 * u), 0.026 + 0.018 * u, a], [d * k * (0.016 + 0.165 * u), 0.026 + 0.018 * u, b], h]; s.wing([t(0, 0.375, 0.450, 0.006), t(1, 0.450, 0.478, 0.003)], WING); s.wing([t(0.08, 0.452, 0.482, 0.003), t(1, 0.478, 0.498, 0.002)], FLAP, [0, 0.034, 0.458, 3]);
    s.box([d * 0.062 * k - 0.004 * k, low + 0.012, 0.045], [d * 0.062 * k + 0.004 * k, -0.02, 0.053], METAL); for (const z of [0.034, 0.060]) wheel(s, [d * 0.062 * k, low + 0.0125, z], 0.0125, 0.012 * k);
  }
  s.box([-0.003 * k, low + 0.010, -0.395], [0.003 * k, -0.03, -0.388], METAL); wheel(s, [0, low + 0.0105, -0.391], 0.0105, 0.010 * k);
  s.flat = true; const f = (u, a, b, t) => [[0, 0.036 + 0.135 * u, a], [0, 0.036 + 0.135 * u, b], t * k]; s.wing([f(0, 0.335, 0.437, 0.006), f(1, 0.437, 0.470, 0.003)], BLUE); s.wing([f(0.06, 0.438, 0.470, 0.004), f(0.97, 0.469, 0.494, 0.0025)], FLAP, [0, 0, 0.452, 4]); s.flat = false;
  return s.done();
}
function wheel(s, c, r, w) { const n = 14, P = (i, x) => [c[0] + x, c[1] + Math.sin(i / n * 2 * Math.PI) * r, c[2] + Math.cos(i / n * 2 * Math.PI) * r]; for (let i = 0; i < n; i++) { s.quad(P(i, -w / 2), P(i + 1, -w / 2), P(i + 1, w / 2), P(i, w / 2), DARK); for (const x of [-w / 2, w / 2]) s.tri([c[0] + x, c[1], c[2]], P(i, x), P(i + 1, x), METAL); } }

export function copter() {
  const s = new Shape();
  s.tube([[-0.24, 0.004, 0], [-0.225, 0.035, 0.002], [-0.19, 0.065, 0.006], [-0.12, 0.088, 0.010], [0, 0.092, 0.010], [0.12, 0.080, 0.012], [0.21, 0.045, 0.016], [0.25, 0.006, 0.018]], 1, (j, v, z) => z < -0.10 && z > -0.20 && v > 0.15 ? GLASS : v < -0.4 ? BELLY : z > 0.1 ? BLUE : WHITE, [0, 0], 22);
  for (const x of [-1, 1]) {
    for (const z of [-1, 1]) {
      const X = x * 0.32, Z = z * 0.30, w = 0.012; s.wing([[[x * 0.05, 0.045, z * 0.05 - 0.02], [x * 0.05, 0.045, z * 0.05 + 0.02], 0.012], [[X, 0.055, Z - 0.014], [X, 0.055, Z + 0.014], 0.010]], METAL); s.box([X - w, 0.03, Z - w], [X + w, 0.082, Z + w], z < 0 ? FLAP : DARK);
      for (const q of [0, 1]) { const c = Math.cos(q * Math.PI / 2 + x), v = Math.sin(q * Math.PI / 2 + x), R = 0.165, p = [X, 0.088, Z], a = [c * R, 0, v * R], b = [-v * 0.011, 0, c * 0.011]; s.quad(add(sub(p, a), b), add(add(p, a), b), sub(add(p, a), b), sub(sub(p, a), b), DARK, [X, 0.088, Z, 5]); }
    }
    s.box([x * 0.10 - 0.007, -0.12, -0.17], [x * 0.10 + 0.007, -0.108, 0.17], DARK); for (const z of [-0.09, 0.09]) s.box([x * 0.10 - 0.005, -0.11, z - 0.005], [x * 0.10 + 0.005, -0.06, z + 0.005], METAL);
  }
  return s.done();
}
