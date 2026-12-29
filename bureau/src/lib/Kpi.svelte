<script>
  // La page Statistiques. Elle s'ouvre sur la semaine en cours, et les flèches remontent le temps : en
  // haut les filtres, puis un camembert de ce qui a été fait, ce qui ne l'a pas été, les semaines côte
  // à côte, et la santé tout en bas. Un clic sur un genre de tâche filtre toute la page, un clic sur une
  // barre ouvre sa semaine, et « Comparer » en met deux face à face (Comparer.svelte). Les calculs sont
  // dans stats.js ; même page sur le téléphone (lib/kpi.dart).
  import { stats, FAMILIES, SORTS, shortMonth, whenOf } from './stats.js';
  import { CATS, HEALTH, addDays, ymd, dateOf } from './store.svelte.js';
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Donut from './Donut.svelte';
  import Colonnes from './Colonnes.svelte';
  import Comparer from './Comparer.svelte';
  import Ecart from './Ecart.svelte';

  let month = $state(false), sort = $state(''), family = $state('');
  let at = $state.raw(null); // le lundi de la semaine regardée ; null : celle en cours
  let compare = $state(false), vs = $state.raw(null); // deux périodes face à face, et le lundi de l'autre
  let versus = $state('same'); // à quoi comparer : la même sorte de semaine, ou celle d'avant
  let day = $state(null), over = $state(null); // le jour cliqué, le jour survolé
  let more = $state(false); // les tâches faites une seule fois, dépliées
  let wide = $state(0); // sur grand écran, les trois camemberts ont la même taille
  const petit = $derived(wide >= 900 ? 176 : 124);

  const s = $derived(stats());
  const span = $derived(s.pick({ month, sort, at }));
  const list = $derived(month ? s.months() : s.weeks(sort));
  const i = $derived(list.findIndex((x) => x.id === span?.id));
  const f = $derived({ sort, family });
  const go = (x) => { at = s.anchor(x); day = null; };
  const only = (k) => { family = family === k ? '' : k; day = null; };

  const kids = $derived(span ? s.kidsOn(span.from) : false);
  const when = $derived(span ? whenOf(s, span) : '');

  const by = $derived(span ? s.byFamily(span, sort) : {});
  const total = $derived(Object.values(by).reduce((a, b) => a + b, 0));
  const pts = $derived(family ? by[family] ?? 0 : total);
  const r = $derived(span ? s.refs(span, sort) : {});
  const refs = $derived([
    r.same && ['same', `Dernière ${kids ? 'avec' : 'sans'} enfants`, r.same],
    r.before && ['before', month ? r.before.label.split(' ')[0] : "Semaine d'avant", r.before],
  ].filter(Boolean));
  const chosen = $derived(refs.find((x) => x[0] === versus) ?? refs[0]);
  const ref = $derived(chosen ? s.byFamily(s.fair(span, chosen[2]).b, sort) : null);
  const face = $derived(span ? s.rival(span, { sort, at: vs }) : null);
  // En face, d'office : la semaine à laquelle celle-ci se comparait déjà.
  function toggle() {
    compare = !compare;
    vs = chosen ? s.anchor(chosen[2]) : null;
    day = null;
  }
  const h = $derived(span ? s.health(span, { sort }) : null);

  const t = $derived(span ? s.tally(span, f) : null);
  // Un pourcentage ne dit quelque chose que si des tâches étaient attendues ces jours-là.
  const tracked = $derived(!!t?.rituals.length);
  const STATES = [['full', 'Faites', 'check_circle', '#22c55e'], ['part', 'En partie', 'timelapse', '#f59e0b'], ['missed', 'Pas faites', 'cancel', '#ef4444']];
  const CAT = { Mission: ['#3b82f6', 'work'], Contenu: ['#f59e0b', 'play_circle'], Destiny: ['#a855f7', 'theater_comedy'], Personnel: ['#22c55e', 'person'], Parking: ['#94a3b8', 'local_parking'] };
  const catsOn = $derived(CATS.filter((c) => t?.byCat[c]));
  const of = $derived(family ? `Points · ${FAMILIES[family].name}` : 'Points');

  // Les huit dernières ; plus loin dans le passé, la fenêtre commence à celle qu'on regarde.
  const shown = $derived(list.length - i <= 8 ? list.slice(-8) : list.slice(i, i + 8));
  const spans = $derived(shown.map((w) => ({
    label: month ? shortMonth(w.from) : `${w.from.getDate()}/${w.from.getMonth() + 1}`, name: w.label, on: w.id === span.id,
    parts: month
      ? Object.keys(SORTS).filter((x) => !sort || x === sort).map((x) => [s.points(w, { sort: x, family }), SORTS[x].color])
      : [[s.points(w, { family }), SORTS[s.kidsOn(w.from) ? 'avec' : 'sans'].color]],
  })));

  const D = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const long = (d) => d.toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const sum = (m) => Object.values(m).reduce((a, b) => a + b, 0);
  const jours = $derived(span ? s.byDay(span, f) : []);
  const best = $derived(Math.max(0, ...jours.map(sum)));
  // Ce qu'il y a dans la barre survolée ou cliquée ; d'office, le meilleur jour.
  const seen = $derived(over ?? day);
  const said = $derived(seen ?? (best ? jours.findIndex((m) => sum(m) === best) : -1));
  const days = $derived(jours.map((m, j) => ({
    label: month ? (j === 0 || (j + 1) % 5 === 0 ? `${j + 1}` : '') : `${D[j]} ${addDays(span.from, j).getDate()}`,
    name: long(addDays(span.from, j)), on: j === day, parts: Object.entries(m).map(([k, n]) => [n, FAMILIES[k].color]),
  })));
</script>

{#snippet chip(label, icon, color, on, tap, close = false)}
  <button type="button" class="chip" class:on aria-pressed={on} style="--c: {color}" onclick={tap}><Icone k={icon} />{label}{#if close}<Icone k="close" />{/if}</button>
{/snippet}
{#snippet row(task, end)}
  <div class="row"><Pastille t={task} size={26} /><span class="name" title={task.title}>{task.title}</span>{@render end()}</div>
{/snippet}

<svelte:window bind:innerWidth={wide} />

<div class="scroll">
  <div class="page">
    <!-- Les filtres, tout en haut -->
    <div class="filters">
      <div class="seg">
        <button type="button" class:on={!month} aria-pressed={!month} onclick={() => { month = false; day = null; }}>Semaine</button>
        <button type="button" class:on={month} aria-pressed={month} onclick={() => { month = true; day = null; }}>Mois</button>
      </div>
      {@render chip('Comparer', 'compare_arrows', 'var(--accent)', compare, toggle, compare)}
      <div class="chips">
        {@render chip('Toutes', 'apps', 'var(--accent)', !sort, () => { sort = ''; day = null; })}
        {#each Object.entries(SORTS) as [k, x]}{@render chip(x.name, x.icon, x.color, sort === k, () => { sort = k; day = null; })}{/each}
      </div>
      {#if family}{@render chip(FAMILIES[family].name, FAMILIES[family].icon, FAMILIES[family].color, true, () => only(family), true)}{/if}
    </div>

    {#if !span}
      <p class="none">Pas encore de semaine {sort} les enfants.</p>
    {:else if compare && !face}
      <p class="none">Il faut deux {month ? 'mois' : 'semaines'} pour comparer.</p>
    {:else if compare}
      <Comparer {s} a={span} b={face} {list} {sort} {family} {only} onA={go} onB={(x) => (vs = s.anchor(x))} />
    {:else}
      <div class="period">
        <button type="button" class="arrow" disabled={i <= 0} title={month ? "Le mois d'avant" : "La semaine d'avant"} aria-label={month ? "Le mois d'avant" : "La semaine d'avant"}
          onclick={() => go(list[i - 1])}><Icone k="chevron_left" /></button>
        <div><h3>{span.label}</h3>
          <p>{when}{#if !month}&nbsp; · &nbsp;<Icone k={SORTS[kids ? 'avec' : 'sans'].icon} c={SORTS[kids ? 'avec' : 'sans'].color} /> {SORTS[kids ? 'avec' : 'sans'].name}{/if}</p></div>
        <button type="button" class="arrow" disabled={i >= list.length - 1} title={month ? "Le mois d'après" : "La semaine d'après"} aria-label={month ? "Le mois d'après" : "La semaine d'après"}
          onclick={() => go(list[i + 1])}><Icone k="chevron_right" /></button>
      </div>

      <section class="box done">
        <h4><Icone k="donut_large" c="#16a34a" /> Ce que j'ai fait</h4>
        <div class="pad">
          <div class="hero">
            <Donut parts={Object.entries(by).map(([k, n]) => [k, FAMILIES[k].name, n, FAMILIES[k].color])} size={176} thick={27}
              center={pts} under={family ? FAMILIES[family].name : pts > 1 ? 'points' : 'point'} only={family} pick={only} id={span.id + sort} />
            <div class="refs">
              {#if !refs.length}<p class="muted">{month ? 'Premier mois compté' : 'Première semaine comptée'}</p>{/if}
              {#each refs as [k, name, x]}
                {@const n = s.points(s.fair(span, x).b, f)}
                <button type="button" class="ref" class:on={refs.length > 1 && chosen[0] === k} disabled={refs.length < 2} aria-pressed={chosen[0] === k} onclick={() => (versus = k)}>
                  <Ecart d={pts - n} size={18} /><span>{name}</span><b>{n} pt{n > 1 ? 's' : ''}{span.running ? ' au même jour' : ''}</b>
                  {#if span.running && s.points(x, f) !== n}<span>{s.points(x, f)} en tout</span>{/if}</button>
              {/each}
            </div>
          </div>
          {#if !total}<p class="muted">Rien de compté.</p>{/if}
          <!-- Le détail, genre par genre : ses points, et ce qui a changé depuis l'autre période. -->
          <div class="legend">
            {#each Object.entries(by) as [k, n]}
              {@const d = ref ? n - (ref[k] ?? 0) : 0}
              <button type="button" class="fam" class:on={family === k} class:off={family && family !== k} aria-pressed={family === k} style="--c: {FAMILIES[k].color}" onclick={() => only(k)}>
                <i><Icone k={FAMILIES[k].icon} /></i>
                <span><b>{FAMILIES[k].name}</b><em>{n} pt{n > 1 ? 's' : ''}{#if d}<Ecart {d} size={13} />{/if}</em></span>
              </button>
            {/each}
          </div>
        </div>
      </section>

      <div class="two">
        <section class="box mini">
          <h5>Fait ou pas</h5>
          <Donut parts={STATES.map(([k, name, , c]) => [k, name, t[k], c])} size={petit} thick={petit * 0.15} center={tracked ? `${Math.round((100 * t.done) / t.all)} %` : '–'} under={tracked ? 'fait' : 'pas suivi'} id={span.id + sort + family} />
          <ul>{#each STATES.filter(([k]) => t[k] || k !== 'part') as [k, name, icon, c]}<li><Icone k={icon} {c} /><span>{name}</span><b>{t[k]}</b></li>{/each}</ul>
        </section>
        <section class="box mini">
          <h5>Par catégorie</h5>
          <Donut parts={catsOn.map((c) => [c, c, t.byCat[c], CAT[c][0]])} size={petit} thick={petit * 0.15} center={t.done} under={t.done > 1 ? 'tâches' : 'tâche'} id={span.id + sort + family} />
          <ul>{#each catsOn as c}<li><Icone k={CAT[c][1]} c={CAT[c][0]} /><span>{c}</span><b>{t.byCat[c]}</b></li>{/each}</ul>
        </section>
      </div>

      <section class="box">
        <h4><Icone k="bar_chart" c="var(--accent)" /> {month ? 'Mois après mois' : 'Semaine après semaine'} <small>{of}</small></h4>
        <div class="pad">
          <Colonnes cols={spans} focus pick={(j) => go(shown[j])} />
          <ul class="sorts">
            {#each Object.entries(SORTS).filter(([k]) => !sort || sort === k) as [k, x]}
              {@const l = month ? null : s.level(k, family)}
              <li><i style="background: {x.color}"></i><Icone k={x.icon} c="var(--sub)" /><span>{x.name}</span>{#if l}<em>Moyenne <b>{l.avg}</b> &nbsp; Record <b>{l.best}</b></em>{/if}</li>
            {/each}
          </ul>
        </div>
      </section>

      <section class="box">
        <h4><Icone k="calendar_view_week" c="var(--accent)" /> Jour par jour <small>{of}</small></h4>
        <div class="pad">
          <Colonnes cols={days} focus={day != null} pick={(j) => (day = day === j ? null : j)} hover={(j) => (over = j)} />
          <p class="say">
            {#if said < 0}Rien de compté.{:else}<b>{seen == null ? 'Meilleur jour : ' : ''}{seen == null ? long(addDays(span.from, said)) : long(addDays(span.from, said)).replace(/^./, (c) => c.toUpperCase())}</b>&nbsp;
              {sum(jours[said]) ? Object.entries(jours[said]).map(([k, n]) => `${FAMILIES[k].name} ${n}`).join('  ·  ') : 'Rien de compté'}{/if}
          </p>
        </div>
      </section>

      {#if t.rituals.length || t.once.length}
        <section class="box wide">
          <h4><Icone k="autorenew" c="var(--accent)" /> Ce qui revient <small>Fait ou pas</small></h4>
          <div class="rows">
            {#if !t.rituals.length}<p class="muted">Rien n'était prévu.</p>
            {:else if !month}<div class="row heads"><span class="name"></span>{#each D as d}<span class="cell">{d}</span>{/each}</div>{/if}
            {#each t.rituals as x (x.task.id)}
              {#snippet end()}
                {#if month}
                  <span class="rate"><i style="width: {100 * x.rate}%; background: {x.rate >= 0.8 ? '#22c55e' : x.rate >= 0.5 ? '#f59e0b' : '#ef4444'}"></i></span><b class="held">{x.held}/{x.due}</b>
                {:else}
                  {#each D as _, j}
                    {@const st = STATES.find(([k]) => k === x.days[ymd(addDays(span.from, j))])}
                    <span class="cell" title={st ? `${long(addDays(span.from, j))} : ${{ full: 'faite', part: 'faite en partie', missed: 'pas faite' }[st[0]]}` : null}>{#if st}<Icone k={st[2]} c={st[3]} />{:else}<i class="nil"></i>{/if}</span>
                  {/each}
                {/if}
              {/snippet}
              {@render row(x.task, end)}
            {/each}
          </div>
          {#if t.once.length}
            <button type="button" class="more" aria-expanded={more} onclick={() => (more = !more)}>{t.once.length} autre{t.once.length > 1 ? 's' : ''} tâche{t.once.length > 1 ? 's' : ''} faite{t.once.length > 1 ? 's' : ''}<Icone k={more ? 'expand_less' : 'expand_more'} /></button>
            {#if more}
              <div class="rows">
                {#each t.once as e}
                  {#snippet end()}<span class="when">{D[(dateOf(e.day).getDay() + 6) % 7]} {dateOf(e.day).getDate()}</span>{/snippet}
                  {@render row(e.task, end)}
                {/each}
              </div>
            {/if}
          {/if}
        </section>
      {/if}

      <!-- La santé, tout en bas : son anneau, ses jours tenus, et ses sept jours comme pour ce qui revient. -->
      <section class="box wide">
        <h4><Icone k="spa" c="#22c55e" /> Santé <small>Jours tenus</small></h4>
        <div class="rows">
          {#if !h.due}<p class="muted">{span.running ? "Rien de coché pour l'instant." : 'Pas encore suivie à ce moment-là.'}</p>
          {:else}
            {#if !month}<div class="row heads"><span class="name"></span>{#each D as d}<span class="cell">{d}</span>{/each}</div>{/if}
            {#each HEALTH as [k, name, c, icon] (k)}
              <div class="row">
                <span class="ring"><svg viewBox="0 0 40 40" aria-hidden="true"><circle cx="20" cy="20" r="17.5" stroke="var(--line)" /><circle cx="20" cy="20" r="17.5" stroke={c}
                  stroke-dasharray="{(110 * h.held[k]) / h.due} 110" transform="rotate(-90 20 20)" /></svg><Icone k={icon} {c} /></span>
                <span class="name">{name}<em>{h.held[k]}/{h.due}</em></span>
                {#if month}<b class="pct">{Math.round((100 * h.held[k]) / h.due)} %</b>
                {:else}
                  {#each h.days[k] as v, j}
                    <span class="cell" title={v == null ? null : `${long(addDays(span.from, j))} : ${v ? `${v} panier${v > 1 ? 's' : ''}` : 'pas coché'}`}>
                      {#if v == null}<i class="nil"></i>{:else}<i class="tick" class:one={v === 1} class:full={v === 2} style="--c: {c}">{#if v}<Icone k={v === 2 ? 'done_all' : 'check'} />{/if}</i>{/if}</span>
                  {/each}
                {/if}
              </div>
            {/each}
          {/if}
        </div>
      </section>
    {/if}
  </div>
</div>

<style>
  .scroll { overflow: auto; flex: 1; min-height: 0; padding: 14px 14px 96px; }
  .page { display: grid; gap: 12px; max-width: 1120px; margin: 0 auto; grid-template-columns: minmax(0, 1fr); }
  @media (min-width: 900px) {
    .page { grid-template-columns: repeat(2, minmax(0, 1fr)); }
    .filters, .period, .wide, .none { grid-column: 1 / -1; }
  }
  /* Les filtres : une rangée, au-dessus de tout ce qu'ils règlent. */
  .filters, .chips { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
  .seg { display: flex; gap: 2px; padding: 3px; background: var(--line); border-radius: 12px; min-width: 210px; }
  .seg button { flex: 1; padding: 7px 14px; border-radius: 9px; font-size: 14px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: 0 1px 4px rgba(0, 0, 0, .1); }
  .chip { display: inline-flex; align-items: center; gap: 6px; height: 38px; padding: 0 13px; border: 1.5px solid var(--line); border-radius: 12px;
          background: var(--card); font-size: 14px; font-weight: 600; color: var(--ink); white-space: nowrap; }
  .chip :global(svg:first-child) { color: var(--sub); }
  .chip.on { border-color: var(--c); font-weight: 800; background: color-mix(in srgb, var(--c) 18%, var(--card)); }
  .chip.on :global(svg:first-child) { color: var(--c); }
  .period { display: flex; align-items: center; justify-content: center; gap: 14px; text-align: center; }
  .period > div { min-width: 250px; }
  h3 { margin: 0; font-size: 22px; font-weight: 900; }
  .period p { margin: 2px 0 0; font-size: 14px; font-weight: 700; color: var(--sub); }
  .arrow { width: 42px; height: 42px; display: grid; place-items: center; border-radius: 50%; font-size: 24px; color: var(--ink); }
  .arrow:hover:not(:disabled) { background: var(--soft); }
  .arrow:disabled { color: var(--line); cursor: default; }
  .box { border: 1px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--card); }
  h4 { margin: 0; padding: 10px 14px; font-size: 15px; background: var(--soft); border-bottom: 1px solid var(--line); }
  h4 small { font-weight: 500; color: var(--sub); font-size: 13px; margin-left: 6px; }
  h5 { margin: 0; font-size: 15px; font-weight: 900; align-self: flex-start; }
  .pad { padding: 14px; }
  .muted, .none { color: var(--sub); margin: 0; font-size: 14px; }
  .none { padding: 26px; text-align: center; }
  .hero { display: flex; align-items: center; gap: 18px; }
  .refs { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 8px; }
  .ref { text-align: left; display: flex; flex-direction: column; align-items: flex-start; padding: 9px 12px; border: 1.5px solid var(--line); border-radius: 12px;
         background: var(--soft); color: var(--ink); }
  .ref:disabled { cursor: default; opacity: 1; }
  .ref.on { border-color: var(--accent); }
  .ref > span { font-size: 13px; color: var(--sub); line-height: 1.25; }
  .ref b { font-size: 13px; }
  .legend { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 7px; margin-top: 14px; }
  .fam { display: flex; align-items: center; gap: 9px; padding: 7px 9px; border: 1.5px solid var(--line); border-radius: 12px; text-align: left; color: var(--ink); transition: opacity .15s; }
  .fam:hover { background: var(--soft); }
  .fam.on { border-color: var(--c); }
  .fam.off { opacity: .45; }
  .fam > i { width: 32px; height: 32px; border-radius: 9px; display: grid; place-items: center; flex: none; background: var(--c); color: #fff; font-size: 15px; }
  .fam > i :global(svg) { display: block; }
  .fam > span { min-width: 0; display: flex; flex-direction: column; }
  .fam b { font-size: 13.5px; font-weight: 700; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .fam em { white-space: nowrap; font-style: normal; font-size: 13.5px; font-weight: 900; display: flex; align-items: center; gap: 8px; }
  .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; }
  .mini { padding: 13px 14px; display: flex; flex-direction: column; align-items: center; gap: 14px; }
  ul { list-style: none; margin: 0; padding: 0; width: 100%; }
  li { display: flex; align-items: center; gap: 7px; font-size: 14px; padding: 3px 0; }
  li span { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  li b { font-weight: 900; }
  .sorts { padding-top: 8px; }
  .sorts li { font-size: 13.5px; }
  .sorts i { width: 11px; height: 11px; border-radius: 3px; flex: none; }
  .sorts em { font-style: normal; color: var(--sub); white-space: nowrap; }
  .sorts em b { color: var(--ink); }
  /* Deux lignes toujours réservées : la page ne bouge pas quand on passe d'un jour à l'autre. */
  .say { margin: 8px 0 0; font-size: 13.5px; line-height: 1.4; min-height: 2.8em; color: var(--sub); }
  .say b { color: var(--ink); }
  .rows { padding: 6px 0; }
  .rows .muted { padding: 6px 14px; }
  .row { display: flex; align-items: center; gap: 9px; padding: 5px 14px; }
  .name { flex: 1; min-width: 0; font-size: 14px; font-weight: 700; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .cell { width: 22px; flex: none; display: grid; place-items: center; font-size: 15px; margin: 0 -2px; }
  .heads .cell { font-size: 12px; font-weight: 800; color: var(--sub); }
  .nil { width: 5px; height: 5px; border-radius: 50%; background: var(--line); }
  @media (min-width: 900px) { .cell { width: 44px; } .rate { width: 260px !important; } }
  .rate { width: 84px; height: 8px; border-radius: 99px; background: var(--line); overflow: hidden; flex: none; }
  .rate i { display: block; height: 100%; border-radius: 99px; }
  .held { width: 44px; text-align: right; font-size: 13.5px; font-weight: 900; }
  .ring { position: relative; width: 38px; height: 38px; flex: none; display: grid; place-items: center; font-size: 17px; }
  .ring > svg { position: absolute; inset: 0; width: 100%; height: 100%; }
  .ring circle { fill: none; stroke-width: 5; }
  .ring :global(svg:last-child) { position: relative; }
  .row .name em { display: block; font-style: normal; font-weight: 500; font-size: 13px; color: var(--sub); }
  .tick { width: 18px; height: 18px; border-radius: 5px; border: 1.5px solid var(--line); display: grid; place-items: center; font-size: 12px; color: var(--c); }
  .tick :global(svg) { display: block; }
  .tick.one { border-color: var(--c); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .tick.full { border-color: var(--c); background: var(--c); color: #fff; }
  .pct { font-size: 16px; font-weight: 900; }
  .when { color: var(--sub); font-size: 13.5px; }
  .more { width: 100%; display: flex; justify-content: space-between; align-items: center; padding: 11px 14px; border-top: 1px solid var(--line); font-size: 14.5px; font-weight: 800; color: var(--ink); }
  .more:hover { background: var(--soft); }
  @media (max-width: 520px) {
    .seg { flex: 1; min-width: 0; }
    .seg button { padding: 7px 6px; }
    .chips { flex-wrap: nowrap; width: 100%; gap: 6px; }
    .chips .chip { flex: 1 1 auto; justify-content: center; padding: 0 6px; font-size: 13px; }
    .period { gap: 4px; }
    .period > div { flex: 1; min-width: 0; }
    .hero { gap: 12px; }
    .page, .two { gap: 9px; }
    .sorts em { font-size: 13px; }
    .pad { padding: 11px; }
    .fam { padding: 7px; gap: 7px; }
    .fam > i { width: 26px; height: 26px; border-radius: 7px; font-size: 13px; }
    .fam b { font-size: 13px; letter-spacing: -.01em; }
    .fam em { font-size: 13px; gap: 6px; }
    .row { padding: 5px 10px; gap: 7px; }
    .cell { width: 21px; }
    .name { font-size: 13.5px; }
    .ring + .name { font-size: 12.5px; letter-spacing: -.02em; }
    .ring { width: 34px; height: 34px; font-size: 15px; }
  }
</style>
