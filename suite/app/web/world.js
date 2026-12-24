// The replay in 3D, written by hand for WebGL 2: ground, runways, the flight path as a ribbon, the aircraft. No library, nothing from the network.
// x = east, y = up, z = south (as in the game), all from the first point of the flight on, so that small numbers stay exact.
import { add, sub, mul, dot, cross, unit, mesh, grid } from './mesh.js';
import { paint, hex, wrap } from './flight.js';
import { airliner, copter } from './models.js';

const GROUND_V = `#version 300 es
in vec2 p; uniform mat4 M; uniform vec3 eye; uniform float y, R; out vec2 q;
void main(){ q = p * R; gl_Position = M * vec4(eye.x + q.x, y, eye.z + q.y, 1.0); }`;
const GROUND_F = `#version 300 es
precision highp float; in vec2 q; uniform vec2 o; uniform vec3 land, line, far; uniform float h; out vec4 c;
float hash(vec2 a){ a = fract(a * vec2(0.1031, 0.1030)); a += dot(a, a.yx + 33.33); return fract((a.x + a.y) * a.x); }
float grid(vec2 p, vec2 w, float s, float t){ vec2 d = abs(fract(p / s - 0.5) - 0.5) * s; vec2 a = 1.0 - smoothstep(w * (t - 0.5), w * (t + 0.7), d); return max(a.x, a.y) * clamp(s / max(w.x, w.y) / 7.0 - 0.6, 0.0, 1.0); }
void main(){
  vec2 p = q + o, w = fwidth(q) + 1e-4; float d = length(q), k = max(w.x, w.y);
  float n = (hash(floor(p / 100.0)) - 0.5) * clamp(1.6 - k / 40.0, 0.0, 1.0) + (hash(floor(p / 1000.0) + 7.0) - 0.5) * 0.8;      // fields, so that one sees how fast it is
  vec3 a = land * (1.0 + 0.085 * n);
  float g = max(max(grid(p, w, 10.0, 0.5) * 0.18 * clamp(1.5 - h / 60.0, 0.0, 1.0), grid(p, w, 100.0, 0.6) * 0.42), grid(p, w, 1000.0, 0.9) * 0.62);
  a = mix(a, line, g); float f = 1.0 - exp(-pow(d / (9000.0 + 14.0 * h), 1.25)); c = vec4(mix(a, far, f), 1.0);
}`;
const SKY_V = `#version 300 es
in vec2 p; uniform vec3 L, U, W; uniform vec2 k; out vec3 d; void main(){ d = L + U * p.y * k.y + W * p.x * k.x; gl_Position = vec4(p, 0.9999, 1.0); }`;
const SKY_F = `#version 300 es
precision highp float; in vec3 d; uniform vec3 far, high, sun; out vec4 c;
void main(){ vec3 n = normalize(d); float s = max(dot(n, normalize(vec3(-0.45, 0.5, 0.35))), 0.0); vec3 a = mix(far, high, pow(clamp(n.y * 1.25, 0.0, 1.0), 0.55)); c = vec4(a + sun * (0.35 * pow(s, 12.0) + 0.9 * smoothstep(0.9993, 0.9997, s)), 1.0); }`;
const RUNWAY_V = `#version 300 es
in vec2 p; uniform mat4 M; uniform vec3 a; uniform vec2 dir, size; out vec2 q;
void main(){ q = vec2(p.x * size.x, (p.y - 0.5) * size.y); gl_Position = M * vec4(a.x + dir.x * q.x - dir.y * q.y, a.y, a.z + dir.y * q.x + dir.x * q.y, 1.0); }`;
const RUNWAY_F = `#version 300 es
precision highp float; in vec2 q; uniform vec2 size; uniform vec2 aim; uniform float known; uniform vec3 tar, mark, accent, far; out vec4 c;
float in1(float v, float a, float b, float w){ return smoothstep(a - w, a + w, v) * (1.0 - smoothstep(b - w, b + w, v)); }
float box(vec2 w, float a, float b, float l, float r){ return in1(q.x, a, b, w.x) * in1(q.y, l, r, w.y); }
void main(){
  vec2 w = fwidth(q) * 0.7 + 1e-3; float H = size.y * 0.5, m = 0.0, y = abs(q.y), e = min(q.x, size.x - q.x);
  m = max(m, in1(y, H - 2.0, H - 1.0, w.y)); m = max(m, in1(y, -1.0, 0.45, w.y) * in1(mod(q.x, 60.0), 12.0, 42.0, w.x) * step(50.0, e) );
  if (known > 0.5) m = max(m, in1(e, 6.0, 36.0, w.x) * in1(mod(y, 4.2), 1.2, 3.2, w.y) * step(y, H - 3.5) * step(1.2, y));
  float a = aim.x > 0.0 ? in1(q.x, min(aim.x, aim.x + aim.y * 45.0), max(aim.x, aim.x + aim.y * 45.0), w.x) * in1(y, 5.5, 10.5, w.y) : 0.0;
  vec3 t = tar * (0.97 + 0.06 * step(0.5, fract(q.x / 50.0))); t = mix(t, mark, m * 0.92); t = mix(t, accent, a);
  float edge = known > 0.5 ? 1.0 : smoothstep(0.0, 60.0, e); c = vec4(t, edge);
}`;
// the path: mode 0 = ribbon that banks with the aircraft, 1 = a line of even width on the screen, 2 = curtain down to the ground, 3 = its shadow
const PATH_V = `#version 300 es
in vec3 p; in vec3 t; in vec3 s; in vec3 c; in vec4 e; uniform mat4 M; uniform vec2 px; uniform float half_, width; uniform int mode; out vec3 col; out float u, k, down;
void main(){
  u = e.x; k = e.y; col = c; down = 0.0;
  if (mode == 0) { gl_Position = M * vec4(p + s * k * half_, 1.0); }
  else if (mode == 2) { down = k > 0.0 ? 0.0 : 1.0; gl_Position = M * vec4(p.x, k > 0.0 ? p.y : min(e.z, p.y), p.z, 1.0); }
  else {
    vec3 a = mode == 3 ? vec3(p.x, e.z + 0.3, p.z) : p; vec4 A = M * vec4(a, 1.0), B = M * vec4(a + (mode == 3 ? vec3(t.x, 0.0, t.z) : t) * max(A.w * 0.01, 0.5), 1.0);
    vec2 d = B.xy / max(B.w, 1e-3) - A.xy / max(A.w, 1e-3); d *= px.yx; float l = length(d); vec2 n = l > 1e-7 ? vec2(-d.y, d.x) / l : vec2(0.0, 1.0);
    A.xy += n * k * width / px * A.w; gl_Position = A;
  }
}`;
const PATH_F = `#version 300 es
precision highp float; in vec3 col; in float u, k, down; uniform float now, dim; uniform highp int mode; uniform vec3 ink; out vec4 o;
void main(){
  float a = u <= now ? 1.0 : dim; vec3 c = col;
  if (mode == 0) { float e = smoothstep(0.80, 0.94, abs(k)); c = mix(c * 0.92, c * 1.12 + 0.05, e); a *= 0.62 + 0.38 * e; if (!gl_FrontFacing) c *= 0.82; }
  else if (mode == 2) { float w = fwidth(u); float bar = 1.0 - smoothstep(w * 0.5, w * 1.5, abs(fract(u - 0.5) - 0.5)); a *= mix(0.17, 0.05, down) + 0.20 * bar * clamp(0.12 / max(w, 1e-4) - 0.6, 0.0, 1.0) * (1.0 - 0.7 * down); }
  else if (mode == 3) { c = ink; a *= 0.45; }
  o = vec4(c, a);
}`;
// the aircraft: every point belongs to a part that can turn about its hinge (1-3 about x, 4 and 5 about y, 6 about z)
const CRAFT_V = `#version 300 es
in vec3 p; in vec3 n; in vec3 c; in vec4 h; uniform mat4 M; uniform mat3 R; uniform float A[7]; uniform vec3 size; out vec3 N, col, P;
vec3 rot(vec3 v, int k, float a){ float s = sin(a), q = cos(a); return k < 4 ? vec3(v.x, v.y * q - v.z * s, v.y * s + v.z * q) : k < 6 ? vec3(v.x * q + v.z * s, v.y, v.z * q - v.x * s) : vec3(v.x * q - v.y * s, v.x * s + v.y * q, v.z); }
void main(){
  int k = int(h.w + 0.5); vec3 q = p, m = n; if (k > 0) { q = h.xyz + rot(p - h.xyz, k, A[k]); m = rot(n, k, A[k]); }
  P = R * (q * size); N = R * (m / size); col = c; gl_Position = M * vec4(P, 1.0);
}`;
const CRAFT_F = `#version 300 es
precision highp float; in vec3 N, col, P; uniform vec3 eye, sky, land; uniform float lift; out vec4 o;
void main(){ vec3 n = normalize(N); vec3 v = normalize(eye - P); if (dot(n, v) < 0.0) n = -n; vec3 s = normalize(vec3(-0.45, 0.75, 0.35)); float d = max(dot(n, s), 0.0); vec3 amb = mix(land * 0.55 + 0.16, sky * 0.42 + 0.36, n.y * 0.5 + 0.5);
  float sp = pow(max(dot(reflect(-s, n), v), 0.0), 32.0) * 0.25; o = vec4(col * (amb + d * 0.62 + lift) + sp, 1.0); }`;
const BLOB_F = `#version 300 es
precision highp float; in vec2 q; uniform vec2 size; uniform vec3 ink; uniform float fade; out vec4 c; void main(){ vec2 v = q / size * 2.0 - vec2(1.0, 0.0); c = vec4(ink, fade * smoothstep(1.0, 0.25, length(v))); }`;

function program(gl, a, b, uniforms) {
  const p = gl.createProgram();
  for (const [t, s] of [[gl.VERTEX_SHADER, a], [gl.FRAGMENT_SHADER, b]]) { const h = gl.createShader(t); gl.shaderSource(h, s); gl.compileShader(h); if (!gl.getShaderParameter(h, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(h)); gl.attachShader(p, h); }
  gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
  const u = {}; for (const n of uniforms.split(' ')) u[n] = gl.getUniformLocation(p, n); return { p, u };
}

// how the aircraft lies in the air: right, up and back as directions in the world
export function frame(hdg, pitch, roll) {
  const h = hdg * Math.PI / 180, p = pitch * Math.PI / 180, r = roll * Math.PI / 180, f = [Math.sin(h) * Math.cos(p), Math.sin(p), -Math.cos(h) * Math.cos(p)], w = [Math.cos(h), 0, Math.sin(h)], u = cross(w, f);
  return { f, right: sub(mul(w, Math.cos(r)), mul(u, Math.sin(r))), up: add(mul(u, Math.cos(r)), mul(w, Math.sin(r))), back: mul(f, -1) };
}
export function lens(eye, look, fov, aspect, near, far) {
  const f = unit(look), w = unit(Math.abs(f[1]) > 0.9995 ? cross(f, [0, 0, -Math.sign(f[1])]) : cross(f, [0, 1, 0])), u = cross(w, f), g = 1 / Math.tan(fov / 2), a = (far + near) / (near - far), b = 2 * far * near / (near - far);
  const V = [w[0], u[0], -f[0], 0, w[1], u[1], -f[1], 0, w[2], u[2], -f[2], 0, -dot(w, eye), -dot(u, eye), dot(f, eye), 1], M = new Float64Array(16);
  for (let i = 0; i < 4; i++) { const x = V[4 * i], y = V[4 * i + 1], z = V[4 * i + 2], q = V[4 * i + 3]; M[4 * i] = x * g / aspect; M[4 * i + 1] = y * g; M[4 * i + 2] = z * a + q * b; M[4 * i + 3] = -z; }
  return { M, eye, f, w, u, g, aspect, fov };
}
const moved = (M, p) => { const Q = Float32Array.from(M); for (let k = 0; k < 4; k++) Q[12 + k] = M[k] * p[0] + M[4 + k] * p[1] + M[8 + k] * p[2] + M[12 + k]; return Q; };

export class World {
  // canvas, flight, report, theme(): colours, opts: {blocks: {scene, forward, centre}}
  constructor(canvas, flight, report, theme, opts = {}) {
    this.canvas = canvas; this.f = flight; this.r = report; this.theme = theme; this.opts = opts; this.mode = 'chase'; this.paintBy = 'speed'; this.now = 0; this.asked = false; this.after = null; this.own = !!opts.blocks;
    this.turnBy = { yaw: 0.35, pitch: 0.24, dist: 1 }; this.free = null; this.smooth = null; this.towerZoom = 1; this.frames = 0;
    const L = report.size?.length || opts.size?.[1], S = report.size?.span || opts.size?.[0]; this.length = Math.max(L || (S ? S * 0.85 : flight.sparse ? 12 : 40), 3); this.span = Math.max(S || (flight.sparse ? 12 : this.length * 1.15), 3);
    const elev = (report.runways || []).find(q => q.elev != null); this.gear = flight.sparse ? this.length * 0.12 : elev ? Math.max(Math.min(elev.y - elev.elev, this.length * 0.4), this.length * 0.03) : this.length * 0.089; this.base = report.ground - flight.at0[1] - this.gear;
    const gl = this.gl = canvas.getContext('webgl2', { antialias: true, alpha: false, powerPreference: 'high-performance' }); if (!gl) throw new Error('no WebGL');
    this.setup();
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; }); canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.setup(); this.redraw(); });
    this.input(); this.watch = new ResizeObserver(() => this.redraw()); this.watch.observe(canvas); this.towers();
  }
  setup() {
    const gl = this.gl;
    this.P = { ground: program(gl, GROUND_V, GROUND_F, 'M eye y R o land line far h'), sky: program(gl, SKY_V, SKY_F, 'L U W k far high sun'), runway: program(gl, RUNWAY_V, RUNWAY_F, 'M a dir size aim known tar mark accent far'), blob: program(gl, RUNWAY_V, BLOB_F, 'M a dir size ink fade'), path: program(gl, PATH_V, PATH_F, 'M px half_ width mode now dim ink'), craft: program(gl, CRAFT_V, CRAFT_F, 'M R A size eye sky land lift') };
    this.quad = this.vao(this.P.sky.p, { p: [new Float32Array([-1, -1, 1, -1, 1, 1, -1, 1]), 2] }, new Uint32Array([0, 1, 2, 0, 2, 3]), [this.P.ground.p]); this.unitq = this.vao(this.P.runway.p, { p: [new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2] }, new Uint32Array([0, 1, 2, 0, 2, 3]), [this.P.blob.p]);
    const m = this.f.sparse ? copter() : airliner(this.span / this.length, this.gear / this.length); this.plain = this.vao(this.P.craft.p, { p: [m.pos, 3], n: [m.nor, 3], c: [m.col, 3], h: [m.hinge, 4] }, m.index); this.blocks = null;
    if (this.opts.blocks) try { this.blocks = this.brick(this.opts.blocks); } catch (e) { console.warn(e); }
    this.path = null; this.colour(this.paintBy);
  }
  vao(p, parts, index, also = []) {      // (the programs of `also` have the same single input at the same place)
    const gl = this.gl, v = gl.createVertexArray(); gl.bindVertexArray(v); const B = {};
    for (const [n, [data, size]] of Object.entries(parts)) { const b = B[n] = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW); for (const q of [p, ...also]) { const l = gl.getAttribLocation(q, n); if (l >= 0) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, size, gl.FLOAT, false, 0, 0); } } }
    const i = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, i); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, index, gl.STATIC_DRAW); gl.bindVertexArray(null); return { v, B, n: index.length };
  }
  brick({ scene, forward, centre }) {      // the real aircraft, block by block
    const g = grid(scene), m = mesh(g), n = m.pos.length / 3, pos = new Float32Array(3 * n), nor = new Float32Array(3 * n), col = new Float32Array(3 * n), c = centre || scene.size.map(v => v / 2), D = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];
    const T = { north: v => v, south: v => [-v[0], v[1], -v[2]], east: v => [v[2], v[1], -v[0]], west: v => [-v[2], v[1], v[0]] }[forward] || (v => v);      // turned so that its nose looks to -z
    for (let i = 0; i < n; i++) { pos.set(T([m.pos[3 * i] - c[0], m.pos[3 * i + 1] - c[1], m.pos[3 * i + 2] - c[2]]), 3 * i); nor.set(T(D[m.tint[4 * i + 3]]), 3 * i); for (let k = 0; k < 3; k++) col[3 * i + k] = m.tint[4 * i + k] / 255; }
    let low = 0; for (let i = 1; i < pos.length; i += 3) low = Math.min(low, pos[i]); this.low = low; return this.vao(this.P.craft.p, { p: [pos, 3], n: [nor, 3], c: [col, 3], h: [new Float32Array(4 * n), 4] }, m.index);
  }
  // the points of the ribbon: the rows, and more between them where they are far apart in a turn
  points() {
    if (this.pts) return this.pts; const f = this.f, d = f.d, U = [], jump = new Set((d.gaps || []).map(g => g[0])); let cut = [];
    for (let i = 0; i < f.n; i++) {
      U.push(d.u[i]); if (i + 1 >= f.n) break; const way = Math.hypot(d.x[i + 1] - d.x[i], d.y[i + 1] - d.y[i], d.z[i + 1] - d.z[i]), h = d.u[i + 1] - d.u[i]; if (way > 400 && way > 3 * h * Math.max(d.v[i], d.v[i + 1], 1)) { cut.push(U.length - 1); continue; }
      const n = f.sparse ? 1 : Math.min(Math.ceil(way / (Math.abs(wrap(d.trk[i + 1] - d.trk[i])) > 0.6 ? 25 : 120)), 24); for (let k = 1; k < n; k++) U.push(d.u[i] + h * k / n);
    }
    const S = U.map(u => f.at(u)), P = []; for (let i = 0; i < S.length; i++) { const a = S[Math.max(i - 1, 0)], b = S[Math.min(i + 1, S.length - 1)], s = S[i], t = unit([b.x - a.x, b.y - a.y, b.z - a.z]), F = frame(s.trk || s.hdg, 0, s.roll || 0); P.push({ s, p: [s.x, s.y, s.z], t: Math.hypot(b.x - a.x, b.y - a.y, b.z - a.z) > 0.05 ? t : F.f, w: F.right, g: s.ra != null ? s.y - Math.max(s.ra, 0) - this.gear : this.base }); }
    return this.pts = { P, cut: new Set(cut), jump };
  }
  colour(by) {
    this.paintBy = by; const T = this.theme(), C = paint(this.f, by, T), { P, cut } = this.points(), n = P.length, c = new Float32Array(6 * n); this.legend = C.legend;
    for (let i = 0; i < n; i++) { const v = C.of(P[i].s.i); c.set(v, 6 * i); c.set(v, 6 * i + 3); }
    if (!this.path) {
      const p = new Float32Array(6 * n), t = new Float32Array(6 * n), s = new Float32Array(6 * n), e = new Float32Array(8 * n), I = [];
      for (let i = 0; i < n; i++) { const q = P[i]; for (const k of [0, 1]) { p.set(q.p, 6 * i + 3 * k); t.set(q.t, 6 * i + 3 * k); s.set(q.w, 6 * i + 3 * k); e.set([q.s.u, k ? 1 : -1, q.g, 0], 8 * i + 4 * k); } if (i + 1 < n && !cut.has(i)) I.push(2 * i, 2 * i + 1, 2 * i + 3, 2 * i, 2 * i + 3, 2 * i + 2); }
      this.path = this.vao(this.P.path.p, { p: [p, 3], t: [t, 3], s: [s, 3], c: [c, 3], e: [e, 4] }, new Uint32Array(I)); this.slope();
    } else { const gl = this.gl; gl.bindBuffer(gl.ARRAY_BUFFER, this.path.B.c); gl.bufferData(gl.ARRAY_BUFFER, c, gl.STATIC_DRAW); }
    this.redraw();
  }
  slope() {      // the glideslope that it should have followed, on the centreline
    const f = this.f, d = f.d; this.gs = null; if (!d.hT || !d.xtk) return; const L = []; for (const s of f.spans) if (s.phase === 'APPROACH') { L.length = 0; for (let i = s.a; i <= s.b; i++) if (d.hT[i] != null && f.word('vert', i) === 'GS' && f.word('lat', i) === 'LOC' && f.end - d.u[i] < 400) L.push(i); }
    if (L.length < 20) return; const r = (this.r.runways || []).at(-1); if (!r) return; const q = r.crs * Math.PI / 180, P = L.map(i => { const side = (d.x[i] + f.at0[0] - r.x) * Math.cos(q) + (d.z[i] + f.at0[2] - r.z) * Math.sin(q); return Math.abs(side) < 400 ? [d.x[i] - side * Math.cos(q), d.hT[i], d.z[i] - side * Math.sin(q), d.u[i]] : null; }).filter(Boolean); if (P.length < 20) return;
    const n = P.length, p = new Float32Array(6 * n), t = new Float32Array(6 * n), s = new Float32Array(6 * n), c = new Float32Array(6 * n).fill(1), e = new Float32Array(8 * n), I = [];
    for (let i = 0; i < n; i++) { const a = P[Math.max(i - 1, 0)], b = P[Math.min(i + 1, n - 1)], v = unit(sub(b.slice(0, 3), a.slice(0, 3))); for (const k of [0, 1]) { p.set(P[i].slice(0, 3), 6 * i + 3 * k); t.set(v, 6 * i + 3 * k); e.set([P[i][3], k ? 1 : -1, 0, 0], 8 * i + 4 * k); } if (i + 1 < n && Math.floor(i / 6) % 2 === 0) I.push(2 * i, 2 * i + 1, 2 * i + 3, 2 * i, 2 * i + 3, 2 * i + 2); }
    this.gs = this.vao(this.P.path.p, { p: [p, 3], t: [t, 3], s: [s, 3], c: [c, 3], e: [e, 4] }, new Uint32Array(I));
  }
  towers() {      // where somebody would stand and watch: beside the takeoff and beside the touchdown
    const E = this.r.events || [], f = this.f, spot = (u, back) => { const s = f.at(u), F = frame(s.trk || s.hdg, 0, 0), a = 1.6 * this.span + 45; return { u, at: [s.x + F.right[0] * a + F.f[0] * back, Math.max(s.y - (s.ra || 0) - this.gear, this.base) + 10 + this.length * 0.22, s.z + F.right[2] * a + F.f[2] * back] }; };
    const up = E.find(e => e.name === 'Off the ground' || e.name === 'Takeoff'), down = [...E].reverse().find(e => ['Touchdown', 'Crash', 'Landed'].includes(e.name)); this.T = []; if (up) this.T.push(spot(up.u, 60)); if (down) this.T.push(spot(down.u, 140)); if (!this.T.length) this.T.push(spot(f.end / 2, 200));
  }
  set(mode) {
    this.whole = mode === 'all'; if (this.whole) {      // from above, the longer side of the flight across the picture, as near as it fits
      const [x0, x1] = this.f.range('x'), [z0, z1] = this.f.range('z'), [, y1] = this.f.range('y'), a = this.aspect || 1.6, c = this.free = { at: [(x0 + x1) / 2, this.base, (z0 + z1) / 2], yaw: z1 - z0 > (x1 - x0) * 1.15 && a > 1 ? Math.PI / 2 : 0, pitch: 0.92, dist: 60 }; this.mode = 'free'; this.aspect = a;
      for (; c.dist < 100000; c.dist *= 1.06) { this.L = this.camera(this.f.at(this.now), 0); if ([x0, x1].every(x => [z0, z1].every(z => [this.base, y1].every(y => { const p = this.ndc([x, y, z]); return p && Math.abs(p[0]) < 0.88 && p[1] < 0.78 && p[1] > -0.72; })))) break; } mode = 'free';
    }
    else if (mode === 'free' && this.mode !== 'free') { const L = this.L, s = this.state || this.f.at(this.now); if (L) { const p = [s.x, s.y, s.z], v = sub(p, L.eye), d = Math.max(Math.hypot(...v), 5); this.free = { at: p, yaw: Math.atan2(v[0], -v[2]), pitch: Math.asin(Math.max(-1, Math.min(1, -v[1] / d))), dist: Math.min(d, 4000) }; } }
    this.mode = mode; this.smooth = null; this.redraw();
  }
  centre() { const s = this.f.at(this.now); if (this.free) this.free.at = [s.x, s.y, s.z]; this.redraw(); }
  redraw() { if (!this.asked) { this.asked = true; requestAnimationFrame(() => { this.asked = false; if (!this.busy) this.draw(this.now); }); } }
  camera(s, dt) {
    const p = [s.x, s.y, s.z], L = this.length, W = this.turnBy, a = this.aspect; let eye, look, fov = 0.8, near = 1;
    if (this.mode === 'chase') {
      const h = (s.trk && s.v > 3 ? s.trk : s.hdg) * Math.PI / 180, q = this.smooth || { h, y: s.pitch || 0 }, k = dt ? 1 - Math.exp(-dt * 2.2) : 1; let dh = Math.atan2(Math.sin(h - q.h), Math.cos(h - q.h)); q.h += dh * (this.smooth ? k : 1); this.smooth = q;
      const yaw = q.h - W.yaw, pt = W.pitch, d = Math.max(L, this.span) * 2.05 * W.dist, f = [Math.sin(yaw) * Math.cos(pt), -Math.sin(pt), -Math.cos(yaw) * Math.cos(pt)]; eye = sub(add(p, [0, L * 0.06, 0]), mul(f, d)); near = Math.max(d * 0.03, 0.3);
    } else if (this.mode === 'tower') {
      const T = this.T.length > 1 && s.u > (this.T[0].u + this.T[1].u) / 2 ? this.T[1] : this.T[0]; eye = [...T.at]; const d = Math.hypot(...sub(p, eye)); fov = Math.max(Math.min(2 * Math.atan(Math.max(this.span, this.length) * 0.95 / Math.max(d, 1)) / this.towerZoom, 1.15), 0.03); near = Math.max(d * 0.05, 0.5);
    } else { const c = this.free ||= { at: p, yaw: 0.5, pitch: 0.4, dist: 400 }, f = [Math.sin(c.yaw) * Math.cos(c.pitch), -Math.sin(c.pitch), -Math.cos(c.yaw) * Math.cos(c.pitch)]; eye = sub(c.at, mul(f, c.dist)); near = Math.max(c.dist * 0.02, 0.4); look = f; }
    const floor = this.base + 2; if (eye[1] < floor) { eye[1] = floor; if (this.mode === 'free') look = sub(this.free.at, eye); } look ||= sub(add(p, this.mode === 'chase' ? [0, L * 0.06, 0] : [0, 0, 0]), eye); if (a < 1) fov = 2 * Math.atan(Math.tan(fov / 2) / Math.max(a, 0.5));
    return lens(eye, look, fov, a, near, 160000);
  }
  draw(u, dt = 0) {
    const gl = this.gl, c = this.canvas; if (this.lost) return; const k = Math.min(devicePixelRatio || 1, 2) * (this.scale || 1), W = Math.round(c.clientWidth * k), H = Math.round(c.clientHeight * k); if (!W || !H) return; if (c.width !== W || c.height !== H) { c.width = W; c.height = H; }
    this.now = u; this.aspect = W / H; this.frames++; const f = this.f, s = this.state = f.at(u), T = this.theme(), L = this.L = this.camera(s, dt), M = Float32Array.from(L.M), far = hex(T.far), sky = hex(T.high), land = hex(T.land);
    gl.viewport(0, 0, W, H); gl.disable(gl.DEPTH_TEST); gl.disable(gl.CULL_FACE); gl.disable(gl.BLEND); gl.depthMask(true); gl.clear(gl.DEPTH_BUFFER_BIT); gl.depthMask(false); gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE);
    const use = P => { gl.useProgram(P.p); return P.u; }, go = v => { gl.bindVertexArray(v.v); gl.drawElements(gl.TRIANGLES, v.n, gl.UNSIGNED_INT, 0); }; let q = use(this.P.sky);
    gl.uniform3fv(q.L, L.f); gl.uniform3fv(q.U, L.u); gl.uniform3fv(q.W, L.w); gl.uniform2f(q.k, L.aspect / L.g, 1 / L.g); gl.uniform3fv(q.far, far); gl.uniform3fv(q.high, sky); gl.uniform3fv(q.sun, hex(T.sun)); go(this.quad);
    q = use(this.P.ground); gl.uniformMatrix4fv(q.M, false, M); gl.uniform3fv(q.eye, L.eye); gl.uniform1f(q.y, this.base); gl.uniform1f(q.R, 150000); const m = (v, n) => (v % n + n) % n; gl.uniform2f(q.o, m(L.eye[0] + f.at0[0], 10000), m(L.eye[2] + f.at0[2], 10000)); gl.uniform3fv(q.land, land); gl.uniform3fv(q.line, hex(T.grid)); gl.uniform3fv(q.far, far); gl.uniform1f(q.h, Math.max(L.eye[1] - this.base, 1)); go(this.quad);
    gl.enable(gl.BLEND); q = use(this.P.runway); gl.uniformMatrix4fv(q.M, false, M); gl.uniform3fv(q.tar, hex(T.tar)); gl.uniform3fv(q.mark, hex(T.mark)); gl.uniform3fv(q.accent, hex(T.aim));
    for (const r of this.r.runways || []) { const a = r.crs * Math.PI / 180; gl.uniform3f(q.a, r.x - f.at0[0], Math.max(r.y - f.at0[1] - this.gear, this.base) + 0.05, r.z - f.at0[2]); gl.uniform2f(q.dir, Math.sin(a), -Math.cos(a)); gl.uniform2f(q.size, r.len, Math.min(45, Math.max(this.span * 1.2, 20))); gl.uniform2f(q.aim, r.aim ?? -1, r.aimTurned ? -1 : 1); gl.uniform1f(q.known, r.known ? 1 : 0); go(this.unitq); }
    const P = use(this.P.path), one = (mode, v = this.path, dim = 0.33, width = 1.25, now = u) => { gl.uniform1i(P.mode, mode); gl.uniform1f(P.dim, dim); gl.uniform1f(P.width, width * k); gl.uniform1f(P.now, now); go(v); }; gl.uniformMatrix4fv(P.M, false, M); gl.uniform2f(P.px, W / 2, H / 2); gl.uniform1f(P.half_, Math.min(Math.max(this.span * 0.09, 0.8), 8)); gl.uniform3fv(P.ink, hex(T.shade));
    one(3, this.path, 0.5, 1); const D = Math.hypot(...sub([s.x, s.y, s.z], L.eye)), g = s.ra != null ? s.y - Math.max(s.ra, 0) - this.gear : this.base, h = Math.max(s.y - this.gear - g, 0);
    // the aircraft is drawn larger when it would be only a dot
    const big = this.big = Math.max(1, D * Math.tan(L.fov / 2) * 2 / H * 34 * (devicePixelRatio || 1) / Math.max(this.span, this.length)), R = this.span * big; q = use(this.P.blob); gl.uniformMatrix4fv(q.M, false, M); const a = (s.hdg || 0) * Math.PI / 180;
    gl.uniform3f(q.a, s.x - Math.sin(a) * R * 0.6, g + 0.1, s.z + Math.cos(a) * R * 0.6); gl.uniform2f(q.dir, Math.sin(a), -Math.cos(a)); gl.uniform2f(q.size, R * 1.2, R * 1.2); gl.uniform3fv(q.ink, hex(T.shade)); gl.uniform1f(q.fade, 0.18 + 0.4 * Math.exp(-h / (this.span * 2))); go(this.unitq);
    gl.enable(gl.DEPTH_TEST); gl.depthMask(true); this.craft(s, L, T, big, sky, land); use(this.P.path); gl.depthMask(false); one(2, this.path, 0.55); if (this.gs) { gl.uniform3fv(P.ink, hex(T.aim)); one(1, this.gs, 1, 0.9); } gl.depthMask(true); one(0, this.path, 0.4); gl.depthMask(false); one(1, this.path, 0.42, 1.3);
    gl.depthMask(true); gl.bindVertexArray(null); if (this.after) this.after(this);
  }
  craft(s, L, T, big, sky, land) {
    const gl = this.gl, F = frame(s.hdg || 0, s.pitch || 0, s.roll || 0), q = this.P.craft.u, own = this.own && this.blocks, p = [s.x, s.y, s.z]; gl.useProgram(this.P.craft.p); gl.uniformMatrix4fv(q.M, false, moved(L.M, p)); gl.uniformMatrix3fv(q.R, false, [...F.right, ...F.up, ...F.back].map(v => v * big)); const e = sub(L.eye, p);
    gl.uniform3fv(q.eye, e); gl.uniform3fv(q.sky, sky); gl.uniform3fv(q.land, land); gl.uniform1f(q.lift, own ? 0.1 : 0); const t = s.u; gl.uniform1fv(q.A, [0, (s.ail || 0) * 0.42, -(s.ail || 0) * 0.42, -(s.ele || 0) * 0.42, (s.rud || 0) * 0.42, t * 21, t * (6 + 30 * (s.thr || 0))]);
    if (own) gl.uniform3f(q.size, 1, 1, 1); else gl.uniform3f(q.size, this.span, this.length, this.length); gl.bindVertexArray((own ? this.blocks : this.plain).v); gl.drawElements(gl.TRIANGLES, (own ? this.blocks : this.plain).n, gl.UNSIGNED_INT, 0);
  }
  ndc(p) { const M = this.L?.M; if (!M) return null; const w = M[3] * p[0] + M[7] * p[1] + M[11] * p[2] + M[15]; return w <= 0 ? null : [(M[0] * p[0] + M[4] * p[1] + M[8] * p[2] + M[12]) / w, (M[1] * p[0] + M[5] * p[1] + M[9] * p[2] + M[13]) / w, w]; }
  onScreen(p) { const q = this.ndc(p); return !q || Math.abs(q[0]) > 1.05 || Math.abs(q[1]) > 1.05 ? null : [(q[0] + 1) / 2 * this.canvas.clientWidth, (1 - q[1]) / 2 * this.canvas.clientHeight, q[2]]; }
  turn(dx, dy) { if (this.mode === 'chase') { const W = this.turnBy; W.yaw += dx; W.pitch = Math.max(-0.35, Math.min(1.5, W.pitch + dy)); } else if (this.mode === 'free') { const c = this.free; c.yaw -= dx; c.pitch = Math.max(-0.2, Math.min(1.55, c.pitch + dy)); } this.redraw(); }
  zoom(k) { if (this.mode === 'chase') this.turnBy.dist = Math.max(0.35, Math.min(60, this.turnBy.dist * k)); else if (this.mode === 'tower') this.towerZoom = Math.max(0.15, Math.min(6, this.towerZoom / k)); else this.free.dist = Math.max(4, Math.min(120000, this.free.dist * k)); this.redraw(); }
  shift(dx, dy) { if (this.mode !== 'free') this.set('free'); const c = this.free, k = c.dist * 0.85 / this.canvas.clientHeight, w = [Math.cos(c.yaw), 0, Math.sin(c.yaw)], f = [Math.sin(c.yaw), 0, -Math.cos(c.yaw)], t = Math.max(Math.sin(c.pitch), 0.25); c.at = add(c.at, add(mul(w, -dx * k), mul(f, dy * k / t))); this.redraw(); this.on?.(); }
  input() {
    const c = this.canvas, P = new Map(); let two = 0;
    c.addEventListener('pointerdown', e => { c.setPointerCapture(e.pointerId); P.set(e.pointerId, [e.clientX, e.clientY]); c.classList.add('grab'); });
    c.addEventListener('pointermove', e => { const a = P.get(e.pointerId); if (!a) return; const dx = e.clientX - a[0], dy = e.clientY - a[1]; P.set(e.pointerId, [e.clientX, e.clientY]);
      if (P.size === 2) { const [q, w] = [...P.values()], d = Math.hypot(q[0] - w[0], q[1] - w[1]); if (two) this.zoom(two / Math.max(d, 1)); two = d; if (this.mode === 'free') this.shift(dx / 2, dy / 2); } else if (e.buttons & 6 || e.shiftKey) this.shift(dx, dy); else this.turn(dx * 0.007, dy * 0.007); });
    const up = e => { P.delete(e.pointerId); two = 0; if (!P.size) c.classList.remove('grab'); }; c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up); c.addEventListener('contextmenu', e => e.preventDefault());
    c.addEventListener('wheel', e => { e.preventDefault(); this.zoom(Math.exp(Math.sign(e.deltaY) * Math.min(Math.abs(e.deltaY), 100) * 0.0016)); }, { passive: false });
  }
  close() { this.watch.disconnect(); this.lost = true; this.gl.getExtension('WEBGL_lose_context')?.loseContext(); }
}
