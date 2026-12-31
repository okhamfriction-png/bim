<script>
  // Le nom d'une ligne de la journée et, à côté, le temps qu'elle prend, en italique. Un nom long se coupe, pas la durée.
  import { dur } from './heures.js';
  let { duree = 0, full = false, fini = false, children } = $props();
</script>

<span class="nom"><b class:full class:fini>{@render children()}</b>{#if duree > 0}<i>{dur(duree)}</i>{/if}</span>

<style>
  .nom { display: flex; align-items: baseline; gap: 7px; min-width: 0; }
  b { min-width: 0; font-size: 14px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  b.full { white-space: normal; }
  b.fini { text-decoration: line-through; }
  i { flex: none; font-size: 12.5px; font-weight: 500; color: var(--sub); white-space: nowrap; }
</style>
