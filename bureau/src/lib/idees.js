// Les idées suivent leur tâche. Les garder hors de subs évite de plafonner
// le compteur vidéo et de les effacer au changement de journée.
import { videoOf, nextStep } from './video.js';
export const formats = {
  story: 'Story', micro: 'Micro-trottoir', jeu: 'Impro et défis',
  face: 'Face caméra', youtube: 'YouTube', montage: 'Montage'
};
export const ideas = t => t.meta?.idees ?? [];
export function appendIdea(t, text, genre = null) {
  const texte = text.trim().replace(/\s+/g,' ');
  if (!texte || ideas(t).some(i => i.texte === texte || i.texte === text)) return false;
  t.meta = {...t.meta, idees: [...ideas(t), {texte, etat:'reserve', ...(genre ? {genre} : {})}]};
  return true;
}
/** Une idée comme on la garde : sur une ligne, une majuscule au début. */
export function cleanIdea(text) {
  const x = (text ?? '').trim().replace(/\s+/g,' ');
  return x && x[0].toUpperCase() + x.slice(1);
}
/** L'idée de la liste qui dit déjà ça, aux majuscules près. */
export function sameIdea(t, text) {
  const x = cleanIdea(text).toLowerCase();
  return ideas(t).find(i => i.texte.toLowerCase() === x);
}
/** Ce que dit le champ « Idée nouvelle » : elle, ou celle de la liste qui dit déjà la même chose.
    Rien s'il est vide, ou si l'idée est déjà faite. */
export function writtenIdea(t, text) {
  const known = sameIdea(t, text);
  return known ? (known.etat === 'faite' ? null : known.texte) : cleanIdea(text) || null;
}
// Les anciens choix restent un indice de priorité, jamais une validation automatique.
export const priorityOf = i => Number.isInteger(i.priorite) && i.priorite>=0 && i.priorite<=4
  ? i.priorite : i.etat==='prevue' ? 0 : 2;
export const inTrash = i => !!(i.realiseeLe || i.corbeilleLe);
export function trashIdea(t,i) {
  if(i.video)return;
  const n = new Date();
  const day = [n.getFullYear(),n.getMonth()+1,n.getDate()].map(x=>String(x).padStart(2,'0')).join('-');
  putBackIdea(t,{...i,avantArchive:i.etat==='faite'?i.avantArchive:i.etat,etat:'faite',corbeilleLe:day});
}
export function score(i) {
  const priority=priorityOf(i);
  const effort = i.effort ?? (/100 |plusieurs sorties|montage|vérifier/i.test(i.texte) ? 3 :
    /personnages|complice|switch|rejoue/i.test(i.texte) ? 2 : 1);
  return priority * 10000 + Math.max(0, Math.min(9999, i.ordreIdee ?? 100 + effort));
}
export function suggestions(t) {
  return ideas(t).filter(i => i.etat !== 'faite').sort((a,b) => score(a)-score(b));
}
export const faceCam = t => t?.meta?.formatIdees === 'face' && !!t.meta.compte;
/** Ce qu'elle compte, ce sont des gens (approches, conversations…) : ses idées ne disent pas combien. */
export const countsPeople = t =>
  /approche|conversation|participant|personne|échange|abordage|rencontre|contact|prospect|gens/i.test(t?.meta?.compte ?? '');
/** Cocher ses idées suffit à la compter : dix stories faites, dix fois ses points. */
export const ideasCount = t => !(t.subs ?? []).length && !countsPeople(t);
/** Toutes celles qu'on vient de faire, ou aucune si l'une d'elles n'est plus à faire. */
export function archiveDone(t, texts, day) {
  const choices = new Set(texts);
  const available = new Set(suggestions(t).map(i=>i.texte));
  if (!choices.size || choices.size !== texts.length || texts.some(x=>!available.has(x))) return false;
  for (const x of choices) archiveIdea(t,x,day);
  return true;
}
/** Tournée ce `day`-là. Sans jour, seulement mise de côté : elle ne compte pas comme faite, et décocher la tâche ne
    la fait pas revenir. */
export function archiveIdea(t, text, day = null) {
  if (!text || !suggestions(t).some(i=>i.texte===text)) return false;
  const n = new Date(), today = [n.getFullYear(), n.getMonth()+1, n.getDate()].map(x=>String(x).padStart(2,'0')).join('-');
  t.meta = {...t.meta, idees:ideas(t).map(i => i.texte === text
    ? {...i, etat:'faite', avantArchive:i.etat, ...(day ? {realiseeLe:day} : {rangeeLe:today})} : i)};
  return true;
}
/** Remet une idée telle qu'elle était : c'est « Annuler ». */
export function putBackIdea(t, before) {
  t.meta = {...t.meta, idees:ideas(t).map(i => i.texte === before.texte ? before : i)};
}
export function restoreIdea(t, text) {
  t.meta = {...t.meta, idees:ideas(t).map(i=>{
    if (i.texte!==text || i.etat!=='faite') return i;
    const {realiseeLe, corbeilleLe, rangeeLe, avantArchive, ...rest} = i;
    return {...rest, etat:avantArchive ?? 'reserve'};
  })};
}
// Rouvrir la tâche restaure le choix du jour. Une correction de compteur ne change rien.
export function advance(t, day, before, done) {
  if (before && !done) {
    for (const item of ideas(t).filter(i => i.realiseeLe === day)) restoreIdea(t,item.texte);
  }
}
// Les clients 2.14 lisent les propositions dans la note de la tâche.
export function instructions(t) {
  const legacy = new Set(ideas(t).map(i => '💡 '+i.texte));
  const note = t.note ?? '';
  return (faceCam(t) ? note.replace('Saisis le nombre de prises tournées. Une seule idée avance, même avec plusieurs prises.', 'Coche les vidéos réalisées. Une vidéo = un point.') : note).split('\n')
    // « Maison · Étendre le linge » sous « Étendre le linge » : le titre le dit déjà.
    .filter(l => !legacy.has(l) && l.split(' · ').at(-1).trim() !== t.title).join('\n').trim();
}

export function ideaTitle(i) {
  if (i.resume) return i.resume;
  const line = i.texte.split(/(?<=[.!?])\s| — |\n/)[0];
  return line.length > 58 ? line.slice(0,55).replace(/\s+\S*$/,'')+'…' : line;
}
/** La ligne sous le sujet : le début de ce que l'idée dit de plus ; vide si elle tient dans son sujet. */
export function ideaLine(i) {
  const text = i.texte.trim(), title = ideaTitle(i).replace(/…$/, '');
  const rest = text.startsWith(title) ? text.slice(title.length).replace(/^[\s—.:-]+/, '') : text;
  return rest.replace(/\s+/g, ' ').trim();
}
/** Ce qui se relit dans les archives : pas une idée devenue vidéo, elle vit dans sa tâche. */
export const archivedIdeas = t => ideas(t).filter(i => i.etat === 'faite' && !i.video);
/** Ce qu'il y a à faire d'une vidéo, selon son étape dans Publier. */
const GESTES = { Écriture: 'écrire', Tournage: 'filmer', 'Plans Higgsfield': 'plans Higgsfield', Montage: 'monter' };
/** Le titre d'une tâche ce jour-là. « YouTube · monter » le samedi, sauf si une vidéo YouTube est en
    cours dans Publier : c'est alors son étape à elle, on ne monte pas ce qui n'est pas écrit. */
export function dailyTitle(t, day, tasks = []) {
  if (!t.meta?.titresJour) return t.title;
  if (t.meta.formatIdees === 'youtube') {
    const [v] = tasks.filter(v => !v.deleted && v.status === 'todo' && videoOf(v)?.format === 'youtube' && nextStep(v))
      .sort((a,b) => (a.priority??2)-(b.priority??2) || a.rank-b.rank);
    const geste = v && GESTES[nextStep(v).title];
    if (geste) return 'YouTube · '+geste;
  }
  return t.meta.titresJour[day.getDay() || 7] || t.title;
}
