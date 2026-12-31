<script>
  // La catégorie d'une idée de vidéo : une ligne d'icônes, chacune avec son nom dessous.
  // Comme GenresIdee sur le téléphone (lib/idees.dart).
  import Icone from './Icone.svelte';
  import { LOOKS } from './icones.js';
  import { GENRES_IDEE } from './genres.js';
  let { genre = null, choisir } = $props();
</script>

<div role="group" aria-label="Catégorie">
  {#each Object.entries(GENRES_IDEE) as [k, [nom, look]]}
    <button type="button" class:on={genre === k} style="--c: {LOOKS[look].color}" aria-pressed={genre === k} onclick={() => choisir(k)}>
      <i><Icone k={look} /></i>{nom}</button>
  {/each}
</div>

<style>
  div { display: flex; justify-content: space-between; gap: 2px; margin: 6px 0 10px; }
  button { flex: 1; min-width: 0; padding: 0; border: 0; background: none; color: var(--sub); font: inherit; font-size: 11.5px; font-weight: 600;
           display: flex; flex-direction: column; align-items: center; gap: 4px; cursor: pointer; white-space: nowrap; }
  i { width: 40px; height: 40px; border-radius: 11px; display: grid; place-items: center; font-size: 19px; line-height: 1; color: var(--c);
      background: color-mix(in srgb, var(--c) 13%, transparent); transition: transform .15s, background .15s; }
  button:hover i { transform: scale(1.08); }
  .on { color: var(--ink); font-weight: 850; }
  .on i { background: var(--c); color: #fff; }
</style>
