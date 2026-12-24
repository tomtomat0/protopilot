// Dark or light: as the computer has it, or as the player chose. The colours are in theme.css; drawings ask for them here.
let known = {}; const wait = new Set(), sys = globalThis.matchMedia?.('(prefers-color-scheme: light)');
const root = () => globalThis.document?.documentElement;
export const light = () => { const t = root()?.dataset.theme; return t ? t === 'light' : !!sys?.matches; };
export function tone(name) { if (!(name in known)) known[name] = root() ? getComputedStyle(root()).getPropertyValue('--' + name).trim() : ''; return known[name] || '#808080'; }
function changed() { known = {}; for (const f of [...wait]) f(); }
export function onTheme(f) { wait.add(f); return () => wait.delete(f); }
export function setTheme(t) { if (t) root().dataset.theme = t; else delete root().dataset.theme; changed(); }
sys?.addEventListener?.('change', changed);
let made = null, from = null;
// all colours of the replay at once
export function colours() {
  if (made && from === known) return made; from = known; const phase = {}; for (const k of ['climb', 'cruise', 'descent', 'approach', 'flare', 'ground', 'hand']) phase[k] = tone('p-' + k);
  const w = {}; for (const k of ['far', 'high', 'land', 'grid', 'tar', 'mark', 'aim', 'shade', 'sun']) w[k] = tone('w-' + k); return made = { ...w, phase, ramp: tone('heat').split(/\s+/) };
}
