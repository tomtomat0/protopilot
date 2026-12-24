// The page "Map of the land": the real heights of a world or a server, drawn as if the sun stood in the north-west.
import { el, swap, more, api, follow, icon, many, ago } from './lib.js';
import { tone, onTheme, light } from './theme.js';

const N = 64, NONE = -32768;
// height -> colour, for land and for water. Lighter and browner = higher; the steps lie where Minecraft's land has its hills
const LAND = [[-64, 74, 92, 70], [40, 82, 112, 74], [63, 98, 140, 84], [80, 132, 160, 92], [110, 176, 176, 110], [150, 196, 164, 108], [200, 170, 126, 92], [260, 150, 120, 108], [310, 226, 226, 230], [600, 255, 255, 255]];
export function paint(y, wet) {
  if (wet) { const k = Math.max(0, Math.min(1, (y - 30) / 120)); return [52 + 30 * k, 104 + 40 * k, 160 + 30 * k]; }
  let i = 1; while (i < LAND.length - 1 && LAND[i][0] < y) i++; const a = LAND[i - 1], b = LAND[i], k = Math.max(0, Math.min(1, (y - a[0]) / (b[0] - a[0]))); return [1, 2, 3].map(c => a[c] + k * (b[c] - a[c]));
}
const bytes = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
export const level = (scale, most = 9) => Math.max(0, Math.min(most, Math.ceil(Math.log2(1 / scale) - 0.01)));      // columns of 2^level blocks: about one for each point of the screen
const nice = n => { const p = 10 ** Math.floor(Math.log10(n)); return [5, 2, 1].map(q => q * p).find(q => q <= n) || p; };
const dist = m => m < 995 ? `${Math.round(m / 10) * 10} m` : `${(m / 1000).toFixed(m < 9950 ? 1 : 0)} km`;
const LAMP = { green: 'green', yellow: 'amber', red: 'red', gray: 'gray' };

export class LandMap {      // canvas with the land; drag, wheel, arrows, + and -
  constructor(info, on = {}) {
    Object.assign(this, { info, on, tiles: new Map(), want: [], busy: 0, marks: [], strips: [], box: null, dead: false, x: info.middle?.[0] || 0, z: info.middle?.[1] || 0, scale: 0.1 });
    this.canvas = el('canvas', { tabindex: 0, role: 'img', class: 'landmap', 'aria-label': 'Map of the land. Arrow keys move it, plus and minus zoom.' }); this.tip = el('div', { class: 'tip', hidden: true }); this.key = el('canvas', { class: 'landkey', width: 160, height: 26, 'aria-hidden': 'true' });
    const bt = (t, label, f) => el('button', { 'aria-label': label, title: label, onclick: f }, t);
    this.box_ = el('div', { class: 'stage' }, this.canvas, this.tip, el('div', { class: 'landlegend' }, this.key, el('span', {}, 'Height Y'), this.wait = el('span', { class: 'dim', hidden: true, role: 'status' }, '· drawing ...')), el('div', { class: 'tools' }, bt('+', 'Closer', () => this.zoom(2)), bt('−', 'Farther away', () => this.zoom(0.5)), bt('Everything', 'Show all the land that is known', () => this.all())));
    const c = this.canvas; let grab = null;
    c.onpointerdown = e => { grab = [e.clientX, e.clientY, this.x, this.z]; c.setPointerCapture(e.pointerId); };
    c.onpointermove = e => { if (grab) { this.x = grab[2] - (e.clientX - grab[0]) / this.scale; this.z = grab[3] - (e.clientY - grab[1]) / this.scale; this.draw(); } this.hover(e); };
    c.onpointerup = c.onpointercancel = () => grab = null; c.onpointerleave = () => this.tip.hidden = true;
    c.addEventListener('wheel', e => { e.preventDefault(); this.zoom(Math.exp(-e.deltaY * 0.0015), e); this.hover(e); }, { passive: false });
    c.onkeydown = e => { const s = 80 / this.scale, k = { ArrowLeft: [-s, 0], ArrowRight: [s, 0], ArrowUp: [0, -s], ArrowDown: [0, s] }[e.key]; if (k && !e.altKey) { this.x += k[0]; this.z += k[1]; this.draw(); } else if (e.key === '+' || e.key === '=') this.zoom(1.5); else if (e.key === '-') this.zoom(1 / 1.5); else return; e.preventDefault(); };
    this.off = onTheme(() => { this.tiles.forEach(t => t.img = null); this.legend(); this.draw(); }); this.see = globalThis.ResizeObserver ? new ResizeObserver(() => this.draw()) : null; this.see?.observe(this.box_); this.legend();
  }
  close() { this.dead = true; this.off(); this.see?.disconnect(); }
  legend() {
    const g = this.key.getContext('2d'); g.clearRect(0, 0, 160, 26); for (let i = 0; i < 160; i++) { const [r, q, b] = paint(40 + i * 2, false); g.fillStyle = `rgb(${r | 0},${q | 0},${b | 0})`; g.fillRect(i, 0, 1, 12); }
    g.fillStyle = tone('text'); g.font = '11px system-ui'; for (const y of [63, 150, 250, 340]) { g.textAlign = y > 330 ? 'right' : 'center'; g.fillText(y, (y - 40) / 2, 24); }
  }
  size() { const r = this.canvas.getBoundingClientRect(); return [Math.max(r.width, 50), Math.max(r.height, 50)]; }
  at(e) { const r = this.canvas.getBoundingClientRect(); return [this.x + (e.clientX - r.left - r.width / 2) / this.scale, this.z + (e.clientY - r.top - r.height / 2) / this.scale]; }
  to(x, z) { const [w, h] = this.size(); return [(x - this.x) * this.scale + w / 2, (z - this.z) * this.scale + h / 2]; }
  view() { const [w, h] = this.size(); return [this.x - w / 2 / this.scale, this.z - h / 2 / this.scale, this.x + w / 2 / this.scale, this.z + h / 2 / this.scale]; }
  zoom(k, e) { const p = e && this.at(e); this.scale = Math.max(0.002, Math.min(8, this.scale * k)); if (p) { const q = this.at(e); this.x += p[0] - q[0]; this.z += p[1] - q[1]; } this.draw(); }
  fit(a, room = 1.15) { const [w, h] = this.size(); this.x = (a[0] + a[2]) / 2; this.z = (a[1] + a[3]) / 2; this.scale = Math.max(0.002, Math.min(2, Math.min(w / (a[2] - a[0] + 200), h / (a[3] - a[1] + 200)) / room)); this.draw(); }
  all() { if (this.info.box) this.fit(this.info.box, 1.05); }
  tile(l, x, z) { const t = this.tiles.get(`${l},${x},${z}`); if (t) t.used = performance.now(); return t; }
  height(x, z) {      // {y, step}: the finest that is here already
    for (let l = 0; l < 10; l++) { const s = N << l, t = this.tiles.get(`${l},${Math.floor(x / s)},${Math.floor(z / s)}`); if (!t?.h) continue; const i = Math.floor((x - Math.floor(x / s) * s) / (1 << l)), j = Math.floor((z - Math.floor(z / s) * s) / (1 << l)), y = t.h[j * N + i]; if (y !== NONE) return { y, step: 1 << l, wet: t.w && t.w[(j * N + i) >> 3] >> ((j * N + i) & 7) & 1 }; }
    return null;
  }
  hover(e) {
    const [x, z] = this.at(e), h = this.height(x, z), r = this.canvas.getBoundingClientRect(); this.tip.hidden = false; this.tip.style.left = Math.min(e.clientX - r.left, r.width - 190) + 'px'; this.tip.style.top = Math.min(e.clientY - r.top, r.height - 40) + 'px';
    this.tip.textContent = `X ${Math.floor(x)}  Z ${Math.floor(z)}: ` + (h ? `${h.wet ? 'water' : 'ground'} ${h.step > 4 ? 'up to ' : ''}Y ${h.y}` : 'not known');
  }
  draw() { if (this.dead || this.soon) return; this.soon = requestAnimationFrame(() => { this.soon = 0; if (!this.dead) this.now(); }); }
  now() {
    const [w, h] = this.size(), d = globalThis.devicePixelRatio || 1, c = this.canvas; if (c.width !== Math.round(w * d) || c.height !== Math.round(h * d)) { c.width = Math.round(w * d); c.height = Math.round(h * d); }
    const g = c.getContext('2d'); g.setTransform(d, 0, 0, d, 0, 0); g.fillStyle = tone('sunk'); g.fillRect(0, 0, w, h); g.strokeStyle = tone('rule'); g.lineWidth = 1; g.beginPath(); for (let i = -h; i < w; i += 14) { g.moveTo(i, h); g.lineTo(i + h, 0); } g.stroke();      // hatched = not known
    const l = this.l = level(this.scale * d, this.info.rough), s = N << l, v = this.view(), need = []; g.imageSmoothingEnabled = false;
    for (let z = Math.floor(v[1] / s); z * s < v[3]; z++) for (let x = Math.floor(v[0] / s); x * s < v[2]; x++) {
      const t = this.tile(l, x, z); if (!t) need.push([l, x, z, Math.hypot((x + 0.5) * s - this.x, (z + 0.5) * s - this.z)]);
      const a = this.to(x * s, z * s), b = this.to(x * s + s, z * s + s), X = Math.round(a[0] * d) / d, Y = Math.round(a[1] * d) / d, W = Math.round(b[0] * d) / d - X, H = Math.round(b[1] * d) / d - Y;
      if (t) { if (t.h) g.drawImage(this.image(t, l, x, z), X, Y, W, H); continue; }
      for (let k = 1; k < 5; k++) { const q = this.tile(l + k, x >> k, z >> k); if (q?.h) { const n = N >> k; g.drawImage(this.image(q, l + k, x >> k, z >> k), (x & (1 << k) - 1) * n, (z & (1 << k) - 1) * n, n, n, X, Y, W, H); break; } }
    }
    this.want = need.sort((a, b) => a[3] - b[3]); this.fetch(); this.over(g, w, h); this.wait.hidden = !this.busy;
    if (this.tiles.size > 900) for (const [k] of [...this.tiles].filter(([, t]) => !t.asked).sort((a, b) => a[1].used - b[1].used).slice(0, 300)) this.tiles.delete(k);
    this.on.view?.(this);
  }
  image(t, l, x, z) {
    if (t.img) return t.img; const c = t.img = document.createElement('canvas'); c.width = c.height = N; const g = c.getContext('2d'), I = g.createImageData(N, N), D = I.data, s = 1 << l, up = this.tiles.get(`${l},${x},${z - 1}`)?.h, left = this.tiles.get(`${l},${x - 1},${z}`)?.h, k = 0.55 / s ** 0.75, day = light() ? 1.08 : 0.94;
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
      const o = j * N + i, y = t.h[o]; if (y === NONE) continue; let a = j ? t.h[o - N] : up ? up[(N - 1) * N + i] : y, b = i ? t.h[o - 1] : left ? left[o + N - 1] : y; if (a === NONE) a = y; if (b === NONE) b = y;
      const wet = t.w && t.w[o >> 3] >> (o & 7) & 1, q = day * (1 + Math.max(-0.55, Math.min(0.4, (y - (a + b) / 2) * k))), C = paint(y, wet); for (let n = 0; n < 3; n++) D[o * 4 + n] = C[n] * q; D[o * 4 + 3] = 255;
    }
    g.putImageData(I, 0, 0); return c;
  }
  async fetch() {
    while (this.busy < 3 && this.want.length && !this.dead) {
      const l = this.want[0][0], T = this.want.filter(q => q[0] === l).slice(0, 8); this.want = this.want.filter(q => !T.includes(q)); const K = T.map(q => `${q[0]},${q[1]},${q[2]}`); this.busy++;
      const put = (R, L) => R.forEach((r, i) => { this.tiles.set(L[i], this.higher(L[i], { h: r.h ? new Int16Array(bytes(r.h).buffer) : null, w: r.w ? bytes(r.w) : null, used: performance.now() })); const [m, x, z] = L[i].split(',').map(Number); for (const n of [`${m},${x + 1},${z}`, `${m},${x},${z + 1}`]) { const t = this.tiles.get(n); if (t) t.img = null; } });
      for (const k of K) this.tiles.set(k, { h: null, used: performance.now(), asked: true });
      (async () => {
        try {
          const a = await api('landtiles', { id: this.info.id, l, tiles: T.map(q => [q[1], q[2]]), quick: true }); if (this.dead) return; put(a.tiles, K); this.draw();
          for (let i = 0; i < T.length && !this.dead; i++) if (a.tiles[i].more) { const b = await api('landtiles', { id: this.info.id, l, tiles: [[T[i][1], T[i][2]]] }); put(b.tiles, [K[i]]); this.draw(); }
        } catch (e) { K.forEach(k => this.tiles.delete(k)); this.want = []; if (!this.dead) this.on.error?.(e); }
      })().finally(() => { this.busy--; this.wait.hidden = !this.busy; if (!this.dead && this.want.length) this.fetch(); });
    }
  }
  higher(k, t) {      // the program has not looked everywhere yet: the picture may find something higher
    const T = this.info.top; if (!t.h || T?.sure) return t; let b = T ? T.y : NONE, n = -1; t.h.forEach((y, i) => { if (y > b) { b = y; n = i; } }); if (n < 0) return t;
    const [l, x, z] = k.split(',').map(Number), s = 1 << l; this.info.top = { y: b, x: (x * N + n % N) * s + s / 2, z: (z * N + (n / N | 0)) * s + s / 2, sure: false }; this.on.top?.(this.info.top); return t;
  }
  get ready() { return !this.busy && !this.want.length && !this.soon; }
  over(g, w, h) {      // runways, places, the highest point, scale and north
    const line = (a, b, c, W, dash = []) => { g.strokeStyle = c; g.lineWidth = W; g.setLineDash(dash); g.beginPath(); g.moveTo(...a); g.lineTo(...b); g.stroke(); g.setLineDash([]); };
    const label = (t, x, y, back = tone('panel'), fore = tone('text')) => { g.font = '600 13px system-ui'; const W = g.measureText(t).width + 12; x = Math.max(4, Math.min(w - W - 4, x)); if (y < 0 || y > h) return; g.fillStyle = back; g.beginPath(); g.roundRect(x, y - 10, W, 20, 5); g.fill(); g.fillStyle = fore; g.textAlign = 'left'; g.textBaseline = 'middle'; g.fillText(t, x + 6, y + 0.5); g.textBaseline = 'alphabetic'; };
    const end = r => { const a = r.crs * Math.PI / 180, n = r.len || 300; return [r.x + n * Math.sin(a), r.z - n * Math.cos(a)]; };
    if (this.box) { const a = this.to(this.box[0], this.box[1]), b = this.to(this.box[2], this.box[3]); g.strokeStyle = tone('blue'); g.lineWidth = 2; g.setLineDash([8, 6]); g.strokeRect(a[0], a[1], b[0] - a[0], b[1] - a[1]); g.setLineDash([]); }
    for (const r of this.ways || []) {      // the way in: a cone in the colour of the lamp
      const a = r.crs * Math.PI / 180, dx = -Math.sin(a), dz = Math.cos(a), P = [[0, 0], [3000, 1], [3000, -1]].map(([d, c]) => this.to(r.x + dx * d - dz * c * 360, r.z + dz * d + dx * c * 360)); g.fillStyle = g.strokeStyle = tone(LAMP[r.light]); g.globalAlpha = 0.28; g.beginPath(); P.forEach((p, i) => i ? g.lineTo(...p) : g.moveTo(...p)); g.fill(); g.globalAlpha = 1; g.lineWidth = 1.5; g.stroke();
      for (const q of r.hills.slice(0, r.gs > 3.5 ? 2 : 0)) this.peak(g, this.to(q.x, q.z), `Y ${q.y}`, label);
    }
    const seen = [];
    for (const r of this.strips.filter(r => r.pad)) { const a = this.to(r.x, r.z), R = Math.max(6, 6 * this.scale); g.fillStyle = '#f4f7fa'; g.strokeStyle = '#14181d'; g.lineWidth = 2; g.beginPath(); g.arc(...a, R, 0, 7); g.fill(); g.stroke(); label(r.name, a[0] + R + 5, a[1]); }
    for (const r of this.strips.filter(r => !r.pad)) { const a = this.to(r.x, r.z), b = this.to(...end(r)); line(a, b, '#14181d', Math.max(7, 44 * this.scale + 3)); line(a, b, '#f4f7fa', Math.max(4, 40 * this.scale)); const p = [(a[0] + b[0]) / 2 + 10, (a[1] + b[1]) / 2], n = (r.name || '').split('/')[0]; if (n && !seen.some(q => q.n === n && Math.hypot(q.p[0] - p[0], q.p[1] - p[1]) < 60)) { seen.push({ n, p }); label(n, ...p); } }
    [...this.marks.keys()].sort((i, j) => (i === this.pick) - (j === this.pick)).forEach(i => { const s = this.marks[i], a = this.to(s.a.x, s.a.z), b = this.to(s.b.x, s.b.z), on = this.pick === i; line(a, b, '#14181d', on ? 11 : 8); line(a, b, tone(on ? 'yellow' : 'green'), on ? 7 : 5); label(String(i + 1), (a[0] + b[0]) / 2 - 10, (a[1] + b[1]) / 2, tone(on ? 'yellow' : 'green'), '#0b1016'); });
    if (this.info.top) this.peak(g, this.to(this.info.top.x, this.info.top.z), `Highest: Y ${this.info.top.y}`, label);
    const m = nice(140 / this.scale), W = m * this.scale; g.fillStyle = tone('glass'); g.beginPath(); g.roundRect(10, h - 42, W + 20, 32, 6); g.fill(); g.fillStyle = tone('text'); g.fillRect(20, h - 20, W, 3); g.font = '12px system-ui'; g.textAlign = 'center'; g.fillText(m >= 1000 ? m / 1000 + ' km' : m + ' m', 20 + W / 2, h - 25);
    g.fillStyle = tone('glass'); g.beginPath(); g.arc(w - 28, 28, 18, 0, 7); g.fill(); g.fillStyle = tone('accent'); g.beginPath(); g.moveTo(w - 28, 13); g.lineTo(w - 22, 25); g.lineTo(w - 34, 25); g.fill(); g.font = '700 13px system-ui'; g.fillText('N', w - 28, 39);
  }
  peak(g, [x, y], text, label) { g.fillStyle = tone('red'); g.strokeStyle = '#fff'; g.lineWidth = 1.5; g.beginPath(); g.moveTo(x, y - 9); g.lineTo(x + 8, y + 5); g.lineTo(x - 8, y + 5); g.closePath(); g.fill(); g.stroke(); label(text, x + 12, y); }
}

// ---------------------------------------------------------------- the page
const K = { id: null, games: null, info: null, computer: null, map: null, sites: null, length: null };      // stays when the player looks at another step
export let shown = null;
export function leave() { shown?.map?.close(); if (shown?.job) api('stop', { job: shown.job }).catch(() => {}); shown = null; }

export async function landPage(main, ctx) {      // ctx: {ask, toast, guard, foot, lamp, trouble, open, tuned, back}
  leave(); const P = shown = { map: null, job: null }, here = () => shown === P, { guard, lamp } = ctx;
  const side = el('div', { class: 'panel places', 'aria-label': 'Worlds and servers' }, el('p', { class: 'dim' }, 'Looking for worlds and servers ...')), middle = el('div', { class: 'landmiddle' }), right = el('div', { class: 'side landside' }); swap(main, el('div', { class: 'land' }, side, middle, right));
  const note = (...k) => swap(middle, el('div', { class: 'panel landnote' }, k)); note(el('p', { class: 'dim' }, 'Choose a world or a server on the left.'));
  let a; try { a = await api('lands'); } catch (e) { if (here()) ctx.trouble('I could not look for worlds', e.message, () => landPage(main, ctx)); return; } if (!here()) return; K.games = a.games;
  if (!a.games.length) { swap(side, el('p', {}, 'No land yet.')); note(el('h1', {}, 'No land is known yet'), el('p', {}, a.first), el('p', { class: 'dim' }, 'Distant Horizons is a mod that remembers the land you have seen, also on servers. After that, come back here.')); return; }
  const list = () => swap(side, a.games.flatMap(g => [el('h3', {}, g.name), g.sources.map(s => el('button', { class: s.id === K.id ? 'on' : null, 'aria-pressed': String(s.id === K.id), title: s.name, onclick: guard(() => pick(s.id)) }, el('span', {}, s.name), el('span', { class: 'dim small' }, s.kind === 'server' ? 'server' : ago(s.time))))]), el('p', { class: 'dim small gap' }, 'Something missing? Play there once with the mod Distant Horizons on, then press "Map of the land" again.'));
  const all = a.games.flatMap(g => g.sources); list();

  async function pick(id) {
    P.map?.close(); P.map = null; if (P.job) { api('stop', { job: P.job }).catch(() => {}); P.job = null; } if (id !== K.id) Object.assign(K, { id, info: null, map: null, sites: null, computer: null }); list(); swap(right); note(el('p', { class: 'dim', role: 'status' }, 'Reading the land ...'), el('progress', {})); ctx.foot();
    let i; try { i = await api('land', { id, open: ctx.open() || undefined, tuned: ctx.tuned() || undefined }); } catch (e) { if (here() && K.id === id) note(el('h2', {}, 'I cannot read this land'), el('p', {}, e.message), el('button', { onclick: guard(() => pick(id)) }, 'Try again')); return; }
    if (!here() || K.id !== id) return; K.info = i;
    if (!i.known) { note(el('h1', {}, 'Nothing is known here yet'), el('p', {}, i.first), el('p', { class: 'dim' }, 'Then come back and press the button.'), el('button', { class: 'go', onclick: guard(() => pick(id)) }, 'Look again')); return; }
    const C = i.computers.find(c => c.computer === K.computer) || i.computers.find(c => c.computer != null && c.computer === ctx.computer(i.name)) || i.computers[0]; K.computer = C?.computer ?? null; K.length ??= i.runway || 1000;
    const M = P.map = new LandMap(i, { error: e => ctx.toast(e.message), top: t => { const b = right.querySelector('.spot'); if (b) b.textContent = `Y ${t.y}`; } }); swap(middle, M.box_); M.strips = C?.runways || []; M.ways = K.map?.ways; M.marks = K.sites?.sites || [];
    if (M.strips.length) { const X = M.strips.map(r => r.x), Z = M.strips.map(r => r.z); const f = [Math.min(...X) - 4000, Math.min(...Z) - 4000, Math.max(...X) + 4000, Math.max(...Z) + 4000], k = i.box, g = [Math.max(f[0], k[0]), Math.max(f[1], k[1]), Math.min(f[2], k[2]), Math.min(f[3], k[3])]; M.fit(g[0] < g[2] && g[1] < g[3] ? g : f); } else { const m = i.middle, h = Math.min(m[2], 16000) / 2; M.fit([m[0] - h, m[1] - h, m[0] + h, m[1] + h]); }
    panel();
  }
  const go = async (kind, q, box, start) => {      // a long job with a bar; null = stopped or failed
    if (P.job) api('stop', { job: P.job }).catch(() => {}); const id = K.id, text = el('p', { class: 'dim', role: 'status' }, start), bar = el('progress', { max: 1, 'aria-label': start }), stop = el('button', { class: 'quiet', onclick: () => { api('stop', { job: P.job }).catch(() => {}); } }, 'Stop'); swap(box, text, bar, stop);
    try { P.job = (await api(kind, { id, ...q })).job; const job = P.job, r = await follow(job, e => { if (e.text) text.textContent = e.text; if (e.share != null) bar.value = e.share; }, () => !here() || K.id !== id || P.job !== job); if (!here() || K.id !== id) return null; P.job = null; if (!r) { panel(); return null; } return { ...r.result, job }; } catch (e) { if (here() && K.id === id) { P.job = null; panel(); throw e; } return null; }
  };
  async function getFile() { const r = await api('landfile', { job: K.map.job }), l = el('a', { href: r.get, download: r.name }); document.body.append(l); l.click(); l.remove(); ctx.foot({ light: 'green', text: `${r.name} (${r.kb} KB) is in your downloads folder. Park the aircraft, drag the file onto the window of its computer, then hold Ctrl+R to restart it.` }); }
  function panel() {
    const i = K.info, M = P.map, t = i.top, C = i.computers.find(c => c.computer === K.computer) || i.computers[0], give = el('div', { class: 'panel' }), find = el('div', { class: 'panel' }), n = M.strips.length, names = R => [...new Set(R.map(r => r.name.split('/')[0]))].join(', ');
    // what this land is
    const about = el('div', { class: 'panel' }, el('h1', {}, i.name), el('p', { class: 'dim' }, `${i.km2 < 10 ? i.km2 : Math.round(i.km2).toLocaleString('en')} km² known. Hatched = nobody was there yet.`), K.map && !t?.sure && K.map.top > (t?.y ?? -1e9) ? el('p', {}, `Highest ground on the map below: Y ${K.map.top}`) : t && el('p', {}, 'Highest ground: ', el('button', { class: 'spot', onclick: () => { const t = i.top; M.x = t.x; M.z = t.z; M.scale = Math.max(M.scale, 0.25); M.draw(); } }, `Y ${t.y}`), t.sure ? null : el('span', { class: 'dim small' }, ' or higher')), i.bad ? el('p', { class: 'dim small' }, `${many(i.bad, 'piece')} of the land cannot be read.`) : null);
    // 1 the map for the aircraft
    const make = guard(async () => { const v = M.view(), r = await go('landmap', { computer: K.computer, area: n ? undefined : v }, give, 'Reading the land ...'); if (!r) return; K.map = r; M.ways = r.ways; M.draw(); panel(); });
    if (!K.map) swap(give, el('h2', {}, ctx.hover?.() ? '1. Give this map to your aircraft' : '1. Give this map to the plane'), el('p', {}, ctx.hover?.() ? 'Then it flies only as high as the hills on its own way ask for, and goes round what is too high.' : 'Then it knows every hill by itself. You need not type hilltops any more.'), i.computers.length > 1 ? el('label', { class: 'field' }, 'Which computer?', el('select', { onchange: e => { K.computer = JSON.parse(e.target.value); K.sites = null; pick(i.id); } }, i.computers.map(c => el('option', { value: JSON.stringify(c.computer), selected: c === C }, c.computer == null ? 'The file you dropped here' : `${c.computer}: ${names(c.runways) || 'no runway or pad yet'}`)))) : null,
      el('p', { class: 'dim small' }, n ? `It covers 20 km around your ${M.strips[0].pad ? 'landing pads' : 'runways'} (${names(M.strips)}).` : 'It covers the land around the middle of the picture. ' + (i.kind === 'server' ? 'Better: drop the file airports.txt (a plane) or hover_cfg.txt (a helicopter and the like) from the computer in the aircraft on this page, then it covers your runways or pads.' : 'Save a runway or a pad in the aircraft first, then it covers those.')), el('button', { class: 'go', onclick: make }, 'Make the map'));
    else {
      const r = K.map, put = guard(async () => { const p = await api('landplan', { job: r.job, computer: K.computer }); if (p.way !== 'direct') { if (!here()) return; swap(how, p.why ? el('p', {}, p.why) : null, file(true)); return; } if (!await ctx.ask('Put the map on the computer?', el('p', {}, `I write one file, heights.dat, to computer ${p.computer} in the world "${p.world}". A backup is made first.${p.forget.length ? ` The old flight recording (${p.forget.join(', ')}) makes room; it stays in the backup.` : ''}`), 'Put it there')) return; await api('landgive', { plan: p.plan, yes: true }); ctx.foot({ light: 'green', text: `The map is on computer ${p.computer}. The aircraft knows the land the next time you open the world.` }); }), file = go_ => el('button', { class: go_ ? 'go' : null, onclick: guard(getFile) }, 'Get the file'), how = el('div', {}), direct = i.kind === 'world' && K.computer != null && !i.open;
      swap(how, i.kind === 'world' && i.open ? el('p', { class: 'dim small' }, 'The world is open in the game. Take the file; that works while you play.') : null, el('div', { class: 'row' }, direct ? el('button', { class: 'go', onclick: put }, 'Put it on the computer') : null, file(!direct), el('button', { class: 'quiet', onclick: make }, 'Make it again')));
      swap(give, el('h2', {}, '1. The map is ready'), el('p', {}, `${Math.max(1, Math.round(r.bytes / 1000))} KB. Highest ground in it: Y ${r.top}.`), el('p', {}, 'Good terrain line: ', el('code', {}, r.line), el('span', { class: 'dim small' }, `${ctx.hover?.() ? ' It still counts where the map knows nothing. Set it in the aircraft: TUNE > TERRAIN LINE, or here in step 4.' : ` In the aircraft: PERF > VERTICAL > Terrain line, or type terrain ${r.line}.`} Land that nobody has seen yet can be higher.`)), r.short ? el('p', { class: 'dim small' }, r.short) : null, how,
        r.ways.length ? [el('h3', { class: 'gap' }, 'Hills before your runways'), el('div', { class: 'ways1' }, r.ways.map(q => el('button', { class: 'check1', onclick: () => { const a = q.crs * Math.PI / 180; M.fit([q.x - 1500 - 1500 * Math.sin(a), q.z - 1500 + 1500 * Math.cos(a), q.x + 1500 - 1500 * Math.sin(a), q.z + 1500 + 1500 * Math.cos(a)]); } }, lamp(q.light), el('span', { class: 'grow' }, el('b', {}, 'Landing on ' + q.name), el('p', { class: 'small' }, q.text)))))] : null);
    }
    // 2 a place for a runway
    const len = el('input', { type: 'number', min: 50, max: 5000, step: 50, value: K.length, 'aria-label': 'Length of the runway in blocks', oninput: () => { K.length = Number(len.value); } }), seek = guard(async () => { const r = await go('landsites', { length: Number(len.value), area: M.view() }, find, 'Looking for flat places ...'); if (!r) return; K.sites = r; M.marks = r.sites; M.pick = null; M.box = r.area; M.draw(); panel(); });
    swap(find, el('h2', {}, '2. Find a place for a runway'), el('p', { class: 'dim small' }, 'I look in the part of the land that the picture shows' + ', at most 12 × 12 km.' + (i.runway ? ` Your aircraft needs ${i.runway} blocks.` : '')), el('div', { class: 'row' }, el('label', { class: 'row' }, 'Length', len, 'blocks'), el('button', { onclick: seek }, 'Find a place')),
      K.sites && (K.sites.sites.length ? el('div', { class: 'ways1 gap' }, K.sites.sites.map((s, k) => el('button', { class: 'check1' + (M.pick === k ? ' on' : ''), 'aria-pressed': String(M.pick === k), onclick: () => { M.pick = k; const X = [s.a.x, s.b.x], Z = [s.a.z, s.b.z]; M.fit([Math.min(...X) - 600, Math.min(...Z) - 600, Math.max(...X) + 600, Math.max(...Z) + 600]); panel(); } }, el('span', { class: 'nr green' }, k + 1), el('span', { class: 'grow' }, el('b', {}, place(s)), el('p', { class: 'small' }, `X ${s.a.x} Z ${s.a.z} to X ${s.b.x} Z ${s.b.z}, height Y ${s.elev}`),
        M.pick === k ? [el('p', { class: 'small' }, `Direction ${s.a.crs}° / ${s.b.crs}°.${s.cut ? ` Take away ${s.cut.toLocaleString('en')} blocks.` : ''}${s.fill ? ` Fill in ${s.fill.toLocaleString('en')}.` : ''}${s.trees ? ' Trees must go.' : ''}`), el('p', { class: 'small' }, `Landing from the first end: ${s.sayA[1]}`), el('p', { class: 'small' }, `From the other end: ${s.sayB[1]}`)] : null)))) : el('p', { class: 'gap' }, 'I found no place for this length here. Move the picture, or try a shorter one.')));
    swap(right, about, give, find);
  }
  const place = s => (s.move ? `${(s.move < 1000 ? s.move : Number(s.move.toPrecision(2))).toLocaleString('en')} blocks to move` : 'Flat already') + (s.water > 0.6 ? ', on water' : s.water > 0.05 ? ', partly water' : '') + ([s.sayA[0], s.sayB[0]].includes('red') ? ', one way in only' : [s.sayA[0], s.sayB[0]].every(q => q === 'green') ? ', free from both ends' : '');
  P.take = guard(async files => { const f = files.find(q => /^(airports|hover_cfg).*\.txt$/i.test(q.name)); if (!f || !K.info?.known) return ctx.toast(K.info ? 'Here I can read airports.txt (the runways of a plane) and hover_cfg.txt (the pads of a helicopter).' : 'Choose a world or a server first.'); const r = await api('landairports', { id: K.id, text: await f.text() }); ctx.toast(`${many(r.runways.length, r.runways[0]?.pad ? 'landing pad' : 'runway')} read.`, true); K.map = null; K.computer = null; await pick(K.id); });
  const first = all.find(s => s.id === K.id) || all.find(s => s.name === ctx.world()) || [...all].sort((p, q) => q.time - p.time)[0]; await guard(pick)(first.id);
}
