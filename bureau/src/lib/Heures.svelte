<script>
  // Les demi-heures de la journée, sur une ligne qui glisse ; un point sous celles qui sont déjà prises. L'heure
  // choisie arrive sous les yeux. Même ligne que HeureStrip (lib/huit.dart).
  import { onMount } from 'svelte';
  import { hm } from './store.svelte.js';
  let { value = $bindable(), prises = new Set() } = $props();
  const heures = $derived([...new Set([...Array.from({ length: 36 }, (_, i) => 360 + i * 30), value])].sort((a, b) => a - b));
  let box;
  // Après la fiche qui la porte : fermée, elle n'a pas encore de largeur.
  onMount(() => {
    const id = setTimeout(() => {
      const on = box?.querySelector('.on');
      if (on) box.scrollLeft += on.getBoundingClientRect().left - box.getBoundingClientRect().left - 96;
    });
    return () => clearTimeout(id);
  });
  // La molette fait glisser la ligne : pas de barre à attraper.
  function glisser(e) {
    if (Math.abs(e.deltaY) <= Math.abs(e.deltaX)) return;
    e.preventDefault();
    box.scrollLeft += e.deltaY;
  }
</script>

<div class="heures" bind:this={box} onwheel={glisser}>
  {#each heures as h (h)}
    <button type="button" class:on={h === value} class:pleine={h % 60 === 0} aria-pressed={h === value} onclick={() => (value = h)}>
      {hm(h)}<i class:prise={prises.has(h)}></i></button>
  {/each}
</div>

<style>
  .heures { display: flex; gap: 6px; overflow-x: auto; padding: 2px 0 8px; scrollbar-width: thin; }
  button { flex: none; width: 64px; height: 48px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px;
           border: 1.5px solid var(--line); border-radius: 14px; background: none; font: inherit; font-size: 13px; font-weight: 700; line-height: 1.2; color: var(--sub); cursor: pointer; white-space: nowrap; }
  button.pleine { font-size: 15px; font-weight: 900; color: var(--ink); }
  button:hover { border-color: var(--sub); }
  button.on { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
  i { width: 5px; height: 5px; border-radius: 50%; }
  i.prise { background: #f59e0b; }
  .on i.prise { background: var(--on-accent); }
</style>
