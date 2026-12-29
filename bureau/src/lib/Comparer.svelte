<script>
  // Deux semaines, ou deux mois, face à face : à gauche celle qu'on regarde, à droite celle qu'on
  // choisit. Un camembert chacune, puis genre par genre, jour par jour, fait ou pas, et la santé. Dans
  // les barres, celle de gauche est en couleur et celle de droite en gris. Tant que l'une est en cours,
  // l'autre s'arrête au même jour. Même vue sur le téléphone (lib/comparer.dart).
  import { FAMILIES, SORTS, firstDays, whenOf } from './stats.js';
  import { HEALTH } from './store.svelte.js';
  import Icone from './Icone.svelte';
  import Donut from './Donut.svelte';
  import Colonnes from './Colonnes.svelte';
  import Ecart from './Ecart.svelte';

  let { s, a, b, list, sort, family, onA, onB, only } = $props();
  const month = $derived(a.month);
  const f = $derived({ sort, family });
  const fair = $derived(s.fair(a, b));
  const JOURS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  const GRIS = 'color-mix(in srgb, var(--sub) 55%, var(--card))';
  const sum = (l) => l.reduce((x, y) => x + y, 0);

  const sides = $derived([[a, fair.a, b, onA, 'var(--accent)'], [b, fair.b, a, onB, GRIS]].map(([x, cut, other, go, color]) => {
    const i = list.findIndex((w) => w.id === x.id), by = s.byFamily(cut, sort);
    const next = (step) => {
      let j = i + step;
      if (list[j]?.id === other.id) j += step; // jamais deux fois la même
      return list[j] ?? null;
    };
    return { x, cut, go, color, by, before: next(-1), after: next(1), pts: family ? by[family] ?? 0 : sum(Object.values(by)),
      others: list.filter((w) => w.id !== other.id).toReversed(), kids: SORTS[s.kidsOn(x.from) ? 'avec' : 'sans'] };
  }));
  const d = $derived(sides[0].pts - sides[1].pts);
  const n = $derived(fair.days);
  const upTo = $derived(n == null ? '' : month ? (n === 1 ? 'Le 1er seulement' : `Du 1er au ${n}`) : n === 1 ? 'Lundi seulement' : `Du lundi au ${JOURS[n - 1]}`);

  const [x, y] = $derived([sides[0].by, sides[1].by]);
  const keys = $derived(Object.keys(FAMILIES).filter((k) => (x[k] ?? 0) + (y[k] ?? 0) > 0));
  const hi = $derived(Math.max(1, ...Object.values(x), ...Object.values(y)));

  // Jour par jour, les deux côte à côte ; celle qui est finie se montre en entier.
  let day = $state(null), over = $state(null);
  $effect(() => { a.id; b.id; day = null; });
  const totals = (w) => s.byDay(w, f).map((m) => sum(Object.values(m)));
  const [da, db] = $derived([totals(a), totals(b)]);
  const color = $derived(family ? FAMILIES[family].color : 'var(--accent)');
  const nom = (j) => (month ? `Le ${j === 0 ? '1er' : j + 1}` : JOURS[j].replace(/^./, (c) => c.toUpperCase()));
  const days = $derived(Array.from({ length: Math.max(da.length, db.length) }, (_, j) => ({
    label: month ? (j === 0 || (j + 1) % 5 === 0 ? `${j + 1}` : '') : JOURS[j][0].toUpperCase(),
    name: nom(j), on: j === day, parts: [[da[j] ?? 0, color]], other: db[j] ?? 0,
  })));
  const said = $derived(over ?? day);

  // Fait ou pas : la journée en cours n'y compte pas, elle n'est pas finie.
  const kept = $derived([a, b].map((w) => s.tally(n == null ? w : firstDays(w, n - 1), f)));

  const upToHealth = $derived(a.running || b.running ? Math.min(s.healthDays(a), s.healthDays(b)) : null);
  const [ha, hb] = $derived([a, b].map((w) => s.health(w, { sort, upTo: upToHealth })));
  const part = (h, k) => (h.due ? h.held[k] / h.due : 0);
  const text = (h, k) => (h.due ? `${h.held[k]}/${h.due}` : '–');
</script>

{#snippet duo(icon, c, name, na, nb, la, lb, ta, tb)}
  <i class="tile" style="background: {c}"><Icone k={icon} /></i>
  <span class="duo">
    <span class="top"><b>{name}</b><Ecart d={na - nb} size={14} /></span>
    <span class="bar">{#if la}<i style="width: calc((100% - 50px) * {la}); background: {c}"></i>{/if}<b>{ta}</b></span>
    <span class="bar">{#if lb}<i style="width: calc((100% - 50px) * {lb}); background: {GRIS}"></i>{/if}<em>{tb}</em></span>
  </span>
{/snippet}

<div class="two">
  {#each sides as z}
    <section class="box side">
      <label class="which"><i class="sw" style="background: {z.color}"></i>
        <select value={z.x.id} aria-label={month ? 'Choisir un mois' : 'Choisir une semaine'} onchange={(e) => z.go(list.find((w) => w.id === e.currentTarget.value))}>
          {#each z.others as w (w.id)}<option value={w.id}>{w.label}{month ? '' : ` · ${SORTS[s.kidsOn(w.from) ? 'avec' : 'sans'].name.toLowerCase()}`} · {s.points(w, f)} pts</option>{/each}
        </select>
        <b>{z.x.label}</b><Icone k="expand_more" c="var(--sub)" /></label>
      <p>{#if !month}<Icone k={z.kids.icon} c={z.kids.color} />&nbsp;{/if}{whenOf(s, z.x) || '\u00a0'}</p>
      <div class="turn">
        <button type="button" class="arrow" disabled={!z.before} title={month ? "Le mois d'avant" : "La semaine d'avant"} aria-label={month ? "Le mois d'avant" : "La semaine d'avant"} onclick={() => z.go(z.before)}><Icone k="chevron_left" /></button>
        <Donut parts={Object.entries(z.by).map(([k, v]) => [k, FAMILIES[k].name, v, FAMILIES[k].color])} size={112} thick={17}
          center={z.pts} under={z.pts > 1 ? 'points' : 'point'} only={family} pick={only} id={z.x.id + sort} />
        <button type="button" class="arrow" disabled={!z.after} title={month ? "Le mois d'après" : "La semaine d'après"} aria-label={month ? "Le mois d'après" : "La semaine d'après"} onclick={() => z.go(z.after)}><Icone k="chevron_right" /></button>
      </div>
      <!-- Arrêtée au même jour que l'autre, elle dit quand même ce qu'elle a fait en entier. -->
      {#if n != null && s.points(z.x, f) !== z.pts}<p>{s.points(z.x, f)} en tout</p>{/if}
    </section>
  {/each}
</div>

<section class="box verdict"><div><Ecart {d} size={26} />{#if d}<b>&nbsp;point{Math.abs(d) > 1 ? 's' : ''}</b>{/if}</div>
  {#if upTo}<p>{upTo}, des deux côtés</p>{/if}</section>

<section class="box">
  <h4><Icone k="donut_large" c="var(--accent)" /> Genre par genre <small>Points</small></h4>
  <div class="list">
    {#if !keys.length}<p class="muted">Rien de compté.</p>{/if}
    {#each keys as k (k)}
      <button type="button" class="line" class:off={family && family !== k} aria-pressed={family === k} onclick={() => only(k)}>
        {@render duo(FAMILIES[k].icon, FAMILIES[k].color, FAMILIES[k].name, x[k] ?? 0, y[k] ?? 0, (x[k] ?? 0) / hi, (y[k] ?? 0) / hi, x[k] ?? 0, y[k] ?? 0)}
      </button>
    {/each}
  </div>
</section>

<section class="box">
  <h4><Icone k="calendar_view_week" c="var(--accent)" /> Jour par jour <small>{family ? `Points · ${FAMILIES[family].name}` : 'Points'}</small></h4>
  <div class="pad">
    <Colonnes cols={days} focus={day != null} pick={(j) => (day = day === j ? null : j)} hover={(j) => (over = j)} />
    <p class="say">
      {#if said == null}<span><i class="sw" style="background: {color}"></i> {month ? a.label : whenOf(s, a)}</span><span><i class="sw" style="background: {GRIS}"></i> {month ? b.label : whenOf(s, b)}</span>
      {:else}<span><b>{nom(said)}</b> &nbsp;{da[said] ?? 0} contre {db[said] ?? 0}</span>{/if}
    </p>
  </div>
</section>

<section class="box">
  <h4><Icone k="task_alt" c="#16a34a" /> Fait ou pas {#if n != null}<small>Jusqu'à hier</small>{/if}</h4>
  <div class="halves">
    {#each kept as t, i}
      <div>
        <Donut parts={[['full', 'Faites', t.full, '#22c55e'], ['part', 'En partie', t.part, '#f59e0b'], ['missed', 'Pas faites', t.missed, '#ef4444']]} size={112} thick={16}
          center={t.rituals.length ? `${Math.round((100 * t.done) / t.all)} %` : '–'} under={t.rituals.length ? 'fait' : 'pas suivi'} id={sides[i].x.id + sort + family + n} />
        <p><i class="sw" style="background: {sides[i].color}"></i><span title="Faites"><Icone k="check_circle" c="#22c55e" /> <b>{t.done}</b></span><span title="Pas faites"><Icone k="cancel" c="#ef4444" /> <b>{t.missed}</b></span></p>
      </div>
    {/each}
  </div>
</section>

<section class="box">
  <h4><Icone k="spa" c="#22c55e" /> Santé <small>Jours tenus</small></h4>
  <div class="list">
    {#if !ha.due && !hb.due}<p class="muted">Rien de coché pour l'instant.</p>
    {:else}{#each HEALTH as [k, name, c, icon] (k)}<div class="line">{@render duo(icon, c, name, ha.held[k], hb.held[k], part(ha, k), part(hb, k), text(ha, k), text(hb, k))}</div>{/each}{/if}
  </div>
</section>

<style>
  .box { border: 1px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--card); min-width: 0; }
  h4 { margin: 0; padding: 10px 14px; font-size: 15px; background: var(--soft); border-bottom: 1px solid var(--line); }
  h4 small { font-weight: 500; color: var(--sub); font-size: 13px; margin-left: 6px; }
  p { margin: 0; }
  .muted { color: var(--sub); font-size: 14px; padding: 6px 14px; }
  .pad { padding: 14px; }
  .two, .verdict { grid-column: 1 / -1; }
  .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; }
  .side { padding: 10px 6px 12px; text-align: center; }
  .side p { font-size: 13px; font-weight: 700; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .sw { display: inline-block; width: 11px; height: 11px; border-radius: 3px; flex: none; }
  /* La liste s'ouvre d'un clic sur le nom : le vrai menu du navigateur est posé dessus, invisible. */
  .which { position: relative; display: flex; align-items: center; justify-content: center; gap: 6px; padding: 4px; border-radius: 9px; font-size: 16px; cursor: pointer; }
  .which:hover { background: var(--soft); }
  .which:focus-within { outline: 2px solid var(--accent); }
  .which b { font-weight: 900; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .which select { position: absolute; inset: 0; width: 100%; height: 100%; opacity: 0; cursor: pointer; font-size: 16px; }
  .turn { display: flex; align-items: center; justify-content: center; gap: 14px; margin: 8px 0 6px; }
  .arrow { width: 40px; height: 40px; flex: none; display: grid; place-items: center; border-radius: 50%; font-size: 24px; color: var(--ink); padding: 0; }
  .arrow:hover:not(:disabled) { background: var(--soft); }
  .arrow:disabled { color: var(--line); cursor: default; }
  .verdict { padding: 11px 14px; text-align: center; }
  .verdict > div { display: flex; align-items: baseline; justify-content: center; font-size: 18px; }
  .verdict p { margin-top: 2px; font-size: 13.5px; color: var(--sub); }
  .list { padding: 5px 0; }
  .line { width: 100%; display: flex; align-items: center; gap: 11px; padding: 7px 14px; text-align: left; color: var(--ink); transition: opacity .15s; }
  button.line:hover { background: var(--soft); }
  .line.off { opacity: .45; }
  .tile { width: 32px; height: 32px; border-radius: 9px; display: grid; place-items: center; flex: none; color: #fff; font-size: 16px; }
  .tile :global(svg) { display: block; }
  .duo { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .top { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
  .top b { font-size: 14px; font-weight: 700; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .bar { display: flex; align-items: center; gap: 7px; height: 16px; font-size: 13px; }
  .bar i { height: 9px; min-width: 3px; border-radius: 3px; flex: none; transition: width .3s cubic-bezier(.33, 1, .68, 1); }
  .bar b { font-weight: 900; }
  .bar em { font-style: normal; font-weight: 700; color: var(--sub); }
  .say { display: flex; flex-wrap: wrap; gap: 4px 18px; margin-top: 8px; min-height: 1.5em; font-size: 13.5px; color: var(--sub); }
  .say b { color: var(--ink); }
  .halves { display: grid; grid-template-columns: 1fr 1fr; padding: 14px 8px; }
  .halves > div { display: flex; flex-direction: column; align-items: center; gap: 9px; }
  .halves p { display: flex; align-items: center; gap: 10px; font-size: 14px; }
  .halves b { font-weight: 900; }
  @media (max-width: 520px) {
    .two { gap: 9px; }
    .which { font-size: 13px; gap: 4px; padding: 4px 0; letter-spacing: -.02em; }
    .turn { gap: 0; }
    .arrow { width: 28px; font-size: 22px; }
    .pad { padding: 11px; }
    .side { padding: 8px 3px 10px; }
  }
  @media (prefers-reduced-motion: reduce) { .bar i { transition: none; } }
</style>
