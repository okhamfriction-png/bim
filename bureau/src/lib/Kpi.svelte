<script>
  // Tableau de bord : chiffres clés et courbes, comme dans l'appli du téléphone (lib/kpi.dart).
  import { kpi, median, days, weekHistory, weekStats } from './kpi.js';
  import { app, saveUi, POINT_TYPES, CATS, PRIO, dateOf, addDays } from './store.svelte.js';
  import Pastille from './Pastille.svelte';
  import { TYPES, typeColor } from './types.js';
  import Bars from './Bars.svelte';
  import SanteKpi from './SanteKpi.svelte';

  // La période regardée : la semaine en cours d'abord, puis la précédente, puis le recul.
  const PERIODS = [
    ['now', 'En cours', 1, 0],
    ['last', 'Semaine passée', 1, 1],
    ['4', '4 semaines', 4, 0],
    ['12', '12 semaines', 12, 0],
  ];
  const period = $derived(app.ui.kpiPeriod ?? 'now');
  const cur = $derived(PERIODS.find(([x]) => x === period) ?? PERIODS[0]);
  const weeks = $derived(cur[2]);
  const back = $derived(cur[3]);
  const k = $derived(kpi(weeks, back));
  // « cette semaine », « la semaine passée », « sur 4 semaines » : la même phrase partout.
  const span = $derived(weeks === 1 ? (back === 0 ? 'cette semaine' : 'la semaine passée') : `sur ${weeks} semaines`);
  const labels = $derived(k.mondays.map((m) => `${m.getDate()}/${m.getMonth() + 1}`));
  const rate = $derived(k.totalCreated ? Math.round((100 * k.totalDone) / k.totalCreated) : null);
  // Les deux sortes de semaine : elles ne se comparent pas, avec les enfants il en fait moins.
  const KIDS = '#f59e0b', FREE = '#3b82f6';
  // Huit semaines au moins, pour voir d'où l'on vient ; chaque sorte a sa moyenne et son record.
  const hist = $derived(weekHistory(k.mondays[k.mondays.length - 1], Math.max(weeks, 8)));
  const stat = (name, kids) => {
    const x = weekStats(hist, kids);
    if (x.avg == null) return x.best > 0 ? `${name} · ${x.best} pts en cours` : `${name} · pas encore de semaine`;
    return `${name} · moyenne ${Math.round(x.avg)} pts · record ${x.best}`;
  };
  const typeLabel = (x) => (x === 'autre' ? 'Autres' : TYPES[x]?.short ?? POINT_TYPES[x][0]);
  const pointColor = (x) => (x === 'autre' ? '#94a3b8' : typeColor(x));
  const CAT_COLOR = { Mission: '#3b82f6', Contenu: '#f59e0b', Destiny: '#a855f7', Personnel: '#22c55e', Parking: '#94a3b8' };
  const fmt = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'long' });
  const range = (s) => `${fmt.format(dateOf(s))} au ${fmt.format(addDays(dateOf(s), 6))}`;
  const total = (o) => Object.values(o).reduce((a, b) => a + b, 0);

</script>

<div class="scroll">
  <div class="seg">
    {#each PERIODS as [key, label]}<button class:on={period === key} onclick={() => { app.ui.kpiPeriod = key; saveUi(); }}>{label}</button>{/each}
  </div>
  {#if k.rituals.length}
    <div class="box">
      <h4>Ce qui revient <small>Tenu ou raté {span}, et ce que ça a donné</small></h4>
      {#each k.rituals as r}
        {@const col = r.missed === 0 && r.held < r.due ? 'var(--sub)' : r.rate >= 0.8 ? 'var(--ok)' : r.rate >= 0.5 ? '#f59e0b' : 'var(--p0)'}
        <div class="ritual">
          <div class="rtop">
            <Pastille t={r.task} size={26} />
            <span class="rname">{r.task.title}</span>
            <b style="color: {col}">{r.held}/{r.due}</b>
          </div>
          <div class="bar"><i style="width: {Math.round(100 * r.rate)}%; background: {col}"></i></div>
          <small class="rsay">
            {[`${r.held} jour${r.held > 1 ? 's' : ''} fait${r.held > 1 ? 's' : ''}`,
              r.missed > 0 ? `${r.missed} raté${r.missed > 1 ? 's' : ''}` : null,
              r.due - r.held - r.missed > 0 ? "aujourd'hui à faire" : null,
              r.counts ? `${r.counted} ${r.unit}` : null,
              r.counts && r.held ? `${(r.counted / r.held).toFixed(1).replace('.0', '')} par jour tenu` : null,
            ].filter(Boolean).join('  ·  ')}
          </small>
        </div>
      {/each}
    </div>
  {/if}

  <div class="tiles">
    <div class="tile"><small>Faites</small><b class="ok">{k.totalDone}</b><small>{span[0].toUpperCase() + span.slice(1)}</small></div>
    <div class="tile"><small>Créées</small><b>{k.totalCreated}</b><small>{rate == null ? '' : `${rate} % de faites`}</small></div>
    <div class="tile"><small>Points</small><b>{k.totalPoints}</b><small>{span[0].toUpperCase() + span.slice(1)}</small></div>
    <div class="tile"><small>Délai médian</small><b>{days(median(k.lead))}</b><small>Création → fait</small></div>
    <div class="tile"><small>Ouvertes</small><b>{k.open}</b><small>{k.parked} au parking</small></div>
    <div class="tile"><small>Abandonnées</small><b class:bad={k.totalDropped > 0}>{k.totalDropped}</b></div>
  </div>

  <div class="box">
    <h4>{weeks === 1 ? (back === 0 ? 'Cette semaine' : 'La semaine passée') : 'La dernière semaine'}, jour par jour
      <small>Points gagnés depuis le lundi</small></h4>
    <div class="pad"><Bars labels={['L', 'M', 'M', 'J', 'V', 'S', 'D'].slice(0, k.thisWeek.length)}
      series={[k.thisWeek]} colors={['var(--accent)']} /></div>
  </div>

  <div class="box">
    <h4>Points par semaine <small>Avec ou sans enfants, à ne pas comparer</small></h4>
    <div class="pad">
      <Bars labels={hist.map((w) => `${w.monday.getDate()}/${w.monday.getMonth() + 1}`)} stacked
        series={[hist.map((w) => (w.kids ? 0 : w.pts)), hist.map((w) => (w.kids ? w.pts : 0))]} colors={[FREE, KIDS]} />
    </div>
    <p class="legend stats"><span><i style="background: {FREE}"></i>{stat('Sans enfants', false)}</span>
      <span><i style="background: {KIDS}"></i>{stat('Avec enfants', true)}</span></p>
  </div>

  <div class="box">
    <h4>Points par type <small>{span.charAt(0).toUpperCase() + span.slice(1)}</small></h4>
    {#if !k.totalPoints}<p class="muted pad">Rien sur la période.</p>{/if}
    {#each Object.keys(POINT_TYPES).filter((x) => k.pointsByType[x]) as x}
      <div class="share">
        <span>{typeLabel(x)}</span>
        <div class="bar"><i style="width: {(100 * k.pointsByType[x]) / k.totalPoints}%; background: {pointColor(x)}"></i></div>
        <b>{k.pointsByType[x]} · {Math.round((100 * k.pointsByType[x]) / k.totalPoints)} %</b>
      </div>
    {/each}
  </div>

  <div class="box">
    <h4>Créées et faites par semaine <small>Si les créées dépassent les faites, la liste grossit</small></h4>
    <div class="pad"><Bars {labels} series={[k.created, k.done]} colors={['var(--sub)', 'var(--ok)']} /></div>
    <p class="legend"><i style="background: var(--sub)"></i>Créées <i style="background: var(--ok)"></i>Faites</p>
  </div>

  {#each [['Faites par catégorie', k.byCat, CATS, (c) => CAT_COLOR[c]], ['Faites par priorité', k.byPrio, PRIO, (c) => `var(--p${PRIO.indexOf(c)})`]] as [title, data, order, color]}
    <div class="box">
      <h4>{title} <small>{span.charAt(0).toUpperCase() + span.slice(1)}</small></h4>
      {#if !total(data)}<p class="muted pad">Rien sur la période.</p>{/if}
      {#each order.filter((c) => data[c]) as c}
        <div class="share">
          <span>{c}</span>
          <div class="bar"><i style="width: {(100 * data[c]) / total(data)}%; background: {color(c)}"></i></div>
          <b>{data[c]} · {Math.round((100 * data[c]) / total(data))} %</b>
        </div>
      {/each}
    </div>
  {/each}

  <div class="box">
    <h4>Délai de réalisation <small>De la création à la fin, médiane par priorité</small></h4>
    {#if !k.lead.length}<p class="muted pad">Rien de terminé sur la période.</p>{/if}
    {#each PRIO as name, i}
      {#if k.leadByPrio[i]}
        <div class="row"><span><span class="chip" style="background: var(--p{i})">{name}</span> <span class="muted">{k.leadByPrio[i].length} tâches</span></span><b>{days(median(k.leadByPrio[i]))}</b></div>
      {/if}
    {/each}
  </div>

  <SanteKpi />

  <div class="box">
    <h4>Ce qui reste ouvert <small>Hors parking, aujourd'hui</small></h4>
    {#each [['Créées depuis 7 jours ou moins', k.ages[0]], ['Entre 8 et 30 jours', k.ages[1]], ['Entre 31 et 90 jours', k.ages[2]], ['Plus de 90 jours', k.ages[3], true], ['Qui reviennent', k.repeating], ['Jamais touchées depuis 7 jours', k.stale], ['Déjà reportées', k.reported], ['Reportées 2 fois ou plus', k.reportedTwice, true]] as [label, n, alert]}
      <div class="row"><span>{label}</span><b class:bad={alert && n > 0}>{n}</b></div>
    {/each}
  </div>
</div>

<style>
  .scroll { overflow: auto; flex: 1; min-height: 0; padding: 12px 12px 96px; display: flex; flex-direction: column; gap: 10px; }
  /* Sur un grand écran, les courbes gardent une taille lisible. */
  .scroll > :global(*) { width: 100%; max-width: 760px; align-self: center; }
  .seg { display: flex; gap: 2px; padding: 3px; background: var(--line); border-radius: 11px; flex: none; }
  .seg button { flex: 1; padding: 6px; border-radius: 8px; font-size: 13.5px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); }
  .tiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(130px, 1fr)); gap: 8px; flex: none; }
  .tile { border: 1px solid var(--line); border-radius: 14px; padding: 10px 12px; display: flex; flex-direction: column; }
  .tile small { color: var(--sub); font-size: 12px; min-height: 15px; }
  .tile b { font-size: 24px; font-weight: 900; }
  .ok { color: var(--ok); }
  .bad { color: var(--p0); }
  .box { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; flex: none; }
  h4 { margin: 0; padding: 9px 14px; font-size: 14px; background: var(--soft); }
  h4 small { display: block; font-weight: 500; color: var(--sub); font-size: 12.5px; }
  .pad { padding: 12px 12px 4px; margin: 0; }
  svg { display: block; width: 100%; padding: 12px 12px 4px; }
  .axis { stroke: var(--line); }
  .ideal { stroke: var(--sub); stroke-width: 1.5; }
  .left { fill: none; stroke: var(--accent); stroke-width: 3; stroke-linejoin: round; }
  circle { fill: var(--accent); }
  text { text-anchor: middle; font-size: 11px; fill: var(--sub); }
  text.val { fill: var(--ink); font-weight: 800; }
  .legend { margin: 0; padding: 6px 14px 10px; font-size: 12.5px; color: var(--sub); }
  .legend i { display: inline-block; width: 10px; height: 10px; border-radius: 3px; margin: 0 6px 0 10px; }
  .legend i:first-child { margin-left: 0; }
  .legend.stats { display: flex; flex-direction: column; gap: 3px; }
  .legend.stats i { margin-left: 0; }
  .rsay { font-size: 13px; font-weight: 600; color: var(--ink); }
  .ritual { padding: 9px 14px; border-top: 1px solid var(--line); }
  .rtop { display: flex; align-items: center; gap: 10px; }
  .rname { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 800; }
  .rtop b { font-size: 15px; font-weight: 900; }
  .ritual .bar { margin: 6px 0 4px; }
  .share { display: flex; align-items: center; gap: 10px; padding: 7px 14px; }
  .share span { width: 86px; flex: none; }
  .share b { width: 80px; text-align: right; flex: none; }
  .bar { flex: 1; height: 9px; border-radius: 99px; background: var(--line); overflow: hidden; }
  .bar i { display: block; height: 100%; border-radius: 99px; }
  .row { display: flex; justify-content: space-between; gap: 12px; padding: 8px 14px; border-top: 1px solid var(--line); }
  .chip { color: #fff; font-size: 11.5px; font-weight: 900; padding: 2px 6px; border-radius: 6px; }
</style>
