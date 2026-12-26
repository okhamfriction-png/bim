// La boîte de dépôt des Notes (depot.json) : ce qu'une session pose avec `bim note`. Une session n'a pas le
// code du coffre ; c'est Bim qui range ces notes dedans, chiffrées, dès qu'il est ouvert. Même règle que
// lib/notes.dart. L'identifiant vient du dépôt : deux appareils qui rangent en même temps ne font qu'une note.

/** Les notes posées qui ne sont pas encore dans le coffre (une note supprimée ne revient pas). */
export const aRanger = (depot, notes) => {
  const la = new Set(notes.map((n) => n.id));
  return (depot?.notes ?? []).filter((n) => n?.id && n.titre && !la.has(n.id));
};
/** La note du coffre, telle qu'elle sera chiffrée. */
export const deposee = (n) => ({
  id: n.id, updatedAt: n.le ?? 0, title: n.titre, cat: n.dossier || 'Mémos', body: n.texte ?? '', secret: '', pinned: false, items: [],
});
/** Ce qui reste dans la boîte une fois le coffre enregistré : ce qui n'y est pas encore. */
export const reste = (depot, notes) => ({ ...depot, v: 1, notes: aRanger(depot, notes) });
