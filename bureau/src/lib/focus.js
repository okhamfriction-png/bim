/** Met le curseur dans le champ dès qu'il apparaît. L'attribut `autofocus` ne suffit pas : le
 *  bouton qu'on vient de cliquer garde le focus, et le champ reste sans curseur. */
export function focusNow(node) {
  queueMicrotask(() => node.focus());
}
