// Les mouvements de Bim : courts, doux, jamais dans les jambes. Rien du tout si le système demande
// moins d'animations. Comme sur le téléphone (Arrive, dans lib/main.dart).
import { cubicOut } from 'svelte/easing';

const calme = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Une durée, ou rien du tout si le système demande moins d'animations. */
export const doux = (ms) => (calme() ? 0 : ms);

/** La vue qui arrive : un fondu court, à peine agrandie. */
export const appear = () => ({
  duration: calme() ? 0 : 280,
  easing: cubicOut,
  css: (t) => `opacity: ${t}; transform: scale(${0.985 + 0.015 * t})`,
});
