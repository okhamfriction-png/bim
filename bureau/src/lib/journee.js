// La journée d'un jour donné, et ce qui la change : mettre une ligne à une heure, décaler le reste, cocher
// l'agenda. Le calcul est dans heures.js. Comme lib/store.dart (« La journée, heure par heure »).
import {
  app, ymd, addDays, dateOf, repeats, isDone, skippedOn, todayTasks, plannedOn, stays, remindersNow, remindersOn, dayItems,
  touch, addLine, remove, moveBlock, changeEvent, putOn,
} from './store.svelte.js';
import { googleOn } from './google.svelte.js';
import { composerJour, decaler, compteCommeTravail, heuresDe } from './heures.js';

/** Tout ce que porte un jour : ses tâches à leur heure, et ce que l'agenda y ajoute. `garder` : l'id d'une tâche qui
 *  reste montrée même retirée du jour, ses réglages sont ouverts. */
export function journee(d, garder = null) {
  const jour = ymd(d), auj = jour === ymd(new Date(app.now));
  const faites = [], retirees = [], cochees = new Set();
  for (const t of app.doc.tasks) {
    if (t.deleted) continue;
    const faite = repeats(t) ? isDone(t, d) : t.status === 'done' && t.doneAt && ymd(new Date(t.doneAt)) === jour;
    if (t.meta?.agenda != null) faite && cochees.add(t.meta.agenda);
    else if (faite) faites.push(t);
    else if (repeats(t) && skippedOn(t, d)) retirees.push(t);
  }
  return composerJour(d, {
    agenda: dayItems(d),
    restent: auj ? todayTasks(d, garder).filter((t) => !stays(t) && !t.meta?.apercuIdees) : plannedOn(d),
    faites, retirees, cochees, google: googleOn(d), rappels: auj ? remindersNow() : remindersOn(d),
  });
}

/** Donne son heure à une tâche, ce jour-là seulement ou `toujours` (son habitude, si elle revient). Rend de quoi
 *  revenir en arrière. */
export function poserHeure(t, d, heure, toujours = false) {
  const { heure: avantH, heures: avantL } = t.meta ?? {};
  const vieux = ymd(addDays(new Date(app.now), -7));
  const garde = Object.fromEntries(Object.entries(heuresDe(t)).filter(([k]) => k >= vieux && k !== ymd(d)));
  const { heures, ...meta } = t.meta ?? {};
  if (toujours && repeats(t)) meta.heure = heure;
  else garde[ymd(d)] = heure;
  t.meta = Object.keys(garde).length ? { ...meta, heures: garde } : meta;
  touch(t);
  return () => {
    const { heure: _, heures: __, ...reste } = t.meta ?? {};
    t.meta = { ...reste, ...(avantH == null ? {} : { heure: avantH }), ...(avantL == null ? {} : { heures: avantL }) };
    touch(t);
  };
}
/** Pose une tâche simple un jour, à une heure ; rend de quoi revenir en arrière. */
export function poserLe(t, d, heure) {
  const avant = [t.pickedOn, t.meta?.heures];
  putOn(t, d);
  if (heure != null) poserHeure(t, d, heure);
  return () => {
    putOn(t, avant[0] ? dateOf(avant[0]) : null);
    if (avant[1]) { t.meta = { ...t.meta, heures: avant[1] }; touch(t); }
  };
}
/** Combien de temps elle prend, et si elle compte dans les huit heures de travail. */
export function reglerDuree(t, duree, travail) {
  const { travail: _, ...meta } = t.meta ?? {};
  t.meta = { ...meta, duree };
  // Ce qu'elle serait d'elle-même ne s'écrit pas.
  if (compteCommeTravail(t) !== travail) t.meta = { ...t.meta, travail };
  touch(t);
}
/** La même chose pour une date de l'agenda. */
export const reglerDate = (e, duree, travail) => changeEvent(e.id, { duree, travail });

/** Une ligne de la journée change d'heure, ce jour-là. Un événement Google et un repère ne se déplacent pas d'ici.
 *  Une tâche qui revient et n'avait pas d'heure la garde pour les fois suivantes. Rend de quoi revenir en arrière. */
export function placer(l, d, heure) {
  if (l.debut === heure) return null;
  if (l.sorte === 'tache') return poserHeure(l.tache, d, heure, repeats(l.tache) && l.debut == null);
  if (l.sorte === 'bloc') {
    const { id, orig, start, end } = l.bloc, jour = ymd(d);
    moveBlock(id, orig, jour, heure, end - start);
    return () => moveBlock(id, orig, jour, start, end - start);
  }
  if (l.sorte === 'date') {
    const { id, start, start0 } = l.fiche;
    // Son heure de départ reste connue : c'est elle qui dit combien de temps elle durait.
    changeEvent(id, { start: heure, start0: start0 ?? start });
    return () => changeEvent(id, { start, start0 });
  }
  if (l.sorte === 'rappel') {
    const { id, start } = l.fiche;
    changeEvent(id, { start: heure });
    return () => changeEvent(id, { start });
  }
  return null;
}

/** La journée commence plus tard (ou plus tôt) : tout ce qui reste glisse. Rend de quoi revenir. */
export function decalerA(d, debut) {
  const l = journee(d), heures = decaler(l, debut);
  const retours = l.filter((x) => heures.has(x.cle)).map((x) => placer(x, d, heures.get(x.cle)));
  return () => retours.forEach((r) => r?.());
}

const MAISON = { theatre: 'Destiny', repet: 'Destiny', promo: 'Destiny', mission: 'Mission', code: 'Mission', appel: 'Mission', bilan: 'Mission', admin: 'Mission' };
/** Coche une ligne d'agenda (un bloc, une date, un événement) : elle devient une tâche faite, dans l'historique
 *  comme les autres. Le repos n'y rapporte rien. Rend de quoi revenir. */
export function cocherLigne(l) {
  const id = `agenda-${l.cle}`;
  let t = app.doc.tasks.find((x) => x.id === id);
  t ??= addLine({ id, title: l.detail ? `${l.nom} · ${l.detail}` : l.nom, domain: l.travail ? MAISON[l.sujet] ?? 'Contenu' : 'Personnel',
    source: 'Agenda', meta: { agenda: l.cle, icone: l.sujet, ...(l.travail ? {} : { points: 0 }) } });
  t.deleted = false;
  t.status = 'done';
  t.doneAt = Date.now();
  touch(t);
  return () => remove(t);
}
