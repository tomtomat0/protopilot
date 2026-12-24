// Drives a headless Chromium over its debugging port, with nothing but node 22.   import { browser } from './browser.mjs'
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, existsSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
export const chrome = [process.env.PP_CHROME, '/usr/bin/chromium', '/usr/bin/google-chrome', '/usr/bin/chromium-browser'].find(p => p && existsSync(p));
export const sleep = ms => new Promise(r => setTimeout(r, ms));
// what must be cleaned up however the test ends: also after an error, Ctrl+C or a time limit (a profile has 145 MB and /tmp is often memory)
const ends = new Set(); export const atEnd = f => { ends.add(f); return () => ends.delete(f); };
process.on('exit', () => { for (const f of ends) try { f(); } catch {} }); for (const q of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(q, () => process.exit(1));
export async function browser(url, W = 1280, H = 800, flags = []) {
  const dir = mkdtempSync(join(tmpdir(), 'pp-chrome-')), p = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', '--user-data-dir=' + dir, `--window-size=${W},${H}`, '--no-first-run', ...flags, '--use-angle=swiftshader', '--enable-unsafe-swiftshader', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = atEnd(() => { p.kill('SIGKILL'); rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 }); });
  const ws = await new Promise((ok, no) => { let t = ''; p.stderr.on('data', d => { t += d; const m = t.match(/ws:\/\/127\.0\.0\.1:(\d+)\//); if (m) ok(m[1]); }); p.on('exit', () => no(new Error(t))); });
  const tab = (await (await fetch(`http://127.0.0.1:${ws}/json/list`)).json()).find(t => t.type === 'page'), s = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => s.onopen = r);
  let n = 0; const wait = new Map(), errors = [];
  s.onmessage = e => { const m = JSON.parse(e.data); if (m.id) { const [ok, no] = wait.get(m.id); wait.delete(m.id); m.error ? no(new Error(m.error.message)) : ok(m.result); } else if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); else if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') errors.push(m.params.args.map(a => a.description || a.value).join(' ')); else if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') errors.push(m.params.entry.text + ' ' + (m.params.entry.url || '')); };
  const send = (method, params = {}) => new Promise((ok, no) => { wait.set(++n, [ok, no]); s.send(JSON.stringify({ id: n, method, params })); });
  await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable'); await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false }); await send('Page.navigate', { url });
  const run = async f => { const r = await send('Runtime.evaluate', { expression: typeof f === 'string' ? f : `(${f})()`, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  return {
    errors, run, send, size: (width, height) => send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false }),
    until: async (f, ms = 30000) => { for (const t = Date.now(); Date.now() - t < ms; await sleep(100)) try { if (await run(f)) return true; } catch (e) { if (!/is not defined|reading|context/.test(e.message)) throw e; } throw new Error('not in time: ' + f + '\n' + errors.join('\n')); },
    shot: async file => writeFileSync(file, Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64')),
    click: async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mousePressed' ? 1 : 0, clickCount: 1 }); },
    key: async (key, code = key, extra = {}) => { for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key, code, ...extra }); },
    close: async () => { s.close(); p.kill(); await new Promise(r => p.exitCode != null ? r() : p.on('exit', r)); await sleep(200); try { rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); gone(); } catch {} },
  };
}
