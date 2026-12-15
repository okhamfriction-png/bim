// Les six types de tâche de l'écran Tout : mêmes icônes, mêmes couleurs que sur le téléphone.
// Les types de points (KINDS) vivent à part : ils servent au score de la semaine.
import { kindOf, catOf } from './store.svelte.js';

export const TYPES = {
  appel: { name: 'Appel', short: 'Appel', icon: '📞', color: '#ef4444' },
  video: { name: 'Vidéo', short: 'Vidéo', icon: '🎬', color: '#8b5cf6' },
  micro: { name: 'Micro-trottoir', short: 'Micro', icon: '🎤', color: '#0ea5e9' },
  maxime: { name: 'Maxime de rue', short: 'Maxime', icon: '🪧', color: '#f59e0b' },
  admin: { name: 'Administratif', short: 'Admin', icon: '📄', color: '#64748b' },
  rappel: { name: 'Rappel', short: 'Rappel', icon: '🔔', color: '#10b981' },
};

export const TYPE_ORDER = ['appel', 'video', 'micro', 'maxime', 'admin', 'rappel'];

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

/** Ce qu'on écrit sur une tâche, par type : [clé dans meta, libellé]. */
export const TYPE_FIELDS = {
  video: [['script', 'Script']],
  micro: [['question', 'Question posée'], ['relances', 'Relances'], ['objectif', 'Objectif']],
  maxime: [['question', 'Question posée'], ['maxime', 'Maxime'], ['camera', 'Phrase caméra']],
  admin: [],
  appel: [['qui', 'Qui'], ['pourquoi', 'Pourquoi']],
  rappel: [],
};

export const filledFields = (t) =>
  (TYPE_FIELDS[typeOf(t)] ?? []).filter(([k]) => String(t.meta?.[k] ?? '').trim());
