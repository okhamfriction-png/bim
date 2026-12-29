// Les statistiques, au bureau : node --test bureau/stats.test.mjs
// Les mêmes cas que sur le téléphone (test/stats_test.dart), sur le vrai store compilé en mémoire.
import test from 'node:test';
import assert from 'node:assert/strict';
import { writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'vite';

const ici = dirname(fileURLToPath(import.meta.url));
const tmp = mkdtempSync(join(tmpdir(), 'bim-'));
globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
globalThis.document = globalThis.window = { addEventListener() {} };
globalThis.setInterval = () => 0;
const lib = (f) => JSON.stringify(join(ici, 'src/lib', f));
writeFileSync(join(tmp, 'entree.js'), ['store.svelte.js', 'stats.js'].map((f) => `export * from ${lib(f)};`).join('\n'));
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true },
  build: { ssr: join(tmp, 'entree.js'), write: false } }));
writeFileSync(join(tmp, 'store.mjs'), output[0].code);
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
rmSync(tmp, { recursive: true });

const lundi = S.mondayOf(new Date()); // la semaine en cours
const jour = (semaines, j) => S.addDays(lundi, 7 * semaines + j);
const midi = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12).getTime();
let ident = 0;
const tache = (title, domain, meta, plus = {}) => ({ id: 't' + ident++, title, domain, status: 'todo', priority: 2, rank: ident, createdAt: 0, updatedAt: 0, meta, ...plus });
const faite = (title, d, { cat = 'Personnel', type, points } = {}) =>
  tache(title, cat, { ...(type && { type }), ...(points != null && { points }) }, { status: 'done', doneAt: midi(d), createdAt: midi(d) });
const revient = (title, jours, depuis, faits, cat = 'Contenu') =>
  tache(title, cat, { repete: 'jours', jours, depuis: S.ymd(depuis), faits: faits.map(S.ymd) });
const pose = (...tasks) => { S.app.doc = { version: 2, tasks, schedule: { anchor: S.ymd(jour(-1, 0)), nameA: 'Avec enfants', nameB: 'Sans enfants' } }; };
const debuts = (l) => l.map((w) => S.ymd(w.from));

test('elle s’ouvre sur la semaine dernière, jamais sur celle en cours', () => {
  pose(faite('Ranger', jour(-3, 2)), faite('Drague', jour(-1, 1), { type: 'drague', points: 5 }), faite('Trier', jour(0, 0)));
  const s = S.stats();
  assert.equal(S.ymd(s.pick().from), S.ymd(jour(-1, 0)));
  assert.deepEqual(debuts(s.weeks()), [jour(-3, 0), jour(-2, 0), jour(-1, 0)].map(S.ymd));
  assert.deepEqual([s.points(s.pick()), s.byFamily(s.pick())], [5, { drague: 5 }]);
  assert.equal(S.ymd(s.pick({ at: jour(4, 0) }).from), S.ymd(jour(-1, 0)));
});

test('les semaines avec et sans les enfants se filtrent et se comparent entre elles', () => {
  pose(...[1, 2, 3, 4].map((i) => faite(`Tâche ${i}`, jour(-i, 1), { points: i })));
  const s = S.stats();
  assert.deepEqual(debuts(s.weeks('avec')), [jour(-3, 0), jour(-1, 0)].map(S.ymd));
  assert.deepEqual(debuts(s.weeks('sans')), [jour(-4, 0), jour(-2, 0)].map(S.ymd));
  assert.equal(S.ymd(s.pick({ sort: 'sans' }).from), S.ymd(jour(-2, 0)));
  const r = s.refs(s.pick());
  assert.deepEqual(debuts([r.before, r.same]), [jour(-2, 0), jour(-3, 0)].map(S.ymd));
  assert.equal(s.refs(s.pick(), 'avec').before, null);
  assert.deepEqual(s.level('avec'), { avg: 2, best: 3 });
  assert.deepEqual(s.refs(s.weeks()[0]), { before: null, same: null });
});

test('fait ou pas : seulement ce qui était attendu, et une installation ne compte pas', () => {
  pose(revient('Story du jour', [1, 2, 3, 4, 5, 6, 7], jour(-1, 2), [jour(-1, 2), jour(-1, 4)]),
    faite('Vérifier le montage', jour(-1, 3), { cat: 'Contenu' }), faite('Installer Bim', jour(-1, 3)));
  const s = S.stats(), t = s.tally(s.pick());
  assert.deepEqual([t.full, t.part, t.missed, t.all], [3, 0, 3, 6]);
  assert.deepEqual(t.byCat, { Contenu: 3 });
  assert.deepEqual(t.once.map((e) => e.task.title), ['Vérifier le montage']);
  const [r] = t.rituals;
  assert.deepEqual([r.held, r.due, r.days[S.ymd(jour(-1, 3))], r.days[S.ymd(jour(-1, 1))]], [2, 5, 'missed', undefined]);
  assert.equal(s.tally(s.pick(), { family: 'montage' }).all, 1);
  assert.equal(s.tally(s.pick(), { family: 'video' }).missed, 3);
});

test('chaque tâche a son genre', () => {
  const l = [['Micro-trottoir du jour', 'Contenu', 'micro', 'micro'], ['Story + prospects', 'Contenu', 'video', 'video'],
    ['Impro de rue · Vlog', 'Contenu', 'video', 'video'], ['Impro du mardi', 'Destiny', '', 'destiny'], ['Promo Destiny', 'Contenu', '', 'destiny'],
    ['Trier la sortie', 'Contenu', '', 'montage'], ['Relance pro', 'Mission', '', 'mission'], ['Compliment', 'Mission', 'drague', 'drague'],
    ['Étendre le linge', 'Personnel', '', 'reste']];
  for (const [title, cat, type, genre] of l) assert.equal(S.familyOf(tache(title, cat, type ? { type } : {})), genre, title);
});

test('un mois est celui de la semaine regardée, et se partage entre les deux sortes', () => {
  pose(...Array.from({ length: 9 }, (_, i) => faite(`Tâche ${i}`, jour(-i - 1, 1), { points: 2 })));
  const s = S.stats(), jeudi = jour(-5, 3);
  const m = s.pick({ month: true, at: jour(-5, 0) });
  assert.equal(S.ymd(m.from), S.ymd(new Date(jeudi.getFullYear(), jeudi.getMonth(), 1)));
  assert.equal(s.points(m, { sort: 'sans' }) + s.points(m, { sort: 'avec' }), s.points(m));
  assert.equal(s.byDay(m).length, new Date(jeudi.getFullYear(), jeudi.getMonth() + 1, 0).getDate());
  assert.equal(S.addDays(s.anchor(m), 3).getMonth(), jeudi.getMonth());
});
