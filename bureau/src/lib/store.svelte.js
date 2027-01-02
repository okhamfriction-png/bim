import { lookOf } from './types.js';
import { advance, faceCam } from './idees.js';
import { fromPublier, keepVideo } from './video.js';
import { themesSet, setThemes, themePlanned } from './themes.js';
// État de Bim sur le bureau : même fichier backlog.json que l'appli du téléphone
// (dépôt GitHub privé), mêmes règles de fusion. Le bureau ne modifie que les tâches ;
// l'agenda est lu tel quel. Seul réglage partagé qu'il écrit : le barème des points par type.
import { blankDaily, keepDay, keptOn, rollTo, subsOn, tickedPast } from './jours.js';

export const PRIO = ['P0', 'P1', 'P2', 'P3'];
/** La priorité d'une tâche, telle qu'elle se lit partout. Une ancienne P4 est une P3. */
export const prioOf = (t) => Math.min(t.priority ?? 2, 3);
export const LANES = ['Non négociable', 'Important', 'Si le temps', 'Petite tâche', 'Parking'];
export const CATS = ['Mission', 'Contenu', 'Destiny', 'Personnel', 'Parking'];
export const KINDS = {
  rue: { name: 'Rue', unit: 'blocs', coef: 3 },
  paris: { name: 'Vidéo Paris', unit: 'vidéos', coef: 2 },
  montee: { name: 'Vidéo montée', unit: 'vidéos', coef: 2 },
  short: { name: 'Short', unit: 'shorts', coef: 1 },
  rangement: { name: 'Rangement', unit: 'jours', coef: 1 },
  recap: { name: 'Récap', unit: 'récaps', coef: 3 },
  echauffement: { name: 'Échauffement', unit: 'sprints', coef: 2 },
};
/** Types payés une seule fois, quand la tâche entière est validée. */
const WHOLE = new Set(['echauffement']);

const read = (k, d) => {
  try {
    const v = localStorage.getItem(k);
    return v == null ? d : JSON.parse(v);
  } catch {
    return d;
  }
};
const write = (k, v) => {
  try {
    localStorage.setItem(k, JSON.stringify(v));
  } catch {}
};

const emptyDoc = () => ({ version: 2, tasks: [], schedule: {} });

export const app = $state({
  doc: read('bim.doc', emptyDoc()),
  // À défaut, le dépôt et le jeton déjà saisis dans l'appli web (même adresse, même navigateur).
  repo: read('bim.repo', '') || read('flutter.repo', ''),
  token: read('bim.token', '') || read('flutter.token', ''),
  sync: 'off', // off | sync | ok | error
  error: '',
  now: Date.now(),
  ui: {
    theme: 'system', // system | light | dark | auto (selon l'heure)
    darkFrom: 19, // en mode horaire : heure de passage en sombre
    lightFrom: 7, // et de retour en clair
    focus: 'jour', // la vue affichée : jour | agenda | notes | kpi
    agendaView: 'semaine', // jour | semaine
    todoPrios: [0], // les priorités cochées dans le filtre du To do
    ...read('bim.ui', {}),
  },
});

// L'heure change à la minute près, même après une veille : on regarde chaque seconde, rien ne bouge entre deux.
const minute = (t) => Math.floor(t / 60000);
setInterval(() => {
  if (minute(Date.now()) === minute(app.now)) return;
  app.now = Date.now();
  startDay();
}, 1000);

/** À l'ouverture de la page. */
export function startDay() {
  if (newDay(app.doc.tasks)) write('bim.doc', $state.snapshot(app.doc));
}

/** Passe les tâches au jour d'aujourd'hui : la veille est rangée, les vidéos repartent à blanc
 *  (jours.js). Avant la synchro, sans toucher à leur date : ce qu'un autre appareil a fait hier
 *  soir l'emporte encore. Une fois la synchro faite (`synced`), le passage est daté de minuit :
 *  il gagne sur la veille, et perd contre tout ce qui a été fait depuis. */
export function newDay(tasks, synced = false) {
  // Il est en train d'écrire : on attend qu'il ait fini, son texte reste à sa journée.
  if (document.activeElement?.matches('input, textarea, [contenteditable]')) return false;
  const now = new Date();
  const today = ymd(now);
  const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  let moved = false;
  for (const t of tasks ?? []) {
    if (rollTo(t, now)) moved = true;
    if (synced && !t.deleted && t.meta?.lot === today && (t.updatedAt ?? 0) < midnight) {
      t.updatedAt = midnight;
      moved = true;
    }
  }
  return moved;
}

/** Relié, et la dernière synchro est passée ; sinon `offWhy` dit pourquoi. */
export const connected = () => !!(app.repo && app.token) && app.sync !== 'error';
export const offWhy = () => (app.repo && app.token ? app.error : "Pas encore relié : rien ne s'affiche tant que le jeton manque.");

export function saveUi() {
  write('bim.ui', $state.snapshot(app.ui));
}

// ---- Dates ----

export const ymd = (d) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const dateOf = (s) => {
  const [y, m, d] = s.split('-').map(Number);
  return new Date(y, m - 1, d);
};
export const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
export const mondayOf = (d) => addDays(d, -((d.getDay() + 6) % 7));
export const thisMonday = () => ymd(mondayOf(new Date(app.now)));

// ---- Tâches ----

const sched = () => app.doc.schedule ?? {};
const order = (a, b) => a.priority - b.priority || (a.rank ?? 0) - (b.rank ?? 0);
export const catOf = (t) =>
  CATS.includes(t.domain) ? t.domain : t.domain === 'Travail' ? 'Mission' : 'Personnel';
export const parked = (t) => catOf(t) === 'Parking';
export const isOpen = (t) => !t.deleted && t.status === 'todo';
/** Type de points : celui choisi, sinon celui annoncé au début du titre. */
export function kindOf(t) {
  if (KINDS[t.kind]) return t.kind;
  const s = (t.title ?? '').toLowerCase();
  if (s.startsWith('rue ·')) return 'rue';
  if (s.startsWith('vidéo paris')) return 'paris';
  if (s.startsWith('vidéo montée')) return 'montee';
  if (s.startsWith('short ·')) return 'short';
  if (s.startsWith('rangement ·')) return 'rangement';
  if (s.startsWith('récap ·')) return 'recap';
  if (s.startsWith('échauffement ·')) return 'echauffement';
  return '';
}
const subs = (t) => t.subs ?? [];
export const whole = (t) => WHOLE.has(kindOf(t));
// ---- Prise d'échauffement : secondes tenues avant le premier « euh », levier joué ou non ----
export const noted = (s) => (s.data?.duree ?? 0) > 0;
export const priseOk = (s) => noted(s) && s.data.levierOk === true;
const secs = (n) => (n < 60 ? `${n} s` : n % 60 === 0 ? `${n / 60} min` : `${Math.floor(n / 60)} min ${String(n % 60).padStart(2, '0')}`);
export const priseSummary = (s) => (noted(s) ? `${secs(s.data.duree)} ${priseOk(s) ? '✓' : '✗'}` : 'Résultat');
/** Record : le plus de secondes tenues. */
export const recordOf = (t) => {
  const r = subs(t).filter(noted).map((s) => s.data.duree);
  return r.length ? Math.max(...r) : null;
};
/** Note un des 2 résultats d'une prise ; le levier est repris de la tâche. */
export function setPrise(t, s, key, v) {
  const d = { levier: t.meta?.nouveau?.at(-1) ?? 'depart', ...(s.data ?? {}) };
  if (key === 'duree') {
    const n = parseInt(v, 10);
    if (Number.isNaN(n) || n <= 0) delete d.duree;
    else d.duree = n;
  } else d[key] = !!v;
  s.data = d;
  touch(t);
}
export const unitsTotal = (t) => (whole(t) ? 1 : subs(t).length || 1);
export const unitsDone = (t) =>
  subs(t).length && !whole(t) ? subs(t).filter((s) => s.done).length : t.status === 'done' ? 1 : 0;
export const coefOf = (t) => {
  const k = kindOf(t);
  if (!k) return 0;
  // Un seul échauffement payé par semaine : le plus ancien.
  if (WHOLE.has(k) && t.sprint && app.doc.tasks.some((o) =>
      o !== t && !o.deleted && o.sprint === t.sprint && kindOf(o) === k &&
      (o.createdAt < t.createdAt || (o.createdAt === t.createdAt && o.id < t.id)))) return 0;
  return sched().points?.coef?.[k] ?? KINDS[k].coef;
};
export const plannedOf = (t) => coefOf(t) * unitsTotal(t);
export const earnedOf = (t) => coefOf(t) * unitsDone(t);

const pts = (n) => `${n} pt${n > 1 ? 's' : ''}`;
/** « 0/9 pts » ou « 2 pts », vide pour une tâche sans points. */
export function pointsLabel(t) {
  if (!kindOf(t)) return '';
  return `${earnedOf(t)}/${pts(plannedOf(t))}`;
}
/** « 0/3 blocs », vide pour une tâche sans sous-tâche à points. */
export function unitsLabel(t) {
  const k = KINDS[kindOf(t)];
  if (!k || !subs(t).length) return '';
  if (kindOf(t) === 'rue') {
    const noted = subs(t).filter(hasData);
    const ab = noted.reduce((a, s) => a + (gained(s) ?? 0), 0);
    const oui = noted.reduce((a, s) => a + (s.data.oui ?? 0), 0);
    return `${unitsDone(t)}/${unitsTotal(t)} ${k.unit}` +
      (noted.length ? ` · ${ab >= 0 ? '+' : ''}${ab} ab. · ${oui} place${oui > 1 ? 's' : ''}` : '');
  }
  return whole(t)
    ? `${subs(t).filter((s) => s.done).length}/${subs(t).length} prises${recordOf(t) != null ? ` · record ${secs(recordOf(t))}` : ''}`
    : `${unitsDone(t)}/${unitsTotal(t)} ${k.unit}`;
}
/** Points d'un groupe de tâches : « 3/13 pts » dès qu'il y en a de gagnés, sinon « 13 pts ». */
export function lanePoints(tasks) {
  const planned = tasks.reduce((a, t) => a + plannedOf(t), 0);
  const earned = tasks.reduce((a, t) => a + earnedOf(t), 0);
  return earned ? `${earned}/${pts(planned)}` : pts(planned);
}
/** « 0/3 blocs · 0/9 pts », vide pour une tâche sans points. */
export function valueLabel(t) {
  const k = KINDS[kindOf(t)];
  if (!k) return '';
  const pts = (n) => `${n} pt${n > 1 ? 's' : ''}`;
  return subs(t).length && !whole(t)
    ? `${unitsDone(t)}/${unitsTotal(t)} ${k.unit} · ${earnedOf(t)}/${pts(plannedOf(t))}`
    : pts(coefOf(t));
}

// ---- Sprints et clôture (mêmes règles que lib/store.dart) ----

// Les tâches qui reviennent remplacent les sprints : plus de clôture, plus de bilan.
export const isComplete = (t) => t.status === 'done' && subs(t).every((x) => x.done);
export const reportsOf = (t) => t.meta?.reports ?? 0;

export function setResult(t, v) {
  const x = String(v ?? '').trim();
  if (x) t.result = x;
  else delete t.result;
  touch(t);
}
// ---- Quand une tâche revient ----

export const repeatOf = (t) => t.meta?.repete ?? '';
export const repeats = (t) => ['jours', 'mois', 'an', 'dates'].includes(repeatOf(t));
export const repeatDays = (t) => (Array.isArray(t.meta?.jours) ? t.meta.jours : []);
const repeatDates = (t) => (Array.isArray(t.meta?.dates) ? t.meta.dates : []);
export const repeatKidDays = (t) => (!neverKids(t) && Array.isArray(t.meta?.joursAvec) ? t.meta.joursAvec : []);
/** Jamais les semaines avec les enfants : tous leurs jours ont été retirés. */
export const neverKids = (t) => t.meta?.jamaisAvec === true;
export const splitsOnKids = (t) => neverKids(t) || repeatKidDays(t).length > 0;
const repeatFrom = (t) => dateOf(t.meta?.depuis ?? ymd(new Date(t.createdAt ?? app.now)));
export const doneDays = (t) => (Array.isArray(t.meta?.faits) ? t.meta.faits : []);
const JOURS = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

/** Les jours où il a dit « pas aujourd'hui » : elle n'y est ni attendue, ni ratée. */
const skipped = (t) => (Array.isArray(t.meta?.sauf) ? t.meta.sauf : []);
export const skippedOn = (t, d) => skipped(t).includes(ymd(d));

/** Cette tâche est-elle attendue ce jour-là ? */
export function dueOn(t, d) {
  if (!repeats(t)) return false;
  if (skippedOn(t, d) && !doneDay(t, d)) return false;
  // Un thème choisi pour ce jour-là (themes.js), ou ce jour ajouté, la fait venir même hors de ses jours.
  if (t.meta?.aussi?.includes(ymd(d)) || themesSet(t, d).length) return true;
  const from = repeatFrom(t);
  if (d < new Date(from.getFullYear(), from.getMonth(), from.getDate())) return false;
  const mode = repeatOf(t);
  if (mode === 'dates') return repeatDates(t).includes(ymd(d));
  if (mode === 'jours') {
    // Les semaines avec les enfants, certaines tâches s'arrêtent le vendredi, d'autres ne viennent pas.
    if (kidsWeek(d) && neverKids(t)) return false;
    const days = kidsWeek(d) && splitsOnKids(t) ? repeatKidDays(t) : repeatDays(t);
    return days.length ? days.includes(((d.getDay() + 6) % 7) + 1) : true;
  }
  if (mode === 'mois') {
    const last = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
    return d.getDate() === Math.min(from.getDate(), last);
  }
  return d.getDate() === from.getDate() && d.getMonth() === from.getMonth();
}
export const doneDay = (t, d) => doneDays(t).includes(ymd(d));

/** « tous les jours », « mar., jeu. », « le 15 de chaque mois »… */
export function repeatLabel(t) {
  const mode = repeatOf(t);
  if (mode === 'jours') {
    const say = (l) => {
      const days = l.slice().sort();
      if (!days.length || days.length === 7) return 'tous les jours';
      if (days.length === 5 && days.every((d) => d <= 5)) return 'du lundi au vendredi';
      return days.map((i) => JOURS[i - 1]).join(', ');
    };
    if (!splitsOnKids(t)) return say(repeatDays(t));
    return `${say(repeatDays(t))} sans les enfants, ${neverKids(t) ? 'jamais' : say(repeatKidDays(t))} avec`;
  }
  if (mode === 'mois') return `le ${repeatFrom(t).getDate()} de chaque mois`;
  if (mode === 'an') {
    const f = repeatFrom(t);
    return `chaque année, le ${f.getDate()}/${f.getMonth() + 1}`;
  }
  if (mode === 'dates') return `${repeatDates(t).length} date${repeatDates(t).length > 1 ? 's' : ''} choisie${repeatDates(t).length > 1 ? 's' : ''}`;
  return '';
}

// ---- Ce qui se dit et ce qui se colle : le script, le hook, la description ----
// Les temps d'un script, par type de tâche : [clé, libellé, icône]. Le dessin est le même
// partout — un début, un milieu, une fin — seuls les mots changent.
export const SCRIPT_SCHEMES = {
  video: [['accroche', 'Accroche', 'bolt'], ['corps', 'Corps', 'notes'], ['chute', 'Chute', 'flag']],
  micro: [['question', 'Question', 'help'], ['relances', 'Relances', 'forum']],
  maxime: [['question', 'Question', 'help'], ['maxime', 'Maxime', 'format_quote'], ['conclusion', 'Conclusion', 'flag']],
};
export const schemeOf = (type) => SCRIPT_SCHEMES[type] ?? SCRIPT_SCHEMES.video;
/** Vrai pour les types qui portent un script, un hook et une description. */
export const hasScript = (type) => type in SCRIPT_SCHEMES;
/** Vrai pour les types dont le hook est facultatif : la maxime de rue. Son champ ne se propose
 *  que si on le demande, et rien ne s'affiche tant qu'il est vide. */
export const hookOptional = (type) => type === 'maxime';
/** Ce qu'on attend dans chaque champ écrit à la main. */
export const FIELD_HINTS = {
  accroche: 'La première phrase, celle qui retient',
  corps: 'Ce que tu racontes',
  chute: 'La dernière phrase',
  question: 'La question posée',
  relances: 'Une relance par ligne',
  maxime: 'La maxime du jour',
  conclusion: 'Ce que tu dis pour finir, face caméra',
  hook: "Le texte à l'écran",
  description: 'La légende à coller sous la vidéo',
  qui: 'La personne à appeler',
  pourquoi: 'Ce que tu veux obtenir',
};
/** Où va ce qui précède le premier titre d'un script écrit d'un bloc. */
const SCRIPT_DEFAULT = { video: 'corps', micro: 'question', maxime: 'maxime' };
const SCRIPT_ALIAS = { hook: 'accroche', relance: 'relances', camera: 'conclusion', 'caméra': 'conclusion' };

/** Le temps que nomme une ligne de titre (« ACCROCHE », « Question : »), ou rien. */
function scriptHead(line, type) {
  const w = String(line).trim().toLowerCase().replace(/\s*:$/, '');
  const k = SCRIPT_ALIAS[w] ?? w;
  return schemeOf(type).some(([x]) => x === k) ? k : null;
}

/** Un script écrit d'un bloc, avec ses titres seuls sur leur ligne, rendu en ses temps. */
export function splitScript(text, type) {
  const out = {};
  let at = SCRIPT_DEFAULT[type] ?? 'corps';
  for (const line of String(text).split('\n')) {
    const k = scriptHead(line, type);
    if (k) {
      at = k;
      continue;
    }
    (out[at] ??= []).push(line);
  }
  return Object.fromEntries(
    Object.entries(out).map(([k, v]) => [k, v.join('\n').trim()]).filter(([, v]) => v),
  );
}

/** Les textes d'une tâche ou d'une sous-tâche : { hook, description, script: [clé, libellé,
 * texte, emoji], scriptText, extras: [libellé, texte], any }. */
export function textsFrom(src, type, { note = '', others = false } = {}) {
  const at = (k) => String(src?.[k] ?? '').trim();
  const scheme = schemeOf(type);
  const keys = scheme.map(([k]) => k);
  let m = Object.fromEntries(keys.map((k) => [k, at(k)]));
  if (keys.includes('conclusion') && !m.conclusion) m.conclusion = at('camera');
  const first = SCRIPT_DEFAULT[type] ?? 'corps';
  const raw = at('script');
  if (raw) m = { ...m, ...splitScript(raw, type) };
  else if (keys.every((k) => k === first || !m[k]) && (m[first] ?? '').split('\n').some((l) => scriptHead(l, type)))
    m = splitScript(m[first], type);
  const script = scheme.filter(([k]) => m[k]).map(([k, label, icon]) => [k, label, m[k], icon]);
  const known = ['hook', 'description', 'script', 'camera'];
  const extras = others
    ? Object.entries(src ?? {})
        .filter(([k, v]) => !known.includes(k) && !keys.includes(k) && String(v ?? '').trim())
        .map(([k, v]) => [k, String(v).trim()])
    : [];
  if (String(note ?? '').trim()) extras.push(['Notes', note.trim()]);
  const hook = at('hook'), description = at('description');
  return {
    hook, description, script, extras,
    scriptText: script.map((x) => x[2]).join('\n\n'),
    any: !!(hook || description || script.length || extras.length),
    // Script, hook et description sont tous là : chaque carte a son crayon, il ne reste rien à ajouter.
    full: !!(hook && description && script.length),
  };
}

// ---- Ce qu'on compte en cochant ----
// Certaines tâches ne se cochent pas d'un simple oui : il faut dire combien.

export const countUnit = (t) => t.meta?.compte ?? '';
export const counts = (t) => countUnit(t).length > 0;
/** Le singulier d'une unité écrite au pluriel (« approches » → « approche »). Les mots qui
 * finissent par un « s » au singulier le gardent. */
const SAME = ['fois', 'repas', 'cours', 'pas', 'mois', 'corps', 'temps', 'bras', 'colis', 'avis'];
export const singular = (unit) =>
  unit.split(' ').map((w) => (w === 'stories' ? 'story' : w.length > 2 && w.endsWith('s') && !SAME.includes(w.toLowerCase()) ? w.slice(0, -1) : w)).join(' ');
/** « 1 maxime », « 6 maximes » : l'unité s'accorde avec le nombre. */
export const countSay = (t, n) => `${n} ${n === 1 ? singular(countUnit(t)) : countUnit(t)}`;
/** « Combien de maximes », « Combien d'approches » : la question posée en cochant. */
export const countAsk = (t) =>
  `Combien ${/^[aeiouyhâàéèêëîïôûü]/i.test(countUnit(t)) ? "d'" : 'de '}${countUnit(t)}`;
/** Ce qu'il vise chaque jour. Avec des sous-tâches (les vidéos du jour), la cible est leur
 * nombre : trois vidéos posées, trois à sortir. */
export const countGoal = (t) => (t.subs ?? []).length || Number(t.meta?.cible ?? 0) || 0;
export const countOn = (t, d) => Number(t.meta?.nombres?.[ymd(d)] ?? 0) || 0;
export const noteOn = (t, d) => t.meta?.journal?.[ymd(d)] ?? '';

/** Une sous-tâche est-elle cochée ce jour-là ? Une tâche qui revient repart de zéro chaque
 * jour : ce qui a été coché hier ne l'est plus aujourd'hui, sans rien réécrire. */
export const subDoneOn = (t, s, d = new Date(app.now)) =>
  !!s.done && (!repeats(t) || (s.doneAt != null && ymd(new Date(s.doneAt)) === ymd(d)));
export const subsDoneOn = (t, d = new Date(app.now)) =>
  (t.subs ?? []).filter((s) => subDoneOn(t, s, d)).length;

/** Le jour d'une tâche qui revient se lit-il dans ses sous-tâches ? Oui pour aujourd'hui, si
 * elle en a : les cases d'un jour passé ne sont pas gardées, seul son compte l'est. */
const bySubs = (t, d) => repeats(t) && (t.subs ?? []).length > 0 && ymd(d) === ymd(new Date(app.now));

/** Ce que disent les sous-tâches du jour : ce qui est coché est compté, et la journée est
 * tenue dès la première si la tâche compte, quand tout est coché sinon. */
function daySubs(t) {
  const now = new Date(app.now);
  const d = ymd(now);
  const n = subsDoneOn(t, now);
  advance(t, d, doneDays(t).includes(d), counts(t) ? n > 0 : n === t.subs.length);
  const faits = doneDays(t).filter((x) => x !== d);
  if (counts(t) ? n > 0 : n === t.subs.length) faits.push(d);
  const meta = { ...(t.meta ?? {}), faits };
  if (counts(t)) {
    const m = { ...(meta.nombres ?? {}) };
    if (n > 0) m[d] = n;
    else delete m[d];
    meta.nombres = m;
  }
  delete meta.doing;
  t.meta = meta;
  t.status = 'todo'; // une tâche qui revient n'est jamais close
}

/** Coche les `n` premières sous-tâches du jour, et pas les autres. Celles qui le sont déjà
 * restent cochées d'abord : on ne déplace que ce qu'il faut. */
function tickSubs(t, n) {
  const now = new Date(app.now);
  let left = Math.min(t.subs.length, Math.max(0, n)) - subsDoneOn(t, now);
  for (const s of left > 0 ? t.subs : [...t.subs].reverse()) {
    if (left === 0) break;
    const on = subDoneOn(t, s, now);
    if (left > 0 && !on) {
      s.done = true;
      s.doneAt = Date.now();
      left--;
    } else if (left < 0 && on) {
      s.done = false;
      delete s.doneAt;
      left++;
    }
  }
  daySubs(t);
}

/** Les vidéos d'un jour passé, elles, sont gardées une par une : on peut encore les cocher. */
const pastSubs = (t, d) => blankDaily(t) && ymd(d) < ymd(new Date(app.now));
/** Coche ou décoche la vidéo `i` d'un jour passé, depuis l'historique. */
export function togglePastSub(t, i, day) {
  keepDay(t, day, subsOn(t, day).map((s, j) => (j === i ? { ...s, done: !s.done } : s)));
  touch(t);
}

/** Note combien il en a fait ce jour-là, et coche la journée si ce n'est pas zéro. */
export function setCount(t, n, day = new Date(app.now), note = null) {
  if (pastSubs(t, day)) {
    keepDay(t, day, tickedPast(t, day, n));
    return touch(t);
  }
  // Avec des sous-tâches, le compte du jour, ce sont elles : on en coche autant.
  if (bySubs(t, day)) {
    tickSubs(t, n);
    return touch(t);
  }
  const d = ymd(day);
  if (d === ymd(new Date(app.now))) advance(t, d, doneDays(t).includes(d), n > 0);
  const m = { ...(t.meta?.nombres ?? {}) };
  if (n <= 0) delete m[d];
  else m[d] = n;
  t.meta = { ...(t.meta ?? {}), nombres: m };
  if (note !== null) {
    const j = { ...(t.meta.journal ?? {}) };
    if (!note.trim()) delete j[d];
    else j[d] = note.trim();
    t.meta = { ...t.meta, journal: j };
  }
  const days = doneDays(t).filter((x) => x !== d);
  if (n > 0) days.push(d);
  t.meta = { ...t.meta, faits: days };
  if (!repeats(t) && !(t.subs ?? []).length) {
    // Elle ne revient pas : le compte noté, elle est faite et quitte le To do. Remis à zéro,
    // elle y retourne.
    t.status = days.length ? 'done' : 'todo';
    t.doneAt = !days.length ? null : d === ymd(new Date(app.now)) ? Date.now() : noon(d);
  } else t.status = 'todo';
  touch(t);
}

/** Sur une période : jours attendus, jours tenus, total compté. Un jour attendu et passé
 * sans être coché est raté : une tâche qui revient est éphémère. */
export function record(t, from, to) {
  if (!repeats(t)) return { due: 0, held: 0, counted: 0, missed: 0 };
  const today = new Date(new Date(app.now).setHours(0, 0, 0, 0));
  let due = 0, held = 0, counted = 0, missed = 0;
  for (let d = new Date(from); d < to; d = addDays(d, 1)) {
    if (d > today) break;
    if (!dueOn(t, d)) continue;
    due++;
    if (doneDay(t, d)) held++;
    // La journée en cours n'est pas encore ratée : elle n'est pas finie.
    else if (d < today) missed++;
    counted += countOn(t, d);
  }
  return { due, held, counted, missed };
}

// ---- Les tâches qui courent ----
// Une tâche qui ne revient pas peut avoir une date limite : elle reste jusqu'à ce qu'elle
// soit faite, et l'échéance se voit sur sa ligne.

const MOIS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
export const deadlineOf = (t) => t.meta?.avant ?? '';
export const runs = (t) => deadlineOf(t).length === 10 && !repeats(t);
export function daysLeft(t, from = new Date(app.now)) {
  const a = new Date(from.getFullYear(), from.getMonth(), from.getDate());
  return Math.round((dateOf(deadlineOf(t)) - a) / 86400000);
}
export function deadlineLabel(t) {
  if (!runs(t)) return '';
  const d = dateOf(deadlineOf(t));
  return `avant le ${d.getDate()} ${MOIS[d.getMonth()]}`;
}

/** Le To do. Deux sortes de tâches s'y côtoient : les éphémères, qui reviennent ce jour-là et
 *  repartent le soir (le micro-trottoir du jour), et les persistantes, qui restent tant
 *  qu'elles ne sont pas faites (la compta). Rien n'attend ailleurs : il n'y a pas de « plus
 *  tard ». Ce qui est fait s'en va aussitôt : on le retrouve dans l'historique.
 *  D'abord Today : les appels, ce qui arrive à échéance, ce qui revient, ce qu'il a mis dans sa
 *  journée. Puis To do, par priorité (P0 à P3) ; dans chacune, ce qui a une date, par échéance,
 *  puis le reste ; le parking ferme la marche. `stays` dit de quel côté est une tâche. */
export function todayTasks(day = new Date(app.now), keep = null) {
  const back = [];
  const rep = [];
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    if (repeats(t)) {
      if (((dueOn(t, day) && !skippedOn(t, day)) || t.id === keep) && !isDone(t, day)) rep.push(t);
      continue;
    }
    if (isOpen(t)) back.push(t);
  }
  const rank = (t) => (t.call ? 0 : parked(t) ? 3 : runs(t) ? 1 : 2);
  const line = (a, b) =>
    rank(a) - rank(b)
    || (runs(a) && runs(b) && deadlineOf(a) !== deadlineOf(b) ? (deadlineOf(a) < deadlineOf(b) ? -1 : 1) : 0)
    || order(a, b);
  back.sort(line);
  rep.sort(order);
  const now = back.filter((t) => !stays(t));
  return [
    ...now.filter((t) => t.call || pressing(t)),
    ...rep,
    ...now.filter((t) => !t.call && !pressing(t)),
    ...back.filter(stays).sort((a, b) => prioOf(a) - prioOf(b) || line(a, b)),
  ];
}

// ---- À venir ----

/** Ce qui est prévu un jour à venir, tel qu'il se lira dans Today ce matin-là : ce qui revient, ce
 *  qu'il y a posé lui-même, ce qui arrive à échéance. */
export function plannedOn(d) {
  const day = ymd(d);
  return todayTasks(d)
    .filter((t) => !t.meta?.apercuIdees && (repeats(t) || t.pickedOn === day || (runs(t) && deadlineOf(t) === day)))
    .sort((a, b) => prioOf(a) - prioOf(b));
}
/** Y a-t-il quelque chose de choisi ce jour-là, au-delà de ce qui revient tout seul ? */
export const prepared = (d) => app.doc.tasks.some((t) =>
  !t.deleted && (repeats(t) ? themePlanned(t, d) : isOpen(t) && t.pickedOn === ymd(d)));
/** Est-elle encore à faire aujourd'hui ? Alors elle peut passer à demain. */
export function leftToday(t) {
  const now = new Date(app.now);
  return repeats(t) ? dueOn(t, now) && !isDone(t, now) : pickedToday(t) && !t.call && !pressing(t);
}
/** Choisit les thèmes d'une tâche qui revient, pour un jour. */
export function planThemes(t, d, texts) {
  setThemes(t, d, texts);
  touch(t);
}
/** Pose une tâche simple un jour : elle entrera d'elle-même dans Today ce matin-là. Retirée d'un jour, elle
 *  oublie l'heure qu'elle y avait. */
export function putOn(t, d) {
  const was = t.pickedOn, day = d ? ymd(d) : null;
  if (was && was !== day && t.meta?.heures) {
    const { heures: { [was]: _, ...rest }, ...meta } = t.meta;
    t.meta = Object.keys(rest).length ? { ...meta, heures: rest } : meta;
  }
  t.pickedOn = day;
  touch(t);
}

/** Son dernier jour est là, ou passé. */
export const pressing = (t) => runs(t) && daysLeft(t) <= 0;

/** Mise par lui dans la journée d'aujourd'hui. */
export const pickedToday = (t) => t.pickedOn === ymd(new Date(app.now));

/** Today ou To do ? Today : ce qui revient ce jour-là, un appel, ce qui arrive à échéance, et ce
 *  qu'il a mis lui-même dans sa journée. To do : tout le reste, à faire à terme. Une tâche mise
 *  dans la journée et pas faite retourne d'elle-même dans To do le lendemain. */
export const dansTodo = t => isOpen(t) && stays(t) && (!t.pickedOn || t.pickedOn < ymd(new Date(app.now)));
export const stays = (t) => !repeats(t) && !t.call && !pickedToday(t) && !pressing(t);

/** Le prochain jour où une tâche qui revient est attendue, aujourd'hui compris si elle n'est pas
 *  faite. null : elle ne revient plus (ses dates sont toutes passées). */
export function nextDue(t) {
  const n = new Date(app.now);
  for (let i = 0; i <= 366; i++) {
    const d = new Date(n.getFullYear(), n.getMonth(), n.getDate() + i);
    if (dueOn(t, d) && !skippedOn(t, d) && !(i === 0 && isDone(t, n))) return d;
  }
  return null;
}

/** Ajoute ou retire un jour de la semaine à une tâche qui revient ; `kids` : ceux des semaines
 *  avec les enfants. Il en reste toujours un : sans aucun jour, elle ne reviendrait plus, sans
 *  que rien ne le dise. Avec les enfants, on peut tout retirer : elle ne vient pas. */
export function flipDay(t, day, kids = false) {
  const l = (kids ? repeatKidDays(t) : repeatDays(t)).slice();
  l.includes(day) ? l.splice(l.indexOf(day), 1) : l.push(day);
  if (kids) return setKidDays(t, l);
  if (!l.length) return;
  t.meta = { ...(t.meta ?? {}), jours: l.sort() };
  touch(t);
}
/** Les jours des semaines avec les enfants : aucun = jamais, null = les mêmes que d'habitude. */
export function setKidDays(t, l) {
  const { joursAvec, jamaisAvec, ...meta } = t.meta ?? {};
  t.meta = !l ? meta : l.length ? { ...meta, joursAvec: l.slice().sort() } : { ...meta, jamaisAvec: true };
  touch(t);
}

/** Pose la date limite d'une tâche (aaaa-mm-jj), ou la retire (vide). */
export function setDeadline(t, day) {
  const meta = { ...(t.meta ?? {}) };
  if (day) meta.avant = day;
  else delete meta.avant;
  t.meta = meta;
  touch(t);
}

/** Faite ou pas pour ce jour-là. Une tâche qui revient se coche jour par jour ; si elle porte
 * des sous-tâches (les vidéos du jour), elle est faite quand elles le sont toutes. */
export const isDone = (t, day = new Date(app.now)) =>
  !repeats(t) ? t.status === 'done'
    : bySubs(t, day) ? subsDoneOn(t, day) === t.subs.length
      : doneDay(t, day);

/** Cocher : une tâche simple se termine, une tâche qui revient marque son jour. */
export function toggleDone(t, day = new Date(app.now)) {
  if (!repeats(t)) return isDone(t) ? reopen(t) : complete(t);
  // Avec des sous-tâches : tout cocher d'un geste, ou tout décocher.
  if (bySubs(t, day)) {
    tickSubs(t, isDone(t, day) ? 0 : t.subs.length);
    return touch(t);
  }
  if (pastSubs(t, day)) {
    keepDay(t, day, tickedPast(t, day, doneDay(t, day) ? 0 : subsOn(t, day).length));
    return touch(t);
  }
  const d = ymd(day);
  const faits = doneDays(t).slice();
  const i = faits.indexOf(d);
  if (d === ymd(new Date(app.now))) advance(t, d, i >= 0, i < 0);
  let nombres = t.meta?.nombres;
  if (i >= 0) {
    faits.splice(i, 1);
    // Décochée : ce qui avait été compté ce jour-là s'en va avec, et ses points aussi.
    if (nombres && d in nombres) {
      nombres = { ...nombres };
      delete nombres[d];
    }
  } else faits.push(d);
  t.meta = { ...(t.meta ?? {}), faits, ...(nombres ? { nombres } : {}) };
  t.status = 'todo';
  touch(t);
}

/** Peut-elle quitter Today sans disparaître ? Un appel ou une échéance du jour, non. */
export const canSkip = (t) => repeats(t) || (pickedToday(t) && !t.call && !pressing(t));

/** « Pas aujourd'hui ». */
export const skipToday = (t) => dropDay(t, new Date(app.now));

/** Retire une tâche d'un seul jour, aujourd'hui ou à venir : ce qui revient saute ce jour et reviendra au
 *  prochain ; une tâche posée ou à échéance ce jour-là retourne dans To do, sans date. Rend de quoi revenir
 *  en arrière. */
export function dropDay(t, d) {
  const day = ymd(d);
  if (repeats(t)) {
    t.meta = { ...t.meta, sauf: [...new Set([...skipped(t), day])].sort() };
    touch(t);
    return () => backOn(t, d);
  }
  const picked = t.pickedOn === day, limit = deadlineOf(t) === day;
  if (picked) t.pickedOn = null;
  if (limit) {
    const { avant, ...meta } = t.meta;
    t.meta = meta;
  }
  touch(t);
  return () => {
    if (picked) t.pickedOn = day;
    if (limit) t.meta = { ...t.meta, avant: day };
    touch(t);
  };
}
/** Remet une tâche qui revient sur un jour d'où elle avait été retirée. */
export function backOn(t, d) {
  const { sauf, ...meta } = t.meta ?? {};
  const l = (sauf ?? []).filter((x) => x !== ymd(d));
  t.meta = l.length ? { ...meta, sauf: l } : meta;
  touch(t);
}

/** Une tâche faite un jour passé, notée après coup depuis l'historique : faite ce jour-là, avec ce
 *  qu'elle a compté si elle compte (`n`). `title` et `opts` : ce que prend addTask. */
export function addDone(title, opts, day, n = 1) {
  const t = addTask(title, opts);
  if (!t) return;
  if (counts(t)) setCount(t, Math.max(1, n), dateOf(day));
  else {
    const d = ymd(dateOf(day));
    t.status = 'done';
    t.doneAt = d === ymd(new Date(app.now)) ? Date.now() : noon(d);
    touch(t);
  }
  return t;
}

/** Règle le retour d'une tâche ('' = une seule fois). */
export function setRepeat(t, mode, { days = null, dates = null } = {}) {
  const meta = { ...(t.meta ?? {}) };
  delete meta.repete;
  delete meta.jours;
  delete meta.dates;
  if (mode) {
    meta.repete = mode;
    meta.depuis = meta.depuis ?? ymd(new Date(app.now));
    if (mode === 'jours') meta.jours = (days ?? []).slice().sort();
    if (mode === 'dates') meta.dates = (dates ?? []).slice().sort();
  }
  t.meta = meta;
  if (mode) t.status = 'todo';
  touch(t);
}

export const doneThisWeek = () => {
  const m = mondayOf(new Date(app.now)).getTime();
  return app.doc.tasks
    .filter((t) => !t.deleted && t.status === 'done' && (t.doneAt ?? 0) >= m)
    .sort((a, b) => b.doneAt - a.doneAt);
};

// ---- Points : un barème par type de tâche, sans cible ----
// On compte ce qui a été fait, c'est tout : le but est d'en faire le plus possible chaque
// semaine, pas d'atteindre un chiffre. Mêmes règles que l'appli du téléphone (lib/store.dart).

/** Le barème : [nom, ce qui compte pour une unité, points par unité par défaut], par type de
 * tâche. « autre » : toute tâche à laquelle il n'a pas donné de type. */
export const POINT_TYPES = {
  video: ['Vidéo', 'Par vidéo', 1],
  micro: ['Micro-trottoir', 'Par personne interrogée', 1],
  maxime: ['Maxime de rue', 'Par maxime', 2],
  theatre: ['Théâtre', 'Par tâche ou sous-tâche', 1],
  drague: ['Drague de rue', 'Par approche', 1],
  menage: ['Tâche ménagère', 'Par tâche ou sous-tâche', 1],
  admin: ['Administratif', 'Par tâche ou sous-tâche', 2],
  appel: ['Appel', 'Par appel', 1],
  rappel: ['Rappel', 'Par rappel', 1],
  autre: ['Autres tâches', 'Par tâche ou sous-tâche', 1],
};
/** La ligne du barème qui paie une tâche : son type choisi, un appel, sinon « autre ». */
export const pointsType = (t) => {
  const k = t.meta?.type;
  if (k && k !== 'autre' && POINT_TYPES[k]) return k;
  return t.call ? 'appel' : 'autre';
};
export const typePoints = (k) => Number(sched().points?.types?.[k] ?? POINT_TYPES[k]?.[2] ?? 1);
/** Points par unité réglés sur cette tâche-là ; null : ceux de son type. */
export const ownPoints = (t) => (Number.isFinite(t.meta?.points) ? Number(t.meta.points) : null);
/** Ce que le barème donne à une tâche, sans réglage à elle : installer une appli ne rapporte rien. */
export const typePointsOf = (t) => (lookOf(t) === 'installation' ? 0 : typePoints(pointsType(t)));
/** Points par unité d'une tâche. Une vidéo de Publier vaut toujours un point par étape. */
export const unitPoints = (t) => faceCam(t) || fromPublier(t) ? 1 : Math.min(99, Math.max(0, ownPoints(t) ?? typePointsOf(t)));
export function setOwnPoints(t, v) {
  t.meta ??= {};
  if (v == null) delete t.meta.points;
  else t.meta.points = Math.min(99, Math.max(0, Math.round(v)));
  touch(t);
}
/** Règle le barème d'un type. À la fusion, le côté qui l'a réglé en dernier gagne. */
export function setTypePoints(k, v) {
  if (!POINT_TYPES[k]) return;
  const sc = (app.doc.schedule ??= {});
  const p = (sc.points ??= {});
  p.types = { ...Object.fromEntries(Object.keys(POINT_TYPES).map((x) => [x, typePoints(x)])), [k]: Math.min(20, Math.max(0, Math.round(v))) };
  p.typesAt = Date.now();
  sc.updatedAt = p.typesAt;
  changed();
}

const noon = (day) => dateOf(day).getTime() + 12 * 3600000;
/** Ce qu'une tâche a livré : des [instant, nombre d'unités].
 * - elle compte en cochant : ce qu'il a noté ce jour-là (personnes interrogées, maximes,
 *   vidéos) ; un jour coché sans compte vaut une unité ;
 * - elle revient : une unité par jour coché, ou par idée réalisée ce jour-là ;
 * - elle a des sous-tâches : une unité par sous-tâche cochée ;
 * - sinon : une unité quand elle est faite, ou une par idée réalisée. */
export function deliveries(t) {
  const n = t.meta?.nombres ?? {};
  if (counts(t)) {
    return [...new Set([...Object.keys(n), ...doneDays(t)])]
      .filter((d) => d.length === 10)
      .map((d) => [noon(d), n[d] == null ? 1 : Number(n[d]) || 0])
      .filter(([, u]) => u > 0);
  }
  if (repeats(t)) return doneDays(t).filter((d) => d.length === 10).map((d) => [noon(d), Number(n[d] ?? 1)]);
  const at = t.doneAt ?? t.updatedAt;
  if (!subs(t).length) return t.status === 'done' ? [[at, Number(n[ymd(new Date(at))] ?? 1)]] : [];
  const ds = subs(t).filter((x) => x.done).map((x) => [x.doneAt ?? at, 1]);
  // Cochée d'un coup, sans passer par ses sous-tâches : elle compte une fois.
  return ds.length || t.status !== 'done' ? ds : [[at, 1]];
}
/** L'historique, de `from` à `to` compris, le plus récent d'abord. Ce qui a été fait : une tâche
 * simple y entre le jour où elle est terminée ; une tâche qui revient, chaque jour où elle a été
 * tenue, avec ce qu'il y a compté. Et ce qui ne l'a pas été : les tâches attendues un jour passé
 * et restées sans coche (`kept` faux), en tête de leur journée avec ce qui n'est fait qu'en partie
 * (`part` : deux vidéos sur trois). Aujourd'hui n'en compte pas : la journée n'est pas finie,
 * elles sont dans le To do.
 * Chaque ligne : { task, day (aaaa-mm-jj), at, count (0 si elle ne compte pas), points, kept, part },
 * et `step`, l'étape validée, pour une vidéo de Publier : une ligne par étape, le jour où elle l'a été. */
export function history(from = null, to = null) {
  const n = new Date(app.now);
  const today = new Date(n.getFullYear(), n.getMonth(), n.getDate());
  const a = from ? ymd(from) : '', z = ymd(to ?? today);
  const inside = (d) => d.length === 10 && d >= a && d <= z;
  const out = [];
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    const c = unitPoints(t);
    if (fromPublier(t)) {
      for (const s of subs(t).filter((x) => x.done)) {
        const at = s.doneAt ?? t.updatedAt;
        const d = ymd(new Date(at));
        if (inside(d)) out.push({ task: t, day: d, at, count: 0, points: c, kept: true, step: s.title });
      }
    } else if (repeats(t) || counts(t)) {
      const m = t.meta?.nombres ?? {};
      const unitsOn = (d) => (m[d] == null ? 1 : Number(m[d]) || 0);
      const held = new Set([...(counts(t) ? Object.keys(m) : []), ...doneDays(t)].filter((d) => unitsOn(d) > 0));
      for (const d of held) {
        if (!inside(d)) continue;
        const day = dateOf(d);
        const part = blankDaily(t) && (d === ymd(today) || keptOn(t, day)) && unitsOn(d) < subsOn(t, day).length;
        out.push({ task: t, day: d, at: noon(d), count: counts(t) ? unitsOn(d) : 0, points: unitsOn(d) * c, kept: true, part });
      }
      if (!repeats(t)) continue;
      let d = repeatFrom(t);
      if (from && from > d) d = new Date(from.getFullYear(), from.getMonth(), from.getDate());
      for (; d < today && ymd(d) <= z; d = addDays(d, 1)) {
        if (!held.has(ymd(d)) && dueOn(t, d)) out.push({ task: t, day: ymd(d), at: noon(ymd(d)), count: 0, points: 0, kept: false });
      }
    } else if (t.status === 'done') {
      const at = t.doneAt ?? t.updatedAt;
      const d = ymd(new Date(at));
      if (inside(d)) out.push({ task: t, day: d, at, count: 0, points: deliveries(t).reduce((x, [, u]) => x + u, 0) * c, kept: true });
    }
  }
  const whole = (e) => e.kept && !e.part;
  return out.sort((x, y) =>
    x.day !== y.day ? (x.day < y.day ? 1 : -1)
      : whole(x) !== whole(y) ? (whole(x) ? 1 : -1)
        : y.at - x.at || order(x.task, y.task));
}

/** Points gagnés entre deux instants, par type de tâche. */
export function pointsBetween(from, to) {
  const out = {};
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    const c = unitPoints(t);
    if (!c) continue;
    let n = 0;
    for (const [at, u] of deliveries(t)) if (at >= from && at < to) n += u;
    if (n) out[pointsType(t)] = (out[pointsType(t)] ?? 0) + n * c;
  }
  return out;
}
/** Points gagnés entre deux instants. */
export const valueBetween = (from, to) =>
  Object.values(pointsBetween(from, to)).reduce((a, b) => a + b, 0);
/** L'instant de la toute première chose comptée, null si rien ne l'est encore. */
export function firstPointAt() {
  let first = null;
  for (const t of app.doc.tasks) {
    if (t.deleted || !unitPoints(t)) continue;
    for (const [at] of deliveries(t)) if (first == null || at < first) first = at;
  }
  return first;
}
/** Jetons bonus : un tous les 30 points gagnés dans la rue (micro-trottoirs, maximes et drague)
 * depuis le début, moins ceux dépensés. */
export const BONUS_EVERY = 30;
export const bonus = () => {
  const all = pointsBetween(0, Number.MAX_SAFE_INTEGER);
  const rue = (all.micro ?? 0) + (all.maxime ?? 0) + (all.drague ?? 0);
  const spent = sched().points?.spent?.length ?? 0;
  return { left: Math.max(0, Math.floor(rue / BONUS_EVERY) - spent), progress: rue % BONUS_EVERY };
};
/** Le lundi de la semaine en cours (elle se boucle dimanche à minuit, toute seule). */
export const weekStart = () => mondayOf(new Date(app.now));
export const valueWeek = () => {
  const a = weekStart();
  return valueBetween(a.getTime(), addDays(a, 7).getTime());
};
export const valueToday = () => {
  const d = new Date(app.now);
  const a = new Date(d.getFullYear(), d.getMonth(), d.getDate());
  return valueBetween(a.getTime(), addDays(a, 1).getTime());
};
// ---- Agenda ----

export function weekOf(d) {
  const a = mondayOf(dateOf(sched().anchor ?? '2026-01-05'));
  const m = mondayOf(d);
  const w = Math.round(
    (Date.UTC(m.getFullYear(), m.getMonth(), m.getDate()) -
      Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) /
      (7 * 86400000),
  );
  return w % 2 === 0 ? 'a' : 'b';
}
export const weekName = (d) =>
  weekOf(d) === 'a' ? sched().nameA ?? 'Semaine A' : sched().nameB ?? 'Semaine B';
export const kidsWeek = (d) => weekName(d).toLowerCase().includes('avec');
const on = (b, day) =>
  (b.week === '*' || b.week === weekOf(day)) && (b.days ?? []).includes(((day.getDay() + 6) % 7) + 1);

/** Ce qu'il y a un jour donné : blocs fixes (déplacés ou raccourcis), dates ponctuelles, repères. `cle` les
 *  désigne ; `origine` est l'heure où l'agenda les avait mis, avant qu'il ne les déplace. Une date retirée
 *  (`fiche.retire`) y est encore : composerJour ne la montre pas. Ce qui est parti un autre jour laisse sa place en
 *  creux (une date comme retirée, un bloc `parti`), et `venu` dit ce qui vient d'un autre jour : les lignes d'à côté
 *  gardent ainsi leur durée. */
export function dayItems(day) {
  const s = sched();
  const d = ymd(day);
  const blocks = s.blocks ?? [];
  const moves = s.moves ?? [];
  const events = s.events ?? [];
  const out = [];
  const cut = (b, end) => {
    for (const e of events) {
      if ((e.date0 ?? e.date) === d && e.blockId === b.id && e.cutEnd != null && e.cutEnd < end) return e.cutEnd;
    }
    return end;
  };
  // Une date « étiquette » précise le bloc ce jour-là (la salle de la répétition) sans ajouter de case.
  const labelOf = (b, orig) =>
    events.find((e) => e.tag === true && e.date === orig && e.blockId === b.id)?.label ?? b.label;
  const bloc = (b, orig, start, end) => {
    // « J'y suis » : tenu, donc fait.
    const at = s.checks?.[`${b.id}|${orig}`];
    const tenu = at != null && at <= dateOf(d).getTime() + start * 60000 + 15 * 60000;
    out.push({ type: 'bloc', cle: `b:${b.id}|${orig}`, id: b.id, orig, start, end, duree: end - start,
      origine: orig === d ? b.start : start, venu: orig !== d, label: labelOf(b, orig), tenu });
  };
  for (const b of blocks.filter((b) => b.fixed !== false && on(b, day))) {
    const parti = moves.find((m) => m.key === `${b.id}|${d}`);
    if (parti?.toDate && parti.toDate !== d) out.push({ type: 'parti', start: b.start, origine: b.start });
    if (parti) continue;
    const end = cut(b, b.end);
    if (end > b.start) bloc(b, d, b.start, end);
  }
  for (const m of moves.filter((m) => m.toDate === d)) {
    const [id, orig] = m.key.split('|');
    const b = blocks.find((b) => b.id === id);
    // Sa durée d'origine, sauf s'il avait été raccourci ce jour-là.
    if (b) bloc(b, orig, m.toStart, m.toStart + (m.duree ?? b.end - b.start));
  }
  for (const e of events.filter((e) => (e.date === d || e.date0 === d) && e.tag !== true && e.rappel !== true)) {
    const start = e.date === d ? e.start : e.start0 ?? e.start;
    out.push({ type: 'date', cle: `e:${e.id}`, start, end: start + (e.duree ?? 60), duree: e.duree ?? null,
      origine: e.start0 ?? e.start, venu: e.date === d && !!e.date0, label: e.label, fiche: e.date === d ? e : { ...e, retire: true } });
  }
  for (const b of blocks.filter((b) => b.fixed === false && on(b, day))) {
    out.push({ type: 'repere', id: b.id, start: b.start, end: b.start, label: b.label });
  }
  return out.sort((a, b) => a.start - b.start);
}

// ---- Blocs fixes : se corrigent, se retirent un jour, se suppriment (comme lib/store.dart) ----
const DAY_SHORT = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
/** « tous les jours », « lun. → ven. », « lun., mer., ven. ». */
export function daysSay(days) {
  const d = [...new Set(days ?? [])].sort((a, b) => a - b);
  if (!d.length) return 'aucun jour';
  if (d.length === 7) return 'tous les jours';
  if (d.length > 2 && d.at(-1) - d[0] === d.length - 1) return `${DAY_SHORT[d[0] - 1]} → ${DAY_SHORT[d.at(-1) - 1]}`;
  return d.map((x) => DAY_SHORT[x - 1]).join(', ');
}
/** « toutes les semaines », « semaines avec enfants ». */
export const weekSay = (w) =>
  w === '*' ? 'toutes les semaines' : `semaines ${(w === 'a' ? sched().nameA ?? 'A' : sched().nameB ?? 'B').toLowerCase()}`;
export const weekLabel = (w) => (w === 'a' ? sched().nameA ?? 'Semaine A' : sched().nameB ?? 'Semaine B');
export const blockOf = (id) => (sched().blocks ?? []).find((b) => b.id === id) ?? null;
export const blocksNamed = (label) =>
  (sched().blocks ?? []).filter((b) => b.label.trim().toLowerCase() === label.trim().toLowerCase());
function touchBlocks() {
  const sc = app.doc.schedule;
  sc.blocksAt = sc.updatedAt = Date.now();
  changed();
}
/** Corrige un bloc : nom, heures, jours, semaines. */
export function saveBlock(b, { label, start, end, days, week }) {
  b.label = label.trim();
  b.start = start;
  b.end = b.fixed === false ? start : end;
  b.days = [...new Set(days)].sort((x, y) => x - y);
  b.week = week;
  touchBlocks();
}
/** Supprime des blocs pour de bon ; rend ce qui est parti, pour pouvoir l'annuler. */
export function removeBlocks(ids) {
  const sc = app.doc.schedule;
  const gone = (sc.blocks ?? []).filter((b) => ids.includes(b.id)).map((b) => $state.snapshot(b));
  sc.blocks = (sc.blocks ?? []).filter((b) => !ids.includes(b.id));
  sc.moves = (sc.moves ?? []).filter((m) => !ids.includes(m.key.split('|')[0]));
  touchBlocks();
  return gone;
}
export function restoreBlocks(blocks) {
  const sc = app.doc.schedule;
  const have = new Set((sc.blocks ?? []).map((b) => b.id));
  sc.blocks = [...(sc.blocks ?? []), ...blocks.filter((b) => !have.has(b.id))];
  touchBlocks();
}
/** Où un bloc a été mis cette fois-là, s'il a bougé. */
export const moveOf = (id, orig) => $state.snapshot((sched().moves ?? []).find((m) => m.key === `${id}|${orig}`)) ?? null;
/** Met un bloc à une autre heure, ou un autre jour, cette fois-là. */
export function moveBlock(id, orig, day, start, duree) {
  const sc = app.doc.schedule;
  const key = `${id}|${orig}`;
  sc.moves = [...(sc.moves ?? []).filter((m) => m.key !== key), { key, toDate: day, toStart: start, duree, at: Date.now() }];
  touchBlocks();
}
/** Change une date ou un rappel de l'agenda ; un réglage laissé à undefined s'en va. */
export function changeEvent(id, values) {
  const e = (sched().events ?? []).find((x) => x.id === id);
  if (!e) return;
  for (const [k, v] of Object.entries(values)) v === undefined ? delete e[k] : (e[k] = v);
  touchReminder(e);
}
/** Retire un bloc ce jour-là seulement (un déplacement sans date d'arrivée). */
export function skipDay(id, orig) {
  const sc = app.doc.schedule;
  const key = `${id}|${orig}`;
  sc.moves = [...(sc.moves ?? []).filter((m) => m.key !== key), { key, toDate: '', toStart: 0, at: Date.now() }];
  touchBlocks();
}
/** Annule un retrait d'un jour : le bloc revient à sa place. La ligne est remplacée, pas retirée :
 *  la fusion réunit les déplacements, le retrait reviendrait du dépôt. */
export function unskipDay(id, orig) {
  const sc = app.doc.schedule;
  const key = `${id}|${orig}`;
  const b = blockOf(id);
  sc.moves = [...(sc.moves ?? []).filter((m) => m.key !== key), { key, toDate: orig, toStart: b?.start ?? 0, at: Date.now() }];
  touchBlocks();
}
/** Les rappels d'un jour, par heure : des dates marquées `rappel`, à cocher, sans créneau. */
export const remindersOn = (day) =>
  (sched().events ?? [])
    .filter((e) => e.rappel === true && !e.deleted && !e.sante && occursOn(e, day))
    .sort((a, b) => a.start - b.start);
/** Les rappels du jour, et ceux d'avant restés sans coche. */
export function remindersNow() {
  const d = ymd(new Date(app.now));
  return (sched().events ?? [])
    .filter((e) => e.rappel === true && !e.deleted && e.date && (e.date === d || (!e.done && e.date < d)))
    .sort((a, b) => (a.date + String(a.start).padStart(4, '0') < b.date + String(b.start).padStart(4, '0') ? -1 : 1));
}
// ---- Santé du jour : deux cases par date, à part des points du sprint ----
// Une fiche par date, rangée avec les rappels pour suivre la même synchro ; sans date d'agenda,
// elle ne s'affiche nulle part ailleurs. `p` (physique) et `m` (mentale) : true, false ou null.
const healthOf = (day) => (sched().events ?? []).find((e) => e.sante === day && !e.deleted);
/** Tenu ou pas : true dès le premier niveau. */
export const health = (day, k) => healthOf(day)?.[k] ?? null;
/** Les paniers d'une case santé tenue au mieux. */
export const HEALTH_MAX = 2;
/** Le niveau d'une case : 0, 1 ou 2 paniers. Le second est noté à part (`p2`…) : une version
 *  plus ancienne de l'appli y lit toujours « tenu ». Comme lib/store.dart. */
export const healthLevel = (day, k) => {
  const e = healthOf(day);
  return e?.[k] !== true ? 0 : e[`${k}2`] === true ? 2 : 1;
};
export const healthDays = () => (sched().events ?? []).filter((e) => e.sante && !e.deleted).map((e) => e.sante).sort();
/** Un appui : un panier. Un deuxième : deux paniers. Un troisième efface la case. */
export function cycleHealth(day, k) {
  const sc = (app.doc.schedule ??= {});
  let e = healthOf(day);
  if (!e) {
    sc.events = [...(sc.events ?? []), {
      id: `sante-${day}`, date: '', start: 0, label: '', blockId: null, cutEnd: null,
      rappel: true, done: true, sante: day,
    }];
    e = sc.events.at(-1);
  }
  const n = healthLevel(day, k);
  if (n === 1) e[`${k}2`] = true;
  else {
    e[k] = n === 0 ? true : null;
    delete e[`${k}2`];
  }
  touchReminder(e);
}
/** Colonnes de la santé du jour : [clé enregistrée, libellé, couleur, icône de la colonne]. */
// [clé, libellé, couleur, icône, règle à tenir] — la règle s'affiche au clic sur l'icône.
export const HEALTH = [
  ['p', 'Santé physique', '#22c55e', 'physique', 'Macros tenues sur la journée : ce qui était prévu, rien de plus.'],
  ['m', 'Santé mentale', '#8b5cf6', 'mentale', 'Main et bouche tenues toute la journée.'],
  ['r', 'Réveil', '#f59e0b', 'reveil', "Debout à l'heure prévue, sans repousser le réveil."],
  ['l', 'Lecture', '#0ea5e9', 'lecture', 'Lire dans la journée, même quelques pages.'],
  ['t', 'Téléphone', '#14b8a6', 'telephone', 'Téléphone tenu : pas de scroll sans raison, pas de téléphone au lit.'],
];
/** Paniers santé de la semaine du sprint, par colonne : 7 jours à 2 paniers, 14 au plus. */
export function healthIn(sprint) {
  const out = Object.fromEntries(HEALTH.map(([k]) => [k, 0]));
  for (let i = 0; i < 7; i++) {
    const d = ymd(addDays(dateOf(sprint), i));
    for (const [k] of HEALTH) out[k] += healthLevel(d, k);
  }
  return out;
}
export const healthTotal = (sprint) => Object.values(healthIn(sprint)).reduce((a, b) => a + b, 0);
/** « 9/35 » : le score santé figé d'un bilan, sur 7 jours par colonne suivie à la clôture. */
export const santeLabel = (b) =>
  `${Object.values(b.sante).reduce((a, v) => a + (v ?? 0), 0)}/${7 * Object.keys(b.sante).length}`;
function touchReminder(e) {
  e.at = Date.now();
  app.doc.schedule.updatedAt = e.at;
  changed();
}
/** 1 = lundi … 7 = dimanche. */
export const isoDay = (d) => ((d.getDay() + 6) % 7) + 1;
const domIn = (y, m, dom) => new Date(y, m, Math.min(dom, new Date(y, m + 1, 0).getDate()));

/** Crée un rappel, ou corrige celui donné. `repeat` : '' (une fois), 'semaine' ou 'mois'
 *  ('an' reste lu pour les anciens). Chaque semaine : `days`, les jours choisis (1 = lundi …
 *  7 = dimanche), un ou plusieurs. Chaque mois : `dom`, le jour du mois. `genre` : enfant,
 *  admin, medical, travail ou perso. Un réglage laissé à null reste tel qu'il est. La date
 *  est celle du premier passage : si le jour donné n'en est pas un, le rappel part au suivant. */
export function saveReminder(e, label, day, start, repeat = '', { genre = null, days = null, dom = null, tel = null } = {}) {
  const sc = (app.doc.schedule ??= {});
  if (!e) {
    sc.events = [...(sc.events ?? []), { id: newId(), blockId: null, cutEnd: null, rappel: true, done: false }];
    e = sc.events.at(-1);
  }
  e.label = label.trim();
  e.start = start;
  if (repeat) e.repeat = repeat;
  else delete e.repeat;
  if (repeat !== 'semaine') delete e.days;
  else if (days !== null) {
    if (days.length) e.days = [...new Set(days)].sort((a, b) => a - b);
    else delete e.days;
  }
  if (repeat !== 'mois') delete e.dom;
  else if (dom !== null) {
    if (dom >= 1 && dom <= 31) e.dom = dom;
    else delete e.dom;
  }
  e.date = ymd(firstDate(day, repeat, e.days, e.dom));
  if (genre !== null) {
    if (genre && genre !== 'perso') e.genre = genre;
    else delete e.genre;
  }
  // Le numéro d'un rappel d'appel, à composer d'un clic.
  if (tel !== null) {
    if (tel.trim()) e.tel = tel.trim();
    else delete e.tel;
  }
  touchReminder(e);
  return e;
}
/** Le premier jour où tombe un rappel qui revient, à partir de `from` compris. */
export function firstDate(from, repeat, days = [], dom = 0) {
  if (repeat === 'semaine' && days?.length) {
    for (let i = 0; i < 7; i++) if (days.includes(isoDay(addDays(from, i)))) return addDays(from, i);
  }
  if (repeat === 'mois' && dom) {
    const here = domIn(from.getFullYear(), from.getMonth(), dom);
    return ymd(here) >= ymd(from) ? here : domIn(from.getFullYear(), from.getMonth() + 1, dom);
  }
  return from;
}
/** La date suivante d'un rappel qui revient. Chaque semaine : le prochain des jours choisis,
 *  sinon sept jours plus tard. Chaque mois : le jour dit, ramené au dernier jour du mois quand
 *  il est plus court. */
export function nextDate(d, repeat, days = [], dom = 0) {
  if (repeat === 'semaine') {
    if (!days?.length) return addDays(d, 7);
    for (let i = 1; i <= 7; i++) if (days.includes(isoDay(addDays(d, i)))) return addDays(d, i);
  }
  if (repeat === 'mois') return domIn(d.getFullYear(), d.getMonth() + 1, dom || d.getDate());
  if (repeat === 'an') return new Date(d.getFullYear() + 1, d.getMonth(), d.getDate());
  return d;
}
/** Ce rappel tombe-t-il ce jour-là ? Sa date, ou un de ses passages suivants s'il revient. */
export function occursOn(e, day) {
  const d = ymd(day);
  if (e.date === d) return true;
  if (!e.repeat || e.done || !e.date || d < e.date) return false;
  const first = dateOf(e.date);
  if (e.repeat === 'semaine') return (e.days?.length ? e.days : [isoDay(first)]).includes(isoDay(day));
  if (e.repeat === 'mois')
    return day.getDate() === domIn(day.getFullYear(), day.getMonth(), e.dom || first.getDate()).getDate();
  if (e.repeat === 'an') return day.getMonth() === first.getMonth() && day.getDate() === first.getDate();
  return false;
}
const JOURS_LONGS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
/** « Chaque lundi et jeudi », « Le 15 de chaque mois » : le rythme d'un rappel, en clair. */
export function repeatSay(e) {
  if (e.repeat === 'semaine') {
    const days = e.days?.length ? e.days : e.date ? [isoDay(dateOf(e.date))] : [];
    if (days.length === 7) return 'Tous les jours';
    const names = days.map((d) => JOURS_LONGS[d - 1]);
    return 'Chaque ' + (names.length > 1 ? names.slice(0, -1).join(', ') + ' et ' + names.at(-1) : names[0] ?? 'semaine');
  }
  if (e.repeat === 'mois') {
    const dom = e.dom || (e.date ? dateOf(e.date).getDate() : 1);
    return `Le ${dom === 1 ? '1er' : dom} de chaque mois`;
  }
  if (e.repeat === 'an') return 'Chaque année';
  return '';
}
/** Le passage suivant d'un rappel qui revient, sans ceux qui sont déjà derrière nous. */
export function nextPass(e) {
  const today = ymd(new Date(app.now));
  let n = nextDate(dateOf(e.date), e.repeat, e.days, e.dom);
  for (let i = 0; i < 400 && ymd(n) < today; i++) n = nextDate(n, e.repeat, e.days, e.dom);
  return ymd(n);
}
/** Un rappel coché disparaît ; s'il revient, il repart à son passage suivant. */
export function toggleReminder(e) {
  if (e.repeat && !e.done && e.date) {
    e.date = nextPass(e);
    e.done = false;
    e.lastDone = Date.now();
  } else {
    e.done = !e.done;
  }
  touchReminder(e);
}
/** Supprimé : gardé sans date un mois, pour que la suppression gagne sur les autres appareils. */
export function removeReminder(e) {
  e.deleted = true;
  e.date = '';
  touchReminder(e);
}
export const hm = (m) =>
  m % 60 === 0 ? `${Math.floor(m / 60)} h` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, '0')}`;

// ---- Modifications ----

const newId = () =>
  Array.from({ length: 8 }, () => 'abcdefghijklmnopqrstuvwxyz0123456789'[Math.floor(Math.random() * 36)]).join('');

let timer;
function changed() {
  write('bim.doc', $state.snapshot(app.doc));
  clearTimeout(timer);
  timer = setTimeout(sync, 1500);
}
export function touch(t) {
  t.updatedAt = Date.now();
  changed();
}

export function addTask(title, { priority = 2, domain = 'Contenu', sprint = null, meta = null, call = false, pickedOn = null } = {}) {
  const s = title.trim();
  if (!s) return;
  const now = Date.now();
  app.doc.tasks.push({
    id: newId(),
    title: s,
    note: '',
    links: [],
    domain,
    priority,
    source: '',
    rank: Math.max(0, ...app.doc.tasks.map((t) => t.rank ?? 0)) + 1,
    status: 'todo',
    createdAt: now,
    updatedAt: now,
    doneAt: null,
    pickedOn,
    call,
    sprint,
    deleted: false,
    ...(meta ? { meta } : {}),
  });
  changed();
  return app.doc.tasks.at(-1);
}
/** Une ligne d'agenda cochée devient une tâche faite, avec son propre identifiant : la même sur tous ses appareils. */
export function addLine(x) {
  const now = Date.now();
  app.doc.tasks.push({ note: '', links: [], priority: 2, rank: Math.max(0, ...app.doc.tasks.map((t) => t.rank ?? 0)) + 1,
    status: 'done', createdAt: now, updatedAt: now, doneAt: now, pickedOn: null, call: false, sprint: null, deleted: false, ...x });
  return app.doc.tasks.at(-1);
}
export function setPrio(t, p) {
  if (t.priority === p) return;
  t.priority = p;
  touch(t);
}
export function complete(t) {
  if (fromPublier(t)) return; // ses étapes se valident dans Publier
  advance(t, ymd(new Date(app.now)), t.status === "done", true);
  t.doneAt = Date.now();
  t.status = 'done';
  touch(t);
}
export function reopen(t) {
  if (fromPublier(t)) return;
  // Une ligne d'agenda décochée retourne dans la journée : elle n'est pas une tâche du To do.
  if (t.meta?.agenda != null) return remove(t);
  advance(t, ymd(new Date(app.now)), t.status === "done", false);
  // Les idées comptées en la cochant ne le sont plus.
  const fait = t.doneAt ? ymd(new Date(t.doneAt)) : '';
  if (!counts(t) && t.meta?.nombres?.[fait] != null) {
    const { [fait]: _, ...nombres } = t.meta.nombres;
    t.meta = { ...t.meta, nombres, faits: doneDays(t).filter((d) => d !== fait) };
  }
  t.archived = false;
  t.doneAt = null;
  t.status = 'todo';
  touch(t);
}
/** Toutes cochées : la tâche est faite. Une case décochée : elle redevient à faire. */
function settle(t) {
  if (!subs(t).length) return;
  const all = t.subs.every((s) => s.done);
  advance(t, ymd(new Date(app.now)), t.status === "done", all);
  if (all && t.status !== 'done') {
    t.doneAt = Date.now();
    t.status = 'done';
  } else if (!all && t.status === 'done') {
    t.archived = false;
    t.doneAt = null;
    t.status = 'todo';
  }
}
export function toggleSub(t, s) {
  if (fromPublier(t)) return;
  // Une tâche qui revient : la case vaut pour aujourd'hui, et le compte du jour la suit.
  if (repeats(t)) {
    s.done = !subDoneOn(t, s);
    if (s.done) s.doneAt = Date.now();
    else delete s.doneAt;
    daySubs(t);
    return touch(t);
  }
  s.done = !s.done;
  if (s.done) s.doneAt = Date.now();
  else delete s.doneAt;
  if (t.meta) delete t.meta.doing; // cocher une case reprend la main sur la section
  settle(t);
  touch(t);
}

/** Glisser une tâche d'une section à l'autre (En cours / À faire).
 *  `meta.doing` force la section tant qu'aucune sous-tâche n'est cochée ou décochée.
 *  « Terminé » ne se donne pas à la main : il faut cocher les sous-tâches. */
export function setSection(t, key) {
  if (key === 'done') return false;
  const auto = subs(t).some((s) => s.done);
  t.meta = t.meta ?? {};
  if (key === 'doing') {
    if (auto) delete t.meta.doing;
    else t.meta.doing = true;
  } else {
    if (auto) t.meta.doing = false;
    else delete t.meta.doing;
  }
  if (isComplete(t)) reopen(t);
  touch(t);
  return true;
}
/** Section d'une tâche : En cours / À faire / Terminé. */
export const sectionOf = (t) =>
  isComplete(t)
    ? 'done'
    : t.meta?.doing === true || (t.meta?.doing !== false && subs(t).some((s) => s.done))
      ? 'doing'
      : 'todo';
/** Ce qu'on note à la fin d'un bloc de rue : [clé, libellé, nombre ?]. */
export const BLOCK_FIELDS = [
  ['approches', 'Approches (sur 20)', true],
  ['avant', 'Abonnés avant', true],
  ['apres', 'Abonnés après', true],
  ['demandes', 'Demandes de place', true],
  ['oui', 'Nombre de oui', true],
  ['objection', 'Objection la plus entendue', false],
  ['changer', 'Une chose à changer au bloc suivant', false],
];
const gained = (s) =>
  s.data?.avant != null && s.data?.apres != null ? s.data.apres - s.data.avant : null;
/** « 20/20 · +3 ab. · 1/4 places », vide si rien n'est noté. */
export function blockSummary(s) {
  const d = s.data ?? {};
  const g = gained(s);
  return [
    d.approches != null ? `${d.approches}/20` : '',
    g != null ? `${g >= 0 ? '+' : ''}${g} ab.` : '',
    d.demandes != null || d.oui != null ? `${d.oui ?? 0}/${d.demandes ?? 0} places` : '',
  ].filter(Boolean).join(' · ');
}
export const hasData = (s) => Object.keys(s.data ?? {}).length > 0;
export function setSubField(t, s, key, isNum, v) {
  const x = String(v ?? '').trim();
  const d = { ...(s.data ?? {}) };
  if (!x || (isNum && Number.isNaN(parseInt(x, 10)))) delete d[key];
  else d[key] = isNum ? parseInt(x, 10) : x;
  if (Object.keys(d).length) s.data = d;
  else delete s.data;
  touch(t);
}
export function setSubResult(t, s, v) {
  const x = String(v ?? '').trim();
  if (x) s.result = x;
  else delete s.result;
  touch(t);
}
export function addSub(t, title) {
  const s = title.trim();
  if (!s || fromPublier(t)) return;
  t.subs = [...subs(t), { title: s, done: false }];
  settle(t);
  touch(t);
}
/** Écrit à la main les textes d'une tâche, ou d'une de ses sous-tâches : les temps du script,
 *  le hook, la description, les champs de son type. Un champ vidé s'efface. `script` : le
 *  script posé d'un bloc par une conversation cède la place à ses temps. */
export function setTexts(t, s, values, script = true) {
  const src = { ...((s ? s.parts : t.meta) ?? {}) };
  if (script) {
    delete src.script;
    if ('conclusion' in values) delete src.camera;
  }
  for (const [k, v] of Object.entries(values)) {
    const x = String(v ?? '').trim();
    if (s && k === 'Notes') { // la carte « Notes » d'une vidéo, c'est son texte long
      if (x) s.note = x;
      else delete s.note;
    } else if (x) src[k] = x;
    else delete src[k];
  }
  if (!s) t.meta = src;
  else if (Object.keys(src).length) s.parts = src;
  else delete s.parts;
  touch(t);
}

export function renameSub(t, s, title) {
  const x = String(title ?? '').trim();
  if (!x || x === s.title) return;
  s.title = x;
  touch(t);
}
export function removeSub(t, s) {
  t.subs = t.subs.filter((x) => x !== s);
  if (!t.subs.length) delete t.subs;
  settle(t);
  touch(t);
}
/** Copie une tâche, rangée juste après l'originale : même contenu, à refaire.
 *  Les résultats ne sont pas repris (cases décochées, pas de date de fin, pas de report). */
export function duplicate(t) {
  const now = Date.now();
  const c = {
    ...structuredClone($state.snapshot(t)),
    id: newId(),
    title: `${t.title} (copie)`,
    status: 'todo',
    doneAt: null,
    pickedOn: null,
    archived: false,
    deleted: false,
    createdAt: now,
    updatedAt: now,
    rank: (t.rank ?? 0) + 0.5,
  };
  delete c.result;
  if (c.meta) {
    delete c.meta.reports;
    delete c.meta.reporteDe;
    delete c.meta.passe; // l'historique reste à l'originale
  }
  if (c.subs) c.subs = c.subs.map((s) => ({ title: s.title, done: false }));
  app.doc.tasks.push(c);
  changed();
  return c;
}
export function remove(t) {
  t.deleted = true;
  touch(t);
}
export function putBack(t) {
  t.deleted = false;
  touch(t);
}
/** Range une tâche dans un couloir de priorité (et un sprint), avant `before` ou en fin de couloir. */
export function place(t, priority, sprint, before, lane) {
  t.priority = priority;
  if (sprint !== undefined) t.sprint = sprint;
  const others = lane.filter((x) => x !== t);
  const i = before ? others.indexOf(before) : others.length;
  const lo = others[i - 1]?.rank;
  const hi = others[i]?.rank;
  if (lo != null && hi != null) t.rank = (lo + hi) / 2;
  else if (lo != null) t.rank = lo + 1;
  else if (hi != null) t.rank = hi - 1;
  touch(t);
}

// ---- Synchro GitHub ----

const b64decode = (s) =>
  new TextDecoder().decode(Uint8Array.from(atob(s.replace(/\n/g, '')), (c) => c.charCodeAt(0)));
const b64encode = (s) => {
  let bin = '';
  for (const b of new TextEncoder().encode(s)) bin += String.fromCharCode(b);
  return btoa(bin);
};
const canon = (tasks) => JSON.stringify([...tasks].sort((a, b) => (a.id < b.id ? -1 : 1)));
/** Ce que le bureau écrit dans l'agenda : les clôtures, les sprints créés par une clôture, les rappels, le barème,
 *  les blocs et leurs jours retirés. */
const canonSprints = (d) => {
  const c = d.schedule?.closures ?? {};
  const raps = (d.schedule?.events ?? []).filter((e) => e.rappel === true || e.at).map((e) => [e.id, e.at ?? 0]).sort();
  const moves = (d.schedule?.moves ?? []).map((m) => `${m.key}>${m.toDate}@${m.toStart}`).sort();
  return JSON.stringify([[...(d.schedule?.sprints ?? [])].sort(), Object.keys(c).sort().map((k) => [k, c[k].at ?? 0]), raps,
    d.schedule?.points?.typesAt ?? 0, d.schedule?.blocksAt ?? 0, moves]);
};

/** Fusion par tâche : la version la plus récente gagne. L'agenda vient du dépôt, sauf les
 *  clôtures (pour un même sprint, la décision la plus récente l'emporte), les sprints, les
 *  rappels et les déplacements, réunis, l'heure d'une date déplacée ici, le barème des points (le dernier réglé) et les blocs
 *  (le côté qui les a touchés en dernier). */
export function merge(remote) {
  const mine = new Map(app.doc.tasks.map((t) => [t.id, t]));
  const out = [];
  for (const r of remote.tasks ?? []) {
    const l = mine.get(r.id);
    // À égalité, la version du dépôt : une modification d'ici porte toujours une date plus récente.
    const here = l && $state.snapshot(l);
    out.push(!here ? r : (here.updatedAt ?? 0) > (r.updatedAt ?? 0) ? keepVideo(here, r) : keepVideo(r, here));
    mine.delete(r.id);
  }
  for (const l of mine.values()) out.push($state.snapshot(l));
  const ls = $state.snapshot(app.doc.schedule ?? {});
  const rs = remote.schedule ?? {};
  const cl = { ...(rs.closures ?? {}) };
  for (const [k, v] of Object.entries(ls.closures ?? {})) {
    if ((v.at ?? 0) > (cl[k]?.at ?? 0)) cl[k] = v;
  }
  const schedule = { ...rs, sprints: [...new Set([...(rs.sprints ?? []), ...(ls.sprints ?? [])])].sort() };
  // Rappels : réunis des deux côtés ; pour un même rappel, la modification la plus récente.
  const raps = new Map();
  for (const e of [...(rs.events ?? []), ...(ls.events ?? [])].filter((e) => e.rappel === true)) {
    if (!raps.has(e.id) || (e.at ?? 0) > (raps.get(e.id).at ?? 0)) raps.set(e.id, e);
  }
  const old = Date.now() - 30 * 86400000;
  const kept = [...raps.values()].filter((e) => !(e.deleted && (e.at ?? 0) < old)).sort((a, b) => (a.id < b.id ? -1 : 1));
  // Dates : celles du dépôt ; celle qu'on a déplacée en dernier garde son heure.
  const dates = (rs.events ?? []).filter((e) => e.rappel !== true).map((e) => {
    const l = (ls.events ?? []).find((x) => x.id === e.id);
    return l && (l.at ?? 0) > (e.at ?? 0) ? l : e;
  });
  if (kept.length || dates.length) schedule.events = [...kept, ...dates];
  if (Object.keys(cl).length) schedule.closures = cl;
  // Blocs touchés à la main : le côté qui les a modifiés en dernier, même vidés.
  if ((ls.blocksAt ?? 0) > (rs.blocksAt ?? 0)) {
    schedule.blocks = ls.blocks ?? [];
    schedule.blocksAt = ls.blocksAt;
  }
  // Déplacements et jours retirés : réunis ; pour un même bloc un même jour, le dernier fait.
  const mv = new Map((rs.moves ?? []).map((m) => [m.key, m]));
  for (const m of ls.moves ?? []) if (!mv.has(m.key) || (m.at ?? 0) >= (mv.get(m.key).at ?? 0)) mv.set(m.key, m);
  if (mv.size) schedule.moves = [...mv.values()].sort((a, b) => (a.key < b.key ? -1 : 1));
  // Le barème des points : le côté qui l'a réglé en dernier.
  if ((ls.points?.typesAt ?? 0) > (rs.points?.typesAt ?? 0)) {
    schedule.points = { ...(rs.points ?? {}), types: ls.points.types, typesAt: ls.points.typesAt };
  }
  if (canonSprints({ schedule }) !== canonSprints(remote)) schedule.updatedAt = Math.max(rs.updatedAt ?? 0, ls.updatedAt ?? 0);
  return { ...remote, tasks: out, schedule };
}

let busy = false;
export async function sync() {
  if (!app.repo || !app.token || busy) return;
  busy = true;
  app.sync = 'sync';
  const base = `https://api.github.com/repos/${app.repo}/contents/backlog.json`;
  const headers = {
    Authorization: `Bearer ${app.token}`,
    Accept: 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };
  try {
    for (let i = 0; i < 3; i++) {
      const r = await fetch(`${base}?t=${Date.now()}`, { headers, cache: 'no-store' });
      let sha;
      let remote = emptyDoc();
      if (r.status === 200) {
        const j = await r.json();
        sha = j.sha;
        remote = JSON.parse(b64decode(j.content));
      } else if (r.status === 401) {
        throw new Error('GitHub ne reconnaît pas ce jeton : il est mal copié ou expiré.');
      } else if (r.status === 404) {
        throw new Error(
          `Ce jeton ne voit pas le dépôt ${app.repo}. Sur GitHub : « Only select repositories » → bim-data, puis Contents → « Read and write ».`,
        );
      } else {
        throw new Error(`GitHub a répondu ${r.status}`);
      }
      const merged = merge(structuredClone(remote));
      newDay(merged.tasks, true);
      app.doc = merged;
      write('bim.doc', merged);
      if (canon(merged.tasks) === canon(remote.tasks ?? []) && canonSprints(merged) === canonSprints(remote)) break;
      const p = await fetch(base, {
        method: 'PUT',
        headers,
        body: JSON.stringify({
          message: 'bim : synchro (bureau)',
          content: b64encode(JSON.stringify(merged, null, 1)),
          sha,
        }),
      });
      if (p.ok) break;
      if (p.status === 403 || p.status === 404) {
        throw new Error(`Ce jeton peut lire ${app.repo} mais pas y écrire : Contents → « Read and write ».`);
      }
      if (p.status !== 409 && p.status !== 422) throw new Error(`GitHub a refusé l'écriture (${p.status})`);
      if (i === 2) throw new Error('Conflit de synchro, réessaie');
    }
    app.sync = 'ok';
    app.error = '';
  } catch (e) {
    app.sync = 'error';
    app.error = e.message || `${e}`;
  }
  busy = false;
}

export async function link(repo, token) {
  app.repo = repo.trim();
  app.token = token.trim();
  write('bim.repo', app.repo);
  write('bim.token', app.token);
  await sync();
}

// Au retour sur l'onglet et toutes les 45 secondes : reprendre ce que le téléphone a changé.
document.addEventListener('visibilitychange', () => document.visibilityState === 'visible' && sync());
setInterval(() => document.visibilityState === 'visible' && sync(), 45000);
