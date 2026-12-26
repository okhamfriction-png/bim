<script>
  // Connecté ou pas : l'icône du réseau en vert, ou une croix rouge. Rien à lire. Voir SyncSign, lib/ui.dart.
  import { app, connected } from './store.svelte.js';
</script>

{#if connected()}
  <svg class="ok" class:busy={app.sync === 'sync'} viewBox="0 0 24 24" role="img" aria-label="Connecté">
    <path d="M2.5 9.5a14 14 0 0 1 19 0M6 13.2a9 9 0 0 1 12 0M9.3 16.7a4.2 4.2 0 0 1 5.4 0" /><circle cx="12" cy="19.8" r="1.3" /></svg>
{:else}
  <svg class="no" viewBox="0 0 24 24" role="img" aria-label="Pas connecté"><path d="M5.5 5.5l13 13M18.5 5.5l-13 13" /></svg>
{/if}

<style>
  svg { width: 22px; height: 22px; display: block; fill: none; stroke: currentColor; stroke-width: 2.6; stroke-linecap: round; }
  circle { fill: currentColor; stroke: none; }
  .ok { color: #22c55e; }
  .no { color: #ef4444; stroke-width: 3; }
  .busy { animation: bat 1.2s ease-in-out infinite; }
  @keyframes bat { 50% { opacity: .45; } }
  @media (prefers-reduced-motion: reduce) { .busy { animation: none; } }
</style>
