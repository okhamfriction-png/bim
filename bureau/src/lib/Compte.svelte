<script>
  // Cocher une tâche qui compte : on ne dit pas « fait », on dit combien. Le nombre et ce
  // qu'on en retient sont gardés jour par jour, et c'est eux que lisent les KPI.
  import { countUnit, countGoal, countOn, noteOn, setCount, countsSubs, subsDoneOn, setDayNote } from './store.svelte.js';
  import { typeColor, typeOf } from './types.js';

  let { task, day, close } = $props();
  // Une tâche qui compte ses sous-tâches ne demande pas de nombre : il se lit sur ses cases.
  const bySubs = countsSubs(task);
  let n = $state(bySubs ? subsDoneOn(task, day) : countOn(task, day));
  let note = $state(noteOn(task, day));
  const c = typeColor(typeOf(task));
  const goal = countGoal(task);
  const quick = [...new Set([0, 1, 5, 10, ...(goal ? [goal] : []), 20, 50])].sort((a, b) => a - b);

  function save(value = n) {
    if (bySubs) setDayNote(task, note, day);
    else setCount(task, value, day, note);
    close();
  }
</script>

<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Combien ?">
  <h3>{task.title}</h3>
  {#if bySubs}
    <p class="muted">{n} {countUnit(task)} sur {goal} aujourd'hui. Le compte suit les cases cochées dans la tâche.</p>
  {:else}
    <p class="muted">Combien de {countUnit(task)} ?{goal ? ` (objectif : ${goal})` : ''}</p>
    <div class="big" style="--c: {c}">
      <button onclick={() => (n = Math.max(0, n - 1))} aria-label="Un de moins">−</button>
      <b class:zero={n === 0}>{n}</b>
      <button onclick={() => (n += 1)} aria-label="Un de plus">+</button>
    </div>
    <div class="quick">
      {#each quick as v}
        <button class:on={n === v} style="--c: {c}" onclick={() => (n = v)}>{v}</button>
      {/each}
    </div>
  {/if}
  <h4>Ce qui s'est passé</h4>
  <textarea rows="3" bind:value={note} placeholder="Ce qui a marché, ce qui a raté (facultatif)"></textarea>
  <div class="actions">
    {#if !bySubs}<button class="btn" onclick={() => save(0)}>Rien fait</button>{/if}
    <span class="grow"></span>
    <button class="btn" onclick={close}>Annuler</button>
    <button class="btn primary" onclick={() => save()}>Enregistrer</button>
  </div>
</div>

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 10; }
  .panel {
    position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 11;
    width: min(400px, 94vw); background: var(--card); border: 1px solid var(--line);
    border-radius: 18px; padding: 20px; display: flex; flex-direction: column; gap: 6px;
  }
  h3 { margin: 0; font-size: 17px; }
  h4 { margin: 14px 0 4px; font-size: 11px; letter-spacing: .6px; text-transform: uppercase; color: var(--sub); }
  p { margin: 0; }
  .big { display: flex; align-items: center; justify-content: center; gap: 14px; margin: 14px 0 6px; }
  .big b { min-width: 96px; text-align: center; font-size: 44px; line-height: 1; color: var(--c); }
  .big b.zero { color: var(--sub); }
  .big button { width: 42px; height: 42px; border-radius: 50%; border: 1.5px solid var(--line);
                font-size: 22px; line-height: 1; color: var(--c); background: none; cursor: pointer; }
  .quick { display: flex; flex-wrap: wrap; gap: 6px; }
  .quick button { border: 1.5px solid var(--line); border-radius: 99px; padding: 4px 12px;
                  font-weight: 700; font-size: 13px; }
  .quick button.on { border-color: var(--c); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .actions { display: flex; gap: 8px; margin-top: 16px; }
  .grow { flex: 1; }
</style>
