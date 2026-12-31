// Les types de tâche de l'ordre du jour, et l'icône de chaque chose : mêmes règles que sur le
// téléphone (lib/types.dart). Les types de points (KINDS) vivent à part : ils servent au score.
import { kindOf, catOf } from './store.svelte.js';
import { LOOKS, RULES, PLAIN } from './icones.js';
import { videoOf } from './video.js';

// Chaque type porte la clé de son icône (LOOKS). `unit` : ce qu'une tâche de ce type compte
// d'office (la drague de rue se note en approches).
export const TYPES = {
  appel: { name: 'Appel', short: 'Appel' },
  video: { name: 'Vidéo', short: 'Vidéo' },
  micro: { name: 'Micro-trottoir', short: 'Micro' },
  maxime: { name: 'Maxime de rue', short: 'Maxime' },
  theatre: { name: 'Théâtre', short: 'Théâtre' },
  drague: { name: 'Drague de rue', short: 'Drague', unit: 'approches' },
  menage: { name: 'Tâche ménagère', short: 'Ménage' },
  admin: { name: 'Administratif', short: 'Admin' },
  rappel: { name: 'Rappel', short: 'Rappel' },
};

export const TYPE_ORDER = ['appel', 'video', 'micro', 'maxime', 'theatre', 'drague', 'menage', 'admin', 'rappel'];

/** Les genres des rappels et des événements de l'agenda : de quoi il s'agit, d'un coup d'œil.
 *  « perso » est celui d'un rappel qui n'en porte pas ; un événement sans genre n'en a pas.
 *  `look` : son icône. `emoji` : posé en tête du nom d'un événement, il porte son genre jusque
 *  dans Google (« 🎭 Spectacle Destiny »), et Bim le relit de là. */
const genre = (name, short, look, emoji) => ({ name, short, look, emoji, color: LOOKS[look].color });
export const GENRES = {
  appel: genre('Appel', 'Appel', 'appel', '📞'),
  spectacle: genre('Spectacle', 'Spectacle', 'theatre', '🎭'),
  repet: genre('Répétition', 'Répét', 'repet', '👥'),
  travail: genre('Travail', 'Travail', 'mission', '💼'),
  medical: genre('Médical', 'Médical', 'medical', '🩺'),
  enfant: genre('Enfant', 'Enfant', 'famille', '🧒'),
  admin: genre('Administratif', 'Admin', 'admin', '📄'),
  perso: genre('Perso', 'Perso', 'rappel', '🔔'),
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
    const em = GENRES[k].emoji;
    if (t.startsWith(em)) {
      const name = t.slice(em.length).replace(/^️/, '').trim();
      return { genre: k, name: name || t, mark: true };
    }
  }
  for (const [k, re] of Object.entries(GUESS)) if (re.test(t)) return { genre: k, name: t, mark: false };
  return { genre: null, name: t, mark: false };
}
/** Le nom à donner à un événement : l'émoji de son genre, puis son nom. */
export const withGenre = (name, genre) => (GENRES[genre] ? `${GENRES[genre].emoji} ${name}` : name);

/** Le sujet qu'un titre annonce, clé de LOOKS, ou null. Mêmes cas que sur le téléphone
 *  (mcp/essais/icones.json). */
export function guessLook(title) {
  if (!said.has(title)) said.set(title, guess(title)); // les points le demandent pour chaque tâche
  return said.get(title);
}
const said = new Map();
/** En minuscules et sans accents : de quoi comparer des mots. */
export const sansAccents = (s) => [...String(s ?? '').toLowerCase()].map((c) => PLAIN[c] ?? c).join('');
function guess(title) {
  const s = sansAccents(String(title ?? '').trim());
  return RULES.find(([, re]) => re.test(s))?.[0] ?? null;
}
/** L'icône d'un rappel : celle du genre qu'on lui a donné, sinon ce que dit son nom, sinon la cloche. */
export const reminderLook = (e) =>
  (GENRES[e?.genre] && e.genre !== 'perso' ? GENRES[e.genre].look : guessLook(e?.label) ?? 'rappel');
/** Le sujet d'un événement Google : son genre, sinon ce que dit son nom. */
export function eventLook(title) {
  const g = eventGenre(title);
  return GENRES[g.genre]?.look ?? guessLook(g.name) ?? 'evenement';
}
/** Le sujet d'un bloc fixe, d'après son nom ; tout le reste, ce sont ses créneaux de travail. */
export const blockLook = (label) => guessLook(label) ?? 'mission';
export const lookColor = (k) => (LOOKS[k] ?? LOOKS.admin).color;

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

/** Les idées d'une tâche disent aussi ce qu'elle est. */
const IDEA_LOOKS = { story: 'story', micro: 'micro', jeu: 'theatre', face: 'face', youtube: 'youtube', montage: 'montage' };
/** Le sujet d'une tâche, celui de son icône : le choix fait à la main, le format d'une vidéo de
 *  Publier, un type qui dit tout, ce que dit son titre, le format de ses idées, enfin son type. */
export function lookOf(t) {
  const chosen = t.meta?.icone;
  if (LOOKS[chosen]) return chosen;
  const format = videoOf(t)?.format;
  if (LOOKS[format]) return format;
  const k = typeOf(t);
  if (t.meta?.type === k && ['micro', 'maxime', 'drague', 'appel', 'rappel'].includes(k)) return k;
  const said = guessLook(t.title);
  if (k === 'menage') return said === 'linge' ? 'linge' : k;
  return said ?? IDEA_LOOKS[t.meta?.formatIdees] ?? (k === 'admin' && catOf(t) === 'Mission' ? 'mission' : k);
}

/** La couleur d'une tâche, celle de son icône. */
export const taskColor = (t) => lookColor(lookOf(t));

export const typeName = (k) => TYPES[k]?.name ?? 'Administratif';
export const typeColor = lookColor;

/** Les champs simples d'une tâche, par type : [clé dans meta, libellé]. Vidéo, micro-trottoir
 * et maxime n'en ont plus : leurs textes passent par textsFrom (store), en cartes. */
export const TYPE_FIELDS = {
  appel: [['qui', 'Qui'], ['pourquoi', 'Pourquoi']],
};

export const filledFields = (t) =>
  (TYPE_FIELDS[typeOf(t)] ?? []).filter(([k]) => String(t.meta?.[k] ?? '').trim());
