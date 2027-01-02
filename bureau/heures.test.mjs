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
test('retirée, la ligne s’en va ; l’heure écrite pour une autre lui reste, et rien d’autre ne bouge', () => {
  const dates = [{ ...date(420, '☕ Réveil · 7 h 30 story et prospects · départ 8 h'), retire: true }, date(540, 'Point'),
    { ...date(660, 'Trame courte'), retire: true }];
  assert.deepEqual(lire(compose([revient('📲 Story + prospects'), revient('Trame YouTube')], { dates })),
    ['? Trame YouTube 60', '7:30 📲 Story + prospects 30', '9:00 Point 120']);
});
test('la corbeille d’une date : ce jour-là, ou toutes celles du même nom à venir', () => {
  const reveil = (d, suite) => ({ id: d, date: d, start: 420, label: `☕ Réveil · ${suite}` });
  compose([], { dates: [reveil('2027-03-01', 'départ 8 h'), reveil('2027-03-02', 'départ 8 h'), reveil('2027-03-03', 'départ 8 h 15'),
    reveil('2027-03-05', 'départ après la dépose'), { id: 'p', date: '2027-03-02', start: 540, label: 'Point' }] });
  const noms = () => S.journee(jour).map((x) => x.nom);
  const partis = () => S.app.doc.schedule.events.filter((e) => e.retire).map((e) => e.id);
  const [x, point] = S.journee(jour);
  assert.deepEqual(S.departsLigne(point, jour).map((c) => c.label), ['Pas ce jour-là']);
  const [un, tous] = S.departsLigne(x, jour);
  assert.deepEqual([un.label, tous.label], ['Pas ce jour-là', 'Les 3 « Réveil » à venir']);
  const retour = un.faire();
  assert.deepEqual([noms(), partis()], [['Point'], ['2027-03-02']]);
  retour();
  assert.deepEqual([noms(), partis()], [['Réveil', 'Point'], []]);
  const tout = tous.faire();
  assert.deepEqual(partis(), ['2027-03-02', '2027-03-03', '2027-03-05']);
  // La copie du dépôt, plus ancienne, ne les ramène pas.
  const depot = JSON.parse(JSON.stringify(S.app.doc));
  depot.schedule.events.forEach((e) => { delete e.retire; delete e.at; });
  S.merge(depot);
  assert.deepEqual(noms(), ['Point']);
  tout();
  assert.deepEqual(partis(), []);
});
test('la corbeille d’une tâche ou d’un rappel, dans sa fiche ; rien pour ce qui est fait', () => {
  const t = revient('Maxime'), pose = simple('Virement', { pickedOn: '2027-03-02' });
  S.app.doc = { version: 2, tasks: [t, pose], schedule: { blocks: [], since: 0,
    events: [{ id: 'r', date: '2027-03-02', start: 600, label: 'Appeler', rappel: true, done: false }] } };
  const de = (nom) => S.departsLigne(S.journee(jour).find((x) => x.nom === nom), jour);
  assert.deepEqual(de('Maxime').map((c) => c.label), ['Pas ce jour-là', 'Supprimer pour de bon']);
  assert.deepEqual(de('Virement').map((c) => c.label), ['Pas ce jour-là', 'Supprimer']);
  const noms = () => S.journee(jour).map((x) => x.nom).sort();
  const retour = de('Appeler')[0].faire();
  assert.deepEqual(noms(), ['Maxime', 'Virement']);
  retour();
  assert.deepEqual(noms(), ['Appeler', 'Maxime', 'Virement']);
  assert.deepEqual(S.departsLigne({ ...S.journee(jour)[0], faite: true }, jour), []);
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

const ecrite = (l) => compose(l.map(([h, nom, duree]) => simple(nom, { id: nom, domain: 'Mission', meta: { heures: { '2027-03-02': h }, duree } })));
const mise = (l, nom, h, duree) => {
  const p = S.poser(l, l.find((x) => x.nom === nom), h, duree);
  return [p.heure, Object.fromEntries([...p.suite].map(([k, v]) => [k.slice(2), v]))];
};
test('poser une ligne : celle qui était là passe après, et un trou absorbe le reste', () => {
  const l = ecrite([[600, 'Relance', 60], [840, 'Ben', 60], [900, 'Appels', 30], [1020, 'Lecture', 60]]);
  assert.deepEqual(mise(l, 'Relance', 840, 75), [840, { Ben: 915, Appels: 975 }]);
  assert.deepEqual(mise(l, 'Relance', 780), [780, {}]);
  assert.deepEqual(mise(l, 'Relance', 600), [600, {}]);
});
test('déjà à la même heure : reposer l’une pousse l’autre', () => {
  const l = ecrite([[840, 'Ben', 60], [840, 'Défi', 75]]);
  assert.deepEqual(mise(l, 'Défi', 840), [840, { Ben: 915 }]);
  assert.deepEqual(mise(l, 'Ben', 840), [840, { Défi: 900 }]);
});
test('au milieu d’une ligne commencée avant : juste derrière elle', () => {
  const l = ecrite([[600, 'Relance', 60], [720, 'Trame', 120], [840, 'Ben', 60]]);
  assert.deepEqual(mise(l, 'Relance', 780), [840, { Ben: 900 }]);
});
test('un rendez-vous ne bouge pas : on passe derrière, et la suite le contourne', () => {
  const l = compose([[600, 'Relance'], [780, 'Trame']].map(([h, nom]) => simple(nom, { id: nom, domain: 'Mission', meta: { heures: { '2027-03-02': h }, duree: 60 } })),
    { dates: [{ ...date(840, '🩺 Médecin'), duree: 60 }] });
  assert.equal(l.at(-1).fixe, true);
  assert.deepEqual(mise(l, 'Relance', 870), [900, {}]);
  assert.deepEqual(mise(l, 'Relance', 780), [780, { Trame: 900 }]);
});
test('le réveil se partage, et rien ne passe minuit', () => {
  const l = compose([simple('Story', { id: 'Story', meta: { heures: { '2027-03-02': 600 }, duree: 30 } })], { dates: [{ ...date(420, '⏰ Réveil'), duree: 120 }] });
  assert.deepEqual(mise(l, 'Story', 450), [450, {}]);
  assert.deepEqual(mise(ecrite([[600, 'A', 120], [1350, 'B', 60], [1410, 'C', 60]]), 'A', 1350), [1350, { B: 1410, C: 1410 }]);
});
test('mettre une ligne pousse un bloc et une date ce jour-là, et tout revient', () => {
  pose([revient('Défi', { heure: 540, duree: 75 })], { since: 0, events: [{ ...event('a', 840, 'Ben'), duree: 60 }],
    blocks: [{ id: 'b', week: '*', days: [now.getDay() || 7], start: 915, end: 975, label: 'Musculation' }] });
  const m = S.mettre(de('Défi'), now, 840);
  assert.deepEqual([m.heure, m.suite], [840, [['Ben', 915], ['Musculation', 975]]]);
  assert.deepEqual(['Défi', 'Ben', 'Musculation'].map((n) => [de(n).debut, de(n).duree]), [[840, 75], [915, 60], [975, 60]]);
  assert.equal(S.mettre(de('Défi'), now, 840), null);
  m.undo();
  assert.deepEqual([de('Défi').debut, de('Ben').debut, de('Musculation').debut, S.app.doc.tasks[0].meta.heures], [540, 840, 915, undefined]);
});
test('une habitude garde l’heure choisie ; ce jour-là, elle prend celle où il y a de la place', () => {
  pose([revient('Révisions', { duree: 60 })], { events: [{ ...event('a', 600, 'Tri'), duree: 120 }] });
  const m = S.mettre(de('Révisions'), now, 660, true), t = S.app.doc.tasks[0];
  assert.deepEqual([t.meta.heure, t.meta.heures[auj], m.heure], [660, 720, 720]);
  m.undo();
  assert.deepEqual([t.meta.heure, t.meta.heures], [undefined, undefined]);
});
test('d’aujourd’hui à demain : l’heure et le thème suivent, même hors de ses jours, et tout revient', () => {
  const demain = S.addDays(now, 1), cle = S.ymd(demain);
  pose([revient('Révisions IT', { jours: [now.getDay() || 7], heures: { [auj]: 660 }, themes: { [auj]: ['Angular'] }, durees: { [auj]: 90 } })]);
  const x = S.app.doc.tasks[0], avant = JSON.stringify(x.meta);
  assert.equal(S.heureProposee(S.journee(demain), S.journee(now), x, demain, now), 660);
  const m = S.prevoirA(x, demain, 660, ['Angular'], now);
  assert.deepEqual([x.meta.heures, x.meta.themes, x.meta.sauf, x.meta.durees], [{ [cle]: 660 }, { [cle]: ['Angular'] }, [auj], { [cle]: 90 }]);
  assert.deepEqual([S.dueOn(x, now), S.plannedOn(demain).length], [false, 1]);
  m.undo();
  assert.equal(JSON.stringify(x.meta), avant);
  // Sans thème aussi, elle vient ce jour-là.
  S.prevoirA(x, demain, 600);
  assert.deepEqual([x.meta.aussi, S.dueOn(x, demain), S.dueOn(x, now)], [[cle], true, true]);
});
// ---- Un autre jour, cette fois-ci seulement ----
const demain = S.addDays(now, 1), dem = S.ymd(demain);
const leJour = (d, nom) => S.journee(d).find((x) => x.nom === nom);
const lues = (d) => S.journee(d).map((x) => [x.nom, x.debut, x.duree]);

test('un bloc fixe mis demain : il quitte aujourd’hui, son créneau et les autres jours restent', () => {
  const bloc = { id: 'b', week: '*', days: [now.getDay() || 7], start: 600, end: 690, label: 'Musculation' };
  pose([], { since: 0, blocks: [bloc], events: [event('a', 540, 'Point'), event('z', 840, 'Pause'), { ...event('m', 1020, 'Tri'), date: dem }] });
  const avant = lues(now), la = lues(demain);
  assert.equal(S.seDeplace(de('Musculation')), true);
  const m = S.deplacer(de('Musculation'), demain, 1020, { duree: 60 });
  assert.deepEqual(lues(now), [['Point', 540, 60], ['Pause', 840, 60]]); // « Point » durait jusqu'à elle : rien ne change
  assert.deepEqual(lues(demain), [['Musculation', 1020, 60], ['Tri', 1080, 60]]);
  assert.deepEqual([m.heure, m.suite], [1020, [['Tri', 1080]]]);
  assert.deepEqual({ ...S.app.doc.schedule.blocks[0] }, bloc);
  assert.deepEqual(lues(S.addDays(now, 7)), [['Musculation', 600, 90]]);
  m.undo();
  assert.deepEqual([lues(now), lues(demain)], [avant, la]);
});
test('une date mise demain : sa voisine garde sa durée, rien ne se recopie, et elle peut revenir', () => {
  pose([], { events: [event('a', 540, 'Point'), event('b', 600, 'Tri'), { ...event('c', 840, 'Relance'), date: dem }, { ...event('d', 960, 'Pause'), date: dem }] });
  const avant = JSON.stringify(S.app.doc.schedule.events.map(({ at, ...e }) => e)), la = lues(demain);
  const m = S.deplacer(de('Tri'), demain, 900, { duree: 30 });
  assert.deepEqual(lues(now), [['Point', 540, 60]]);
  assert.deepEqual(lues(demain).map(([n, , long]) => [n, long]), [['Relance', 120], ['Tri', 30], ['Pause', 60]]);
  assert.equal(S.app.doc.schedule.events.length, 4);
  // Revenue chez elle, elle n'a plus rien d'une déplacée.
  const r = S.deplacer(leJour(demain, 'Tri'), now, 720);
  assert.deepEqual([S.app.doc.schedule.events[1].date, 'date0' in S.app.doc.schedule.events[1], de('Tri').debut], [auj, false, 720]);
  r.undo();
  m.undo();
  assert.deepEqual([JSON.stringify(S.app.doc.schedule.events.map(({ at, ...e }) => e)), lues(demain)], [avant, la]);
});
test('un rappel mis demain ; s’il revient, seule cette fois-ci bouge', () => {
  const rappel = (id, plus) => ({ id, date: auj, start: 900, label: id, rappel: true, done: false, ...plus });
  pose([], { events: [rappel('Noémie', { date: S.ymd(S.addDays(now, -2)) }), rappel('Loyer', { repeat: 'semaine', days: [now.getDay() || 7] })] });
  assert.equal(de('Noémie').debut, -2); // en retard
  const un = S.deplacer(de('Noémie'), demain, 960), deux = S.deplacer(de('Loyer'), demain, 900);
  assert.deepEqual([lues(now), lues(demain)], [[], [['Loyer', 900, 0], ['Noémie', 960, 0]]]);
  assert.equal(S.app.doc.schedule.events[1].date, S.ymd(S.addDays(now, 7)));
  assert.equal(leJour(demain, 'Loyer').fiche.repeat, undefined);
  deux.undo();
  un.undo();
  assert.deepEqual([lues(now), lues(demain)], [[['Noémie', -2, 0], ['Loyer', 900, 0]], []]);
});
test('l’heure proposée ailleurs : la sienne si elle est libre, sinon la prochaine où elle tient', () => {
  pose([], { events: [{ ...event('a', 540, 'Point'), duree: 60 }, { ...event('b', 840, 'Tri'), duree: 60 }, { ...event('c', 540, 'Relance'), date: dem, duree: 90 }] });
  assert.equal(S.heureAilleurs(S.journee(demain), de('Tri'), demain, now), 840);
  assert.equal(S.heureAilleurs(S.journee(demain), de('Point'), demain, now), 660);
  // Deux heures n'entrent pas dans un trou d'une heure ; une journée pleine garde son heure à elle.
  const la = (...l) => l.map(([debut, duree, fixe], i) => ({ sorte: 'date', cle: `x${i}`, nom: 'x', debut, duree, fixe: !!fixe }));
  const deux = { ...de('Point'), duree: 120 };
  assert.equal(S.heureAilleurs(la([540, 60], [660, 60, true]), deux, demain, now), 720);
  assert.equal(S.heureAilleurs(la([480, 60], [600, 60, true]), deux, demain, now), 660);
  assert.equal(S.heureAilleurs(la([480, 960]), de('Tri'), demain, now), 840);
});
test('ce qui ne change pas de jour : un appel, un repère, un événement qu’on ne peut pas modifier', () => {
  pose([simple('Appeler Ben', { domain: 'Mission', call: true }), revient('Défi', { heure: 600 })],
    { since: 0, blocks: [{ id: 'h', week: '*', days: [1, 2, 3, 4, 5, 6, 7], start: 510, end: 510, label: 'École', fixed: false }] });
  assert.deepEqual(['Défi', 'École', 'Appeler Ben'].map((n) => S.seDeplace(de(n))), [true, false, false]);
  assert.equal(S.seDeplace({ sorte: 'google', fiche: { a: 'inconnu', u: 'x' } }), false);
});
test('ce qui a été poussé se dit en une ligne', () => {
  assert.equal(S.ditMise({ heure: 840, suite: [['Ben', 915]] }, '🎯 Défi social · Vlog'), '14 h : Défi social · Ben à 15 h 15');
  assert.equal(S.ditMise({ heure: 840, suite: [] }, 'Ben', { quand: 'Ven. 1 janv., ' }), 'Ven. 1 janv., 14 h : Ben');
  assert.equal(S.ditMise({ heure: 840, suite: [['A', 1], ['B', 2]] }, 'Ben'), '14 h : Ben · la suite se décale');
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

test("une journée entière se reconnaît, et ne se coche pas", () => {
  const l = journee([{ a: 'feries', u: 'x', t: "Jour de l'an", s: 0, e: 1440, j: true }, { a: 'perso', u: 'y', t: 'Dentiste', s: 600, e: 630 }]);
  const [an] = l.filter(S.entiere);
  assert.equal(an.nom, "Jour de l'an");
  assert.equal(l.filter(S.entiere).length, 1);
  assert.equal(S.seCoche(an), false);
  assert.equal(S.placee(an), false);
  assert.equal(S.entiere(l.find((x) => x.nom === 'Dentiste')), false);
});

// ---- Échanger ----
const sem = now.getDay() || 7, autre = (sem % 7) + 1; // aujourd'hui, demain
// L'heure qu'il est compte : chaque essai se joue à 8 h 30.
const a830 = (nom, faire) => test(nom, () => {
  const vrai = S.app.now;
  S.app.now = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 8, 30).getTime();
  try { faire(); } finally { S.app.now = vrai; }
});
const fige = () => [S.app.doc.tasks.map((t) => JSON.stringify([Object.entries(t.meta ?? {}).sort(), t.pickedOn ?? null])), lues(now), lues(demain)];
const noms = (x) => S.remplacants(S.journee(now), x, now, S.app.doc.tasks, S.app.doc.schedule).map((y) => y.nom);
const pour = (x, nom) => S.remplacants(S.journee(now), x, now, S.app.doc.tasks, S.app.doc.schedule).find((y) => y.nom === nom);

a830('échanger : l’autre prend son heure et son temps, ce jour-là seulement, et tout revient', () => {
  pose([revient('Impro de rue', { heure: 900, duree: 90 }), revient('Maxime', { jours: [autre] }), revient('Montage', { heure: 990 })]);
  const avant = fige(), x = de('Impro de rue');
  const m = S.echanger(x, pour(x, 'Maxime'), now);
  assert.deepEqual(lues(now), [['Maxime', 900, 90], ['Montage', 990, 60]]);
  assert.deepEqual([m.heure, m.suite], [900, []]);
  assert.deepEqual(S.journee(S.addDays(now, 7)).map((y) => y.nom), ['Impro de rue', 'Montage']);
  assert.equal(leJour(demain, 'Impro de rue').debut, 900);
  m.undo();
  assert.deepEqual(fige(), avant);
});
// ---- Le « + » de Today : tout ce qui existe ----
const faceCam = (plus = {}, meta = {}) => simple('Face cam', { domain: 'Contenu', ...plus, meta: { type: 'video', formatIdees: 'face', compte: 'vidéos',
  idees: ['Un', 'Deux', 'Trois'].map((texte) => ({ texte, etat: 'reserve' })), ...meta } });
a830('le « + » : ce qui se refait, face cam comprise, puis les activités, puis le To do', () => {
  pose([simple('Compta', { priority: 0 }), revient('Story', { heure: 690 }), revient('Maxime', { jours: [autre] }), faceCam()]);
  S.app.doc.schedule.blocks = [{ id: 'b', days: [autre], start: 540, end: 600, label: '🏋️ Musculation', week: '*', fixed: true }];
  assert.deepEqual(noms(null), ['Story', 'Maxime', 'Face cam', 'Musculation', 'Compta']);
  const y = pour(null, 'Musculation'), m = S.ajouterBloc(y, now, 1020, { duree: 90 });
  assert.deepEqual(lues(now), [['Story', 690, 60], ['Musculation', 1020, 90]]);
  assert.equal(leJour(demain, 'Musculation').debut, 540);
  m.undo();
  assert.deepEqual(lues(now), [['Story', 690, 60]]);
  assert.equal(leJour(demain, 'Musculation').debut, 540);
});
a830('la face cam faite hier se reprend avec ses idées, et « Annuler » la rend comme elle était', () => {
  const hier = S.ymd(S.addDays(now, -1));
  pose([faceCam({ status: 'done', doneAt: S.dateOf(hier).getTime(), pickedOn: null }, { faits: [hier], nombres: { [hier]: 2 } })]);
  const [t] = S.app.doc.tasks, lu = () => JSON.stringify([t.status, t.doneAt, t.pickedOn, Object.entries(t.meta).sort()]), avant = lu();
  assert.deepEqual(noms(null), ['Face cam']);
  const m = S.prevoirA(t, now, 900, ['Un', 'Trois']);
  assert.deepEqual([t.status, t.pickedOn, t.meta.themes[S.ymd(now)], t.meta.nombres], ['todo', S.ymd(now), ['Un', 'Trois'], { [hier]: 2 }]);
  assert.deepEqual(lues(now), [['Face cam', 900, 60]]);
  m.undo();
  assert.equal(lu(), avant);
  S.setCount(t, 1, now);
  assert.deepEqual(noms(null), []);
});
a830('échanger deux tâches de la journée : chacune prend l’heure de l’autre, et la suite se pousse', () => {
  pose([revient('Impro', { heure: 900 }), revient('Maxime', { heure: 540, duree: 120 }), revient('Montage', { heure: 960 })]);
  const avant = fige(), x = de('Impro');
  const m = S.echanger(x, pour(x, 'Maxime'), now);
  assert.deepEqual(lues(now), [['Impro', 540, 60], ['Maxime', 900, 120], ['Montage', 1020, 60]]);
  assert.deepEqual([m.heure, m.suite], [900, [['Impro', 540], ['Montage', 1020]]]);
  assert.deepEqual(S.app.doc.tasks.map((t) => t.meta.heure), [900, 540, 960]);
  m.undo();
  assert.deepEqual(fige(), avant);
});
a830('rien d’autre ne bouge, même ce qui se chevauchait déjà ; plus longue, seul ce qui dépasse pousse', () => {
  const jour = (long) => pose([revient('Impro', { heure: 900 }), revient('Maxime', { jours: [autre], ...(long && { duree: long }) }),
    revient('Montage', { heure: 960 }), revient('Lecture', { heure: 1020, duree: 150 })],
  { events: [{ ...event('g', 870, '🎭 Répétition'), duree: 45 }, { ...event('z', 1140, '🎭 Spectacle'), duree: 60 }] });
  const debuts = () => Object.fromEntries(S.journee(now).map((y) => [y.nom, y.debut]));
  const avec = (nom) => S.echanger(de('Impro'), pour(de('Impro'), nom), now);
  jour();
  const avant = fige(), m = avec('Maxime');
  assert.deepEqual(debuts(), { Répétition: 870, Maxime: 900, Montage: 960, Lecture: 1020, Spectacle: 1140 });
  assert.deepEqual([m.heure, m.suite], [900, []]);
  m.undo();
  assert.deepEqual(fige(), avant);
  const n = avec('Montage');
  assert.deepEqual([debuts(), n.suite], [{ Répétition: 870, Montage: 900, Impro: 960, Lecture: 1020, Spectacle: 1140 }, [['Impro', 960]]]);
  jour(90);
  avec('Maxime');
  assert.deepEqual(debuts(), { Répétition: 870, Maxime: 900, Montage: 990, Spectacle: 1140, Lecture: 1200 });
});
a830('échanger avec la musculation : un jour où elle n’est pas, son créneau à elle ne bouge pas', () => {
  const bloc = { id: 'b', week: '*', days: [autre], start: 540, end: 600, label: '🏋️ Musculation' };
  pose([revient('Impro', { heure: 900, duree: 90 })], { since: 0, blocks: [bloc], events: [] });
  const avant = fige(), x = de('Impro');
  const m = S.echanger(x, pour(x, 'Musculation'), now);
  assert.deepEqual(lues(now), [['Musculation', 900, 60]]);
  assert.deepEqual(lues(demain), [['Musculation', 540, 60], ['Impro', 900, 90]]);
  assert.deepEqual({ ...S.app.doc.schedule.blocks[0] }, bloc);
  // Dans l'autre sens : elle laisse sa place, et reste les autres jours.
  const y = de('Musculation'), r = S.echanger(y, pour(y, 'Impro'), now);
  assert.deepEqual(lues(now), [['Impro', 900, 90]]);
  r.undo();
  assert.deepEqual(lues(now), [['Musculation', 900, 60]]);
  m.undo();
  assert.deepEqual(fige(), avant);
});
a830('l’heure de l’autre est déjà passée : elle prend la place, rien ne part ce matin', () => {
  const bloc = { id: 'b', week: '*', days: [sem], start: 480, end: 540, label: '🏋️ Musculation' }, tot = S.app.now;
  S.app.now = tot + 2 * 3600e3;
  pose([revient('Impro', { heure: 900, duree: 90 }), revient('Story', { heure: 540, duree: 30 })], { since: 0, blocks: [bloc], events: [] });
  const avant = fige();
  for (const [nom, reste, long] of [['Musculation', ['Story', 540, 30], 60], ['Story', ['Musculation', 480, 60], 30]]) {
    const x = de('Impro'), m = S.echanger(x, pour(x, nom), now);
    assert.deepEqual([lues(now), m.heure], [[reste, [nom, 900, long]], 900]);
    m.undo();
    assert.deepEqual(fige(), avant);
  }
  // À 8 h 30, elle n'est pas finie : les deux échangent leur heure.
  S.app.now = tot;
  const x = de('Impro');
  S.echanger(x, pour(x, 'Musculation'), now);
  assert.deepEqual([de('Impro').debut, de('Musculation').debut], [480, 900]);
});
a830('une tâche à faire une fois retourne dans To do ; une date s’en va, et revient', () => {
  pose([simple('Virement', { pickedOn: auj, meta: { heures: { [auj]: 600 } } }), simple('Dossier')], { events: [event('a', 840, 'Tri')] });
  const avant = fige(), x = de('Virement');
  const un = S.echanger(x, pour(x, 'Dossier'), now);
  assert.deepEqual([de('Virement'), de('Dossier').debut, S.dansTodo(S.app.doc.tasks[0]), S.dansTodo(S.app.doc.tasks[1])], [undefined, 600, true, false]);
  const tri = de('Tri'), deux = S.echanger(tri, pour(tri, 'Virement'), now);
  assert.deepEqual(lues(now), [['Dossier', 600, 60], ['Virement', 840, 60]]);
  deux.undo();
  un.undo();
  assert.deepEqual(fige(), avant);
});
a830('sans heure, elle laisse sa place ; l’autre prend la première libre', () => {
  pose([revient('Impro'), revient('Maxime', { jours: [autre] }), revient('Montage', { heure: 600 })]);
  const avant = fige(), x = de('Impro');
  assert.deepEqual([x.debut, noms(x)], [null, ['Maxime']]); // « Montage » a déjà sa place
  const m = S.echanger(x, pour(x, 'Maxime'), now);
  assert.deepEqual([de('Impro'), de('Maxime').debut === m.heure, m.heure > 0], [undefined, true, true]);
  m.undo();
  assert.deepEqual(fige(), avant);
});
a830('ce qu’on propose : ce qui revient, la musculation, puis le To do ; ni soi, ni le fait, ni un rendez-vous', () => {
  const b = (id, label, jours = [1, 2, 3, 4, 5, 6, 7], week = '*') => ({ id, week, days: jours, start: 1080, end: 1140, label });
  pose([revient('Impro', { heure: 900 }), revient('Maxime · Short', { jours: [autre] }), { ...revient('Compliment'), priority: 1 },
    revient('Aperçu', { apercuIdees: true }), simple('Dossier'), { ...simple('Fini'), status: 'done', doneAt: Date.now() }, { ...simple('Parti'), deleted: true }],
  { since: 0, events: [], blocks: [b('a', '🏋️ Musculation', [autre], 'a'), b('c', '🏋️ Musculation', [autre], 'b'), b('d', 'Maximes + deux mots', [autre]), b('e', '🎭 Répétition Destiny', [autre])] });
  assert.deepEqual(noms(de('Impro')), ['Compliment', 'Maxime · Short', 'Musculation', 'Dossier']);
  // Le bloc mis un autre jour y reste : c'est celui de l'autre semaine qui vient.
  const a = S.weekOf(now), sien = a === 'a' ? 'a' : 'c';
  assert.equal(pour(de('Impro'), 'Musculation').bloc.id, sien);
  S.moveBlock(sien, auj, dem, 600, 60);
  assert.equal(pour(de('Impro'), 'Musculation').bloc.id, sien === 'a' ? 'c' : 'a');
});
a830('ce qui laisse sa place : ni un appel, ni une échéance du jour, ni un rendez-vous, ni un rappel, ni le fait', () => {
  pose([revient('Impro', { heure: 900 }), simple('Appeler', { call: true, pickedOn: auj }), simple('Impôts', { meta: { avant: auj } }), simple('Virement', { pickedOn: auj })],
    { events: [event('a', 540, 'Tri'), event('b', 1140, '🎭 Répétition Destiny'), { ...event('r', 600, 'Loyer'), rappel: true, done: false }] });
  const va = Object.fromEntries(S.journee(now).map((x) => [x.nom, S.echangeable(x, now)]));
  assert.deepEqual(va, { Impro: true, Appeler: false, 'Impôts': false, Virement: true, Tri: true, 'Répétition Destiny': false, Loyer: false });
  assert.equal(S.echangeable({ ...de('Impro'), faite: true }, now), false);
});
