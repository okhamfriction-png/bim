<script>
  // L'idée qu'on vient de ranger laisse sa place à « Annuler », jusqu'au geste suivant.
  import Icone from './Icone.svelte';
  let { ressortie = false, annuler } = $props();
</script>

<li><Icone k={ressortie ? 'unarchive' : 'archive'} /><em>{ressortie ? 'Remise dans les idées' : 'Archivée'}</em>
  <button type="button" onclick={annuler}>Annuler</button></li>

<style>
  li { display: flex; align-items: center; gap: 10px; min-height: 48px; border-bottom: 1px solid var(--line); color: var(--sub); font-size: 14px; }
  em { flex: 1; }
  button { min-height: 36px; padding: 6px 12px; border: 0; border-radius: 10px; background: var(--soft); color: var(--ink); font: inherit;
           font-size: 13px; font-weight: 700; cursor: pointer; }
</style>
