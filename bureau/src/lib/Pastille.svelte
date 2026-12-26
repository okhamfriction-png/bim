<script>
  // De quoi il s'agit, d'un coup d'œil : l'icône d'une tâche (`t`) ou d'un sujet (`k`) dans son carré
  // teinté. La même qu'au téléphone (TypeDot, lib/tout.dart), dans le widget et dans Publier.
  import { LOOKS } from './icones.js';
  import { lookOf } from './types.js';
  import Icone from './Icone.svelte';
  let { t = null, k = null, c = null, size = 28 } = $props();
  const key = $derived(k ?? lookOf(t));
</script>

<span class="dot" style="--c: {c ?? LOOKS[key].color}; --t: {size}px" title={LOOKS[key].name}><Icone k={key} /></span>

<style>
  .dot { width: var(--t); height: var(--t); border-radius: calc(var(--t) * .28); display: inline-grid; place-items: center; flex: none;
         font-size: calc(var(--t) * .5); line-height: 1; background: color-mix(in srgb, var(--c) 15%, transparent); color: var(--c); }
  .dot :global(svg) { display: block; }
</style>
