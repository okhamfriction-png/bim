// Une idée de vidéo a sa catégorie : un vlog, un défi, une face cam, une story… Elle s'écrit sur l'idée (`genre`,
// dans `meta.idees`) et dit aussi où l'idée se range : dans la tâche de contenu qui en parle (une story va dans
// « Story + prospects »), là où elle sera proposée le jour venu. Sans tâche à elle (un vlog, une face cam), elle va
// chez YouTube, avec son icône. Mêmes règles au téléphone (lib/genres_idees.dart).
import { app, touch, repeats, isOpen, catOf } from './store.svelte.js';
import { lookOf } from './types.js';
import { videoOf } from './video.js';
import { ideas, appendIdea, sameIdea, cleanIdea, archiveIdea, restoreIdea, putBackIdea } from './idees.js';
import { themesOn, themeDay, ideaOf } from './themes.js';

/** [nom, sujet de son icône], dans l'ordre où elles se proposent. */
export const GENRES_IDEE = {
  vlog: ['Vlog', 'vlog'], defi: ['Défi', 'defi'], face: ['Face cam', 'face'], story: ['Story', 'story'],
  micro: ['Micro', 'micro'], impro: ['Impro', 'theatre'], maxime: ['Maxime', 'maxime'], youtube: ['YouTube', 'youtube'],
};
/** Les filtres de l'écran des idées : [nom, sujet de son icône, ses catégories]. Un short en a plusieurs, qui se filtrent
 *  à leur tour. */
export const FORMATS_IDEES = {
  short: ['Short', 'short', ['face', 'defi', 'impro', 'vlog', 'maxime']], story: ['Story', 'story', ['story']],
  micro: ['Micro-trottoir', 'micro', ['micro']], youtube: ['YouTube', 'youtube', ['youtube']],
};
/** Le filtre où se trouve une catégorie. */
export const formatDe = (genre) => Object.keys(FORMATS_IDEES).find((f) => FORMATS_IDEES[f][2].includes(genre));
/** Les tâches qui portent des idées, la plus importante d'abord. */
export const carnetsIdees = () => app.doc.tasks
  .filter((t) => !t.deleted && !t.meta?.apercuIdees && (ideas(t).length || (t.meta?.formatIdees && (repeats(t) || t.status === 'todo'))))
  .sort((a, b) => a.priority - b.priority || a.rank - b.rank);
/** La catégorie dont parle une tâche ; null pour un montage, qui les prend toutes. */
export function genreDe(t) {
  const k = lookOf(t);
  return Object.keys(GENRES_IDEE).find((g) => GENRES_IDEE[g][1] === k) ?? null;
}
/** Celle d'une idée : la sienne, sinon celle de sa tâche. */
export const genreIdee = (i, t) => (GENRES_IDEE[i.genre] ? i.genre : genreDe(t));
/** L'icône à mettre devant une idée : rien quand sa tâche le dit déjà. */
export function iconeIdee(i, t) {
  const g = genreIdee(i, t);
  return !g || g === genreDe(t) ? null : GENRES_IDEE[g][1];
}
const carnet = (genre) => app.doc.tasks
  .filter((t) => isOpen(t) && !videoOf(t) && catOf(t) === 'Contenu' && !t.meta?.apercuIdees &&
    (repeats(t) || ideas(t).length || t.meta?.formatIdees) && genreDe(t) === genre)
  .sort((a, b) => a.priority - b.priority || a.rank - b.rank)[0];
/** La tâche où se range une idée de cette catégorie, écrite dans `de`. */
export function carnetPour(genre, de) {
  const sien = genreDe(de);
  if (!sien || sien === genre) return de;
  return carnet(genre) ?? (sien === 'youtube' ? de : carnet('youtube') ?? de);
}
/** Note une idée nouvelle là où elle va ; null si elle est vide ou s'y trouve déjà. */
export function noterIdee(texte, genre, de) {
  const t = carnetPour(genre, de);
  if (sameIdea(t, texte) || !appendIdea(t, cleanIdea(texte), genre)) return null;
  touch(t);
  return t;
}
/** Change la catégorie d'une idée et rend la tâche où elle se trouve ensuite. Prévue un jour, elle reste dans la
 *  sienne : ce jour-là compte sur elle. */
export function changerGenre(texte, genre, de) {
  const t = carnetPour(genre, de), idee = { ...ideaOf(de, texte), genre };
  const reste = t.id === de.id || themesOn(de, new Date()).includes(texte) || !!themeDay(de, texte) || !!sameIdea(t, texte);
  de.meta = { ...de.meta, idees: ideas(de).flatMap((i) => (i.texte !== texte ? [i] : reste ? [idee] : [])) };
  touch(de);
  if (reste) return de;
  t.meta = { ...t.meta, idees: [...ideas(t), idee] };
  touch(t);
  return t;
}

/** Met une idée de côté, ou la ressort des archives ; rend de quoi revenir. */
export function rangerIdee(t, i) {
  const before = { ...ideaOf(t, i.texte) };
  if (before.etat === 'faite') restoreIdea(t, before.texte); else archiveIdea(t, before.texte);
  touch(t);
  return () => {
    const here = app.doc.tasks.find((x) => x.id === t.id) ?? t;
    putBackIdea(here, before);
    touch(here);
  };
}
