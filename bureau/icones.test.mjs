// Une icône dit de quoi il s'agit : mêmes cas que test/icones_test.dart (mcp/essais/icones.json).
// node --test bureau/icones.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, writeFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'vite';
import { LOOKS, GLYPHS, RULES } from './src/lib/icones.js';

const ici = dirname(fileURLToPath(import.meta.url));
const tmp = mkdtempSync(join(tmpdir(), 'bim-'));
globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
globalThis.document = globalThis.window = { addEventListener() {} };
globalThis.setInterval = () => 0; // pas de synchro qui tourne pendant l'essai
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true }, build: { ssr: true, write: false,
  rollupOptions: { input: { types: join(ici, 'src/lib/types.js') }, output: { entryFileNames: '[name].mjs', chunkFileNames: '[name].mjs' } } } }));
for (const f of output) if (f.code) { mkdirSync(dirname(join(tmp, f.fileName)), { recursive: true }); writeFileSync(join(tmp, f.fileName), f.code); }
const T = await import(pathToFileURL(join(tmp, 'types.mjs')));
rmSync(tmp, { recursive: true });

const j = JSON.parse(readFileSync(join(ici, '../mcp/essais/icones.json'), 'utf8'));
for (const [titre, k] of Object.entries(j.titres)) test(`« ${titre} » → ${k}`, () => assert.equal(T.guessLook(titre), k));
for (const [nom, t, k] of j.taches) test(`une tâche, ${nom} → ${k}`, () => assert.equal(T.lookOf(t), k));
test('un rappel, un événement, un bloc : leur genre, sinon leur nom', () => {
  for (const [e, k] of j.rappels) assert.equal(T.reminderLook(e), k);
  for (const [titre, k] of j.evenements) assert.equal(T.eventLook(titre), k);
  for (const [nom, k] of j.blocs) assert.equal(T.blockLook(nom), k);
});

test('chaque type, chaque genre et chaque règle a son icône', () => {
  for (const k of [...Object.keys(T.TYPES), ...Object.values(T.GENRES).map((g) => g.look), ...RULES.map(([k]) => k)]) assert.ok(LOOKS[k], k);
});
test('les mêmes sujets et les mêmes règles que lib/icones.dart (sinon : python3 bin/icones.py)', () => {
  const dart = readFileSync(join(ici, '../lib/icones.dart'), 'utf8');
  const sujets = [...dart.matchAll(/^ {2}'(\w+)': \((?:'([^']+)'|"([^"]+)"), (?:Bim)?Icon/gm)].map((m) => [m[1], m[2] ?? m[3]]);
  assert.deepEqual(sujets, Object.entries(LOOKS).map(([k, l]) => [k, l.name]));
  assert.deepEqual([...dart.matchAll(/^ {2}\('(\w+)', r'/gm)].map((m) => m[1]), RULES.map(([k]) => k));
});
test('le bureau : que des icônes qui existent, plus aucun émoji', () => {
  const emoji = /[\u{1F000}-\u{1FAFF}\u231A-\u23F3\u2600-\u26FF\u2705\u270F\u2B50]/u;
  const dir = join(ici, 'src/lib');
  for (const f of [...readdirSync(dir).filter((f) => f.endsWith('.svelte')).map((f) => join(dir, f)), join(ici, 'src/App.svelte')]) {
    const s = readFileSync(f, 'utf8');
    for (const [, k] of s.matchAll(/<(?:Icone|Pastille) k="(\w+)"/g)) assert.ok(LOOKS[k] ?? GLYPHS[k], `${f} : ${k}`);
    s.split('\n').forEach((l, i) => assert.ok(!emoji.test(l), `${f}:${i + 1} ${l.trim()}`));
  }
});
