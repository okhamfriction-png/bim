<script>
  // L'écran Tout, côté bureau : l'agenda du jour, les rappels, les tâches, la santé des sept
  // derniers jours. Même ordre et mêmes couleurs que sur le téléphone (lib/tout.dart).
  import {
    app, ymd, dateOf, hm, dayItems, remindersNow, saveReminder, toggleReminder, removeReminder,
    todayTasks, waiting, doneThisWeek, isDone, toggleDone, toggleToday, repeats, repeatLabel,
    toggleSub, addTask,
  } from './store.svelte.js';
  import { TYPE_ORDER, TYPES, typeOf, typeName, typeIcon, typeColor, filledFields } from './types.js';
  import Note from './Note.svelte';
  import Sante7 from './Sante7.svelte';

  const now = $derived(new Date(app.now));
  const minutes = $derived(now.getHours() * 60 + now.getMinutes());
  const fmtDate = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const fmtShort = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });

  // Ce qu'on reconnaît dans le nom d'un bloc, pour son icône et sa couleur.
  const LOOKS = [
    [['réveil', 'reveil', 'lever', 'debout'], '⏰', '#f59e0b'],
    [['sport', 'muscu', 'course', 'marche', 'salle'], '🏋️', '#22c55e'],
    [['paris', 'train', 'trajet', 'rer', 'route'], '🚆', '#0ea5e9'],
    [['repas', 'manger', 'midi', 'dîner', 'diner'], '🍽️', '#ec4899'],
    [['coucher', 'dodo', 'nuit', 'sommeil'], '🌙', '#6366f1'],
    [['naël', 'nael', 'enfants', 'famille', 'école', 'ecole'], '👨‍👧', '#14b8a6'],
    [['lecture', 'lire'], '📖', '#8b5cf6'],
  ];
  function look(label) {
    const s = label.toLowerCase();
    for (const [words, icon, color] of LOOKS) if (words.some((w) => s.includes(w))) return [icon, color];
    return ['💼', '#3b82f6']; // tout le reste : ses créneaux de travail
  }

  const lines = $derived(dayItems(now));
  const late = $derived(remindersNow());
  const soon = $derived(
    (app.doc.schedule?.events ?? [])
      .filter((e) => e.rappel === true && !e.sante && !e.deleted && !e.done && e.date > ymd(now))
      .sort((a, b) => (a.date < b.date ? -1 : 1))
      .slice(0, 3),
  );
  let allLate = $state(false);
  const shownLate = $derived(allLate ? late : late.slice(0, 4));

  // Aujourd'hui : les appels, les tâches qui reviennent aujourd'hui, celles mises au jour.
  const today = $derived(todayTasks(now));
  const rest = $derived(waiting());
  const done = $derived(doneThisWeek().filter((t) => !today.includes(t)));
  let later = $state(false);
  let open = $state(null); // id de la tâche dépliée
  let legend = $state(false);

  let text = $state('');
  let type = $state('video');
  const HOMES = { video: 'Contenu', micro: 'Contenu', maxime: 'Contenu', admin: 'Mission', appel: 'Mission', rappel: 'Personnel' };
  function addIt() {
    const title = text.trim();
    if (!title) return;
    addTask(title, {
      domain: HOMES[type] ?? 'Personnel',
      pickedOn: ymd(now),
      meta: { type },
      call: type === 'appel',
    });
    text = '';
  }

  let rText = $state('');
  let rTime = $state('09:00');
  let rRepeat = $state('');
  function addReminder() {
    const label = rText.trim();
    if (!label) return;
    const [h, m] = rTime.split(':').map(Number);
    saveReminder(null, label, now, h * 60 + m, rRepeat);
    rText = '';
  }
</script>

<div class="scroll">
  <!-- 1. L'agenda du jour -->
  <section class="card">
    <div class="top"><b>🕒 {fmtDate.format(now)}</b><span class="count">{lines.length} créneau{lines.length > 1 ? 'x' : ''}</span></div>
    {#if !lines.length}<p class="vide">Rien de prévu aujourd'hui.</p>{/if}
    {#each lines as l}
      {@const [icon, color] = look(l.label)}
      {@const on = l.start <= minutes && minutes < l.end}
      <div class="row ag" class:on class:past={l.end <= minutes} style="--c: {color}">
        <span class="ico">{icon}</span>
        <span class="h">{hm(l.start)}</span>
        <span class="lbl">{l.label}</span>
      </div>
    {/each}
  </section>

  <!-- 2. Les rappels -->
  <section class="card">
    <div class="top"><b>🔔 Rappels</b>{#if late.length}<span class="count">{late.length}</span>{/if}</div>
    {#each shownLate as e (e.id)}
      <div class="row">
        <button class="check" style="--c: {typeColor('rappel')}" onclick={() => toggleReminder(e)} aria-label="Cocher">○</button>
        <span class="lbl">{e.label}</span>
        {#if e.repeat}<span class="rep" title="Revient {e.repeat === 'semaine' ? 'toutes les semaines' : e.repeat === 'mois' ? 'tous les mois' : 'tous les ans'}">↻</span>{/if}
        <span class="when" class:red={e.date !== ymd(now)}>{e.date === ymd(now) ? hm(e.start) : 'en retard'}</span>
        <button class="x" onclick={() => removeReminder(e)} aria-label="Supprimer">×</button>
      </div>
    {/each}
    {#if late.length > 4}
      <button class="fold" onclick={() => (allLate = !allLate)}>{allLate ? '▾ Moins' : `▸ Et ${late.length - 4} de plus`}</button>
    {/if}
    {#each soon as e (e.id)}
      <div class="row">
        <button class="check" style="--c: {typeColor('rappel')}" onclick={() => toggleReminder(e)} aria-label="Cocher">○</button>
        <span class="lbl">{e.label}</span>
        {#if e.repeat}<span class="rep">↻</span>{/if}
        <span class="when">{fmtShort.format(dateOf(e.date))}</span>
      </div>
    {/each}
    <div class="add">
      <input placeholder="Ajouter un rappel" bind:value={rText} onkeydown={(e) => e.key === 'Enter' && addReminder()} />
      <input class="time" type="time" bind:value={rTime} aria-label="Heure du rappel" />
      <select bind:value={rRepeat} aria-label="Quand il revient">
        <option value="">Une fois</option>
        <option value="semaine">Chaque semaine</option>
        <option value="mois">Chaque mois</option>
        <option value="an">Chaque année</option>
      </select>
      <button class="plus" onclick={addReminder} aria-label="Ajouter le rappel">+</button>
    </div>
  </section>

  <!-- 3. Les tâches du jour -->
  <section class="card">
    <button class="top" onclick={() => (legend = !legend)}>
      <b>✅ Tâches du jour</b><span class="count">{today.length} 🎨</span>
    </button>
    {#if legend}
      <div class="legend">
        {#each TYPE_ORDER as k}
          <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)} {typeName(k)}</span>
        {/each}
      </div>
    {/if}
    {#if today.length === 0}
      <p class="vide">Rien pour aujourd'hui. Prends-en une dans « Plus tard », ou dis à une tâche quand elle revient.</p>
    {/if}
    {#each [...today, ...done] as t (t.id)}
      {@const k = typeOf(t)}
      {@const fini = isDone(t)}
      <div class="row task" class:fini>
        <button class="check" style="--c: {typeColor(k)}" onclick={() => toggleDone(t)}
          aria-label={fini ? 'Rouvrir' : 'Terminer'}>{fini ? '●' : '○'}</button>
        <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
          <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
          <span class="lbl">{t.title}</span>
          {#if repeats(t)}<span class="when" title="Elle revient {repeatLabel(t)}">↻</span>{/if}
          {#if (t.subs ?? []).length}<span class="when">{(t.subs ?? []).filter((s) => s.done).length}/{(t.subs ?? []).length}</span>{/if}
        </button>
      </div>
      {#if open === t.id}
        <div class="body">
          <span class="type" style="color: {typeColor(k)}">{typeName(k)}{#if repeats(t)} · revient {repeatLabel(t)}{/if}</span>
          {#each filledFields(t) as [key, label]}
            <h4>{label}</h4>
            <Note text={String(t.meta[key])} />
          {/each}
          {#if t.note}<Note text={t.note} />{/if}
          {#each (t.subs ?? []) as s}
            <button class="sub" onclick={() => toggleSub(t, s)}>{s.done ? '☑' : '☐'} {s.title}</button>
          {/each}
          {#each t.links ?? [] as u}<a class="link" href={u} target="_blank" rel="noreferrer">{u}</a>{/each}
        </div>
      {/if}
    {/each}
    <div class="add">
      <input placeholder="Ajouter une tâche" bind:value={text} onkeydown={(e) => e.key === 'Enter' && addIt()} />
      <button class="plus" onclick={addIt} aria-label="Ajouter la tâche">+</button>
    </div>
    <div class="types">
      {#each TYPE_ORDER as k}
        <button class="pick" class:on={type === k} style="--c: {typeColor(k)}" onclick={() => (type = k)}>
          <span class="dot" style="--c: {typeColor(k)}">{TYPES[k].icon}</span>
          <small>{TYPES[k].short}</small>
        </button>
      {/each}
    </div>
    {#if rest.length}
      <button class="fold" onclick={() => (later = !later)}>{later ? '▾' : '▸'} Plus tard · {rest.length}</button>
      {#if later || today.length === 0}
        {#each rest as t (t.id)}
          {@const k = typeOf(t)}
          <div class="row task">
            <button class="check" style="--c: {typeColor(k)}" onclick={() => toggleDone(t)} aria-label="Terminer">○</button>
            <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
              <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
              <span class="lbl">{t.title}</span>
            </button>
            <button class="when day" title="À faire aujourd'hui" onclick={() => toggleToday(t)} aria-label="À faire aujourd'hui">📅</button>
          </div>
          {#if open === t.id}
            <div class="body">
              <span class="type" style="color: {typeColor(k)}">{typeName(k)}</span>
              {#if t.note}<Note text={t.note} />{/if}
            </div>
          {/if}
        {/each}
      {/if}
    {/if}
  </section>

  <!-- 4. La santé des sept derniers jours -->
  <Sante7 />
</div>

<style>
  .scroll { overflow: auto; padding: 4px 10px 20px; display: flex; flex-direction: column; gap: 12px; }
  .card { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; background: var(--card); flex: none; }
  .top { width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 10px;
         padding: 10px 14px; background: var(--soft); text-align: left; border: none; font: inherit; }
  .count { font-weight: 800; color: var(--sub); white-space: nowrap; }
  .vide { padding: 14px; color: var(--sub); margin: 0; }
  .row { display: flex; align-items: center; gap: 8px; padding: 4px 12px; border-top: 1px solid var(--line); }
  .row.ag { padding: 9px 12px; }
  .row.ag .ico { font-size: 18px; width: 26px; text-align: center; }
  .row.ag .h { width: 62px; font-weight: 800; color: var(--sub); }
  .row.ag.on { background: color-mix(in srgb, var(--c) 13%, transparent); box-shadow: inset 3px 0 0 var(--c); }
  .row.ag.on .lbl, .row.ag.on .h { color: var(--ink); font-weight: 900; }
  .row.ag.past .lbl, .row.ag.past .h { color: var(--sub); }
  .lbl { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 600; }
  .when { font-size: 12.5px; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .when.red { color: var(--p0); }
  .rep { color: var(--sub); }
  .check { width: 28px; height: 28px; border-radius: 50%; border: none; background: none; color: var(--c);
           font-size: 20px; line-height: 1; cursor: pointer; flex: none; }
  .x { border: none; background: none; color: var(--sub); font-size: 18px; cursor: pointer; opacity: .5; }
  .x:hover { opacity: 1; }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; background: none; border: none;
          font: inherit; color: inherit; text-align: left; cursor: pointer; padding: 5px 0; }
  .dot { width: 28px; height: 28px; border-radius: 50%; border: 2px solid var(--c); display: inline-flex;
         align-items: center; justify-content: center; font-size: 13px; flex: none;
         background: color-mix(in srgb, var(--c) 10%, transparent); }
  .task.fini .lbl { text-decoration: line-through; color: var(--sub); }
  .body { padding: 2px 14px 12px 60px; border-top: 1px solid var(--line); }
  .body .type { font-size: 12.5px; font-weight: 900; }
  .body h4 { margin: 10px 0 2px; font-size: 11px; letter-spacing: .6px; text-transform: uppercase; color: var(--sub); }
  .sub { display: block; background: none; border: none; font: inherit; color: inherit; cursor: pointer; padding: 3px 0; }
  .link { display: block; font-size: 13px; color: var(--sub); overflow: hidden; text-overflow: ellipsis; }
  .add { display: flex; align-items: center; gap: 8px; padding: 8px 12px; border-top: 1px solid var(--line); }
  .add input { flex: 1; min-width: 0; background: none; border: none; font: inherit; color: inherit; padding: 6px 0; }
  .add input:focus { outline: none; }
  .add .time { flex: none; width: 92px; color: var(--sub); }
  .add select { background: none; border: 1px solid var(--line); border-radius: 8px; color: var(--sub); font: inherit; padding: 4px 6px; }
  .plus { width: 30px; height: 30px; border-radius: 50%; border: none; background: var(--accent); color: #1c1917;
          font-size: 20px; line-height: 1; cursor: pointer; flex: none; }
  .types { display: flex; gap: 4px; padding: 6px 12px 12px; }
  .pick { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 3px; background: none;
          border: none; cursor: pointer; opacity: .45; color: var(--sub); font: inherit; }
  .pick.on { opacity: 1; color: var(--c); font-weight: 800; }
  .pick small { font-size: 10.5px; font-weight: 800; }
  .legend { display: flex; flex-wrap: wrap; gap: 8px; padding: 10px 14px; border-top: 1px solid var(--line); }
  .legend .dot { width: auto; height: auto; border-radius: 999px; padding: 3px 10px; font-size: 12.5px; font-weight: 700; }
  .vide {
    margin: 0;
    padding: 12px 14px;
    color: var(--sub);
    font-size: 13.5px;
    line-height: 1.45;
  }
  .day {
    background: none;
    border: 0;
    cursor: pointer;
    padding: 0 6px;
  }
  .fold { width: 100%; text-align: left; background: none; border: none; border-top: 1px solid var(--line);
          font: inherit; font-weight: 800; color: var(--sub); padding: 10px 14px; cursor: pointer; }
</style>
