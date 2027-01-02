// Ce qui se prépare à l'avance : une tâche revient toute seule, mais son thème se choisit pour une
// date. Mêmes règles que sur le téléphone (lib/themes.dart) et dans la commande (`bim theme`).
//
// `meta.themes` : jour (aaaa-mm-jj) → [les thèmes de ce jour-là]. Le thème d'une tâche à idées est une
//                 de ses idées : écrit ici, il entre dans sa liste ; fait, il est archivé comme les autres.
// Un thème posé un jour où la tâche ne vient pas d'habitude la fait venir ce jour-là ; sans thème, c'est `meta.aussi` :
// [les jours ajoutés], le contraire de `meta.sauf`.
import { ymd, dateOf, addDays, doneDay, repeats, isOpen, counts } from './store.svelte.js';
import { ideas, suggestions, appendIdea, sameIdea, cleanIdea, ideaTitle } from './idees.js';

const KEPT_DAYS = 60;
const setOn = (t, day) => (Array.isArray(t.meta?.themes?.[day]) ? t.meta.themes[day] : []);
/** Ses thèmes portent-ils sur ses idées ? */
export const themesAreIdeas = (t) => !!t.meta?.formatIdees;
/** Se refait-elle ? Elle revient d'elle-même, ou elle garde ses idées d'une fois sur l'autre (la face cam). */
export const seRefait = (t) => repeats(t) || themesAreIdeas(t);
/** Peut-on la mettre dans un jour ? Faite un autre jour, la face cam se reprend tant qu'il lui reste des idées. */
export const seReprend = (t) => repeats(t) || isOpen(t) ||
  (themesAreIdeas(t) && counts(t) && t.status === 'done' && suggestions(t).length > 0 && !doneDay(t, new Date()));

/** Ce qui a été choisi pour ce jour-là. Une idée faite un autre jour n'y est plus ; celle qui est
    devenue une vidéo de Publier reste prévue. */
export function themesSet(t, d) {
  if (!t.meta?.themes) return [];
  const day = ymd(d);
  return setOn(t, day).filter((x) => !ideas(t).some((i) =>
    i.texte === x && i.etat === 'faite' && !i.video && i.realiseeLe !== day));
}
/** Le thème de ce jour-là. YouTube s'écrit, se filme et se monte dans la semaine : le sujet posé le
    mardi vaut encore le samedi, tant qu'un autre ne l'a pas remplacé. */
export function themesOn(t, d) {
  let l = themesSet(t, d);
  if (t.meta?.titresJour) for (let i = 1; !l.length && i < (d.getDay() || 7); i++) l = themesSet(t, addDays(d, -i));
  return l;
}
/** Un sujet suivi sur plusieurs jours, et ce n'est pas encore le dernier : la séance se coche, l'idée
    n'est pas finie. */
export const themeGoesOn = (t, d) => (t.meta?.finIdeeJour ?? 0) > (d.getDay() || 7) && themesOn(t, d).length > 0;
/** L'idée qui porte ce texte, avec son résumé ; sinon le texte tel quel. */
export const ideaOf = (t, x) => ideas(t).find((i) => i.texte === x) ?? { texte: x };
/** Le thème tel qu'il se lit sous le nom de la tâche. */
export const themeSay = (t, d) => themesOn(t, d).map((x) => ideaTitle(ideaOf(t, x))).join(' · ');
/** Ses idées, celles prévues ce jour-là d'abord. */
export function suggestionsOn(t, d) {
  const l = suggestions(t), first = themesOn(t, d);
  return [...l.filter((i) => first.includes(i.texte)), ...l.filter((i) => !first.includes(i.texte))];
}
/** Prévue ce jour-là avec un thème, ou hors de ses jours, et pas retirée depuis. Retirée, elle garde son thème : il revient avec
    elle si elle y est remise, et il peut servir un autre jour d'ici là. */
export const themePlanned = (t, d) => !t.meta?.sauf?.includes(ymd(d)) && (themesSet(t, d).length > 0 || !!t.meta?.aussi?.includes(ymd(d)));
/** Le jour à venir où ce thème est déjà prévu, à part `except`. */
export function themeDay(t, x, except = null) {
  const now = ymd(new Date());
  const [day] = Object.keys(t.meta?.themes ?? {})
    .filter((k) => k >= now && (!except || k !== ymd(except)) && !t.meta.sauf?.includes(k) && setOn(t, k).includes(x)).sort();
  return day ? dateOf(day) : null;
}
/** Ce qu'on peut choisir pour ce jour-là : ce qui est déjà posé, puis ses idées. Une tâche dont les thèmes
    s'écrivent à part propose aussi ceux qui sont restés sans coche. */
export function themeChoices(t, d) {
  const l = new Map(themesSet(t, d).map((x) => [x, ideaOf(t, x)]));
  for (const i of suggestions(t)) l.has(i.texte) || l.set(i.texte, i);
  if (!themesAreIdeas(t)) for (let n = 1; n <= KEPT_DAYS; n++) {
    const past = addDays(new Date(), -n);
    if (doneDay(t, past)) continue;
    for (const x of setOn(t, ymd(past))) if (!themeDay(t, x, d) && !l.has(x)) l.set(x, { texte: x });
  }
  return [...l.values()];
}
/** Choisit les thèmes d'un jour ; aucun = le jour redevient comme les autres. Une idée ne se fait
    qu'une fois : reprise ici, elle quitte l'autre jour où elle était prévue. */
export function setThemes(t, d, texts) {
  const now = ymd(new Date()), day = ymd(d), old = ymd(addDays(new Date(), -KEPT_DAYS));
  const all = Object.fromEntries(Object.keys(t.meta?.themes ?? {}).filter((k) => k >= old).map((k) => [k, setOn(t, k)]));
  const l = [...new Set(texts.filter((x) => cleanIdea(x)).map((x) =>
    ideas(t).some((i) => i.texte === x) ? x : sameIdea(t, x)?.texte ?? cleanIdea(x)))];
  if (themesAreIdeas(t)) for (const x of l) {
    appendIdea(t, x);
    for (const k of Object.keys(all)) if (k !== day && k >= now) all[k] = all[k].filter((y) => y !== x);
  }
  all[day] = l;
  const { themes, ...meta } = t.meta ?? {};
  const kept = Object.keys(all).filter((k) => all[k].length).sort();
  t.meta = kept.length ? { ...meta, themes: Object.fromEntries(kept.map((k) => [k, all[k]])) } : meta;
  if (l.length && t.meta.sauf?.includes(day)) t.meta.sauf = t.meta.sauf.filter((x) => x !== day);
}
