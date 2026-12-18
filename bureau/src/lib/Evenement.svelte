<script>
  // Un événement Google : quand, où, quel compte, de quoi rejoindre la visio, le modifier ou le
  // supprimer. Comme openGoogle sur le téléphone (lib/evenement.dart).
  import { dateOf, hm } from './store.svelte.js';
  import { colorOf, deleteEvent, nameOf, waits, writes } from './google.svelte.js';
  import { whole } from './gestes.js';
  import { GENRES, eventGenre, isPhone, telUrl, mapsUrl, routeUrl } from './types.js';
  import Edition from './Edition.svelte';

  let { event: e, close, said = () => {} } = $props();
  let editing = $state(false);
  let leaving = $state(false); // « Supprimer » pressé : on demande avant
  const w = $derived(whole(e));
  const long = (d) => dateOf(d).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const cap = (x) => x.replace(/^./, (c) => c.toUpperCase());
  const when = $derived(w.d === w.f
    ? `${cap(long(w.d))}, ${w.j ? 'toute la journée' : w.e > w.s ? `de ${hm(w.s)} à ${hm(w.e)}` : `à ${hm(w.s)}`}`
    : w.j ? `Du ${long(w.d)} au ${long(w.f)}` : `${cap(long(w.d))} à ${hm(w.s)}, jusqu'au ${long(w.f)} à ${hm(w.e)}`);
  const waiting = $derived(waits(e));
  const can = $derived(writes(e.a) && !!e.u && !waiting);
  const g = $derived(eventGenre(e.t));
  const kind = $derived(GENRES[g.genre]);
  // Le lieu : une adresse s'ouvre dans Google Maps, un numéro s'appelle.
  const place = $derived(String(e.l ?? '').trim());
  const tel = $derived(isPhone(place));
  const visio = $derived(String(e.v ?? '').startsWith('https://'));

  function remove(rest) {
    deleteEvent($state.snapshot(e), rest);
    close();
    said("C'est noté. Google suit d'ici une minute.");
  }
</script>

<svelte:window onkeydown={(k) => k.key === 'Escape' && !editing && close()} />
{#if editing}
  <Edition event={e} {close} {said} />
{:else}
  <div class="veil" onclick={close} role="presentation"></div>
  <div class="card" role="dialog" aria-label={e.t}>
    <h3>{#if kind}<span title={kind.name}>{kind.icon}</span>{:else}<i style="background: {colorOf(e.a)}"></i>{/if}{g.name}</h3>
    <p><span>🕒</span>{when}</p>
    {#if e.o}<p><span>🔁</span>Se répète</p>{/if}
    {#if place && tel}<p><span>📞</span><a class="link" href={telUrl(place)}>{place}</a></p>
    {:else if place}<p><span>📍</span><a class="link" href={mapsUrl(place)} target="_blank" rel="noreferrer"
      title="Ouvrir dans Google Maps">{place}</a></p>{/if}
    <p><span>👤</span>{nameOf(e.a)}</p>
    {#if waiting}<p><span>⏳</span>Part dans Google d'ici une minute, ton Mac allumé</p>{/if}
    {#if can && e.i === 2}<p><span>👥</span>Quelqu'un d'autre l'organise : lui seul peut le modifier</p>{/if}
    {#if leaving}
      <p class="ask">Le supprimer aussi de Google ?{e.i === 1 ? ' Les invités seront prévenus.'
        : e.i === 2 ? " La personne qui l'organise verra que tu ne viens pas." : ''}</p>
      <div class="actions">
        <button class="btn" onclick={() => (leaving = false)}>Garder</button>
        <button class="btn no" onclick={() => remove(false)}>{e.o ? 'Celui-ci seulement' : 'Supprimer'}</button>
        {#if e.o}<button class="btn no" onclick={() => remove(true)}>Celui-ci et les suivants</button>{/if}
      </div>
    {:else}
      <div class="actions">
        {#if can}<button class="btn no" onclick={() => (leaving = true)}>Supprimer</button><span class="grow"></span>{/if}
        <button class="btn" onclick={close}>Fermer</button>
        {#if can && e.i !== 2}<button class="btn" onclick={() => (editing = true)}>✏️ Modifier</button>{/if}
        {#if visio}
          <a class="btn primary" href={e.v} target="_blank" rel="noreferrer">Rejoindre la visio</a>
        {:else if place && tel}
          <a class="btn primary" href={telUrl(place)}>📞 Appeler</a>
        {:else if place}
          <a class="btn primary" href={routeUrl(place)} target="_blank" rel="noreferrer">🗺️ Y aller</a>
        {/if}
      </div>
    {/if}
  </div>
{/if}

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 22vh; left: 50%; transform: translateX(-50%); width: min(440px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 10px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  h3 { margin: 0; font-size: 18px; display: flex; align-items: center; gap: 10px; }
  h3 i { width: 14px; height: 14px; border-radius: 4px; flex: none; }
  p { margin: 0; display: flex; gap: 10px; overflow-wrap: anywhere; }
  .ask { font-weight: 700; }
  .no { color: #ef4444; }
  .grow { flex: 1; }
  .actions { display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 8px; padding-top: 8px; }
  a.btn { text-decoration: none; }
  .link { color: #2563eb; font-weight: 700; }
</style>
