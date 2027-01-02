<script>
  // Ce qu'on fait d'une tâche ouverte, en icônes : la mettre dans Today, la passer à demain, l'échanger avec une autre, lui
  // prévoir un jour, la modifier. Pleine, l'icône dit que c'est déjà le cas. Dans un jour, elle prend une heure, et son thème si elle revient. Même rangée que Gestes (lib/prevoir.dart).
  import Icone from './Icone.svelte';
  import Deplacer from './Deplacer.svelte';
  import Echanger from './Echanger.svelte';
  import { app, ymd, dateOf, addDays, repeats, pressing, pickedToday, leftToday, putOn } from './store.svelte.js';
  import { aPlacer, heureLe } from './heures.js';
  import { journee, poserLe } from './journee.js';
  // onedit absent : elle se modifie ailleurs ; calendrier faux : sa ligne le porte déjà, dans la journée.
  let { t, said = null, onedit = null, calendrier = true } = $props();
  // Un appel ou une échéance du jour sont dans Today d'office : rien à déplacer.
  const moves = $derived(!t.call && !pressing(t));
  const planned = $derived(!repeats(t) && t.pickedOn > ymd(new Date(app.now)));
  let swapping = $state.raw(null); // sa ligne de la journée, à échanger avec une autre
  let going = $state(null); // { vers } : où elle va ; sans jour, le calendrier le demande
  // La ligne change de boîte : on dit où elle est partie, avec de quoi revenir en arrière. Elle s'en va
  // avec ce composant, alors tout est lu avant.
  function out() {
    const task = t, day = dateOf(t.pickedOn), at = heureLe(t, day);
    putOn(task, null);
    said?.(`To do : ${task.title}`, () => poserLe(task, day, at));
  }
</script>

<div class="acts">
  {#if !repeats(t) && moves}
    {@const on = pickedToday(t)}
    <button class:on style="--c: var(--accent); --on: var(--on-accent)" onclick={() => (on ? out() : (going = { vers: new Date(app.now) }))} aria-pressed={on}
      title={on ? 'Remettre dans To do' : 'Mettre dans Today'} aria-label={on ? 'Remettre dans To do' : 'Mettre dans Today'}><Icone k="wb_sunny" /></button>
  {/if}
  {#if leftToday(t)}
    <button style="--c: #0ea5e9" onclick={() => (going = { vers: addDays(new Date(app.now), 1) })} title="Passer à demain" aria-label="Passer à demain"><Icone k="arrow_forward" /></button>
    <button style="--c: #0d9488" onclick={() => (swapping = journee(new Date(app.now)).find((x) => x.tache?.id === t.id) ?? null)}
      title="Échanger avec une autre tâche" aria-label="Échanger avec une autre tâche"><Icone k="swap_horiz" /></button>
  {/if}
  {#if calendrier && (repeats(t) || moves)}
    <button class:on={planned} style="--c: #8b5cf6; --on: #fff" onclick={() => (going = { vers: null })} title="Prévoir un jour" aria-label="Prévoir un jour"><Icone k="calendar_month" /></button>
  {/if}
  {#if onedit}<button onclick={onedit} title="Modifier la tâche" aria-label="Modifier la tâche"><Icone k="edit" /></button>{/if}
</div>
{#if going}<Deplacer x={aPlacer(t, new Date(app.now))} vers={going.vers} {said} close={() => (going = null)} />{/if}
{#if swapping}<Echanger x={swapping} jour={new Date(app.now)} {said} close={() => (swapping = null)} />{/if}

<style>
  .acts { display: flex; gap: 8px; }
  .acts button { --c: var(--sub); flex: none; display: grid; place-items: center; width: 38px; height: 38px; padding: 0; border: none; border-radius: 50%;
           font-size: 19px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); cursor: pointer; }
  .acts button:hover { background: color-mix(in srgb, var(--c) 26%, transparent); }
  .acts button.on { color: var(--on); background: var(--c); }
</style>
