// La trame d'une face cam : toujours une thèse et une antithèse, puis ce que Marouane en pense. C'est lui qui l'écrit ;
// Bim donne les cases et dit ce qui manque. Elle est gardée sur l'idée : `trame` : {case: texte}, un point par ligne
// pour les listes à puces. Mêmes cases au téléphone (lib/trame.dart).
import { app, touch, ymd, dateOf } from './store.svelte.js';
import { ideas, ideaLine } from './idees.js';
import { genreIdee } from './genres.js';
import { themeDay } from './themes.js';

/** [clé, nom, aide, icône, couleur, { puces, siBesoin }] */
export const CASES = [
  ['besoin', 'Besoin primaire', 'Ce qui compte vraiment dans ce sujet', 'favorite', '#ec4899', {}],
  ['question', 'Question', 'La question que tu poses', 'help', '#3b82f6', {}],
  ['hook', 'Hook', 'Ta première phrase', 'bolt', '#f59e0b', {}],
  ['four', 'Le chat dans le four', 'Le mystère que tu laisses ouvert', 'pets', '#f97316', {}],
  ['these', 'Thèse', 'Un argument pour', 'thumb_up', '#22c55e', { puces: true }],
  ['antithese', 'Antithèse', 'Un argument contre', 'thumb_down', '#ef4444', { puces: true }],
  ['conclusion', 'Ma conclusion', 'Ce que tu en penses', 'flag', '#8b5cf6', {}],
  ['perso', 'Perso, si besoin', 'Ce que tu as vécu', 'person', '#64748b', { puces: true, siBesoin: true }],
];
const propre = (x) => String(x ?? '').split('\n').map((l) => l.trim()).filter(Boolean).join('\n');
/** Cette idée se dit-elle face caméra ? */
export const aTrame = (i, t) => genreIdee(i, t) === 'face';
export const trameDe = (i) => Object.fromEntries(CASES.map(([k]) => [k, propre(i.trame?.[k])]).filter(([, x]) => x));
/** Ce qu'il reste à écrire, dans l'ordre. */
export function resteTrame(i) {
  const ecrit = trameDe(i);
  return CASES.filter(([k, , , , , { siBesoin }]) => !siBesoin && !ecrit[k]);
}
/** « Trame 3/7 », « Trame prête » ; rien tant qu'elle n'est pas commencée. */
export function trameDite(i) {
  if (!Object.keys(trameDe(i)).length) return '';
  const total = CASES.filter((c) => !c[5].siBesoin).length, reste = resteTrame(i).length;
  return reste ? `Trame ${total - reste}/${total}` : 'Trame prête';
}
/** Écrit la trame d'une idée. Une case vidée s'en va. */
export function poserTrame(t, texte, trame) {
  const ici = app.doc.tasks.find((x) => x.id === t.id) ?? t, ecrit = trameDe({ trame });
  ici.meta = { ...ici.meta, idees: ideas(ici).map((i) => {
    if (i.texte !== texte) return i;
    const { trame: _, ...reste } = i;
    return Object.keys(ecrit).length ? { ...reste, trame: ecrit } : reste;
  }) };
  touch(ici);
}
const court = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
/** Où en est une idée : faite tel jour, prévue tel jour, sa trame. Vide le plus souvent. */
export function etatIdee(i, t, { avecJour = true } = {}) {
  if (i.etat === 'faite') return i.realiseeLe ? `Faite le ${court.format(dateOf(i.realiseeLe))}` : '';
  const jour = avecJour ? themeDay(t, i.texte) : null;
  return [jour && (ymd(jour) === ymd(new Date()) ? 'Prévue aujourd’hui' : `Prévue ${court.format(jour)}`),
    aTrame(i, t) && trameDite(i)].filter(Boolean).join(' · ');
}
/** La ligne grise sous le sujet d'une idée : où elle en est, sinon la suite de son texte. */
export const sousIdee = (i, t, o) => etatIdee(i, t, o) || ideaLine(i);
