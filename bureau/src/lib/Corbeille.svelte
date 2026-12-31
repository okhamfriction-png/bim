<script>
  // La corbeille : à droite d'une tâche ouverte (`t`), ou dans la fiche d'une ligne de la journée (`choix`, journee.js).
  // Deux gestes plutôt qu'un : un clic au mauvais endroit ne doit rien supprimer. Comme lib/corbeille.dart.
  import Icone from './Icone.svelte';
  import { app } from './store.svelte.js';
  import { departsTache } from './journee.js';
  let { t = null, choix = null, nom = t?.title, avant = null, said = null } = $props(); // avant : refermer la fiche
  const liste = $derived(choix ?? departsTache(t, new Date(app.now)));
  let menu = $state(), button = $state();
  let at = $state({ top: 0, right: 0 });
  // Au-dessus de tout, calé sous la corbeille : la boîte ne le coupe pas. Échap ou un clic à côté le referme.
  function place(e) {
    if (e.newState !== 'open') return;
    const r = button.getBoundingClientRect();
    at = { top: Math.min(r.bottom + 4, innerHeight - 110), right: document.documentElement.clientWidth - r.right };
  }
  // La ligne s'en va avec ce composant : tout est lu avant.
  function partir(c) {
    const say = said, ferme = avant;
    menu.hidePopover();
    ferme?.();
    say?.(c.dit, c.faire());
  }
</script>

<svelte:window onscrollcapture={() => menu?.matches(':popover-open') && menu.hidePopover()} />

<button type="button" bind:this={button} class="bin" onclick={() => menu.togglePopover()} title="Supprimer" aria-label="Supprimer {nom}"><Icone k="delete" /></button>
<div bind:this={menu} class="menu" popover="auto" onbeforetoggle={place} style="top: {at.top}px; right: {at.right}px">
  {#each liste as c (c.label)}<button type="button" class:gone={c.rouge} onclick={() => partir(c)}><Icone k={c.icon} /> {c.label}</button>{/each}
</div>

<style>
  .bin { flex: none; display: grid; place-items: center; width: 32px; height: 32px; padding: 0; border: none; border-radius: 10px;
         background: none; color: var(--sub); font-size: 20px; line-height: 1; cursor: pointer; }
  .bin:hover { color: var(--p0); background: color-mix(in srgb, var(--p0) 12%, transparent); }
  .menu { position: fixed; inset: auto; margin: 0; padding: 6px; border: 1px solid var(--line); border-radius: 14px;
          background: var(--card); color: var(--ink); box-shadow: 0 10px 30px rgba(0, 0, 0, .18); }
  .menu button { display: flex; align-items: center; gap: 11px; width: 100%; padding: 10px 14px; border: none; border-radius: 9px;
                 background: none; color: inherit; font: inherit; font-size: 14px; font-weight: 700; white-space: nowrap; cursor: pointer; }
  .menu button:hover { background: var(--soft); }
  .menu .gone { color: var(--p0); }
</style>
