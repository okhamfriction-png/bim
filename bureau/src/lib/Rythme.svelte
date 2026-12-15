<script>
  // Quand un rappel revient : une fois, certains jours de la semaine (un ou plusieurs), ou un
  // jour du mois. Le même choix que sur le téléphone (RepeatPicker, lib/rappels.dart).
  import { isoDay } from './store.svelte.js';

  let { repeat = $bindable(''), days = $bindable([]), dom = $bindable(0), from = new Date() } = $props();
  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const NAMES = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

  function pick(r) {
    repeat = r;
    if (r === 'semaine' && !days.length) days = [isoDay(from)];
    if (r === 'mois' && !dom) dom = from.getDate();
  }
  function flip(d) {
    const has = days.includes(d);
    if (has && days.length === 1) return; // il en faut au moins un
    days = has ? days.filter((x) => x !== d) : [...days, d].sort((a, b) => a - b);
  }
  const clamp = () => (dom = Math.min(31, Math.max(1, Math.round(Number(dom)) || 1)));
</script>

<div class="rythme">
  <div class="seg">
    <button type="button" class:on={repeat === ''} onclick={() => pick('')}>Une fois</button>
    <button type="button" class:on={repeat === 'semaine'} onclick={() => pick('semaine')}>Chaque semaine</button>
    <button type="button" class:on={repeat === 'mois'} onclick={() => pick('mois')}>Chaque mois</button>
    {#if repeat === 'an'}<button type="button" class="on">Chaque année</button>{/if}
  </div>
  {#if repeat === 'semaine'}
    <div class="days" role="group" aria-label="Jours de la semaine">
      {#each LETTERS as l, i}
        <button type="button" class:on={days.includes(i + 1)} title={NAMES[i]} aria-label={NAMES[i]}
          aria-pressed={days.includes(i + 1)} onclick={() => flip(i + 1)}>{l}</button>
      {/each}
    </div>
  {:else if repeat === 'mois'}
    <label class="dom">Le <input type="number" min="1" max="31" bind:value={dom} onchange={clamp} aria-label="Jour du mois" /> du mois</label>
  {/if}
</div>

<style>
  .rythme { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 14px; }
  .seg { display: flex; gap: 6px; flex-wrap: wrap; }
  .seg button { border: 1.5px solid var(--line); border-radius: 99px; padding: 5px 12px; font-size: 13px;
                font-weight: 700; color: var(--sub); }
  .seg button.on { border-color: var(--accent); color: var(--ink);
                   background: color-mix(in srgb, var(--accent) 18%, transparent); }
  .days { display: flex; gap: 5px; }
  .days button { width: 30px; height: 30px; border-radius: 50%; border: 1.5px solid var(--line);
                 font-size: 12.5px; font-weight: 800; color: var(--sub); }
  .days button.on { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
  .dom { display: inline-flex; align-items: center; gap: 7px; font-size: 13.5px; font-weight: 700; color: var(--sub); }
  .dom input { width: 62px; padding: 4px 8px; text-align: center; font-weight: 800; color: var(--ink); }
</style>
