<script>
  // Un écart : une flèche verte ou rouge, et de combien. Le même qu'au téléphone (Delta, lib/kpi.dart).
  import Icone from './Icone.svelte';
  let { d, size } = $props();
</script>

<span class="delta" style="font-size: {size}px" class:same={d === 0}><Icone k={d === 0 ? 'drag_handle' : d > 0 ? 'arrow_upward' : 'arrow_downward'}
    c={d === 0 ? null : d > 0 ? '#16a34a' : '#ef4444'} />{d === 0 ? 'Pareil' : `${d > 0 ? '+' : '−'}${Math.abs(d)}`}</span>

<style>
  .delta { display: inline-flex; align-items: center; gap: 1px; font-weight: 900; color: var(--ink); line-height: 1.2; white-space: nowrap; }
  .delta.same { color: var(--sub); }
  .delta :global(svg) { width: 1em; height: 1em; vertical-align: 0; }
</style>
