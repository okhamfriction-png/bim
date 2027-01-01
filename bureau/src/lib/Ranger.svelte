<script>
  // Au bout d'une idée : l'archiver, ou la ressortir des archives. Comme BoutonRanger sur le téléphone (lib/fiche.dart).
  import Icone from './Icone.svelte';
  let { archivee = false, onclick } = $props();
  const dit = $derived(archivee ? 'Remettre dans les idées' : 'Archiver');
  // Dans une ligne qui s'ouvre, l'appui reste au bouton.
  const clic = (e) => { e.preventDefault(); e.stopPropagation(); onclick(); };
</script>

<button type="button" title={dit} aria-label={dit} onclick={clic}><Icone k={archivee ? 'unarchive' : 'archive'} /></button>

<style>
  button { flex: none; width: 38px; height: 38px; display: grid; place-items: center; padding: 0; border: 0; border-radius: 50%;
           background: none; color: var(--sub); font-size: 17px; line-height: 1; cursor: pointer; }
  button:hover, button:focus-visible { background: color-mix(in srgb, var(--sub) 16%, transparent); color: var(--ink); }
</style>
