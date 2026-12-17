<script>
  // Ajouter : les icônes qui flottent en bas à droite de l'ordre du jour, une pour une tâche, une
  // pour un rappel, et une pour un événement Google quand le Mac a le droit d'en écrire. Chacune
  // ouvre sa saisie. Comme sur le téléphone (lib/ajout.dart).
  import { typeColor } from './types.js';
  import { writable, colorOf } from './google.svelte.js';
  import Edition from './Edition.svelte';
  import Rappel from './Rappel.svelte';
  import Saisie from './Saisie.svelte';

  let { said = () => {}, edit = () => {} } = $props();
  let open = $state(''); // '' | 'tache' | 'rappel' | 'evenement'
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && (open = '')} />

<div class="fab">
  {#if writable().length}
    <button style="--c: {colorOf(writable()[0].id)}" onclick={() => (open = 'evenement')} title="Nouvel événement" aria-label="Nouvel événement">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 10V6.5A1.5 1.5 0 0 0 18.5 5h-13A1.5 1.5 0 0 0 4 6.5v12A1.5 1.5 0 0 0 5.5 20H12M4 10h16M8 3v4M16 3v4M18 14.5v6M15 17.5h6" /></svg>
    </button>
  {/if}
  <button style="--c: {typeColor('rappel')}" onclick={() => (open = 'rappel')} title="Nouveau rappel" aria-label="Nouveau rappel">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 9a6 6 0 1 0-12 0c0 6-2.5 7.5-2.5 7.5h17S18 15 18 9M10.3 20.5a2 2 0 0 0 3.4 0M12 7v5M9.5 9.5h5" /></svg>
  </button>
  <button style="--c: var(--accent)" onclick={() => (open = 'tache')} title="Nouvelle tâche" aria-label="Nouvelle tâche">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.5 10.5A8.7 8.7 0 1 1 15 4M8 11.5l3.2 3.2L20 6M18.5 15v6M15.5 18h6" /></svg>
  </button>
</div>

{#if open === 'rappel'}
  <Rappel close={() => (open = '')} done={said} />
{:else if open === 'evenement'}
  <Edition close={() => (open = '')} {said} />
{:else if open === 'tache'}
  <Saisie close={() => (open = '')} {said} {edit} />
{/if}

<style>
  .fab { position: fixed; right: 34px; bottom: 26px; z-index: 5; display: flex; flex-direction: column; gap: 10px; }
  .fab button { width: 48px; height: 48px; border-radius: 50%; display: grid; place-items: center; cursor: pointer;
                border: 2px solid var(--c); color: var(--c); background: var(--card);
                box-shadow: 0 6px 20px rgba(0, 0, 0, .28); transition: transform .12s; }
  .fab button:hover { transform: translateY(-2px); }
  .fab svg { width: 24px; height: 24px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
</style>
