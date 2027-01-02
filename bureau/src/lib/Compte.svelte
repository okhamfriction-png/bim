<script>
  // Cocher une tâche qui compte : on ne dit pas « fait », on dit combien. Le nombre est gardé
  // jour par jour, et c'est lui que lisent les KPI.
  import { app, ymd, countAsk, countGoal, countOn, setCount, isDone } from './store.svelte.js';
  import { blankDaily, subsOn } from './jours.js';
  import { taskColor, typeOf } from './types.js';

  // `done` : appelé quand ce compte vient de finir la tâche du jour (elle quitte le To do),
  // avec le compte d'avant, pour pouvoir revenir dessus.
  // `n0` : ce qu'on propose d'office, le nombre d'idées qu'on vient de cocher.
  let { task, day, close, n0 = 0, beforeSave = () => true, done = () => {} } = $props();
  // Avec des sous-tâches (les vidéos du jour), le compte ne dépasse pas leur nombre : il dit
  // combien on en coche, aujourd'hui comme un jour passé.
  const past = ymd(day) !== ymd(new Date(app.now));
  const limit = !past ? (task.subs ?? []).length : blankDaily(task) ? subsOn(task, day).length : 0;
  // Ouvert pour cocher : on part de 1, pas de zéro, et d'une de plus si des sous-tâches le sont.
  let n = $state(limit && !past ? Math.min(limit, countOn(task, day) + 1) : countOn(task, day) || n0 || 1);
  const c = taskColor(task);
  const goal = countGoal(task);
  // Les raccourcis : jusqu'à 50 pour le micro-trottoir, où l'on aborde beaucoup de monde ;
  // jusqu'à 10 pour le reste ; de 1 au nombre de sous-tâches quand il y en a peu.
  const base = limit && limit <= 6 ? Array.from({ length: limit }, (_, i) => i + 1)
    : (typeOf(task) === 'micro' ? [1, 5, 10, 20, 50] : [1, 2, 5, 10]).filter((v) => !limit || v < limit);
  const quick = [...new Set([...base, ...(goal ? [goal] : [])])].sort((a, b) => a - b);

  function save() {
    const was = isDone(task, day);
    const before = countOn(task, day);
    if (!beforeSave(task,n)) { close(); return; }
    setCount(task, n, day);
    if (!was && isDone(task, day) && ymd(day) === ymd(new Date(app.now))) done(task, before);
    close();
  }
</script>

<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Combien ?">
  <h3>{task.title}</h3>
  <p class="muted">{countAsk(task)} ?{limit ? ` (sur ${limit})` : goal ? ` (objectif : ${goal})` : ''}</p>
  <div class="big" style="--c: {c}">
    <button onclick={() => (n = Math.max(0, n - 1))} aria-label="Un de moins">−</button>
    <b class:zero={n === 0}>{n}</b>
    <button onclick={() => (n = limit ? Math.min(limit, n + 1) : n + 1)} aria-label="Un de plus">+</button>
  </div>
  <div class="quick">
    {#each quick as v}
      <button class:on={n === v} style="--c: {c}" onclick={() => (n = v)}>{v}</button>
    {/each}
  </div>
  <div class="actions">
    <button class="btn" onclick={close}>Annuler</button>
    <span class="grow"></span>
    <button class="btn primary" onclick={save}>Enregistrer</button>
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
