// Draws the aircraft with WebGL. Written for this page: no library, nothing from the network.
import { onTheme, tone } from './theme.js';
import { grid, mesh, pick, camera, ray, project, fit, Solid } from './mesh.js';

const VS = `#version 300 es
in vec3 p; in vec4 t; uniform mat4 M; out vec3 q; out vec3 c; flat out int s;
void main(){ gl_Position = M * vec4(p, 1.0); q = p; c = t.rgb; s = int(t.a * 255.0 + 0.5); }`;
const FS = `#version 300 es
precision highp float; in vec3 q; in vec3 c; flat in int s; uniform float a; uniform float px; out vec4 o;
void main(){
  float l = s == 2 ? 1.0 : s == 3 ? 0.46 : s < 2 ? 0.74 : 0.86;
  vec3 f = abs(fract(q) - 0.5); vec2 e = s < 2 ? f.yz : s < 4 ? f.xz : f.xy;      // thin lines between the blocks
  float d = 0.5 - max(e.x, e.y); float w = clamp(px * 1.3, 0.02, 0.5);
  l *= mix(0.80, 1.0, smoothstep(0.0, w, d) + clamp(px * 5.0 - 1.0, 0.0, 1.0));
  o = vec4(c * l, a);
}`;
const VO = `#version 300 es
in vec3 p; in vec3 n; in vec4 k; uniform mat4 M; out vec3 v; out vec4 c;
void main(){ gl_Position = M * vec4(p, 1.0); v = n; c = k; }`;
const FO = `#version 300 es
precision highp float; in vec3 v; in vec4 c; uniform float dim; uniform vec3 eye; out vec4 o;
void main(){ float l = 0.62 + 0.38 * abs(dot(normalize(v), normalize(vec3(0.4, 0.8, 0.45)))); o = vec4(c.rgb * l, c.a * dim); }`;

function program(gl, a, b) {
  const p = gl.createProgram();
  for (const [t, s] of [[gl.VERTEX_SHADER, a], [gl.FRAGMENT_SHADER, b]]) {
    const h = gl.createShader(t); gl.shaderSource(h, s); gl.compileShader(h);
    if (!gl.getShaderParameter(h, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(h));
    gl.attachShader(p, h);
  }
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
  return p;
}

export class View {
  // canvas; on: {pick(cell index, place), hover(cell index, place), moved()}
  constructor(canvas, on = {}) {
    this.canvas = canvas; this.on = on; this.alpha = 1; this.dirty = true;
    this.cam = { at: [0, 0, 0], yaw: 0.6, pitch: 0.45, dist: 40, fov: 0.75 };
    const gl = this.gl = canvas.getContext('webgl2', { antialias: true, alpha: false });
    if (!gl) throw new Error('no WebGL');
    this.setup();
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.setup(); if (this.g) { this.upload(); this.overlay(this.solid); } });
    this.input();
    this.watch = new ResizeObserver(() => { this.dirty = true; this.tick(); });
    this.watch.observe(canvas); this.off = onTheme(() => this.redraw());
  }
  setup() {
    const gl = this.gl;
    this.pb = program(gl, VS, FS); this.po = program(gl, VO, FO); this.ub = {}; this.uo = {};
    for (const n of ['M', 'a', 'px']) this.ub[n] = gl.getUniformLocation(this.pb, n);
    for (const n of ['M', 'dim', 'eye']) this.uo[n] = gl.getUniformLocation(this.po, n);
    this.vb = this.vo = null;
  }
  array(p, parts, index) {
    const gl = this.gl, v = gl.createVertexArray(), B = []; gl.bindVertexArray(v);
    for (const [name, data, size, type, norm] of parts) {
      const b = gl.createBuffer(), l = gl.getAttribLocation(p, name); B.push(b);
      gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
      if (l >= 0) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, size, type, norm, 0, 0); }
    }
    const i = gl.createBuffer(); B.push(i); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, i); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, index, gl.STATIC_DRAW);
    gl.bindVertexArray(null);
    return { v, B, n: index.length };
  }
  drop(o) { if (o) { this.gl.deleteVertexArray(o.v); o.B.forEach(b => this.gl.deleteBuffer(b)); } }
  show(scene) {
    this.g = grid(scene); this.scene = scene; this.upload(); this.reset();
  }
  upload(tintOf) {
    const gl = this.gl, m = mesh(this.g, tintOf); this.drop(this.vb);
    this.vb = this.array(this.pb, [['p', m.pos, 3, gl.FLOAT, false], ['t', m.tint, 4, gl.UNSIGNED_BYTE, true]], m.index);
    this.redraw();
  }
  overlay(solid) {
    const gl = this.gl; this.solid = solid; this.drop(this.vo); this.vo = null;
    if (solid && solid.index.length) { const m = solid.done(); this.vo = this.array(this.po, [['p', m.pos, 3, gl.FLOAT, false], ['n', m.nor, 3, gl.FLOAT, false], ['k', m.col, 4, gl.FLOAT, false]], m.index); }
    this.redraw();
  }
  reset(yaw, pitch) {
    const s = this.g.size, c = this.cam; if (yaw !== undefined) c.yaw = yaw; if (pitch !== undefined) c.pitch = pitch; c.at = s.map(v => v / 2);
    c.dist = fit(c, s, (this.canvas.clientWidth || 4) / (this.canvas.clientHeight || 3)); this.redraw();
  }
  redraw() { this.dirty = true; if (!this.asked) { this.asked = true; requestAnimationFrame(() => { this.asked = false; this.tick(); }); } }
  tick() {
    if (!this.dirty || this.lost || !this.g) return;
    const gl = this.gl, k = Math.min(window.devicePixelRatio || 1, 2), W = Math.round(this.canvas.clientWidth * k), H = Math.round(this.canvas.clientHeight * k);
    if (!W || !H) return;
    this.dirty = false;
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
    const v = this.eye = camera(this.cam, W / H);
    gl.viewport(0, 0, W, H); const bg = parseInt(tone('bg').slice(1), 16) || 0; gl.clearColor((bg >> 16 & 255) / 255, (bg >> 8 & 255) / 255, (bg & 255) / 255, 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST); gl.disable(gl.CULL_FACE); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.useProgram(this.pb); gl.uniformMatrix4fv(this.ub.M, false, v.M); gl.uniform1f(this.ub.a, this.alpha); gl.uniform1f(this.ub.px, this.cam.dist * this.cam.fov / H);
    if (this.alpha < 1) { gl.enable(gl.BLEND); gl.depthMask(false); } else { gl.disable(gl.BLEND); gl.depthMask(true); }
    gl.bindVertexArray(this.vb.v); gl.drawElements(gl.TRIANGLES, this.vb.n, gl.UNSIGNED_INT, 0);
    if (this.vo) {      // what lies behind blocks shines through, only darker
      gl.enable(gl.BLEND); gl.useProgram(this.po); gl.uniformMatrix4fv(this.uo.M, false, v.M); gl.bindVertexArray(this.vo.v);
      gl.depthMask(false);
      if (this.alpha === 1) { gl.disable(gl.DEPTH_TEST); gl.uniform1f(this.uo.dim, 0.33); gl.drawElements(gl.TRIANGLES, this.vo.n, gl.UNSIGNED_INT, 0); gl.enable(gl.DEPTH_TEST); }
      gl.depthMask(this.alpha < 1); gl.uniform1f(this.uo.dim, 1); gl.drawElements(gl.TRIANGLES, this.vo.n, gl.UNSIGNED_INT, 0);
    }
    gl.depthMask(true); gl.bindVertexArray(null);
    if (this.on.moved) this.on.moved();
  }
  find(e) {
    const r = this.canvas.getBoundingClientRect(), x = 2 * (e.clientX - r.left) / r.width - 1, y = 1 - 2 * (e.clientY - r.top) / r.height;
    const v = camera(this.cam, r.width / r.height);
    return pick(this.g, v.eye, ray(v, x, y));
  }
  onScreen(p) {      // place -> pixels in the canvas
    const w = this.canvas.clientWidth, h = this.canvas.clientHeight, q = project(camera(this.cam, w / h), p);
    return q && [(q[0] + 1) / 2 * w, (1 - q[1]) / 2 * h];
  }
  turn(dx, dy) { const c = this.cam; c.yaw -= dx; c.pitch = Math.max(-1.55, Math.min(1.55, c.pitch + dy)); this.redraw(); }
  zoom(f) { const c = this.cam; c.dist = Math.max(2, Math.min(1500, c.dist * f)); this.redraw(); }
  shift(dx, dy) {
    const v = camera(this.cam, 1), k = this.cam.dist * this.cam.fov / this.canvas.clientHeight;
    this.cam.at = this.cam.at.map((p, i) => p - v.right[i] * dx * k + v.up[i] * dy * k); this.redraw();
  }
  input() {
    const c = this.canvas, P = new Map(); let moved = 0, two = 0;
    c.addEventListener('pointerdown', e => { c.setPointerCapture(e.pointerId); P.set(e.pointerId, [e.clientX, e.clientY]); moved = 0; });
    c.addEventListener('pointermove', e => {
      const a = P.get(e.pointerId);
      if (!a) { if (this.on.hover && this.g && !this.wait) { this.wait = true; requestAnimationFrame(() => { this.wait = false; this.on.hover(this.find(e), e); }); } return; }
      const dx = e.clientX - a[0], dy = e.clientY - a[1]; P.set(e.pointerId, [e.clientX, e.clientY]); moved += Math.abs(dx) + Math.abs(dy);
      if (P.size === 2) {
        const [q, w] = [...P.values()], d = Math.hypot(q[0] - w[0], q[1] - w[1]); if (two) this.zoom(two / d); two = d; this.shift(dx / 2, dy / 2);
      } else if (e.buttons & 2 || e.buttons & 4 || e.shiftKey) this.shift(dx, dy); else this.turn(dx * 0.008, dy * 0.008);
    });
    const up = e => { if (P.delete(e.pointerId) && moved < 5 && e.type === 'pointerup' && e.button === 0 && this.g && this.on.pick) this.on.pick(this.find(e), e); two = 0; };
    c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up);
    c.addEventListener('contextmenu', e => e.preventDefault());
    c.addEventListener('wheel', e => { e.preventDefault(); this.zoom(Math.exp(Math.sign(e.deltaY) * Math.min(Math.abs(e.deltaY), 100) * 0.0015)); }, { passive: false });
    c.addEventListener('keydown', e => {
      const k = { ArrowLeft: () => this.turn(-0.12, 0), ArrowRight: () => this.turn(0.12, 0), ArrowUp: () => this.turn(0, 0.12), ArrowDown: () => this.turn(0, -0.12), '+': () => this.zoom(0.85), '=': () => this.zoom(0.85), '-': () => this.zoom(1.18), Home: () => this.reset(0.6, 0.45) }[e.key];
      if (k) { e.preventDefault(); k(); }
    });
  }
}
export { Solid };
