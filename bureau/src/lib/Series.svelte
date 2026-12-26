<script>
  // La fiche des séries : chacune, ce qui manque pour le rang suivant, et l'échelle des rangs.
  import Icone from './Icone.svelte';
  import { onMount } from 'svelte';
  import { objectifs, RANGS } from './series.js';
  import SeriesListe from './SeriesListe.svelte';
  let { close } = $props();
  let dialog;
  const top = $derived(Math.max(0, ...objectifs({ records: true }).map((o) => o.record)));
  onMount(() => dialog.showModal());
</script>

<dialog bind:this={dialog} aria-label="Séries" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <div class="in">
    <header><h2>Séries</h2><button aria-label="Fermer les séries" onclick={close}>✕</button></header>
    <SeriesListe />
    <div class="echelle">
      {#each RANGS as r}
        <span class:loin={top < r.jours}><i style="--a: {r.a}; --b: {r.b}"><Icone k={r.icon} /></i><b>{r.nom}</b><small>{r.duree}</small></span>
      {/each}
    </div>
    <p>Un jour manqué et la série repart de zéro. La veille se coche encore aujourd'hui.</p>
  </div>
</dialog>

<style>
  dialog { width: min(520px, calc(100vw - 24px)); max-height: 88vh; padding: 0; border: 1px solid var(--line); border-radius: 18px; background: var(--card); color: var(--ink); }
  dialog::backdrop { background: rgba(0, 0, 0, .45); }
  .in { padding: 16px 6px 14px; }
  header { display: flex; justify-content: space-between; align-items: center; padding: 0 14px 6px; }
  h2 { margin: 0; font-size: 18px; font-weight: 900; }
  header button { background: none; border: none; font-size: 17px; color: var(--sub); cursor: pointer; padding: 6px; }
  .echelle { display: grid; grid-template-columns: repeat(4, 1fr); gap: 14px 6px; padding: 14px 10px 10px; text-align: center; }
  .echelle span { display: flex; flex-direction: column; align-items: center; gap: 2px; }
  .echelle i { width: 44px; height: 44px; display: grid; place-items: center; border-radius: 50%; font-size: 21px; line-height: 1; color: #fff; background: linear-gradient(135deg, var(--a), var(--b)); }
  .echelle b { font-size: 13px; }
  .echelle small { font-size: 12px; color: var(--sub); }
  .loin { opacity: .38; }
  p { margin: 6px 14px 0; font-size: 13px; color: var(--sub); }
</style>
