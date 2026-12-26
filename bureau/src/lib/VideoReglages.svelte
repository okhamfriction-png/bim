<script>
  // Ce qui se choisit ici pour une vidéo de Publier : sa priorité, si elle est pour aujourd'hui, et la retirer.
  import Icone from './Icone.svelte';
  import { PRIO, prioOf, setPrio, toggleToday, pickedToday, remove, putBack } from './store.svelte.js';
  let { t, said = null, onclose = () => {} } = $props();
  function drop() {
    remove(t);
    onclose();
    said?.(`Retirée : ${t.title}`, () => putBack(t));
  }
</script>

<div class="set">
  {#each PRIO as name, p}
    <button class:on={prioOf(t) === p} style="--c: var(--p{p})" aria-pressed={prioOf(t) === p} onclick={() => setPrio(t, p)}>{name}</button>
  {/each}
  <button class:on={pickedToday(t)} style="--c: var(--accent)" aria-pressed={pickedToday(t)} onclick={() => toggleToday(t)}><Icone k="wb_sunny" /> Today</button>
  <button class="drop" onclick={drop} title="Retirer de Bim" aria-label="Retirer de Bim"><Icone k="delete" /></button>
</div>

<style>
  .set { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; padding: 8px 0 2px; }
  button { padding: 5px 13px; border-radius: 99px; border: 1.5px solid var(--line); background: none; font: inherit;
           font-size: 13px; font-weight: 700; color: var(--sub); cursor: pointer; }
  button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .drop { margin-left: auto; border: none; padding: 5px 8px; opacity: .6; }
  .drop:hover { opacity: 1; }
</style>
