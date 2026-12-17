<script>
  // Un événement Google : quand, où, quel compte, et de quoi rejoindre la visio. Lecture seule.
  // Comme openGoogle sur le téléphone (lib/google.dart).
  import { dateOf, hm } from './store.svelte.js';
  import { colorOf, nameOf } from './google.svelte.js';

  let { event: e, close } = $props();
  const day = $derived(dateOf(e.d).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' })
    .replace(/^./, (c) => c.toUpperCase()));
  const hours = $derived(e.j ? 'toute la journée' : e.e > e.s ? `de ${hm(e.s)} à ${hm(e.e)}` : `à ${hm(e.s)}`);
</script>

<svelte:window onkeydown={(k) => k.key === 'Escape' && close()} />
<div class="veil" onclick={close} role="presentation"></div>
<div class="card" role="dialog" aria-label={e.t}>
  <h3><i style="background: {colorOf(e.a)}"></i>{e.t}</h3>
  <p><span>🕒</span>{day}, {hours}</p>
  {#if e.l}<p><span>📍</span>{e.l}</p>{/if}
  <p><span>👤</span>{nameOf(e.a)}</p>
  <div class="actions">
    <button class="btn" onclick={close}>Fermer</button>
    {#if String(e.v ?? '').startsWith('https://')}
      <a class="btn primary" href={e.v} target="_blank" rel="noreferrer">Rejoindre la visio</a>
    {/if}
  </div>
</div>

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
  .actions { display: flex; justify-content: flex-end; gap: 8px; padding-top: 8px; }
  a.btn { text-decoration: none; }
</style>
