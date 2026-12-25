// node tests/shots.mjs OUTDIR [dark|light] [WxH] : a picture of every page, to look at. Needs Chromium.
import { spawn } from 'node:child_process'; import { mkdtempSync, rmSync, readFileSync, mkdirSync } from 'node:fs'; import { join, dirname } from 'node:path'; import { fileURLToPath } from 'node:url'; import { tmpdir } from 'node:os'; import { atEnd, browser, sleep } from './browser.mjs';
const app = join(dirname(fileURLToPath(import.meta.url)), '..'), out = process.argv[2], theme = process.argv[3] || 'dark', [W, H] = (process.argv[4] || '1360x860').split('x').map(Number); mkdirSync(out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'pp-data-')), py = spawn('python3', [join(app, 'protopilot_app.py'), '--no-browser'], { env: { ...process.env, PROTOPILOT_DATA: data } });
atEnd(() => { py.kill('SIGKILL'); rmSync(data, { recursive: true, force: true, maxRetries: 5 }); });
const url = await new Promise((ok, no) => { let t = ''; py.stdout.on('data', d => { t += d; const m = t.match(/http:\S+/); if (m) ok(m[0]); }); py.on('exit', () => no(new Error(t))); });
const b = await browser(url, W, H), shot = async n => { await sleep(450); await b.shot(join(out, `${theme}-${n}.png`)); };
await b.until('PP.S.places'); await b.run(`document.documentElement.dataset.theme = '${theme}'`); await b.until('PP.S.list?.sorted', 30000).catch(() => 0); await shot('1-choose');
const f = join(app, 'tests/data/Scout Helicopter.nbt');
await b.run(`(() => { const t = new DataTransfer(); t.items.add(new File([Uint8Array.from(atob(${JSON.stringify(readFileSync(f).toString('base64'))}), c => c.charCodeAt(0))], 'Scout Helicopter.nbt')); for (const e of ['dragenter', 'drop']) document.body.dispatchEvent(new DragEvent(e, { dataTransfer: t, bubbles: true, cancelable: true })); })()`);
await b.until('PP.S.step === 1 && PP.view()'); await shot('2-look'); await b.run('PP.go(2)'); await shot('3-fly');
await b.run('PP.go(3)'); await shot('4-tune'); await b.run('PP.runTune()'); await b.until('PP.S.tune?.view', 60000); await shot('4-tuned'); await b.run('PP.go(4)'); await shot('5-install');
await b.run('PP.go(5)'); await shot('6-after'); await b.run(`[...document.querySelectorAll('button')].find(q => q.textContent.trim().startsWith('Show me an example')).click()`); await b.until('PP.S.after?.flights.length === 6', 20000); await shot('6-flights');
await b.run('document.querySelectorAll(".flight")[5].click()'); await b.until('PP.flying()?.drawn > 0', 10000); await b.run('PP.flying().seek(60)'); await shot('6-replay');
await b.run(`document.querySelector('#landButton').click()`); await sleep(500); await shot('7-land'); console.log('done', b.errors); await b.close(); process.exit(0);
