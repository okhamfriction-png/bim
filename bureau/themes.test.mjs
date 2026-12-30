// Ce qui se prépare à l'avance, au bureau : node --test bureau/themes.test.mjs
// Les mêmes cas que sur le téléphone (test/themes_test.dart), sur le vrai store compilé en mémoire.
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
writeFileSync(join(tmp, 'entree.js'), ['store.svelte.js', 'themes.js', 'idees.js'].map((f) => `export * from ${lib(f)};`).join('\n'));
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true },
  build: { ssr: join(tmp, 'entree.js'), write: false } }));
writeFileSync(join(tmp, 'store.mjs'), output[0].code);
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
rmSync(tmp, { recursive: true });

const now = new Date();
const dans = (n) => S.addDays(now, n);
let ident = 0;
const pose = (...tasks) => { S.app.doc = { version: 2, tasks, schedule: {} }; return S.app.doc.tasks; };
const tache = (title, meta = {}, jours = [1, 2, 3, 4, 5, 6, 7]) => ({ id: 't' + ident++, title, status: 'todo', priority: 2, rank: ident, createdAt: 0,
  meta: { repete: 'jours', jours, depuis: '2026-12-01', ...meta } });
const idees = (...l) => l.map((texte) => ({ texte, etat: 'reserve' }));
const micro = () => tache('Micro-trottoir', { formatIdees: 'micro', idees: idees('Le regard', 'La peur', 'Le silence') });

test('un thème écrit pour un jour entre dans les idées, sans doublon', () => {
  const [t] = pose(micro());
  S.planThemes(t, dans(8), ['  l’argent   au travail ']);
  assert.deepEqual([S.themesOn(t, dans(8)), S.themesOn(t, dans(7))], [['L’argent au travail'], []]);
  S.planThemes(t, dans(8), ['l’ARGENT au travail']);
  assert.equal(S.ideas(t).length, 4);
});
test('reprévue, une idée change de jour ; faite, elle n’est plus prévue', () => {
  const [t] = pose(micro());
  S.planThemes(t, dans(2), ['La peur']);
  assert.equal(S.ymd(S.themeDay(t, 'La peur', dans(4))), S.ymd(dans(2)));
  S.planThemes(t, dans(4), ['La peur']);
  assert.deepEqual([S.themesOn(t, dans(2)), S.themesOn(t, dans(4))], [[], ['La peur']]);
  S.archiveIdea(t, 'La peur', S.ymd(now));
  assert.deepEqual(S.themesOn(t, dans(4)), []);
  S.restoreIdea(t, 'La peur');
  assert.deepEqual(S.themesOn(t, dans(4)), ['La peur']);
  t.meta.idees[1] = { ...t.meta.idees[1], etat: 'faite', video: 'S-0009' };
  assert.deepEqual(S.themesOn(t, dans(4)), ['La peur']);
  S.planThemes(t, dans(4), []);
  assert.equal('themes' in t.meta, false);
});
test('un thème fait venir la tâche hors de ses jours', () => {
  const d = dans(5), w = d.getDay() || 7;
  const [t] = pose(tache('Défi impro', { formatIdees: 'jeu', jamaisAvec: true }, [1, 2, 3, 4, 5, 6, 7].filter((x) => x !== w)));
  assert.equal(S.dueOn(t, d), false);
  S.planThemes(t, d, ['Le stagiaire']);
  assert.equal(S.dueOn(t, d), true);
  assert.deepEqual([S.plannedOn(d).length, S.prepared(d), S.prepared(dans(6))], [1, true, false]);
});
test('YouTube : le sujet du mardi vaut jusqu’au samedi', () => {
  const [t] = pose(tache('YouTube long', { formatIdees: 'youtube', finIdeeJour: 6, titresJour: { 2: 'a', 4: 'b', 6: 'c' } }, [2, 4, 6]));
  const j = (n) => new Date(2027, 0, n);
  S.planThemes(t, j(5), ['Rater et recommencer']);
  assert.deepEqual([S.themeSay(t, j(7)), S.themeSay(t, j(9)), S.themeSay(t, j(12))], ['Rater et recommencer', 'Rater et recommencer', '']);
  assert.equal(S.dueOn(t, j(6)), false);
  assert.deepEqual([5, 7, 9].map((n) => S.themeGoesOn(t, j(n))), [true, true, false]);
});
test('sans idées : un texte, et celui d’un jour manqué se repropose', () => {
  const [t] = pose(tache('Entretien Java', { type: 'admin', faits: [S.ymd(dans(-1))],
    themes: { [S.ymd(dans(-2))]: ['Kafka'], [S.ymd(dans(-1))]: ['Spring'], [S.ymd(dans(-80))]: ['Vieux'] } }));
  assert.deepEqual(S.themeChoices(t, dans(1)).map((i) => i.texte), ['Kafka']);
  S.planThemes(t, dans(1), ['Kafka']);
  assert.deepEqual([S.ideas(t).length, S.ymd(dans(-80)) in t.meta.themes, S.themeChoices(t, dans(2)).length], [0, false, 0]);
});
test('une idée écrite sur plusieurs lignes n’est pas recopiée', () => {
  const [t] = pose(tache('Face cam', { formatIdees: 'face', idees: idees('Un titre\n\nLa suite') }));
  assert.equal(S.appendIdea(t, 'Un titre\n\nLa suite'), false);
  S.planThemes(t, dans(1), ['Un titre\n\nLa suite']);
  assert.deepEqual([S.ideas(t).length, S.themeSay(t, dans(1))], [1, 'Un titre']);
});
test('un jour à venir : ce qui revient, ce qui y est posé, ce qui échoit', () => {
  const simple = (title, meta = {}) => ({ id: 't' + ident++, title, status: 'todo', priority: 2, rank: ident, createdAt: 0, meta });
  const [, b] = pose(micro(), simple('Posée'), simple('Échéance', { avant: S.ymd(dans(3)) }), simple('To do'));
  S.putOn(b, dans(3));
  assert.deepEqual(S.plannedOn(dans(3)).map((t) => t.title).sort(), ['Micro-trottoir', 'Posée', 'Échéance']);
  assert.equal(S.stays(b), true); // d'ici là, elle attend dans To do
  S.putOn(b, null);
  assert.equal(S.prepared(dans(3)), false);
});
test('retirer un seul jour à venir : elle revient au suivant, et son thème n’est pas perdu', () => {
  const [t] = pose(micro()), d = dans(3);
  S.planThemes(t, d, ['La peur']);
  const undo = S.dropDay(t, d);
  assert.deepEqual([S.plannedOn(d).length, S.plannedOn(dans(4)).length, S.prepared(d), S.themeDay(t, 'La peur')], [0, 1, false, null]);
  undo();
  assert.deepEqual([S.plannedOn(d).length, S.themeSay(t, d), 'sauf' in t.meta], [1, 'La peur', false]);
  S.dropDay(t, d); // remise après coup : un thème repris ailleurs entre-temps ne revient pas
  S.planThemes(t, dans(5), ['La peur']);
  S.backOn(t, d);
  assert.deepEqual([S.plannedOn(d).length, S.themeSay(t, d), S.themeSay(t, dans(5))], [1, '', 'La peur']);
});
test('retirer une tâche posée, ou à échéance ce jour-là : elle retourne dans To do', () => {
  const d = dans(3), day = S.ymd(d), late = S.ymd(dans(9));
  const seule = (title, avant) => ({ id: 'r' + ident++, title, status: 'todo', priority: 2, rank: ident, createdAt: 0, pickedOn: day, meta: { avant } });
  const [a, b] = pose(seule('Virement', day), seule('Autre', late));
  const undo = S.dropDay(a, d);
  S.dropDay(b, d);
  assert.deepEqual([S.plannedOn(d).length, a.meta.avant, b.meta.avant], [0, undefined, late]);
  undo();
  assert.deepEqual([S.plannedOn(d).length, a.pickedOn, a.meta.avant], [1, day, day]);
});
test('pas aujourd’hui : elle saute ce jour, revient demain, et ne compte pas comme ratée', () => {
  const [t] = pose(tache('Maxime'));
  const noms = (d) => S.todayTasks(d).map((x) => x.title);
  const undo = S.skipToday(t);
  assert.deepEqual([noms(now), noms(dans(1))], [[], ['Maxime']]);
  assert.deepEqual([S.ymd(S.nextDue(t)), S.record(t, now, dans(1)).due], [S.ymd(dans(1)), 0]);
  undo();
  assert.deepEqual([noms(now), 'sauf' in t.meta], [['Maxime'], false]);
  S.skipToday(t);
  S.planThemes(t, now, ['Courage']); // un thème choisi après coup la fait revenir
  assert.deepEqual(noms(now), ['Maxime']);
});
test('une tâche du jour retourne dans To do ; un appel ne peut que se supprimer', () => {
  const seule = (title, more) => ({ id: 's' + ident++, title, status: 'todo', priority: 0, rank: ident, createdAt: 0, meta: {}, ...more });
  const [a, b, c] = pose(seule('Virement', { pickedOn: S.ymd(now) }), seule('Appeler', { pickedOn: S.ymd(now), call: true }), seule('Domaine'));
  assert.deepEqual([a, b, c].map(S.canSkip), [true, false, false]);
  const undo = S.skipToday(a);
  assert.deepEqual([S.pickedToday(a), S.stays(a)], [false, true]);
  undo();
  assert.equal(S.pickedToday(a), true);
});
test('modifier une seule carte laisse les autres textes en place', () => {
  const [t] = pose(tache('Maxime', { type: 'maxime', script: 'QUESTION\nTu as peur ?\n\nMAXIME\nOse.', description: 'Ma légende' }));
  const lus = () => S.textsFrom(t.meta, 'maxime');
  S.setTexts(t, null, { description: 'Autre légende' }, false);
  assert.deepEqual([lus().script.map((x) => x[2]), lus().description], [['Tu as peur ?', 'Ose.'], 'Autre légende']);
  S.setTexts(t, null, { question: 'Tu as peur ?', maxime: 'Ose, maintenant.', conclusion: '' }, true);
  assert.deepEqual([lus().script.map((x) => x[2]), lus().description, 'script' in t.meta], [['Tu as peur ?', 'Ose, maintenant.'], 'Autre légende', false]);
  const [v] = pose({ ...tache('Vidéos', { type: 'video' }), subs: [{ title: 'Vidéo 1', done: false, note: 'Le micro', parts: { hook: 'Un' } }] });
  S.setTexts(v, v.subs[0], { Notes: 'Les piles' }, false);
  assert.deepEqual([v.subs[0].note, { ...v.subs[0].parts }], ['Les piles', { hook: 'Un' }]);
});
