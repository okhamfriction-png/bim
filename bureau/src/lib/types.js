// Les types de tâche de l'ordre du jour : mêmes icônes, mêmes couleurs que sur le téléphone.
// Les types de points (KINDS) vivent à part : ils servent au score de la semaine.
import { kindOf, catOf } from './store.svelte.js';

// `unit` : ce qu'une tâche de ce type compte d'office (la drague de rue se note en approches).
export const TYPES = {
  appel: { name: 'Appel', short: 'Appel', icon: '📞', color: '#ef4444' },
  video: { name: 'Vidéo', short: 'Vidéo', icon: '🎬', color: '#8b5cf6' },
  micro: { name: 'Micro-trottoir', short: 'Micro', icon: '🎤', color: '#0ea5e9' },
  maxime: { name: 'Maxime de rue', short: 'Maxime', icon: '🪧', color: '#f59e0b' },
  drague: { name: 'Drague de rue', short: 'Drague', icon: '💘', color: '#ec4899', unit: 'approches' },
  menage: { name: 'Tâche ménagère', short: 'Ménage', icon: '🧹', color: '#84cc16' },
  admin: { name: 'Administratif', short: 'Admin', icon: '📄', color: '#64748b' },
  rappel: { name: 'Rappel', short: 'Rappel', icon: '🔔', color: '#10b981' },
};

export const TYPE_ORDER = ['appel', 'video', 'micro', 'maxime', 'drague', 'menage', 'admin', 'rappel'];

/** Les genres de rappel : de quoi il s'agit, d'un coup d'œil. « perso » est celui d'un rappel
 *  qui n'en porte pas. Mêmes clés et mêmes couleurs que sur le téléphone (lib/types.dart). */
export const GENRES = {
  enfant: { name: 'Enfant', short: 'Enfant', icon: '🧒', color: '#ec4899' },
  admin: { name: 'Administratif', short: 'Admin', icon: '📄', color: '#64748b' },
  medical: { name: 'Médical', short: 'Médical', icon: '🩺', color: '#ef4444' },
  travail: { name: 'Travail', short: 'Travail', icon: '💼', color: '#3b82f6' },
  perso: { name: 'Perso', short: 'Perso', icon: '🔔', color: '#10b981' },
};
export const GENRE_ORDER = ['enfant', 'admin', 'medical', 'travail', 'perso'];
/** Le genre d'un rappel, avec son nom, son icône et sa couleur. */
export const genreOf = (e) => GENRES[e?.genre] ?? GENRES.perso;

/** Le type d'une tâche : celui qu'elle porte, sinon deviné. Rien ne reste sans couleur. */
export function typeOf(t) {
  const k = t.meta?.type;
  if (TYPES[k]) return k;
  if (t.call) return 'appel';
  const kind = kindOf(t);
  if (kind === 'rue') return 'maxime';
  if (kind === 'paris' || kind === 'montee' || kind === 'short') return 'video';
  if (kind === 'recap' || kind === 'rangement') return 'admin';
  if (kind === 'echauffement') return 'micro';
  const cat = catOf(t);
  return cat === 'Contenu' || cat === 'Destiny' ? 'video' : 'admin';
}

export const typeName = (k) => TYPES[k]?.name ?? 'Administratif';
export const typeIcon = (k) => TYPES[k]?.icon ?? '📄';
export const typeColor = (k) => TYPES[k]?.color ?? '#64748b';

/** Les champs simples d'une tâche, par type : [clé dans meta, libellé]. Vidéo, micro-trottoir
 * et maxime n'en ont plus : leurs textes passent par textsFrom (store), en cartes. */
export const TYPE_FIELDS = {
  appel: [['qui', 'Qui'], ['pourquoi', 'Pourquoi']],
};

export const filledFields = (t) =>
  (TYPE_FIELDS[typeOf(t)] ?? []).filter(([k]) => String(t.meta?.[k] ?? '').trim());
