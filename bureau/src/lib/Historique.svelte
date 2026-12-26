<script>
  // L'historique : une journée passée, la veille à l'ouverture. D'abord ce qui est resté sans
  // coche, puis ce qui a été fait, avec son compte. Les flèches passent d'un jour à l'autre, les
  // pastilles élargissent à la semaine, au mois, à tout. Un clic sur une ligne montre ce qu'elle
  // portait ce jour-là ; un clic sur la coche la coche ou revient dessus. Le plus sous la journée note
  // ce qui a été fait sans être coché à temps.
  // Même fenêtre que sur le téléphone (HistorySheet, lib/tout.dart).
  import Icone from './Icone.svelte';
  import { app, ymd, dateOf, addDays, history, counts, countSay, repeats, toggleDone, reopen,
    toggleSub, togglePastSub, subDoneOn, noteOn, textsFrom } from './store.svelte.js';
  import { blankDaily, subsOn, keptOn, textsOn } from './jours.js';
  import { typeOf, taskColor, filledFields } from './types.js';
  import Pastille from './Pastille.svelte';
  import Cartes from './Cartes.svelte';
  import Compte from './Compte.svelte';
  import Note from './Note.svelte';
  import Saisie from './Saisie.svelte';

  let { close } = $props();
  let counting = $state(null); // { task, day } : le compte d'un jour qu'on corrige
  let adding = $state(false); // le plus sous la journée : une tâche faite ce jour-là

  const now = $derived(new Date(app.now));
  const today = $derived(ymd(now));
  const yesterday = $derived(ymd(addDays(now, -1)));
  // Les périodes : nombre de jours, aujourd'hui compris. 0 : tout. null : un seul jour, `day`.
  const SPANS = [[7, '7 jours'], [30, '30 jours'], [0, 'Tout']];
  let span = $state(null);
  let day = $state(ymd(addDays(new Date(app.now), -1)));
  let open = $state(new Set()); // les lignes dépliées, et leurs vidéos
  function flip(key) {
    const n = new Set(open);
    n.has(key) ? n.delete(key) : n.add(key);
    open = n;
  }

  const rows = $derived(
    span === null ? history(dateOf(day), dateOf(day))
      : history(span ? addDays(now, 1 - span) : null, now));
  const days = $derived.by(() => {
    const out = new Map();
    for (const e of rows) {
      if (!out.has(e.day)) out.set(e.day, []);
      out.get(e.day).push(e);
    }
    return [...out];
  });
  const sum = (l) => l.reduce((a, e) => a + e.points, 0);
  const long = (d) => dateOf(d).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const say = (d) =>
    d === today ? "Aujourd'hui" : d === yesterday ? `Hier · ${long(d)}` : long(d).replace(/^./, (c) => c.toUpperCase());

  /** La coche : faite, on revient dessus ; restée sans coche, on la rattrape ce jour-là. */
  function tick(e) {
    const t = e.task;
    if (counts(t)) counting = { task: t, day: dateOf(e.day) };
    else if (repeats(t)) toggleDone(t, dateOf(e.day));
    else reopen(t);
  }
  const body = (t) => !repeats(t) && !!(t.note || (t.links ?? []).length);
  const ticked = (t, s, d) => (repeats(t) && ymd(d) === today ? subDoneOn(t, s, d) : !!s.done);
</script>

<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Historique">
  <div class="head">
    <h3><Icone k="history" /> Historique</h3>
    <button class="x" onclick={close} aria-label="Fermer">✕</button>
  </div>
  <div class="spans">
    <button class:on={span === null && day === yesterday} onclick={() => { span = null; day = yesterday; }}>Hier</button>
    {#each SPANS as [n, label]}
      <button class:on={span === n} onclick={() => (span = n)}>{label}</button>
    {/each}
  </div>
  <div class="nav">
    {#if span === null}
      <button class="arrow" onclick={() => (day = ymd(addDays(dateOf(day), -1)))} aria-label="La veille" title="La veille">‹</button>
      <b class="mid">{say(day)}</b>
      <button class="arrow" disabled={day >= today} onclick={() => (day = ymd(addDays(dateOf(day), 1)))} aria-label="Le lendemain" title="Le lendemain">›</button>
    {:else}<b>Total</b>{/if}
    <span class="pts">{sum(rows)} <Icone k="sports_basketball" c="#f97316" /></span>
  </div>
  {#snippet plus()}
    <button class="plus" onclick={() => (adding = true)} title="Ajouter ce qui a été fait ce jour-là"
      aria-label="Ajouter ce qui a été fait ce jour-là">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14" /></svg>
    </button>
  {/snippet}
  {#if !rows.length}
    <p class="vide">{span === null ? 'Rien ce jour-là.' : 'Ce que tu coches arrive ici.'}</p>
    {#if span === null}{@render plus()}{/if}
  {:else}
    <div class="list">
      {#each days as [d, list] (d)}
        {#if span !== null}
          <div class="day"><b>{say(d)}</b><span class="pts">{sum(list)} <Icone k="sports_basketball" c="#f97316" /></span></div>
        {/if}
        {#each list as e (e.task.id + e.day + (e.step ?? ''))}
          {@const t = e.task}
          {@const on = dateOf(e.day)}
          {@const key = t.id + '|' + e.day}
          {@const k = typeOf(t)}
          {@const c = taskColor(t)}
          <!-- Les vidéos du jour se lisent « 2/4 » ; le reste dit ce qu'il a compté. -->
          {@const vids = blankDaily(t) && (keptOn(t, on) || e.day === today || !e.kept) ? subsOn(t, on) : []}
          {@const n = vids.filter((s) => ticked(t, s, on)).length}
          {#if e.step}
            <!-- Une étape validée dans Publier : elle se lit, elle ne se décoche pas d'ici. -->
            <div class="row"><span class="check fixe">●</span>
              <div class="line fixe"><Pastille {t} /><span class="names"><b>{t.title}</b><small>{e.step}</small></span></div></div>
          {:else}
          <div class="row">
            <!-- Vert : faite. Rouge, vide : restée sans coche. Entre les deux : commencée. -->
            <button class="check" class:missed={!e.kept} onclick={() => tick(e)}
              title={!e.kept ? 'La cocher ce jour-là' : counts(t) ? 'Modifier le compte' : 'Remettre à faire'}
              aria-label={!e.kept ? 'La cocher ce jour-là' : counts(t) ? 'Modifier le compte' : 'Remettre à faire'}>
              {!e.kept ? '○' : e.part ? '◐' : '●'}</button>
            <button class="line" onclick={() => flip(key)}>
              <Pastille {t} />
              <span class="lbl" class:full={open.has(key)}>{t.title}</span>
              {#if vids.length}<span class="when">{n}/{vids.length}</span>
              {:else if e.count > 0}<span class="when">{countSay(t, e.count)}</span>{/if}
              <span class="chev">{open.has(key) ? '▴' : '▾'}</span>
            </button>
          </div>
          {#if open.has(key)}
            {@const own = textsOn(t, on)}
            {@const subs = subsOn(t, on)}
            {@const fields = filledFields(t)}
            {@const note = noteOn(t, on)}
            <div class="body">
              {#each subs as s, i}
                {@const x = textsFrom(s.parts, k, { note: s.note, others: true })}
                {@const id = key + '|' + i}
                {@const yes = ticked(t, s, on)}
                <div class="sub">
                  <button class="tick" style="color: {yes ? 'var(--ok)' : c}"
                    onclick={() => (repeats(t) && e.day !== today ? togglePastSub(t, i, on) : toggleSub(t, s))}
                    aria-label="{yes ? 'Rouvrir' : 'Terminer'} {s.title}">{yes ? '●' : '○'}</button>
                  <button class="subname" disabled={!x.any} onclick={() => flip(id)}>
                    <span class="names"><b>{s.title}</b>
                      {#if !open.has(id) && (x.hook || (k === 'video' && !x.any))}<small>{x.hook || 'Vide'}</small>{/if}
                    </span>
                    {#if x.any}<span class="chev">{open.has(id) ? '▴' : '▾'}</span>{/if}
                  </button>
                </div>
                {#if x.any && open.has(id)}<Cartes {x} color={c} />{/if}
              {/each}
              {#if own.any}<Cartes x={own} color={c} flush />{/if}
              {#each fields as [f, label]}<h4>{label}</h4><Note text={String(t.meta[f])} />{/each}
              {#if note}<Note text={note} />{/if}
              <!-- La note d'une tâche qui revient est une consigne de tous les jours : pas ici. -->
              {#if body(t) && t.note}<Note text={t.note} />{/if}
              {#each (body(t) ? t.links ?? [] : []) as u}<a class="link" href={u} target="_blank" rel="noreferrer">{u}</a>{/each}
              {#if !subs.length && !own.any && !fields.length && !note && !body(t)}
                <p class="rien">Rien d'écrit.</p>
              {/if}
            </div>
          {/if}
          {/if}
        {/each}
      {/each}
      {#if span === null}{@render plus()}{/if}
    </div>
  {/if}
</div>

{#if counting}
  <Compte task={counting.task} day={counting.day} close={() => (counting = null)} />
{/if}
{#if adding}<Saisie doneOn={day} close={() => (adding = false)} />{/if}

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 8; }
  .panel {
    position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 9;
    width: min(620px, 94vw); max-height: 86vh; background: var(--card); border: 1px solid var(--line);
    border-radius: 18px; padding: 16px 16px 12px; display: flex; flex-direction: column;
  }
  .head { display: flex; align-items: center; justify-content: space-between; padding: 0 4px 8px; }
  h3 { margin: 0; font-size: 17px; }
  .x { border: none; background: none; font-size: 16px; color: var(--sub); cursor: pointer; padding: 4px 8px; }
  .spans { display: flex; flex-wrap: wrap; gap: 6px; padding: 0 2px; }
  .spans button { border: 1.5px solid var(--line); border-radius: 99px; padding: 5px 14px; background: none;
                  font: inherit; font-size: 13.5px; font-weight: 700; color: var(--ink); cursor: pointer; }
  .spans button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 20%, transparent); }
  .nav { display: flex; align-items: center; gap: 6px; padding: 10px 6px 4px; min-height: 48px; }
  .nav b { flex: 1; font-size: 15px; font-weight: 900; }
  .nav .mid { text-align: center; }
  .arrow { width: 34px; height: 34px; border: none; border-radius: 50%; background: none; color: var(--ink);
           font-size: 24px; line-height: 1; cursor: pointer; }
  .arrow:hover:not(:disabled) { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  .arrow:disabled { opacity: .2; cursor: default; }
  .vide { color: var(--sub); margin: 6px 4px 12px; }
  .plus { display: grid; place-items: center; width: 40px; height: 40px; margin: 10px auto 6px; border-radius: 50%;
          border: 2px solid var(--accent); background: none; color: var(--accent); cursor: pointer; flex: none; }
  .plus:hover { background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .plus svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2.4; stroke-linecap: round; }
  .list { overflow: auto; }
  .day { display: flex; justify-content: space-between; align-items: center; padding: 14px 6px 4px;
         font-size: 13px; color: var(--sub); }
  .day b { font-weight: 900; }
  .pts { font-weight: 900; color: var(--ok); white-space: nowrap; }
  .row { display: flex; align-items: center; gap: 5px; padding: 1px 4px; }
  .check { border: none; background: none; font-size: 20px; line-height: 1; color: var(--ok); cursor: pointer; padding: 2px 4px; }
  .check.missed { color: var(--p0); }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 9px; padding: 5px 6px; border: none; border-radius: 10px;
          background: none; font: inherit; color: var(--ink); text-align: left; cursor: pointer; }
  .line:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  .fixe, .line.fixe:hover { cursor: default; background: none; }
  .fixe .names b { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .lbl { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 700; }
  .lbl.full { white-space: normal; }
  .when { font-size: 12.5px; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .chev { font-size: 15px; color: var(--sub); }
  .body { padding: 0 6px 12px 42px; }
  .body h4 { margin: 10px 0 2px; font-size: 12px; color: var(--sub); }
  .sub { display: flex; align-items: center; gap: 5px; }
  .tick { background: none; border: none; font-size: 19px; line-height: 1; cursor: pointer; padding: 2px; }
  .subname { flex: 1; min-width: 0; display: flex; justify-content: space-between; align-items: center; gap: 10px;
             background: none; border: none; border-radius: 10px; font: inherit; color: var(--ink); text-align: left;
             padding: 5px 6px; cursor: pointer; }
  .subname:disabled { cursor: default; color: var(--ink); opacity: 1; }
  .subname:hover:not(:disabled) { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  .names { display: flex; flex-direction: column; min-width: 0; }
  .names b { font-size: 14.5px; font-weight: 700; }
  .names small { font-size: 13px; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .link { display: block; font-size: 13px; color: var(--sub); overflow: hidden; text-overflow: ellipsis; }
  .rien { margin: 2px 0; font-size: 13.5px; color: var(--sub); }
</style>
