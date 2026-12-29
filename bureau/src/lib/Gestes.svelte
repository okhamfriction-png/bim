<script>
  // Ce qu'on fait d'une tâche ouverte, en icônes : la mettre dans Today, lui prévoir un jour, la modifier.
  // Pleine, l'icône dit que c'est déjà le cas. Même rangée que Gestes (lib/prevoir.dart).
  import Icone from './Icone.svelte';
  import Prevoir from './Prevoir.svelte';
  import Theme from './Theme.svelte';
  import { app, ymd, dateOf, repeats, pressing, pickedToday, toggleToday, putOn } from './store.svelte.js';
  let { t, said = null, onedit = null } = $props(); // onedit absent : elle se modifie ailleurs
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  // Un appel ou une échéance du jour sont dans Today d'office : rien à déplacer.
  const moves = $derived(!t.call && !pressing(t));
  const planned = $derived(!repeats(t) && t.pickedOn > ymd(new Date(app.now)));
  let planning = $state(false);
  let theming = $state(null); // le jour dont on choisit le thème
  // La ligne change de boîte : on dit où elle est partie, avec de quoi revenir en arrière. Elle s'en va
  // avec ce composant, alors tout est lu avant.
  function move(act) {
    const task = t, say = said, before = t.pickedOn;
    act(task);
    const today = ymd(new Date(app.now));
    const where = task.pickedOn === today ? 'Today' : task.pickedOn > today ? cap(short.format(dateOf(task.pickedOn))) : 'To do';
    say?.(`${where} : ${task.title}`, () => putOn(task, before ? dateOf(before) : null));
  }
  function choose(d) {
    planning = false;
    repeats(t) ? (theming = d) : move((task) => putOn(task, d));
  }
</script>

<div class="acts">
  {#if !repeats(t) && moves}
    {@const on = pickedToday(t)}
    <button class:on style="--c: var(--accent); --on: var(--on-accent)" onclick={() => move(toggleToday)} aria-pressed={on}
      title={on ? 'Remettre dans To do' : 'Mettre dans Today'} aria-label={on ? 'Remettre dans To do' : 'Mettre dans Today'}><Icone k="wb_sunny" /></button>
  {/if}
  {#if repeats(t) || moves}
    <button class:on={planned} style="--c: #8b5cf6; --on: #fff" onclick={() => (planning = true)} title="Prévoir un jour" aria-label="Prévoir un jour"><Icone k="calendar_month" /></button>
  {/if}
  {#if onedit}<button onclick={onedit} title="Modifier la tâche" aria-label="Modifier la tâche"><Icone k="edit" /></button>{/if}
</div>
{#if planning}<Prevoir {t} {choose} close={() => (planning = false)} />{/if}
{#if theming}<Theme {t} day={theming} close={() => (theming = null)} />{/if}

<style>
  .acts { display: flex; gap: 8px; }
  .acts button { --c: var(--sub); flex: none; display: grid; place-items: center; width: 38px; height: 38px; padding: 0; border: none; border-radius: 50%;
           font-size: 19px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); cursor: pointer; }
  .acts button:hover { background: color-mix(in srgb, var(--c) 26%, transparent); }
  .acts button.on { color: var(--on); background: var(--c); }
</style>
