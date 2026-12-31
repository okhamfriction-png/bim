// La journée heure par heure, au bureau : node --test bureau/heures.test.mjs
// Les mêmes cas que sur le téléphone (test/heures_test.dart), sur le vrai store compilé en mémoire.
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
writeFileSync(join(tmp, 'entree.js'), ['store.svelte.js', 'heures.js', 'journee.js'].map((f) => `export * from ${lib(f)};`).join('\n'));
const [{ output }] = [].concat(await build({ root: ici, logLevel: 'silent', ssr: { noExternal: true },
  build: { ssr: join(tmp, 'entree.js'), write: false } }));
writeFileSync(join(tmp, 'store.mjs'), output[0].code);
const S = await import(pathToFileURL(join(tmp, 'store.mjs')));
rmSync(tmp, { recursive: true });

const jour = new Date(2027, 2, 2); // un mardi
let ident = 0;
const simple = (title, plus = {}) => ({ id: 't' + ident++, title, domain: 'Personnel', status: 'todo', priority: 2, rank: ident, createdAt: 0, updatedAt: 0, links: [], ...plus });
const revient = (title, { domain = 'Contenu', ...meta } = {}) => simple(title, { domain,
  meta: { type: 'video', repete: 'jours', jours: [1, 2, 3, 4, 5, 6, 7], depuis: '2026-01-01', ...meta } });
const date = (start, label) => ({ id: `${start}-${label}`, date: '2027-03-02', start, label });
function compose(restent, { dates = [], blocs = [], faites = [], retirees = [], google = [] } = {}) {
  S.app.doc = { version: 2, tasks: [], schedule: { events: dates, blocks: blocs, since: 0 } };
  return S.composerJour(jour, { agenda: S.dayItems(jour), restent, faites, retirees, google });
}
const lire = (l) => l.map((x) => `${x.debut == null ? '?' : `${Math.floor(x.debut / 60)}:${String(x.debut % 60).padStart(2, '0')}`} ${x.nom} ${x.duree}`);

test('deux tâches dans la même ligne se la partagent, dans l’ordre où elle les nomme', () => {
  const l = compose([revient('💻 Révisions IT', { domain: 'Mission' }), revient('Relance pro', { domain: 'Mission' })],
    { dates: [date(540, '📞 Relance pro puis révision IT'), date(660, '✍️ Café · trame YouTube en 7 repères')] });
  assert.deepEqual(lire(l), ['9:00 Relance pro 60', '10:00 💻 Révisions IT 60', '11:00 Café 60']);
  assert.equal(l.at(-1).detail, 'trame YouTube en 7 repères');
});
test('un morceau avec son heure à lui place la tâche, et le reste de la ligne reste', () => {
  const l = compose([revient('📲 Story + prospects')],
    { dates: [date(420, '☕ Réveil · 7 h 30 story et prospects · départ 8 h'), date(540, 'Point')] });
  assert.deepEqual(lire(l), ['7:00 Réveil 120', '7:30 📲 Story + prospects 30', '9:00 Point 60']);
  assert.equal(l[0].detail, 'départ 8 h');
});
test('le premier mot suffit à une tâche qui revient, pas à une tâche simple', () => {
  const dates = [date(660, '✍️ Trame courte · près de chez toi')];
  assert.deepEqual(lire(compose([revient('✍️ Trame YouTube')], { dates })), ['11:00 ✍️ Trame YouTube 60']);
  assert.deepEqual(lire(compose([simple('Trame du livre')], { dates })), ['? Trame du livre 60', '11:00 Trame courte 60']);
});
test('un bloc fixe aussi ; faite ou retirée, sa ligne ne revient pas', () => {
  const blocs = [{ id: 'rue', week: '*', days: [2], start: 840, end: 1020, label: '🎤 Osmo · Micro-trottoir' }];
  const t = revient('🎤 Micro-trottoir · Vlog');
  assert.deepEqual(lire(compose([t], { blocs })), ['14:00 🎤 Micro-trottoir · Vlog 180']);
  assert.deepEqual(compose([], { blocs, faites: [t] }).map((x) => x.faite), [true]);
  assert.deepEqual(compose([], { blocs, retirees: [t] }), []);
  assert.deepEqual(lire(compose([], { blocs })), ['14:00 Osmo 180']);
});
test('l’heure qu’il a posée passe devant celle de l’agenda', () => {
  const t = revient('Relance pro', { heures: { '2027-03-02': 600 } });
  assert.deepEqual(lire(compose([t], { dates: [date(540, 'Relance pro')] })), ['10:00 Relance pro 60']);
});
test('ni le sport, ni le réveil, ni le café, ni le temps libre ne sont du travail', () => {
  const l = compose([revient('Montage', { heure: 600, duree: 120 }), revient('Étendre le linge', { domain: 'Personnel', heure: 900 })],
    { dates: [date(420, '☕ Réveil · départ 8 h'), date(480, '🏋️ Musculation'), date(960, 'Temps libre · caméra rangée'),
      date(1110, '🎥 YouTube · prise en extérieur'), date(1260, '📖 Lecture et détente')] });
  assert.deepEqual(l.filter((x) => x.travail).map((x) => x.nom), ['Montage', 'YouTube']);
  assert.equal(S.minutesDeTravail(l), 120 + 150);
});
test('deux choses en même temps ne comptent qu’une fois ; faites, elles comptent toujours', () => {
  const a = revient('Montage', { heure: 600, duree: 120 }), b = revient('Trame', { heure: 660, duree: 120 });
  assert.equal(S.minutesDeTravail(compose([a, b])), 180);
  assert.deepEqual(S.travailDe(compose([b], { faites: [a] })), [[600, 660, true], [660, 780, false]]);
});
test('sans heure, elle ne compte pas encore ; ce qu’il a choisi l’emporte', () => {
  assert.equal(S.minutesDeTravail(compose([simple('Montage', { domain: 'Contenu' })])), 0);
  assert.equal(S.minutesDeTravail(compose([revient('Sport', { domain: 'Personnel', heure: 600, travail: true })])), 60);
});
test('le compte des huit heures : ce qui manque, puis plus rien', () => {
  const c = S.compteDe(compose([revient('Montage', { heure: 600, duree: 450 })]));
  assert.deepEqual([c.dit, c.suite, c.plein], ['7 h 30 de travail', 'Il manque 30 min · fin à 17 h 30', false]);
  assert.equal(S.compteDe(compose([revient('Montage', { heure: 600, duree: 480 })])).plein, true);
  assert.equal(S.compteDe(compose([])).dit, 'Aucun travail prévu');
});

const journee = (google = []) => compose([revient('Relance', { heure: 480, duree: 120 }), revient('Trame', { heure: 600, duree: 180 }),
  revient('Montage', { heure: 780, duree: 180 })], { dates: [date(960, 'Temps libre'), date(1110, '📖 Lecture'), date(1290, 'Coucher')], google });
test('de 8 h à 11 h : tout suit, huit heures de travail, fini à 19 h', () => {
  const l = journee();
  assert.equal(S.finDuTravail(l), 16 * 60);
  const apres = S.avecHeures(l, S.decaler(l, 660));
  assert.deepEqual([apres[0].nom, apres[0].debut, S.minutesDeTravail(apres), S.finDuTravail(apres)], ['Relance', 660, 480, 19 * 60]);
});
test('le temps libre se laisse grignoter, la soirée ne bouge pas', () => {
  const h = S.decaler(journee(), 660);
  assert.deepEqual([h.get('e:1290-Coucher'), h.get('e:1110-📖 Lecture')], [undefined, 1140]);
});
test('un rendez-vous se contourne', () => {
  const l = journee([{ a: 'x', u: '1', s: 780, e: 840, t: 'Entretien' }]), h = S.decaler(l, 660);
  assert.equal([...h.keys()].some((k) => k.startsWith('g:')), false);
  const apres = Object.fromEntries(S.avecHeures(l, h).map((x) => [x.nom, x.debut]));
  assert.deepEqual([apres.Relance, apres.Trame, apres.Montage], [660, 840, 1020]);
});
test('plus tôt aussi ; à la même heure, rien', () => {
  const l = journee();
  assert.equal(S.decaler(l, 480).size, 0);
  assert.equal([...S.decaler(l, 420).values()][0], 420);
});
test('la prochaine heure libre', () => {
  const l = compose([revient('Montage', { heure: 600, duree: 120 })]);
  assert.equal(S.heureLibre(l, jour, new Date(2027, 2, 2, 9, 20)), 720);
  assert.equal(S.heureLibre(l, jour, new Date(2027, 2, 1, 9, 20)), 540);
});

// ---- Dans l'appli ----
const now = new Date(), auj = S.ymd(now);
const pose = (tasks, schedule = {}) => (S.app.doc = { version: 2, tasks, schedule });
const de = (nom) => S.journee(now).find((x) => x.nom === nom);
const event = (id, start, label) => ({ id, date: auj, start, label });

test('placer une tâche qui revient : la première fois son habitude, ensuite ce jour-là', () => {
  pose([revient('Compliment')]);
  const t = S.app.doc.tasks[0];
  const undo = S.placer(de('Compliment'), now, 600);
  assert.deepEqual([t.meta.heure, t.meta.heures], [600, undefined]);
  S.placer(de('Compliment'), now, 660);
  assert.deepEqual([t.meta.heure, t.meta.heures[auj], de('Compliment').debut], [600, 660, 660]);
  undo();
  assert.deepEqual([t.meta.heure, t.meta.heures], [undefined, undefined]);
});
test('une tâche remise dans To do oublie son heure ; annuler la lui rend', () => {
  pose([simple('Virement')]);
  const t = S.app.doc.tasks[0];
  S.poserLe(t, now, 900);
  assert.equal(de('Virement').debut, 900);
  const undo = S.poserLe(t, now, 960);
  assert.equal(de('Virement').debut, 960);
  undo();
  assert.equal(de('Virement').debut, 900);
  S.putOn(t, null);
  assert.equal(t.meta?.heures, undefined);
});
test('une date et un bloc se déplacent sans changer de durée, et reviennent', () => {
  pose([], { since: 0, blocks: [{ id: 'b', week: '*', days: [now.getDay() || 7], start: 600, end: 690, label: 'Musculation' }],
    events: [event('a', 780, 'Tri'), event('z', 840, 'Pause')] });
  assert.deepEqual([de('Tri').duree, de('Musculation').duree], [60, 90]);
  const retours = [S.placer(de('Tri'), now, 1080), S.placer(de('Musculation'), now, 660)];
  assert.deepEqual([de('Tri').debut, de('Tri').duree, de('Musculation').debut, de('Musculation').duree], [1080, 60, 660, 90]);
  retours.forEach((r) => r());
  assert.deepEqual([de('Tri').debut, de('Musculation').debut], [780, 600]);
  assert.equal('start0' in S.app.doc.schedule.events[0], false);
});
test('une ligne d’agenda se coche : faite, sans point pour le repos ; décochée, elle revient dans la journée', () => {
  pose([], { events: [event('a', 480, '🏋️ Musculation'), event('b', 600, '🎥 YouTube · prise')] });
  const undo = S.cocherLigne(de('Musculation'));
  assert.deepEqual([de('Musculation').faite, S.app.doc.tasks[0].meta.points], [true, 0]);
  S.cocherLigne(de('YouTube'));
  assert.deepEqual([S.app.doc.tasks[1].id, S.app.doc.tasks[1].title, S.app.doc.tasks[1].meta.points], ['agenda-e:b', 'YouTube · prise', undefined]);
  undo();
  assert.equal(de('Musculation').faite, false);
  S.reopen(S.app.doc.tasks[1]);
  assert.deepEqual([de('YouTube').faite, S.todayTasks(now).length], [false, 0]);
});
test('décaler la journée, puis annuler', () => {
  pose([revient('Montage', { heure: 480, duree: 120 })], { events: [event('a', 600, '🎥 YouTube · prise')] });
  const undo = S.decalerA(now, 660);
  assert.deepEqual([de('Montage').debut, de('YouTube').debut], [660, 780]);
  undo();
  assert.deepEqual([de('Montage').debut, de('YouTube').debut], [480, 600]);
});
test('entre deux appareils, le dernier déplacement gagne ; une date jamais touchée ici suit le dépôt', () => {
  const doc = (events, moves) => ({ version: 2, tasks: [], schedule: { events, moves } });
  S.app.doc = doc([{ ...event('a', 660, 'Tri'), at: 20 }, event('b', 700, 'Point')], [{ key: 'x|1', toDate: auj, toStart: 600, at: 5 }]);
  const la = doc([{ ...event('a', 540, 'Tri'), at: 10 }, event('b', 720, 'Point')], [{ key: 'x|1', toDate: auj, toStart: 900, at: 9 }]);
  const { schedule: s } = S.merge(la);
  assert.deepEqual([s.events.map((e) => e.start), s.moves[0].toStart], [[660, 720], 900]);
});

test('étirer aujourd’hui pousse la chaîne, absorbe le trou et permet d’annuler', () => {
  pose([revient('A',{heure:540}),revient('B',{heure:600}),revient('C',{heure:660}),revient('D',{heure:840})]);
  const undo = S.etirer(de('A'),now,120);
  assert.deepEqual([de('A').duree,de('B').debut,de('C').debut,de('D').debut],[120,660,720,840]);
  assert.equal(S.app.doc.tasks[0].meta.duree,undefined);
  undo();
  assert.deepEqual([de('A').duree,de('B').debut,de('C').debut],[60,600,660]);
});
test('une tâche réservée disparaît jusqu’au lendemain, une tâche terminée ne revient pas', () => {
  const t = simple('Dossier');
  const avant=S.app.now;
  try {
    t.pickedOn=auj;
    assert.equal(S.dansTodo(t),false);
    S.app.now = new Date(now.getFullYear(),now.getMonth(),now.getDate()+1).getTime();
    assert.equal(S.dansTodo(t),true);
    t.status='done';
    assert.equal(S.dansTodo(t),false);
  } finally { S.app.now=avant; }
});
