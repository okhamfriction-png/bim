<script>
  // L'historique : tout ce qui a quitté le To do, jour par jour, le plus récent en haut. La
  // tâche, ce qu'il y a compté, et les points de la journée. Un clic sur la coche revient
  // dessus : la tâche simple retourne dans le To do, celle qui compte rouvre son compte.
  // Même fenêtre que sur le téléphone (HistorySheet, lib/tout.dart).
  import { app, ymd, dateOf, addDays, history, counts, countSay, repeats, toggleDone, reopen } from './store.svelte.js';
  import { typeOf, typeIcon, typeColor } from './types.js';
  import Compte from './Compte.svelte';

  let { close } = $props();
  let counting = $state(null); // { task, day } : le compte d'un jour qu'on corrige

  const now = $derived(new Date(app.now));
  const days = $derived.by(() => {
    const out = new Map();
    for (const e of history()) {
      if (!out.has(e.day)) out.set(e.day, []);
      out.get(e.day).push(e);
    }
    return [...out];
  });
  const say = (d) =>
    d === ymd(now) ? "Aujourd'hui"
      : d === ymd(addDays(now, -1)) ? 'Hier'
        : dateOf(d).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' })
          .replace(/^./, (c) => c.toUpperCase());

  function undo(e) {
    const t = e.task;
    if (counts(t)) counting = { task: t, day: dateOf(e.day) };
    else if (repeats(t)) toggleDone(t, dateOf(e.day));
    else reopen(t);
  }
</script>

<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Historique">
  <div class="head">
    <h3>🕘 Historique</h3>
    <button class="x" onclick={close} aria-label="Fermer">✕</button>
  </div>
  {#if !days.length}
    <p class="vide">Ce que tu coches arrive ici.</p>
  {:else}
    <div class="list">
      {#each days as [d, rows] (d)}
        <div class="day">
          <b>{say(d)}</b>
          <span class="pts">{rows.reduce((a, e) => a + e.points, 0)} <i aria-hidden="true">🏀</i></span>
        </div>
        {#each rows as e (e.task.id + e.day)}
          {@const k = typeOf(e.task)}
          <div class="row">
            <button class="check" onclick={() => undo(e)}
              title={counts(e.task) ? 'Modifier le compte' : 'Remettre à faire'}
              aria-label="{counts(e.task) ? 'Modifier le compte de' : 'Remettre à faire'} {e.task.title}">●</button>
            <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
            <span class="lbl">{e.task.title}</span>
            {#if e.count > 0}<span class="when">{countSay(e.task, e.count)}</span>{/if}
          </div>
        {/each}
      {/each}
    </div>
  {/if}
</div>

{#if counting}
  <Compte task={counting.task} day={counting.day} close={() => (counting = null)} />
{/if}

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 8; }
  .panel {
    position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 9;
    width: min(520px, 94vw); max-height: 82vh; background: var(--card); border: 1px solid var(--line);
    border-radius: 18px; padding: 16px 16px 12px; display: flex; flex-direction: column;
  }
  .head { display: flex; align-items: center; justify-content: space-between; padding: 0 4px 6px; }
  h3 { margin: 0; font-size: 17px; }
  .x { border: none; background: none; font-size: 16px; color: var(--sub); cursor: pointer; padding: 4px 8px; }
  .vide { color: var(--sub); margin: 6px 4px 12px; }
  .list { overflow: auto; }
  .day { display: flex; justify-content: space-between; align-items: center; padding: 12px 6px 4px;
         font-size: 13px; color: var(--sub); }
  .day b { font-weight: 900; }
  .pts { font-weight: 900; color: var(--ok); white-space: nowrap; }
  .pts i { font-style: normal; }
  .row { display: flex; align-items: center; gap: 9px; padding: 5px 4px; }
  .check { border: none; background: none; font-size: 20px; line-height: 1; color: var(--ok); cursor: pointer; padding: 2px 4px; }
  .dot { width: 28px; height: 28px; border-radius: 50%; display: grid; place-items: center; flex: none; font-size: 14px;
         border: 1.5px solid var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); }
  .lbl { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 700; }
  .when { font-size: 12.5px; font-weight: 800; color: var(--sub); white-space: nowrap; }
</style>
