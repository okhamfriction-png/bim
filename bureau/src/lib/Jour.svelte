<script>
  import GrilleIcones from './GrilleIcones.svelte';
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Fiche from './Fiche.svelte';
  import Carnet from './Carnet.svelte';
  import Idees from './Idees.svelte';
  import Avenir from './Avenir.svelte';
  import Journee from './Journee.svelte';
  import Theme from './Theme.svelte';
  import { themeSay, themeGoesOn, seRefait } from './themes.js';
  import { dailyTitle, instructions, suggestions, archiveDone, ideasCount, faceCam } from './idees.js';
  // L'ordre du jour, côté bureau : Today (la journée heure par heure, tâches et agenda ensemble), les jours à
  // venir, To do (à faire à terme), des boîtes qui se referment, puis la santé. On ajoute par le « + » en haut à
  // droite de chaque bloc. Même ordre et mêmes couleurs que sur le téléphone (lib/tout.dart).
  import {
    app, saveUi, ymd, dateOf, PRIO, prioOf, setPrio, todayTasks, dansTodo, isDone, toggleDone, repeats, repeatLabel,
    toggleSub, subDoneOn, subsDoneOn, counts, countSay, setCount, countGoal, countOn, runs, deadlineLabel, pickedToday,
    daysLeft, dueOn, doneDay, record, addDays, mondayOf, textsFrom, hasScript, unitPoints,
  } from './store.svelte.js';
  import Cartes from './Cartes.svelte';
  import Compte from './Compte.svelte';
  import Historique from './Historique.svelte';
  import Evenement from './Evenement.svelte';
  import { TYPE_FIELDS, typeOf, lookOf, lookColor, filledFields } from './types.js';
  import Textes from './Textes.svelte';
  import Task from './Task.svelte';
  import Video from './Video.svelte';
  import { fromPublier } from './video.js';
  import Note from './Note.svelte';
  import Gestes from './Gestes.svelte';
  import Rangs from './Rangs.svelte';
  import Sante7 from './Sante7.svelte';
  import Bloc from './Bloc.svelte';
  import Plus from './Plus.svelte';
  import Nom from './Nom.svelte';
  import Corbeille from './Corbeille.svelte';
  import Rappel from './Rappel.svelte';
  import Saisie from './Saisie.svelte';
  import Heure from './Heure.svelte';
  import { ditMise } from './heures.js';
  import { journee } from './journee.js';

  const now = $derived(new Date(app.now));
  const minutes = $derived(now.getHours() * 60 + now.getMinutes());
  const fmtDate = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  /** Une phrase commence par une majuscule. */
  const cap = (x) => (x ? x[0].toUpperCase() + x.slice(1) : x);

  let shown = $state(null); // l'événement Google dont on lit le détail
  let editer = $state(false); // … ou qu'on modifie tout de suite, pour changer son jour
  let rappel = $state(null); // le rappel dont la fiche est ouverte
  let block = $state(null); // { id, orig } : le bloc fixe ouvert
  /** Une ligne de la journée qui n'est pas une tâche : sa propre fiche. */
  function ouvrir(x, modifier = false) {
    if (x.sorte === 'google') [shown, editer] = [x.fiche, modifier];
    else if (x.sorte === 'rappel') rappel = x.fiche;
    else block = { id: x.bloc.id, orig: x.bloc.orig };
  }
  // said : le message court en bas de l'écran ; edit : ouvre la fiche entière d'une tâche.
  let { said = () => {}, edit = () => {} } = $props();
  let adding = $state(''); // le « + » touché : 'rappel', 'today' ou 'todo'
  let heure = $state(null); // l'heure libre où il a cliqué
  // Ce qui existe déjà, choisi dans le « + » : { y : sa ligne, h : l'heure où il a cliqué, la : elle est déjà dans la journée }.
  let reprise = $state.raw(null);
  function reprendre(y) {
    reprise = { y, h: heure, la: journee(now).some((x) => x.cle === y.cle) };
    adding = '';
    heure = null;
  }
  // Son nom est lu en ouvrant : la fenêtre se referme avant de le dire.
  const posee = (nom) => (m) => said(ditMise(m, nom), m.undo);
  let countingId = $state(null);
  const counting = $derived(app.doc.tasks.find(t=>!t.deleted && t.id===countingId)); // la tâche dont on saisit le compte du jour
  let openSubs = $state(new Set()); // les sous-tâches dont le texte est déplié
  // Tout se remplit à la main : `writing` nomme les textes en cours d'écriture (ceux d'une
  // tâche, « id| », ou d'une sous-tâche, « id|titre »), `editing` la tâche dont on ouvre la fiche.
  let writing = $state('');
  let editing = $state(null);
  /** La tâche porte-t-elle ses propres textes à écrire ? Une vidéo à sous-tâches, non :
   *  chaque vidéo a les siens. Une fois tous là, chaque carte a son crayon : plus besoin du
   *  formulaire entier. */
  const ownWrite = (t, k) =>
    (hasScript(k) && !textsFrom(t.meta, k).full && (!(t.subs ?? []).length || k !== 'video' || textsFrom(t.meta, k).any)) || k in TYPE_FIELDS;
  function wrote(key, saved) {
    writing = '';
    if (saved && key && !openSubs.has(key)) openSubs = new Set([...openSubs, key]);
  }
  function flipSub(key) {
    const n = new Set(openSubs);
    n.has(key) ? n.delete(key) : n.add(key);
    openSubs = n;
  }
  const DAYS7 = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  // Cocher : d'un geste si la tâche dit juste oui ou non, par la fenêtre si elle compte.
  // Ce qui est fait quitte la liste : on le dit, avec de quoi revenir dessus aussitôt.
  let library = $state(false);
  let theming = $state(null); // la tâche du jour dont on choisit le thème
  const shortFmt = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const shortDay = (s) => cap(shortFmt.format(dateOf(s)));
  let picking = $state(null);
  let realisees = $state.raw([]); // ses idées réalisées, en attendant de dire combien de gens
  function tick(t) {
    if (!isDone(t) && !themeGoesOn(t, now) && (faceCam(t) || suggestions(t).length)) {
      picking = t.id;
      return;
    }
    finish(t);
  }
  /** `done` : les idées réalisées, chacune vaut ses points ; aucune, la tâche est faite sans idée. */
  function finish(t, done = []) {
    picking = null;
    const was = isDone(t);
    if (!was && done.length && ideasCount(t)) {
      if (!archiveDone(t, done, ymd(now))) return;
      const before = countOn(t, now), pts = done.length * unitPoints(t);
      setCount(t, done.length, now);
      said(`${t.title} · ${pts} pt${pts > 1 ? 's' : ''}`, () => (counts(t) ? setCount(t, before, now) : toggleDone(t)));
      return;
    }
    if (!was && counts(t)) {
      realisees = done;
      countingId = t.id;
      return;
    }
    if (!was && done.length && !archiveDone(t, done, ymd(now))) return;
    toggleDone(t);
    if (!was && isDone(t)) said('Fait · '+t.title, () => toggleDone(t));
  }
  // Une sous-tâche : la dernière cochée termine la tâche, qui part elle aussi.
  function tickSub(t, s) {
    const was = isDone(t);
    toggleSub(t, s);
    if (!was && isDone(t)) said(`Fait : ${t.title}`, () => toggleSub(t, s));
  }

  let filtering = $state('');
  function choose(key, values) {
    app.ui[key] = values;
    saveUi();
  }
  function toggle(key, value) {
    const values = app.ui[key];
    app.ui[key] = values.includes(value) ? values.filter(v => v !== value) : [...values, value].sort();
    saveUi();
  }
  /** « P0 », « P1 et P2 », « P0, P1 et P3 ». */
  const prioList = (l) => [...new Set(l)].sort().map((p) => PRIO[p]).join(', ').replace(/, (?=[^,]*$)/, ' et ');
  function rank(t, p) {
    const was = t.priority;
    if (prioOf(t) === p) return;
    setPrio(t, p);
    said(`${PRIO[p]} : ${t.title}`, () => setPrio(t, was));
  }

  // Ce qui reste à faire, en deux boîtes. Today : aujourd'hui. To do : à terme. Ce qui est coché
  // n'y est plus : c'est dans l'historique.
  // La tâche dont les réglages sont ouverts reste là : lui retirer aujourd'hui ne referme pas sa fiche.
  const garder = $derived(open === editing ? editing : null);
  const later = $derived(todayTasks(now, garder).filter((t) => dansTodo(t) && !t.meta?.apercuIdees));
  const picked = $derived(later.filter(t => app.ui.todoPrios.includes(prioOf(t))));
  const boxes = $derived([
    { key: 'todo', name: 'To do', icon: 'task_alt', color: '#3b82f6', tasks: picked,
      // Rien à montrer, mais des tâches cachées par le filtre : on le dit.
      empty: !later.length ? 'Rien en attente.' : !app.ui.todoPrios.length ? 'Coche une priorité dans le filtre.'
        : `Rien en ${prioList(app.ui.todoPrios)}. ${later.length} tâche${later.length > 1 ? 's' : ''} en ${prioList(later.map(prioOf))}.` },
  ]);
  /** Une boîte refermée le reste, jusqu'au prochain clic sur son en-tête. */
  const folded = (k) => (app.ui.folded ?? []).includes(k);
  function fold(k) {
    const l = app.ui.folded ?? [];
    app.ui.folded = l.includes(k) ? l.filter((x) => x !== k) : [...l, k];
    saveUi();
  }
  let past = $state(false); // l'historique est-il ouvert ?
  let open = $state(null); // id de la tâche dépliée
  let legend = $state(false);
</script>

<div class="scroll">
  <!-- Les séries d'au moins sept jours, en évidence -->
  <Rangs />
  <!-- 1. Today : la journée, heure par heure -->
  {#snippet tache(t, avant, duree, apres)}{@render row(t, 'today', avant, duree, apres)}{/snippet}
  <Journee {tache} {garder} {said} {ouvrir} ajouter={(h) => { heure = h; adding = 'today'; }} idees={() => (library = true)} historique={() => (past = true)} />

  <Avenir {said} {ouvrir} />

  <!-- 2. To do : ce qui est à faire à terme. La boîte se referme d'un clic sur son en-tête -->
  {#each boxes as b (b.key)}
  {@const pool = later}
  {@const key = b.key + 'Prios'}
  {@const caption = 'Filtrer par priorité'}
  <section class="card" class:loose={filtering === b.key}>
    <div class="top">
      <button class="name" onclick={() => fold(b.key)} aria-expanded={!folded(b.key)} title={folded(b.key) ? 'Ouvrir' : 'Refermer'}>
        <b><Icone k={b.icon} c={b.color} /> {b.name}</b><span class="count">{b.tasks.length}{pool.length > b.tasks.length ? '/'+pool.length : ''}</span>
      </button>
        <div class="filter">
          <button class="tool" class:hides={b.tasks.length < pool.length} onclick={() => (filtering = filtering === b.key ? '' : b.key)}
            aria-expanded={filtering === b.key} title={caption} aria-label={caption}>
            <Icone k="filter_alt" />
          </button>
          {#if filtering === b.key}
            <button class="veil" onclick={() => (filtering = '')} aria-label="Fermer le filtre"></button>
            <div class="menu">
              <!-- Tout ou rien, d'un clic. -->
              <div class="allno">
                <button onclick={() => choose(key, PRIO.map((_, p) => p))}>Tout</button>
                <button onclick={() => choose(key, [])}>Aucun</button>
              </div>
              {#each PRIO as name, p}
                <label>
                  <input type="checkbox" checked={app.ui[key].includes(p)} onchange={() => toggle(key,p)} />
                  <span class="p" class:p0={p === 0} style="--c: var(--p{p})">{name}</span>
                  <span class="n">{pool.filter((t) => prioOf(t) === p).length}</span>
                </label>
              {/each}
            </div>
          {/if}
        </div>
      {#if b.key === 'todo'}
        <button class="tool" onclick={() => (legend = !legend)} title="Les icônes" aria-label="Les icônes"><Icone k="palette" /></button>
      {/if}
      <button class="tool chev" onclick={() => fold(b.key)} aria-label={folded(b.key) ? 'Ouvrir' : 'Refermer'}>{folded(b.key) ? '▾' : '▴'}</button>
      <!-- Ce qu'on ajoute ici va ici. -->
      <Plus tip="Nouvelle tâche à terme" color={b.color} onclick={() => (adding = b.key)} />
    </div>
    {#if !folded(b.key)}
    {#if legend && b.key === 'todo'}
      <div class="legend"><GrilleIcones /></div>
    {/if}
    {#if !b.tasks.length}<p class="vide">{b.empty}</p>{/if}
    {#each b.tasks as t (t.id)}
      {@render row(t, b.key)}
    {/each}
    {/if}
  </section>

  {/each}
  {#snippet row(t, box, avant = null, duree = 0, apres = null)}
    {#if fromPublier(t)}
      <Video {t} {said} {avant} {duree} {apres} open={open === t.id} flip={() => (open = open === t.id ? null : t.id)} />
    {:else}
      {@const k = typeOf(t)}
      {@const look = lookOf(t)}
      {@const c = lookColor(look)}
      {@const fini = isDone(t)}
      <div class="row task" class:fini class:avant={avant}>
        {@render avant?.()}
        <button class="check" style="--c: {c}" onclick={() => tick(t)}
          aria-label={fini ? 'Rouvrir' : 'Terminer'}>{fini ? '●' : '○'}</button>
        <button class="line" onclick={() => (open = open === t.id ? null : t.id)}>
          <Pastille {t} />
          <span class="lbl"><Nom {duree} {fini}>{dailyTitle(t, now, app.doc.tasks)}</Nom>{#if seRefait(t) && themeSay(t, now)}<small class="theme">{themeSay(t, now)}</small>{/if}</span>
          <!-- Posée un jour à venir, elle attend ici : son jour se lit sur sa ligne. -->
          {#if !repeats(t) && t.pickedOn > ymd(now)}<span class="when">{shortDay(t.pickedOn)}</span>{/if}
          {#if runs(t)}
            {@const days = daysLeft(t)}
            <span class="dead" class:red={days <= 1} class:warn={days > 1 && days <= 7}>
              {deadlineLabel(t).replace('avant le ', '')} · {days < 0 ? `dépassée de ${-days} j` : days === 0 ? "aujourd'hui" : days === 1 ? 'demain' : `J-${days}`}
            </span>
          {/if}
          {#if counts(t) && (countGoal(t) || countOn(t, now))}<span class="when">{countOn(t, now)}{countGoal(t) ? `/${countGoal(t)}` : ''}</span>{/if}
          {#if (t.subs ?? []).length && !counts(t)}<span class="when">{subsDoneOn(t, now)}/{(t.subs ?? []).length}</span>{/if}
          <!-- Plusieurs priorités à la fois : chaque ligne dit la sienne, sauf ouverte, où elle se lit juste dessous. Dans la
               journée, c'est l'heure qui compte. Son rythme ne se lit qu'ouverte. -->
          {#if open !== t.id && box === 'todo'}<span class="p" class:p0={prioOf(t) === 0} style="--c: var(--p{prioOf(t)})">{PRIO[prioOf(t)]}</span>{/if}
        </button>
        {#if open === t.id}<Corbeille {t} {said} />{/if}
        {@render apres?.()}
      </div>
      {#if open === t.id && editing === t.id}
        <!-- Sa fiche : titre, type, sous-tâches, rythme, compte, points. -->
        <div class="body"><Task {t} bare drag={false} onclose={() => (editing = null)} /></div>
      {:else if open === t.id}
        <div class="body">
          <!-- D'abord ce qu'on en fait (sa priorité, demain, l'échanger, la modifier) : rien à chercher sous ses idées. -->
          <div class="prios">
            {#each PRIO as name, p}
              <button class:on={prioOf(t) === p} style="--c: var(--p{p})" aria-pressed={prioOf(t) === p} onclick={() => rank(t, p)}>{name}</button>
            {/each}
            <span class="gap"></span>
            <Gestes {t} {said} calendrier={!apres} onedit={() => { writing = ''; editing = t.id; }} />
          </div>
          {#if (repeats(t) || (seRefait(t) && pickedToday(t))) && !fini}
            <button class="topic" onclick={() => (theming = t.id)}><Icone k="lightbulb" c="#e9a217" /> {themeSay(t, now) || 'Choisir le thème'}</button>
          {/if}
          {#if t.meta?.formatIdees && !fini}<Fiche task={t} {said}/>{/if}
          <!-- Son icône dit déjà ce qu'elle est : pas de redite, seulement son rythme. -->
          {#if repeats(t)}<div class="chips"><span class="chip"><Icone k="autorenew" /> {cap(repeatLabel(t))}</span></div>{/if}
          <!-- Ce que la tâche porte elle-même : le script du jour, son hook, sa description. -->
          {#if writing === t.id + '|'}
            <Textes {t} onclose={() => wrote('', false)} />
          {:else if textsFrom(t.meta, k).any}
            <Cartes x={textsFrom(t.meta, k)} color={c} {t} flush />
          {/if}
          <!-- Les sous-tâches : c'est le travail. Une vidéo montre son idée sous son nom,
               et s'ouvre sur les mêmes cartes. -->
          {#each (t.subs ?? []) as s}
            {@const key = t.id + '|' + s.title}
            {@const x = textsFrom(s.parts, k, { note: s.note, others: true })}
            {@const shown = openSubs.has(key)}
            <!-- Cochée aujourd'hui : la case d'une tâche qui revient repart de zéro chaque jour. -->
            {@const ticked = subDoneOn(t, s, now)}
            <!-- Une vidéo vide attend d'être remplie : un clic dessus ouvre de quoi l'écrire. -->
            <div class="subline">
              <button class="tick" style="color: {ticked ? 'var(--ok)' : c}" onclick={() => tickSub(t, s)}
                aria-label="{ticked ? 'Rouvrir' : 'Terminer'} {s.title}">{ticked ? '●' : '○'}</button>
              <button class="subname" class:done={ticked} onclick={() => (x.any ? flipSub(key) : k === 'video' ? (writing = key) : tickSub(t, s))}>
                <span class="names">
                  <b>{s.title}</b>
                  {#if !shown && x.hook}<small>{x.hook}</small>{/if}
                </span>
                {#if x.any}<span class="chev">{shown ? '▴' : '▾'}</span>{/if}
              </button>
              {#if hasScript(k) && !x.full && (k === 'video' || x.any)}
                <button class="pen" onclick={() => (writing = writing === key ? '' : key)}
                  title="Écrire son script, son hook, sa description" aria-label="Écrire les textes de {s.title}"><Icone k="edit" /></button>
              {/if}
            </div>
            {#if writing === key}
              <Textes {t} {s} onclose={(saved) => wrote(key, saved)} />
            {:else if x.any && shown}<Cartes {x} color={c} {t} {s} />{/if}
          {/each}
          {#each (writing === t.id + '|' ? [] : filledFields(t)) as [key, label]}
            <h4>{label}</h4>
            <Note text={String(t.meta[key])} />
          {/each}
          {#if (!t.meta?.formatIdees || fini) && instructions(t)}<div class="note"><Note text={instructions(t)} /></div>{/if}
          {#if repeats(t) || counts(t)}<p class="sect"><Icone k="date_range" /> Cette semaine</p>{/if}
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
            <button class="count" onclick={() => tick(t)}>
              <b># {countSay(t, countOn(t, now))}{countGoal(t) ? ` sur ${countGoal(t)}` : ''} aujourd'hui</b> <span style="color: {c}" title="Modifier"><Icone k="edit" /></span>
            </button>
          {/if}
          {#each t.links ?? [] as u}<a class="link" href={u} target="_blank" rel="noreferrer">{u}</a>{/each}
          <!-- Les textes qui se remplissent à la main. -->
          {#if ownWrite(t, k) && writing !== t.id + '|'}
            <button class="act" style="--c: {c}" onclick={() => (writing = t.id + '|')}>
              <Icone k="edit_note" /> {textsFrom(t.meta, k).any || filledFields(t).length ? 'Modifier les textes' : hasScript(k) ? 'Écrire le script' : 'Remplir la fiche'}
            </button>
          {/if}
        </div>
      {/if}
    {/if}
  {/snippet}
  <Sante7 />
</div>

{#if library}<Carnet close={()=>library=false}/>{/if}
{#if theming}
  {@const target = app.doc.tasks.find(t=>t.id===theming && !t.deleted)}
  {#if target}<Theme t={target} day={now} close={()=>theming=null}/>{/if}
{/if}
{#if picking}
  {@const target = app.doc.tasks.find(t=>t.id===picking && !t.deleted)}
  {#if target && !isDone(target)}
    <Idees task={target} close={()=>picking=null} choose={done=>finish(target,done)}/>
  {/if}
{/if}
{#if counting}
  <Compte task={counting} day={now} n0={realisees.length} close={() => {countingId = null; realisees = []}}
    beforeSave={(t,n)=> !n || !realisees.length || (!isDone(t) && archiveDone(t,realisees,ymd(now)))}
    done={(t, before) => said(`Fait : ${t.title}`, () => setCount(t, before))} />
{/if}
{#if adding === 'rappel'}<Rappel close={() => (adding = '')} done={said} />
{:else if adding}<Saisie into={adding} {heure} close={() => { adding = ''; heure = null; }} rappel={() => (adding = 'rappel')} {reprendre} {said} {edit} />{/if}
{#if reprise}
  {@const { y, h, la } = reprise}
  {#if y.tache && seRefait(y.tache)}<Theme t={y.tache} day={now} heure={h} close={() => (reprise = null)} fait={posee(y.nom)} />
  {:else}<Heure x={y} jour={now} pose={!la || !!y.tache} ajout={!la} debut={h} close={() => (reprise = null)} {said} />{/if}
{/if}
{#if rappel}{#key rappel.id}<Rappel event={rappel} close={() => (rappel = null)} done={said} />{/key}{/if}
{#if past}<Historique close={() => (past = false)} />{/if}
{#if shown}<Evenement event={shown} modifier={editer} close={() => (shown = null)} {said} />{/if}
{#if block}{#key block}<Bloc id={block.id} orig={block.orig} close={() => (block = null)} {said} />{/key}{/if}

<style>
  @media(max-width:390px){.card div.top{padding:5px 3px;gap:2px}.top .tool{padding:6px}}


  .task .lbl {font-size:14px;font-weight:600}
  .row.task.avant{padding:2px 8px 2px 4px}
  .row.task.avant .line{padding:2px 0}
  .theme{display:block;font-size:12.5px;line-height:1.3;font-weight:500;color:var(--sub);overflow:hidden;text-overflow:ellipsis}
  .topic{display:flex;align-items:center;gap:7px;margin:6px 0 8px;padding:4px 0;border:none;background:none;color:inherit;font:inherit;font-size:14px;font-weight:700;text-align:left;cursor:pointer}
  @media(max-width:480px){.row.task .line{gap:6px}.row.task + .body{padding:10px 12px}.menu label{min-height:40px}}

  .scroll { overflow: auto; padding: 4px 10px 150px; display: flex; flex-direction: column; gap: 12px; }
  .card { border: 1px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--card); flex: none;
          padding: 10px 10px 13px 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, .04); }
  .top { width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 10px;
         padding: 10px 14px; background: var(--soft); text-align: left; border: none; font: inherit; }
  div.top { padding: 6px 8px 6px 14px; gap: 4px; }
  .top .name { flex: 1; display: flex; align-items: center; justify-content: space-between; gap: 8px; text-align: left; border: none; background: none; font: inherit; padding: 4px 0; cursor: pointer; }
  .top .tool { border: none; background: none; font-size: 16px; line-height: 1; padding: 6px 7px; border-radius: 8px; cursor: pointer; }
  .top .tool:hover { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  div.top .count { margin-right: 4px; }
  .count { font-weight: 800; color: var(--sub); white-space: nowrap; }
  .vide { padding: 14px; color: var(--sub); margin: 0; }
  .row { display: flex; align-items: center; gap: 8px; padding: 4px 12px; border-top: 1px solid var(--line); }
  .lbl { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 600; }
  .when { font-size: 12.5px; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .check { width: 28px; height: 28px; border-radius: 50%; border: none; background: none; color: var(--c);
           font-size: 20px; line-height: 1; cursor: pointer; flex: none; }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; background: none; border: none;
          font: inherit; color: inherit; text-align: left; cursor: pointer; padding: 5px 0; }
  .task.fini .lbl { color: var(--sub); }
  .body { padding: 2px 14px 12px 60px; border-top: 1px solid var(--line); }
  .body h4 { margin: 10px 0 2px; font-size: 11px; letter-spacing: .6px; text-transform: uppercase; color: var(--sub); }
  .link { display: block; font-size: 13px; color: var(--sub); overflow: hidden; text-overflow: ellipsis; }
  .legend { padding: 8px 10px; border-top: 1px solid var(--line); }
  .vide {
    margin: 0;
    padding: 12px 14px;
    color: var(--sub);
    font-size: 13.5px;
    line-height: 1.45;
  }
  .chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 2px 0 8px; }
  .chip { display: inline-flex; align-items: center; gap: 5px; flex: 0 1 auto; min-width: 0; padding: 3px 10px; border-radius: 14px; white-space: normal;
          border: 1px solid var(--line); font-size: 12px; font-weight: 800; color: var(--sub); }
  .p { font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; flex: none;
       color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
  .card.loose { overflow: visible; } /* le menu du filtre dépasse de la boîte */
  .filter { position: relative; }
  .filter .tool { color: var(--sub); }
  .filter .tool.hides { color: #3b82f6; }
  .veil { position: fixed; inset: 0; z-index: 19; background: none; border: none; cursor: default; }
  .menu { position: absolute; right: 0; top: calc(100% + 6px); z-index: 20; padding: 6px; border-radius: 14px;
          background: var(--card); border: 1px solid var(--line); box-shadow: 0 10px 30px rgba(0, 0, 0, .28); }
  .allno { display: flex; gap: 8px; padding: 4px 4px 10px; margin-bottom: 6px; border-bottom: 1px solid var(--line); }
  .allno button { flex: 1; padding: 7px 14px; border-radius: 10px; border: 1.5px solid var(--line); font-size: 13.5px; font-weight: 800; }
  .allno button:hover { background: var(--soft); }
  .menu label { display: flex; align-items: center; gap: 12px; padding: 8px 12px; border-radius: 9px; cursor: pointer; }
  .menu label:hover { background: var(--soft); }
  .menu input { width: 17px; height: 17px; margin: 0; accent-color: #3b82f6; cursor: pointer; }
  .menu .n { min-width: 24px; margin-left: 12px; text-align: right; font-size: 13.5px; font-weight: 800; color: var(--sub); }
  .prios { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 2px 0 8px; }
  .prios .gap { flex: 1; }
  .note { font-size: 13.5px; }
  .prios > button { padding: 5px 14px; border-radius: 99px; border: 1.5px solid var(--line); background: none; font: inherit;
                  font-size: 13px; font-weight: 700; color: var(--sub); cursor: pointer; }
  .prios > button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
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
  .act { --c: var(--sub); margin-top: 12px; font-size: 13px; font-weight: 800; padding: 6px 13px; border-radius: 99px;
    background: color-mix(in srgb, var(--c) 14%, transparent); }
  .act:hover { background: color-mix(in srgb, var(--c) 24%, transparent); }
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
</style>
