// The start of the page that somebody saved to share: one flight, nothing else. See ppsuite/share.py.
import { el, $, icon, swap } from './lib.js';
import { Replay } from './replay.js';
import { debriefing, facts, mark } from './debrief.js';
import { light, setTheme } from './theme.js';

const { report, data } = JSON.parse($('#flight').textContent), replay = new Replay(data, report);
swap($('#main'), el('div', { class: 'flightpage' },
  el('div', { class: 'flighthead' }, mark(report.grade), el('div', { class: 'who' }, el('h1', {}, report.name), el('div', { class: 'dim small' }, facts(report))), el('button', { onclick: () => setTheme(light() ? 'dark' : 'light'), title: 'Light or dark', 'aria-label': 'Light or dark' }, icon('M10 2.5a7.5 7.5 0 1 0 0 15a7.5 7.5 0 0 0 0-15zM12.4 4v12M14.8 5.5v9'))),
  replay.middle, el('div', { class: 'sidebar' }, replay.side, el('div', { class: 'debriefbox' }, debriefing(report, u => replay.show(u)), el('p', { class: 'dim small' }, 'Flown and written down by Protopilot. This file needs no internet.')))));
globalThis.PP = { replay };
