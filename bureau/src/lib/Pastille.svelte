<script>
  // L'icône d'une tâche dans son rond : celle de son type, ou de son format pour une vidéo de Publier
  // (les mêmes que là-bas : YouTube en rouge, short en violet). Voir taskLook, lib/types.dart.
  import { typeOf, typeIcon, typeColor } from './types.js';
  import { videoOf } from './video.js';
  let { t } = $props();
  const format = $derived(videoOf(t)?.format);
  const color = $derived(format === 'youtube' ? '#f03a2e' : typeColor(typeOf(t)));
</script>

<span class="dot" style="--c: {color}" title={format === 'youtube' ? 'YouTube' : format === 'short' ? 'Short' : null}>
  {#if format === 'youtube'}
    <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" fill-rule="evenodd" d="M5 4.5h14A3.5 3.5 0 0 1 22.5 8v8a3.5 3.5 0 0 1-3.5 3.5H5A3.5 3.5 0 0 1 1.5 16V8A3.5 3.5 0 0 1 5 4.5Zm5 4v7l6-3.5Z" /></svg>
  {:else if format === 'short'}
    <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" fill-rule="evenodd" d="M8.5 1.5h7A3 3 0 0 1 18.5 4.5v15a3 3 0 0 1-3 3h-7a3 3 0 0 1-3-3v-15a3 3 0 0 1 3-3Zm-.8 3.2v12.6h8.6V4.7Z" /></svg>
  {:else}{typeIcon(typeOf(t))}{/if}
</span>

<style>
  .dot { width: 28px; height: 28px; border-radius: 50%; display: inline-grid; place-items: center; flex: none; font-size: 13.5px;
         border: 1.5px solid var(--c); background: color-mix(in srgb, var(--c) 12%, transparent); color: var(--c); }
  svg { width: 16px; height: 16px; }
</style>
