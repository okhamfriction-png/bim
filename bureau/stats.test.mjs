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

test('elle s’ouvre sur la semaine en cours, puis remonte le temps', () => {
  pose(faite('Ranger', jour(-3, 2)), faite('Drague', jour(-1, 1), { type: 'drague', points: 5 }), faite('Trier', jour(0, 0)));
  const s = S.stats();
  assert.equal(S.ymd(s.pick().from), S.ymd(jour(0, 0)));
  assert.equal(s.pick().running, true);
  assert.deepEqual(debuts(s.weeks()), [-3, -2, -1, 0].map((i) => S.ymd(jour(i, 0))));
  assert.deepEqual(s.weeks().map((w) => S.whenOf(s, w)), ['Il y a 3 semaines', 'Il y a 2 semaines', 'Semaine dernière', 'Cette semaine']);
  const last = s.pick({ at: jour(-1, 0) });
  assert.deepEqual([s.points(last), s.byFamily(last)], [5, { drague: 5 }]);
  assert.equal(S.ymd(s.pick({ at: jour(4, 0) }).from), S.ymd(jour(0, 0)));
  pose();
  assert.equal(S.ymd(S.stats().pick().from), S.ymd(jour(0, 0)));
});

const n = ((new Date().getDay() + 6) % 7) + 1; // lundi 1, dimanche 7
test('une semaine en cours se compare au même jour, deux semaines finies en entier', () => {
  pose(...[0, 1, 2, 3, 4, 5, 6].flatMap((j) => [faite(`Avant ${j}`, jour(-1, j), { points: 2 }), faite(`Loin ${j}`, jour(-2, j), { points: 3 })]),
    faite('Ce matin', jour(0, n - 1), { points: 4 }));
  const s = S.stats(), f = s.fair(s.pick(), s.pick({ at: jour(-1, 0) }));
  assert.deepEqual([s.points(f.a), s.points(f.b), f.days], [4, 2 * n, n === 7 ? null : n]);
  const g = s.fair(s.pick({ at: jour(-1, 0) }), s.pick({ at: jour(-2, 0) }));
  assert.deepEqual([s.points(g.a), s.points(g.b), g.days], [14, 21, null]);
  assert.deepEqual(s.level(s.kidsOn(jour(0, 0)) ? 'avec' : 'sans'), { avg: 21, best: 21 });
});

test('celle d’en face : la semaine choisie, sinon la voisine, jamais la même', () => {
  pose(...[0, 1, 2, 3].map((i) => faite(`Tâche ${i}`, jour(-i, 0))));
  const s = S.stats();
  assert.deepEqual(debuts([s.rival(s.pick(), { at: jour(-3, 0) }), s.rival(s.pick()), s.rival(s.pick({ at: jour(-3, 0) }), { at: jour(-3, 0) })]),
    [-3, -1, -2].map((i) => S.ymd(jour(i, 0))));
  pose(faite('Seule', jour(0, 0)));
  assert.equal(S.stats().rival(S.stats().pick()), null);
});

test('la santé : les jours suivis seulement, et aujourd’hui une fois rempli', () => {
  pose(faite('Ancienne', jour(-2, 0)));
  const sante = (d, m) => ({ id: 'sante-' + S.ymd(d), date: '', start: 0, label: '', rappel: true, done: true, sante: S.ymd(d), ...m });
  S.app.doc.schedule.events = [sante(jour(-1, 2), { p: true, p2: true, m: true }), sante(jour(-1, 4), { p: true })];
  const s = S.stats(), h = s.health(s.pick({ at: jour(-1, 0) }));
  assert.deepEqual(h.days.p, [null, null, 2, 0, 1, 0, 0]);
  assert.deepEqual([h.held.p, h.held.m, h.held.r, h.due], [2, 1, 0, 5]);
  assert.equal(s.health(s.pick({ at: jour(-2, 0) })).due, 0);
  assert.equal(s.healthDays(s.pick()), n - 1);
  S.app.doc.schedule.events = [...S.app.doc.schedule.events, sante(jour(0, n - 1), { l: true })];
  assert.equal(s.healthDays(s.pick()), n);
  assert.equal(s.health(s.pick()).held.l, 1);
});

test('les semaines avec et sans les enfants se filtrent et se comparent entre elles', () => {
  pose(...[1, 2, 3, 4].map((i) => faite(`Tâche ${i}`, jour(-i, 1), { points: i })));
  const s = S.stats();
  assert.deepEqual(debuts(s.weeks('avec')), [jour(-3, 0), jour(-1, 0)].map(S.ymd));
  assert.deepEqual(debuts(s.weeks('sans')), [jour(-4, 0), jour(-2, 0), jour(0, 0)].map(S.ymd));
  assert.equal(S.ymd(s.pick({ sort: 'sans' }).from), S.ymd(jour(0, 0)));
  assert.equal(S.ymd(s.pick({ sort: 'avec' }).from), S.ymd(jour(-1, 0)));
  const last = s.pick({ at: jour(-1, 0) }), r = s.refs(last);
  assert.deepEqual(debuts([r.before, r.same]), [jour(-2, 0), jour(-3, 0)].map(S.ymd));
  assert.equal(s.refs(last, 'avec').before, null);
  assert.deepEqual(s.level('avec'), { avg: 2, best: 3 });
  assert.deepEqual(s.refs(s.weeks()[0]), { before: null, same: null });
});

test('fait ou pas : seulement ce qui était attendu, et une installation ne compte pas', () => {
  pose(revient('Story du jour', [1, 2, 3, 4, 5, 6, 7], jour(-1, 2), [jour(-1, 2), jour(-1, 4)]),
    faite('Vérifier le montage', jour(-1, 3), { cat: 'Contenu' }), faite('Installer Bim', jour(-1, 3)));
  const s = S.stats(), last = s.pick({ at: jour(-1, 0) }), t = s.tally(last);
  assert.deepEqual([t.full, t.part, t.missed, t.all], [3, 0, 3, 6]);
  assert.deepEqual(t.byCat, { Contenu: 3 });
  assert.deepEqual(t.once.map((e) => e.task.title), ['Vérifier le montage']);
  const [r] = t.rituals;
  assert.deepEqual([r.held, r.due, r.days[S.ymd(jour(-1, 3))], r.days[S.ymd(jour(-1, 1))]], [2, 5, 'missed', undefined]);
  assert.equal(s.tally(last, { family: 'montage' }).all, 1);
  assert.equal(s.tally(last, { family: 'video' }).missed, 3);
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

test('dix idées cochées, dix points ; rouverte ou décochée, plus aucun', () => {
  const now = new Date(), today = S.ymd(now);
  const story = tache('Story', 'Contenu', { repete: 'jours', jours: [1, 2, 3, 4, 5, 6, 7], depuis: today, formatIdees: 'story' });
  const scripts = tache('Écrire des scripts', 'Contenu', { formatIdees: 'montage' });
  pose(story, scripts);
  S.setCount(story, 10, now);
  S.setCount(scripts, 3, now);
  const somme = (t) => S.deliveries(t).reduce((n, [, u]) => n + u, 0);
  assert.deepEqual([somme(story), somme(scripts)], [10, 3]);
  assert.deepEqual(S.history(now, now).map((e) => e.points).sort((a, b) => a - b), [3, 10]);
  S.toggleDone(story);
  S.toggleDone(scripts);
  assert.deepEqual([somme(story), somme(scripts)], [0, 0]);
  S.toggleDone(scripts);
  assert.equal(somme(scripts), 1);
  story.meta.compte = 'stories';
  assert.deepEqual([S.countSay(story, 1), S.countSay(story, 10)], ['1 story', '10 stories']);
});
