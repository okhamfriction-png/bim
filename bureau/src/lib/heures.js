// La journée, heure par heure : les tâches du jour et l'agenda ne font qu'un. Une tâche a une heure (posée
// ce jour-là, habituelle, ou dite par l'agenda) et une durée ; une ligne d'agenda qui nomme une tâche du
// jour lui donne la sienne et s'efface, pour ne rien lire deux fois. On sait alors combien il y a de
// travail effectif dans la journée, et on peut la décaler d'un bloc.
// Même logique que sur le téléphone (lib/heures.dart), à faire évoluer ensemble.
import { ymd, hm, repeats, prioOf, catOf, runs, daysLeft, isOpen, weekOf } from './store.svelte.js';
import { lookOf, guessLook, eventGenre, eventLook, sansAccents } from './types.js';
import { seRefait, seReprend } from './themes.js';

/** Une journée pleine : huit heures de travail effectif, sans le sport, le café ni les pauses. */
export const JOURNEE_PLEINE = 8 * 60;
/** Une ligne d'agenda sans fin dure jusqu'à la suivante, mais pas plus. */
const DUREE_MAX = 3 * 60;

// ---- L'heure d'une tâche ----
/** Les heures posées jour par jour (aaaa-mm-jj → minutes). */
export const heuresDe = (t) => t.meta?.heures ?? {};
/** L'heure habituelle d'une tâche qui revient ; null si elle n'en a pas. */
export const heureDe = (t) => (repeats(t) ? t.meta?.heure ?? null : null);
/** L'heure qu'il lui a donnée pour ce jour-là : celle du jour, sinon l'habituelle. */
export const heureLe = (t, d) => heuresDe(t)[ymd(d)] ?? heureDe(t);
/** La durée qu'il lui a donnée, en minutes. */
export const dureeDe = (t) => t.meta?.duree ?? null;
export const dureeDOffice = (t) => dureeDe(t) ?? (t.call ? 30 : 60);

/** Les sujets qui ne sont pas du travail. */
const REPOS = new Set(['sport', 'repas', 'sommeil', 'reveil', 'lecture', 'telephone', 'physique', 'mentale', 'famille', 'medical',
  'menage', 'linge', 'trajet', 'drague', 'achat', 'installation', 'rappel', 'evenement']);
const PAUSE = /\b(temps libre|pause|cafe|detente|repos|sieste|douche)\b/;
/** Compte-t-elle dans les huit heures ? Ce qu'il a choisi, sinon : la mission, le contenu et Destiny, oui ;
 *  le personnel, le sport, le ménage, non. */
export const compteCommeTravail = (t) =>
  t.meta?.travail ?? (['Mission', 'Contenu', 'Destiny'].includes(catOf(t)) && !REPOS.has(lookOf(t)));

// ---- Les noms : qui parle de quoi ----
export const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s);
/** Un nom sans son émoji de tête. */
export function sansEmoji(nom) {
  const t = nom.replace(/^[^\p{L}\p{N}«"“([@#+]+/u, '').trim();
  return t || nom.trim();
}
const PETITS = new Set(['de', 'du', 'des', 'd', 'la', 'le', 'les', 'l', 'un', 'une', 'et', 'en', 'a', 'au', 'aux', 'puis', 'pour', 'avec', 'sur', 'dans']);
/** Les mots qui comptent d'un texte : sans accents, sans pluriel, sans petits mots. */
export const motsDe = (s) => sansAccents(s).split(/[^a-z0-9]+/).filter((w) => w && !PETITS.has(w))
  .map((w) => (w.length > 3 && w.endsWith('s') ? w.slice(0, -1) : w));

const A_HEURE = /^(\d{1,2}) ?h ?(\d{2})?\s+(?=\S)/;
const MINUTES = /^\d+ ?min\b/;
/** Ce que dit une ligne d'agenda, morceau par morceau : « Réveil · 7 h 30 story et prospects » en a deux, le
 *  second avec son heure à lui. « 15 min d'échauffement » n'est qu'un détail. */
const morceaux = (nom) => nom.replaceAll('\u00a0', ' ').split('·').map((x) => x.trim()).filter(Boolean).map(sansEmoji)
  .filter((m) => !MINUTES.test(m)).map((m) => {
    const h = A_HEURE.exec(m);
    return h ? [Number(h[1]) * 60 + Number(h[2] ?? 0), m.slice(h[0].length)] : [null, m];
  });

/** Où le nom de la tâche se lit dans la ligne : [place, son heure à elle s'il y en a une]. `large` : son premier
 *  mot en tête d'un morceau suffit (« Trame courte » est la trame YouTube, qui revient). */
function nommee(ligne, t, large) {
  const nom = motsDe(sansEmoji(t.title).split('·')[0]);
  if (!nom.length) return null;
  for (const [i, [heure, m]] of morceaux(ligne).entries()) {
    const mots = motsDe(m);
    if (large ? nom[0].length > 3 && mots[0] === nom[0] : nom.every((x) => mots.includes(x))) return [i * 100 + mots.indexOf(nom[0]), heure];
  }
  return null;
}

/** Une ligne d'agenda sans tâche est-elle du travail ? Un sujet de travail quelque part, oui ; une pause, le sport
 *  ou la lecture en tête, non. Sans rien de reconnu, `sinon` : un bloc fixe en est, une date non. */
export function travailDit(nom, sinon = true) {
  const l = morceaux(nom).filter(([h]) => h == null).map(([, m]) => m);
  const sujets = l.map(guessLook);
  if (sujets.some((k) => k && !REPOS.has(k))) return true;
  if (!l.length || REPOS.has(sujets[0]) || PAUSE.test(sansAccents(l[0]))) return false;
  return sinon;
}

/** Une ligne d'agenda se lit comme une tâche : son nom, puis ses détails en petit. Ce qui a son heure à lui
 *  (« 7 h 30 story ») n'y est pas quand une tâche l'a pris. */
export function nomEtDetail(nom, sansHeures = false) {
  const l = morceaux(nom).filter(([h]) => h == null || !sansHeures).map(([h, m]) => (h == null ? m : `${hm(h)} ${m}`));
  return l.length ? [cap(l[0]), l.slice(1).join(' · ')] : [sansEmoji(nom), ''];
}
/** Un rendez-vous avec d'autres (une répétition, un spectacle, un entretien, le médecin) ne se décale pas. */
function rendezVous(nom) {
  const g = eventGenre(morceaux(nom)[0]?.[1] ?? '').genre;
  return !!g && g !== 'appel';
}

// ---- La journée ----
/** Une ligne : { sorte, cle, nom, debut, duree, detail, tache, bloc, fiche, faite, travail, fixe, libre, rang, sujet }.
 *  `debut` : en minutes ; null, pas encore placée ; -1, toute la journée ; -2, un rappel d'un jour d'avant. `fixe` :
 *  son heure ne dépend pas de lui. `libre` : du temps libre, une journée décalée le grignote d'abord. */
const ligne = (sorte, cle, nom, debut, duree, plus = {}) =>
  ({ sorte, cle, nom, debut, duree, detail: '', faite: false, travail: false, fixe: false, libre: false, rang: 0, sujet: 'evenement', ...plus });
export const placee = (x) => x.debut != null && x.debut >= 0;
/** Jour de l'an, congés : rien à y faire. Elle se lit en tête de Today, jamais dans la liste. */
export const entiere = (x) => x.debut === -1;
export const finDe = (x) => (x.debut ?? 0) + x.duree;
/** Se coche-t-elle ? Un repère et une journée entière se lisent, c'est tout. */
export const seCoche = (x) => x.sorte !== 'repere' && !entiere(x);
/** Une tâche qui n'est pas encore dans la journée, prête à y prendre son heure. */
export const aPlacer = (t, d) => ligne('tache', `t:${t.id}`, t.title, heureLe(t, d), dureeDOffice(t),
  { tache: t, travail: compteCommeTravail(t), sujet: lookOf(t) });
/** Ce qui désigne un événement Google ce jour-là : une série en a un par jour. */
export const cleGoogle = (e, jour) => `g:${e.a}|${e.u}|${jour}|${e.s}`;

/** Tout ce que porte un jour, fait ou pas, dans l'ordre des heures ; en tête, ce qui n'en a pas encore.
 *  `agenda` : ce que rend dayItems. `restent` : les tâches à faire ce jour-là ; `faites` et `retirees` (« pas
 *  aujourd'hui ») gardent leur ligne d'agenda pour elles, sinon elle reviendrait. `cochees` : les lignes cochées. */
export function composerJour(d, { agenda, restent, faites = [], retirees = [], google = [], rappels = [], cochees = new Set() }) {
  const jour = ymd(d);
  const brut = agenda.filter((x) => x.type === 'bloc' || x.type === 'date')
    .map((x) => ({ ...x, bloc: x.type === 'bloc' ? x : null, prises: [], heuresPrises: false }))
    .sort((a, b) => a.origine - b.origine);
  // Une date n'a pas de fin : elle dure jusqu'à la ligne suivante, là où l'agenda les avait mises. Ce qui est parti
  // ailleurs compte encore, ce qui vient d'un autre jour ne compte pas : les autres lignes ne changent pas de durée.
  const bornes = agenda.filter((x) => x.type !== 'repere' && !x.venu).map((x) => x.origine);
  const duree = (x) => {
    if (x.duree != null) return x.duree;
    const suite = bornes.filter((o) => o > x.origine);
    return suite.length ? Math.min(DUREE_MAX, Math.min(...suite) - x.origine) : 60;
  };

  // Qui est nommé où : le nom entier d'abord, puis le premier mot pour ce qui revient.
  const dites = new Map(), placees = new Set();
  for (const large of [false, true]) {
    for (const t of [...restent, ...faites, ...retirees]) {
      if (placees.has(t.id) || (large && !repeats(t))) continue;
      for (const x of brut) {
        const n = nommee(x.label, t, large);
        if (!n) continue;
        const [place, heure] = n;
        // Retirée, elle ne garde que l'heure écrite pour une autre : « 7 h 30 story » reste à 7 h 30.
        if (x.fiche?.retire && heure == null) continue;
        placees.add(t.id);
        if (heure != null) {
          x.heuresPrises = true;
          dites.set(t.id, { debut: heure, duree: 30, rang: place, bloc: null });
        } else x.prises.push([t, place]);
        break;
      }
    }
  }
  for (const x of brut) {
    // « Relance pro puis révision IT » : l'une après l'autre, à parts égales.
    const la = x.prises.filter(([t]) => !retirees.includes(t)).sort((a, b) => a[1] - b[1]);
    if (!la.length) continue;
    const part = Math.max(15, Math.floor(Math.floor(duree(x) / la.length) / 15) * 15);
    la.forEach(([t, place], i) => dites.set(t.id, { debut: x.start + i * part, duree: part, rang: place, bloc: x.bloc }));
  }

  const tache = (t, faite) => {
    const dit = dites.get(t.id);
    const long = t.meta?.durees?.[jour] ?? dureeDe(t) ?? dit?.duree ?? (t.call ? 30 : 60);
    let debut = heureLe(t, d) ?? dit?.debut ?? null;
    // Faite sans avoir eu d'heure : celle où elle a été cochée.
    if (debut == null && faite && !repeats(t) && t.doneAt) {
      const x = new Date(t.doneAt);
      debut = Math.max(0, x.getHours() * 60 + x.getMinutes() - long);
    }
    return ligne('tache', `t:${t.id}`, t.title, debut, long, { tache: t, bloc: dit?.bloc ?? null, faite,
      travail: compteCommeTravail(t), rang: 1000 + prioOf(t) * 1000 + (dit?.rang ?? 900), sujet: lookOf(t) });
  };
  const agendaDit = (x) => {
    const [nom, detail] = nomEtDetail(x.label, x.heuresPrises);
    const travail = x.fiche?.travail ?? travailDit(x.label, !!x.bloc);
    return ligne(x.type, x.cle, nom, x.start, duree(x), { detail, bloc: x.bloc, fiche: x.fiche ?? null,
      faite: cochees.has(x.cle) || !!x.tenu, travail, fixe: rendezVous(x.label), libre: !travail && PAUSE.test(sansAccents(x.label)),
      sujet: guessLook(nom) ?? guessLook(detail) ?? (x.bloc ? 'mission' : 'evenement') });
  };
  const evenement = (e) => ligne('google', cleGoogle(e, jour), eventGenre(e.t).name, e.j ? -1 : e.s, e.j ? 0 : Math.max(0, e.e - e.s),
    { fiche: e, faite: cochees.has(cleGoogle(e, jour)), travail: !e.j && !REPOS.has(eventLook(e.t)), fixe: true, sujet: eventLook(e.t) });

  // Les retards, puis ce qui reste à placer, puis la journée entière, puis les heures.
  const place = (x) => (x.debut === -2 ? -4 : x.debut ?? -3);
  return [
    ...restent.map((t) => tache(t, false)),
    ...faites.map((t) => tache(t, true)),
    ...brut.filter((x) => !x.prises.length && !x.fiche?.retire).map(agendaDit),
    ...google.map(evenement),
    ...agenda.filter((x) => x.type === 'repere').map((x) => ligne('repere', `h:${x.id}`, sansEmoji(x.label), x.start, 0,
      { bloc: x, fixe: true, sujet: guessLook(x.label) ?? 'famille' })),
    ...rappels.map((e) => ligne('rappel', `r:${e.id}`, e.label, e.date < jour && !e.repeat ? -2 : e.start, 0,
      { fiche: e, faite: e.done === true, fixe: true, rang: 9000, sujet: guessLook(e.label) ?? 'rappel' })),
  ].sort((a, b) => place(a) - place(b) || a.rang - b.rang);
}

// ---- Les huit heures ----
/** Le travail d'une journée, en morceaux [début, fin, fait] : deux choses en même temps ne comptent qu'une fois. */
export function travailDe(l) {
  const t = l.filter((x) => x.travail && placee(x) && x.duree > 0);
  const bords = [...new Set(t.flatMap((x) => [x.debut, finDe(x)]))].sort((a, b) => a - b);
  const out = [];
  for (let i = 0; i + 1 < bords.length; i++) {
    const a = bords[i], b = bords[i + 1];
    const la = t.filter((x) => x.debut <= a && finDe(x) >= b);
    if (!la.length) continue;
    const fait = la.every((x) => x.faite), avant = out.at(-1);
    if (avant && avant[1] === a && avant[2] === fait) avant[1] = b;
    else out.push([a, b, fait]);
  }
  return out;
}
/** Les minutes de travail effectif de la journée, faites et à faire. Ce qui n'a pas d'heure n'y est pas encore ; ce
 *  qui a été fait sans en avoir compte quand même. */
export const minutesDeTravail = (l) => travailDe(l).reduce((n, [a, b]) => n + b - a, 0)
  + l.filter((x) => x.travail && x.faite && x.debut == null).reduce((n, x) => n + x.duree, 0);
/** L'heure où finit le travail ; null s'il n'y en a pas. */
export const finDuTravail = (l) => travailDe(l).at(-1)?.[1] ?? null;

/** « 7 h 30 », « 45 min ». */
export const dur = (m) => (m < 60 ? `${m} min` : hm(m));
/** Une heure qui peut passer minuit : « 25 h » se lit « 1 h ». */
export const heureDite = (m) => hm(m % 1440);
/** Où en est une journée : son travail, ce qui manque aux huit heures, la couleur et les mots qui le disent. */
export function compteDe(l) {
  const travail = minutesDeTravail(l), manque = Math.max(0, JOURNEE_PLEINE - travail), fin = finDuTravail(l);
  return {
    travail, manque, fin, plein: !manque,
    couleur: !manque ? '#22c55e' : manque <= 120 ? '#f59e0b' : 'var(--p0)',
    dit: travail ? `${dur(travail)} de travail` : 'Aucun travail prévu',
    suite: [manque ? `Il manque ${dur(manque)}` : '', fin == null ? '' : `${manque ? 'fin' : 'Fin'} à ${heureDite(fin)}`].filter(Boolean).join(' · '),
  };
}
/** Les premiers trous de la journée où loger ce qui manque ; le temps libre en est un. */
export function trous(l, manque, depuis) {
  const pris = l.filter((x) => placee(x) && x.duree > 0 && !x.libre).map((x) => [x.debut, finDe(x)]).sort((a, b) => a[0] - b[0]);
  const out = [];
  let t = depuis, reste = manque;
  for (const [a, b] of [...pris, [1440, 1440]]) {
    if (reste <= 0) break;
    if (a > t) {
      const n = Math.min(reste, a - t);
      out.push([t, t + n]);
      reste -= n;
    }
    t = Math.max(t, b);
  }
  return out;
}

// ---- Décaler ----
/** Ce que « Décaler » peut bouger, dans l'ordre : ni les rendez-vous, ni ce qui est fait. */
const mobiles = (l) => l.filter((x) => placee(x) && !x.faite && !x.fixe && ['tache', 'bloc', 'date'].includes(x.sorte));
/** Par quoi commence ce qui reste de la journée : le premier travail pas encore fait. */
export const premiereDe = (l) => mobiles(l).find((x) => x.travail) ?? mobiles(l)[0] ?? null;

/** Commencer à `h` : tout ce qui reste glisse d'autant. Le temps libre se laisse grignoter, un rendez-vous se
 *  contourne, et la soirée (lecture, coucher) ne bouge pas. Rend les nouvelles heures, par clé. */
export function decaler(l, h) {
  const premiere = premiereDe(l), out = new Map();
  if (!premiere || premiere.debut === h) return out;
  let ecart = h - premiere.debut;
  const fixes = l.filter((x) => x.fixe && placee(x) && x.duree > 0);
  for (const x of mobiles(l)) {
    if (x.debut < premiere.debut || (!x.travail && x.debut >= 20 * 60)) continue;
    let n = x.debut + ecart;
    if (ecart > 0) {
      for (const f of fixes) {
        const avant = x.debut < finDe(f) && f.debut < finDe(x); // déjà en même temps : c'était voulu
        if (avant || n >= finDe(f) || f.debut >= n + x.duree) continue;
        ecart += finDe(f) - n;
        n = finDe(f);
      }
    }
    n = Math.min(23 * 60 + 30, Math.max(0, n));
    if (n !== x.debut) out.set(x.cle, n);
    if (ecart > 0 && x.libre) ecart = Math.max(0, ecart - x.duree);
  }
  return out;
}
/** La journée telle qu'elle serait avec ces heures-là : de quoi montrer avant de décider. */
export const avecHeures = (l, heures) => l.map((x) => (heures.has(x.cle) ? { ...x, debut: heures.get(x.cle) } : x))
  .sort((a, b) => (a.debut ?? -3) - (b.debut ?? -3));

/** La prochaine heure pleine où rien n'est prévu ; à défaut, la prochaine heure pleine. */
export function heureLibre(l, d, now) {
  const debut = ymd(d) === ymd(now) ? Math.min(23, now.getHours() + 1) : 9;
  for (let h = debut; h <= 21; h++) {
    if (!l.some((x) => placee(x) && !x.faite && x.debut < (h + 1) * 60 && Math.max(finDe(x), x.debut + 1) > h * 60)) return h * 60;
  }
  return debut * 60;
}
/** Les demi-heures où quelque chose est déjà prévu. */
export const heuresPrises = (l, sauf = '') => new Set(Array.from({ length: 48 }, (_, i) => i * 30).filter((h) =>
  l.some((x) => x.cle !== sauf && placee(x) && !x.faite && !x.libre && x.duree > 0 && x.debut < h + 30 && finDe(x) > h)));

/** Les lignes placées d'une grille horaire, avec leur retrait : celle qui commence pendant une autre se pose un cran
 *  plus loin, pour qu'on voie encore celle du dessous. */
export function retraits(l) {
  const out = [];
  for (const x of l.filter((x) => placee(x) && x.duree > 0).sort((a, b) => a.debut - b.debut || b.duree - a.duree)) {
    const la = out.filter(([y]) => finDe(y) > x.debut).map(([, n]) => n);
    let n = 0;
    while (la.includes(n)) n++;
    out.push([x, n]);
  }
  return out;
}

export const etirable = x => placee(x) && !x.faite && !x.fixe && x.duree > 0 && ['tache','date','bloc'].includes(x.sorte);

// ---- Jamais deux lignes à la même heure ----
/** Le réveil se fait avec ce qui l'accompagne : lui seul partage son heure. */
const pousse = (x) => etirable(x) && x.sujet !== 'reveil';
const rendezVousDe = (l) => l.filter((y) => placee(y) && !y.faite && y.fixe && y.duree > 0);
/** Ce qui commençait à partir de `h` et se trouve encore là avant `fin` passe après, l'un derrière l'autre ; un trou
 *  absorbe le décalage, un rendez-vous se contourne. Rend les nouvelles heures, et où tout finit. */
function suivre(l, x, h, debut, fin) {
  const fixes = rendezVousDe(l), heures = new Map();
  for (const y of l) {
    if (y.cle === x.cle || !pousse(y) || y.debut < h || finDe(y) <= debut) continue;
    if (y.debut >= fin) break;
    for (const f of fixes) if (fin < finDe(f) && fin + y.duree > f.debut) fin = finDe(f);
    heures.set(y.cle, fin);
    fin += y.duree;
  }
  return [heures, fin];
}
/** Poser `x` à `h` : ce qui s'y trouve passe après, et la suite glisse tant qu'il le faut. Si quelque chose est déjà
 *  commencé à cette heure-là, ou si c'est un rendez-vous, `x` vient juste derrière. Rend l'heure qu'elle prend vraiment,
 *  et celles des lignes qu'elle pousse. Un rappel n'occupe rien : il ne pousse personne. */
export function poser(l, x, h, duree = x.duree) {
  if (!duree || !['tache', 'bloc', 'date'].includes(x.sorte)) return { heure: h, suite: new Map() };
  const avant = [...rendezVousDe(l), ...l.filter((y) => pousse(y) && !y.libre && y.debut < h)].filter((y) => y.cle !== x.cle);
  let n = h;
  for (const _ of avant) for (const y of avant) if (y.debut <= n && n < finDe(y)) n = finDe(y);
  const tard = 23 * 60 + 30;
  n = Math.min(n, Math.max(h, tard));
  const [suite] = suivre(l, x, h, n, n + duree);
  return { heure: n, suite: new Map([...suite].map(([k, v]) => [k, Math.min(v, tard)])) };
}
/** Allonger une ligne : seul ce qui déborde pousse la suite. null si le geste empiète sur un rendez-vous ou fait
 *  déborder la journée. */
export function cascade(lignes, x, minutes) {
  if (!etirable(x) || minutes < 15 || x.debut + minutes > 1440) return null;
  if (minutes <= x.duree) return new Map();
  const fin = x.debut + minutes;
  if (rendezVousDe(lignes).some((y) => y.debut < fin && finDe(y) > finDe(x))) return null;
  const [heures, bout] = suivre(lignes, x, x.debut, x.debut, fin);
  return bout > 1440 ? null : heures;
}
/** Où poser une ligne dans un autre jour : à [h], son heure à elle, si la place y est ; sinon à la première heure où
 *  elle tient sans rien pousser. La journée est pleine : [h] quand même, et la suite se décale. */
function heureVoulue(la, x, h, d, now) {
  const croise = (y, n) => y.cle !== x.cle && placee(y) && !y.faite && y.duree > 0 && y.debut < n + x.duree && finDe(y) > n;
  if (h != null) {
    const p = poser(la, x, h);
    if (p.heure === h && !p.suite.size && !la.some((y) => y.fixe && croise(y, h))) return h;
  }
  for (let n = ymd(d) === ymd(now) ? now.getHours() + 1 : 9; n <= 21; n++) if (!la.some((y) => croise(y, n * 60))) return n * 60;
  return h ?? heureLibre(la, d, now);
}
/** L'heure à proposer pour une tâche : celle qu'elle a déjà ce jour-là, sinon celle d'aujourd'hui si la place y est. */
export function heureProposee(la, auj, t, d, now) {
  const dans = (l) => l.find((x) => x.cle === `t:${t.id}` && placee(x))?.debut;
  return dans(la) ?? heureVoulue(la, aPlacer(t, d), dans(auj), d, now);
}
/** La même chose pour une ligne d'agenda qui change de jour. */
export const heureAilleurs = (la, x, d, now) => heureVoulue(la, x, placee(x) ? x.debut : x.fiche?.start, d, now);
/** « 14 h : Défi social · Ben à 15 h 15 » : où va la ligne, et ce qu'elle a poussé. `quand` : son jour. */
export function ditMise({ heure, suite }, nom, { quand = '', toujours = false } = {}) {
  const court = (s) => sansEmoji(s).split(' · ')[0].trim();
  const reste = !suite.length ? '' : suite.length === 1 ? ` · ${court(suite[0][0])} à ${hm(suite[0][1])}` : ' · la suite se décale';
  return `${quand}${hm(heure)}${toujours ? ', chaque fois' : ''} : ${reste ? court(nom) : nom}${reste}`;
}

// ---- Échanger ----
/** Peut-elle laisser sa place à une autre ce jour-là ? Ni un rendez-vous, ni un rappel, ni ce qui est fait ; un appel ou
 *  une échéance du jour y sont d'office. */
export function echangeable(x, d) {
  if (x.faite || x.fixe) return false;
  const t = x.tache;
  if (x.sorte === 'tache') return repeats(t) || (!t.call && t.pickedOn === ymd(d) && !(runs(t) && daysLeft(t, d) <= 0));
  return x.sorte === 'bloc' || x.sorte === 'date';
}
/** Les deux changent-elles d'heure l'une avec l'autre ? Il faut que `y` ait la sienne ce jour-là (ailleurs, ce n'est que son
 *  habitude), et qu'elle ne soit pas déjà passée : on n'envoie rien ce matin. */
export const croisent = (la, x, y, d, now) => placee(x) && placee(y) && la.some((z) => z.cle === y.cle)
  && !(ymd(d) === ymd(now) && finDe(y) <= now.getHours() * 60 + now.getMinutes() && x.debut > y.debut);
/** `x` a pris la place d'une autre, qui durait `place` : seul ce qui en dépasse pousse la suite. Rien d'autre ne bouge, même
 *  ce qui se chevauchait déjà. */
export function deborder(la, x, place) {
  if (x.duree <= place) return new Map();
  const fin = x.debut + place;
  return new Map([...suivre(la, x, fin, fin, finDe(x))[0]].map(([k, v]) => [k, Math.min(v, 23 * 60 + 30)]));
}
/** Ce qui peut prendre la place de `x` : ce qui revient, les activités de l'agenda (la musculation), puis le To do. Ce qui
 *  a déjà son heure ce jour-là la garde ici : les deux échangent. `la` : la journée ; `agenda` : ses blocs et ses
 *  déplacements. Comme lib/heures.dart. */
export function remplacants(la, x, d, taches, { blocks = [], moves = [] } = {}) {
  const jour = ymd(d);
  const l = taches.filter((t) => !t.deleted && !t.meta?.apercuIdees && t.meta?.agenda == null && seReprend(t))
    .sort((a, b) => prioOf(a) - prioOf(b) || (a.rank ?? 0) - (b.rank ?? 0));
  // Une ligne sans heure n'a rien à échanger : elle ne peut que laisser sa place.
  const va = (y) => (y.debut == null ? !y.faite : (!x || placee(x)) && etirable(y));
  const revient = [], todo = [];
  for (const t of l) {
    if (t.id === x?.tache?.id) continue;
    const ici = la.find((y) => y.tache?.id === t.id);
    if (!ici || va(ici)) (seRefait(t) ? revient : todo).push(ici ?? aPlacer(t, d));
  }
  const noms = new Set(x?.sorte === 'bloc' ? [x.nom] : []);
  const sienne = (b) => (b.week ?? '*') === '*' || b.week === weekOf(d);
  const fixes = blocks.filter((b) => b.fixed !== false && b.end > b.start);
  for (const b of [...fixes.filter(sienne), ...fixes.filter((b) => !sienne(b))]) {
    const [nom, detail] = nomEtDetail(b.label);
    // Un rendez-vous ne se met pas à la place d'autre chose ; un bloc qui nomme une tâche, c'est elle.
    if (noms.has(nom) || rendezVous(b.label) || l.some((t) => nommee(b.label, t, false) || (repeats(t) && nommee(b.label, t, true)))) continue;
    const ici = la.find((y) => (y.sorte === 'bloc' || y.sorte === 'date') && y.nom === nom);
    // Mis un autre jour, il y reste : un bloc du même nom prend le relais.
    if (!ici && moves.some((m) => m.key === `${b.id}|${jour}` && m.toDate)) continue;
    noms.add(nom);
    if (ici && !va(ici)) continue;
    revient.push(ici ?? ligne('bloc', `b:${b.id}|${jour}`, nom, null, b.end - b.start, { detail, travail: travailDit(b.label),
      bloc: { id: b.id, orig: jour, start: b.start, end: b.end }, sujet: guessLook(nom) ?? guessLook(detail) ?? 'mission' }));
  }
  return [...revient, ...todo];
}
