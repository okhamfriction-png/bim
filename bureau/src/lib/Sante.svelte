<script>
  import Icone from './Icone.svelte';
  import { scale } from 'svelte/transition';
  import { backOut } from 'svelte/easing';
  import { doux } from './motion.js';
  // Une coche : un panier. Deux coches : deux paniers.
  const SIMPLE = 'M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z';
  const DOUBLE = 'M18 7l-1.41-1.41-6.34 6.34 1.41 1.41L18 7zm4.24-1.41L11.66 16.17 7.48 12l-1.41 1.41L11.66 19l12-12-1.42-1.41zM.41 13.41L6 19l1.41-1.41L1.83 12 .41 13.41z';
  // Santé du jour : une ligne par jour de la semaine, à part des points (lib/sante.dart).
  import { app, ymd, dateOf, addDays, health, healthLevel, cycleHealth, HEALTH_MAX, healthTotal, HEALTH } from './store.svelte.js';

  let { sprint } = $props(); // le lundi de la semaine affichée
  const KEYS = HEALTH;
  const SHORT = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
  const MOIS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  const today = $derived(new Date(new Date(app.now).setHours(0, 0, 0, 0)));
  const td = $derived(ymd(today));
  // Replié par défaut : la veille seule (c'est elle qu'on remplit), même si elle tombe la semaine
  // d'avant. Un clic sur l'en-tête montre la semaine.
  let open = $state(false);
  let pick = $state(null); // jour choisi à la main ; null = la veille
  const eve = $derived(addDays(today, -1));
  const cur = $derived(pick ?? eve);
  const monday = (d) => addDays(d, -((d.getDay() + 6) % 7));
  const mon = $derived(monday(cur));
  const sun = $derived(addDays(mon, 6));
  const shown = $derived(open ? Array.from({ length: 7 }, (_, i) => addDays(mon, i)) : [cur]);
  const score = $derived(healthTotal(ymd(mon)));
  const short = (day) => SHORT[(day.getDay() + 6) % 7];
  // Navigation : jour par jour quand c'est replié, semaine par semaine quand c'est déplié.
  const step = $derived(open ? 7 : 1);
  const label = $derived(
    open
      ? mon.getMonth() === sun.getMonth()
        ? `${mon.getDate()} – ${sun.getDate()} ${MOIS[sun.getMonth()]}`
        : `${mon.getDate()} ${MOIS[mon.getMonth()]} – ${sun.getDate()} ${MOIS[sun.getMonth()]}`
      : `${short(cur)} ${cur.getDate()} ${MOIS[cur.getMonth()]}`,
  );
  const canNext = $derived(
    open ? ymd(monday(addDays(cur, 7))) <= ymd(monday(today)) : ymd(addDays(cur, 1)) <= td,
  );
  const go = (n) => (pick = addDays(cur, n));
  let rule = $state(null); // colonne dont la règle est affichée
</script>

<div class="sante">
  <button class="top" onclick={() => (open = !open)} aria-expanded={open}>
    <div><b><Icone k="spa" c="#22c55e" /> Santé du jour</b></div>
    <span class="count">Santé : {score}/{7 * HEALTH_MAX * KEYS.length} {open ? '▾' : '▸'}</span>
  </button>
  <div class="nav">
    <button class="arrow" onclick={() => go(-step)} aria-label={open ? 'Semaine précédente' : 'Jour précédent'}>‹</button>
    <span class="label">{label}</span>
    {#if ymd(cur) !== ymd(eve)}
      <button class="back" onclick={() => (pick = null)}>Hier</button>
    {/if}
    <button class="arrow" onclick={() => go(step)} disabled={!canNext} aria-label={open ? 'Semaine suivante' : 'Jour suivant'}>›</button>
  </div>
  <div class="line head"><span></span>{#each KEYS as [k, name, color, icon]}<button class="ico" title={name} aria-label="{name} : la règle" onclick={() => (rule = rule === k ? null : k)}><Icone k={icon} c={color} /></button>{/each}</div>
  {#if rule}
    {@const [, name, color, icon, text] = KEYS.find(([k]) => k === rule)}
    <button class="rule" style="--c: {color}" onclick={() => (rule = null)}>
      <span><Icone k={icon} c={color} /></span>
      <span><b>{name}</b> — {text}</span>
    </button>
  {/if}
  {#each shown as day}
    {@const d = ymd(day)}
    <div class="line" class:now={d === ymd(eve)} class:future={d > td}>
      <span class="day">{short(day)} {day.getDate()}</span>
      {#each KEYS as [k, name, color]}
        {@const v = healthLevel(d, k)}
        <span>
          <button class="box" style="--c: {color}" class:one={v === 1} class:two={v === 2} disabled={d > td}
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
  .sante { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; margin-top: 14px; flex: none; background: var(--card); }
  .top { width: 100%; text-align: left; display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 10px 14px; background: var(--soft); }
  .count { font-weight: 800; white-space: nowrap; }
  .line { display: grid; grid-template-columns: 90px repeat(5, 1fr); align-items: center; padding: 5px 14px; }
  .line > span { text-align: center; }
  .line .day { text-align: left; font-weight: 600; }
  .head { font-size: 12.5px; font-weight: 800; color: var(--sub); padding-top: 8px; }
  .ico { font-size: 22px; line-height: 1; background: none; border: none; padding: 0; cursor: pointer; }
  .rule {
    display: flex; gap: 10px; align-items: flex-start; text-align: left; width: 100%;
    padding: 9px 14px; font-size: 13.5px; line-height: 1.35;
    background: color-mix(in srgb, var(--c) 12%, transparent);
    border-left: 3px solid var(--c);
  }
  .now { background: color-mix(in srgb, #22c55e 10%, transparent); }
  .now .day { font-weight: 900; }
  .future { opacity: .35; }
  .box { width: 30px; height: 30px; border-radius: 9px; border: 2px solid var(--line); font-weight: 900; font-size: 16px; line-height: 1; }
  .box:disabled { cursor: default; }
  .box { display: grid; place-items: center; margin: 0 auto; padding: 0; background: none; color: var(--c);
          transition: background-color .22s ease-out, border-color .22s ease-out; }
  .box.one { background: color-mix(in srgb, var(--c) 18%, transparent); border-color: var(--c); }
  .box.two { background: var(--c); border-color: var(--c); color: #fff; }
  .box svg { width: 19px; height: 19px; fill: currentColor; }
</style>
