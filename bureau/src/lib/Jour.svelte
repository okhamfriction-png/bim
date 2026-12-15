<script>
  // L'écran Tout, côté bureau : la date et l'agenda du jour, puis la journée (rappels et
  // tâches dans une seule liste, les deux boutons d'ajout en bas), puis la santé repliée sur
  // la journée. Même ordre et mêmes couleurs que sur le téléphone (lib/tout.dart).
  import {
    app, ymd, dateOf, hm, dayItems, remindersNow, saveReminder, toggleReminder, removeReminder,
    todayTasks, waiting, doneThisWeek, isDone, toggleDone, toggleToday, repeats, repeatLabel,
    toggleSub, addTask, counts, countUnit, countGoal, countOn, noteOn, runs, deadlineLabel,
    daysLeft, dueOn, doneDay, record, addDays, mondayOf, textsFrom, hasScript,
    countsSubs, subDone, subsDoneOn, tickAllSubs,
  } from './store.svelte.js';
  import Compte from './Compte.svelte';
  import { TYPE_ORDER, TYPES, TYPE_FIELDS, typeOf, typeName, typeIcon, typeColor, filledFields } from './types.js';
  import Textes from './Textes.svelte';
  import Task from './Task.svelte';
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
      .sort((a, b) => (a.date < b.date ? -1 : 1)),
  );
  let allLate = $state(false);
  let soonOpen = $state(false); // déplie les rappels des jours suivants
  let rhythm = $state(false); // déplie les tâches qui reviennent un autre jour
  let adding = $state(''); // '' | 'tache' | 'rappel' : la saisie ouverte en bas
  let counting = $state(null); // la tâche dont on saisit le compte du jour
  let openSubs = $state(new Set()); // les sous-tâches dont le texte est déplié
  // Tout se remplit à la main : `writing` nomme les textes en cours d'écriture (ceux d'une
  // tâche, « id| », ou d'une sous-tâche, « id|titre »), `editing` la tâche dont on ouvre la fiche.
  let writing = $state('');
  let editing = $state(null);
  /** La tâche porte-t-elle ses propres textes à écrire ? Une vidéo à sous-tâches, non :
   *  chaque vidéo a les siens. */
  const ownWrite = (t, k) =>
    (hasScript(k) && (!(t.subs ?? []).length || k !== 'video' || textsFrom(t.meta, k).any)) || k in TYPE_FIELDS;
  function wrote(key, saved) {
    writing = '';
    if (saved && key && !openSubs.has(key)) openSubs = new Set([...openSubs, key]);
  }
  let copied = $state('');
  // « Copié » ne s'affiche que si le texte est vraiment parti dans le presse-papiers : le
  // navigateur peut refuser, et l'ancienne méthode prend alors le relais.
  async function copyBlock(id, text) {
    let ok = false;
    try {
      await navigator.clipboard.writeText(text);
      ok = true;
    } catch {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.cssText = 'position:fixed;top:0;left:0;opacity:0';
      document.body.appendChild(ta);
      ta.select();
      try { ok = document.execCommand('copy'); } catch { ok = false; }
      ta.remove();
    }
    copied = ok ? id : 'raté:' + id;
    setTimeout(() => { if (copied === id || copied === 'raté:' + id) copied = ''; }, ok ? 1600 : 2600);
  }
  function flipSub(key) {
    const n = new Set(openSubs);
    n.has(key) ? n.delete(key) : n.add(key);
    openSubs = n;
  }
  const DAYS7 = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  // Cocher : d'un geste si la tâche dit juste oui ou non, par la fenêtre si elle compte
  // (même déjà cochée : c'est là qu'on corrige le nombre, ou qu'on dit « rien fait »).
  // Celle qui compte ses sous-tâches les coche toutes d'un coup.
  function tick(t) {
    if (countsSubs(t)) tickAllSubs(t);
    else if (counts(t)) counting = t;
    else toggleDone(t);
  }
  const shownLate = $derived(allLate ? late : late.slice(0, 4));

  // Aujourd'hui : les appels, les tâches qui reviennent aujourd'hui, celles mises au jour.
  // Une tâche cochée quitte la liste : il ne reste à l'écran que ce qu'il y a à faire. Elle
  // attend derrière « Fait », avec celles de la semaine, d'où on peut la décocher.
  const day = $derived(todayTasks(now));
  const today = $derived(day.filter((t) => !isDone(t, now)));
  const rest = $derived(waiting());
  const done = $derived([
    ...day.filter((t) => isDone(t, now)),
    ...doneThisWeek().filter((t) => !repeats(t) && !day.includes(t)),
  ]);
  const back = $derived(
    (app.doc.tasks ?? []).filter((t) => !t.deleted && repeats(t) && !day.includes(t)));
  let later = $state(false);
  let faitOpen = $state(false); // déplie ce qui est déjà coché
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

{#snippet card(id, icon, label, text, kind, parts = [])}
  <div class="card">
    <div class="chead">
      <span class="cicon">{icon}</span>
      <b>{label}</b>
      <button class="ccopy" class:ok={copied === id} class:ko={copied === 'raté:' + id}
        onclick={() => copyBlock(id, text)}>
        {copied === id ? '✓ Copié' : copied === 'raté:' + id ? 'Copie refusée' : '⧉ Copier'}
      </button>
    </div>
    {#if kind === 'script'}
      {#each parts as [k, name, body, mark]}
        <div class="part {k}">
          <span class="pname">{mark} {name}</span>
          {#each body.split('\n').filter((l) => l.trim()) as line}<p>{line.trim()}</p>{/each}
        </div>
      {/each}
    {:else}
      <div class="ctext" class:hook={kind === 'hook'}>{text}</div>
    {/if}
  </div>
{/snippet}

<!-- Les cartes d'un jeu de textes, toujours dans le même ordre : Script, Hook, Description.
     Les mêmes pour une vidéo, un micro-trottoir ou une maxime : on reconnaît la forme. -->
{#snippet cards(key, x, color)}
  <div class="cards" style="--c: {color}">
    {#if x.script.length}{@render card(key + 'script', '🎙️', 'Script', x.scriptText, 'script', x.script)}{/if}
    {#if x.hook}{@render card(key + 'hook', '🔤', 'Hook', x.hook, 'hook')}{/if}
    {#if x.description}{@render card(key + 'desc', '📝', 'Description', x.description, 'text')}{/if}
    {#each x.extras as [label, text]}{@render card(key + label, '🗒️', label, text, 'text')}{/each}
  </div>
{/snippet}

<!-- Une tâche sur une ligne, et ce qu'elle porte une fois dépliée. La même dans la liste
     du jour et derrière « Fait ». -->
{#snippet taskRow(t)}
    {@const k = typeOf(t)}
    {@const fini = isDone(t, now)}
    <div class="row task" class:fini>
      <button class="check" style="--c: {typeColor(k)}" onclick={() => tick(t)}
        aria-label={fini ? 'Rouvrir' : 'Terminer'}>{fini ? '●' : '○'}</button>
      <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
        <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
        <span class="lbl">{t.title}</span>
        {#if runs(t)}
          {@const left = daysLeft(t)}
          <span class="dead" class:red={left <= 1} class:warn={left > 1 && left <= 7}>
            {deadlineLabel(t).replace('avant le ', '')} · {left < 0 ? `dépassée de ${-left} j` : left === 0 ? "aujourd'hui" : left === 1 ? 'demain' : `J-${left}`}
          </span>
        {/if}
        <!-- Un seul compteur. Avec des sous-tâches, c'est le leur : cases cochées sur cases
             à cocher, jamais un objectif écrit ailleurs. -->
        {#if (t.subs ?? []).length}<span class="when" class:ok={fini}>{subsDoneOn(t, now)}/{t.subs.length}</span>
        {:else if counts(t)}<span class="when" class:ok={fini}>{countOn(t, now)}{countGoal(t) ? `/${countGoal(t)}` : ''}</span>{/if}
        {#if repeats(t)}<span class="when" title="Elle revient {repeatLabel(t)}">↻</span>{/if}
      </button>
    </div>
    {#if open === t.id && editing === t.id}
      <!-- Sa fiche : titre, type, sous-tâches, rythme, compte, points. -->
      <div class="body"><Task {t} bare drag={false} onclose={() => (editing = null)} /></div>
    {:else if open === t.id}
      <div class="body">
        <!-- Qui elle est, en pastilles : son type, son rythme, d'où elle vient. -->
        <div class="chips">
          <span class="chip tint" style="--c: {typeColor(k)}">{typeIcon(k)} {typeName(k)}</span>
          {#if repeats(t)}<span class="chip">↻ {repeatLabel(t)}</span>{/if}
          {#if t.source}<span class="chip">💬 {t.source}</span>{/if}
        </div>
        <!-- Ce que la tâche porte elle-même : le script du jour, son hook, sa description. -->
        {#if writing === t.id + '|'}
          <Textes {t} onclose={() => wrote('', false)} />
        {:else if textsFrom(t.meta, k).any}
          <div class="own">{@render cards(t.id + '|', textsFrom(t.meta, k), typeColor(k))}</div>
        {/if}
        <!-- Les sous-tâches : c'est le travail. Une vidéo montre son idée sous son nom,
             et s'ouvre sur les mêmes cartes. -->
        {#each (t.subs ?? []) as s}
          {@const key = t.id + '|' + s.title}
          {@const x = textsFrom(s.parts, k, { note: s.note, others: true })}
          {@const shown = openSubs.has(key)}
          {@const ticked = subDone(t, s, now)}
          <div class="subline">
            <button class="tick" style="color: {ticked ? 'var(--ok)' : typeColor(k)}" onclick={() => toggleSub(t, s)}
              aria-label={ticked ? 'Rouvrir' : 'Terminer'}>{ticked ? '●' : '○'}</button>
            <button class="subname" class:done={ticked} onclick={() => (x.any ? flipSub(key) : toggleSub(t, s))}>
              <span class="names">
                <b>{s.title}</b>
                {#if !shown && x.hook}<small>{x.hook}</small>{/if}
              </span>
              {#if x.any}<span class="chev">{shown ? '▴' : '▾'}</span>{/if}
            </button>
            {#if hasScript(k) && (k === 'video' || x.any)}
              <button class="pen" onclick={() => (writing = writing === key ? '' : key)}
                title="Écrire son script, son hook, sa description" aria-label="Écrire les textes de {s.title}">✏️</button>
            {/if}
          </div>
          {#if writing === key}
            <Textes {t} {s} onclose={(saved) => wrote(key, saved)} />
          {:else if x.any && shown}{@render cards(key, x, typeColor(k))}{/if}
        {/each}
        {#each (writing === t.id + '|' ? [] : filledFields(t)) as [key, label]}
          <h4>{label}</h4>
          <Note text={String(t.meta[key])} />
        {/each}
        {#if t.note}<Note text={t.note} />{/if}
        {#if repeats(t) || counts(t)}<p class="sect">🗓️ Cette semaine</p>{/if}
        {#if repeats(t)}
          {@const mon = mondayOf(now)}
          {@const r = record(t, mon, addDays(now, 1))}
          <div class="week">
            {#each DAYS7 as letter, i}
              {@const d = addDays(mon, i)}
              {@const ahead = ymd(d) >= ymd(now)}
              {@const wanted = dueOn(t, d)}
              {@const ok = doneDay(t, d)}
              {@const missed = wanted && !ok && !ahead}
              <span class="d" class:ok class:missed class:wanted class:now={ymd(d) === ymd(now)}>
                <i>{ok ? '✓' : missed ? '✕' : wanted ? '·' : ''}</i><small>{letter}</small>
              </span>
            {/each}
          </div>
          <p class="held">
            {r.due === 0 ? "Rien d'attendu cette semaine." :
              `Tenue ${r.held} jour${r.held > 1 ? 's' : ''} sur ${r.due} cette semaine${counts(t) && r.counted ? ` · ${r.counted} ${countUnit(t)}` : ''}`}
          </p>
        {/if}
        {#if counts(t)}
          <button class="count" onclick={() => (counting = t)}>
            <b># {countsSubs(t) ? subsDoneOn(t, now) : countOn(t, now)} {countUnit(t)}{countGoal(t) ? ` sur ${countGoal(t)}` : ''} aujourd'hui</b> <u style="color: {typeColor(k)}">{countsSubs(t) ? 'Noter' : 'Modifier'}</u>
          </button>
          {#if noteOn(t, now)}<p class="journal">{noteOn(t, now)}</p>{/if}
        {/if}
        {#each t.links ?? [] as u}<a class="link" href={u} target="_blank" rel="noreferrer">{u}</a>{/each}
        <!-- Tout se remplit à la main : les textes d'un côté, le reste de la tâche de l'autre. -->
        <div class="acts">
          {#if ownWrite(t, k) && writing !== t.id + '|'}
            <button class="act" style="--c: {typeColor(k)}" onclick={() => (writing = t.id + '|')}>
              ✏️ {textsFrom(t.meta, k).any || filledFields(t).length ? 'Modifier les textes' : hasScript(k) ? 'Écrire le script' : 'Remplir la fiche'}
            </button>
          {/if}
          <button class="act" onclick={() => { writing = ''; editing = t.id; }}>⚙️ Modifier la tâche</button>
        </div>
      </div>
    {/if}
{/snippet}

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

  <!-- 2. La journée : les rappels de l'heure et les tâches du jour dans une seule liste -->
  <section class="card">
    <button class="top" onclick={() => (legend = !legend)}>
      <b>✅ À faire aujourd'hui</b><span class="count">{late.length + today.length} 🎨</span>
    </button>
    {#if legend}
      <div class="legend">
        {#each TYPE_ORDER as k}
          <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)} {typeName(k)}</span>
        {/each}
      </div>
    {/if}
    {#if late.length + today.length === 0}
      <p class="vide">{day.length ? "Tout est fait pour aujourd'hui." : 'Rien pour aujourd\'hui. Prends-en une dans « Plus tard », ou dis à une tâche quand elle revient.'}</p>
    {/if}
    <!-- Les rappels d'abord : ils ont une heure, ils passent. -->
    {#each shownLate as e (e.id)}
      <div class="row">
        <button class="check" style="--c: {typeColor('rappel')}" onclick={() => toggleReminder(e)} aria-label="Cocher">○</button>
        <span class="dot" style="--c: {typeColor('rappel')}">{typeIcon('rappel')}</span>
        <span class="lbl">{e.label}</span>
        {#if e.repeat}<span class="rep" title="Revient {e.repeat === 'semaine' ? 'toutes les semaines' : e.repeat === 'mois' ? 'tous les mois' : 'tous les ans'}">↻</span>{/if}
        <span class="when" class:red={e.date !== ymd(now)}>{e.date === ymd(now) ? hm(e.start) : 'en retard'}</span>
        <button class="x" onclick={() => removeReminder(e)} aria-label="Supprimer">×</button>
      </div>
    {/each}
    {#if late.length > 4}
      <button class="fold" onclick={() => (allLate = !allLate)}>{allLate ? '▾ Moins' : `▸ Rappels en retard · ${late.length - 4}`}</button>
    {/if}
    {#each today as t (t.id)}{@render taskRow(t)}{/each}

    <!-- Les deux boutons d'ajout, en bas : une tâche ou un rappel, chacun avec son icône. -->
    <div class="two">
      <button class="big" class:on={adding === 'tache'} style="--c: var(--accent)"
        onclick={() => (adding = adding === 'tache' ? '' : 'tache')}>
        {adding === 'tache' ? '✕' : '✅'} Tâche
      </button>
      <button class="big" class:on={adding === 'rappel'} style="--c: {typeColor('rappel')}"
        onclick={() => (adding = adding === 'rappel' ? '' : 'rappel')}>
        {adding === 'rappel' ? '✕' : '🔔'} Rappel
      </button>
    </div>
    {#if adding === 'tache'}
      <div class="add">
        <!-- svelte-ignore a11y_autofocus -->
        <input autofocus placeholder="Ce qu'il y a à faire" bind:value={text} onkeydown={(e) => e.key === 'Enter' && addIt()} />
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
    {/if}
    {#if adding === 'rappel'}
      <div class="add">
        <!-- svelte-ignore a11y_autofocus -->
        <input autofocus placeholder="Ce dont il faut se souvenir" bind:value={rText} onkeydown={(e) => e.key === 'Enter' && addReminder()} />
        <input class="time" type="time" bind:value={rTime} aria-label="Heure du rappel" />
        <select bind:value={rRepeat} aria-label="Quand il revient">
          <option value="">Une fois</option>
          <option value="semaine">Chaque semaine</option>
          <option value="mois">Chaque mois</option>
          <option value="an">Chaque année</option>
        </select>
        <button class="plus" onclick={addReminder} aria-label="Ajouter le rappel">+</button>
      </div>
    {/if}

    <!-- Tout le reste est toujours là : rien n'a été perdu avec le backlog. -->
    {#if done.length}
      <button class="fold" onclick={() => (faitOpen = !faitOpen)}>{faitOpen ? '▾' : '▸'} Fait · {done.length}</button>
      {#if faitOpen}
        {#each done as t (t.id)}{@render taskRow(t)}{/each}
      {/if}
    {/if}
    {#if soon.length}
      <button class="fold" onclick={() => (soonOpen = !soonOpen)}>{soonOpen ? '▾' : '▸'} Rappels à venir · {soon.length}</button>
      {#if soonOpen}
        {#each soon as e (e.id)}
          <div class="row">
            <button class="check" style="--c: {typeColor('rappel')}" onclick={() => toggleReminder(e)} aria-label="Cocher">○</button>
            <span class="dot" style="--c: {typeColor('rappel')}">{typeIcon('rappel')}</span>
            <span class="lbl">{e.label}</span>
            {#if e.repeat}<span class="rep">↻</span>{/if}
            <span class="when">{fmtShort.format(dateOf(e.date))}</span>
          </div>
        {/each}
      {/if}
    {/if}
    {#if rest.length}
      <button class="fold" onclick={() => (later = !later)}>{later ? '▾' : '▸'} Plus tard · {rest.length}</button>
      {#if later || late.length + day.length === 0}
        {#each rest as t (t.id)}
          {@const k = typeOf(t)}
          <div class="row task">
            <button class="check" style="--c: {typeColor(k)}" onclick={() => tick(t)} aria-label="Terminer">○</button>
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
    {#if back.length}
      <button class="fold" onclick={() => (rhythm = !rhythm)}>{rhythm ? '▾' : '▸'} Qui reviennent · {back.length}</button>
      {#if rhythm}
        {#each back as t (t.id)}
          {@const k = typeOf(t)}
          <div class="row task">
            <button class="check" style="--c: {typeColor(k)}" onclick={() => tick(t)} aria-label="Terminer">○</button>
            <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
              <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
              <span class="lbl">{t.title}</span>
              <span class="when" title="Elle revient {repeatLabel(t)}">↻</span>
            </button>
          </div>
        {/each}
      {/if}
    {/if}
  </section>

  <!-- 3. La santé, repliée sur la journée -->
  <Sante7 />
</div>

{#if counting}
  <Compte task={counting} day={now} close={() => (counting = null)} />
{/if}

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
  .when.ok { color: var(--ok); }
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
  .two { display: flex; gap: 10px; padding: 10px 12px; border-top: 1px solid var(--line); }
  .big { flex: 1; display: flex; align-items: center; justify-content: center; gap: 8px; padding: 11px 0;
         border: 1.5px solid var(--line); border-radius: 12px; background: none; color: inherit;
         font: inherit; font-weight: 800; cursor: pointer; }
  .big:hover { border-color: var(--c); }
  .big.on { border-color: var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); }
  .chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 2px 0 8px; }
  .chip { display: inline-flex; align-items: center; gap: 5px; padding: 3px 10px; border-radius: 99px;
          border: 1px solid var(--line); font-size: 12px; font-weight: 800; color: var(--sub); }
  .chip.tint { border-color: transparent; color: var(--ink);
               background: color-mix(in srgb, var(--c) 14%, transparent); }
  .sect { margin: 16px 0 2px; font-size: 13.5px; font-weight: 800; color: var(--ink); }
  .subline { display: flex; align-items: center; gap: 6px; margin-top: 2px; }
  .tick { background: none; border: none; font-size: 20px; line-height: 1; cursor: pointer; padding: 2px; }
  .subname { flex: 1; min-width: 0; display: flex; justify-content: space-between; align-items: center;
             gap: 10px; background: none; border: none; font: inherit; color: var(--ink);
             text-align: left; padding: 6px 6px; cursor: pointer; border-radius: 10px; }
  .subname:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  .names { display: flex; flex-direction: column; min-width: 0; }
  .names b { font-size: 15px; font-weight: 700; }
  .names small { font-size: 13px; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .subname.done b { text-decoration: line-through; color: var(--sub); }
  .chev { font-size: 16px; }
  .pen { flex: none; font-size: 14px; padding: 4px 6px; border-radius: 8px; opacity: .55; }
  .pen:hover { opacity: 1; background: color-mix(in srgb, var(--sub) 12%, transparent); }
  .acts { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 12px; }
  .act { --c: var(--sub); font-size: 13px; font-weight: 800; padding: 6px 13px; border-radius: 99px;
    background: color-mix(in srgb, var(--c) 14%, transparent); }
  .act:hover { background: color-mix(in srgb, var(--c) 24%, transparent); }
  .cards { display: flex; flex-direction: column; gap: 8px; margin: 6px 0 12px 30px; max-width: 720px; }
  .card { background: var(--card); border: 1px solid var(--line); border-radius: 16px;
          padding: 10px 10px 13px 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, .04); }
  .chead { display: flex; align-items: center; gap: 9px; margin-bottom: 10px; }
  .chead b { flex: 1; font-size: 15px; font-weight: 800; }
  .cicon { width: 28px; height: 28px; border-radius: 9px; display: grid; place-items: center; font-size: 15px;
           background: color-mix(in srgb, var(--c) 14%, transparent); }
  .ccopy { border: none; cursor: pointer; font: inherit; font-size: 13px; font-weight: 800; color: var(--ink);
           padding: 6px 13px; border-radius: 99px; background: color-mix(in srgb, var(--c) 13%, transparent); }
  .ccopy:hover { background: color-mix(in srgb, var(--c) 22%, transparent); }
  .ccopy.ok { background: var(--ok); color: #fff; }
  .ccopy.ko { background: var(--p0); color: #fff; }
  .ctext { white-space: pre-wrap; font-size: 15px; line-height: 1.45; color: var(--ink); user-select: text; }
  .ctext.hook { font-size: 17px; font-weight: 800; line-height: 1.3; }
  /* La couleur d'un temps : ambre pour ce qui ouvre, bleu pour le milieu, vert pour la fin. */
  .part { --pc: #3b82f6; border-left: 3px solid color-mix(in srgb, var(--pc) 70%, transparent);
          padding-left: 11px; margin-top: 14px; user-select: text; }
  .part:first-of-type { margin-top: 0; }
  .part.accroche, .part.question { --pc: #f59e0b; }
  .part.chute, .part.conclusion { --pc: #10b981; }
  .own .cards { margin-left: 0; margin-top: 2px; }
  .pname { font-size: 13px; font-weight: 900; color: var(--pc); }
  .part p { margin: 5px 0 0; font-size: 15.5px; line-height: 1.42; color: var(--ink); }
  .dead { font-size: 11.5px; font-weight: 900; white-space: nowrap; border-radius: 99px;
          padding: 2px 8px; border: 1.2px solid var(--sub); color: var(--sub); }
  .dead.warn { border-color: #f59e0b; color: #f59e0b; background: color-mix(in srgb, #f59e0b 14%, transparent); }
  .dead.red { border-color: var(--p0); color: var(--p0); background: color-mix(in srgb, var(--p0) 14%, transparent); }
  .week { display: flex; gap: 6px; margin: 8px 0 4px; }
  .week .d { display: flex; flex-direction: column; align-items: center; gap: 2px; }
  .week .d i { width: 30px; height: 30px; border-radius: 9px; border: 1px solid var(--line);
               display: flex; align-items: center; justify-content: center; font-style: normal;
               font-weight: 900; font-size: 13px; color: var(--sub); }
  .week .d.wanted i { border-width: 1.6px; }
  .week .d.ok i { border-color: var(--ok); color: var(--ok); background: color-mix(in srgb, var(--ok) 16%, transparent); }
  .week .d.missed i { border-color: var(--p0); color: var(--p0); background: color-mix(in srgb, var(--p0) 16%, transparent); }
  .week .d small { font-size: 11px; font-weight: 800; color: var(--sub); }
  .week .d.now:not(.ok) i { border-color: var(--ink); border-width: 1.6px; }
  .week .d.now small { color: var(--ink); }
  .held { margin: 0 0 4px; font-size: 13px; font-weight: 700; color: var(--ink); }
  .count { background: none; border: none; font: inherit; font-weight: 800; font-size: 13.5px;
           color: var(--ink); padding: 4px 0; cursor: pointer; text-align: left; }
  .journal { margin: 0 0 6px; font-size: 14px; line-height: 1.35; }
  .fold { width: 100%; text-align: left; background: none; border: none; border-top: 1px solid var(--line);
          font: inherit; font-weight: 800; color: var(--sub); padding: 10px 14px; cursor: pointer; }
</style>
