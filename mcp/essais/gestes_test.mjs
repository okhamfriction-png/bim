// Les mêmes règles sur le bureau : node mcp/essais/gestes_test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { applyGesture, pieces, whole } from '../../bureau/src/lib/gestes.js';

const tidy = (l) => l.map((x) => JSON.stringify(Object.fromEntries(Object.entries(x).sort()))).sort();
const cases = JSON.parse(readFileSync(new URL('./gestes.json', import.meta.url)));
for (const c of cases) assert.deepEqual(tidy(applyGesture(c.items, c.geste)), tidy(c.attendu), c.nom);
for (const ev of [
  { t: 'Soirée', l: '', d: '2026-12-18', s: 1200, f: '2026-12-19', e: 0 },
  { t: 'Congés', l: '', j: true, d: '2026-12-18', s: 0, f: '2026-12-20', e: 0 },
]) for (const x of pieces(ev, {})) assert.deepEqual(whole(x), ev);
console.log(`${cases.length} gestes : OK`);
