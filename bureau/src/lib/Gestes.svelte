<script>
  // Ce qu'on fait d'une tâche ouverte, en icônes : la mettre dans Today, la passer à demain, lui prévoir un jour, la
  // modifier. Pleine, l'icône dit que c'est déjà le cas. Dans un jour, elle prend une heure, et son thème si elle revient. Même rangée que Gestes (lib/prevoir.dart).
  import Icone from './Icone.svelte';
  import Prevoir from './Prevoir.svelte';
  import Theme from './Theme.svelte';
  import Heure from './Heure.svelte';
  import { app, ymd, dateOf, addDays, repeats, pressing, pickedToday, leftToday, putOn } from './store.svelte.js';
  import { aPlacer, ditMise, heureLe } from './heures.js';
  import { poserLe } from './journee.js';
  let { t, said = null, onedit = null } = $props(); // onedit absent : elle se modifie ailleurs
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  // Un appel ou une échéance du jour sont dans Today d'office : rien à déplacer.
  const moves = $derived(!t.call && !pressing(t));
  const planned = $derived(!repeats(t) && t.pickedOn > ymd(new Date(app.now)));
  let planning = $state(false);
  let theming = $state(null); // le jour dont on choisit l'heure et le thème
  let leaving = $state(false); // elle quitte Today pour ce jour-là
  let hour = $state(null); // le jour où elle va, dont on choisit l'heure
  // La ligne change de boîte : on dit où elle est partie, avec de quoi revenir en arrière. Elle s'en va
  // avec ce composant, alors tout est lu avant.
  function out() {
    const task = t, day = dateOf(t.pickedOn), at = heureLe(t, day);
    putOn(task, null);
    said?.(`To do : ${task.title}`, () => poserLe(task, day, at));
  }
  /** Dit où elle est partie. Elle s'en va avec ce composant, alors tout est lu en ouvrant. */
  const placed = (task, say, d) => (mise) =>
    say?.(ditMise(mise, task.title, { quand: ymd(d) === ymd(new Date(app.now)) ? '' : `${cap(short.format(d))}, ` }), mise.undo);
  function choose(d, leave = false) {
    planning = false;
    leaving = leave;
    repeats(t) ? (theming = d) : d ? (hour = d) : out();
  }
</script>

<div class="acts">
  {#if !repeats(t) && moves}
    {@const on = pickedToday(t)}
    <button class:on style="--c: var(--accent); --on: var(--on-accent)" onclick={() => (on ? out() : (hour = new Date(app.now)))} aria-pressed={on}
      title={on ? 'Remettre dans To do' : 'Mettre dans Today'} aria-label={on ? 'Remettre dans To do' : 'Mettre dans Today'}><Icone k="wb_sunny" /></button>
  {/if}
  {#if leftToday(t)}
    <button style="--c: #0ea5e9" onclick={() => choose(addDays(new Date(app.now), 1), true)} title="Passer à demain" aria-label="Passer à demain"><Icone k="arrow_forward" /></button>
  {/if}
  {#if repeats(t) || moves}
    <button class:on={planned} style="--c: #8b5cf6; --on: #fff" onclick={() => (planning = true)} title="Prévoir un jour" aria-label="Prévoir un jour"><Icone k="calendar_month" /></button>
  {/if}
  {#if onedit}<button onclick={onedit} title="Modifier la tâche" aria-label="Modifier la tâche"><Icone k="edit" /></button>{/if}
</div>
{#if planning}<Prevoir {t} {choose} close={() => (planning = false)} />{/if}
{#if hour}<Heure x={aPlacer(t, hour)} jour={hour} pose close={() => (hour = null)} fait={placed(t, said, hour)} />{/if}
{#if theming}<Theme {t} day={theming} quitte={leaving} fait={placed(t, said, theming)} close={() => (theming = null)} />{/if}

<style>
  .acts { display: flex; gap: 8px; }
  .acts button { --c: var(--sub); flex: none; display: grid; place-items: center; width: 38px; height: 38px; padding: 0; border: none; border-radius: 50%;
           font-size: 19px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); cursor: pointer; }
  .acts button:hover { background: color-mix(in srgb, var(--c) 26%, transparent); }
  .acts button.on { color: var(--on); background: var(--c); }
</style>
