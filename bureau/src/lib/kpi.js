// Tableau de bord : mêmes calculs que l'appli du téléphone (lib/kpi.dart), à partir des tâches
// et des clôtures. Rien n'est enregistré ici.
import {
  app, kindOf, catOf, parked, repeats, valueBetween, pointsBetween, firstPointAt, kidsWeek,
  record, counts, countUnit, mondayOf, addDays, dateOf, PRIO, prioOf, ymd, health, healthDays, HEALTH,
} from './store.svelte.js';

const DAY = 86400000;
const subs = (t) => t.subs ?? [];

/** Les `n` dernières semaines jusqu'à celle du lundi `last`, de la plus ancienne à la plus
 * récente : son total de points, si les enfants étaient là, si elle est encore en cours, et
 * si elle compte (rien ne compte avant la toute première chose faite). */
export function weekHistory(last, n) {
  const first = firstPointAt();
  const cur = mondayOf(new Date(app.now)).getTime();
  return Array.from({ length: n }, (_, i) => {
    const monday = addDays(last, -7 * (n - 1 - i));
    const end = addDays(monday, 7).getTime();
    return {
      monday,
      pts: valueBetween(monday.getTime(), end),
      kids: kidsWeek(monday),
      running: monday.getTime() >= cur,
      counted: first != null && end > first,
    };
  });
}
/** Moyenne et record des semaines d'une sorte. La moyenne ne prend que les semaines finies. */
export function weekStats(h, kids) {
  const done = h.filter((w) => w.kids === kids && w.counted && !w.running).map((w) => w.pts);
  const all = h.filter((w) => w.kids === kids && w.counted).map((w) => w.pts);
  return {
    n: done.length,
    avg: done.length ? done.reduce((a, b) => a + b, 0) / done.length : null,
    best: Math.max(0, ...all),
  };
}

export const median = (l) => {
  if (!l.length) return null;
  const s = [...l].sort((a, b) => a - b);
  return s.length % 2 ? s[(s.length - 1) / 2] : (s[s.length / 2 - 1] + s[s.length / 2]) / 2;
};
/** « 3 j », « 5 h », « – » sans donnée. */
export const days = (d) =>
  d == null ? '–' : d < 1 ? `${Math.max(1, Math.round(d * 24))} h` : d < 10 ? `${d.toFixed(1).replace('.', ',')} j` : `${Math.round(d)} j`;

/** Tous les indicateurs sur `weeks` semaines, en reculant de `back` semaines depuis la semaine
 * en cours : `back` à 0 finit sur cette semaine, à 1 sur la semaine passée. */
export function kpi(weeks, back = 0) {
  const now = app.now;
  const m0 = addDays(mondayOf(new Date(now)), -7 * back);
  const mondays = Array.from({ length: weeks }, (_, i) => addDays(m0, -7 * (weeks - 1 - i)));
  const span = mondays.map((m) => [m.getTime(), addDays(m, 7).getTime()]);
  const ix = (ms) => (ms == null ? -1 : span.findIndex(([a, b]) => ms >= a && ms < b));
  const zero = () => Array(weeks).fill(0);
  const k = {
    weeks, back, mondays, created: zero(), done: zero(), dropped: zero(),
    points: span.map(([a, b]) => pointsBetween(a, b)), // par semaine : type de tâche → points
    byCat: {}, byPrio: {}, lead: [], leadByPrio: {},
    open: 0, parked: 0, repeating: 0, stale: 0, reported: 0, reportedTwice: 0, ages: [0, 0, 0, 0],
    thisWeek: [],
    // Ce qui revient : attendu, tenu, et ce qui a été compté. Un jour attendu et passé sans
    // être coché est raté — ces tâches-là ne se rattrapent pas.
    rituals: [],
  };
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    const c = ix(t.createdAt);
    if (c >= 0) k.created[c]++;
    if (t.status === 'done') {
      const d = ix(t.doneAt);
      if (d >= 0) {
        k.done[d]++;
        k.byCat[catOf(t)] = (k.byCat[catOf(t)] ?? 0) + 1;
        k.byPrio[PRIO[prioOf(t)]] = (k.byPrio[PRIO[prioOf(t)]] ?? 0) + 1;
        if (t.createdAt > 0) {
          const n = Math.max(0, t.doneAt - t.createdAt) / DAY;
          k.lead.push(n);
          (k.leadByPrio[prioOf(t)] ??= []).push(n);
        }
      }
    } else if (t.status === 'dropped') {
      const d = ix(t.updatedAt);
      if (d >= 0) k.dropped[d]++;
    } else if (parked(t)) {
      k.parked++;
    } else {
      k.open++;
      if (repeats(t)) k.repeating++;
      if (t.updatedAt < now - 7 * DAY) k.stale++;
      if ((t.meta?.reports ?? 0) >= 1) k.reported++;
      if ((t.meta?.reports ?? 0) >= 2) k.reportedTwice++;
      const age = (now - t.createdAt) / DAY;
      k.ages[age <= 7 ? 0 : age <= 30 ? 1 : age <= 90 ? 2 : 3]++;
    }
  }
  const to = addDays(mondays[mondays.length - 1], 7);
  for (const t of app.doc.tasks) {
    if (t.deleted || !repeats(t)) continue;
    const r = record(t, mondays[0], to);
    if (!r.due && !r.held) continue;
    k.rituals.push({ task: t, ...r, rate: r.due ? r.held / r.due : 0,
                     counts: counts(t), unit: countUnit(t) });
  }
  k.rituals.sort((a, b) => a.rate - b.rate || b.due - a.due);

  // La dernière semaine de la période, jour par jour : elle se remplit toute seule.
  for (let i = 0; i < 7; i++) {
    const day = addDays(mondays[mondays.length - 1], i);
    if (day.getTime() > now) break;
    k.thisWeek.push(valueBetween(day.getTime(), addDays(day, 1).getTime()));
  }
  const sum = (l) => l.reduce((a, b) => a + b, 0);
  k.totalDone = sum(k.done);
  k.totalCreated = sum(k.created);
  k.totalDropped = sum(k.dropped);
  k.totalPoints = sum(k.points.map((w) => sum(Object.values(w))));
  // Les points de la période, par type de tâche.
  k.pointsByType = {};
  for (const w of k.points) for (const [x, v] of Object.entries(w)) k.pointsByType[x] = (k.pointsByType[x] ?? 0) + v;
  return k;
}

/** Section « Santé » : jours tenus par semaine sur 8 semaines, séries, croisement avec la rue. */
export function santeKpi() {
  const weeks = 8;
  const today = new Date(app.now);
  today.setHours(0, 0, 0, 0);
  const m0 = mondayOf(today);
  const keys = HEALTH.map(([x]) => x);
  const k = { mondays: [], by: Object.fromEntries(keys.map((x) => [x, []])), every: [], streak: {}, best: {} };
  for (let i = weeks - 1; i >= 0; i--) {
    const mo = addDays(m0, -7 * i);
    k.mondays.push(mo);
    const n = Object.fromEntries(keys.map((x) => [x, 0]));
    let c = 0;
    for (let j = 0; j < 7; j++) {
      const d = ymd(addDays(mo, j));
      let every = true;
      for (const x of keys) {
        if (health(d, x) === true) n[x]++;
        else every = false;
      }
      c += every;
    }
    for (const x of keys) k.by[x].push(n[x]);
    k.every.push(c);
  }
  const all = healthDays();
  for (const key of keys) {
    // En cours : on remonte depuis aujourd'hui (ou hier si aujourd'hui n'est pas renseigné).
    let d = health(ymd(today), key) === null ? addDays(today, -1) : today;
    let n = 0;
    while (health(ymd(d), key) === true) { n++; d = addDays(d, -1); }
    k.streak[key] = n;
    let top = 0, run = 0;
    if (all.length) {
      for (let x = dateOf(all[0]); x <= today; x = addDays(x, 1)) {
        run = health(ymd(x), key) === true ? run + 1 : 0;
        top = Math.max(top, run);
      }
    }
    k.best[key] = top;
  }
  // Approches notées par jour (le jour où le bloc de rue a été coché).
  const rue = {};
  for (const t of app.doc.tasks) {
    if (t.deleted || kindOf(t) !== 'rue') continue;
    for (const s of subs(t)) {
      if (s.data?.approches == null || !s.doneAt) continue;
      const d = ymd(new Date(s.doneAt));
      rue[d] = (rue[d] ?? 0) + s.data.approches;
    }
  }
  const held = [], missed = [];
  for (const [d, n] of Object.entries(rue)) {
    const v = health(d, 'm');
    if (v === true) held.push(n);
    if (v !== true) missed.push(n);
  }
  const avg = (l) => (l.length ? l.reduce((a, b) => a + b, 0) / l.length : 0);
  k.rue = { held: [held.length, avg(held)], missed: [missed.length, avg(missed)] };
  return k;
}
