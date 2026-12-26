// Les vidéos de Publier (`bim video`) : leurs étapes sont leurs sous-tâches, et c'est lui qui les
// coche. Même règle que sur le téléphone (lib/models.dart, lib/video.dart).
export const PUBLIER = 'http://127.0.0.1:8787/'; // son écran, sur le Mac
/** Ce que Publier a dit de cette vidéo : { id, format, etat, sousTexte, maj } ; null pour toute autre tâche. */
export const videoOf = (t) => t?.meta?.video ?? null;
export const fromPublier = (t) => !!videoOf(t);
export const nextStep = (t) => (t.subs ?? []).find((s) => !s.done) ?? null;

/** Deux copies réunies : ce que Publier a écrit en dernier reste, même si `t`, touchée après ici
 *  (sa priorité, son jour), l'emporte pour tout le reste. */
export function keepVideo(t, other) {
  if ((videoOf(other)?.maj ?? 0) <= (videoOf(t)?.maj ?? 0)) return t;
  const { title, note, subs, status, doneAt, meta } = other;
  const out = { ...t, title, note, subs, status, doneAt, meta: { ...t.meta, video: meta.video } };
  if (t.archived || other.archived) out.archived = !!other.archived;
  return out;
}
