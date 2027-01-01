// La catégorie d'une idée de vidéo, au bureau : node --test bureau/genres.test.mjs
// Les mêmes cas que sur le téléphone (test/idees_test.dart), sur le vrai store compilé en mémoire.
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
globalThis.setTimeout = () => 0; // rien ne part vers GitHub
const lib = (f) => JSON.stringify(join(ici, 'src/lib', f));
writeFileSync(join(tmp, 'entree.js'), ['store.svelte.js', 'idees.js', 'themes.js', 'genres.js', 'trame.js'].map((f) => `export * from ${lib(f)};`).join('\n'));
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true },
  build: { ssr: join(tmp, 'entree.js'), write: false } }));
writeFileSync(join(tmp, 'store.mjs'), output[0].code);
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
rmSync(tmp, { recursive: true });

let n = 0;
const sortie = (title, formatIdees, idees = []) => ({ id: 't' + ++n, title, domain: 'Contenu', status: 'todo', priority: 2, rank: n,
  createdAt: 0, updatedAt: 0, links: [], meta: { type: 'video', repete: 'jours', jours: [1, 2, 3, 4, 5, 6, 7], ...(formatIdees ? { formatIdees } : {}), idees } });
/** Une semaine de contenu : une tâche par catégorie, sauf le vlog et la face cam. */
function semaine(...plus) {
  S.app.doc = { version: 2, schedule: {}, tasks: [sortie('✍️ Trame YouTube', null, [{ texte: 'Une trame', etat: 'reserve' }]),
    sortie('🎯 Défi social · Vlog', 'jeu'), sortie('📲 Story + prospects', 'story'), ...plus] };
  return S.app.doc.tasks;
}

test('une idée se range dans la tâche de sa catégorie, sinon chez YouTube', () => {
  const [yt, defi, story, montage] = semaine(sortie('✂️ Montage', 'montage'));
  assert.deepEqual([yt, defi, story, montage].map(S.genreDe), ['youtube', 'defi', 'story', null]);
  assert.equal(S.noterIdee('  un café  offert ', 'defi', yt).id, defi.id);
  assert.deepEqual(S.ideas(defi), [{ texte: 'Un café offert', etat: 'reserve', genre: 'defi' }]);
  assert.equal(S.noterIdee('une journée à Paris', 'vlog', yt).id, yt.id);
  assert.equal(S.noterIdee('le regard des autres', 'face', story).id, yt.id);
  assert.deepEqual(S.ideas(yt).map((i) => S.iconeIdee(i, yt)), [null, 'vlog', 'face']);
  assert.equal(S.noterIdee(' ', 'defi', yt), null);
  assert.equal(S.noterIdee('UN CAFÉ OFFERT', 'defi', yt), null);
  assert.equal(S.ideas(defi).length, 1);
  assert.equal(S.noterIdee('monter la story', 'story', montage).id, montage.id);
});
test('changer la catégorie déplace l’idée, sauf si un jour compte sur elle', () => {
  const [yt, defi, story] = semaine();
  assert.equal(S.changerGenre('Une trame', 'defi', yt).id, defi.id);
  assert.deepEqual(S.ideas(yt), []);
  assert.equal(S.ideas(defi)[0].genre, 'defi');
  const demain = new Date(); demain.setDate(demain.getDate() + 1);
  S.setThemes(defi, demain, ['Une trame']);
  assert.equal(S.changerGenre('Une trame', 'story', defi).id, defi.id);
  assert.equal(S.ideas(defi)[0].genre, 'story');
  assert.deepEqual(S.ideas(story), []);
  assert.deepEqual(S.themesOn(defi, demain), ['Une trame']);
});
test('les filtres : chaque catégorie a le sien, une seule fois', () => {
  const rangees = Object.values(S.FORMATS_IDEES).flatMap(([, , l]) => l);
  assert.deepEqual([...rangees].sort(), Object.keys(S.GENRES_IDEE).sort());
  assert.deepEqual(['face', 'story', 'micro', 'youtube'].map(S.formatDe), ['short', 'story', 'micro', 'youtube']);
});
test('archivée, une idée prévue quitte son jour ; « Annuler » l’y remet', () => {
  const [, defi] = semaine(), jour = new Date();
  S.setThemes(defi, jour, ['Un défi']);
  const revenir = S.rangerIdee(defi, S.ideas(defi)[0]);
  assert.deepEqual([S.ideas(defi)[0].etat, S.ideas(defi)[0].realiseeLe], ['faite', undefined]);
  assert.deepEqual(S.themesOn(defi, jour), []);
  revenir();
  assert.deepEqual(S.ideas(defi), [{ texte: 'Un défi', etat: 'reserve' }]);
  assert.deepEqual(S.themesOn(defi, jour), ['Un défi']);
  assert.equal(S.etatIdee(S.ideas(defi)[0], defi), 'Prévue aujourd’hui');
});
test('la trame d’une face cam : ce qui est écrit, ce qui manque', () => {
  const [yt] = semaine();
  S.noterIdee('le silence', 'face', yt);
  const i = () => S.ideas(yt)[1];
  assert.deepEqual([S.aTrame(i(), yt), S.aTrame(S.ideas(yt)[0], yt), S.trameDite(i())], [true, false, '']);
  S.poserTrame(yt, 'Le silence', { question: ' Pourquoi ? ', these: 'Un\n\n Deux ', inconnu: 'x' });
  assert.deepEqual(i().trame, { question: 'Pourquoi ?', these: 'Un\nDeux' });
  assert.equal(S.trameDite(i()), 'Trame 2/7');
  assert.deepEqual(S.resteTrame(i()).map((c) => c[0]), ['besoin', 'hook', 'four', 'antithese', 'conclusion']);
  S.poserTrame(yt, 'Le silence', Object.fromEntries(S.CASES.filter((c) => !c[5].siBesoin).map(([k]) => [k, 'x'])));
  assert.equal(S.trameDite(i()), 'Trame prête');
  S.poserTrame(yt, 'Le silence', { hook: ' ' });
  assert.equal('trame' in i(), false);
});
