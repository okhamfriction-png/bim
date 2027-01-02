<script>
  // Fiche d'un bloc fixe de l'agenda : son nom, ses heures, ses jours, ses semaines. On le retire
  // un jour, on le supprime, lui ou tous ceux du même nom d'un coup. Comme lib/blocs.dart.
  import Icone from './Icone.svelte';
  import Echanger from './Echanger.svelte';
  import {
    blockOf, blocksNamed, saveBlock, removeBlocks, restoreBlocks, skipDay, unskipDay,
    moveBlock, moveOf, daysSay, weekSay, weekLabel, kidsWeek, hm, ymd, dateOf, mondayOf, addDays, weekOf,
  } from './store.svelte.js';
  import { echangeable } from './heures.js';
  import { journee } from './journee.js';

  let { id, orig = null, close, said = () => {} } = $props();
  const b = blockOf(id);
  const fixed = b?.fixed !== false;
  let label = $state(b?.label ?? '');
  const pad = (n) => String(n).padStart(2, '0');
  const clock = (m) => `${pad(Math.floor(m / 60))}:${pad(m % 60)}`;
  const mins = (t) => (t ? Number(t.split(':')[0]) * 60 + Number(t.split(':')[1]) : 0);
  let start = $state(clock(b?.start ?? 540));
  let end = $state(clock(b?.end ?? 720));
  let days = $state([...(b?.days ?? [])]);
  let week = $state(b?.week ?? '*');
  let deleting = $state(false);
  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const NAMES = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  const fmtDay = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const same = $derived(b ? blocksNamed(b.label) : []);
  const mis = moveOf(id, orig); // mis ailleurs cette fois-là : c'est de ce jour-là qu'on parle
  const le = mis?.toDate || orig;
  // Sa ligne ce jour-là, ou celle de la tâche à qui il donne son heure. Un jour passé ne change plus.
  const ligne = !le || le < ymd(new Date()) ? null : journee(dateOf(le)).find((x) => x.bloc?.id === id && x.bloc.orig === orig);
  let echange = $state(false); // une autre tâche prend sa place ce jour-là : le choix remplace cette fiche
  const ok = $derived(label.trim() && days.length && (!fixed || mins(end) > mins(start)));
  // Avec ou sans enfants : la semaine A est-elle celle des enfants ? On regarde un lundi de chaque.
  const anchorA = $derived.by(() => {
    const m = mondayOf(new Date());
    return weekOf(m) === 'a' ? m : addDays(m, 7);
  });
  const kidsA = $derived(kidsWeek(anchorA));

  function flip(d) {
    if (days.includes(d)) {
      if (days.length > 1) days = days.filter((x) => x !== d); // il en faut au moins un : sinon, c'est supprimer
    } else days = [...days, d].sort((x, y) => x - y);
  }
  function save(e) {
    e?.preventDefault();
    if (!ok) return;
    saveBlock(b, { label, start: mins(start), end: mins(end), days, week });
    said(`« ${b.label} » : ${daysSay(b.days)}, ${weekSay(b.week)}`);
    close();
  }
  function drop(what) {
    // Figé avant de fermer : « Annuler » arrive quand la fiche n'est plus là.
    const bid = id, day = orig, name = b.label, m = mis;
    if (what === 'jour') {
      skipDay(bid, day);
      said(`« ${name} » retiré le ${fmtDay.format(dateOf(le))}`,
        () => (m?.toDate ? moveBlock(bid, day, m.toDate, m.toStart, m.duree) : unskipDay(bid, day)));
    } else {
      const ids = what === 'tous' ? same.map((x) => x.id) : [bid];
      const gone = removeBlocks(ids);
      said(gone.length > 1 ? `${gone.length} blocs « ${name} » supprimés` : `« ${name} » supprimé`, () => restoreBlocks(gone));
    }
    close();
  }
</script>

{#if echange}<Echanger x={ligne} jour={dateOf(le)} {said} {close} />
{:else}
<div class="veil" onclick={close} role="presentation"></div>
{#if b}
<form class="card" onsubmit={save}>
  <div class="head">
    <h3><Icone k={fixed ? 'event' : 'place'} /> {fixed ? 'Bloc fixe' : 'Repère'}</h3>
    {#if ligne && echangeable(ligne, dateOf(le))}<button type="button" class="swap" title="Échanger avec une autre tâche" aria-label="Échanger avec une autre tâche" onclick={() => (echange = true)}><Icone k="swap_horiz" /></button>{/if}
    <button type="button" class="btn del" onclick={() => (deleting = !deleting)}><Icone k="delete" /> Supprimer</button>
  </div>
  {#if deleting}
    <div class="drop">
      {#if orig}
        <button type="button" onclick={() => drop('jour')}>
          <b>Seulement le {fmtDay.format(dateOf(le))}</b><span>Les autres jours, il reste</span>
        </button>
      {/if}
      <button type="button" class="red" onclick={() => drop('bloc')}>
        <b>Ce {fixed ? 'bloc' : 'repère'}, tous ses jours</b>
        <span>{daysSay(b.days)} · {weekSay(b.week)} · {hm(b.start)}{fixed ? ` – ${hm(b.end)}` : ''}</span>
      </button>
      {#if same.length > 1}
        <button type="button" class="red" onclick={() => drop('tous')}>
          <b>Les {same.length} blocs « {b.label} » d'un coup</b><span>Toutes les semaines, tous les horaires</span>
        </button>
      {/if}
    </div>
  {/if}
  <input class="text" bind:value={label} placeholder="Rue, sport, répétition…" aria-label="Nom du bloc" />
  <div class="row">
    <input type="time" bind:value={start} aria-label="Début" />
    {#if fixed}<span class="arrow">→</span><input type="time" bind:value={end} aria-label="Fin" />{/if}
  </div>
  <div class="days">
    {#each LETTERS as l, i}
      <button type="button" class="day" class:on={days.includes(i + 1)} title={NAMES[i]} onclick={() => flip(i + 1)}>{l}</button>
    {/each}
  </div>
  <div class="weeks">
    <button type="button" class="week" class:on={week === '*'} onclick={() => (week = '*')}>Toutes les semaines</button>
    {#each ['a', 'b'] as w}
      {@const kids = w === 'a' ? kidsA : !kidsA}
      <button type="button" class="week" class:on={week === w} style="--c: {kids ? '#ec4899' : '#0ea5e9'}" onclick={() => (week = w)}>
        <Icone k={kids ? 'family_restroom' : 'self_improvement'} /> {weekLabel(w)}
      </button>
    {/each}
  </div>
  <div class="actions">
    <span class="grow"></span>
    <button type="button" class="btn" onclick={close}>Annuler</button>
    <button class="btn primary" disabled={!ok}>Enregistrer</button>
  </div>
</form>
{/if}
{/if}

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 14vh; left: 50%; transform: translateX(-50%); width: min(500px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 12px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  .head { display: flex; align-items: center; justify-content: space-between; }
  h3 { margin: 0; font-size: 18px; }
  .swap { margin-left: auto; padding: 4px 10px; font-size: 20px; line-height: 1; color: #0d9488; }
  .del { color: var(--p0); }
  .drop { display: flex; flex-direction: column; gap: 6px; padding: 8px; border-radius: 12px; background: var(--soft); }
  .drop button { display: flex; flex-direction: column; align-items: flex-start; gap: 2px; text-align: left; padding: 8px 10px;
                 border-radius: 10px; border: 1px solid var(--line); background: var(--card); }
  .drop button:hover { border-color: var(--sub); }
  .drop b { font-size: 14px; }
  .drop span { font-size: 12.5px; color: var(--sub); }
  .drop .red b { color: var(--p0); }
  .text { font-size: 16px; }
  .row { display: flex; gap: 10px; align-items: center; }
  .row input { flex: 1; font-weight: 700; }
  .arrow { color: var(--sub); font-size: 18px; }
  .days { display: flex; justify-content: space-between; }
  .day { width: 40px; height: 40px; border-radius: 50%; border: 1.5px solid var(--line); font-weight: 800; color: var(--sub);
         transition: background-color .15s ease-out, border-color .15s ease-out; }
  .day.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
  .weeks { display: flex; flex-wrap: wrap; gap: 6px; }
  .week { --c: var(--accent); border: 1.5px solid var(--line); border-radius: 99px; padding: 5px 12px; font-size: 13px; font-weight: 700; color: var(--sub); }
  .week.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 16%, transparent); }
  .actions { display: flex; align-items: center; gap: 8px; padding-top: 4px; }
  .grow { flex: 1; }
  .btn:disabled { opacity: .45; cursor: default; }
</style>
