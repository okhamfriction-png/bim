// Les statistiques : ce qui a été fait, semaine par semaine ou mois par mois, et ce qui ne l'a pas
// été. Mêmes calculs que sur le téléphone (lib/stats.dart), à partir des tâches ; rien n'est
// enregistré ici. La page elle-même est dans Kpi.svelte.
import { app, repeats, catOf, unitPoints, deliveries, history, kidsWeek, mondayOf, addDays, ymd, dateOf, healthLevel, healthDays as filled, HEALTH } from './store.svelte.js';
import { lookOf } from './types.js';

/** Un genre de tâche, tel qu'il se lit dans les camemberts : sa couleur ne change jamais, quels que
 * soient les filtres. L'ordre compte aussi : deux voisins se distinguent toujours. */
export const FAMILIES = {
  video: { name: 'Vidéos', icon: 'video', color: '#f03a2e' },
  micro: { name: 'Micro-trottoir', icon: 'micro', color: '#0891b2' },
  maxime: { name: 'Maximes', icon: 'maxime', color: '#d28e05' },
  destiny: { name: 'Destiny', icon: 'theatre', color: '#8b5cf6' },
  montage: { name: 'Montage', icon: 'montage', color: '#16a34a' },
  drague: { name: 'Drague de rue', icon: 'drague', color: '#ec4899' },
  mission: { name: 'Mission', icon: 'mission', color: '#3b82f6' },
  reste: { name: 'Le reste', icon: 'checklist', color: '#64748b' },
};
/** Les deux sortes de semaine, aux couleurs qu'elles ont déjà dans les jours à venir. */
export const SORTS = {
  sans: { name: 'Sans enfants', icon: 'self_improvement', color: '#0ea5e9' },
  avec: { name: 'Avec enfants', icon: 'family_restroom', color: '#ec4899' },
};
const KEYS = Object.keys(FAMILIES);

/** Le genre d'une tâche : ce que dit son icône, puis sa catégorie. */
export function familyOf(t) {
  const k = lookOf(t), cat = catOf(t);
  if (['micro', 'maxime', 'drague', 'montage'].includes(k)) return k;
  if (['youtube', 'short', 'story', 'face', 'actu', 'video', 'vlog', 'tournage', 'rue'].includes(k)) return 'video';
  if (cat === 'Destiny' || ['repet', 'promo'].includes(k)) return 'destiny';
  if (cat === 'Mission') return 'mission';
  if (k === 'theatre') return cat === 'Contenu' ? 'video' : 'destiny'; // l'impro de rue se filme
  if (k === 'defi' && cat === 'Contenu') return 'video';
  if (['mission', 'code'].includes(k)) return 'mission';
  if (cat === 'Contenu') {
    if (['tri', 'verif', 'ecoute', 'publication'].includes(k)) return 'montage';
    if (k === 'ecriture') return 'video';
  }
  return 'reste';
}

const MONTHS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const SHORTS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const DAY = 86400000;
export const shortMonth = (d) => SHORTS[d.getMonth()];
const between = (a, b) => Math.round((Date.UTC(b.getFullYear(), b.getMonth(), b.getDate()) - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / DAY);

/** Une semaine, du lundi au dimanche, ou un mois du calendrier. `to` : le premier jour d'après. `cut` :
 * ses premiers jours seulement, pour la comparer à une période qui n'est pas finie. */
function span(from, month, cut = null) {
  const end = month ? new Date(from.getFullYear(), from.getMonth() + 1, 1) : addDays(from, 7);
  const to = cut != null && addDays(from, cut) < end ? addDays(from, cut) : end;
  const z = addDays(from, 6);
  const name = MONTHS[from.getMonth()];
  return {
    id: (month ? 'm' : 's') + ymd(from), from, to, month, cut, days: between(from, to), running: end.getTime() > app.now,
    label: month ? `${name[0].toUpperCase()}${name.slice(1)} ${from.getFullYear()}`
      : from.getMonth() === z.getMonth() ? `${from.getDate()} – ${z.getDate()} ${MONTHS[z.getMonth()]}`
        : `${from.getDate()} ${shortMonth(from)} – ${z.getDate()} ${shortMonth(z)}`,
  };
}

/** Seulement les `n` premiers jours. */
export const firstDays = (s, n) => span(s.from, s.month, n);

const sum = (l) => l.reduce((a, b) => a + b, 0);
/** Les genres dans leur ordre, sans ceux qui n'ont rien. */
const ordered = (o) => Object.fromEntries(KEYS.filter((k) => o[k]).map((k) => [k, o[k]]));

/** Quand c'était : « Cette semaine », « Semaine dernière », « Il y a 3 semaines ». Un mois ne le dit que
 * s'il est en cours. */
export function whenOf(s, x) {
  if (x.month) return x.running ? 'En cours' : '';
  const n = s.ago(x);
  return n === 0 ? 'Cette semaine' : n === 1 ? 'Semaine dernière' : `Il y a ${n} semaines`;
}

/** Le calcul, fait une fois pour toute la page. `sort` : '' toutes les semaines, 'sans' ou 'avec'
 * les enfants. `family` : un seul genre de tâche, '' pour tous. */
export function stats() {
  const now = new Date(app.now);
  const gains = []; // [jour, genre, points]
  const kind = new Map();
  let first = null; // le jour de la toute première chose comptée
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    const k = familyOf(t);
    kind.set(t, k);
    const c = unitPoints(t);
    if (!c) continue;
    for (const [at, units] of deliveries(t)) {
      const x = new Date(at);
      const d = new Date(x.getFullYear(), x.getMonth(), x.getDate());
      gains.push([d, k, units * c]);
      if (!first || d < first) first = d;
    }
  }
  // Installer une appli ne compte pas : ni point, ni tâche faite.
  const lines = history().filter((e) => lookOf(e.task) !== 'installation').map((e) => [dateOf(e.day), kind.get(e.task), e]);

  const known = new Map();
  const kidsOn = (d) => {
    const m = ymd(mondayOf(d));
    if (!known.has(m)) known.set(m, kidsWeek(d));
    return known.get(m);
  };
  const inside = (d, s, sort) => d >= s.from && d < s.to && (!sort || kidsOn(d) === (sort === 'avec'));
  const thisWeek = mondayOf(now);
  /** Il y a combien de semaines : 0 celle en cours, 1 la dernière. */
  const ago = (s) => Math.round(between(s.from, thisWeek) / 7);

  /** Les semaines, de la première où quelque chose a compté à celle en cours. */
  function weeks(sort = '') {
    const out = [];
    let d = first ? mondayOf(first) : thisWeek;
    if (d > thisWeek) d = thisWeek;
    for (; d <= thisWeek; d = addDays(d, 7)) if (!sort || kidsOn(d) === (sort === 'avec')) out.push(span(d, false));
    return out;
  }
  /** Les mois, du premier où quelque chose a compté au mois en cours. */
  function months() {
    const a = first ?? now, out = [];
    for (let d = new Date(a.getFullYear(), a.getMonth(), 1); d <= now; d = new Date(d.getFullYear(), d.getMonth() + 1, 1)) out.push(span(d, true));
    return out;
  }
  /** La période à montrer : celle qui contient le lundi `at`, la semaine en cours d'office. Un mois
   * est celui du jeudi de cette semaine-là. Null : aucune semaine de cette sorte. */
  function pick({ month = false, sort = '', at = null } = {}) {
    const l = month ? months() : weeks(sort);
    if (!l.length) return null;
    const m = at ?? thisWeek, d = month ? addDays(m, 3) : m;
    return l.findLast((s) => s.from <= d) ?? l[0];
  }
  /** Le lundi qui ramène à cette période : la semaine elle-même, la dernière d'un mois. */
  const anchor = (s) => (s.month ? mondayOf(addDays(s.to, -4)) : s.from);
  /** À quoi la comparer : la période juste avant, et la dernière semaine de la même sorte. Une
   * semaine avec les enfants ne se compare vraiment qu'à une autre semaine avec les enfants. */
  function refs(s, sort = '') {
    const l = s.month ? months() : weeks();
    const i = l.findIndex((x) => x.id === s.id);
    if (i <= 0) return { before: null, same: null };
    const before = l[i - 1];
    if (s.month) return { before, same: null };
    const kids = kidsOn(s.from);
    const same = l.slice(0, i).findLast((w) => kidsOn(w.from) === kids) ?? null;
    return { before: !sort && before !== same ? before : null, same };
  }
  /** Celle qu'on met en face : la période de `at`, ou à défaut la voisine. Null : il n'y en a qu'une. */
  function rival(s, { sort = '', at = null } = {}) {
    const l = s.month ? months() : weeks(sort);
    if (l.length < 2) return null;
    const b = at && pick({ month: s.month, sort, at });
    if (b && b.id !== s.id) return b;
    const i = l.findIndex((x) => x.id === s.id);
    return i > 0 ? l[i - 1] : l[i + 1];
  }
  /** Deux périodes à égalité : tant que l'une est en cours, l'autre s'arrête au même jour. `days` : le
   * nombre de jours comparés, null si les deux comptent en entier. */
  function fair(a, b) {
    if (!a.running && !b.running) return { a, b, days: null };
    const n = between((a.running ? a : b).from, now) + 1;
    if (n >= a.days && n >= b.days) return { a, b, days: null };
    return { a: firstDays(a, n), b: firstDays(b, n), days: n };
  }
  /** Combien de jours de cette période ont une santé à montrer : aujourd'hui ne compte qu'une fois
   * rempli, il se coche le lendemain. */
  function healthDays(s) {
    const n = between(s.from, now);
    return n >= s.days ? s.days : n + (HEALTH.some(([k]) => healthLevel(ymd(now), k) > 0) ? 1 : 0);
  }
  /** La santé, case par case : le niveau de chaque jour, null pour un jour qui ne compte pas encore, ou
   * pas du tout. `held` : les jours tenus, dès la première coche, comme pour les séries. `due` : les
   * jours qui comptent. */
  function health(s, { sort = '', upTo = null } = {}) {
    const start = filled()[0], n = upTo ?? healthDays(s);
    const on = Array.from({ length: s.days }, (_, i) => addDays(s.from, i))
      .map((d, i) => (i < n && start && ymd(d) >= start && (!sort || kidsOn(d) === (sort === 'avec')) ? ymd(d) : null));
    const days = Object.fromEntries(HEALTH.map(([k]) => [k, on.map((d) => (d ? healthLevel(d, k) : null))]));
    const held = Object.fromEntries(HEALTH.map(([k]) => [k, days[k].filter((x) => x > 0).length]));
    return { days, held, due: on.filter(Boolean).length };
  }
  /** Les points de la période, par genre de tâche, dans l'ordre des genres. */
  function byFamily(s, sort = '') {
    const n = {};
    for (const [d, k, v] of gains) if (inside(d, s, sort)) n[k] = (n[k] ?? 0) + v;
    return ordered(n);
  }
  function points(s, { sort = '', family = '' } = {}) {
    const m = byFamily(s, sort);
    return family ? m[family] ?? 0 : sum(Object.values(m));
  }
  /** Jour par jour : les points de chacun, par genre. */
  function byDay(s, { sort = '', family = '' } = {}) {
    const out = Array.from({ length: s.days }, () => ({}));
    for (const [d, k, v] of gains) {
      if (!inside(d, s, sort) || (family && k !== family)) continue;
      const m = out[between(s.from, d)];
      m[k] = (m[k] ?? 0) + v;
    }
    return out.map(ordered);
  }
  /** Fait ou pas fait : une ligne d'historique, une tâche un jour donné. Chaque tâche qui revient
   * garde ses jours : full (faite), part (en partie), missed (restée sans coche). */
  function tally(s, { sort = '', family = '' } = {}) {
    const out = { full: 0, part: 0, missed: 0, byCat: {}, rituals: [], once: [] };
    const rit = new Map();
    for (const [d, k, e] of lines) {
      if (!inside(d, s, sort) || (family && k !== family)) continue;
      const state = !e.kept ? 'missed' : e.part ? 'part' : 'full';
      out[state]++;
      if (e.kept) out.byCat[catOf(e.task)] = (out.byCat[catOf(e.task)] ?? 0) + 1;
      if (repeats(e.task)) {
        if (!rit.has(e.task)) rit.set(e.task, { task: e.task, days: {} });
        rit.get(e.task).days[e.day] = state;
      } else out.once.push(e);
    }
    for (const r of rit.values()) {
      const l = Object.values(r.days);
      r.due = l.length;
      r.held = l.filter((x) => x !== 'missed').length;
      r.rate = r.due ? r.held / r.due : 0;
    }
    out.rituals = [...rit.values()].sort((a, b) =>
      b.rate - a.rate || b.due - a.due || (a.task.title < b.task.title ? -1 : 1));
    out.done = out.full + out.part;
    out.all = out.done + out.missed;
    return out;
  }
  /** La moyenne et le record des semaines finies d'une sorte ; null s'il n'y en a pas encore. */
  function level(sort, family = '') {
    const l = weeks(sort).filter((w) => !w.running).map((w) => points(w, { family }));
    return l.length ? { avg: Math.round(sum(l) / l.length), best: Math.max(...l) } : null;
  }
  return { ago, kidsOn, weeks, months, pick, anchor, refs, rival, fair, healthDays, health, byFamily, points, byDay, tally, level };
}
