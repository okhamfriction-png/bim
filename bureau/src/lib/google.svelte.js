// Les agendas Google : plusieurs comptes, en lecture seule. Mêmes fichiers et mêmes règles que sur
// le téléphone (lib/google.dart) : il colle une adresse par agenda dans les réglages
// (`agendas.json`), le Mac les lit toutes les cinq minutes (mcp/agent/agendas.py) et dépose les
// événements dans `google.json`.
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
// events : {a: agenda, d: jour, s: début, e: fin, t: titre, j: journée entière, l: lieu, v: visio}.
export const google = $state({
  raw: first.agendas?.items ?? [],
  events: first.google?.items ?? [],
  states: first.google?.agendas ?? {},
  error: '',
});

export const agendas = () => google.raw.filter((a) => !a.deleted);
export const colorOf = (id) => COLORS[Math.max(0, google.raw.findIndex((a) => a.id === id)) % COLORS.length];
export const nameOf = (id) => agendas().find((a) => a.id === id)?.nom ?? 'Google';

const same = (name, start) => `${String(name).trim().toLowerCase()}|${start}`;

/** Les événements d'un jour, les journées entières d'abord. Ceux que Bim porte déjà (même nom,
 *  même heure) ne sont pas montrés deux fois. */
export function googleOn(day) {
  const d = ymd(day);
  const ids = new Set(agendas().map((a) => a.id));
  const mine = new Set(
    (app.doc.schedule?.events ?? [])
      .filter((e) => e.date === d && !e.deleted && e.tag !== true && e.rappel !== true)
      .map((e) => same(e.label, e.start)));
  return google.events
    .filter((e) => e.d === d && ids.has(e.a) && !mine.has(same(e.t, e.s)))
    .sort((a, b) => (b.j ? 1 : 0) - (a.j ? 1 : 0) || a.s - b.s);
}

function keep() {
  try {
    localStorage.setItem('bim.google', JSON.stringify({
      agendas: { items: google.raw }, google: { items: google.events, agendas: google.states },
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
  if (!s) return 'Ses événements arrivent dans quelques minutes';
  if (!s.ok) return s.erreur ?? "Agenda illisible pour l'instant";
  const d = ymd(new Date(app.now));
  const n = google.events.filter((e) => e.a === a.id && e.d >= d).length;
  return n ? `${n} à venir` : 'Rien à venir';
}

const file = () => ({ v: 1, items: [...$state.snapshot(google.raw)].sort((a, b) => (a.id < b.id ? -1 : 1)) });

let busy = false;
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
  try {
    for (let n = 0; n < 3; n++) {
      const { sha, doc } = await get('agendas.json');
      for (const r of doc?.items ?? []) {
        const l = google.raw.find((a) => a.id === r.id);
        if (!l) google.raw.push(r);
        else if ((r.updatedAt ?? 0) > (l.updatedAt ?? 0)) google.raw[google.raw.indexOf(l)] = r;
      }
      // Écrit seulement si ce qui est dit a changé, pas la façon de l'écrire.
      if (!google.raw.length || (doc && JSON.stringify(doc) === JSON.stringify(file()))) break;
      const p = await fetch(`${base}/agendas.json`, {
        method: 'PUT',
        headers,
        body: JSON.stringify({ message: 'bim : agendas (bureau)', content: b64text(JSON.stringify(file(), null, 1)), sha }),
      });
      if (p.ok) break;
      if (p.status !== 409 && p.status !== 422) throw new Error(`GitHub a refusé l'écriture (${p.status})`);
    }
    const { doc } = await get('google.json');
    if (doc) {
      google.events = doc.items ?? [];
      google.states = doc.agendas ?? {};
    }
    google.error = '';
    keep();
  } catch (e) {
    google.error = e.message || `${e}`;
  }
  busy = false;
}

syncGoogle();
document.addEventListener('visibilitychange', () => document.visibilityState === 'visible' && syncGoogle());
setInterval(() => document.visibilityState === 'visible' && syncGoogle(), 90000);
