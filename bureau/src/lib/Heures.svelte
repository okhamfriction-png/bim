<script>
  // Les demi-heures de la journée, toutes sous les yeux : trois heures par rangée, de 6 h à 23 h 30, et un point sous
  // celles qui sont déjà prises. `plie` : là où l'heure n'est qu'un détail, elle tient sur une ligne qui s'ouvre d'un
  // clic. Même grille que HeureGrille (lib/huit.dart).
  import { untrack } from 'svelte';
  import Icone from './Icone.svelte';
  import { hm } from './store.svelte.js';
  let { value = $bindable(), prises = new Set(), plie = false } = $props();
  let ouvert = $state(untrack(() => !plie));
  // Posée au quart d'heure, ou avant 6 h : elle a sa place à elle en tête, et la garde si on en essaie une autre.
  const dehors = untrack(() => (value < 360 || value % 30 ? value : null));
  const heures = Array.from({ length: 36 }, (_, i) => 360 + i * 30);
  function choisir(h) {
    value = h;
    if (plie) ouvert = false;
  }
</script>

{#snippet une(h)}
  {@const prise = prises.has(h - (h % 30))}
  <button type="button" class:on={h === value} class:pleine={h % 60 === 0} aria-pressed={h === value}
    title={prise ? 'Déjà pris' : null} onclick={() => choisir(h)}>{hm(h)}<i class:prise></i></button>
{/snippet}

{#if plie}
  <button type="button" class="ligne" aria-expanded={ouvert} title="Changer l'heure" onclick={() => (ouvert = !ouvert)}>
    <span class="ic"><Icone k="schedule" /></span><b>À {hm(value)}</b><span class="bout" class:ouvert><Icone k="expand_more" /></span></button>
{/if}
{#if ouvert}
  <div class="heures">
    {#if dehors != null}<div class="dehors">{@render une(dehors)}</div>{/if}
    {#each heures as h (h)}{@render une(h)}{/each}
  </div>
{/if}

<style>
  .heures { display: grid; grid-template-columns: repeat(6, minmax(0, 1fr)); gap: 6px 5px; }
  .dehors { grid-column: 1 / -1; display: grid; grid-template-columns: subgrid; }
  .heures button { height: 44px; padding: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px;
           border: 1.5px solid var(--line); border-radius: 12px; background: none; font: inherit; font-size: 13px; font-weight: 700; line-height: 1.2; color: var(--sub); cursor: pointer; white-space: nowrap; }
  .heures button.pleine { font-size: 15px; font-weight: 900; color: var(--ink); }
  .heures button:hover { border-color: var(--sub); }
  .heures button.on { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
  i { width: 5px; height: 5px; border-radius: 50%; }
  i.prise { background: #f59e0b; }
  .on i.prise { background: var(--on-accent); }
  .ligne { width: 100%; height: 44px; padding: 0 12px; display: flex; align-items: center; gap: 9px; border: 1.5px solid var(--line); border-radius: 12px;
           background: none; font: inherit; font-size: 15px; text-align: left; color: var(--ink); cursor: pointer; }
  .ligne:hover { border-color: var(--sub); }
  .ligne b { flex: 1; font-weight: 900; }
  .ic { font-size: 19px; line-height: 1; color: var(--accent); }
  .bout { font-size: 20px; line-height: 1; color: var(--sub); transition: transform .15s; }
  .bout.ouvert { transform: rotate(180deg); }
</style>
