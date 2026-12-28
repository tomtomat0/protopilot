import { el, $, swap, more, api, follow, matches, title, many, ago, correct, waiting, telling, KINDS } from './lib.js';
import { View, Solid } from './gl.js';
import { grid, key, rgb } from './mesh.js';
import { draw } from './iso.js';
import { drawMap, drawHeight, drawHorizon, nearest } from './track.js';
import { stepPictures } from './pictures.js';
import { Replay } from './replay.js';
import { debriefing, facts, flightList, trends } from './debrief.js';
import { light, setTheme } from './theme.js';
import { landPage, leave, shown } from './land.js';

const STEPS = ['Choose', 'Look', 'Will it fly?', 'Test flights', 'Install', 'After flying'];
const S = { step: 0, places: null, list: null, open: null, view: null, fix: {}, flown: null, settings: { style: 0, cruise: null, line: null, runway: null }, layers: {}, part: null, tune: null, after: null };
const main = $('#main'), HEAD = { green: 'Good', yellow: 'Look at this', red: 'Must change', gray: 'For your information' };
let toastTimer;
function toast(text, good) { const t = $('#toast'); t.textContent = text; t.className = 'show' + (good ? ' good' : ''); clearTimeout(toastTimer); toastTimer = setTimeout(() => t.className = '', good ? 4000 : 9000); }
const guard = f => async (...a) => { try { return await f(...a); } catch (e) { toast(e.message); console.error(e); } };
const lamp = light => el('span', { class: 'lamp ' + light, role: 'img', 'aria-label': HEAD[light] || '' });
function ask(head, inside, yes) {
  const d = $('#ask'); $('#askTitle').textContent = head; $('#askText').replaceChildren(...[inside].flat()); $('#askYes').textContent = yes;
  return new Promise(ok => { const end = v => { $('#askYes').onclick = $('#askNo').onclick = d.oncancel = null; if (d.open) d.close(); ok(v); }; $('#askYes').onclick = () => end(true); $('#askNo').onclick = () => end(false); d.oncancel = () => end(false); d.showModal(); $('#askNo').focus(); });
}

// ---------------------------------------------------------------- the steps
const can = i => i === 0 || (i === 5 ? true : i === 4 ? !!S.tune?.view : !!S.view);
function bar() {
  $('#steps').replaceChildren(...STEPS.map((n, i) => el('button', { onclick: () => go(i), disabled: !can(i), 'aria-current': i === S.step ? 'step' : null, 'aria-label': `Step ${i + 1}: ${n}`, title: can(i) ? n : i === 4 ? 'First the test flights (step 4)' : 'First choose an aircraft (step 1)' }, el('b', {}, i + 1), el('span', {}, n))));
  $('#craft').textContent = S.view ? title(S.view.source) : ''; if (S.step === LAND) $('#landButton').setAttribute('aria-current', 'page'); else $('#landButton').removeAttribute('aria-current');
}
function go(i) {
  if (!can(i)) return; leave(); flying?.close(); flying = null; S.step = i; foot(); bar(); main.className = i < 3 ? 'full' : ''; main.scrollTop = 0; main.setAttribute('aria-label', STEPS[i]); name_();
  [choose, look, fly, tune, install, after][i](); main.focus({ preventScroll: true });
}
const LAND = 6;      // the map of the land belongs to no step
function land() {
  leave(); flying?.close(); flying = null; S.step = LAND; foot(); bar(); main.className = 'full'; main.scrollTop = 0; main.setAttribute('aria-label', 'Map of the land'); name_();
  const world = () => (S.view?.source?.path || '').match(/[\\/]saves[\\/]([^\\/]+)/)?.[1]; return landPage(main, { ask, toast, guard, foot, lamp, trouble, hover: () => !!S.view && !wing(), open: () => S.open, tuned: () => S.tune?.view && S.tune.job, world, computer: name => world() === name ? S.view.computer : null });
}
const name_ = () => { document.title = (S.tune?.running ? `${Math.round(100 * S.tune.share)} % · ` : (STEPS[S.step] || 'Map of the land') + ' · ') + 'Protopilot'; };
const tell = text => { const t = $('#say'); if (t.textContent !== text) t.textContent = text; };      // for a screen reader
// the bar at the bottom: where the player stands, and one solid button for what comes next. A button is [text, what it does, off?, tip]
function foot(say, main_, ...quiet) {
  const f = $('#foot'), b = (q, c) => q && el('button', { class: c, disabled: q[2], title: q[3], onclick: guard(q[1]) }, q[0]); f.hidden = !say;
  swap(f, say && el('p', {}, say.light ? lamp(say.light) : null, el('span', {}, say.text)), quiet.map(q => b(q, 'quiet')), b(main_, 'go')); if (say) tell(say.text);
}
// something went wrong: it stays on the page, with a way out of it
function trouble(head, text, again, ...other) {
  foot(); swap(main, el('div', { class: 'panel trouble', role: 'alert' }, el('div', { class: 'verdict' }, lamp('red'), el('h1', {}, head)), el('p', {}, text), el('div', { class: 'row' }, again ? el('button', { class: 'go', onclick: guard(again) }, 'Try again') : null, other.map(([t, f]) => el('button', { onclick: guard(f) }, t)))));
}

// ---------------------------------------------------------------- 1 choose
let listing = 0;
function choose() {
  const side = el('div', { class: 'panel places', 'aria-label': 'Worlds and schematics' }), cards = el('div', { class: 'cards' }), L = S.list;
  const search = el('input', { type: 'search', placeholder: 'Search, for example "helicopter"', 'aria-label': 'Search', value: S.search || '', oninput: () => { S.search = search.value; shelf(cards); } });
  swap(main, el('div', { class: 'choose' }, side, el('div', { class: 'shelf' },
    el('div', { class: 'row' }, el('div', { class: 'grow' }, el('h1', {}, 'Which aircraft shall fly by itself?'), S.view ? null : el('p', { class: 'hello' }, 'Choose it here. I test-fly it in a simulator and find the best settings. Then you put one file on the computer in the aircraft.')), el('span', { class: 'dim small', id: 'seen' }), L?.sources?.length > 6 || S.search ? search : null, el('button', { onclick: () => pickFile() }, 'Open a schematic (.nbt)')), cards)));
  places(side); shelf(cards); if (S.view) foot({ text: `Open now: ${title(S.view.source)}` }, ['Go on with it', () => go(1)]);
}
function pickFile() { const f = el('input', { type: 'file', accept: '.nbt', hidden: true, onchange: guard(async () => { f.remove(); if (f.files[0]) await take([...f.files]); }) }); document.body.append(f); f.click(); }
async function typed(p) { const a = await api('look', { path: p }); if (a.path) return list(a.path, a.label || p); S.places = [...a.places, ...(S.places || []).filter(q => !a.places.some(n => n.path === q.path))]; choose(); }
function places(side) {
  const path = el('input', { type: 'text', placeholder: 'its path', 'aria-label': 'Path of a world or a folder', onkeydown: e => { if (e.key === 'Enter') guard(typed)(path.value); } }), other = open_ => el('details', { class: 'small', open: open_ }, el('summary', {}, 'Another folder'), el('p', { class: 'dim' }, 'Paste the path of a world, of your schematics or of a Minecraft folder.'), el('div', { class: 'row' }, path, el('button', { onclick: () => guard(typed)(path.value) }, 'Open')));
  if (!S.places) { swap(side, el('p', { class: 'dim' }, 'Looking for Minecraft ...')); return; }
  if (!S.places.length) { swap(side, el('p', {}, 'I found no Minecraft folder with worlds or schematics.'), el('p', { class: 'dim small' }, 'You can also drop a schematic (.nbt) on this page.'), other(true)); return; }
  const b = (label, path, note) => el('button', { class: S.list?.path === path ? 'on' : null, 'aria-pressed': String(S.list?.path === path), onclick: guard(() => list(path, label)), title: path }, el('span', {}, label), el('span', { class: 'dim small' }, note));
  swap(side, ...S.places.flatMap(p => [el('h3', { title: p.launcher }, p.name), p.worlds.map(w => b(w.name, w.path, ago(w.played))), p.schematicCount ? b('Schematics', p.schematics, p.schematicCount) : []]).flat(), el('button', { class: 'setair', title: 'Give a test world the same air as your server', onclick: guard(() => airBox()) }, 'Air of a test world ...'), el('button', { class: 'newair', title: 'A pressure curve for test flights. It needs no world', onclick: () => airNew() }, 'Add an air curve ...'), other(false));
}
function latest() {      // the world that was played last: most players want the aircraft in there
  const W = S.places.flatMap(p => p.worlds).sort((a, b) => b.played - a.played)[0], q = S.places.find(p => p.schematicCount); if (W) return list(W.path, W.name); if (q) return list(q.schematics, 'Schematics');
}
async function list(path, label) {
  const me = ++listing; S.list = { path, label, sources: null, thumbs: {} }; if (S.step === 0) choose();
  let a; try { const r = await api('list', { path }); if (me !== listing) return; S.list.job = r.job; a = await follow(r.job, () => {}, () => me !== listing); } catch (e) { if (me === listing) { S.list.error = e.message; if (S.step === 0) choose(); } return; }
  const twin = new Set(); if (!a) return; S.list.sources = a.sources.map((s, i) => Object.assign(s, { index: i })).filter(s => { const k = s.kind === 'schematic' && !s.error && s.size && s.blocks ? [s.name, s.size, s.blocks].join() : s.index; return !twin.has(k) && twin.add(k); }).sort((x, y) => (x.kind === y.kind && x.kind === 'schematic') ? 0 : (y.blocks || 0) - (x.blocks || 0));
  if (S.step === 0) choose(); await thumbs(me); return a;
}
async function thumbs(me) {
  const L = S.list, todo = L.sources.filter(s => !s.error && !L.thumbs[s.index]).map(s => s.index); if (!todo.length || !L.job) return;
  const r = await api('thumbs', { list: L.job, which: todo }); let n = 0; const seen = t => { const q = $('#seen'); if (q && S.list === L) q.textContent = t; }; if (todo.length > 1) seen(`Looking at them: 0 of ${todo.length}`);
  await follow(r.job, e => {
    if (e.ev !== 'thumb' && e.scene === undefined && e.error === undefined) return; if (todo.length > 1) seen(++n < todo.length ? `Looking at them: ${n} of ${todo.length}` : '');
    L.thumbs[e.index] = e; const s = L.sources.find(q => q.index === e.index); s.kindName = e.kindName; const c = document.querySelector(`[data-card="${e.index}"]`); if (c && S.list === L) { fill(c, s, e); c.querySelector('b').textContent = title(s); }
  }, () => me !== listing);
  if (me === listing && S.step === 0 && S.list === L && document.activeElement?.dataset?.card === undefined) { L.sorted = true; shelf($('.cards')); }
}
function fill(card, s, t) {
  card.querySelector('.tag').textContent = t.error ? 'Cannot be read' : t.kindName; card.querySelector('.tag').className = 'tag ' + (t.error ? 'unknown' : t.kind); if (t.error) { card.title = card.querySelector('.size').textContent = t.error; return; }
  card.querySelector('.size').textContent = `${t.size.join(' × ')} · ${many(t.blocks, 'block')}`; const c = card.querySelector('canvas'); c.width = 440; c.height = 260; draw(c, t.scene, t.forward, 14);
}
function shelf(cards) {
  const L = S.list, note = (...t) => swap(cards, el('div', { class: 'empty' }, ...t));
  if (!L) return note(el('p', {}, S.places ? 'Choose a world or your schematics on the left. You can also drop a Create schematic (.nbt) anywhere on this page.' : 'Looking for Minecraft ...'));
  if (L.error) return note(el('p', {}, L.error), el('button', { onclick: guard(() => list(L.path, L.label)) }, 'Try again')); if (!L.sources) return note(el('p', {}, 'Looking for aircraft in ' + L.label + ' ...'));
  const F = L.sources.filter(s => matches(s, S.search || '')); if (!F.length) return note(L.sources.length ? el('p', {}, 'Nothing matches your search.') : [el('h2', {}, 'There is no aircraft in ' + L.label), el('p', {}, 'I see an aircraft when it is assembled (it can move) and the game has saved the world, or when you saved it as a schematic.'), el('p', {}, 'Look into another world or your schematics on the left.')]);
  const card = s => { const c = el('button', { class: 'card', 'data-card': s.index, onclick: guard(() => open({ list: L.job, index: s.index })), disabled: !!s.error, title: s.error || title(s) }, el('canvas', { width: 440, height: 260 }), el('div', {}, el('b', {}, title(s)), el('span', { class: 'dim small size' }, s.size ? `${s.size.join(' × ')} · ${many(s.blocks || 0, 'block')}` : ''), el('br'), el('span', { class: 'tag unknown' }, s.error ? 'Cannot be read' : '...'))); if (L.thumbs[s.index]) fill(c, s, L.thumbs[s.index]); if (s.error) c.querySelector('.size').textContent = s.error; return c; };
  const other = F.filter(s => L.thumbs[s.index]?.kind === 'unknown'), good = F.filter(s => !other.includes(s)); if (!L.sorted) return swap(cards, F.map(card));      // sorted: when all of them have been looked at, not while the player reads
  swap(cards, good.map(card), other.length ? el('details', { class: 'others', open: !good.length }, el('summary', {}, good.length ? `${many(other.length, 'thing')} here ${other.length === 1 ? 'does' : 'do'} not look like an aircraft` : 'None of these looks like an aircraft'), el('div', { class: 'cards' }, other.map(card))) : null);
}
async function take(files) {      // dropped or chosen files: a schematic, or what an autopilot wrote down
  const f = files.find(q => /\.nbt$/i.test(q.name)); if (S.step === LAND && !f && shown?.take) return shown.take(files); if (f) leave();
  const own = !f && files.find(q => /\.(json|zip|jar)$/i.test(q.name)); if (own) return takeAir(own);      // the air of a server
  if (!f) for (const q of files) if (/\.txt$/i.test(q.name) && q.size < 1e5 && CURVE.test(await q.text())) return airText(await q.text());
  if (!f) { if (files.some(q => /\.(csv|txt|old)$/i.test(q.name))) return readAfter(files); throw new Error('I can read Create schematics (.nbt), and the files of the autopilot (log.csv, logbook.txt ...).'); }
  const r = await fetch('upload', { method: 'POST', headers: { 'Content-Type': 'application/octet-stream', 'X-Name': encodeURIComponent(f.name) }, body: f }), a = await r.json(); if (!r.ok) throw new Error(a.error);
  S.step = 0; foot(); bar(); main.className = 'full'; const l = await list(a.path, a.label); if (l && l.sources.length === 1 && !l.sources[0].error) { await open({ list: S.list.job, index: 0 }); S.dropped = true; }
}
async function open(q, keep) {
  airs();
  const same = keep && S.view; if (same) foot({ text: 'Working it out again ...' }); else { foot(); swap(main, el('div', { class: 'empty', role: 'status' }, el('p', {}, 'Reading the blocks ...'), el('progress', { 'aria-label': 'Reading' }))); } ++listing;
  let r, a; try { r = await api('open', q); a = await follow(r.job); } catch (e) { if (same) { go(S.step); throw e; } trouble('I could not read this aircraft', e.message, () => open(q), ['Choose another one', () => go(0)]); return; }
  if (!a) return; opened(r.job, a, same);
  if (S.part && !S.view.parts.some(p => p.id === S.part)) S.part = null; go(same ? Math.min(S.step, S.step === 4 ? 3 : 5) : 1);
}
function opened(job, a, same) {
  a.view.source.kindName = a.view.kindName; Object.assign(S, { open: job, view: a.view, fix: a.fix || {}, tune: null, plan: null, installed: a.installed }); if (!same) { S.settings = Object.assign({ style: 0, cruise: null, line: null, runway: null }, a.settings); S.part = null; S.layers = Object.fromEntries(a.view.roles.map(v => [v.id, v.on])); S.after = null; S.camera = null; S.dropped = false; S.name = null; S.cut = false; }
}
// the page was loaded again (F5): the program still has the aircraft and its test flights, so go on where the player was
const KEEP = 'protopilot', keep = () => { try { if (S.view) sessionStorage.setItem(KEEP, JSON.stringify({ open: S.open, step: S.step, tune: S.tune?.job, settings: S.settings, name: S.name, dropped: S.dropped })); else sessionStorage.removeItem(KEEP); } catch {} };
async function goOn() {
  let q, a; try { q = JSON.parse(sessionStorage.getItem(KEEP)); sessionStorage.removeItem(KEEP); if (!q?.open) return false; a = await follow(q.open); } catch { return false; }      // (another start of the program knows nothing of it)
  if (!a || S.view || S.step !== 0) return false; opened(q.open, a, false); S.settings = q.settings || S.settings; S.name = q.name; S.dropped = q.dropped; const flying_ = q.tune && runTune(q.tune); if (q.step === 4) await flying_;
  go(q.step === 4 && !can(4) ? 3 : q.step <= 5 ? q.step : 1); return true;
}
// the player has built something: look at the aircraft again
async function reread() {
  if (S.dropped) return pickFile(); const what = v => JSON.stringify([v.scene.cells, v.cards.map(c => c.text)]), was = what(S.view), world = S.view.source.kind === 'sublevel'; S.step = 2;
  await open({ open: S.open, fix: S.fix, settings: S.settings }, true); if (what(S.view) !== was) return toast('I read it again.', true); toast(world ? 'Nothing has changed yet. The game must save the world first: leave the world, or wait a few minutes.' : 'Nothing has changed yet. Save the schematic again in the game, under the same name.');
}
const changed = () => [S.dropped ? 'I changed it: open the new file' : 'I changed it: read it again', reread];
const other = () => [['Choose another one', () => go(0)], ['It is an aircraft: say what kind', () => go(1)]];
// check, fly, make the file, without a stop as long as all is well
async function doAll() { if (S.view.thing || S.view.verdict.light === 'red') return go(2); go(3); await runTune(); if (S.step === 3 && S.tune?.view?.ready && S.tune.view.verdict.level !== 'bad') go(4); }

// ---------------------------------------------------------------- the aircraft in 3D (steps 2 and 3)
let view3;
const role = p => S.view.roles.find(r => r.id === p.role), local = p => p.map((v, i) => v - S.view.scene.lo[i]), COL = (hex, a = 1) => [...rgb(hex).map(v => v / 255), a];
function stage(onPick) {
  const canvas = el('canvas', { class: 'v3', tabindex: 0, 'aria-label': 'The aircraft in 3D. Arrow keys turn it, plus and minus zoom.' }), box = el('div', { class: 'stage' }, canvas), tip = el('div', { class: 'tip', hidden: true }), nose = el('div', { class: 'nose' }, 'NOSE'), M = marks(), signs = M.map(m => el('div', { class: 'pin ' + m.key }, m.name)); box.append(nose, ...signs, tip);
  const at = new Map(); for (const p of S.view.parts) for (const c of p.cells) { const k = local(c).join(); if (!at.has(k)) at.set(k, p); }
  const part = i => { if (i < 0) return null; const c = view3.g.cells.subarray(4 * i, 4 * i + 3); return at.get([...c].join()) || null; };
  try { view3?.watch.disconnect(); view3?.off(); view3?.gl.getExtension('WEBGL_lose_context')?.loseContext(); view3 = null; view3 = new View(canvas, {
    pick: i => onPick(part(i), i), hover: (i, e) => { tip.hidden = i < 0; if (i >= 0) { const p = part(i); tip.textContent = p ? p.name : view3.scene.looks[view3.g.cells[4 * i + 3]][2].split(':').pop().replace(/_/g, ' '); const r = box.getBoundingClientRect(); tip.style.left = e.clientX - r.left + 'px'; tip.style.top = e.clientY - r.top + 'px'; } },
    moved: () => { const F = { north: [0, 0, -1], south: [0, 0, 1], east: [1, 0, 0], west: [-1, 0, 0] }[S.view.forward], s = S.view.scene.size; if (!F || !view3) return; const q = view3.onScreen(s.map((v, k) => v / 2 + F[k] * (v / 2 + 3))); nose.hidden = !q || !!S.view.thing; if (q) { nose.style.left = q[0] + 'px'; nose.style.top = q[1] + 'px'; } let x0 = null; M.forEach((m, k) => { const e = signs[k], z = view3.onScreen(local(m.at).map(v => v + 0.5)); e.hidden = !z; if (!z) return; x0 ??= z[0]; e.style.left = z[0] + 'px'; e.style.top = z[1] + 'px'; e.dataset.side = m.key === 'peripheral' || m.key === 'redstone' ? z[0] < x0 ? 'left' : 'right' : 'top'; }); S.camera = structuredClone(view3.cam); }
  }); } catch (e) { console.error(e); view3 = null; canvas.width = 1200; canvas.height = 800; draw(canvas, S.view.scene, S.view.forward, 30); nose.hidden = true; box.append(el('div', { class: 'tools' }, el('span', { class: 'small' }, 'Your browser shows no 3D. This is a still picture; use the list on the right.'))); return box; }
  canvas.addEventListener('pointerleave', () => tip.hidden = true); view3.show(S.view.scene);
  const start = { north: 0.6, south: 3.74, east: 5.3, west: 2.17 }[S.view.forward] ?? 0.6, was = S.camera, here = S.step;
  if (was && S.cameraStep === here) Object.assign(view3.cam, was); else requestAnimationFrame(() => view3?.reset(was ? was.yaw : start, was ? was.pitch : 0.42)); S.cameraStep = here;
  const b = (t, name, f) => el('button', { onclick: f, title: name, 'aria-label': name }, t); box.append(el('div', { class: 'tools' }, b('◐', 'See through the blocks', () => { view3.alpha = view3.alpha < 1 ? 1 : 0.28; view3.redraw(); }), b('⤢', 'Show all of it', () => { const c = view3.cam; view3.reset(c.yaw, c.pitch); }), b('⊤', 'From above', () => view3.reset(view3.cam.yaw, 1.5)), b('+', 'Closer', () => view3.zoom(0.8)), b('−', 'Farther', () => view3.zoom(1.25)))); paint(); return box;
}
// what the picture points at in this step: free places for what is missing, or the computer that gets the file
function marks() {
  if (S.step === 2) return (S.view.missing || []).filter(m => m.at); if (S.step !== 4) return []; const p = S.view.parts.find(q => q.role === 'computer' && q.facts.some(([a, b]) => a === 'Autopilot' && b === 'this one')); return p ? [{ key: 'here', name: 'This computer', at: p.cells[0] }] : (S.view.missing || []).filter(m => m.at && m.key === 'computer');
}
function show(at) {      // go near this block and look through the others
  if (!view3 || !at) return; const c = view3.cam, s = Math.max(...S.view.scene.size); c.at = local(at).map(v => v + 0.5); c.dist = Math.min(c.dist, Math.max(11, s * 0.3)); view3.alpha = 0.28; view3.redraw();
}
function paint(marked) {      // colours of the blocks and everything drawn over them
  if (!view3) return; const V = S.view, tint = new Map(), O = new Solid(), chosen = marked || (S.part ? [S.part] : []), size = Math.max(...V.scene.size), thin = Math.min(0.32, Math.max(0.11, size / 260));
  for (const p of V.parts) { const on = chosen.includes(p.id), r = role(p); if (!on && !S.layers[p.role]) continue; for (const c of p.cells) { const q = local(c); if (on || !tint.has(key(view3.g.size, ...q))) tint.set(key(view3.g.size, ...q), [on ? [255, 226, 63] : rgb(r.colour), on ? 0.75 : 0.5]); } }
  view3.upload((i, c) => { const q = view3.g.cells.subarray(4 * i, 4 * i + 3), t = tint.get(key(view3.g.size, q[0], q[1], q[2])); return t ? c.map((v, k) => v * (1 - t[1]) + t[0][k] * t[1]) : tint.size && chosen.length ? c.map(v => v * 0.62) : c; });
  for (const p of V.parts) {
    const on = chosen.includes(p.id); if (p.off || !on && !S.layers[p.role]) continue; const a = local(p.at), col = COL(on ? '#ffe23f' : role(p).colour);
    if (p.dir && p.role === 'engine') { O.arrow(a, p.dir, Math.max(2.5, p.length * size * 0.3), thin, col); if (p.radius > 1.4) O.ring(a, p.dir, p.radius, thin * 0.5, col); }
    else if (p.dir) O.arrow(a, p.dir, Math.max(3, size * 0.16) * p.length, thin * 1.2, col);
  }
  if (S.layers.mass !== false && V.com) { const c = local(V.com), r = Math.max(0.5, size / 60); O.ball(c, r, [1, 1, 1, 1], [0.06, 0.06, 0.08, 1]); O.arrow(c, [0, -1, 0], r * 5, thin * 0.8, [1, 1, 1, 1]); }
  if (S.layers.wing && V.liftCentre) { const c = local(V.liftCentre), r = Math.max(0.45, size / 70); O.ball(c, r, COL('#5aa9ff')); O.arrow(c, [0, 1, 0], r * 6, thin, COL('#5aa9ff')); }
  for (const m of marks()) { const c = local(m.at); O.box(c.map(v => v - 0.03), c.map(v => v + 1.03), m.key === 'here' ? COL('#ffe14a', 0.75) : COL('#45d483', 0.7)); O.arrow(c.map((v, k) => v + (k === 1 ? 4 : 0.5)), [0, -1, 0], 2.8, 0.14, m.key === 'here' ? COL('#ffe14a') : COL('#45d483')); }
  view3.overlay(O);
}

// ---------------------------------------------------------------- 2 look
function look() {
  const V = S.view, side = el('div', { class: 'side' }), box = stage(p => { S.part = p ? p.id : null; paint(); about(side); }), L = el('div', { class: 'layers', role: 'group', 'aria-label': 'What to show' });
  const sw = (id, name, colour) => { const b = el('button', { class: S.layers[id] !== false ? 'on' : null, 'aria-pressed': String(S.layers[id] !== false), onclick: () => { S.layers[id] = S.layers[id] === false; b.className = S.layers[id] ? 'on' : ''; b.setAttribute('aria-pressed', S.layers[id]); paint(); } }, el('i'), name); b.querySelector('i').style.color = colour; return b; };
  L.append(sw('mass', 'Centre of mass', '#ffffff'), ...V.roles.map(r => sw(r.id, r.name, r.colour))); box.append(L);
  swap(main, el('div', { class: 'look' }, box, side)); about(side); const red = V.verdict.light === 'red';
  if (V.thing) foot({ light: 'gray', text: V.verdict.title + '.' }, other()[0]);
  else if (red) foot({ light: 'red', text: 'It cannot fly by itself yet. ' + V.verdict.text.replace(/ Begin at .*/, '') + (S.cut ? ' Its earlier test flights no longer count.' : '') }, ['Show me what is missing', () => go(2)]);
  else if (S.cut) foot({ light: 'yellow', text: 'The aircraft is different now, so its earlier test flights no longer count. Let it fly again.' }, ['Fly again', doAll], ['Step by step', () => go(2)]);
  else foot({ light: V.kindSure < 0.75 && !S.fix.kind ? 'yellow' : null, text: V.kindSure < 0.75 && !S.fix.kind ? 'I am not sure what it is. Say so on the right, then go on.' : 'Is the kind right, and does the nose point the right way? Then I do the rest.' }, ['Get it ready', doAll, false, 'I check it, fly it in a simulator, find the best settings and make the file for its computer'], ['Step by step', () => go(2)]);
}
const change = guard(async (part, what, value) => { const cut = S.tune?.running || S.tune?.view; S.fix = correct(S.fix, part?.key, what, value); await open({ open: S.open, fix: S.fix, settings: S.settings }, true); if (cut && !S.tune) { S.cut = true; if (S.step === 1) go(1); } });
function about(side) {
  const V = S.view, p = V.parts.find(q => q.id === S.part), own = q => S.fix.parts?.[q.key.join()] || {};
  if (p) {
    const f = own(p), tick = (what, text) => el('label', { class: 'check' }, el('input', { type: 'checkbox', checked: !!f[what], onchange: e => change(p, what, e.target.checked) }), text), form = [];
    if (p.can.includes('ignore')) form.push(tick('ignore', 'This is not an engine')); if (p.can.includes('flip') && !p.off) form.push(tick('flip', 'It pushes the other way')); if (p.can.includes('tiltBack')) form.push(tick('tiltBack', 'Its tilt adapter leans it the other way'));
    if (p.can.includes('max') && !p.off) { const n = el('input', { type: 'number', min: 1, step: 'any', value: f.max || p.max, class: 'grow' }); form.push(el('label', { class: 'field' }, 'Greatest push (force)', el('div', { class: 'row' }, n, el('button', { onclick: () => change(p, 'max', Number(n.value) > 0 ? Number(n.value) : null) }, 'Set')))); }
    if (p.can.includes('ctl') && !p.off) form.push(driver(p, f.ctl || p.ctl || {}));
    swap(side, el('div', { class: 'panel' }, el('div', { class: 'row' }, el('h2', { class: 'grow' }, p.name), el('button', { class: 'quiet', onclick: () => { S.part = null; paint(); about(side); }, 'aria-label': 'Close' }, '×')), p.off ? el('p', { class: 'fix' }, 'Left out, as you said.') : null, el('dl', {}, p.block ? [el('dt', {}, 'Block'), el('dd', {}, p.block)] : null, p.facts.map(([a, b]) => [el('dt', {}, a), el('dd', {}, b)]))), form.length ? el('div', { class: 'panel' }, el('h2', {}, 'Correct it'), form) : el('p', { class: 'dim small' }, 'There is nothing to correct at this part.')); return;
  }
  const pick = (label, what, L, now) => { const s = el('select', { onchange: () => change(null, what, s.value || null), 'aria-label': label }, L.map(([v, t]) => el('option', { value: v }, t))); s.value = now; return el('label', { class: 'field' }, label, s); }, dirs = ['north', 'east', 'south', 'west'];
  const fixes = Object.entries(S.fix.parts || {}), sure = V.kindSure >= 0.75 ? '' : V.kind === 'unknown' ? '' : ' I am not sure.';
  swap(side, el('div', { class: 'airhint' }, airHint()), el('div', { class: 'panel' }, el('h1', {}, title(V.source)), el('p', {}, el('span', { class: 'tag ' + V.kind }, V.kindName), ' ', V.kindWhy ? el('span', { class: 'dim' }, 'because ' + V.kindWhy + '.' + sure) : null), V.thing ? el('p', { class: 'fix' }, 'If it is an aircraft all the same, say here what kind:') : null, el('p', { class: 'dim small' }, `${V.size.join(' × ')}, ${many(V.blocks, 'block')}, weight ${V.mass < 100 ? Math.round(V.mass * 10) / 10 : Math.round(V.mass)}`),
    pick('It is a', 'kind', [['', `what I think (${V.kindName})`], ...Object.entries(KINDS).filter(([k]) => k !== 'unknown').map(([k, n]) => [k, n])], S.fix.kind || ''), pick('Its nose looks', 'forward', [['', `where I think (${V.forward})`], ...dirs.map(d => [d, d])], S.fix.forward || ''), fixes.length || S.fix.kind || S.fix.forward ? el('button', { onclick: guard(() => { S.fix = {}; return open({ open: S.open, fix: {}, settings: S.settings }, true); }) }, `Undo all corrections (${fixes.length + !!S.fix.kind + !!S.fix.forward})`) : null),
    V.warnings.length ? el('div', { class: 'panel' }, V.warnings.map(w => el('p', { class: 'small fix' }, w))) : null,
    V.parts.length ? el('details', { class: 'panel partlist', open: S.partsOpen || !view3, ontoggle: e => S.partsOpen = e.target.open }, el('summary', {}, `Parts (${V.parts.length})`), el('p', { class: 'dim small' }, 'Click a part here or in the picture: I say what I know of it, and you can correct it.'), V.parts.map(q => { const i = el('i'), b = el('button', { class: q.off ? 'off' : null, onclick: () => { S.part = q.id; paint(); about(side); side.scrollTop = 0; } }, i, el('span', { class: 'grow' }, q.name), own(q) && Object.keys(own(q)).length ? el('span', { class: 'fix small' }, 'corrected') : null); i.style.background = role(q).colour; return b; })) : null);
}
function driver(p, c) {      // which device sets the power of this propeller
  const per = el('input', { type: 'text', value: c.per && !c.link ? c.per : '', placeholder: 'for example Create_RotationSpeedController_0', 'aria-label': 'Name of the peripheral' }), l1 = el('input', { type: 'text', value: c.link?.[0] || '', placeholder: 'first item' }), l2 = el('input', { type: 'text', value: c.link?.[1] || '', placeholder: 'second item' });
  const way = el('select', { onchange: () => show() }, [['speed', 'a rotation speed controller'], ['power', 'the engine itself (thruster)'], ['link', 'a redstone link'], ['relay', 'a redstone relay']].map(([v, t]) => el('option', { value: v }, t))); way.value = c.link ? 'link' : c.call === 'setPower' ? 'power' : c.call === 'setAnalogOutput' ? 'relay' : 'speed';
  const a = el('label', { class: 'field' }, 'Its name on the network', per), b = el('div', { class: 'field' }, 'The two items of the link', el('div', { class: 'row' }, l1, l2)), show = () => { a.hidden = way.value === 'link'; b.hidden = way.value !== 'link'; }; show();
  const save = () => change(p, 'ctl', way.value === 'link' ? { link: [l1.value.trim(), l2.value.trim()], call: 'link', lo: 0, hi: 15, unit: 'redstone' } : { per: per.value.trim() || { speed: 'Create_RotationSpeedController', power: 'thruster', relay: 'redstone_relay' }[way.value], call: { speed: 'setTargetSpeed', power: 'setPower', relay: 'setAnalogOutput' }[way.value], lo: 0, hi: way.value === 'speed' ? 256 : 15, unit: way.value === 'speed' ? 'rpm' : 'redstone' });
  return el('div', {}, el('label', { class: 'field' }, 'Its power is set by', way), a, b, el('div', { class: 'row' }, el('button', { onclick: save }, 'Set'), S.fix.parts?.[p.key.join()]?.ctl ? el('button', { class: 'quiet', onclick: () => change(p, 'ctl', null) }, 'Take back') : null));
}

// ---------------------------------------------------------------- 3 will it fly
const ANSWER = { green: 'good', yellow: 'look at this', red: 'must change', gray: 'note' };
function fly() {
  const V = S.view, box = stage(p => { S.part = p ? p.id : null; paint(); }), order = { red: 0, yellow: 1, gray: 2, green: 3 }; S.part = null;
  const reds = V.cards.filter(c => c.light === 'red'), cards = [...V.cards].sort((a, b) => order[a.light] - order[b.light]), here = c => (V.missing || []).filter(m => m.at && (c.key === 'computer' ? m.key === 'computer' : c.key === 'routers' && m.key !== 'computer'));
  const press = (c, b) => { document.querySelectorAll('.check1.on').forEach(q => { q.classList.remove('on'); q.setAttribute('aria-pressed', 'false'); }); S.part = null; paint(c.parts); const m = here(c)[0]; if (m) show(m.at); if (c.parts.length || m) { b.classList.add('on'); b.setAttribute('aria-pressed', 'true'); } };
  const card = c => { const v = telling(c), m = here(c).length; return el('button', { class: 'check1', 'aria-pressed': 'false', onclick: e => press(c, e.currentTarget), title: m || c.parts.length ? 'Show it in the picture' : null }, c.light === 'red' && reds.length > 1 ? el('i', { class: 'nr' }, reds.indexOf(c) + 1) : lamp(c.light), el('span', { class: 'grow' }, el('span', { class: 'item' }, el('b', {}, c.title), el('i'), el('span', { class: 'v' }, v || ANSWER[c.light])), el('p', {}, c.text), c.fix ? el('p', { class: 'fix' }, c.fix) : null, m ? el('span', { class: 'spot' }, 'Show the place') : null)); };
  const bad = cards.filter(c => c.light === 'red'), so = cards.filter(c => c.light === 'yellow' || c.light === 'gray' && V.thing), fine = cards.filter(c => !bad.includes(c) && !so.includes(c));
  swap(main, el('div', { class: 'fly' }, box, el('div', { class: 'checks' }, el('div', { class: 'panel verdict' }, lamp(V.verdict.light), el('div', { class: 'grow' }, el('h1', {}, V.verdict.title), el('p', { class: 'dim' }, V.verdict.text))),
    bad.length > 1 ? el('h2', { class: 'over' }, 'What to build, the most important first') : null, bad.map(card), so.length && bad.length ? el('h2', { class: 'over' }, 'Could be better') : null, so.map(card),
    fine.length ? el('details', { class: 'fine', open: !bad.length && !so.length }, el('summary', {}, fine.every(c => c.light === 'green') ? `${many(fine.length, 'check')} passed` : `${fine.filter(c => c.light === 'green').length} checks passed, ${many(fine.filter(c => c.light !== 'green').length, 'note')}`), fine.map(card)) : null, V.notes?.length ? el('details', { class: 'panel small' }, el('summary', {}, 'More about how I understood it'), V.notes.map(n => el('p', { class: 'dim' }, n))) : null)));
  if (V.thing) return foot({ light: 'gray', text: 'There is nothing to fly here.' }, ...other());
  if (bad.length) return foot({ light: 'red', text: 'Build this in the game, save, and come back.' }, changed(), ['Fly it in the simulator anyway', () => { go(3); return runTune(); }]);
  foot({ light: V.verdict.light, text: `Next I fly it in a simulator. That takes ${usual()}.` }, ['Start the test flights', doAll]);
}

// ---------------------------------------------------------------- 4 tune
let player;
const PRESETS = () => S.presets || [];
function slider(name, value, lo, hi, by, say, ends, set, off) {      // off: text of the button "leave it to Protopilot"
  const out = el('output', {}, say(value)), r = el('input', { type: 'range', min: lo, max: hi, step: by, value: value ?? (lo + hi) / 2, 'aria-label': name, oninput: () => put(Number(r.value)) }), auto = off && el('button', { onclick: () => put(null) }, off);
  const put = (v, first) => { if (v != null) r.value = v; r.className = v == null ? 'auto' : ''; out.textContent = say(v); r.setAttribute('aria-valuetext', say(v)); if (auto) { auto.className = v == null ? 'on' : ''; auto.setAttribute('aria-pressed', String(v == null)); } if (!first) { set(v); settled(); } }; put(value, true);
  return { box: el('div', { class: 'slider' }, el('div', { class: 'top' }, el('h3', {}, name), out), r, el('div', { class: 'ends' }, el('span', {}, ends[0]), el('span', {}, ends[1])), auto ? el('div', { class: 'presets' }, auto) : null), put };
}
// the air: how fast it gets thinner with the height. A schematic does not say in which world it will fly, so the player can say it
const schematic = () => S.view?.source?.kind === 'schematic', thinner = at => at ? `At Y ${at[1][0]} there is ${at[1][1]} % of the air at sea level, at Y ${at[2][0]} ${at[2][1]} %. Normal is ${at[1][2]} % and ${at[2][2]} %.` : '';
function airs() { return S.airs ??= api('airs', {}).then(a => { S.airMine = a.mine; S.airList = a.worlds.sort((x, y) => y.own - x.own); }, () => { S.airMine = []; S.airList = []; }).then(airShow); }
function airShow() { if (S.view && [1, 2, 3].includes(S.step)) for (const q of document.querySelectorAll('.airhint')) swap(q, airHint()); const b = $('.airpick'); if (b) b.replaceWith(airPick()); }
const useAir = guard(async air => { const cut = S.tune?.view; if (S.tune?.running) throw new Error('Stop the test flights first.'); S.settings.air = air; await open({ open: S.open, fix: S.fix, settings: S.settings }, true); if (cut && !S.tune) S.cut = true; toast(air ? `I count with the air of ${air.name} now.` : 'I count with the usual air again.', true); if (S.cut && S.step === 1) go(1); });
function airHint() {      // nobody has said yet where this schematic will fly: the player has added a curve, or a world on this computer has its own air
  if (!schematic() || S.settings.air || S.view.thing) return null; const path = S.view.source.path || '', all = (S.airList || []).filter(w => w.own), here = all.filter(w => path.startsWith(w.game)), W = here.length ? here : S.dropped ? all : [], M = (S.airMine || []).slice(0, 3); if (!W.length && !M.length) return null; const w = W[0];
  return el('div', { class: 'panel say' }, lamp('yellow'), el('div', {}, el('b', {}, 'In which air will it fly? '), M.length ? 'You have added air curves. ' : `Your world "${w.name}" has its own air. ${thinner(w.at)} `, 'I count with the normal air until you say so.', el('div', { class: 'row' }, M.map(m => el('button', { onclick: () => useAir(m.air) }, `Use "${m.name}"`)), w ? el('button', { onclick: () => useAir(w.air) }, `It flies in "${w.name}"`) : null, el('button', { class: 'quiet', onclick: () => { go(3); $('.airpick')?.scrollIntoView({ block: 'center' }); } }, 'Somewhere else'))));
}
const sameAir = (a, b) => !!a && !!b && JSON.stringify(a.points) === JSON.stringify(b.points) && (a.gravity ?? null) === (b.gravity ?? null);
function airPick() {      // beside the test flights, always to be seen: the player's own curves, the worlds of this computer, or a new one
  const now = S.settings.air, L = S.airList || [], M = S.airMine || [], own = S.view.air, m = M.findIndex(q => sameAir(q.air, now)), at = L.findIndex(w => now && w.air.name === now.name && sameAir(w.air, now)), games = new Set(L.map(w => w.game)).size > 1, was = !now ? '' : m >= 0 ? '#' + m : at >= 0 ? String(at) : 'now';
  const s = el('select', { 'aria-label': 'Air of the world', onchange: () => { const v = s.value; if (v === 'new') { s.value = was; return airNew(); } return useAir(v === '' ? null : v === 'now' ? now : v[0] === '#' ? M[v.slice(1)].air : L[v].air); } }, el('option', { value: '' }, schematic() ? 'Normal air' : 'As in the world it stands in'), was === 'now' ? el('option', { value: 'now' }, now.name || 'Your file') : null,
    M.length ? el('optgroup', { label: 'Your curves' }, M.map((q, i) => el('option', { value: '#' + i }, q.name))) : null, L.length ? el('optgroup', { label: 'Worlds on this computer' }, L.map((w, i) => el('option', { value: i }, `World "${w.name}"${games ? ` (${w.game.split(/[\\/]/).filter(p => !/^\.?minecraft$/.test(p)).pop()})` : ''}${w.own ? ', own air' : ''}`))) : null, el('option', { value: 'new' }, 'Add a curve ...')); s.value = was;
  return el('div', { class: 'slider airpick' }, el('div', { class: 'top' }, el('h3', {}, 'Air of the world'), el('output', {}, own ? 'own air' : 'normal')), s, el('p', { class: 'dim small' }, S.airList ? null : 'Looking at your worlds ... ', own ? thinner(own.at) : 'Some servers change how thin the air gets with the height. That decides how high and how fast it can fly.', ' The aircraft itself needs no setting.'),
    el('div', { class: 'row' }, el('button', { class: 'newair', onclick: () => airNew() }, 'Add a curve ...'), m >= 0 ? el('button', { class: 'quiet', onclick: () => airNew(M[m]) }, 'Change or delete it ...') : null, el('button', { class: 'quiet setair', onclick: guard(() => airBox(S.settings.air || undefined)) }, 'Give a test world this air ...')));
}
const keepAir = async (air, name) => { const a = await api('airkeep', { air, name }); S.airMine = a.mine; airShow(); return a.mine[0].air; };
const asText = c => '"pressure_function": [\n' + c.points.map(p => '  ' + JSON.stringify({ altitude: p.altitude, value: +(p.value * (c.base ?? 1)).toPrecision(9), slope: +(p.slope * (c.base ?? 1)).toPrecision(9) })).join(',\n') + '\n]';
// a curve typed, pasted or taken from a file: it gets a name, stays for all aircraft, and the open one is flown in it. No world is needed. was: one of them, to change
function airNew(was) {
  const use = S.view && !S.view.thing && S.step >= 1 && S.step <= 3; let c = was?.air, turn = 0;
  const name = el('input', { type: 'text', maxlength: 60, value: was?.name ?? '', placeholder: 'for example the name of the server', 'aria-label': 'Name of the curve' }), text = el('textarea', { rows: 9, spellcheck: 'false', placeholder: '"pressure_function": [\n  { "altitude": 63, "value": 1.0, "slope": -0.0012 },\n  { "altitude": 320, "value": 0.74, "slope": -0.0009 }\n]', 'aria-label': 'The curve', oninput: () => read() }), note = el('p', { class: 'so', role: 'status' }), go_ = el('button', { class: 'go', onclick: guard(() => save()), disabled: !c }, use ? 'Save and use it' : 'Save');
  const say = (light, t) => swap(note, t ? [lamp(light), el('span', {}, t)] : null), got = (a, n) => { c = a.air; go_.disabled = false; if (n && !name.value.trim()) name.value = n; say('green', a.own ? thinner(a.at) : 'This is the normal air.'); };
  const read = async () => { const t = text.value, me = ++turn; if (!t.trim()) { c = null; go_.disabled = true; return say(); } try { const a = await readAir(new File([t], 'Your curve.json')); if (me === turn) got(a); } catch (e) { if (me === turn) { c = null; go_.disabled = true; say('red', e.message); } } };
  const save = async () => { const moved = was && !sameAir(was.air, c), mine = was && sameAir(was.air, S.settings.air); if (moved) await api('airdrop', { name: was.name }); const k = await keepAir(c, name.value.trim() || was?.name || c.name); d.close(); if (use && (!was || moved || mine)) return useAir(k); toast(`"${k.name}" is saved.`, true); };
  const file = el('input', { type: 'file', accept: '.json,.zip,.jar,.txt', hidden: true, onchange: guard(async () => { if (file.files[0]) await d.fill(file.files[0]); file.value = ''; }) });
  const d = el('dialog', { class: 'airbox airnew', 'aria-label': was ? 'Change a curve' : 'Add a curve', onclose: e => e.target.remove() }, el('h2', {}, was ? 'Change this curve' : 'Add an air curve'), el('p', {}, 'Paste the curve of your server. You need no world for it. It stays in the list for all your aircraft.'),
    el('label', { class: 'field' }, 'The curve. You can also drop a file here: .json, data pack (.zip) or mod (.jar).', text), el('div', { class: 'row' }, el('button', { onclick: () => file.click() }, 'Choose a file ...'), file), note, el('label', { class: 'field' }, 'Name', name),
    el('div', { class: 'row end' }, was ? el('button', { class: 'quiet', onclick: guard(async () => { S.airMine = (await api('airdrop', { name: was.name })).mine; d.close(); airShow(); toast(`"${was.name}" is deleted. An aircraft that uses it keeps it.`, true); }) }, 'Delete it') : null, el('button', { class: 'quiet', onclick: () => d.close() }, 'Cancel'), go_));
  d.fill = async f => { ++turn; const a = await readAir(/\.(json|zip|jar)$/i.test(f.name) ? f : new File([f], f.name.replace(/\.[^.]*$/, '') + '.json')); text.value = asText(a.air); got(a, a.air.name); };
  if (was) { text.value = asText(was.air); if (was.at) say('green', thinner(was.at)); } document.body.append(d); d.showModal(); (was ? name : text).focus();
}
const CURVE = /"pressure_function"|"altitude"\s*:/, counts = () => S.view && S.step >= 1 && S.step <= 3 && !$('dialog.airbox');      // counts: a curve that comes now is for the open aircraft
async function readAir(f) { const r = await fetch('upload', { method: 'POST', headers: { 'Content-Type': 'application/octet-stream', 'X-Name': encodeURIComponent(f.name) }, body: f }), a = await r.json(); if (!r.ok) throw new Error(a.error); return a; }
async function takeAir(f) { const d = $('dialog.airnew'); if (d) return d.fill(f); const k = await keepAir((await readAir(f)).air); return counts() ? useAir(k) : airBox(k); }
const airText = t => takeAir(new File([t], 'Your curve.json'));      // pasted, or a marked text dropped on the page
// a world on this computer gets the air of the server: then test flights in it are honest
async function airBox(curve) {
  if (!$('dialog.airbox')) document.body.append(el('dialog', { class: 'airbox', 'aria-label': 'Air of a test world', onclose: e => e.target.remove() })); const d = $('dialog.airbox'); if (!d.open) d.showModal();
  if (!S.airList) { swap(d, el('p', { class: 'dim' }, 'Looking at your worlds ...')); await airs(); if (!d.isConnected) return; }
  const key_ = a => JSON.stringify(a.points), played = new Map((S.places || []).flatMap(p => p.worlds).map(w => [w.path, w.played])), W = [...S.airList].sort((a, b) => (played.get(b.path) || 0) - (played.get(a.path) || 0)), from = W.filter((w, i) => w.own && W.findIndex(v => v.own && key_(v.air) === key_(w.air)) === i);
  if (curve) d.mine = curve; const mine = d.mine, M = S.airMine || [], mi = M.findIndex(q => sameAir(q.air, mine)); if (!W.length) return swap(d, el('h2', {}, 'Air of a test world'), el('p', {}, 'I found no world on this computer.'), el('div', { class: 'row end' }, el('button', { onclick: () => d.close() }, 'Close')));
  const which = el('select', { 'aria-label': 'Which air' }, mine && mi < 0 ? el('option', { value: 'mine' }, mine.name) : null, M.map((q, i) => el('option', { value: '#' + i }, q.name)), from.map(w => el('option', { value: w.path }, `As in "${w.name}"`)), el('option', { value: '' }, 'Normal air')), world = el('select', { 'aria-label': 'Which world', onchange: () => { d.to = world.value; say(); } }, W.map(w => el('option', { value: w.path }, w.name + (w.own ? ' (own air now)' : ''))));
  const say = (t, ok) => swap(note, t ? [lamp(ok ? 'green' : 'red'), el('span', {}, t)] : null), note = el('p', { class: 'so', role: 'status' }), text = el('textarea', { rows: 4, spellcheck: 'false', placeholder: '"pressure_function": [ ... ]', 'aria-label': 'Paste the curve here', oninput: guard(async () => { if (CURVE.test(text.value)) try { airBox(await keepAir((await readAir(new File([text.value], 'Your curve.json'))).air)); } catch (e) { say(e.message); } }) });
  which.value = mine ? mi < 0 ? 'mine' : '#' + mi : M.length ? '#0' : from[0]?.path ?? ''; if (curve) d.to ??= null; if (d.to) world.value = d.to;
  const set = async e => { const go_ = e.currentTarget; if (go_.disabled) return; go_.disabled = true; go_.setAttribute('aria-busy', 'true'); go_.textContent = 'Setting the air ...'; say(); try { await put(); d.querySelector('.go')?.focus(); } catch (x) { console.error(x); say(x.message); go_.disabled = false; go_.removeAttribute('aria-busy'); go_.textContent = 'Set the air'; } };
  const put = async () => { const name = W.find(w => w.path === world.value).name, c = which.value === 'mine' ? mine : which.value[0] === '#' ? M[which.value.slice(1)].air : which.value ? W.find(w => w.path === which.value).air : null, a = await api('airset', { world: world.value, air: c }); S.airList = a.worlds.sort((x, y) => y.own - x.own); d.to = world.value; const keep_ = which.value; await airBox(); const s = d.querySelector('select'); if ([...s.options].some(o => o.value === keep_)) s.value = keep_;
    d.say(`Done: "${name}" has ${c ? 'this air' : 'normal air'}. ${a.open ? 'The world is open now. Leave it and open it again, then it counts.' : 'It counts from the next time you open the world.'}`, true); if (S.view && S.step >= 1 && S.step <= 3) $('.airpick')?.replaceWith(airPick()); };
  d.say = say; swap(d, el('h2', {}, 'Air of a test world'), el('p', {}, 'Give a world on this computer the same air as your server. Then an aircraft flies there as it does on the server.'),
    el('label', { class: 'field' }, 'Which air?', which), el('label', { class: 'field' }, 'Or paste the curve here. You can also drop it on this page, as text or as a file.', text), el('label', { class: 'field' }, 'Which world?', world), note,
    el('div', { class: 'row end' }, el('button', { class: 'quiet', onclick: () => d.close() }, 'Close'), el('button', { class: 'go', onclick: set }, 'Set the air')));
}
const STYLE = ['very gentle', 'gentle', 'normal', 'agile', 'very agile'], settled = () => { const q = $('#chosen'); if (q) q.textContent = chosen(); };
const wing = () => S.view.kind === 'plane' || S.view.kind === 'unknown' || !!S.view.both, usual = () => !wing() ? 'only a few seconds' : S.pace ? S.pace < 8 ? 'only a few seconds' : waiting({ left: S.pace, at: 0 }, 0).replace(' left', '') : '1 to 2 minutes';
function chosen() { const q = S.settings; return [STYLE[(q.style ?? 0) + 2], q.cruise ? `cruise ${q.cruise} m/s` : 'cruise automatic', q.line ? `terrain line ${q.line}` : 'terrain line not set', wing() && q.runway ? `runway ${q.runway} blocks` : null, q.air ? `air of ${q.air.name}` : S.view.air ? 'air of its world' : 'normal air'].filter(Boolean).join(' · '); }
function options() {      // how it shall fly: all of it can stay as it is
  const V = S.view, q = S.settings, plane = wing(), say = v => v == null ? 'automatic' : v + ' m/s';
  const style = slider('Gentle or agile', q.style ?? 0, -2, 2, 1, v => STYLE[(v ?? 0) + 2], ['gentle', 'agile'], v => q.style = v), cruise = slider('Cruise speed', q.cruise, plane ? 40 : 5, plane ? 200 : 80, plane ? 5 : 1, say, ['slow', 'fast'], v => q.cruise = v, 'Let Protopilot decide');
  const line = slider('Terrain line of the server', q.line, 64, 640, 2, v => v == null ? 'not set' : 'Y ' + v, ['flat', 'very high mountains'], v => q.line = v, 'I do not know'); line.box.append(el('p', { class: 'dim small' }, 'No mountain is higher than this. It only flies below it for takeoff, approach and landing.'), el('div', { class: 'presets' }, PRESETS().map(([n, v]) => el('button', { onclick: () => line.put(v) }, `${n} ${v}`))));
  const run = plane && slider('Your runway', q.runway, 100, 2000, 50, v => v == null ? 'as long as needed' : v + ' blocks', ['short', 'long'], v => q.runway = v, 'I build what it needs'), name = el('input', { type: 'text', maxlength: 20, value: S.name ?? S.tune?.view?.name ?? V.name ?? '', oninput: () => S.name = name.value });
  return el('details', { class: 'panel options', open: S.optionsOpen, ontoggle: e => S.optionsOpen = e.target.open }, el('summary', {}, el('b', {}, 'Change how it flies'), ' ', el('span', { class: 'dim small', id: 'chosen' }, chosen())), el('div', { class: 'grid' }, el('label', { class: 'field' }, 'Name of the aircraft', name), style.box, cruise.box, line.box, run ? run.box : null));
}
function tune() {
  const V = S.view, T = S.tune, result = el('div', { class: 'result' }), again = () => runTune(), what = $('#say');
  leave(); const fresh = !V.thing && !T?.running && !T?.view; main.className = fresh ? 'full' : '';      // before the flights: the aircraft and how it shall fly. Then: the flights
  if (fresh) { S.optionsOpen ??= innerWidth > 900; swap(main, el('div', { class: 'look bench' }, stage(() => {}), el('div', { class: 'side' }, el('div', {}, el('h1', {}, 'Test flights before the first real one'), el('p', {}, `I fly your aircraft in a simulator, find the best settings, and you can watch. It takes ${usual()}.`), result), el('div', { class: 'airhint' }, airHint()), el('div', { class: 'panel' }, airPick()), options()))); }
  else swap(main, el('div', { class: 'tune wrap' }, el('div', { class: 'airhint' }, T?.running ? null : airHint()), result, V.thing || T?.running ? null : [el('div', { class: 'panel' }, airPick()), options()])); live(result);
  if (V.thing) return foot({ light: 'gray', text: 'There is nothing to fly here.' }, ...other());
  if (T?.running) return foot({ text: 'You can leave this page open and do something else.' }, null, ['Stop', () => api('stop', { job: T.job })]);
  if (T?.view) { const W = T.view, bad = W.verdict.level === 'bad'; return bad ? foot({ light: 'red', text: 'Build what the list says, save, and come back.' }, changed(), ['Fly again', again], W.ready && ['Install it anyway', () => go(4)]) : foot({ light: W.verdict.level === 'good' ? 'green' : 'yellow', text: W.verdict.title + '.' }, ['Install it', () => go(4), !W.ready], ['Fly again', again]); }
  if (T?.error) return foot({ light: 'red', text: 'The test flights did not work.' }, ['Try again', again]);
  foot({ light: V.verdict.light === 'red' ? 'red' : null, text: V.verdict.light === 'red' ? 'Something is still missing, so this is only a try.' : 'The settings can stay as they are.' }, ['Start the test flights', V.verdict.light === 'red' ? again : doAll]);
}
async function runTune(job) {      // job: these flights are already under way
  if (S.tune?.running) return; S.cut = false; const T = S.tune = { running: true, track: [], share: 0, text: 'Starting ...', line: S.settings.line, at: performance.now() }; S.plan = null; bar(); if (S.step === 3) tune();
  try {
    const r = job ? { job } : await api('tune', { open: S.open, settings: S.settings, name: S.name || '' }); T.job = r.job;
    const a = await follow(r.job, e => { if (e.ev === 'track') { if (e.points[0][0] < (T.track.at(-1)?.[0] ?? 0)) { T.first = [...T.track]; T.track.length = 0; T.over = /terrain line/.test(T.text); } T.track.push(...e.points); } else { if (e.text) T.text = e.text; if (e.share != null) T.share = e.share; if (e.slow) T.slow = true; if (e.of) { T.done = e.done; T.of = e.of; T.left = e.left; T.at = performance.now(); } } T.changed = true; }, () => S.tune !== T);
    T.running = false; if (T.first && !(Math.max(...T.track.map(p => p[2])) > T.track[0][2] + 5)) { T.track.splice(0, Infinity, ...T.first); T.over = false; } if (!a) { if (S.tune === T) S.tune = null; } else Object.assign(T, { view: a.view, program: a.program, limits: a.limits, ok: a.ok });
  } catch (e) { T.running = false; T.error = e.message; }
  if (S.tune && S.tune !== T) return; bar(); name_(); if (T.view) tell(T.view.verdict.title + '. ' + T.view.verdict.text); if (S.step === 3) tune();
}
function replay(P, line, live) {      // three pictures of one flight, with a slider to go through it
  cancelAnimationFrame(player?.frame); const map = el('canvas', { id: 'map', role: 'img', 'aria-label': 'Path from above' }), att = el('canvas', { id: 'att', role: 'img', 'aria-label': 'Horizon' }), high = el('canvas', { id: 'high', role: 'img', 'aria-label': 'Height over time' });
  const me = player = { t: 0, play: true, frame: 0 }, time = el('input', { type: 'range', min: 0, max: 1000, value: 0, 'aria-label': 'Time in the flight', class: 'grow', oninput: () => { me.play = false; b.textContent = '▶'; me.t = P.at(-1)[0] * time.value / 1000; } }), b = el('button', { onclick: () => { me.play = !me.play; if (me.play && P.length && me.t >= P.at(-1)[0]) me.t = 0; b.textContent = me.play ? '❚❚' : '▶'; }, 'aria-label': 'Play or pause' }, '❚❚'), clock = el('span', { class: 'small dim' });
  let last = 0, shown = ''; const tick = now => {
    if (player !== me || !map.isConnected && last) return; me.frame = requestAnimationFrame(tick); const dt = Math.min((now - last) / 1000, 0.1); last = now; if (P.length < 2) return; const end = P.at(-1)[0];
    if (live?.()) me.t = end; else if (me.play) { me.t = Math.min(end, me.t + dt * Math.max(8, end / 25)); if (me.t >= end) { me.play = false; b.textContent = '▶'; } } if (me.t > end) me.t = end;
    const i = nearest(P, me.t), k = `${i} ${P.length} ${map.clientWidth} ${light()}`; if (k === shown) return; shown = k; drawMap(map, P, i); drawHeight(high, P, i, line); drawHorizon(att, P[i]); time.value = 1000 * me.t / end; clock.textContent = `${Math.floor(P[i][0] / 60)}:${String(Math.floor(P[i][0] % 60)).padStart(2, '0')}`;
  }; me.frame = requestAnimationFrame(tick);
  return el('div', {}, el('div', { class: 'live' }, map, att, high), live ? null : el('div', { class: 'row' }, b, time, clock));
}
function live(box) {
  const T = S.tune; if (S.view.thing) return swap(box, el('div', { class: 'panel empty' }, el('h2', {}, S.view.verdict.title), el('p', {}, S.view.thing.text))); if (!T) return;
  if (T.error) return swap(box, el('div', { class: 'panel', role: 'alert' }, el('div', { class: 'verdict' }, lamp('red'), el('h1', {}, 'The test flights did not work')), el('p', {}, T.error)));
  if (T.running) {
    const bar_ = el('progress', { max: 1, value: T.share, 'aria-label': 'Test flights' }), text = el('h2', { 'aria-live': 'polite' }, T.text), pic = el('div'), nr = el('span', {}, ''), left = el('span', { class: 'grow' }), slow = el('p', { class: 'small dim', hidden: true }, 'There is no Lua on this computer, so I borrow the one in CC: Tweaked. It works the same, but every flight takes about 3 times as long.'); let has = false;
    swap(box, el('div', { class: 'panel flightbar' }, text, bar_, el('div', { class: 'row small' }, left, nr), slow), pic);
    const tick = () => { if (S.tune !== T || !T.running || !text.isConnected) return; left.textContent = waiting(T, performance.now()); if (T.changed) { T.changed = false; if (text.textContent !== T.text) text.textContent = T.text; nr.textContent = T.of ? `flight ${Math.min(T.done + 1, T.of)} of ${T.of}` : ''; slow.hidden = !T.slow; bar_.value = T.share; name_(); if (!has && T.track.length > 1) { has = true; swap(pic, el('h3', {}, 'The first flight'), replay(T.track, T.line, () => T.running)); } } setTimeout(tick, 100); }; tick(); return;
  }
  const W = T.view, col = { good: 'green', careful: 'yellow', bad: 'red' }[W.verdict.level] || 'yellow', F = W.findings.filter(f => f.level !== 'info' && !f.core), know = W.findings.filter(f => f.core), todo = W.todo || [], says = f => el('div', { class: 'say' }, lamp(f.level === 'error' || f.light === 'red' ? 'red' : 'yellow'), el('div', {}, f.title ? el('b', {}, f.title + ': ') : null, f.text, f.fix ? el('div', { class: 'fix' }, f.fix) : null)), info = W.findings.filter(f => f.level === 'info');
  swap(box, el('div', { class: 'panel verdict' }, lamp(col), el('div', { class: 'grow' }, el('h1', {}, W.verdict.title), el('p', { class: 'dim' }, W.verdict.text))),
    todo.length ? el('div', { class: 'panel' }, el('h2', {}, !W.todoSure ? 'The most likely reasons, the most important first' : todo.length > 1 ? 'What to build, the most important first' : 'What is still missing'), el('ol', { class: 'todo' }, todo.map(c => el('li', {}, el('b', {}, c.title + ': '), c.text, c.fix ? el('div', { class: 'fix' }, c.fix) : null)))) : '',
    know.length ? el('div', { class: 'panel' }, el('h2', {}, 'Good to know before you fly'), know.map(says)) : '',
    ...(T.limits || []).map(l => el('div', { class: 'panel say' }, lamp(l.light), el('span', {}, l.text))), T.track.length > 1 ? el('div', {}, el('h2', {}, T.over ? 'A simulated flight above your terrain line' : 'The first flight, simulated'), replay(T.track, T.line)) : '', W.numbers.length ? el('div', {}, el('h2', {}, 'What came out'), el('div', { class: 'numbers' }, W.numbers.map(n => el('div', { class: 'num', title: n.help }, el('span', {}, n.label), el('b', {}, n.value), ' ', el('small', { class: 'dim' }, n.unit))))) : '',
    W.verdict.level !== 'bad' && wiring(W) || '', F.length ? el('div', { class: 'panel' }, el('h2', {}, W.verdict.level === 'bad' ? 'What happened in the simulator' : 'What I noticed'), F.map(says)) : '', W.flights.length || info.length ? el('details', { class: 'panel small' }, el('summary', {}, W.flights.length > 1 ? `All ${W.flights.length} simulated flights` : W.flights.length ? 'The simulated flight' : 'More'), W.flights.map(f => el('div', { class: 'say' }, lamp(f.good === false ? 'red' : f.good ? 'green' : 'gray'), `${f.name}: ${f.result}`)), info.map(f => el('p', { class: 'dim' }, f.text))) : '');
}

// ---------------------------------------------------------------- 5 install
const wiring = W => W.wiring?.length ? el('div', { class: 'panel' }, el('h2', {}, 'Connect these parts to the computer'), el('p', { class: 'dim small' }, 'I cannot see these connections in the blocks. The numbers at the end of the names are my guess: a wired modem shows the real name when you right-click it.'), el('ol', { class: 'small' }, W.wiring.map(w => el('li', {}, w)))) : null;
async function install() {
  swap(main, el('div', { class: 'wrap' }, el('p', { class: 'dim' }, 'Looking at the computer ...')));
  const T = S.tune, W = T.view, V = S.view; let p; try { p = await api('plan', { job: T.job }); } catch (e) { if (S.step === 4) trouble('I could not make the file', e.message, () => go(4), ['Back to the test flights', () => go(3)]); return; } if (S.step !== 4) return;
  const direct = el('div', { class: 'panel' }), file = el('div', { class: 'panel' }), gone = (V.missing || []).find(m => m.key === 'computer');
  const put = async () => { if (!await ask('Install the autopilot?', el('p', {}, `I write ${many(p.files.filter(f => f.state !== 'same').length, 'file')} to computer ${p.computer} in the world "${p.world}". A backup is made first.`), 'Install')) return; done(direct, await api('install', { plan: p.plan, yes: true })); };
  const get = async () => { const r = await api('onefile', { job: T.job }), a = el('a', { href: r.get, download: r.name }); document.body.append(a); a.click(); a.remove(); $('ol.steps li')?.classList.add('done'); foot({ light: 'green', text: `${r.name} is in your downloads folder. Now steps 2 to 4, in the game.` }, ['After the first flight', () => go(5)], ['Get the file', get]); };
  const save = async () => { const r = await api('onefile', { job: T.job, folder: true }); $('ol.steps li')?.classList.add('done'); foot({ light: 'green', text: 'Saved: ' + r.path }, ['After the first flight', () => go(5)], ['Get the file', get]); if (r.canOpen) await api('show', { saved: r.saved }); };
  if (p.way === 'direct') more(direct, el('h2', {}, 'Straight into your world'), el('p', {}, `World "${p.world}" is closed, so I can put the autopilot into computer ${p.computer} of this aircraft. I copy everything on it first; one click puts it back.`), el('details', { class: 'small' }, el('summary', {}, `What I write (${many(p.files.length, 'file')})`), el('table', {}, el('tbody', {}, p.files.map(f => el('tr', {}, el('td', {}, f.name), el('td', { class: 'dim' }, `${Math.max(1, Math.round(f.size / 1000))} KB`), el('td', { class: f.state === 'replace' ? 'fix' : 'dim' }, { new: 'new', same: 'is there already', replace: 'replaces the old one' }[f.state]))))), p.forget.length ? el('p', { class: 'dim' }, 'Taken away: ' + p.forget.join(', ') + '. These belong to an earlier setup' + (p.forget.includes('log.csv') ? ', and the old flight recording must make room.' : '.')) : null));
  else more(direct, el('h2', {}, 'Straight into your world'), el('p', {}, p.why), p.way === 'open' ? el('button', { onclick: () => install() }, 'Check again') : null);
  more(file, el('h2', {}, 'One file to drag into the game'), el('p', { class: 'dim' }, 'For servers, and while you play.'), el('ol', { class: 'steps' }, stepPictures().map(([pic, ...text]) => el('li', {}, pic, el('div', {}, text)))), first());
  const pic = marks().length ? el('div', { class: 'panel where3' }, el('h2', {}, gone ? 'Here is room for the computer' : 'This is the computer'), stage(() => {})) : null, wires = wiring(W), ways = p.way === 'direct' ? [direct, file] : [file, direct];
  swap(main, el('div', { class: 'wrap' }, el('h1', {}, `Put the autopilot into ${W.name}`), el('div', { class: 'panel say so' }, lamp({ good: 'green', careful: 'yellow', bad: 'red' }[W.verdict.level] || 'yellow'), el('span', { class: 'grow' }, el('b', {}, W.verdict.title + '. '), W.verdict.level === 'bad' ? 'It did not pass its checks. Install it only to try things out.' : W.verdict.text), el('button', { class: 'quiet', onclick: () => go(3) }, 'See the test flights')),
    W.verdict.level === 'careful' && W.findings.some(f => f.level !== 'info') ? el('div', { class: 'panel' }, el('h2', {}, 'Read this before the first flight'), W.findings.filter(f => f.level !== 'info').map(f => el('div', { class: 'say' }, lamp(f.level === 'error' || f.light === 'red' ? 'red' : 'yellow'), el('div', {}, f.title ? el('b', {}, f.title + ': ') : null, f.text, f.fix ? el('div', { class: 'fix' }, f.fix) : null)))) : null,
    gone ? el('div', { class: 'panel say so', role: 'alert' }, lamp('red'), el('span', {}, el('b', {}, 'There is no computer in it yet. '), V.cards.find(c => c.key === 'computer')?.fix)) : null, el('div', { class: 'ways' }, el('div', {}, ways[0]), el('div', {}, pic, ways[1])), wires && el('br'), wires));
  if (pic) requestAnimationFrame(() => { const m = marks()[0]; if (m) show(m.at); });      // (he may have gone on already)
  if (gone) foot({ light: 'red', text: 'The computer comes first: build it in, save, and come back.' }, changed(), ['Get the file', get]); else if (p.way === 'direct') foot({ light: 'green', text: 'Your world is closed, so I can do it for you.' }, ['Install', put], ['Get the file', get]); else foot({ text: 'One file, then four small steps in the game.' }, ['Get the file', get], ['Save it in a folder and show me', save]);
}
// what the player meets in the game the first time
const CHECK = 'park on flat ground with free space ahead, engines with fuel. The plane pushes for a moment and moves its flaps. Look at it from outside and tap what you see: a wrong answer can crash it.', ROOM = 'leave 15 blocks free on every side. On the first flight it climbs 3 blocks and makes small test movements for about 30 seconds: let it finish.';
const first = () => el('p', {}, el('b', {}, 'Then, once: '), S.tune?.program === 'both' ? CHECK + ' Then stand on your landing pad and tap SAVE LANDING PAD. For the first takeoff ' + ROOM : wing() && S.tune?.program !== 'hover' ? CHECK + ' Then stand at the start of your runway, looking along it, and tap + RUNWAY HERE.' : ROOM);
function done(box, r) {
  swap(box, el('div', { class: 'verdict' }, lamp('green'), el('h2', {}, 'Installed')), el('p', {}, 'Open the world and switch the computer on. The autopilot starts by itself.'), first(), el('p', {}, 'Make the first flight over open, flat land.'), r.backup ? el('p', { class: 'small dim' }, 'Backup: ' + r.backup) : null);
  foot({ light: 'green', text: 'Installed. Open the world and switch the computer on.' }, ['After the first flight', () => go(5)], r.backup && ['Put it back', async () => { if (!await ask('Put everything back?', el('p', {}, 'The computer becomes as it was before the install.'), 'Put it back')) return; await api('undo', { backup: r.backup }); toast('The computer is as it was before.', true); go(4); }]);
}

// ---------------------------------------------------------------- 6 after flying: every flight with its debriefing and its replay
let flying = null, reading = 0;
const again = c => { if (c.style) S.settings.style = Math.max(-2, Math.min(2, (S.settings.style || 0) + c.style)); if (c.dVapp) S.settings.dVapp = c.dVapp; toast('Changed. Now the test flights again, then install it.', true); S.optionsOpen = true; go(3); };
function after() {
  const A = S.after, file = el('input', { type: 'file', multiple: true, accept: '.csv,.txt,.old', hidden: true, onchange: guard(() => readAfter([...file.files])) }), W = S.view, own = W?.source.kind === 'sublevel' && W.computer != null, plane = !W || W.kind === 'plane' || W.kind === 'unknown';
  const top = el('div', { class: 'panel' }, el('h1', {}, 'After flying'), el('p', {}, 'The autopilot writes down how it flew. I show you every flight again, tell you what was good and say what to change.'), el('div', { class: 'row' }, own ? el('button', { class: 'go', onclick: guard(() => readAfter()) }, `Read computer ${W.computer} of ${title(W.source)}`) : null, el('button', { class: own ? null : 'go', onclick: () => file.click() }, 'Choose files'), file, A ? null : el('button', { class: 'quiet', onclick: guard(() => readAfter(null, true)) }, 'Show me an example')),
    el('p', { class: 'small dim gap' }, 'On a server: ask its owner for these files and drop them on this page. They lie in the world folder in computercraft/computer/ and the number of your computer (type id on it): ' + (plane ? 'log.csv (and log.old), logbook.txt, airports.txt, lperf.txt and fms_learn.txt' : '') + (W ? '' : ' (from a plane), or ') + (!W || !plane ? 'hover_log.txt, hover_tune.txt and hover_cfg.txt' : '') + (W ? '.' : ' (from everything else).')), W ? null : el('p', { class: 'small dim' }, 'Open the aircraft in step 1 first: then I remember its flights and show whether it gets better.'));
  if (!A) { swap(main, el('div', { class: 'wrap' }, top)); if (S.open) known(); return; }
  const L = A.flights || [], T = A.trend && trends(A.trend, id => { const r = L.find(q => q.id === id); if (r) guard(watch)(r); }), miss = L.length && L.some(r => r.kind === 'plane') && A.read && !A.airports;
  swap(main, el('div', { class: 'wrap' }, top, A.example ? el('div', { class: 'panel gap row' }, el('span', { class: 'grow' }, 'These are examples made of numbers, not flights of your aircraft.'), el('button', { class: 'quiet', onclick: () => { S.after = S.flown = null; after(); } }, 'Hide them')) : null, L.length ? el('section', { class: 'panel gap' }, el('div', { class: 'row' }, el('h2', { class: 'grow' }, L.length > 1 ? `${L.length} flights` : 'The flight'), A.remembered && S.open ? el('button', { class: 'quiet', onclick: guard(forget) }, 'Forget these flights') : null), miss ? el('p', { class: 'dim small' }, 'Without airports.txt I do not know the names and places of your runways. I work them out from the landings.') : null, flightList(L, guard(watch))) : null,
    T ? el('section', { class: 'panel gap' }, el('h2', {}, 'Is it getting better?'), T) : null,
    A.advice?.length ? el('div', { class: 'ways gap' }, el('div', { class: 'panel' }, el('h2', {}, 'What I noticed'), A.advice.map(a => el('div', { class: 'say' }, lamp(a.light), el('div', {}, a.text, a.change && S.view ? el('div', {}, el('button', { onclick: () => again(a.change) }, 'Change it and fly the tests again')) : null)))),
      A.facts.length ? el('div', { class: 'panel' }, el('h2', {}, 'Compared with my numbers'), el('table', {}, el('thead', {}, el('tr', {}, ['', 'Flown', A.facts.some(f => f.expected != null) ? 'I had expected' : ''].map(h => el('th', {}, h)))), el('tbody', {}, A.facts.map(f => el('tr', {}, el('td', {}, f.name), el('td', {}, f.value), el('td', { class: 'dim' }, f.expected ?? '')))))) : null) : null));
}
async function known() {      // the flights of this aircraft that were read before
  const open_ = S.open; let r; try { r = await api('flights', { open: open_ }); } catch { return; } if (S.step !== 5 || S.open !== open_ || S.after || !r.flights.length) return; S.after = { ...r, advice: [], facts: [] }; S.flown = null; after();
}
async function forget() { if (!await ask('Forget these flights?', el('p', {}, 'I delete what I remember about the flights of this aircraft. The files on its computer stay. This cannot be undone.'), 'Forget them')) return; await api('forget', { open: S.open, yes: true }); S.after = null; S.flown = null; toast('Forgotten.', true); go(5); }
function send(f, on) {      // a recording can be hundreds of megabytes: it goes to the program as it is, never through the memory of this page
  return new Promise((ok, no) => { const x = new XMLHttpRequest(); x.open('POST', 'uplog'); x.responseType = 'json'; x.setRequestHeader('Content-Type', 'application/octet-stream'); x.setRequestHeader('X-Name', encodeURIComponent(f.name)); x.upload.onprogress = e => e.lengthComputable && on(e.loaded); x.onload = () => x.status === 200 ? ok(x.response) : no(new Error(x.response?.error || 'That did not work.')); x.onerror = () => no(new Error('This file could not be read. Is Protopilot still running?')); x.send(f); });
}
async function readAfter(files, example) {
  if (files && !files.length) return; const me = ++reading, q = {}; if (S.step !== 5) go(5); flying?.close(); flying = null; main.className = ''; let job = null; const bar_ = el('progress', { max: 1, value: 0 }), text = el('p', {}, 'Reading ...'), stop = el('button', { class: 'quiet', onclick: () => { reading++; if (job) api('stop', { job }).catch(() => {}); after(); } }, 'Stop'); swap(main, el('div', { class: 'wrap' }, el('div', { class: 'panel' }, text, bar_, el('br'), stop)));
  const gone = () => me !== reading || S.step !== 5;
  try {
    if (files) { const L = files.slice(0, 20), all = L.reduce((a, f) => a + f.size, 0) || 1; let was = 0; q.up = []; for (const f of L) { text.textContent = `Copying ${f.name} ...`; const a = await send(f, n => { bar_.value = 0.3 * (was + n) / all; }); if (gone()) return; was += f.size; if (a.up) q.up.push(a.up); } if (!q.up.length) throw new Error('These are not files of the autopilot. It writes log.csv, logbook.txt and hover_log.txt.'); }
    if (S.open) q.open = S.open; if (S.tune?.view) q.tuned = S.tune.job; const from = files ? 0.3 : 0; job = (await api(example ? 'example' : 'after', q)).job; const a = await follow(job, e => { if (e.ev === 'progress' && !gone()) { text.textContent = e.text; if (e.share != null) bar_.value = from + (1 - from) * e.share; } }, gone);
    if (a) { S.after = { ...a.result, example }; S.flown = job; go(5); }
  } catch (e) { if (!gone()) after(); throw e; }
}
function blocks(r) {      // the aircraft that is open, if this can be the one that flew
  const V = S.view; if (!V?.scene || !V.forward) return null; const s = V.scene.size, x = V.forward === 'east' || V.forward === 'west', size = [x ? s[2] : s[0], x ? s[0] : s[2]], L = r.size?.length; if (L && Math.abs(L / size[1] - 1) > 0.2) return null; return { scene: V.scene, forward: V.forward, centre: V.com ? local(V.com) : null, size };
}
async function watch(r) {
  const me = ++reading, a = await api('flight', { id: r.id, job: S.flown || undefined, open: S.open || undefined }); if (me !== reading || S.step !== 5) return; flying?.close(); const B = blocks(r), P = flying = new Replay(a.data, a.report, { blocks: B, size: B?.size }), L = S.after.flights, i = L.findIndex(q => q.id === r.id), to = (n, text, label) => el('button', { disabled: !L[n], 'aria-label': label, title: label, onclick: guard(() => watch(L[n])) }, text);
  main.className = 'full'; swap(main, el('div', { class: 'flightpage' }, el('div', { class: 'flighthead' }, el('button', { onclick: () => go(5) }, '‹ All flights'), el('div', { class: 'who' }, el('h1', {}, r.name), el('div', { class: 'dim small' }, facts(r))), to(i + 1, '‹ Older', 'The flight before this one'), to(i - 1, 'Newer ›', 'The flight after this one'),
    el('button', { title: 'One file with the replay and the debriefing. It opens in every browser and does not tell where in the world you flew.', onclick: guard(async () => { const e = await api('export', { id: r.id, job: S.flown || undefined, open: S.open || undefined }), l = el('a', { href: e.get, download: e.name }); document.body.append(l); l.click(); l.remove(); toast(`Saved: ${e.name} (${e.kb} KB). Look in your downloads folder.`, true); }) }, 'Save to share')),
    P.middle, el('div', { class: 'sidebar' }, P.side, el('div', { class: 'debriefbox' }, debriefing(a.report, u => P.show(u), S.view && !S.after.example ? again : null))))); main.focus({ preventScroll: true });
}

// ---------------------------------------------------------------- start
let over = 0; const drop = v => $('#drop').className = v ? 'show' : '';
addEventListener('dragenter', e => { e.preventDefault(); over++; drop(true); }); addEventListener('dragleave', () => { if (--over <= 0) { over = 0; drop(false); } }); addEventListener('dragover', e => e.preventDefault());
addEventListener('drop', e => { e.preventDefault(); over = 0; drop(false); const F = [...e.dataTransfer.files], t = e.dataTransfer.getData('text/plain'); if (F.length) guard(take)(F); else if (CURVE.test(t)) guard(airText)(t); });
addEventListener('paste', e => { if (/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) return; const F = [...e.clipboardData.files], t = e.clipboardData.getData('text/plain'); if (F.length) guard(take)(F); else if (CURVE.test(t)) guard(airText)(t); });
addEventListener('keydown', e => { if (e.altKey && e.key >= '1' && e.key <= '6') { e.preventDefault(); go(Number(e.key) - 1); } });
$('#landButton').onclick = guard(land);
$('#manual').onclick = () => window.open('manual.html', '_blank', 'noopener');
$('#light').onclick = () => { setTheme(light() ? 'dark' : 'light'); api('prefs', { theme: light() ? 'light' : 'dark' }).catch(() => {}); };
$('#quit').onclick = guard(async () => { if (!await ask('End Protopilot?', el('p', {}, 'Your corrections are kept.'), 'End it')) return; await api('quit'); document.body.replaceChildren(el('div', { class: 'empty' }, el('h1', {}, 'Protopilot has ended'), el('p', {}, 'You can close this window.'))); });
// the program was closed while its page is still open
addEventListener('gone', () => { const g = $('#gone'); if (g.hidden) { g.hidden = false; g.querySelector('button').focus(); } });
$('#gone button').onclick = async () => { try { await api('prefs'); $('#gone').hidden = true; } catch {} };
async function begin() { let a; try { a = await api('places'); } catch (e) { return trouble('I could not look for Minecraft', e.message, begin); } S.places = a.places; S.presets = a.presets; S.pace = a.pace; setTimeout(airs, 400); if (S.step !== 0) return; if (await goOn()) return; if (S.step !== 0) return; choose(); if (!S.list && !S.view) await latest(); }
addEventListener('pagehide', keep);
bar(); go(0); guard(begin)();
globalThis.PP = { S, land, map: () => shown?.map, landJob: () => shown?.job, go, list, open, doAll, reread, runTune, readAfter, watch, view: () => view3, flying: () => flying };      // for the tests of the page
