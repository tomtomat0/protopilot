// Small helpers of the page. Nothing here comes from the network.
export function el(tag, attrs = {}, ...inside) {      // el('p', {class: 'dim', onclick: f}, 'text', other)
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v); else if (k === 'value' || k === 'checked' || k === 'disabled') e[k] = v; else e.setAttribute(k, v === true ? '' : v);
  }
  e.append(...inside.flat(3).filter(v => v != null && v !== false).map(v => v instanceof Node ? v : document.createTextNode(String(v))));
  return e;
}
// like replaceChildren and append, but empty things (null, false, '') stay out
export const swap = (n, ...k) => n.replaceChildren(...k.flat(3).filter(v => v != null && v !== false && v !== ''));
export const more = (n, ...k) => n.append(...k.flat(3).filter(v => v != null && v !== false && v !== ''));
export function icon(d, title) {      // a small line drawing in the colour of the text
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); for (const [k, v] of [['viewBox', '0 0 20 20'], ['width', 18], ['height', 18], ['fill', 'none'], ['stroke', 'currentColor'], ['stroke-width', 2], ['aria-hidden', 'true']]) s.setAttribute(k, v); p.setAttribute('d', d); s.append(p); return s;
}
export const $ = q => document.querySelector(q);
export async function api(name, q = {}) {
  let r; try { r = await fetch('api/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(q) }); } catch { globalThis.dispatchEvent?.(new Event('gone')); throw new Error('Protopilot is not running any more. Start it again.'); }
  const a = await r.json(); if (!r.ok) throw new Error(a.error || 'That did not work.'); return a;
}
// follows a long job; every event goes to on(event). stopped() true: nobody waits for it any more
export async function follow(job, on = () => {}, stopped = () => false) {
  for (let n = 0; ;) {
    const a = await api('job', { job, after: n }); if (stopped()) return null;
    for (const e of a.events) on(e); n += a.events.length;
    if (a.state === 'done') return a;
    if (a.state !== 'running') { if (a.state === 'stopped') return null; throw new Error(a.error?.text || a.error || 'That did not work.'); }
  }
}
export function matches(s, words) {      // every word of the search must be in the name or the kind
  const t = `${s.name || ''} ${s.id || ''} ${s.kindName || ''} ${s.hint || ''}`.toLowerCase().replace(/_/g, ' '); return words.toLowerCase().split(/\s+/).every(w => t.includes(w));
}
const ID = /^[0-9a-f]{8}-[0-9a-f]{4}-/i;      // the game gives an aircraft no name, only a long number
export const title = s => ID.test(s.name || s.id) ? `${s.kindName && !/^Not /.test(s.kindName) ? s.kindName : 'Aircraft'} ${String(s.name || s.id).slice(0, 4)}` : String(s.name || s.id || 'Aircraft').replace(/\.nbt$/i, '').replace(/_/g, ' ');
export const many = (n, one, more = one + 's') => `${n} ${n === 1 ? one : more}`;
export function ago(t, now = Date.now() / 1000) {
  const d = now - t; if (!t) return ''; if (d < 3600) return 'just now'; if (d < 86400) return many(Math.floor(d / 3600), 'hour') + ' ago'; return many(Math.floor(d / 86400), 'day') + ' ago';
}
// how long it still takes, in the words of a person. T: {left: seconds or null, at: when that was said (ms), of, slow}
export function waiting(T, now) {
  if (T.left == null) return T.of ? 'Working out how long it takes ...' : ''; const s = T.left - (now - T.at) / 1000, n = Math.round(s / 60 * 2) / 2;
  if (s < 8) return 'nearly done'; if (s < 55) return `about ${Math.ceil(s / 10) * 10} seconds left`; return n <= 1 ? 'about 1 minute left' : `about ${n % 1 && n < 3 ? Math.floor(n) + '½' : Math.round(n)} minutes left`;
}
// the short word at the right of a check. Not when it only says "ok", or a number that stands in the text already
export function telling(c) { const v = c.value == null ? '' : String(c.value), n = v.match(/\d+(\.\d+)?/)?.[0]; return !v || v === 'ok' && c.light === 'green' || v === 'none' || n && (c.text + ' ').includes(n) ? '' : v; }
// one correction more or less, without leaving empty things behind. value null takes it away
export function correct(fix, part, what, value) {
  const f = structuredClone(fix || {});
  if (!part) { if (value == null) delete f[what]; else f[what] = value; return f; }
  const P = f.parts ||= {}, k = part.join(','), p = P[k] ||= {}; if (value == null || value === false) delete p[what]; else p[what] = value;
  if (!Object.keys(p).length) delete P[k]; if (!Object.keys(P).length) delete f.parts; return f;
}
export const KINDS = { plane: 'Plane', heli: 'Helicopter', multi: 'Multicopter', vtol: 'VTOL', airship: 'Airship', unknown: 'Not recognised' };
