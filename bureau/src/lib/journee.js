// La journée d'un jour donné, et ce qui la change : mettre une ligne à une heure, décaler le reste, cocher
// l'agenda. Le calcul est dans heures.js. Comme lib/store.dart (« La journée, heure par heure »).
import {
  app, ymd, addDays, dateOf, repeats, isDone, skippedOn, todayTasks, plannedOn, stays, remindersNow, remindersOn, dayItems,
  dueOn, touch, addLine, remove, putBack, canSkip, dropDay, deadlineOf, pressing, removeReminder, saveReminder, nextPass, moveBlock, moveOf,
  changeEvent, putOn, skipDay, unskipDay,
} from './store.svelte.js';
import { googleOn, edits } from './google.svelte.js';
import {
  aPlacer, cascade, composerJour, croisent, deborder, decaler, compteCommeTravail, dureeDe, heureAilleurs, heureProposee, heuresDe, nomEtDetail, placee, poser,
} from './heures.js';
import { sansAccents } from './types.js';
import { seRefait, setThemes, themesSet } from './themes.js';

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
/** Ce que la tâche porte maintenant, à remettre tel quel. */
function retourMeta(t) {
  const avant = JSON.stringify(t.meta ?? {});
  return () => {
    t.meta = JSON.parse(avant);
    touch(t);
  };
}
/** Combien de temps elle prend, et si elle compte dans les huit heures de travail. Rend de quoi revenir en arrière. */
export function reglerDuree(t, duree, travail, d) {
  const retour = retourMeta(t);
  const { travail: _, ...meta } = t.meta ?? {};
  t.meta = meta.durees?.[ymd(d)] != null
    ? { ...meta, durees: { ...meta.durees, [ymd(d)]: duree } }
    : { ...meta, duree };
  // Ce qu'elle serait d'elle-même ne s'écrit pas.
  if (compteCommeTravail(t) !== travail) t.meta = { ...t.meta, travail };
  touch(t);
  return retour;
}
/** La même chose pour une date de l'agenda. */
export function reglerDate(e, duree, travail) {
  const { id, duree: d0, travail: t0 } = e;
  changeEvent(id, { duree, travail });
  return () => changeEvent(id, { duree: d0, travail: t0 });
}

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

/** Met une ligne à une heure ; ce qui s'y trouvait passe après (`poser`, heures.js). `toujours` : son habitude, si elle
 *  revient ; d'office quand elle n'avait pas encore d'heure. L'habitude garde l'heure choisie, ce jour-là prend celle où
 *  il y a de la place. Rend { heure, suite: [[nom, heure]…], undo }, ou null si rien n'a bougé. */
export function mettre(x, d, heure, toujours = null) {
  const t = x.tache, habitude = !!t && repeats(t) && (toujours ?? x.debut == null);
  const retours = [!t ? placer(x, d, heure) : habitude || heure !== x.debut ? poserHeure(t, d, heure, habitude) : null];
  // Relue une fois à sa place : une tâche qui entre dans le jour y prend la ligne d'agenda qui la nomme.
  const l = journee(d), ici = l.find((y) => y.cle === x.cle);
  let suite = [];
  if (ici && placee(ici)) {
    const p = poser(l, ici, heure), poussees = l.filter((y) => p.suite.has(y.cle));
    heure = p.heure;
    suite = poussees.map((y) => [y.nom, p.suite.get(y.cle)]);
    if (heure !== ici.debut) retours.push(t ? poserHeure(t, d, heure) : placer(ici, d, heure));
    retours.push(...poussees.map((y) => placer(y, d, p.suite.get(y.cle))));
  }
  if (!retours.some(Boolean)) return null;
  return { heure, suite, undo: () => retours.reverse().forEach((r) => r?.()) };
}
/** Pose une tâche simple un jour, à une heure, en poussant ce qui s'y trouve. Même retour que `mettre`. */
export function mettreLe(t, d, heure) {
  const retour = poserLe(t, d, heure), m = mettre(aPlacer(t, d), d, heure);
  return { heure, suite: [], ...m, undo: () => { m?.undo(); retour(); } };
}
/** Met une tâche qui se refait un jour précis, avec son heure et son thème, même hors de ses jours. `quitte` : le jour d'où
 *  elle part, si elle change de jour ; elle y reviendra la fois d'après. `seule` : elle prend une place qui vient de se
 *  libérer, rien d'autre ne bouge. Une face cam déjà faite un autre jour se rouvre. Même retour que `mettre`. */
export function prevoirA(t, d, heure, themes = [], quitte = null, seule = false) {
  const retour = retourMeta(t), jour = ymd(d), etat = { pickedOn: t.pickedOn, status: t.status, doneAt: t.doneAt, archived: t.archived };
  const sauf = new Set(t.meta?.sauf ?? []);
  if (quitte) {
    const la = ymd(quitte);
    setThemes(t, quitte, []);
    if (repeats(t)) sauf.add(la);
    const { heures: { [la]: _, ...heures } = {}, durees: { [la]: long, ...durees } = {}, ...meta } = t.meta;
    if (long != null) durees[jour] = long;
    t.meta = { ...meta, ...(Object.keys(heures).length ? { heures } : {}), ...(Object.keys(durees).length ? { durees } : {}) };
  }
  sauf.delete(jour);
  const { sauf: _, ...meta } = t.meta;
  t.meta = sauf.size ? { ...meta, sauf: [...sauf].sort() } : meta;
  setThemes(t, d, themes);
  if (!repeats(t)) {
    if (t.status === 'done') Object.assign(t, { status: 'todo', doneAt: null, archived: false });
    t.pickedOn = jour;
  } else if (!dueOn(t, d)) {
    const vieux = ymd(addDays(new Date(app.now), -60));
    t.meta = { ...t.meta, aussi: [...new Set([...(t.meta.aussi ?? []).filter((k) => k >= vieux), jour])].sort() };
  }
  touch(t);
  if (seule) poserHeure(t, d, heure, false);
  const m = seule ? null : mettre(aPlacer(t, d), d, heure, false);
  return { heure, suite: [], ...m, undo: () => { m?.undo(); Object.assign(t, etat); retour(); } };
}

/** Met une activité de l'agenda (la musculation) dans un jour où elle n'est pas, ce jour-là seulement. */
export function ajouterBloc(x, d, heure, { duree = x.duree } = {}) {
  const m = deplacer(x, d, heure, { duree });
  return { ...m, undo: () => { m.undo(); skipDay(x.bloc.id, x.bloc.orig); } };
}

/** Peut-on mettre cette ligne un autre jour ? Un appel ou une échéance du jour sont dans Today d'office ; un repère
 *  ne se déplace pas ; un événement Google, seulement si on peut le modifier. */
export const seDeplace = (x) => (x.tache ? repeats(x.tache) || (!x.tache.call && !pressing(x.tache))
  : x.sorte === 'google' ? edits(x.fiche) : x.sorte !== 'repere');

/** Met une ligne d'agenda un autre jour, à une heure, cette fois-ci seulement : un bloc garde son créneau et ses autres
 *  jours, une date laisse sa place en creux, un rappel qui revient repart à son passage suivant. Une date ne se recopie
 *  jamais : la fusion ne garde que celles du dépôt. Même retour que `mettre`. */
export function deplacer(x, d, heure, { duree = x.duree, travail = x.travail } = {}) {
  const jour = ymd(d);
  let cle = x.cle, retour;
  if (x.sorte === 'bloc') {
    const { id, orig, start, end } = x.bloc;
    const la = moveOf(id, orig)?.toDate ?? orig;
    moveBlock(id, orig, jour, heure, duree);
    retour = () => moveBlock(id, orig, la, start, end - start);
  } else if (x.sorte === 'date') {
    const { id, date, start, start0, date0, duree: d0, travail: t0 } = x.fiche, chez = date0 ?? date;
    changeEvent(id, { date: jour, start: heure, start0: start0 ?? start, date0: jour === chez ? undefined : chez,
      duree: jour === date && duree === x.duree ? d0 : duree, travail: travail === x.travail ? t0 : travail });
    retour = () => changeEvent(id, { date, start, start0, date0, duree: d0, travail: t0 });
  } else {
    const { id, date, start, done, repeat, label, genre = null, tel = null } = x.fiche;
    if (repeat) {
      const seul = saveReminder(null, label, d, heure, '', { genre, tel });
      cle = `r:${seul.id}`;
      changeEvent(id, { date: nextPass(x.fiche) });
      retour = () => { removeReminder(seul); changeEvent(id, { date }); };
    } else {
      changeEvent(id, { date: jour, start: heure, done: false });
      retour = () => changeEvent(id, { date, start, done });
    }
  }
  const ici = journee(d).find((y) => y.cle === cle), m = ici && mettre(ici, d, heure);
  return { heure, suite: [], ...m, undo: () => { m?.undo(); retour(); } };
}

/** Met `y` à la place de `x`, ce jour-là seulement. Déjà placées toutes les deux, elles échangent leur heure. Sinon `x` s'en
 *  va (elle reviendra la fois d'après, ou retourne dans To do), et `y` prend son heure, et le temps qu'elle avait si elle
 *  n'en a pas à elle. Même retour que `mettre`. */
export function echanger(x, y, d) {
  const jour = ymd(d), now = new Date(app.now), jours = journee(d), avant = new Map(jours.map((l) => [l.cle, l.debut])), retours = [];
  // Seul ce qui dépasse de la place prise pousse la suite ; sans place à prendre, elle se pose comme une autre.
  const installer = (l, place) => {
    const la = journee(d), ici = la.find((z) => z.cle === l.cle);
    if (!ici || !placee(ici)) return;
    if (place == null) return void retours.push(mettre(ici, d, ici.debut)?.undo);
    const suite = deborder(la, ici, place);
    retours.push(...la.filter((z) => suite.has(z.cle)).map((z) => placer(z, d, suite.get(z.cle))));
  };
  if (croisent(jours, x, y, d, now)) {
    retours.push(placer(x, d, y.debut), placer(y, d, x.debut));
    for (const [l, place] of x.debut < y.debut ? [[y, x], [x, y]] : [[x, y], [y, x]]) installer(l, place.duree);
  } else {
    if (x.tache) retours.push(dropDay(x.tache, d));
    else if (x.sorte === 'bloc') {
      const { id, orig, start, end } = x.bloc, mis = moveOf(id, orig);
      skipDay(id, orig);
      retours.push(() => (mis?.toDate ? moveBlock(id, orig, jour, start, end - start) : unskipDay(id, orig)));
    } else retours.push(retirerDates([x.fiche]));
    const t = y.tache, la = journee(d), ici = avant.get(y.cle) != null; // déjà dans la journée, à une heure passée
    const heure = x.debut ?? (t ? heureProposee(la, journee(now), t, d, now) : heureAilleurs(la, y, d, now));
    if (!t && ici) retours.push(placer(y, d, heure));
    else if (!t) {
      const { id, orig, start, end } = y.bloc;
      moveBlock(id, orig, jour, heure, end - start);
      retours.push(() => skipDay(id, orig));
    } else {
      const retour = retourMeta(t), pose = t.pickedOn;
      retours.push(() => { t.pickedOn = pose; retour(); });
      if (!ici && dureeDe(t) == null && t.meta?.durees?.[jour] == null && x.duree > 0) t.meta = { ...t.meta, durees: { ...t.meta?.durees, [jour]: x.duree } };
      if (seRefait(t)) retours.push(prevoirA(t, d, heure, themesSet(t, d), null, placee(x)).undo);
      else poserLe(t, d, heure);
    }
    installer(y, placee(x) ? x.duree : null);
  }
  const apres = journee(d);
  return {
    heure: apres.find((l) => l.cle === y.cle)?.debut ?? x.debut ?? 0,
    suite: apres.filter((l) => l.cle !== y.cle && placee(l) && avant.has(l.cle) && avant.get(l.cle) !== l.debut).map((l) => [l.nom, l.debut]),
    undo: () => retours.reverse().forEach((r) => r?.()),
  };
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

// ---- La corbeille ----
/** Cette date et celles du même nom qui la suivent (« Réveil », jour après jour). */
export function datesPareilles(e) {
  const nom = (x) => sansAccents(nomEtDetail(x.label)[0]);
  return (app.doc.schedule?.events ?? []).filter((x) => x.tag !== true && x.rappel !== true && x.retire !== true && x.date >= e.date && nom(x) === nom(e));
}
/** Retire des dates de l'agenda. Elles y restent écrites, marquées : effacées, elles reviendraient d'un autre
 *  appareil, et ce qui avait son heure chez elles la perdrait. Rend de quoi revenir en arrière. */
export function retirerDates(l) {
  const ids = l.map((e) => e.id);
  ids.forEach((id) => changeEvent(id, { retire: true }));
  return () => ids.forEach((id) => changeEvent(id, { retire: undefined }));
}
const pas = (d) => (ymd(d) === ymd(new Date(app.now)) ? "Pas aujourd'hui" : 'Pas ce jour-là');
/** Ce qu'on peut faire partir d'une tâche, ce jour-là : [{ icon, label, rouge, dit, faire }]. `faire` rend de quoi
 *  revenir en arrière. Comme lib/corbeille.dart. */
export function departsTache(t, d) {
  const jour = ymd(d);
  const saute = jour === ymd(new Date(app.now)) ? canSkip(t) : repeats(t) || t.pickedOn === jour || deadlineOf(t) === jour;
  return [
    ...(saute ? [{ icon: 'event_busy', label: pas(d), rouge: false, dit: `${pas(d)} : ${t.title}`, faire: () => dropDay(t, d) }] : []),
    { icon: 'delete', label: repeats(t) ? 'Supprimer pour de bon' : 'Supprimer', rouge: true, dit: `Supprimée : ${t.title}`,
      faire: () => { remove(t); return () => putBack(t); } },
  ];
}
/** La même chose pour une ligne de la journée. Une date qui en a d'autres du même nom devant elle part seule ou avec
 *  elles. Un bloc et un événement Google ont leur corbeille dans leur fiche ; ce qui est fait est dans l'historique. */
export function departsLigne(x, d) {
  if (x.faite) return [];
  if (x.sorte === 'tache') return departsTache(x.tache, d);
  if (x.sorte === 'rappel') {
    const { id, date, repeat } = x.fiche;
    return [{ icon: 'delete', label: repeat ? 'Supprimer pour de bon' : 'Supprimer', rouge: true, dit: `Supprimé : ${x.nom}`,
      faire: () => { removeReminder(x.fiche); return () => changeEvent(id, { deleted: undefined, date }); } }];
  }
  if (x.sorte !== 'date') return [];
  const meme = datesPareilles(x.fiche);
  return [
    { icon: 'event_busy', label: pas(d), rouge: false, dit: `${pas(d)} : ${x.nom}`, faire: () => retirerDates([x.fiche]) },
    ...(meme.length > 1 ? [{ icon: 'delete', label: `Les ${meme.length} « ${x.nom} » à venir`, rouge: true,
      dit: `${meme.length} « ${x.nom} » retirés`, faire: () => retirerDates(meme) }] : []),
  ];
}

/** Allonge ou raccourcit une ligne ; ce qui déborde pousse la suite. null si ça ne tient pas. */
export function etirer(x, d, minutes) {
  const lignes = journee(d);
  const actuel = lignes.find(y => y.cle === x.cle);
  if (!actuel || actuel.debut !== x.debut || actuel.duree !== x.duree || x.duree === minutes) return null;
  const heures = cascade(lignes, actuel, minutes);
  if (!heures) return null;
  let retour;
  if (actuel.tache) {
    const t = actuel.tache, avant = t.meta?.durees;
    t.meta = {...t.meta, durees: {...avant, [ymd(d)]: minutes}};
    touch(t);
    retour = () => {
      const {durees, ...reste} = t.meta;
      t.meta = avant ? {...reste, durees: avant} : reste;
      touch(t);
    };
  } else if (actuel.bloc) {
    const {id, orig, start, end} = actuel.bloc;
    moveBlock(id, orig, ymd(d), start, minutes);
    retour = () => moveBlock(id, orig, ymd(d), start, end - start);
  } else {
    const {id, duree} = actuel.fiche;
    changeEvent(id, {duree: minutes});
    retour = () => changeEvent(id, {duree});
  }
  const annuler = lignes.filter(y => heures.has(y.cle)).map(y => placer(y,d,heures.get(y.cle)));
  return () => { annuler.reverse().forEach(fn => fn?.()); retour(); };
}
