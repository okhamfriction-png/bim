<script>
  // Ajouter : le « + » en couleur à droite des quatre vues (dans App.svelte) ouvre ici, au-dessus
  // de lui, une icône pour une tâche, une pour un rappel, et une pour un événement Google quand le
  // Mac a le droit d'en écrire. Chacune ouvre sa saisie. Comme sur le téléphone (lib/ajout.dart).
  import { fade } from 'svelte/transition';
  import { typeColor } from './types.js';
  import { writable, colorOf } from './google.svelte.js';
  import { doux, rise, sink } from './motion.js';
  import Edition from './Edition.svelte';
  import Rappel from './Rappel.svelte';
  import Saisie from './Saisie.svelte';

  // anchor : le « + » ; menu : le choix ouvert.
  let { said = () => {}, edit = () => {}, anchor = null, menu = $bindable(false) } = $props();
  let open = $state(''); // '' | 'tache' | 'rappel' | 'evenement'
  let at = $state(null); // où est le « + » : son milieu, et sa distance au bas de la fenêtre
  $effect(() => {
    if (!menu || !anchor) return;
    const place = () => {
      const r = anchor.getBoundingClientRect();
      at = { x: r.left + r.width / 2, y: innerHeight - r.top };
    };
    place();
    addEventListener('resize', place);
    return () => removeEventListener('resize', place);
  });
  // Du plus proche du « + » au plus loin.
  const items = $derived([
    { k: 'tache', tip: 'Nouvelle tâche', c: 'var(--accent)',
      d: 'M20.5 10.5A8.7 8.7 0 1 1 15 4M8 11.5l3.2 3.2L20 6M18.5 15v6M15.5 18h6' },
    { k: 'rappel', tip: 'Nouveau rappel', c: typeColor('rappel'),
      d: 'M18 9a6 6 0 1 0-12 0c0 6-2.5 7.5-2.5 7.5h17S18 15 18 9M10.3 20.5a2 2 0 0 0 3.4 0M12 7v5M9.5 9.5h5' },
    ...(writable().length ? [{ k: 'evenement', tip: 'Nouvel événement', c: colorOf(writable()[0].id),
      d: 'M20 10V6.5A1.5 1.5 0 0 0 18.5 5h-13A1.5 1.5 0 0 0 4 6.5v12A1.5 1.5 0 0 0 5.5 20H12M4 10h16M8 3v4M16 3v4M18 14.5v6M15 17.5h6' }] : []),
  ]);
  function pick(k) {
    menu = false;
    open = k;
  }
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && (open ? (open = '') : (menu = false))} />

{#if menu && at}
  <!-- Un voile léger et flou : l'écran reste là, juste en retrait. Le toucher referme. -->
  <div class="veil" transition:fade={{ duration: doux(200) }} onclick={() => (menu = false)} role="presentation"></div>
  <div class="choice" style="left: {at.x}px; bottom: {at.y + 12}px">
    {#each items as it, i (it.k)}
      <button style="--c: {it.c}" onclick={() => pick(it.k)} title={it.tip} aria-label={it.tip}
        in:rise={{ i, from: 62 + 60 * i }} out:sink={{ from: 62 + 60 * i }}>
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d={it.d} /></svg>
      </button>
    {/each}
  </div>
{/if}

{#if open === 'rappel'}
  <Rappel close={() => (open = '')} done={said} />
{:else if open === 'evenement'}
  <Edition close={() => (open = '')} {said} />
{:else if open === 'tache'}
  <Saisie close={() => (open = '')} {said} {edit} />
{/if}

<style>
  .veil { position: fixed; inset: 0; z-index: 4; background: rgba(0, 0, 0, .18);
          backdrop-filter: blur(3px); -webkit-backdrop-filter: blur(3px); }
  .choice { position: fixed; z-index: 6; transform: translateX(-50%); display: flex; flex-direction: column-reverse; gap: 12px; }
  .choice button { width: 48px; height: 48px; border-radius: 50%; display: grid; place-items: center; cursor: pointer;
                   border: 2px solid var(--c); color: var(--c); background: var(--card);
                   box-shadow: 0 6px 20px rgba(0, 0, 0, .28); }
  .choice button:hover { filter: brightness(1.06); }
  .choice svg { width: 24px; height: 24px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
</style>
