// Les agendas Google : plusieurs comptes, dans les deux sens. Mêmes fichiers et mêmes règles que
// sur le téléphone (lib/google.dart) : il colle une adresse par agenda dans les réglages
// (`agendas.json`), le Mac les lit chaque minute (mcp/agent/agendas.py) et dépose les événements
// dans `google.json`. Ce qu'il change ici part dans `gestes.json` ; le Mac le fait et répond.
import { applyGesture, whole } from './gestes.js';
import { app, ymd } from './store.svelte.js';

/** Une couleur par compte, dans l'ordre où ils ont été ajoutés. */
export const COLORS = ['#4285f4', '#0f9d58', '#ab47bc', '#e67c73', '#00acc1', '#8d6e63'];

const newId = () =>
  Array.from({ length: 8 }, () => 'abcdefghijklmnopqrstuvwxyz0123456789'[Math.floor(Math.random() * 36)]).join('');
const b64text = (s) => btoa(String.fromCharCode(...new TextEncoder().encode(s)));
const textb64 = (s) => new TextDecoder().decode(Uint8Array.from(atob(s.replace(/\n/g, '')), (c) => c.charCodeAt(0)));
const stored = () => {
  try {
    return JSON.parse(localStorage.getItem('bim.google')) ?? {};
  } catch {
    return {};
  }
};
const first = stored();

// raw : {id, nom, url, updatedAt, deleted?}. Chaque adresse ouvre un agenda : elles ne vivent que
// dans le dépôt privé et sur ses appareils.
// read : {a: agenda, d: jour, s: début, e: fin, t: titre, j: journée entière, l: lieu, v: visio,
// u: son identifiant, o: quel passage d'une série, i: invités (1) ou autre organisateur (2),
// w: son début et sa fin entiers}.
// pending : ce qu'il a changé ici et que le Mac n'a pas encore confirmé.
export const google = $state({
  raw: first.agendas?.items ?? [],
  read: first.google?.items ?? [],
  states: first.google?.agendas ?? {},
  answers: first.google?.gestes ?? {}, // par geste, ce que le Mac a répondu : {ok, erreur, t, op, le}
  pending: first.gestes ?? [],
  hushed: first.lus ?? [], // les refus déjà lus
  last: first.dernier ?? '', // l'agenda du dernier événement ajouté
  error: '',
});
const shown = $derived(google.pending.reduce(applyGesture, google.read));

export const agendas = () => google.raw.filter((a) => !a.deleted);
export const colorOf = (id) => COLORS[Math.max(0, google.raw.findIndex((a) => a.id === id)) % COLORS.length];
export const nameOf = (id) => agendas().find((a) => a.id === id)?.nom ?? 'Google';

/** Le Mac a-t-il le droit d'écrire dans cet agenda ? */
export const writes = (id) => !!google.states[id]?.ecrit;
export const writable = () => agendas().filter((a) => writes(a.id));
/** Cet événement attend-il le Mac ? */
export const waits = (e) => google.pending.some((g) => e.u === `geste-${g.id}` || (e.u === g.u && e.a === g.a));
/** Peut-on le modifier d'ici ? Son agenda s'écrit, rien n'attend déjà, et personne d'autre ne l'organise. */
export const edits = (e) => writes(e.a) && !!e.u && !waits(e) && e.i !== 2;
/** Les changements que Google a refusés ces deux derniers jours, tant qu'il ne les a pas lus. */
export const refusals = () => Object.entries(google.answers)
  .filter(([id, r]) => !r.ok && !google.hushed.includes(id) && app.now - (r.le ?? 0) < 2 * 86400000)
  .map(([id, r]) => ({ id, ...r }));
export function hush(id) {
  google.hushed.push(id);
  keep();
}

function gesture(g) {
  google.pending.push({ id: newId(), at: Date.now(), ...g });
  changed();
}
const on = (e, rest) => ({
  a: e.a, u: e.u, ...(e.o ? { o: e.o, q: rest ? 'suite' : 'seul' } : {}), d: whole(e).d,
});
/** Un événement dans Google : ev = {t, l, j, d, s, f, e}. */
export function createEvent(a, ev) {
  google.last = a;
  gesture({ op: 'ajout', a, ev });
}
/** `rest` : dans une série, ce passage et tous les suivants. */
export const editEvent = (e, ev, rest = false) => gesture({ op: 'modif', ...on(e, rest), ev });
export const deleteEvent = (e, rest = false) => gesture({ op: 'suppr', ...on(e, rest), t: e.t });

const same = (name, start) => `${String(name).trim().toLowerCase()}|${start}`;

/** Les événements d'un jour, les journées entières d'abord. Ceux que Bim porte déjà (même nom, même heure) ne sont
 *  pas montrés deux fois, même s'il les a mis ailleurs depuis : ils y sont partis. */
export function googleOn(day) {
  const d = ymd(day);
  const ids = new Set(agendas().map((a) => a.id));
  const mine = new Set(
    (app.doc.schedule?.events ?? [])
      .filter((e) => (e.date === d || e.date0 === d) && !e.deleted && e.tag !== true && e.rappel !== true)
      .flatMap((e) => [same(e.label, e.start), same(e.label, e.start0 ?? e.start)]));
  return shown
    .filter((e) => e.d === d && ids.has(e.a) && !mine.has(same(e.t, e.s)))
    .sort((a, b) => (b.j ? 1 : 0) - (a.j ? 1 : 0) || a.s - b.s);
}

function keep() {
  try {
    localStorage.setItem('bim.google', JSON.stringify({
      agendas: { items: google.raw }, google: { items: google.read, agendas: google.states, gestes: google.answers },
      gestes: google.pending, lus: google.hushed, dernier: google.last,
    }));
  } catch {}
}
let timer;
function changed() {
  keep();
  clearTimeout(timer);
  timer = setTimeout(syncGoogle, 1200);
}

/** Ajoute un agenda. Rend '' si c'est fait, sinon ce qui ne va pas, en clair. */
export function addAgenda(address) {
  const url = address.trim().replace(/^webcal:\/\//, 'https://');
  const m = url.match(/^https:\/\/calendar\.google\.com\/calendar\/ical\/([^/]+)\/(private-[0-9a-zA-Z]+|public)\/basic\.ics$/);
  if (!m) {
    return "Ce n'est pas la bonne adresse. Elle commence par https://calendar.google.com/calendar/ical/ et finit par basic.ics.";
  }
  if (agendas().some((a) => a.url === url)) return 'Cet agenda est déjà là.';
  let nom = 'Google';
  try {
    nom = decodeURIComponent(m[1]);
  } catch {}
  google.raw.push({ id: newId(), nom, url, updatedAt: Date.now() });
  changed();
  return '';
}
export function renameAgenda(a, nom) {
  if (!nom.trim() || nom.trim() === a.nom) return;
  a.nom = nom.trim();
  a.updatedAt = Date.now();
  changed();
}
/** Retire un agenda : son adresse est effacée tout de suite, ses événements disparaissent. */
export function removeAgenda(a) {
  a.deleted = true;
  a.url = '';
  a.updatedAt = Date.now();
  changed();
}

export const failed = (a) => !!google.states[a.id] && !google.states[a.id].ok;
/** Où en est un agenda, en clair. */
export function stateOf(a) {
  const s = google.states[a.id];
  if (!s) return 'Ses événements arrivent dans une minute';
  if (!s.ok) return s.erreur ?? "Agenda illisible pour l'instant";
  const d = ymd(new Date(app.now));
  const n = shown.filter((e) => e.a === a.id && e.d >= d).length;
  return (n ? `${n} à venir` : 'Rien à venir') + (s.ecrit ? '' : ' · lecture seule');
}

const file = () => ({ v: 1, items: [...$state.snapshot(google.raw)].sort((a, b) => (a.id < b.id ? -1 : 1)) });

let busy = false;
let soon;
export async function syncGoogle() {
  if (!app.repo || !app.token || busy) return;
  busy = true;
  const base = `https://api.github.com/repos/${app.repo}/contents`;
  const headers = {
    Authorization: `Bearer ${app.token}`,
    Accept: 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };
  async function get(name) {
    const r = await fetch(`${base}/${name}?t=${Date.now()}`, { headers, cache: 'no-store' });
    if (r.status === 404) return {};
    if (!r.ok) throw new Error(`GitHub a répondu ${r.status}`);
    const j = await r.json();
    return { sha: j.sha, doc: JSON.parse(textb64(j.content)) };
  }
  /** Lit un fichier, le fait changer, le réécrit ; recommence si un autre appareil est passé avant. */
  async function change(name, message, to) {
    for (let n = 0; n < 3; n++) {
      const { sha, doc } = await get(name);
      const now = to(doc);
      // Écrit seulement si ce qui est dit a changé, pas la façon de l'écrire.
      if (!now || (doc && JSON.stringify(doc) === JSON.stringify(now))) return;
      const p = await fetch(`${base}/${name}`, {
        method: 'PUT',
        headers,
        body: JSON.stringify({ message, content: b64text(JSON.stringify(now, null, 1)), sha }),
      });
      if (p.ok) return;
      if (p.status !== 409 && p.status !== 422) throw new Error(`GitHub a refusé l'écriture (${p.status})`);
    }
    throw new Error('GitHub est occupé, nouvel essai bientôt');
  }
  try {
    await change('agendas.json', 'bim : agendas (bureau)', (doc) => {
      for (const r of doc?.items ?? []) {
        const l = google.raw.find((a) => a.id === r.id);
        if (!l) google.raw.push(r);
        else if ((r.updatedAt ?? 0) > (l.updatedAt ?? 0)) google.raw[google.raw.indexOf(l)] = r;
      }
      return google.raw.length ? file() : null;
    });
    const { doc } = await get('google.json');
    if (doc) {
      google.read = doc.items ?? [];
      google.states = doc.agendas ?? {};
      google.answers = doc.gestes ?? {};
      google.pending = google.pending.filter((g) => !google.answers[g.id]);
    }
    if (google.pending.length) {
      await change('gestes.json', 'bim : agenda (bureau)', (was) => {
        const theirs = was?.items ?? [];
        const known = new Set(theirs.map((g) => g.id));
        const old = Date.now() - 8 * 86400000;
        return {
          v: 1,
          items: [
            ...theirs.filter((g) => !google.answers[g.id] && (g.at ?? 0) > old),
            ...$state.snapshot(google.pending).filter((g) => !known.has(g.id)),
          ],
        };
      });
    }
    google.error = '';
    keep();
  } catch (e) {
    google.error = e.message || `${e}`;
  }
  busy = false;
  // Le Mac répond dans la minute : on guette sa réponse de plus près.
  clearTimeout(soon);
  if (google.pending.length) soon = setTimeout(syncGoogle, 12000);
}

syncGoogle();
document.addEventListener('visibilitychange', () => document.visibilityState === 'visible' && syncGoogle());
setInterval(() => document.visibilityState === 'visible' && syncGoogle(), 90000);
