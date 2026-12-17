// Ce qui se garde d'un jour à l'autre, mêmes règles que sur le téléphone (lib/jours.dart).
// Une tâche qui revient porte le contenu de sa journée : les vidéos d'actu, la maxime, la
// question du micro-trottoir. Au changement de jour, ce contenu est rangé à sa date, et
// l'historique le relit tel qu'il était. Les vidéos repartent à blanc chaque matin.
//
// `meta.lot`   : le jour (aaaa-mm-jj) auquel appartient ce que la tâche montre ;
// `meta.vides` : combien de vidéos vides l'attendent chaque matin ;
// `meta.passe` : jour → { subs: [les vidéos, leurs textes, leurs cases] } ou { textes: {…} }.
//                Un texte n'est rangé que s'il change : il vaut jusqu'au rangement suivant.
import { ymd, dateOf, addDays, repeats, subDoneOn, countOn, hasScript, schemeOf, textsFrom } from './store.svelte.js';
import { typeOf } from './types.js';

/** Les vidéos vides qui attendent chaque matin. */
export const VIDEOS_PER_DAY = 3;
/** Au-delà, une journée ne garde que ses titres et ses cases : le fichier partagé doit rester
 *  sous 1 Mo, la limite de lecture de GitHub. */
const TEXTS_KEPT_DAYS = 60;

const copy = (x) => JSON.parse(JSON.stringify(x));
export const blankVideos = (n) => Array.from({ length: n }, (_, i) => ({ title: `Vidéo ${i + 1}`, done: false }));
const isEmpty = (s, i) =>
  s.title === `Vidéo ${i + 1}` && !s.done && !String(s.note ?? '').trim() && !s.result
  && !Object.keys(s.data ?? {}).length && Object.values(s.parts ?? {}).every((v) => !String(v ?? '').trim());

/** Son contenu appartient-il à une journée ? Vidéos, micro-trottoir et maxime qui reviennent. */
export const dated = (t) => repeats(t) && hasScript(typeOf(t));
/** Repart-elle à blanc chaque matin ? Les vidéos du jour, et elles seules. */
export const blankDaily = (t) =>
  dated(t) && typeOf(t) === 'video' && ((t.subs ?? []).length > 0 || t.meta?.vides != null);
const blanks = (t) => Number(t.meta?.vides ?? VIDEOS_PER_DAY);
const isPast = (d) => ymd(d) < ymd(new Date());

function textsOf(t) {
  const out = {};
  for (const k of [...schemeOf(typeOf(t)).map(([x]) => x), 'hook', 'description', 'script', 'camera']) {
    if (String(t.meta?.[k] ?? '').trim()) out[k] = t.meta[k];
  }
  return out;
}
function textsAt(day, passe) {
  const k = Object.keys(passe).filter((x) => passe[x]?.textes && x <= day).sort().at(-1);
  return k ? passe[k].textes : {};
}

/** Les sous-tâches telles qu'elles étaient ce jour-là, cases comprises. Un jour où rien n'a été
 *  rempli rend ses vidéos vides ; s'il n'en reste que le compte, autant de cases cochées. */
export function subsOn(t, d) {
  if (!repeats(t) || !isPast(d)) return t.subs ?? [];
  const kept = t.meta?.passe?.[ymd(d)]?.subs;
  if (Array.isArray(kept)) return kept;
  if (!blankDaily(t)) return [];
  const n = countOn(t, d);
  return blankVideos(Math.max(n, blanks(t))).map((s, i) => ({ ...s, done: i < n }));
}
/** Vrai si la journée a gardé ses vidéos une par une (et pas seulement leur nombre). */
export const keptOn = (t, d) => Array.isArray(t.meta?.passe?.[ymd(d)]?.subs);
/** Les textes que la tâche portait ce jour-là : la maxime, la question du micro-trottoir. */
export const textsOn = (t, d) =>
  textsFrom(!dated(t) || !isPast(d) ? t.meta : textsAt(ymd(d), t.meta?.passe ?? {}), typeOf(t));

/** Range les cases d'un jour passé, et le compte de ce jour-là avec. Ne date pas la tâche. */
export function keepDay(t, day, list) {
  const d = ymd(day);
  const meta = copy(t.meta ?? {});
  meta.passe = { ...(meta.passe ?? {}), [d]: { ...(meta.passe?.[d] ?? {}), subs: copy(list) } };
  const n = list.filter((s) => s.done).length;
  meta.faits = (meta.faits ?? []).filter((x) => x !== d);
  if (n > 0) meta.faits.push(d);
  if (meta.compte) {
    meta.nombres = { ...(meta.nombres ?? {}) };
    if (n > 0) meta.nombres[d] = n;
    else delete meta.nombres[d];
  }
  t.meta = meta;
  t.status = 'todo';
}
/** Un jour passé : les `n` premières vidéos cochées, celles qui le sont déjà d'abord. */
export function tickedPast(t, day, n) {
  const l = copy(subsOn(t, day));
  let left = Math.min(l.length, Math.max(0, n)) - l.filter((s) => s.done).length;
  for (const s of left > 0 ? l : [...l].reverse()) {
    if (left === 0) break;
    if (left > 0 && !s.done) { s.done = true; left--; }
    else if (left < 0 && s.done) { s.done = false; left++; }
  }
  return l;
}

function lighten(passe, before) {
  const old = Object.keys(passe).filter((k) => k < before).sort();
  const last = old.filter((k) => passe[k].textes).at(-1);
  for (const k of old) {
    if (Array.isArray(passe[k].subs)) passe[k] = { subs: passe[k].subs.map((s) => ({ title: s.title, done: !!s.done })) };
    // Le plus récent des anciens textes vaut encore pour les jours qui suivent : il reste.
    else if (k !== last) delete passe[k];
  }
}

/** Passe la tâche au jour `now` : range la journée précédente et, pour les vidéos, en pose des
 *  vides. Rend vrai si quelque chose a bougé. Le résultat ne dépend que de la tâche et du jour :
 *  deux appareils qui partent du même état arrivent au même. */
export function rollTo(t, now) {
  const today = ymd(now);
  const lot = t.meta?.lot ?? '';
  if (t.deleted || !dated(t) || lot >= today) return false;
  const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const yesterday = addDays(midnight, -1);
  // Première fois : la tâche n'a pas de jour. Ce qu'elle montre y est depuis qu'on l'a touchée.
  const first = !lot;
  const since = new Date(t.updatedAt ?? 0);
  const fresh = since >= midnight;
  const meta = copy(t.meta ?? {});
  const passe = meta.passe ?? {};
  if (blankDaily(t)) {
    const n = blanks(t);
    if (!first || !fresh) {
      let d = first ? addDays(since, 0) : dateOf(lot);
      const week = addDays(midnight, -7);
      if (first && d < week) d = week;
      const last = first ? yesterday : d;
      for (; d <= last; d = addDays(d, 1)) {
        const day = (t.subs ?? []).map((s) => {
          const c = { ...copy(s), done: subDoneOn(t, s, d) };
          if (!c.done) delete c.doneAt;
          return c;
        });
        if (!day.every(isEmpty)) passe[ymd(d)] = { subs: day };
      }
      t.subs = blankVideos(n);
    }
    meta.vides = n;
  } else {
    const day = first ? ymd(fresh ? yesterday : since) : lot;
    const mine = copy(textsOf(t));
    if (JSON.stringify(mine) !== JSON.stringify(textsAt(day, passe))) passe[day] = { textes: mine };
  }
  lighten(passe, ymd(addDays(midnight, -TEXTS_KEPT_DAYS)));
  const keys = Object.keys(passe).sort();
  if (keys.length) meta.passe = Object.fromEntries(keys.map((k) => [k, passe[k]]));
  meta.lot = today;
  t.meta = meta;
  // Déjà touchée aujourd'hui : un cran de plus, pour que ce passage l'emporte à la fusion.
  if (fresh) t.updatedAt += 1;
  return true;
}
