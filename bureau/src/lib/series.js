// Les séries : depuis combien de temps un objectif est tenu sans en rater un, et le rang que ça donne.
// Les objectifs sont les cinq cases Santé et les tâches qui reviennent certains jours de la semaine.
// Mêmes règles que sur le téléphone (lib/series.dart), mêmes cas d'essai (mcp/essais/series.json).
import { app, ymd, addDays, dateOf, dueOn, doneDays, repeatOf, HEALTH } from './store.svelte.js';
import { typeOf, typeIcon, typeColor } from './types.js';

export const RANGS = [
  { jours: 7, nom: 'Bronze', duree: '7 jours', icon: '🥉', a: '#b4632a', b: '#8a4518' },
  { jours: 14, nom: 'Argent', duree: '2 semaines', icon: '🥈', a: '#718096', b: '#4a5568' },
  { jours: 21, nom: 'Or', duree: '3 semaines', icon: '🥇', a: '#c27c0a', b: '#8f5200' },
  { jours: 30, nom: 'Platine', duree: '1 mois', icon: '🏅', a: '#0d9488', b: '#0f5f5a' },
  { jours: 60, nom: 'Diamant', duree: '2 mois', icon: '💎', a: '#0284c7', b: '#4338ca' },
  { jours: 90, nom: 'Maître', duree: '3 mois', icon: '🛡️', a: '#9333ea', b: '#5b21b6' },
  { jours: 180, nom: 'Champion', duree: '6 mois', icon: '🏆', a: '#e11d48', b: '#881337' },
  { jours: 365, nom: 'Légende', duree: '1 an', icon: '👑', a: '#b45309', b: '#111827' },
];
/** La place du rang atteint avec ce nombre de jours ; -1 avant le premier. */
export const rangIndex = (jours) => RANGS.findLastIndex((r) => jours >= r.jours);
/** « 9 jours », puis « 2 semaines », « 1 mois » : le palier atteint, comme on le dit. */
export const dureeSerie = (jours) => (jours < 14 ? `${jours} jour${jours > 1 ? 's' : ''}` : RANGS[rangIndex(jours)].duree);

const utc = (d) => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
const ecart = (a, b) => Math.round((utc(b) - utc(a)) / 86400000);

/** Du premier au dernier jour tenu, sans jour attendu manqué entre les deux. La journée en cours ne
 *  casse rien, et la veille se coche encore aujourd'hui. `tenu` rend false pour un jour dit raté, null
 *  pour un jour pas rempli. `attend` : la veille n'est pas encore cochée. */
export function serieDe(auj, depuis, attendu, tenu) {
  let debut = null, fin = null, trou = false;
  for (let d = auj, i = 0; d >= depuis; d = addDays(d, -1), i++) {
    const h = tenu(d);
    if (h === true) {
      fin ??= d;
      debut = d;
    } else if (attendu(d)) {
      if (h === false || i > 1) break;
      if (i === 1) trou = true;
    }
  }
  if (!debut) return { jours: 0, attend: false, debut: null, fin: null };
  const attend = trou && debut < addDays(auj, -1);
  // La veille pas encore cochée ne compte pas : elle s'ajoutera en la cochant.
  return { jours: ecart(debut, fin) + 1 - (attend && +fin === +auj ? 1 : 0), attend, debut, fin };
}
/** La plus longue série de toujours, celle en cours comprise. */
export function recordDe(auj, depuis, enCours, attendu, tenu) {
  let best = enCours, debut = null;
  for (let d = depuis; d < addDays(auj, -1); d = addDays(d, 1)) {
    if (tenu(d) === true) {
      debut ??= d;
      best = Math.max(best, ecart(debut, d) + 1);
    } else if (attendu(d)) debut = null;
  }
  return best;
}

/** Tous les objectifs, la plus longue série d'abord. Le record relit tout : seulement si on le montre. */
export function objectifs({ records = false } = {}) {
  const auj = new Date(new Date(app.now).setHours(0, 0, 0, 0));
  const out = [];
  const add = (o, depuis, attendu, tenu) => {
    const s = serieDe(auj, depuis, attendu, tenu);
    const index = rangIndex(s.jours);
    out.push({ ...o, ...s, index, rang: RANGS[index] ?? null, prochain: RANGS[index + 1] ?? null,
      record: records ? recordDe(auj, depuis, s.jours, attendu, tenu) : s.jours });
  };
  const jours = new Map((app.doc.schedule?.events ?? []).filter((e) => e.sante && !e.deleted).map((e) => [e.sante, e]));
  const premier = jours.size ? dateOf([...jours.keys()].sort()[0]) : auj;
  for (const [k, nom, color, icon] of HEALTH)
    add({ id: `sante-${k}`, nom, icon, color, sante: k }, premier, () => true, (d) => jours.get(ymd(d))?.[k] ?? null);
  for (const t of app.doc.tasks) {
    if (t.deleted || repeatOf(t) !== 'jours' || t.status === 'dropped' || t.domain === 'Parking') continue;
    const faits = new Set(doneDays(t)), k = typeOf(t);
    add({ id: t.id, nom: t.title, icon: typeIcon(k), color: typeColor(k) },
      dateOf(t.meta?.depuis ?? ymd(new Date(t.createdAt ?? app.now))), (d) => dueOn(t, d), (d) => (faits.has(ymd(d)) ? true : null));
  }
  return out.sort((a, b) => b.jours - a.jours); // à égalité, l'ordre de l'écran
}
