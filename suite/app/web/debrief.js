// The debriefing of a flight, the list of flights and how they get better. Also used by the page that one can save and share.
import { el } from './lib.js';
import { clock, ticks } from './flight.js';
import { sheet } from './panel.js';
import { onTheme, tone } from './theme.js';

const LIGHT = { green: ['✓', 'Good'], yellow: ['!', 'Look at this'], red: ['✕', 'Not good'], gray: ['•', ''] };
export const sign = l => el('span', { class: 'sign ' + (l || 'gray'), role: 'img', 'aria-label': LIGHT[l]?.[1] || '' }, LIGHT[l]?.[0] || '•');
export const mark = (g, small) => el('span', { class: 'mark ' + (small ? 'small ' : '') + (g ? 'g' + g.letter : 'none'), title: g ? `${g.word}: ${g.points} of 100` : 'No grade' }, g ? g.letter : '–');
export const lasted = s => s >= 3600 ? `${Math.floor(s / 3600)} h ${Math.floor(s % 3600 / 60)} min` : s >= 60 ? `${Math.floor(s / 60)} min ${Math.floor(s % 60)} s` : `${Math.round(s)} s`;
const far = m => m >= 1000 ? `${(m / 1000).toFixed(1)} km` : `${Math.round(m)} m`;

export function facts(r) { return [r.when, lasted(r.seconds), far(r.distance)].filter(Boolean).join('  ·  '); }
// jump(u): show this moment; change(c): "Change it and tune again", if the program can do that here
export function debriefing(r, jump, change) {
  const go = u => u == null || !jump ? null : el('button', { class: 'jump', title: 'Show this moment', 'aria-label': `Show this moment, ${clock(u)}`, onclick: () => jump(u) }, clock(u));
  return el('div', { class: 'debrief' },
    el('div', { class: 'total' }, mark(r.grade), el('div', {}, r.grade ? el('b', {}, r.grade.word, el('span', { class: 'dim' }, `  ${r.grade.points} of 100`)) : null, el('p', {}, r.say))), (r.notes || []).map(n => el('p', { class: 'dim small' }, n)),
    r.change.length ? el('section', {}, el('h3', {}, 'What to change'), el('ol', { class: 'change' }, r.change.map(c => el('li', {}, el('div', { class: 'say1' }, el('span', { class: 'grow' }, c.text), go(c.u)), c.where ? el('div', { class: 'where' }, c.where) : null, c.change && change ? el('button', { class: 'tiny', onclick: () => change(c.change) }, 'Change it and tune again') : null)))) : null,
    r.good.length ? el('section', {}, el('h3', {}, 'What was good'), r.good.map(t => el('div', { class: 'say1' }, sign('green'), el('span', { class: 'grow' }, t)))) : null,
    r.sections.map(s => el('section', { class: 'part' }, el('h3', {}, mark(s.grade, true), el('span', { class: 'grow' }, s.title), go(s.u)), s.lines.map(l => el('div', { class: 'say1' }, sign(l.light), el('span', { class: 'grow' }, l.text), l.u != null && Math.abs(l.u - (s.u ?? -9)) > 0.5 ? go(l.u) : null)),
      s.numbers.length ? el('table', { class: 'values' }, el('tbody', {}, s.numbers.map(n => el('tr', {}, el('td', {}, n.name), el('td', { class: 'v ' + (n.light === 'red' || n.light === 'yellow' ? n.light : '') }, n.light === 'red' || n.light === 'yellow' ? sign(n.light) : null, n.value))))) : null)));
}

export function flightList(L, choose, most = 12) {
  const known = L.some(r => !r.new);      // (when all are new, nobody needs to be told)
  const row = r => el('button', { class: 'flight', onclick: () => choose(r) }, mark(r.grade), el('span', { class: 'who' }, el('b', {}, r.name), el('span', { class: 'dim small' }, facts(r))), el('span', { class: 'what' }, r.new && known ? el('span', { class: 'tag' }, 'new') : null, ' ', r.say), el('span', { class: 'arrow', 'aria-hidden': 'true' }, '›'));
  const box = el('div', { class: 'flights' }, L.slice(0, most).map(row)); if (L.length > most) { const b = el('button', { class: 'quiet', onclick: () => b.replaceWith(...L.slice(most).map(row)) }, `Show ${L.length - most} more`); box.append(b); } return box;
}

// small pictures, one for each measure: a dot for every flight, the newest at the right
export function trends(T, open) {
  const S = T.series.filter(s => s.values.length >= 2); if (!S.length) return null;
  const card = s => {
    const c = el('canvas', { role: 'img', 'aria-label': `${s.name}, flight after flight: ${s.values.map(v => v.v.toFixed(s.digits)).join(', ')} ${s.unit}` }), out = el('b', {}), when = el('span', { class: 'dim small' }), show = v => v.toFixed(s.digits) + (s.unit ? ' ' + s.unit : ''), rest = () => { out.textContent = show(s.values.at(-1).v); when.textContent = s.source === 'logbook' ? 'last landing' : 'last flight'; }; let over = -1; rest();
    const at = e => { const r = c.getBoundingClientRect(), n = s.values.length; return Math.max(0, Math.min(n - 1, Math.round((e.clientX - r.left - 34) / Math.max(r.width - 44, 1) * (n - 1)))); };
    const draw = () => {
      const [g, W, H] = sheet(c); if (!W) return; g.clearRect(0, 0, W, H); const V = s.values.map(v => v.v); let a = Math.min(0, ...V), b = Math.max(...V, s.enough || 0); if (s.up) { a = Math.max(0, Math.min(...V) - 10); b = 100; } if (b - a < 1) b = a + 1; b += (b - a) * (s.up ? 0.04 : 0.1); const x = i => 34 + (W - 44) * (V.length < 2 ? 0.5 : i / (V.length - 1)), y = v => H - 8 - (H - 16) * (v - a) / (b - a);
      g.font = '11px system-ui, "Segoe UI", sans-serif'; g.textAlign = 'right'; g.lineWidth = 1; for (const v of ticks(a, b, 3)) { g.strokeStyle = tone('rule'); g.beginPath(); g.moveTo(34, y(v)); g.lineTo(W - 6, y(v)); g.stroke(); g.fillStyle = tone('dim'); g.fillText(Number.isInteger(v) ? v : v.toFixed(1), 28, y(v) + 4); }
      if (s.enough != null) { g.setLineDash([5, 4]); g.strokeStyle = tone('plotdim'); g.beginPath(); g.moveTo(34, y(s.enough)); g.lineTo(W - 6, y(s.enough)); g.stroke(); g.setLineDash([]); } g.strokeStyle = tone('plot'); g.lineWidth = 2; g.lineJoin = 'round'; g.beginPath(); V.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v))); g.stroke();
      const dots = V.length <= 16; V.forEach((v, i) => { if (!dots && i !== V.length - 1 && i !== over) return; g.fillStyle = tone('panel'); g.beginPath(); g.arc(x(i), y(v), i === over ? 7 : 5.5, 0, 7); g.fill(); g.fillStyle = tone('plot'); g.beginPath(); g.arc(x(i), y(v), i === over ? 5 : 3.5, 0, 7); g.fill(); });
    };
    c.addEventListener('pointermove', e => { over = at(e); const n = s.values.length - 1 - over; out.textContent = show(s.values[over].v); when.textContent = n ? `${n} ${s.source === 'logbook' ? n > 1 ? 'landings' : 'landing' : n > 1 ? 'flights' : 'flight'} ago` : s.source === 'logbook' ? 'last landing' : 'last flight'; draw(); }); c.addEventListener('pointerleave', () => { over = -1; rest(); draw(); }); c.addEventListener('click', e => { const v = s.values[at(e)]; if (v.id && open) open(v.id); });
    new ResizeObserver(draw).observe(c); const off = onTheme(() => c.isConnected ? draw() : off()); return el('div', { class: 'trend' }, el('div', { class: 'head' }, el('span', {}, s.name), s.way ? el('span', { class: 'way ' + s.way }, { better: '▲ better', worse: '▼ worse', same: '● the same' }[s.way]) : null), el('div', {}, out, ' ', when), c);
  };
  return el('div', {}, T.say.map(t => el('div', { class: 'say1' }, sign(t.light), el('span', {}, t.text))), el('div', { class: 'trends' }, S.map(card)), el('p', { class: 'dim small' }, 'From flight to flight, the newest at the right. Better than the dashed line is good enough.'));
}
