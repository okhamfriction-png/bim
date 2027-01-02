<script>
  // À venir : les jours qui viennent, un par un. On choisit un jour, on voit ce qui revient ce jour-là,
  // et on pose un thème sur chaque tâche. Le « + » ajoute au jour choisi une tâche qui n'y vient pas d'habitude,
  // ou une tâche du To do ; la croix en retire une de ce jour-là seulement. Chaque tâche a son heure, et la barre dit
  // si la journée fait ses huit heures de travail. Le matin venu, tout est dans Today.
  // Même section que lib/avenir.dart.
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Plus from './Plus.svelte';
  import Theme from './Theme.svelte';
  import Huit from './Huit.svelte';
  import Heure from './Heure.svelte';
  import Task from './Task.svelte';
  import VideoReglages from './VideoReglages.svelte';
  import { fromPublier } from './video.js';
  import { app, saveUi, ymd, addDays, dateOf, repeats, plannedOn, prepared, dropDay, hm, backOn, skippedOn, deadlineOf, kidsWeek, weekName, PRIO, prioOf } from './store.svelte.js';
  import { dailyTitle } from './idees.js';
  import { themeSay, seRefait, seReprend } from './themes.js';
  import { daysAhead } from './calendrier.js';
  import { aPlacer, ditMise, placee } from './heures.js';
  import Nom from './Nom.svelte';
  import { journee } from './journee.js';

  let { said = () => {}, ouvrir = null } = $props(); // ouvrir : la fiche d'un bloc ou d'un événement
  const LETTERS = ['D', 'L', 'M', 'M', 'J', 'V', 'S'];
  const long = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const short = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  const tomorrow = $derived(addDays(new Date(app.now), 1));
  let picked = $state('');
  // Le jour regardé : demain à l'ouverture, et dès que celui qu'on regardait est arrivé.
  const key = $derived(picked < ymd(tomorrow) ? ymd(tomorrow) : picked);
  const day = $derived(dateOf(key));
  const lines = $derived(journee(day));
  const rows = $derived(lines.filter((x) => x.tache));
  const list = $derived(rows.map((x) => x.tache));
  const rest = $derived(app.doc.tasks
    .filter((t) => !t.deleted && !t.meta?.apercuIdees && t.meta?.agenda == null && seReprend(t) && !list.includes(t))
    .sort((a, b) => prioOf(a) - prioOf(b) || (a.rank ?? 0) - (b.rank ?? 0)));
  const folded = $derived((app.ui.folded ?? []).includes('avenir'));
  function fold() {
    const l = app.ui.folded ?? [];
    app.ui.folded = folded ? l.filter((x) => x !== 'avenir') : [...l, 'avenir'];
    saveUi();
  }
  let theming = $state(null); // l'id de la tâche dont on choisit l'heure et le thème
  const themed = $derived(app.doc.tasks.find((t) => t.id === theming && !t.deleted));
  let editing = $state(null); // la tâche simple dont la fiche est ouverte
  let adding = $state(false);
  let hour = $state(null); // { x, pose } : la ligne dont on choisit l'heure
  function add(t) {
    adding = false;
    if (skippedOn(t, day)) {
      // Retirée de ce jour, elle y revient comme elle était.
      backOn(t, day);
      if (plannedOn(day).includes(t)) return;
    }
    seRefait(t) ? (theming = t.id) : (hour = { x: aPlacer(t, day), pose: true });
  }
  // De ce jour-là seulement. La ligne s'en va : on dit où elle est, avec de quoi revenir en arrière.
  function drop(t) {
    const where = repeats(t) ? (key === ymd(tomorrow) ? 'Pas demain' : `Pas le ${short.format(day)}`)
      : deadlineOf(t) === key ? 'Sans date limite' : 'To do';
    said(`${where} : ${t.title}`, dropDay(t, day));
  }
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && (adding = false)} />
<section class="card">
  <div class="top">
    <button class="name" onclick={fold} aria-expanded={!folded} title={folded ? 'Ouvrir' : 'Refermer'}>
      <b><Icone k="event_note" c="#8b5cf6" /> À venir</b><span>{folded ? '▾' : '▴'}</span>
    </button>
    <!-- Refermée, elle s'ouvre : on voit le jour où ça va. -->
    <Plus tip="Ajouter à ce jour" color="#8b5cf6" onclick={() => { if (folded) fold(); adding = true; }} />
  </div>
  {#if !folded}
    <div class="days">
      {#each { length: daysAhead(new Date(app.now)) } as _, i}
        {@const d = addDays(tomorrow, i)}
        <button class:on={ymd(d) === key} class:end={d.getDay() === 0} aria-pressed={ymd(d) === key} aria-label={cap(long.format(d))}
          title={cap(long.format(d))} onclick={() => (picked = ymd(d))}>
          <small>{LETTERS[d.getDay()]}</small><b>{d.getDate()}</b><i class:set={prepared(d)}></i>
        </button>
      {/each}
    </div>
    <h4>{key === ymd(tomorrow) ? 'Demain · ' + long.format(day) : cap(long.format(day))}
      <span style="color: {kidsWeek(day) ? '#ec4899' : '#0ea5e9'}" title={weekName(day)}><Icone k={kidsWeek(day) ? 'family_restroom' : 'self_improvement'} /></span></h4>
    <Huit lignes={lines} jour={day} {said} {ouvrir} />
    {#each rows as x (x.cle)}
      {@const t = x.tache}
      {@const theme = seRefait(t) ? themeSay(t, day) : ''}
      <div class="row">
        <button class="h" onclick={() => (hour = { x, pose: false })} title={placee(x) ? "Changer l'heure" : "Choisir l'heure"}
          aria-label={placee(x) ? `${hm(x.debut)}, changer l'heure` : "Choisir l'heure"}>{#if placee(x)}{String(Math.floor(x.debut / 60)).padStart(2, '0') + ':' + String(x.debut % 60).padStart(2, '0')}{:else}<Icone k="more_time" c="#f59e0b" />{/if}</button>
        <button class="line" onclick={() => (seRefait(t) ? (theming = t.id) : (editing = editing === t.id ? null : t.id))}>
          <Pastille {t} />
          <span class="names"><Nom duree={placee(x) ? x.duree : 0}>{dailyTitle(t, day, app.doc.tasks)}</Nom>{#if theme}<small>{theme}</small>{/if}</span>
          {#if seRefait(t)}<span class="bulb" class:set={theme} title={theme ? 'Changer le thème' : 'Choisir le thème'}><Icone k="lightbulb" /></span>{/if}
        </button>
        <button class="x" onclick={() => drop(t)} title="Retirer de ce jour" aria-label="Retirer {t.title} de ce jour">✕</button>
      </div>
      {#if editing === t.id && !seRefait(t)}
        <div class="fiche">
          {#if fromPublier(t)}<VideoReglages {t} onclose={() => (editing = null)} />
          {:else}<Task {t} bare drag={false} onclose={() => (editing = null)} />{/if}
        </div>
      {/if}
    {/each}
  {/if}
</section>

{#if adding}
  <div class="veil" onclick={() => (adding = false)} role="presentation"></div>
  <div class="panel" role="dialog" aria-label="Ajouter à ce jour">
    <header><h3>{cap(long.format(day))}</h3><button class="x" onclick={() => (adding = false)} aria-label="Fermer">✕</button></header>
    <div class="list">
      {#each [['Retirées de ce jour', rest.filter((t) => repeats(t) && skippedOn(t, day))], ['Récurrentes', rest.filter((t) => seRefait(t) && !(repeats(t) && skippedOn(t, day)))], ['To do', rest.filter((t) => !seRefait(t))]] as [name, l] (name)}
        {#if l.length}<h4>{name}</h4>{/if}
        {#each l as t (t.id)}
          <button class="line pick" onclick={() => add(t)}>
            <Pastille {t} /><span class="names"><b>{t.title}</b></span>
            <span class="p" class:p0={prioOf(t) === 0} style="--c: var(--p{prioOf(t)})">{PRIO[prioOf(t)]}</span>
          </button>
        {/each}
      {/each}
      {#if !rest.length}<p>Tout est déjà dans ce jour.</p>{/if}
    </div>
  </div>
{/if}
{#if hour}{#key hour}<Heure x={hour.x} pose={hour.pose} jour={day} close={() => (hour = null)} {said} />{/key}{/if}
{#if themed}{#key theming + key}<Theme t={themed} {day} close={() => (theming = null)}
  fait={((task, d) => (m) => said(ditMise(m, task.title, { quand: `${cap(short.format(d))}, ` }), m.undo))(themed, day)} />{/key}{/if}

<style>
  .card { border: 1px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--card); flex: none; padding: 10px 10px 13px 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, .04); }
  button { font: inherit; color: inherit; background: none; border: none; cursor: pointer; }
  .top { display: flex; align-items: center; gap: 4px; padding: 6px 8px 6px 14px; background: var(--soft); }
  .name { flex: 1; display: flex; justify-content: space-between; align-items: center; padding: 4px 7px 4px 0; text-align: left; }
  .days { display: flex; gap: 5px; padding: 9px 12px; overflow-x: auto; scrollbar-width: thin; border-top: 1px solid var(--line); }
  .days button { flex: none; width: 42px; padding: 6px 0 5px; display: flex; flex-direction: column; align-items: center; border: 1.5px solid var(--line); border-radius: 14px; }
  .days button.end { margin-right: 9px; }
  .days button.on { border-color: #8b5cf6; background: color-mix(in srgb, #8b5cf6 18%, transparent); }
  .days small { font-size: 11.5px; line-height: 1.1; font-weight: 700; color: var(--sub); }
  .days b { font-size: 16px; line-height: 1.25; font-weight: 800; }
  .days i { width: 5px; height: 5px; border-radius: 50%; }
  .days i.set { background: #e9a217; }
  h4 { display: flex; justify-content: space-between; align-items: center; margin: 0; padding: 9px 14px; font-size: 14.5px; font-weight: 900; border-top: 1px solid var(--line); }
  h4 span { font-size: 17px; }
  .row { display: flex; align-items: center; padding: 0 8px 0 4px; border-top: 1px solid var(--line); }
  .h { flex: none; width: 60px; min-height: 36px; padding: 0; border-radius: 10px; text-align: center; font-size: 14px; font-weight: 600; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .h:hover { background: color-mix(in srgb, var(--sub) 12%, transparent); }
  .h :global(svg) { width: 19px; height: 19px; }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 11px; padding: 7px 0; text-align: left; }
  .names { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .names b { font-size: 14px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .names small { font-size: 12.5px; line-height: 1.3; color: var(--sub); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .bulb { font-size: 17px; padding: 4px 8px; color: var(--sub); opacity: .5; }
  .bulb.set { color: #e9a217; opacity: 1; }
  .line:hover .bulb { opacity: 1; }
  .fiche { padding: 2px 14px 12px; }
  .x { padding: 6px 10px; color: var(--sub); }
  .veil { position: fixed; inset: 0; z-index: 28; background: rgba(0, 0, 0, .35); }
  .panel { position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 29; width: min(520px, 94vw); max-height: 84vh; box-sizing: border-box;
           display: flex; flex-direction: column; padding: 14px 16px 12px; background: var(--card); border: 1px solid var(--line); border-radius: 18px; }
  header { display: flex; align-items: center; justify-content: space-between; }
  h3 { margin: 0; font-size: 17px; }
  .list { overflow: auto; }
  .list h4 { padding: 14px 0 2px; border: none; font-size: 13px; color: var(--sub); }
  .pick { width: 100%; }
  .pick:hover { background: color-mix(in srgb, var(--sub) 8%, transparent); }
  .p { font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; flex: none; color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
  p { color: var(--sub); }
</style>
