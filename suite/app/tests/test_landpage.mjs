// node tests/test_landpage.mjs [folder for pictures] : a player's way through the map of the land, in a headless Chromium, on a made-up world. Needs Chromium.
import assert from 'node:assert/strict'; import { spawn, execFileSync } from 'node:child_process'; import { mkdtempSync, rmSync, readdirSync, existsSync } from 'node:fs'; import { join, dirname } from 'node:path'; import { tmpdir } from 'node:os'; import { fileURLToPath } from 'node:url'; import { atEnd, browser, chrome, sleep } from './browser.mjs';
if (!chrome) { console.log('SKIPPED: no Chromium'); process.exit(0); }
const app = join(dirname(fileURLToPath(import.meta.url)), '..'), home = mkdtempSync(join(tmpdir(), 'pp-land-')), pics = process.argv[2]; let py; atEnd(() => { py?.kill('SIGKILL'); rmSync(home, { recursive: true, force: true, maxRetries: 5 }); });
const world = join(home, '.minecraft/saves/My World'), pc = join(world, 'computercraft/computer/4'), data = join(home, 'data');
execFileSync('python3', ['-c', `
import sys, os, shutil
sys.path[:0] = [${JSON.stringify(app)}, ${JSON.stringify(join(app, 'tests'))}]
import landmade as made
from pathlib import Path
class L(made.Land):
    def ground(self, x, z):
        return 71 if 200 <= x < 300 and 100 <= z < 700 else made.Land.ground(self, x, z)
    def tree(self, x, z, g):
        return g != 71 and made.Land.tree(self, x, z, g)
g, w = made.instance(${JSON.stringify(home)}, L(), (0, 0, 14, 14))
os.rename(g, ${JSON.stringify(join(home, '.minecraft'))})
w = Path(${JSON.stringify(world)})
(w / 'session.lock').write_text('\\u2603', encoding='utf-8')
c = w / 'computercraft/computer/4'
c.mkdir(parents=True)
(c / 'fms.lua').write_text('x')
(c / 'aircraft.txt').write_text('mine')
(c / 'airports.txt').write_text('{["LAKE/36"]={x=250,z=690,crs=360,len=500,elev=71}}')
q = Path(${JSON.stringify(home)}) / '.minecraft/saves/New World'
q.mkdir()
(q / 'level.dat').write_bytes(b'x')
(q / 'region').mkdir()
(q / 'region' / 'r.0.0.mca').write_bytes(bytes(12288))
`], { env: { ...process.env, PROTOPILOT_DATA: data } });
py = spawn('python3', [join(app, 'protopilot_app.py'), '--no-browser'], { env: { ...process.env, HOME: home, XDG_DATA_HOME: join(home, 'share'), XDG_CONFIG_HOME: join(home, 'conf'), PROTOPILOT_DATA: data } });
const url = await new Promise((ok, no) => { let t = ''; py.stdout.on('data', d => { t += d; const m = t.match(/http:\S+/); if (m) ok(m[0]); }); py.stderr.on('data', d => t += d); py.on('exit', () => no(new Error(t))); });
let b, bad = 0; const step = async (name, f) => { try { await f(); console.log('ok   ', name); } catch (e) { bad++; console.log('FAIL ', name, '\n', e.message); } };
const button = t => b.run(`(() => { const q = [...document.querySelectorAll('button')].find(q => q.offsetParent && q.textContent.includes(${JSON.stringify(t)})); if (!q) throw new Error('no button ' + ${JSON.stringify(t)}); q.click(); })()`), side = () => b.run('document.querySelector(".landside").innerText'), pic = async n => { if (pics) await b.shot(join(pics, n + '.png')); };
try {
  b = await browser(url, 1360, 860); await b.until('PP.S.places');
  await step('open the page: a world is shown at once', async () => { await button('Map of the land'); await b.until('document.querySelector(".places button")', 20000); await button('My World'); await b.until('PP.map()?.ready', 20000); assert.match(await side(), /Highest ground:\s*Y 1\d\d/); await sleep(300); await pic('page'); });
  await step('the picture has land, water and unknown parts', async () => { const n = await b.run(`(() => { const c = PP.map().canvas, d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data, S = new Set(); for (let i = 0; i < d.length; i += 404) S.add(d[i] >> 4 | (d[i + 1] >> 4) << 4 | (d[i + 2] >> 4) << 8); return S.size; })()`); assert.ok(n > 25, n + ' colours'); });
  await step('hover shows the height', async () => { const [x, y] = await b.run('(() => { const m = PP.map(), r = m.canvas.getBoundingClientRect(), p = m.to(250.5, 400.5); return [r.left + p[0], r.top + p[1]]; })()'); await b.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }); await sleep(200); const t = await b.run('document.querySelector(".landmiddle .tip").textContent'); assert.match(t, /^X 2\d\d {2}Z (39|40)\d: ground (up to )?Y 7\d$/); });
  await step('keys and wheel', async () => { await b.run('PP.map().canvas.focus()'); const q = () => b.run('[PP.map().x, PP.map().scale]'), a = await q(); await b.key('ArrowRight', 'ArrowRight', { windowsVirtualKeyCode: 39 }); await b.send('Input.dispatchMouseEvent', { type: 'mouseWheel', x: 600, y: 400, deltaX: 0, deltaY: -200 }); await sleep(300); const c = await q(); assert.ok(c[0] > a[0] && c[1] > a[1], JSON.stringify([a, c])); });
  await step('make the map: the terrain line and the hills', async () => { await button('Make the map'); await b.until('/The map is ready/.test(document.querySelector(".landside").innerText)', 60000); const t = await side(); assert.match(t, /Good terrain line:\s*1\d0/); assert.match(t, /Landing on LAKE\/36/); assert.match(t, /Landing on LAKE\/18/); await sleep(300); await pic('ready'); });
  await step('one yellow button', async () => assert.equal(await b.run('[...document.querySelectorAll("#main .go")].filter(q => q.offsetParent).length'), 1));
  await step('put it on the computer: asked first, only this file', async () => { await button('Put it on the computer'); await b.until('document.querySelector("dialog[open]")', 8000); assert.ok(!existsSync(join(pc, 'heights.dat'))); await pic('ask'); await button('Put it there'); await b.until('/The map is on computer 4/.test(document.querySelector("#foot").innerText)', 10000); assert.deepEqual(readdirSync(pc).sort(), ['aircraft.txt', 'airports.txt', 'fms.lua', 'heights.dat']); });
  await step('a place for a runway', async () => { await b.run('PP.map().all()'); await b.run(`(() => { const i = document.querySelector('.landside input[type=number]'); i.value = 400; i.dispatchEvent(new Event('input')); })()`); await button('Find a place'); await b.until('document.querySelector(".landside .nr.green")', 60000); await b.run('document.querySelector(".landside .nr.green").closest("button").click()'); await sleep(500); assert.match(await side(), /Flat already|\d blocks to move/); assert.match(await side(), /Landing from the first end/); await pic('place'); });
  await step('a server: the file, and airports.txt by drag and drop', async () => {
    await button('My Server!'); await b.until('PP.map()?.info.kind === "server" && PP.map().ready', 20000).catch(async e => { throw new Error(e.message + ' ' + await b.run('document.querySelector("#main").innerText + [PP.map()?.busy, PP.map()?.want.length, PP.map()?.soon]')); }); assert.match(await side(), /airports\.txt/);
    await b.run(`(() => { const t = new DataTransfer(); t.items.add(new File(['{["SEA/09"]={x=100,z=300,crs=90,len=300,elev=80}}'], 'airports.txt')); for (const e of ['dragenter', 'drop']) document.body.dispatchEvent(new DragEvent(e, { bubbles: true, cancelable: true, dataTransfer: t })); })()`);
    await b.until('PP.map()?.strips.length === 1', 10000); await button('Make the map'); await b.until('/The map is ready/.test(document.querySelector(".landside").innerText)', 60000); assert.match(await side(), /Landing on SEA\/09/); assert.ok(!/Put it on the computer/.test(await side())); await button('Get the file'); await b.until('/downloads folder/.test(document.querySelector("#foot").innerText)', 8000); });
  await step('a world where nobody was: plain words', async () => { await button('New World'); await b.until('/Nothing is known here yet/.test(document.querySelector("#main").innerText)', 10000); assert.match(await b.run('document.querySelector("#main").innerText'), /Fly or walk there once with Distant Horizons on/); await pic('empty'); });
  await step('names for a screen reader, nothing undefined, fits', async () => { await button('My World'); await b.until('PP.map()?.ready', 20000); assert.deepEqual(await b.run('[...document.querySelectorAll("button, input, select, canvas")].filter(e => e.offsetParent && !e.closest("[aria-hidden]") && e.getAttribute("aria-hidden") !== "true" && !(e.getAttribute("aria-label") || e.textContent.trim() || e.closest("label"))).length'), 0); assert.doesNotMatch(await b.run('document.body.innerText'), /\b(null|undefined|NaN)\b/);
    for (const [w, h] of [[1360, 860], [1024, 600], [760, 900]]) { await b.size(w, h); await sleep(250); assert.ok(await b.run('document.documentElement.scrollWidth <= innerWidth'), w + ' wide'); assert.ok(await b.run('document.querySelector(".landmap").getBoundingClientRect().height > 300'), w + ': the map is too small'); } await pic('narrow'); await b.size(1360, 860); });
  await step('light and dark', async () => { const c = 'getComputedStyle(document.body).backgroundColor', a = await b.run(c); await b.run('document.querySelector("#light").click()'); await sleep(400); assert.notEqual(await b.run(c), a); await pic('dark'); });
  await step('and back to the steps', async () => { await b.run('PP.go(0)'); await sleep(300); assert.ok(await b.run('!PP.map() && !document.querySelector("#landButton").hasAttribute("aria-current")')); });
  await step('no errors in the console', () => assert.deepEqual(b.errors, []));
} finally { await b?.close(); py.kill(); await sleep(300); rmSync(home, { recursive: true, force: true }); }
console.log(bad ? bad + ' FAILED' : 'all OK'); process.exit(bad ? 1 : 0);
