<script>
  // Toutes les icônes avec leur nom. Avec `onpick`, on en choisit une ; vide, elle redevient
  // automatique. Comme IconGrid sur le téléphone (lib/tout.dart).
  import { LOOKS } from './icones.js';
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  let { current = '', onpick = null } = $props();
</script>

{#snippet dedans(k)}
  {#if k}<Pastille {k} size={34} />{:else}<span class="auto"><Icone k="auto_awesome" /></span>{/if}
  <small>{k ? LOOKS[k].name : 'Automatique'}</small>
{/snippet}

<div class="grille" role="group" aria-label={onpick ? "Choisir l'icône" : 'Les icônes'}>
  {#each [...(onpick ? [''] : []), ...Object.keys(LOOKS)] as k}
    {#if onpick}
      <button type="button" class:on={current === k} aria-pressed={current === k} onclick={() => onpick(k)}>{@render dedans(k)}</button>
    {:else}<span>{@render dedans(k)}</span>{/if}
  {/each}
</div>

<style>
  .grille { display: grid; grid-template-columns: repeat(auto-fill, minmax(96px, 1fr)); gap: 4px; }
  .grille > * { display: flex; flex-direction: column; align-items: center; gap: 5px; padding: 8px 2px; border: none; border-radius: 14px;
                background: none; color: inherit; font: inherit; min-width: 0; }
  button { cursor: pointer; }
  button:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  button.on { background: color-mix(in srgb, var(--accent) 22%, transparent); }
  small { font-size: 11.5px; font-weight: 700; max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .auto { height: 34px; display: grid; place-items: center; font-size: 25px; color: var(--sub); }
</style>
