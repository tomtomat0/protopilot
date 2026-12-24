import { tone } from './theme.js';
// The picture of a flight: map from above, height over time, and the horizon the pilot would see. A point is [t, x, y, z, speed, pitch, bank, heading, phase].
export function step(span, most) {      // a round distance between lines: 1, 2 or 5 times a power of ten
  const raw = span / Math.max(most, 1), p = 10 ** Math.floor(Math.log10(raw || 1));
  for (const k of [1, 2, 5, 10]) if (k * p >= raw - 1e-9) return k * p;
  return 10 * p;
}
export function box(P, i) { let a = Infinity, b = -Infinity; for (const p of P) { if (p[i] < a) a = p[i]; if (p[i] > b) b = p[i]; } return [a, b]; }
export function nearest(P, t) {      // index of the last point at or before t
  let a = 0, b = P.length - 1;
  while (a < b) { const m = (a + b + 1) >> 1; if (P[m][0] <= t) a = m; else b = m - 1; }
  return a;
}
// the same scale both ways, so that a turn looks like a turn; a long straight flight is turned to lie across the picture
export function frame(P, W, H, pad = 26) {
  const [x0, x1] = box(P, 1), [z0, z1] = box(P, 3), turn = (z1 - z0) > (x1 - x0) * 1.2 && W > H;
  const w = Math.max(turn ? z1 - z0 : x1 - x0, 60), h = Math.max(turn ? x1 - x0 : z1 - z0, 60), k = Math.min((W - 2 * pad) / w, (H - 2 * pad) / h);
  const cx = (x0 + x1) / 2, cz = (z0 + z1) / 2;
  return { k, turn, at: (x, z) => turn ? [W / 2 + (z - cz) * k, H / 2 - (x - cx) * k] : [W / 2 + (x - cx) * k, H / 2 + (z - cz) * k] };
}
export function height(P, line, W, H, pad = [46, 12, 22]) {
  const t1 = Math.max(P.at(-1)?.[0] || 0, 10); let [a, b] = box(P, 2); if (line != null) { a = Math.min(a, line); b = Math.max(b, line); }
  const s = step(Math.max(b - a, 20), 4); a = Math.floor(a / s) * s; b = Math.max(Math.ceil((b + s * 0.1) / s) * s, a + s);
  return { lo: a, hi: b, s, x: t => pad[0] + (W - pad[0] - 12) * t / t1, y: v => H - pad[2] - (H - pad[1] - pad[2]) * (v - a) / (b - a) };
}
export const PHASE = { TAXI: 'Taxi', TO: 'Takeoff', TAKEOFF: 'Takeoff', ROLL: 'Takeoff', CLB: 'Climb', CLIMB: 'Climb', CRZ: 'Cruise', CRUISE: 'Cruise', DES: 'Descent', DESCENT: 'Descent', APP: 'Approach', APPROACH: 'Approach', FLARE: 'Flare', ROLLOUT: 'Rollout', LAND: 'Landing', PARKED: 'Parked', HOVER: 'Hover', TUNE: 'Test movements', DESCEND: 'Descent', SETTLE: 'Touching down', EMERG: 'Emergency', AIR: 'In the air' };
export const phase = p => PHASE[String(p || '').toUpperCase()] || String(p || '').toLowerCase();

function canvas(c) {
  const k = Math.min(globalThis.devicePixelRatio || 1, 2), W = c.clientWidth, H = c.clientHeight;
  if (c.width !== Math.round(W * k) || c.height !== Math.round(H * k)) { c.width = Math.round(W * k); c.height = Math.round(H * k); }
  const g = c.getContext('2d'); g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, W, H); g.font = '12px ui-monospace, "DejaVu Sans Mono", monospace'; return [g, W, H];
}
function line(g, L, col, w = 1) { g.strokeStyle = col; g.lineWidth = w; g.beginPath(); L.forEach(([x, y], i) => i ? g.lineTo(x, y) : g.moveTo(x, y)); g.stroke(); }

export function drawMap(c, P, i) {
  const [g, W, H] = canvas(c); if (P.length < 2 || !W) return;
  const f = frame(P, W, H), s = step(W / f.k, 6) * f.k;
  for (let x = W / 2 % s; x < W; x += s) line(g, [[x, 0], [x, H]], tone('rule')); for (let y = H / 2 % s; y < H; y += s) line(g, [[0, y], [W, y]], tone('rule'));
  const every = Math.max(1, Math.floor(P.length / 1500)), L = P.filter((_, k) => k % every === 0 || k === P.length - 1).map(p => f.at(p[1], p[3]));
  line(g, L, tone('track'), 2); const done = P.slice(0, i + 1).filter((_, k) => k % every === 0).map(p => f.at(p[1], p[3])); if (done.length > 1) line(g, done, tone('plot'), 2.5);
  const [ax, ay] = f.at(P[0][1], P[0][3]); g.fillStyle = tone('green'); g.beginPath(); g.arc(ax, ay, 4, 0, 7); g.fill(); g.fillText('start', ax + 7, ay - 6);
  const p = P[i], [x, y] = f.at(p[1], p[3]), r = p[7] * Math.PI / 180, dir = f.turn ? [-Math.cos(r), -Math.sin(r)] : [Math.sin(r), -Math.cos(r)];      // heading 0 = north = -z, 90 = east = +x
  g.save(); g.translate(x, y); g.rotate(Math.atan2(dir[1], dir[0])); g.fillStyle = tone('accent'); g.beginPath(); g.moveTo(11, 0); g.lineTo(-7, 7); g.lineTo(-3, 0); g.lineTo(-7, -7); g.fill(); g.restore();
  g.fillStyle = tone('dim'); g.fillText(`${Math.round(s / f.k)} blocks`, 10, H - 10); line(g, [[10, H - 26], [10 + s, H - 26]], tone('dim'), 2); g.fillText('from above', W - 82, 16);
}
export function drawHeight(c, P, i, terrain) {
  const [g, W, H] = canvas(c); if (P.length < 2 || !W) return;
  const f = height(P, terrain, W, H);
  for (let v = f.lo; v <= f.hi + 1e-6; v += f.s) { line(g, [[46, f.y(v)], [W - 12, f.y(v)]], tone('rule')); g.fillStyle = tone('dim'); g.textAlign = 'right'; g.fillText(Math.round(v), 40, f.y(v) + 4); } g.textAlign = 'left';
  if (terrain != null) { g.globalAlpha = 0.1; g.fillStyle = tone('amber'); g.fillRect(46, f.y(terrain), W - 58, H - 22 - f.y(terrain)); g.globalAlpha = 1; g.setLineDash([7, 5]); line(g, [[46, f.y(terrain)], [W - 12, f.y(terrain)]], tone('amber'), 1.5); g.setLineDash([]); g.fillStyle = tone('amber'); g.fillText(`terrain line ${terrain}`, 54, f.y(terrain) - 5); }
  let last = null, lx = -99; for (const p of P) { const n = phase(p[8]); if (n !== last) { const x = f.x(p[0]); last = n; if (x > lx && x + g.measureText(n).width < W - 6) { g.fillStyle = tone('dim'); g.fillText(n, x + 2, H - 6); line(g, [[x, H - 22], [x, H - 16]], tone('dim')); lx = x + g.measureText(n).width + 14; } } }
  const every = Math.max(1, Math.floor(P.length / 1500)); line(g, P.filter((_, k) => k % every === 0).map(p => [f.x(p[0]), f.y(p[2])]), tone('track'), 2); const d = P.slice(0, i + 1).filter((_, k) => k % every === 0); if (d.length > 1) line(g, d.map(p => [f.x(p[0]), f.y(p[2])]), tone('plot'), 2.5);
  g.fillStyle = tone('accent'); g.beginPath(); g.arc(f.x(P[i][0]), f.y(P[i][2]), 5, 0, 7); g.fill();
}
export function drawHorizon(c, p, unit = 'm/s') {
  const [g, W, H] = canvas(c); if (!p || !W) return;
  const R = Math.min(W / 2 - 10, (H - 66) / 2), x = W / 2, y = R + 10, k = R / 28; g.save(); g.beginPath(); g.arc(x, y, R, 0, 7); g.clip(); g.translate(x, y); g.rotate(-p[6] * Math.PI / 180); const o = Math.max(-R * 0.86, Math.min(R * 0.86, p[5] * k));
  g.fillStyle = '#2f7fd1'; g.fillRect(-300, -300, 600, 300 + o); g.fillStyle = '#8a5a2b'; g.fillRect(-300, o, 600, 300); line(g, [[-300, o], [300, o]], '#fff', 2);
  for (let a = -30; a <= 30; a += 10) if (a) { const w = a % 20 ? 14 : 24, q = o - a * k; line(g, [[-w, q], [w, q]], '#ffffffaa', 1.3); } g.restore();
  line(g, [[x - 42, y], [x - 16, y], [x - 9, y + 8]], '#ffd23f', 4); line(g, [[x + 42, y], [x + 16, y], [x + 9, y + 8]], '#ffd23f', 4); g.strokeStyle = tone('line'); g.lineWidth = 3; g.beginPath(); g.arc(x, y, R, 0, 7); g.stroke();
  g.fillStyle = tone('text'); g.textAlign = 'center'; g.fillText(`${Math.round(p[4])} ${unit}   Y ${Math.round(p[2])}`, x, H - 26); g.fillStyle = tone('dim'); g.fillText(`${phase(p[8])}  bank ${Math.round(Math.abs(p[6]))}°`, x, H - 9); g.textAlign = 'left';
}
