<script>
  import Icone from './Icone.svelte';
  import { scale } from 'svelte/transition';
  import { backOut } from 'svelte/easing';
  import { doux } from './motion.js';
  // Une coche : un panier. Deux coches : deux paniers.
  const SIMPLE = 'M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z';
  const DOUBLE = 'M18 7l-1.41-1.41-6.34 6.34 1.41 1.41L18 7zm4.24-1.41L11.66 16.17 7.48 12l-1.41 1.41L11.66 19l12-12-1.42-1.41zM.41 13.41L6 19l1.41-1.41L1.83 12 .41 13.41z';
  // Santé des sept derniers jours : une fenêtre qui glisse, pas une semaine du lundi au
  // dimanche. Aujourd'hui en bas, teinté de vert, hier juste au-dessus, teinté de gris bleuté ;
  // un clic donne un panier, un deuxième en donne deux.
  import { app, ymd, addDays, health, healthLevel, cycleHealth, HEALTH_MAX, HEALTH } from './store.svelte.js';

  import { objectifs } from './series.js';

  // Sous chaque icône : la série en cours, dès deux jours. Aux couleurs du rang ensuite.
  const series = $derived(Object.fromEntries(objectifs().map((o) => [o.id, o])));
  const SHORT = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
  const today = $derived(new Date(new Date(app.now).setHours(0, 0, 0, 0)));
  // Replié, on voit hier et aujourd'hui ; un clic sur l'en-tête ouvre les sept jours.
  let open = $state(false);
  const n = $derived(open ? 7 : 2);
  const days = $derived(Array.from({ length: n }, (_, i) => addDays(today, i - n + 1)));
  const hier = $derived(ymd(addDays(today, -1)));
  const short = (d) => SHORT[(d.getDay() + 6) % 7];
  const score = $derived(
    days.reduce((n, d) => n + HEALTH.reduce((m, [k]) => m + healthLevel(ymd(d), k), 0), 0),
  );
  let rule = $state(null);
</script>

<div class="card">
  <button class="top" onclick={() => (open = !open)}>
    <b><Icone k="spa" c="#22c55e" /> Santé{open ? ' · 7 derniers jours' : ''}</b>
    <span><span class="count">{score}/{days.length * HEALTH_MAX * HEALTH.length}</span> {open ? '▴' : '▾'}</span>
  </button>
  <div class="line head">
    <span></span>
    {#each HEALTH as [k, name, color, icon]}
      <button class="ico" title={name} aria-label="{name} : la règle" onclick={() => (rule = rule === k ? null : k)}><Icone k={icon} c={color} />
        <small style="color: {series[k].attend ? 'var(--sub)' : (series[k].rang?.a ?? series[k].color)}">{series[k].jours > 1 ? `${series[k].jours} j` : ''}</small></button>
    {/each}
  </div>
  {#if rule}
    {@const [, name, color, icon, text] = HEALTH.find(([k]) => k === rule)}
    <button class="rule" style="--c: {color}" onclick={() => (rule = null)}>
      <span><Icone k={icon} c={color} /></span><span><b>{name}</b> — {text}</span>
    </button>
  {/if}
  {#each days as day}
    {@const d = ymd(day)}
    {@const now = d === ymd(today)}
    <div class="line" class:now class:hier={d === hier}>
      <span class="day">{now ? "Aujourd'hui" : d === hier ? 'Hier' : `${short(day)} ${day.getDate()}`}</span>
      {#each HEALTH as [k, name, color]}
        {@const v = healthLevel(d, k)}
        <span>
          <button class="box" style="--c: {color}" class:one={v === 1} class:two={v === 2}
            aria-label="{name}, {short(day)} {day.getDate()} : {v ? `${v} panier${v > 1 ? 's' : ''}` : 'pas coché'}"
            onclick={() => cycleHealth(d, k)}>
            {#key v}{#if v}<svg viewBox="0 0 24 24" aria-hidden="true" in:scale={{ duration: doux(220), start: 0.4, easing: backOut }}><path d={v === 2 ? DOUBLE : SIMPLE} /></svg>{/if}{/key}
          </button>
        </span>
      {/each}
    </div>
  {/each}
</div>

<style>
  .card { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; background: var(--card); flex: none; }
  .top { display: flex; justify-content: space-between; align-items: center; padding: 10px 14px;
         background: var(--soft); width: 100%; border: none; color: inherit; font: inherit; cursor: pointer; }
  .count { font-weight: 800; color: var(--sub); }
  .line { display: grid; grid-template-columns: 90px repeat(5, 1fr); align-items: center; padding: 5px 14px; }
  .line > span { text-align: center; }
  .line .day { text-align: left; font-weight: 600; }
  .head { padding-top: 8px; }
  .ico { font-size: 21px; line-height: 1; background: none; border: none; padding: 0; cursor: pointer; }
  .ico small { display: block; height: 15px; margin-top: 2px; font-size: 11.5px; font-weight: 900; line-height: 15px; }
  .rule { display: flex; gap: 10px; align-items: flex-start; text-align: left; width: 100%; padding: 9px 14px;
          font-size: 13.5px; line-height: 1.35; background: color-mix(in srgb, var(--c) 12%, transparent);
          border: none; border-left: 3px solid var(--c); color: inherit; cursor: pointer; }
  .now { background: color-mix(in srgb, #22c55e 10%, transparent); }
  .hier { background: color-mix(in srgb, #64748b 8%, transparent); }
  .now .day, .hier .day { font-weight: 900; }
  .now .day { font-size: 12.5px; }
  .box { width: 30px; height: 30px; border-radius: 9px; border: 2px solid var(--line); font-weight: 900; font-size: 16px; line-height: 1; cursor: pointer; }
  .box { display: grid; place-items: center; margin: 0 auto; padding: 0; background: none; color: var(--c);
          transition: background-color .22s ease-out, border-color .22s ease-out; }
  .box.one { background: color-mix(in srgb, var(--c) 18%, transparent); border-color: var(--c); }
  .box.two { background: var(--c); border-color: var(--c); color: #fff; }
  .box svg { width: 19px; height: 19px; fill: currentColor; }
</style>
