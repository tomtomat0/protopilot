// The replay of one flight: the 3D picture, the instruments, the curves and the bar, all at the same moment.
import { el, icon, swap } from './lib.js';
import { Flight, clock, phaseName } from './flight.js';
import { World } from './world.js';
import { Bar, Curves, CURVES, instruments } from './panel.js';
import { colours, onTheme } from './theme.js';
import { drawMap } from './track.js';

const RATES = [0.5, 1, 2, 5, 10, 30], CAMS = [['chase', 'Behind it', 'Fly along behind the aircraft. Drag to look around.'], ['tower', 'Tower', 'Stand beside the runway and watch.'], ['free', 'Free', 'Drag to turn, right button or Shift to move, wheel to come closer.'], ['all', 'Whole flight', 'The whole flight from above.']], PAINT = [['speed', 'Speed'], ['height', 'Height'], ['phase', 'Part of the flight']];

export class Replay {
  // data: what the server sends for one flight; report: its debriefing; opts: {blocks: the real aircraft}
  constructor(data, report, opts = {}) {
    this.f = new Flight(data); this.r = report; this.opts = opts; this.u = 0; this.rate = data.kind === 'hover' ? 5 : 1; this.playing = false; this.last = 0; const f = this.f;
    this.canvas = el('canvas', { class: 'w3', role: 'img', 'aria-label': 'The flight in 3D', tabindex: 0 }); this.stage = el('div', { class: 'scene' }, this.canvas);
    this.build(); this.marks = []; this.keys = e => this.key(e); document.addEventListener('keydown', this.keys); this.off = onTheme(() => { this.world?.colour(this.world.paintBy); this.curves.stale = true; this.legend(); this.redraw(); });
    this.watch = new ResizeObserver(() => this.redraw()); this.watch.observe(this.middle);
    try { this.world = new World(this.canvas, f, report, colours, opts); this.world.on = () => this.cams(); this.world.after = () => this.labels(); }
    catch (e) { console.warn(e.message); this.flat = true; this.canvas.replaceWith(this.canvas = el('canvas', { class: 'w3', role: 'img', 'aria-label': 'The flight from above' })); this.views.hidden = this.looks.hidden = true; const every = Math.max(1, Math.floor(f.n / 1500)), d = f.d; this.P = []; for (let i = 0; i < f.n; i += every) this.P.push([d.u[i], d.x[i], d.y[i], d.z[i], d.v[i], 0, 0, d.hdg[i], f.span(i)?.phase]); }
    this.legend(); const go = report.events?.find(e => e.name === 'Takeoff'); this.seek(go ? Math.max(0, go.u - 3) : 0);
  }
  build() {
    const f = this.f, button = (text, title, onclick, more = {}) => el('button', { title, onclick, ...more }, text);
    this.views = el('div', { class: 'pick', role: 'group', 'aria-label': 'Camera' }, CAMS.map(([k, n, t], i) => button(n, `${t} (key ${i + 1})`, () => this.camera(k), { 'data-cam': k }))); this.key3 = el('div', { class: 'legend' });
    this.looks = el('div', { class: 'pick', role: 'group', 'aria-label': 'Colour of the path' }, PAINT.map(([k, n]) => button(n, 'Colour the path by: ' + n.toLowerCase(), () => { this.world.colour(k); this.legend(); }, { 'data-paint': k })));
    this.own = this.opts.blocks ? button('My aircraft', 'Show the real aircraft, block by block', () => { this.world.own = !this.world.own; this.cams(); this.world.redraw(); }) : null;
    this.big = button(icon('M3 8V3h5M12 3h5v5M17 12v5h-5M8 17H3v-5'), 'Fill the screen', () => document.fullscreenElement ? document.exitFullscreen() : this.stage.requestFullscreen?.(), { 'aria-label': 'Fill the screen' });
    this.hud = el('div', { class: 'hud' }); this.tags = el('div', { class: 'tags', 'aria-hidden': 'true' }); this.stage.append(this.tags, el('div', { class: 'topleft' }, this.views), el('div', { class: 'topright' }, this.own, this.big), el('div', { class: 'lowleft' }, this.looks, this.key3), this.hud);
    this.play = button('▶', 'Play or pause (space)', () => this.toggle(), { class: 'go play', 'aria-label': 'Play or pause' }); this.time = el('span', { class: 'time' }); const tip = el('div', { class: 'bartip', hidden: true }); this.rates = el('select', { 'aria-label': 'Speed of the replay', title: 'Speed of the replay (keys , and .)', onchange: () => { this.rate = Number(this.rates.value); } }, RATES.map(r => el('option', { value: r }, `${r === 0.5 ? '½' : r}×`))); this.rates.value = this.rate;
    const b = el('canvas', { class: 'bar', role: 'slider', tabindex: 0, 'aria-label': 'Moment of the flight', 'aria-valuemin': 0, 'aria-valuemax': Math.round(f.end) }); this.barBox = el('div', { class: 'barbox' }, b, tip); this.bar = new Bar(b, tip, f, this.r, colours, { seek: u => this.seek(u) });
    this.jump = el('select', { 'aria-label': 'Go to a moment', title: 'Go to a moment', onchange: () => { const e = this.r.events[this.jump.value]; if (e) this.show(e.u); this.jump.value = ''; } }, el('option', { value: '' }, 'Go to ...'), (this.r.events || []).map((e, i) => el('option', { value: i }, `${clock(e.u)}  ${e.name}`)));
    this.transport = el('div', { class: 'transport' }, this.play, this.rates, this.barBox, this.time, this.r.events?.length ? this.jump : null);
    const c = el('canvas', { class: 'curves', role: 'img', 'aria-label': 'Curves of the flight' }); this.curves = new Curves(c, f, this.r, { seek: u => this.seek(u), redraw: () => this.redraw() }); const S = f.spans, down = [...S].reverse().find(s => s.phase === 'APPROACH' || s.phase === 'FLARE'), first = down && S.filter(s => s.u0 <= down.u0 && s.phase === 'APPROACH').at(-1) || down, up = S.find(s => s.phase === 'TAKEOFF');
    const zoom = (t, a, b) => button(t, 'Show only this part in the curves', () => this.curves.zoom(a, b)); this.more = Object.keys(CURVES).filter(k => Curves.able(f, k)); this.chips = this.more.map(k => button(CURVES[k].name, 'Show or hide this curve', () => { const L = this.curves.show, on = L.includes(k); if (on && L.length < 2) return; this.curves.choose(on ? L.filter(q => q !== k) : this.more.filter(q => q === k || L.includes(q))); this.chosen(); }, { 'data-curve': k }));
    this.curves.show = this.curves.show.filter(k => this.more.includes(k)); this.curveBox = el('div', { class: 'curvebox' }, el('div', { class: 'chips' }, this.chips, el('span', { class: 'grow' }), up || down ? [zoom('Whole flight', 0, f.end), up ? zoom('Takeoff', up.u0, Math.min(up.u1 + 25, f.end)) : null, down ? zoom('Landing', Math.max((first || down).u0, f.end - 150), f.end) : null] : null), c); c.style.height = this.curves.height() + 'px'; this.chosen();
    this.panel = el('canvas', { class: 'panel1', role: 'img', 'aria-label': 'Instruments' }); this.words = el('p', { class: 'now', 'aria-live': 'off' }); this.said = f.sparse ? el('ol', { class: 'said' }, (f.d.say || []).map(([u, t]) => el('li', {}, el('button', { onclick: () => this.show(u) }, el('b', {}, clock(u)), ' ', t)))) : null;
    this.middle = el('div', { class: 'replay' }, this.stage, this.transport, this.curveBox); this.side = el('div', { class: 'cockpit' }, f.sparse ? null : this.panel, this.words, this.said);
  }
  chosen() { for (const b of this.chips) { const on = this.curves.show.includes(b.dataset.curve); b.classList.toggle('on', on); b.setAttribute('aria-pressed', on); } }
  legend() {
    const L = this.world?.legend; for (const b of this.looks.children) { const on = b.dataset.paint === this.world?.paintBy; b.classList.toggle('on', on); b.setAttribute('aria-pressed', on); } if (!L) return swap(this.key3, null); this.cams();
    if (L.phases) return swap(this.key3, L.phases.map(p => { const i = el('i'); i.style.background = p.colour; return el('span', {}, i, p.name); })); const s = el('i', { class: 'scale' }); s.style.background = `linear-gradient(90deg, ${colours().ramp.join(', ')})`; swap(this.key3, el('span', {}, L.lo), s, el('span', {}, `${L.hi} ${L.unit}`));
  }
  cams() { const W = this.world; if (!W) return; for (const b of this.views.children) { const on = b.dataset.cam === (W.whole ? 'all' : W.mode); b.classList.toggle('on', on); b.setAttribute('aria-pressed', on); } if (this.own) { this.own.classList.toggle('on', W.own && !!W.blocks); this.own.setAttribute('aria-pressed', W.own); } }
  camera(k) { if (!this.world) return; this.world.set(k); this.cams(); }
  toggle(on = !this.playing) { this.playing = on; if (on && this.u >= this.f.end - 0.05) this.u = 0; this.play.textContent = on ? '❚❚' : '▶'; this.last = 0; this.redraw(); }
  seek(u) { this.u = Math.max(0, Math.min(this.f.end, u)); if (this.world) this.world.smooth = null; this.redraw(); }
  // a moment that the debriefing talks about: a little before it, and the curves around it
  show(u) { this.toggle(false); this.seek(u); const c = this.curves; if (u < c.from || u > c.to) c.zoom(0, this.f.end); this.stage.classList.remove('flash'); void this.stage.offsetWidth; this.stage.classList.add('flash'); }
  key(e) {
    if (!this.middle.isConnected || e.altKey || e.ctrlKey || e.metaKey || /^(INPUT|SELECT|TEXTAREA)$/.test(e.target.tagName) || document.querySelector('dialog[open]')) return; const b = e.target.tagName === 'BUTTON' || e.target.tagName === 'SUMMARY', d = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
    if (e.key === ' ' && !b) this.toggle(); else if (d) this.seek(this.u + d * (e.shiftKey ? 30 : 5)); else if (e.key === 'Home') this.seek(0); else if (e.key === 'End') this.seek(this.f.end); else if (e.key >= '1' && e.key <= '4') this.camera(CAMS[e.key - 1][0]); else if (e.key === ',' || e.key === '.') { this.rate = RATES[Math.max(0, Math.min(RATES.length - 1, RATES.indexOf(this.rate) + (e.key === '.' ? 1 : -1)))]; this.rates.value = this.rate; } else return; e.preventDefault();
  }
  redraw() { if (!this.asked) { this.asked = true; requestAnimationFrame(t => { this.asked = false; this.frame(t); }); } }
  frame(t) {
    if (this.closed || !this.middle.isConnected && this.seen) return; this.seen = this.middle.isConnected; const dt = this.playing && this.last ? Math.min((t - this.last) / 1000, 0.1) : 0;
    if (this.playing) { if (this.last) { this.pace = 0.92 * (this.pace || 16) + 0.08 * (t - this.last); this.count = (this.count || 0) + 1; if (this.world && this.count > 45 && this.pace > 30 && (this.world.scale || 1) > 0.5) { this.world.scale = (this.world.scale || 1) * 0.75; this.count = 0; } } this.last = t; this.u += dt * this.rate; if (this.u >= this.f.end) { this.u = this.f.end; this.playing = false; this.play.textContent = '▶'; } }
    const s = this.f.at(this.u); if (this.world) { this.world.busy = true; try { this.world.draw(this.u, dt); } finally { this.world.busy = false; } } else if (this.P.length > 1) { let i = 0; while (i + 1 < this.P.length && this.P[i + 1][0] <= this.u) i++; drawMap(this.canvas, this.P, i); }
    if (!this.f.sparse) instruments(this.panel, s, this.f); this.bar.draw(this.u); this.curves.draw(this.u); this.bar.c.setAttribute('aria-valuenow', Math.round(this.u)); this.bar.c.setAttribute('aria-valuetext', `${clock(this.u)}, ${phaseName(s.phase)}`); this.time.textContent = `${clock(this.u)} / ${clock(this.f.end)}`; this.text(s); this.drawn = (this.drawn || 0) + 1; if (this.playing) this.redraw();
  }
  text(s) {
    const n = v => Math.round(v), side = v => Math.abs(v) < 0.5 ? 'on the centreline' : `${Math.abs(v) < 9.5 ? Math.abs(v).toFixed(1) : n(Math.abs(v))} m ${v > 0 ? 'right' : 'left'} of the centreline`, L = []; if (s.phase === 'APPROACH' && s.lat === 'LOC' && s.xtk != null || s.phase === 'FLARE' && s.xtk != null) L.push(side(s.xtk)); if (s.phase === 'APPROACH' && s.vert === 'GS' && s.hT != null) { const d = s.y - s.hT; L.push(Math.abs(d) < 0.8 ? 'on the glideslope' : `${n(Math.abs(d)) || 1} m ${d > 0 ? 'above' : 'below'} the glideslope`); }
    if (s.ra != null && s.ra < 250 && s.phase !== 'PARKED') L.push(s.ra < 0.5 ? 'wheels on the ground' : `${s.ra < 10 ? s.ra.toFixed(1) : n(s.ra)} m above the ground`); if (this.f.sparse) L.unshift(phaseName(s.phase), `height ${n(s.Y)}`); const t = L.join(', '); if (t !== this.was) { this.was = t; this.words.textContent = t ? t[0].toUpperCase() + t.slice(1) : '\u00a0'; } const h = `${n(s.v)} m/s   Y ${n(s.Y)}`; if (h !== this.wasH) { this.wasH = h; this.hud.textContent = h; }
  }
  labels() {
    const W = this.world, E = (this.r.events || []).filter(e => e.kind !== 'mark' || ['Off the ground', 'Takeoff', 'Top of descent', 'Go-around'].includes(e.name)); if (!this.marks.length) { this.marks = E.map(e => { const s = this.f.at(e.u), m = el('span', { class: 'at-' + e.kind }, e.name); return { e, p: [s.x, s.y, s.z], m }; }).reverse(); this.tags.append(...this.marks.map(q => q.m)); }
    // never on top of each other or of the aircraft; beside the runway only those of the moment
    const s = W.state, me = s && W.onScreen([s.x, s.y, s.z]), used = me && W.mode !== 'free' ? [[me[0], me[1] - 34, 0]] : []; for (const q of this.marks) { const a = W.onScreen(q.p), ok = a && !used.some(b => Math.abs(b[0] - a[0]) < 96 && Math.abs(b[1] - a[1]) < (b[2] ? 24 : 52)) && a[1] > 40 && (W.mode === 'free' || Math.abs(q.e.u - this.u) < 60); if (ok) { used.push(a); q.m.style.transform = `translate(${a[0].toFixed(1)}px, ${a[1].toFixed(1)}px) translate(-50%, -190%)`; } if (q.on !== ok) { q.on = ok; q.m.style.visibility = ok ? 'visible' : 'hidden'; } }
  }
  close() { this.closed = true; this.playing = false; document.removeEventListener('keydown', this.keys); this.off(); this.watch.disconnect(); this.world?.close(); }
}
