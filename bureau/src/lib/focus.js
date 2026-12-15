/** Met le curseur dans le champ dès qu'il apparaît. L'attribut `autofocus` ne suffit pas : le
 *  bouton qu'on vient de cliquer garde le focus, et le champ reste sans curseur. */
export function focusNow(node) {
  queueMicrotask(() => node.focus());
}

/** Fait monter ce qui vient d'apparaître pour qu'il soit entier à l'écran. La marge qui le
 *  tient au-dessus des icônes du bas se règle par `scroll-margin-bottom` sur l'élément. */
export function reveal(node) {
  requestAnimationFrame(() => node.scrollIntoView({ block: 'nearest', behavior: 'smooth' }));
}
