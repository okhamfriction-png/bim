// Les mouvements de Bim : courts, doux, jamais dans les jambes. Rien du tout si le système demande
// moins d'animations. Comme sur le téléphone (Arrive et _Rise dans lib/main.dart et lib/ajout.dart).
import { backOut, cubicOut } from 'svelte/easing';

const calme = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Une durée, ou rien du tout si le système demande moins d'animations. */
export const doux = (ms) => (calme() ? 0 : ms);

/** La vue qui arrive : un fondu court, à peine agrandie. */
export const appear = () => ({
  duration: calme() ? 0 : 280,
  easing: cubicOut,
  css: (t) => `opacity: ${t}; transform: scale(${0.985 + 0.015 * t})`,
});

/** Une icône qui sort du « + » et monte à sa place, l'une après l'autre, avec un léger rebond. */
export const rise = (_node, { i = 0, from = 60 } = {}) => ({
  delay: calme() ? 0 : i * 35,
  duration: calme() ? 0 : 320,
  easing: backOut,
  css: (t, u) => `opacity: ${Math.min(1, t * 1.8)}; transform: translateY(${u * from}px) scale(${0.6 + 0.4 * t})`,
});

/** Le chemin du retour, plus vite. */
export const sink = (_node, { from = 60 } = {}) => ({
  duration: calme() ? 0 : 170,
  easing: cubicOut,
  css: (t, u) => `opacity: ${t}; transform: translateY(${u * from * 0.6}px) scale(${0.7 + 0.3 * t})`,
});
