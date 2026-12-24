// The drawings of the install steps, made of plain shapes.
import { el } from './lib.js';
function svg(...shapes) {
  const N = 'http://www.w3.org/2000/svg', s = document.createElementNS(N, 'svg'); s.setAttribute('viewBox', '0 0 120 76'); s.setAttribute('aria-hidden', 'true');
  for (const [tag, a, text] of shapes) { const e = document.createElementNS(N, tag); for (const k in a) e.setAttribute(k, a[k]); if (text) e.textContent = text; s.append(e); } return s;
}
const R = (x, y, width, height, fill, stroke = 'none', rx = 3) => ['rect', { x, y, width, height, fill, stroke, rx, 'stroke-width': 2 }], T = (x, y, text, fill = '#45d483', size = 9) => ['text', { x, y, fill, 'font-size': size, 'font-family': 'monospace' }, text], P = (d, stroke, fill = 'none') => ['path', { d, stroke, fill, 'stroke-width': 2.5, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }];
const screen = [R(22, 10, 76, 52, '#c9a227'), R(28, 16, 64, 40, '#05080c')];
export function stepPictures() {
  return [
    [svg(R(35, 6, 40, 52, '#1b2735', '#58b7ff'), T(43, 36, 'LUA', '#ffd23f', 13), P('M55 60v10m-6-5l6 6 6-6', '#58b7ff')), 'Press ', el('b', {}, 'Get the file'), '. You get protopilot.lua.'],
    [svg(R(40, 14, 40, 42, '#c9a227'), R(46, 20, 28, 20, '#05080c'), T(49, 33, '> _'), P('M94 60V34l9 9 6 0z', 'currentColor', 'currentColor')), 'In the game, right-click the ', el('b', {}, 'computer in the aircraft'), '. If a program runs on it, hold Ctrl+T until it stops.'],
    [svg(...screen, R(50, 26, 20, 25, '#1b2735', '#58b7ff'), P('M8 70c10-6 26-10 42-20m-9-1l9 1-3 9', '#ffd23f')), 'Drag the file from your folder onto the game window. Is there an old one? Answer ', el('code', {}, 'yes'), '.'],
    [svg(...screen, T(32, 30, '> protopilot', '#e8eef5', 8), T(32, 43, 'ready.', '#45d483', 8)), 'Type ', el('code', {}, 'protopilot'), ' and press Enter. It unpacks itself and starts the autopilot.'],
  ];
}
