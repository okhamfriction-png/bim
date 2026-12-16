<script>
  // L'ordre du jour, côté bureau : l'agenda du jour (ses créneaux et ses rappels), puis le
  // To do (les tâches, rien que les tâches, les deux boutons d'ajout en bas), puis la santé
  // repliée sur la journée. Même ordre et mêmes couleurs que sur le téléphone (lib/tout.dart).
  import {
    app, ymd, dateOf, hm, dayItems, remindersNow, saveReminder, toggleReminder, removeReminder,
    todayTasks, history, isDone, toggleDone, repeats, repeatLabel, repeatSay,
    toggleSub, subDoneOn, subsDoneOn, addTask, counts, countSay, setCount, countGoal, countOn, runs, deadlineLabel,
    daysLeft, dueOn, doneDay, record, addDays, mondayOf, textsFrom, hasScript,
  } from './store.svelte.js';
  import Compte from './Compte.svelte';
  import Historique from './Historique.svelte';
  import { TYPE_ORDER, TYPES, TYPE_FIELDS, GENRES, GENRE_ORDER, genreOf, typeOf, typeName, typeIcon, typeColor, filledFields } from './types.js';
  import { focusNow, reveal } from './focus.js';
  import Rythme from './Rythme.svelte';
  import Textes from './Textes.svelte';
  import Task from './Task.svelte';
  import Note from './Note.svelte';
  import Sante7 from './Sante7.svelte';

  const now = $derived(new Date(app.now));
  const minutes = $derived(now.getHours() * 60 + now.getMinutes());
  const fmtDate = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  /** Une phrase commence par une majuscule. */
  const cap = (x) => (x ? x[0].toUpperCase() + x.slice(1) : x);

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
  // Les rappels arrivent dans l'agenda, le jour dit : ceux d'avant restés ouverts, puis ceux
  // du jour, cochés ou non.
  const reminders = $derived(remindersNow());
  let rhythm = $state(false); // déplie les tâches qui reviennent un autre jour
  let { said = () => {} } = $props(); // le message court en bas de l'écran
  let adding = $state(''); // '' | 'tache' | 'rappel' : la saisie ouverte en bas
  let need = $state(''); // 'tache' | 'rappel' : « + » pressé alors que rien n'est écrit
  let field = $state(null); // le champ de la saisie ouverte

  /** Ouvre ou referme une saisie. */
  function openAdd(kind) {
    adding = adding === kind ? '' : kind;
    need = '';
  }
  /** « + » pressé sans rien d'écrit : le champ passe en rouge, dit quoi faire et prend le curseur. */
  function nudge(kind) {
    need = '';
    requestAnimationFrame(() => (need = kind)); // rejoue le petit sursaut à chaque clic
    field?.focus();
  }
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

  // Cocher : d'un geste si la tâche dit juste oui ou non, par la fenêtre si elle compte.
  // Ce qui est fait quitte la liste : on le dit, avec de quoi revenir dessus aussitôt.
  function tick(t) {
    if (counts(t) && !isDone(t)) return (counting = t);
    const was = isDone(t);
    toggleDone(t);
    if (!was && isDone(t)) said(`Fait : ${t.title}`, () => toggleDone(t));
  }
  // Une sous-tâche : la dernière cochée termine la tâche, qui part elle aussi.
  function tickSub(t, s) {
    const was = isDone(t);
    toggleSub(t, s);
    if (!was && isDone(t)) said(`Fait : ${t.title}`, () => toggleSub(t, s));
  }

  // Le To do : les appels, ce qui revient aujourd'hui, puis tout ce qui reste à faire. Ce
  // qui est coché n'y est plus : c'est dans l'historique.
  const today = $derived(todayTasks(now));
  const left = $derived(today.length);
  const back = $derived(
    (app.doc.tasks ?? []).filter((t) => !t.deleted && repeats(t) && !dueOn(t, now)));
  let past = $state(false); // l'historique est-il ouvert ?
  let open = $state(null); // id de la tâche dépliée
  let legend = $state(false);

  let text = $state('');
  let type = $state('video');
  const HOMES = { video: 'Contenu', micro: 'Contenu', maxime: 'Contenu', drague: 'Personnel', admin: 'Mission', appel: 'Mission', rappel: 'Personnel' };
  function addIt() {
    const title = cap(text.trim());
    if (!title) return nudge('tache');
    addTask(title, {
      domain: HOMES[type] ?? 'Personnel',
      pickedOn: ymd(now),
      meta: { type, ...(TYPES[type].unit ? { compte: TYPES[type].unit } : {}) },
      call: type === 'appel',
    });
    text = '';
  }

  let rText = $state('');
  let rTime = $state('09:00');
  let rRepeat = $state('');
  let rDays = $state([]); // chaque semaine : les jours choisis, 1 = lundi … 7 = dimanche
  let rDom = $state(0); // chaque mois : le jour du mois
  let rGenre = $state('perso');
  function addReminder() {
    const label = cap(rText.trim());
    if (!label) return nudge('rappel');
    const [h, m] = rTime.split(':').map(Number);
    const e = saveReminder(null, label, now, h * 60 + m, rRepeat, { genre: rGenre, days: rDays, dom: rDom });
    // Un rappel qui revient part à son premier passage : s'il n'est pas pour aujourd'hui, il
    // n'apparaît pas dans l'agenda du jour, alors on dit où il est allé.
    if (e.date !== ymd(now)) {
      const when = dateOf(e.date).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
      said(`Rappel ${when} à ${hm(e.start)} : ${label}`);
    }
    rText = '';
    rRepeat = '';
    rDays = [];
    rDom = 0;
    rGenre = 'perso';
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

<div class="scroll">
  <!-- 1. L'agenda du jour : les créneaux, puis les rappels du jour -->
  <section class="card">
    <div class="top"><b>🕒 Agenda du jour</b><span class="count">{lines.length} créneau{lines.length > 1 ? 'x' : ''}{reminders.length ? ` · ${reminders.length} rappel${reminders.length > 1 ? 's' : ''}` : ''}</span></div>
    {#if !lines.length && !reminders.length}<p class="vide">Rien de prévu aujourd'hui.</p>{/if}
    {#each lines as l}
      {@const [icon, color] = look(l.label)}
      {@const on = l.start <= minutes && minutes < l.end}
      <div class="row ag" class:on class:past={l.end <= minutes} style="--c: {color}">
        <span class="ico">{icon}</span>
        <span class="h">{hm(l.start)}</span>
        <span class="lbl">{l.label}</span>
      </div>
    {/each}
    <!-- Un rappel : sa cloche, son heure, la case à cocher au bout. -->
    {#each reminders as e (e.id)}
      {@const g = genreOf(e)}
      <div class="row ag rem" class:fini={e.done} style="--c: {g.color}" title="Rappel · {g.name}">
        <span class="ico">{g.icon}</span>
        <span class="h" class:red={e.date !== ymd(now)}>{e.date === ymd(now) ? hm(e.start) : 'En retard'}</span>
        <span class="lbl">{e.label}</span>
        {#if e.repeat}<span class="rep" title={repeatSay(e)}>↻</span>{/if}
        <button class="x" onclick={() => removeReminder(e)} aria-label="Supprimer le rappel" title="Supprimer">×</button>
        <button class="check" style="--c: {g.color}" onclick={() => toggleReminder(e)}
          aria-label={e.done ? 'Rouvrir' : 'Fait'} title={e.done ? 'Rouvrir' : 'Fait'}>{e.done ? '●' : '○'}</button>
      </div>
    {/each}
  </section>

  <!-- 2. Le To do : les tâches, et rien que les tâches -->
  <section class="card">
    <div class="top">
      <button class="name" onclick={() => (legend = !legend)}><b>✅ To do</b></button>
      <span class="count">{left}</span>
      <!-- L'historique : tout ce qui a quitté la liste, jour par jour. -->
      <button class="tool" onclick={() => (past = true)} title="Historique" aria-label="Historique">🕘</button>
      <button class="tool" onclick={() => (legend = !legend)} title="Les types" aria-label="Les types">🎨</button>
    </div>
    {#if legend}
      <div class="legend">
        {#each TYPE_ORDER as k}
          <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)} {typeName(k)}</span>
        {/each}
      </div>
    {/if}
    {#if today.length === 0}
      <p class="vide">{history(0).length ? "Tout est fait pour aujourd'hui." : 'Rien à faire. Pose une tâche juste en dessous.'}</p>
    {/if}
    {#each today as t (t.id)}
      {@const k = typeOf(t)}
      {@const fini = isDone(t)}
      <div class="row task" class:fini>
        <button class="check" style="--c: {typeColor(k)}" onclick={() => tick(t)}
          aria-label={fini ? 'Rouvrir' : 'Terminer'}>{fini ? '●' : '○'}</button>
        <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
          <span class="dot" style="--c: {typeColor(k)}">{typeIcon(k)}</span>
          <span class="lbl">{t.title}</span>
          {#if runs(t)}
            {@const days = daysLeft(t)}
            <span class="dead" class:red={days <= 1} class:warn={days > 1 && days <= 7}>
              {deadlineLabel(t).replace('avant le ', '')} · {days < 0 ? `dépassée de ${-days} j` : days === 0 ? "aujourd'hui" : days === 1 ? 'demain' : `J-${days}`}
            </span>
          {/if}
          {#if counts(t)}<span class="when">{countOn(t, now)}{countGoal(t) ? `/${countGoal(t)}` : ''}</span>{/if}
          {#if repeats(t)}<span class="when" title="Elle revient {repeatLabel(t)}">↻</span>{/if}
          {#if (t.subs ?? []).length && !counts(t)}<span class="when">{subsDoneOn(t, now)}/{(t.subs ?? []).length}</span>{/if}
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
            {#if repeats(t)}<span class="chip">↻ {cap(repeatLabel(t))}</span>{/if}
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
            <!-- Cochée aujourd'hui : la case d'une tâche qui revient repart de zéro chaque jour. -->
            {@const ticked = subDoneOn(t, s, now)}
            <div class="subline">
              <button class="tick" style="color: {ticked ? 'var(--ok)' : typeColor(k)}" onclick={() => tickSub(t, s)}
                aria-label="{ticked ? 'Rouvrir' : 'Terminer'} {s.title}">{ticked ? '●' : '○'}</button>
              <button class="subname" class:done={ticked} onclick={() => (x.any ? flipSub(key) : tickSub(t, s))}>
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
                `Tenue ${r.held} jour${r.held > 1 ? 's' : ''} sur ${r.due} cette semaine${counts(t) && r.counted ? ` · ${countSay(t, r.counted)}` : ''}`}
            </p>
          {/if}
          {#if counts(t)}
            <button class="count" onclick={() => (counting = t)}>
              <b># {countSay(t, countOn(t, now))}{countGoal(t) ? ` sur ${countGoal(t)}` : ''} aujourd'hui</b> <u style="color: {typeColor(k)}">Modifier</u>
            </button>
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
    {/each}

    <!-- Les deux boutons d'ajout, en bas : une tâche ou un rappel, chacun avec son icône. -->
    <div class="two">
      <button class="big" class:on={adding === 'tache'} style="--c: var(--accent)"
        onclick={() => openAdd('tache')}>
        {adding === 'tache' ? '✕' : '✅'} Tâche
      </button>
      <button class="big" class:on={adding === 'rappel'} style="--c: {typeColor('rappel')}"
        onclick={() => openAdd('rappel')}>
        {adding === 'rappel' ? '✕' : '🔔'} Rappel
      </button>
    </div>
    {#if adding === 'tache'}
      <div class="add">
        <input class="field" class:need={need === 'tache'} bind:this={field} use:focusNow
          placeholder={need === 'tache' ? "Écris d'abord ta tâche ici" : 'Écris ta tâche ici'}
          bind:value={text} oninput={() => (need = '')} onkeydown={(e) => e.key === 'Enter' && addIt()} />
        <!-- Pâle tant que rien n'est écrit : il attend le texte. -->
        <button class="plus" class:idle={!text.trim()} onclick={addIt} aria-label="Ajouter la tâche" title="Ajouter la tâche">+</button>
      </div>
      <div class="types" use:reveal>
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
        <input class="field" class:need={need === 'rappel'} bind:this={field} use:focusNow
          placeholder={need === 'rappel' ? "Écris d'abord ton rappel ici" : 'Écris ton rappel ici'}
          bind:value={rText} oninput={() => (need = '')} onkeydown={(e) => e.key === 'Enter' && addReminder()} />
        <input class="time" type="time" bind:value={rTime} aria-label="Heure du rappel" />
        <button class="plus" class:idle={!rText.trim()} onclick={addReminder} aria-label="Ajouter le rappel" title="Ajouter le rappel">+</button>
      </div>
      <!-- Quand il revient : une fois, certains jours de la semaine, ou un jour du mois. -->
      <div class="when2"><Rythme bind:repeat={rRepeat} bind:days={rDays} bind:dom={rDom} from={now} /></div>
      <!-- De quoi il s'agit : enfant, administratif, médical, travail, perso. -->
      {#key rRepeat}
      <div class="types" use:reveal>
        {#each GENRE_ORDER as k}
          <button class="pick" class:on={rGenre === k} style="--c: {GENRES[k].color}" onclick={() => (rGenre = k)}>
            <span class="dot" style="--c: {GENRES[k].color}">{GENRES[k].icon}</span>
            <small>{GENRES[k].short}</small>
          </button>
        {/each}
      </div>
      {/key}
    {/if}

    <!-- Celles qui reviennent un autre jour : pour les retrouver et les régler. -->
    {#if back.length}
      <button class="fold" onclick={() => (rhythm = !rhythm)}>{rhythm ? '▾' : '▸'} Reviennent un autre jour · {back.length}</button>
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
  <Compte task={counting} day={now} close={() => (counting = null)}
    done={(t, before) => said(`Fait : ${t.title}`, () => setCount(t, before))} />
{/if}
{#if past}<Historique close={() => (past = false)} />{/if}

<style>
  .scroll { overflow: auto; padding: 4px 10px 96px; display: flex; flex-direction: column; gap: 12px; }
  .card { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; background: var(--card); flex: none; }
  .top { width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 10px;
         padding: 10px 14px; background: var(--soft); text-align: left; border: none; font: inherit; }
  div.top { padding: 6px 8px 6px 14px; gap: 4px; }
  .top .name { flex: 1; text-align: left; border: none; background: none; font: inherit; padding: 4px 0; cursor: pointer; }
  .top .tool { border: none; background: none; font-size: 16px; line-height: 1; padding: 6px 7px; border-radius: 8px; cursor: pointer; }
  .top .tool:hover { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  div.top .count { margin-right: 4px; }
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
  .row.ag.rem { padding: 4px 6px 4px 12px; }
  .row.ag.rem .h.red { color: var(--p0); font-size: 12.5px; }
  .row.ag.rem.fini .lbl { text-decoration: line-through; color: var(--sub); }
  .row.ag.rem.fini .ico { opacity: .5; }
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
  /* Le champ où l'on écrit : encadré, pour qu'on voie où écrire. */
  .add .field { background: var(--card); border: 1.5px solid var(--line); border-radius: 10px; padding: 8px 12px; }
  .add .field::placeholder { color: var(--sub); font-weight: 600; }
  .add .field:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
  /* « + » pressé à vide : cadre rouge, consigne, et un petit sursaut. */
  .add .field.need { border-color: #ef4444; box-shadow: 0 0 0 3px color-mix(in srgb, #ef4444 18%, transparent); animation: sursaut .35s; }
  .add .field.need::placeholder { color: #ef4444; }
  @keyframes sursaut { 20% { transform: translateX(-5px); } 50% { transform: translateX(5px); } 80% { transform: translateX(-3px); } }
  .plus.idle { opacity: .45; }
  .when2 { padding: 2px 12px 10px; }
  .plus { width: 30px; height: 30px; border-radius: 50%; border: none; background: var(--accent); color: #1c1917;
          font-size: 20px; line-height: 1; cursor: pointer; flex: none; }
  /* La dernière ligne de la saisie : elle monte au-dessus des icônes du bas quand on l'ouvre. */
  .types { display: flex; gap: 4px; padding: 6px 12px 12px; scroll-margin-bottom: 92px; }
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
  .fold { width: 100%; text-align: left; background: none; border: none; border-top: 1px solid var(--line);
          font: inherit; font-weight: 800; color: var(--sub); padding: 10px 14px; cursor: pointer; }
</style>
