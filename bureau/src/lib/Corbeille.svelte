<script>
  // La corbeille, à droite d'une tâche ouverte : pas aujourd'hui, ou plus du tout. Deux gestes plutôt
  // qu'un : refermer la tâche d'un clic au même endroit ne doit rien supprimer. Comme TaskBin (lib/tout.dart).
  import Icone from './Icone.svelte';
  import { repeats, canSkip, skipToday, remove, putBack } from './store.svelte.js';
  let { t, said = null } = $props();
  let menu = $state(), button = $state();
  let at = $state({ top: 0, right: 0 });
  // Au-dessus de tout, calé sous la corbeille : la boîte ne le coupe pas. Échap ou un clic à côté le referme.
  function place(e) {
    if (e.newState !== 'open') return;
    const r = button.getBoundingClientRect();
    at = { top: Math.min(r.bottom + 4, innerHeight - 110), right: document.documentElement.clientWidth - r.right };
  }
  // La ligne s'en va avec ce composant : tout est lu avant.
  function drop() {
    const task = t, say = said;
    menu.hidePopover();
    remove(task);
    say?.(`Supprimée : ${task.title}`, () => putBack(task));
  }
  function skip() {
    const task = t, say = said;
    menu.hidePopover();
    say?.(`Pas aujourd'hui : ${task.title}`, skipToday(task));
  }
</script>

<svelte:window onscrollcapture={() => menu?.matches(':popover-open') && menu.hidePopover()} />

<button bind:this={button} class="bin" onclick={() => menu.togglePopover()} title="Supprimer" aria-label="Supprimer {t.title}"><Icone k="delete" /></button>
<div bind:this={menu} class="menu" popover="auto" onbeforetoggle={place} style="top: {at.top}px; right: {at.right}px">
  {#if canSkip(t)}<button onclick={skip}><Icone k="event_busy" /> Pas aujourd'hui</button>{/if}
  <button class="gone" onclick={drop}><Icone k="delete" /> {repeats(t) ? 'Supprimer pour de bon' : 'Supprimer'}</button>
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
