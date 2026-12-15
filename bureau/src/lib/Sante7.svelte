<script>
  // Santé des sept derniers jours : une fenêtre qui glisse, pas une semaine du lundi au
  // dimanche. Aujourd'hui en bas, en évidence ; un clic coche une case.
  import { app, ymd, addDays, health, cycleHealth, HEALTH } from './store.svelte.js';

  const SHORT = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
  const today = $derived(new Date(new Date(app.now).setHours(0, 0, 0, 0)));
  // Replié, on ne voit que la journée ; un clic sur l'en-tête ouvre les sept jours.
  let open = $state(false);
  const days = $derived(open ? Array.from({ length: 7 }, (_, i) => addDays(today, i - 6)) : [today]);
  const short = (d) => SHORT[(d.getDay() + 6) % 7];
  const score = $derived(
    days.reduce((n, d) => n + HEALTH.filter(([k]) => health(ymd(d), k) === true).length, 0),
  );
  let rule = $state(null);
</script>

<div class="card">
  <button class="top" onclick={() => (open = !open)}>
    <b>🌱 Santé · {open ? '7 derniers jours' : "aujourd'hui"}</b>
    <span><span class="count">{score}/{days.length * HEALTH.length}</span> {open ? '▴' : '▾'}</span>
  </button>
  <div class="line head">
    <span></span>
    {#each HEALTH as [k, name, , icon]}
      <button class="ico" title={name} aria-label="{name} : la règle" onclick={() => (rule = rule === k ? null : k)}>{icon}</button>
    {/each}
  </div>
  {#if rule}
    {@const [, name, color, icon, text] = HEALTH.find(([k]) => k === rule)}
    <button class="rule" style="--c: {color}" onclick={() => (rule = null)}>
      <span>{icon}</span><span><b>{name}</b> — {text}</span>
    </button>
  {/if}
  {#each days as day}
    {@const d = ymd(day)}
    {@const now = d === ymd(today)}
    <div class="line" class:now={now && open}>
      <span class="day">{now ? "Aujourd'hui" : `${short(day)} ${day.getDate()}`}</span>
      {#each HEALTH as [k, name, color]}
        {@const v = health(d, k)}
        <span>
          <button class="box" style="--c: {color}" class:yes={v === true}
            aria-label="{name}, {short(day)} {day.getDate()} : {v === true ? 'coché' : 'pas coché'}"
            onclick={() => cycleHealth(d, k)}>{v === true ? '✓' : ''}</button>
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
  .rule { display: flex; gap: 10px; align-items: flex-start; text-align: left; width: 100%; padding: 9px 14px;
          font-size: 13.5px; line-height: 1.35; background: color-mix(in srgb, var(--c) 12%, transparent);
          border: none; border-left: 3px solid var(--c); color: inherit; cursor: pointer; }
  .now { background: color-mix(in srgb, #22c55e 10%, transparent); }
  .now .day { font-weight: 900; font-size: 12.5px; }
  .box { width: 30px; height: 30px; border-radius: 9px; border: 2px solid var(--line); font-weight: 900; font-size: 16px; line-height: 1; cursor: pointer; }
  .box.yes { background: var(--c); border-color: var(--c); color: #fff; }
</style>
