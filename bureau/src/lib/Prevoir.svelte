<script>
  // Prévoir un jour : le reste du mois en cours et le mois d'après. Un clic sur un jour y pose la tâche ;
  // elle y prend son heure, et son thème si elle revient. `x` : une ligne de la journée, tâche ou pas.
  // Même calendrier que JourSheet (lib/prevoir.dart).
  import { onMount } from 'svelte';
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import { app, ymd, repeats, prepared, kidsWeek, weekName } from './store.svelte.js';
  import { themePlanned } from './themes.js';
  import { monthsAhead } from './calendrier.js';
  let { x, choose, close } = $props(); // choose(jour) ; null pour l'en retirer
  const t = $derived(x.tache);
  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const month = new Intl.DateTimeFormat('fr-FR', { month: 'long' });
  const long = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  const now = $derived(new Date(app.now));
  const today = $derived(ymd(now));
  const chosen = (d) => (!t ? false : repeats(t) ? themePlanned(t, d) : t.pickedOn === ymd(d) && ymd(d) >= today);
  let dialog;
  onMount(() => dialog.showModal());
</script>

<dialog bind:this={dialog} aria-label="Prévoir un jour" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <div class="in">
    <header>
      {#if t}<Pastille {t} size={34} />{:else}<Pastille k={x.sujet} size={34} />{/if}
      <h2>{x.nom}</h2>
      {#if t && !repeats(t) && t.pickedOn > today}
        <button class="x off" onclick={() => choose(null)} title="Retirer de ce jour" aria-label="Retirer de ce jour"><Icone k="event_busy" /></button>
      {/if}
      <button class="x" aria-label="Fermer" onclick={close}>✕</button>
    </header>
    {#each monthsAhead(now) as m, i (m.first.getMonth())}
      <h3>{cap(month.format(m.first))}</h3>
      <div class="grid">
        <!-- Les mêmes colonnes pour les deux mois : leurs lettres se lisent une fois. -->
        {#if i === 0}{#each LETTERS as l}<small>{l}</small>{/each}<i></i>{/if}
        {#each m.weeks as w}
          {#each w as d}
            {#if d}
              {@const past = ymd(d) < today}
              <button class="d" class:on={chosen(d)} class:now={ymd(d) === today} disabled={past} aria-pressed={chosen(d)}
                title={cap(long.format(d))} aria-label={cap(long.format(d))} onclick={() => choose(d)}>
                {d.getDate()}<i class:set={!past && prepared(d)}></i>
              </button>
            {:else}<span></span>{/if}
          {/each}
          <!-- Avec ou sans les enfants : ça se lit au bout de la semaine. -->
          {@const k = w.find(Boolean)}
          <em style="color: {kidsWeek(k) ? '#ec4899' : '#0ea5e9'}" title={weekName(k)}><Icone k={kidsWeek(k) ? 'family_restroom' : 'self_improvement'} /></em>
        {/each}
      </div>
    {/each}
  </div>
</dialog>

<style>
  dialog { width: min(94vw, 400px); max-height: 90dvh; margin: auto; padding: 0; border: none; border-radius: 20px;
           background: var(--card); color: var(--ink); overflow: auto; overscroll-behavior: contain; }
  dialog::backdrop { background: #0007; }
  .in { padding: 12px 18px 16px; }
  header { display: flex; align-items: center; gap: 11px; }
  h2 { flex: 1; min-width: 0; margin: 0; font-size: 17px; line-height: 1.2; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  h3 { margin: 14px 4px 6px; font-size: 15px; font-weight: 900; }
  .x { flex: none; border: none; background: none; font: inherit; color: var(--sub); padding: 6px 8px; border-radius: 10px; cursor: pointer; }
  .x:hover { background: var(--soft); }
  .off { font-size: 20px; line-height: 1; color: var(--p0); }
  .grid { display: grid; grid-template-columns: repeat(7, 1fr) 24px; align-items: center; justify-items: center; row-gap: 3px; }
  small { font-size: 12px; font-weight: 800; color: var(--sub); padding-bottom: 3px; }
  .d { position: relative; width: 40px; height: 40px; padding: 0; border: 1.8px solid transparent; border-radius: 50%; background: none;
       font: inherit; font-size: 15px; font-weight: 600; color: inherit; cursor: pointer; }
  .d:hover:not(:disabled, .on) { background: color-mix(in srgb, #8b5cf6 16%, transparent); }
  .d:disabled { color: var(--line); cursor: default; }
  .d.now { border-color: var(--accent); font-weight: 900; }
  .d.on { border-color: #8b5cf6; background: #8b5cf6; color: #fff; font-weight: 900; }
  .d i { position: absolute; left: 50%; bottom: 4px; width: 5px; height: 5px; margin-left: -2.5px; border-radius: 50%; }
  .d i.set { background: #e9a217; }
  .d.on i.set { background: #fff; }
  em { font-size: 17px; line-height: 1; }
</style>
