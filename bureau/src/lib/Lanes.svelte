<script>
  import { PRIO, LANES, app, place, addTask, lanePoints, sectionOf, setSection, saveUi } from './store.svelte.js';
  import Task from './Task.svelte';

  // `sprint` : lundi du sprint, ou null pour les tâches hors sprint.
  // `sections` : regroupe en En cours / À faire / Terminé (page Sprint et onglet Tout).
  let { tasks, sprint, adder = true, sections = false } = $props();

  // ---- Sections façon kanban : l'état déplié de chacune est gardé dans les réglages. ----
  const SECTIONS = [
    ['doing', 'En cours'],
    ['todo', 'À faire'],
    ['done', 'Terminé'],
  ];
  const stateOf = sectionOf;
  // Par défaut : « En cours » seule dépliée.
  const shown = (k) => (app.ui.sections ?? {})[k] ?? k === 'doing';
  function toggleSection(k) {
    app.ui.sections = { ...(app.ui.sections ?? {}), [k]: !shown(k) };
    saveUi();
  }
  const groups = $derived(
    sections
      ? SECTIONS.map(([key, name]) => ({ key, name, list: tasks.filter((t) => stateOf(t) === key) }))
      : [{ key: null, name: '', list: tasks }],
  );
  let over = $state(-1);
  let overSec = $state(null);
  let mark = $state(null); // où la tâche glissée tomberait : { id, after }
  let title = $state('');
  let prio = $state(2);

  const lane = (i) => tasks.filter((t) => t.priority === i);

  // Moitié haute d'une ligne : avant elle ; moitié basse : après.
  function hover(e, t) {
    e.preventDefault();
    const r = e.currentTarget.getBoundingClientRect();
    mark = { id: t.id, after: e.clientY > r.top + r.height / 2 };
  }
  function dropOn(e, i, t, sec) {
    const after = mark?.id === t.id && mark.after;
    const l = lane(i);
    drop(e, i, after ? (l[l.indexOf(t) + 1] ?? null) : t, sec);
  }
  const dragged = (e) => app.doc.tasks.find((x) => x.id === e.dataTransfer.getData('text/bim-task'));
  function drop(e, i, before, sec) {
    e.preventDefault();
    e.stopPropagation();
    over = -1;
    mark = null;
    const t = dragged(e);
    if (!t) return;
    // « Terminé » ne se donne pas à la main : il faut cocher les sous-tâches.
    if (sec === 'done' && stateOf(t) !== 'done') return;
    if (sec && sec !== stateOf(t)) setSection(t, sec);
    if (t !== before) place(t, i, sprint, before, lane(i));
  }
  // Déposer sur l'en-tête d'une section : la tâche y passe, sa priorité ne bouge pas.
  function dropSec(e, key) {
    e.preventDefault();
    e.stopPropagation();
    overSec = null;
    over = -1;
    mark = null;
    const t = dragged(e);
    if (t) setSection(t, key);
  }
  function submit(e) {
    e.preventDefault();
    addTask(title, { priority: prio, sprint });
    title = '';
  }
</script>

{#if adder}
  <form class="adder" onsubmit={submit}>
    <input placeholder="Ajouter une tâche" bind:value={title} />
    <select bind:value={prio} aria-label="Priorité">
      {#each PRIO as p, i}<option value={i}>{p}</option>{/each}
    </select>
  </form>
{/if}
{#each groups as g (g.key ?? 'tout')}
  {#if g.key}
    <button
      class="sec"
      class:overs={overSec === g.key}
      onclick={() => toggleSection(g.key)}
      aria-expanded={shown(g.key)}
      ondragover={(e) => { if (g.key !== 'done') { e.preventDefault(); overSec = g.key; } }}
      ondragleave={() => (overSec = null)}
      ondrop={(e) => g.key !== 'done' && dropSec(e, g.key)}
    >
      <span class="chev">{shown(g.key) ? '▾' : '▸'}</span>
      <b>{g.name}</b>
      <span class="sn">({g.list.length})</span>
    </button>
  {/if}
  {#if !g.key || shown(g.key)}
    {#each PRIO as p, i}
      {@const rows = g.key ? g.list.filter((t) => t.priority === i) : lane(i)}
      {#if !g.key || rows.length}
        <section
          class="lane"
          class:over={over === i}
          role="list"
          ondragover={(e) => { e.preventDefault(); over = i; }}
          ondragleave={() => { over = -1; mark = null; }}
          ondrop={(e) => drop(e, i, null, g.key)}
        >
          <header style="--c: var(--p{i})">
            <span class="chip" style="background: var(--p{i})">{p}</span>
            <span class="name">{LANES[i]}</span>
            <span class="n">{rows.length ? lanePoints(rows) : 'vide'}</span>
          </header>
          {#each rows as t (t.id)}
            <div
              role="presentation"
              class="slot"
              class:before={mark?.id === t.id && !mark.after}
              class:after={mark?.id === t.id && mark.after}
              ondragover={(e) => hover(e, t)}
              ondrop={(e) => dropOn(e, i, t, g.key)}
            >
              <Task {t} />
            </div>
          {/each}
        </section>
      {/if}
    {/each}
  {/if}
{/each}

<style>
  .sec {
    width: 100%; display: flex; align-items: center; gap: 8px; padding: 9px 12px; text-align: left;
    border-top: 1px solid var(--line); background: var(--soft); font-size: 14px;
  }
  .sec .chev { width: 12px; color: var(--sub); }
  .sec.overs { outline: 2px solid var(--accent); outline-offset: -2px; }
  .sec .sn { color: var(--sub); font-weight: 700; }
  .adder { display: flex; gap: 8px; padding: 10px 12px; border-top: 1px solid var(--line); }
  .adder select { width: 70px; }
  .lane.over header { outline: 2px solid var(--accent); outline-offset: -2px; }
  header {
    display: flex; align-items: center; gap: 9px; padding: 5px 12px;
    border-top: 1px solid var(--line);
    background: color-mix(in srgb, var(--c) 10%, var(--soft));
  }
  .slot { position: relative; }
  .slot.before::before, .slot.after::after {
    content: ''; position: absolute; left: 0; right: 0; height: 3px; background: var(--accent); z-index: 2;
  }
  .slot.before::before { top: -1px; }
  .slot.after::after { bottom: -2px; }
  .name { flex: 1; font-size: 12.5px; font-weight: 800; color: var(--sub); }
  .n { font-size: 12.5px; font-weight: 700; color: var(--sub); }
</style>
