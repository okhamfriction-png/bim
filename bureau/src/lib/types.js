// Les types de tâche de l'ordre du jour : mêmes icônes, mêmes couleurs que sur le téléphone.
// Les types de points (KINDS) vivent à part : ils servent au score de la semaine.
import { kindOf, catOf } from './store.svelte.js';

// `unit` : ce qu'une tâche de ce type compte d'office (la drague de rue se note en approches).
export const TYPES = {
  appel: { name: 'Appel', short: 'Appel', icon: '📞', color: '#ef4444' },
  video: { name: 'Vidéo', short: 'Vidéo', icon: '🎬', color: '#8b5cf6' },
  micro: { name: 'Micro-trottoir', short: 'Micro', icon: '🎤', color: '#0ea5e9' },
  maxime: { name: 'Maxime de rue', short: 'Maxime', icon: '🪧', color: '#f59e0b' },
  theatre: { name: 'Théâtre', short: 'Théâtre', icon: '🎭', color: '#d946ef' },
  drague: { name: 'Drague de rue', short: 'Drague', icon: '💘', color: '#ec4899', unit: 'approches' },
  menage: { name: 'Tâche ménagère', short: 'Ménage', icon: '🧹', color: '#84cc16' },
  admin: { name: 'Administratif', short: 'Admin', icon: '📄', color: '#64748b' },
  rappel: { name: 'Rappel', short: 'Rappel', icon: '🔔', color: '#10b981' },
};

export const TYPE_ORDER = ['appel', 'video', 'micro', 'maxime', 'theatre', 'drague', 'menage', 'admin', 'rappel'];

/** Les genres des rappels et des événements de l'agenda : de quoi il s'agit, d'un coup d'œil.
 *  « perso » est celui d'un rappel qui n'en porte pas ; un événement sans genre n'en a pas.
 *  Mêmes clés, mêmes couleurs que sur le téléphone (lib/types.dart). */
export const GENRES = {
  appel: { name: 'Appel', short: 'Appel', icon: '📞', color: '#f97316' },
  spectacle: { name: 'Spectacle', short: 'Spectacle', icon: '🎭', color: '#a855f7' },
  repet: { name: 'Répétition', short: 'Répét', icon: '👥', color: '#eab308' },
  travail: { name: 'Travail', short: 'Travail', icon: '💼', color: '#3b82f6' },
  medical: { name: 'Médical', short: 'Médical', icon: '🩺', color: '#ef4444' },
  enfant: { name: 'Enfant', short: 'Enfant', icon: '🧒', color: '#ec4899' },
  admin: { name: 'Administratif', short: 'Admin', icon: '📄', color: '#64748b' },
  perso: { name: 'Perso', short: 'Perso', icon: '🔔', color: '#10b981' },
};
export const GENRE_ORDER = ['appel', 'spectacle', 'repet', 'travail', 'medical', 'enfant', 'admin', 'perso'];
/** Les genres d'un événement : les mêmes, sans « perso » (un événement sans genre). */
export const EVENT_GENRE_ORDER = ['spectacle', 'repet', 'appel', 'travail', 'medical', 'enfant', 'admin'];
/** Le genre d'un rappel, avec son nom, son icône et sa couleur. */
export const genreOf = (e) => GENRES[e?.genre] ?? GENRES.perso;

/** Les mots qui disent le genre d'un événement venu d'ailleurs, sans émoji. */
const GUESS = {
  spectacle: /(?<![a-zà-ÿ])(spectacle|repr[ée]sentation)/i,
  repet: /(?<![a-zà-ÿ])r[ée]p[ée]t/i,
  appel: /^(appel|appeler|rappeler|call)(?![a-zà-ÿ])/i,
  travail: /(?<![a-zà-ÿ])(entretien|r[ée]union|meeting)/i,
  medical: /(?<![a-zà-ÿ])(m[ée]decin|docteur|dentiste|kin[ée]|ost[ée]o|ophtalmo|h[ôo]pital|prise de sang|vaccin)/i,
};
/** Le genre d'un événement Google : l'émoji en tête de son nom (« 🎭 Spectacle Destiny », posé
 *  par Bim, il part dans Google), sinon deviné de quelques mots. { genre, name, mark }. */
export function eventGenre(title) {
  const t = String(title ?? '').trim();
  for (const k of EVENT_GENRE_ORDER) {
    const em = GENRES[k].icon;
    if (t.startsWith(em)) {
      const name = t.slice(em.length).replace(/^️/, '').trim();
      return { genre: k, name: name || t, mark: true };
    }
  }
  for (const [k, re] of Object.entries(GUESS)) if (re.test(t)) return { genre: k, name: t, mark: false };
  return { genre: null, name: t, mark: false };
}
/** Ce qu'on lit d'un événement dans l'agenda : l'émoji de son genre, puis son nom. */
export function eventLabel(title) {
  const g = eventGenre(title);
  return g.genre ? `${GENRES[g.genre].icon} ${g.name}` : g.name;
}
/** Le nom à donner à un événement : l'émoji de son genre, puis son nom. */
export const withGenre = (name, genre) => (GENRES[genre] ? `${GENRES[genre].icon} ${name}` : name);
/** Un lieu qui est un numéro de téléphone (l'événement d'un appel) plutôt qu'une adresse. */
export const isPhone = (s) => /^\+?[0-9][0-9 .()-]{7,}$/.test(String(s ?? '').trim());
export const telUrl = (t) => `tel:${String(t).replace(/[^0-9+]/g, '')}`;
export const mapsUrl = (place) => `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(place)}`;
export const routeUrl = (place) => `https://www.google.com/maps/dir/?api=1&destination=${encodeURIComponent(place)}`;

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
  if (cat === 'Destiny') return 'theatre'; // Destiny, c'est le théâtre
  return cat === 'Contenu' ? 'video' : 'admin';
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
