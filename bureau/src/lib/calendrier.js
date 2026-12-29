// Le calendrier de « Prévoir » : d'aujourd'hui à la fin du mois d'après. Mêmes règles que lib/prevoir.dart.
const at = (y, m, d) => new Date(y, m, d);

/** Le dernier jour qu'on peut prévoir : la fin du mois d'après. */
export const lastAhead = (now) => at(now.getFullYear(), now.getMonth() + 2, 0);

/** Combien de jours on prépare d'avance : de demain à ce dernier jour. */
export function daysAhead(now) {
  const end = lastAhead(now);
  return Math.round((Date.UTC(end.getFullYear(), end.getMonth(), end.getDate())
    - Date.UTC(now.getFullYear(), now.getMonth(), now.getDate())) / 864e5);
}

/** Le mois en cours et le suivant : { first, weeks }, chaque semaine de lundi à dimanche, null là où
 *  le jour est d'un autre mois. Les semaines déjà passées n'y sont pas. */
export function monthsAhead(now) {
  const y = now.getFullYear(), monday = at(y, now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  return [0, 1].map((i) => {
    const first = at(y, now.getMonth() + i, 1), end = at(y, now.getMonth() + i + 1, 0);
    const weeks = [];
    let d = at(first.getFullYear(), first.getMonth(), 1 - ((first.getDay() + 6) % 7));
    for (; d <= end; d = at(d.getFullYear(), d.getMonth(), d.getDate() + 7)) {
      if (d < monday) continue;
      weeks.push(Array.from({ length: 7 }, (_, j) => {
        const x = at(d.getFullYear(), d.getMonth(), d.getDate() + j);
        return x.getMonth() === first.getMonth() ? x : null;
      }));
    }
    return { first, weeks };
  });
}
