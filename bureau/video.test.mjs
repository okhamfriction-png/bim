// Les vidéos de Publier au bureau : node --test bureau/video.test.mjs
// Le vrai store, compilé en mémoire, lit les mêmes données que les essais du téléphone et de la commande.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'vite';
import { ideaLine, archivedIdeas, suggestions } from './src/lib/idees.js';
import { keepVideo, nextStep } from './src/lib/video.js';

const ici = dirname(fileURLToPath(import.meta.url));
const lire = () => JSON.parse(readFileSync(join(ici, '../mcp/essais/video.json'), 'utf8'));
const tmp = mkdtempSync(join(tmpdir(), 'bim-'));
globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
globalThis.document = globalThis.window = { addEventListener() {} };
globalThis.setInterval = () => 0; // pas de synchro qui tourne pendant l'essai
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true },
  build: { ssr: join(ici, 'src/lib/store.svelte.js'), write: false } }));
writeFileSync(join(tmp, 'store.mjs'), output[0].code);
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
rmSync(tmp, { recursive: true });

const pose = () => { S.app.doc = lire(); return (id) => S.app.doc.tasks.find((t) => t.meta?.video?.id === id); };
const jour = (d) => new Date(2026, 11, d);

test('un point par étape, le jour où elle a été validée', () => {
  pose();
  assert.equal(S.valueBetween(0, Number.MAX_SAFE_INTEGER), 5);
  assert.equal(S.valueBetween(+jour(21), +jour(22)), 3);
  S.setTypePoints('video', 3); // le barème des autres vidéos n'y change rien
  assert.equal(S.valueBetween(0, Number.MAX_SAFE_INTEGER), 5);
});
test("l'historique a une ligne par étape, rangée comprise", () => {
  pose();
  assert.deepEqual(S.history(jour(21), jour(21)).map((e) => `${e.task.meta.video.id} ${e.step} ${e.points}`).sort(),
    ['S-0002 Écriture 1', 'S-0003 Écriture 1', 'S-0004 Écriture 1']);
});
test('la liste montre ce qui reste à faire, et rien ne se coche ici', () => {
  const v = pose();
  const ids = S.todayTasks().map((t) => t.meta?.video?.id).filter(Boolean);
  assert.deepEqual(ids, ['S-0002']);
  assert.equal(nextStep(v('S-0002')).title, 'Plans Higgsfield');
  const avant = JSON.stringify(S.app.doc.tasks);
  const [yt, short] = [v('S-0002'), v('S-0003')];
  S.toggleSub(yt, yt.subs[3]); S.toggleDone(yt); S.complete(yt); S.addSub(yt, 'En trop'); S.toggleDone(short); S.reopen(short);
  assert.equal(JSON.stringify(S.app.doc.tasks), avant);
});
test("deux copies : l'étape de Publier et le choix de Marouane restent tous les deux", () => {
  const v = pose();
  const ici = { ...structuredClone(v('S-0002')), priority: 0, updatedAt: 20 };
  const labas = { ...structuredClone(v('S-0002')), updatedAt: 10 };
  labas.subs[2].done = true;
  labas.meta.video.maj = 10;
  S.app.doc.tasks = [ici];
  const doc = S.merge({ tasks: [labas], schedule: {} });
  const t = (doc?.tasks ?? S.app.doc.tasks)[0];
  assert.deepEqual([t.priority, t.subs.filter((s) => s.done).length, t.meta.video.maj], [0, 3, 10]);
  assert.equal(keepVideo(t, v('S-0002') ?? ici), t); // la copie la plus récente de Publier ne recule pas
});
test("l'idée devenue vidéo n'est ni proposée ni archivée ; un sujet, une ligne", () => {
  const t = lire().tasks[0];
  assert.deepEqual(suggestions(t).map((i) => i.texte), ['Autre idée']);
  assert.deepEqual(archivedIdeas(t), []);
  assert.equal(ideaLine({ texte: 'Une question ?' }), '');
  assert.equal(ideaLine({ texte: 'Pilote — Raconter\nla suite.' }), 'Raconter la suite.');
  assert.equal(ideaLine({ texte: 'Mon titre\n\nAccroche.\nCorps.', resume: 'Mon titre' }), 'Accroche. Corps.');
});

test('jamais avec les enfants : la tâche ne vient plus ces semaines-là, et revient d’un appui', () => {
  const t = { title: 'Défi impro', status: 'todo', createdAt: 0, meta: { repete: 'jours', jours: [2, 4, 6], depuis: '2026-12-01' } };
  S.app.doc = { ...lire(), tasks: [t], schedule: { anchor: '2026-12-21', nameA: 'Avec enfants', nameB: 'Sans enfants', blocks: [] } };
  const task = S.app.doc.tasks[0];
  assert.equal(S.dueOn(task, jour(26)), true); // sans réglage : comme les autres semaines
  S.setKidDays(task, [2, 4]);
  assert.equal(S.dueOn(task, jour(26)), false);
  assert.equal(S.dueOn(task, jour(24)), true);
  // Ses réglages ouverts, elle reste à l'écran pour qu'on finisse de choisir.
  task.id = 'd';
  assert.deepEqual([S.todayTasks(jour(26)).length, S.todayTasks(jour(26), 'd').length], [0, 1]);
  S.flipDay(task, 2, true); S.flipDay(task, 4, true);
  assert.equal(S.neverKids(task), true);
  assert.equal(S.dueOn(task, jour(24)), false);
  assert.equal(S.dueOn(task, jour(31)), true); // la semaine suivante, sans eux
  assert.equal(S.repeatLabel(task), 'mar., jeu., sam. sans les enfants, jamais avec');
  S.flipDay(task, 4, true);
  assert.deepEqual([S.neverKids(task), S.repeatKidDays(task)], [false, [4]]);
  S.setKidDays(task, null);
  assert.equal(S.splitsOnKids(task), false);
});
