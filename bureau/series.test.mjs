// Les séries et les rangs au bureau : node --test bureau/series.test.mjs
// Les mêmes cas que le téléphone (mcp/essais/series.json), sur le vrai store compilé en mémoire.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'vite';

const ici = dirname(fileURLToPath(import.meta.url));
const tmp = mkdtempSync(join(tmpdir(), 'bim-'));
globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
globalThis.document = globalThis.window = { addEventListener() {} };
globalThis.setInterval = () => 0; // pas de synchro qui tourne pendant l'essai
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true }, build: { ssr: true, write: false,
  rollupOptions: { input: { store: join(ici, 'src/lib/store.svelte.js'), series: join(ici, 'src/lib/series.js') },
    output: { entryFileNames: '[name].mjs', chunkFileNames: '[name].mjs' } } } }));
for (const f of output) if (f.code) { mkdirSync(dirname(join(tmp, f.fileName)), { recursive: true }); writeFileSync(join(tmp, f.fileName), f.code); }
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
const R = await import(pathToFileURL(join(tmp, 'series.mjs')));
rmSync(tmp, { recursive: true });

const j = JSON.parse(readFileSync(join(ici, '../mcp/essais/series.json'), 'utf8'));
const jours = (l = []) => new Set(l.flatMap((x) => {
  const [a, b = a] = x.split('..'), out = [];
  for (let d = S.dateOf(a); d <= S.dateOf(b); d = S.addDays(d, 1)) out.push(S.ymd(d));
  return out;
}));
for (const c of j.cas) test(c.nom, () => {
  const auj = S.dateOf(c.auj ?? j.auj), depuis = S.dateOf('2025-01-01');
  const faits = jours(c.faits), rates = jours(c.rates);
  const tenu = (d) => (faits.has(S.ymd(d)) ? true : rates.has(S.ymd(d)) ? false : null);
  const s = R.serieDe(auj, depuis, tenu);
  assert.deepEqual([s.jours, s.attend, R.recordDe(auj, depuis, s.jours, tenu)], c.attendu);
  assert.equal(R.RANGS[R.rangIndex(s.jours)]?.nom ?? null, c.rang);
});

test("les cinq cases Santé, la plus longue d'abord ; les tâches ont déjà leurs points", () => {
  const serie = (n) => Array.from({ length: n }, (_, i) => S.ymd(S.addDays(new Date(), -i - 1)));
  S.app.doc = {
    tasks: [{ id: 'chaque-jour', title: 'Chaque jour', domain: 'Contenu', status: 'todo', subs: [], createdAt: 1,
      meta: { repete: 'jours', jours: [1, 2, 3, 4, 5, 6, 7], depuis: '2026-01-01', faits: serie(15) } }],
    schedule: { events: serie(8).map((d, i) => ({ id: `s${i}`, sante: d, m: true, p: i < 3 || null })) },
  };
  assert.deepEqual(R.objectifs().map((o) => [o.id, o.jours, o.rang?.nom ?? null]),
    [['m', 8, 'Bronze'], ['p', 3, null], ['r', 0, null], ['l', 0, null], ['t', 0, null]]);
});
test('les mêmes rangs, aux mêmes jours, sur le téléphone et au bureau', () => {
  const dart = readFileSync(join(ici, '../lib/series.dart'), 'utf8');
  const l = [...dart.matchAll(/^ {2}Rang\((\d+), '([^']+)', '([^']+)', '[^']+', Icons\.(\w+)_rounded, Color\(0xFF(\w{6})\), Color\(0xFF(\w{6})\)\)/gm)]
    .map(([, n, nom, duree, icon, a, b]) => ({ jours: +n, nom, duree, icon, a: `#${a.toLowerCase()}`, b: `#${b.toLowerCase()}` }));
  assert.deepEqual(l, R.RANGS);
});
