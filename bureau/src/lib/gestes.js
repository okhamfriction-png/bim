// Ce qu'il change dans ses agendas Google depuis Bim. Même règle que lib/gestes.dart et
// mcp/agent/agendas.py : les trois passent les essais de mcp/essais/gestes.json.
const utc = (d) => Date.UTC(...d.split('-').map((x, i) => +x - (i === 1 ? 1 : 0)));
export const plusDays = (d, n) => new Date(utc(d) + n * 86400000).toISOString().slice(0, 10);
export const daysBetween = (a, b) => Math.round((utc(b) - utc(a)) / 86400000);

/** Un événement {t, l, j, d, s, f, e} (du jour d au jour f, compris) : ses articles, un par jour. */
export function pieces(ev, base) {
  let n = Math.max(0, daysBetween(ev.d, ev.f));
  let end = ev.e;
  if (!ev.j && n && end === 0) {
    n--; // finit à minuit : rien le dernier jour
    end = 1440;
  }
  return Array.from({ length: n + 1 }, (_, i) => {
    const s = ev.j || i ? 0 : ev.s;
    const e = ev.j || i < n ? 1440 : end;
    const x = { ...base, d: plusDays(ev.d, i), s, e, t: ev.t };
    if (s === 0 && e === 1440) {
      x.j = true;
      if (!ev.j) x.h = true;
    }
    if (ev.l) x.l = ev.l;
    if (n) x.w = [ev.d, ev.j ? 0 : ev.s, plusDays(ev.d, n), ev.j ? 1440 : end];
    return x;
  });
}

/** Cet article est-il celui que le geste touche ? « suite » : ce passage et tous les suivants. */
export const aims = (x, g) =>
  x.a === g.a && x.u === g.u && (g.q === 'suite' && g.o ? (x.o ?? '') >= g.o : (x.o ?? null) === (g.o ?? null));

/** Les articles tels qu'ils seront une fois le geste fait. */
export function applyGesture(items, g) {
  if (g.op === 'ajout') return [...items, ...pieces(g.ev, { a: g.a, u: g.u ?? `geste-${g.id}` })];
  const rest = items.filter((x) => !aims(x, g));
  if (g.op === 'suppr') return rest;
  const seen = new Map();
  for (const x of items) if (aims(x, g) && !seen.has(x.o)) seen.set(x.o, x);
  const shift = daysBetween(g.d, g.ev.d); // la série entière bouge d'autant
  for (const x of seen.values()) {
    const d = g.q === 'suite' ? plusDays(x.w ? x.w[0] : x.d, shift) : g.ev.d;
    const base = Object.fromEntries(['a', 'u', 'o', 'i', 'v'].filter((k) => k in x).map((k) => [k, x[k]]));
    rest.push(...pieces({ ...g.ev, d, f: plusDays(d, daysBetween(g.ev.d, g.ev.f)) }, base));
  }
  return rest;
}

/** Un article tel qu'on le modifie : son début et sa fin entiers, même à cheval sur deux jours. */
export function whole(x) {
  let [d, s, f, e] = x.w ?? [x.d, x.s, x.d, x.e];
  const all = !!x.j && !x.h;
  if (all) s = e = 0;
  else if (e === 1440) {
    f = plusDays(f, 1);
    e = 0;
  }
  return { t: x.t, l: x.l ?? '', ...(all ? { j: true } : {}), d, s, f, e };
}
