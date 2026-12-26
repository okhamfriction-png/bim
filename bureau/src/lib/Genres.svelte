<script>
  // De quoi il s'agit : des icônes seules, sur une ligne ; le nom de celle qui est choisie se lit
  // en tête de la fiche. `clearable` (un événement) : un clic sur celle qui est choisie la retire.
  // Comme GenrePicker sur le téléphone (lib/rappels.dart).
  import Icone from './Icone.svelte';
  import { GENRES, GENRE_ORDER } from './types.js';

  let { genre = $bindable(null), order = GENRE_ORDER, clearable = false, onpick = () => {} } = $props();
  function pick(k) {
    genre = genre === k && clearable ? null : k;
    onpick(genre);
  }
</script>

<div class="genres" role="group" aria-label="Genre">
  {#each order as k}
    <button type="button" class:on={genre === k} style="--c: {GENRES[k].color}" title={GENRES[k].name}
      aria-label={GENRES[k].name} aria-pressed={genre === k} onclick={() => pick(k)}><Icone k={GENRES[k].look} /></button>
  {/each}
</div>

<style>
  .genres { display: flex; justify-content: space-between; gap: 6px; }
  button {
    width: 40px; height: 40px; border-radius: 12px; color: var(--c); flex: none; font-size: 19px; line-height: 1;
    border: 2px solid transparent; background: color-mix(in srgb, var(--c) 12%, transparent);
    transition: transform .15s, background .15s, border-color .15s; cursor: pointer;
  }
  button:hover { transform: scale(1.08); }
  button.on { border-color: var(--c); background: color-mix(in srgb, var(--c) 30%, transparent); }
</style>
