<script>
  // Le récap : tout ce qui est programmé. Trois onglets : ce qui revient (les éphémères, avec leurs
  // jours qu'on change d'un clic), ce qui reste tant que ce n'est pas fait (les persistantes, avec
  // leur date limite), et le backlog : ce qui n'est nulle part, en attendant qu'il le place.
  // Même fenêtre que sur le téléphone (lib/recap.dart).
  import { app, ymd, addDays, todayTasks, repeats, repeatOf, repeatLabel, repeatDays, repeatKidDays, splitsOnKids,
    nextDue, flipDay, setDeadline, deadlineOf, runs, parked, stays, pressing, toggleToday, backlog, shelved,
    shelve } from './store.svelte.js';
  import { typeOf, typeIcon, typeColor } from './types.js';
  import Saisie from './Saisie.svelte';
  import Task from './Task.svelte';

  let { close, first = null } = $props(); // `first` : la tâche dont la fiche s'ouvre d'emblée
  let tab = $state(first && !repeats(first) ? 'p' : 'e');
  let editing = $state(first?.id ?? null); // la tâche dont la fiche est ouverte

  let adding = $state(false); // le petit plus, sous la dernière ligne

  const now = $derived(new Date(app.now));
  const coming = () => (app.doc.tasks ?? []).filter((t) => !t.deleted && repeats(t))
    .map((t) => ({ t, next: nextDue(t) }))
    .sort((a, b) => (a.next ? +a.next : Infinity) - (b.next ? +b.next : Infinity) || (a.t.rank ?? 0) - (b.t.rank ?? 0));
  // L'ordre à l'ouverture : changer un jour ne fait pas sauter la ligne sous le curseur.
  const order = coming().map((x) => x.t.id);
  const place = (x) => (order.includes(x.t.id) ? order.indexOf(x.t.id) : order.length);
  const back = $derived(coming().sort((a, b) => place(a) - place(b)));
  const stay = $derived(todayTasks(now).filter((t) => !repeats(t)));
  const shelf = $derived(backlog().filter(shelved));
  const tip = $derived(tab === 'e' ? 'Nouvelle éphémère' : tab === 'b' ? 'Nouvelle au backlog' : 'Nouvelle persistante');
  const groups = $derived([
    ['Avec une date', stay.filter(runs).sort((a, b) => (deadlineOf(a) < deadlineOf(b) ? -1 : 1))],
    ['Sans date', stay.filter((t) => !runs(t) && !parked(t))],
    ['Parking', stay.filter((t) => !runs(t) && parked(t))],
  ].filter(([, l]) => l.length));

  const fmt = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (x) => (x ? x[0].toUpperCase() + x.slice(1) : x);
  const when = (d) => !d ? 'Plus de date'
    : ymd(d) === ymd(now) ? "Aujourd'hui" : ymd(d) === ymd(addDays(now, 1)) ? 'Demain' : cap(fmt.format(d));
  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const NAMES = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
  const flip = (t) => (editing = editing === t.id ? null : t.id);
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && !adding && close()} />
<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Récap">
  <div class="head">
    <h3>🗓️ Récap</h3>
    <button class="x" onclick={close} aria-label="Fermer">✕</button>
  </div>
  <div class="seg">
    <button class:on={tab === 'e'} onclick={() => (tab = 'e')}>Éphémères · {back.length}</button>
    <button class:on={tab === 'p'} onclick={() => (tab = 'p')}>Persistantes · {stay.length}</button>
    <button class:on={tab === 'b'} onclick={() => (tab = 'b')}>Backlog · {shelf.length}</button>
  </div>
  <div class="list">
    {#if tab === 'e'}
      {#each back as { t, next } (t.id)}
        {@const c = typeColor(typeOf(t))}
        <div class="one">
          <div class="row">
            <button class="name" onclick={() => flip(t)} title="Tout régler">
              <span class="dot" style="--c: {c}">{typeIcon(typeOf(t))}</span><b>{t.title}</b>
            </button>
            <span class="when">{when(next)}</span>
            <button class="tune" onclick={() => flip(t)} title="Tout régler" aria-label="Régler {t.title}">⚙️</button>
          </div>
          {#if repeatOf(t) === 'jours'}
            {#each splitsOnKids(t) ? [false, true] : [false] as kids}
              <div class="days" style="--c: {kids ? '#ec4899' : c}">
                <i title={splitsOnKids(t) ? (kids ? 'Semaines avec les enfants' : 'Semaines sans les enfants') : ''}>{splitsOnKids(t) ? (kids ? '👨‍👧' : '🧘') : ''}</i>
                {#each LETTERS as l, i}
                  {@const on = (kids ? repeatKidDays(t) : repeatDays(t)).includes(i + 1)}
                  <button class:on onclick={() => flipDay(t, i + 1, kids)} aria-pressed={on} aria-label={NAMES[i]} title={NAMES[i]}>{l}</button>
                {/each}
              </div>
            {/each}
          {:else}
            <span class="rep">{cap(repeatLabel(t))}</span>
          {/if}
          {#if editing === t.id}<Task {t} bare drag={false} onclose={() => (editing = null)} />{/if}
        </div>
      {:else}
        <p class="vide">Aucune tâche ne revient.</p>
      {/each}
    {:else if tab === 'b'}
      <!-- Le backlog : nulle part. Un clic la place dans To do, le soleil directement dans Today ; sa
           fiche la rend éphémère. -->
      {#each shelf as t (t.id)}
        <div class="one">
          <div class="row">
            <button class="name" onclick={() => flip(t)} title="Tout régler">
              <span class="dot" style="--c: {typeColor(typeOf(t))}">{typeIcon(typeOf(t))}</span><b>{t.title}</b>
            </button>
            {#if runs(t)}<span class="when" class:late={pressing(t)}>{deadlineOf(t).split('-').reverse().slice(0, 2).join('/')}</span>{/if}
            <button class="sun" onclick={() => toggleToday(t)} title="Mettre dans Today" aria-label="Mettre {t.title} dans Today">☀️</button>
            <button class="out" onclick={() => shelve(t, false)} title="Mettre dans To do" aria-label="Mettre {t.title} dans To do">
              <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8h16v11a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1zM3 4h18v4H3zM12 18v-7M9 14l3-3 3 3" /></svg>
            </button>
            <button class="tune" onclick={() => flip(t)} title="Tout régler" aria-label="Régler {t.title}">⚙️</button>
          </div>
          {#if editing === t.id}<Task {t} bare drag={false} onclose={() => (editing = null)} />{/if}
        </div>
      {:else}
        <p class="vide">Rien au backlog.</p>
      {/each}
    {:else}
      {#each groups as [name, list] (name)}
        <h4>{name}</h4>
        {#each list as t (t.id)}
          {@const today = !stays(t)}
          {@const forced = t.call || pressing(t)}
          <div class="one">
            <div class="row">
              <button class="name" onclick={() => flip(t)} title="Tout régler">
                <span class="dot" style="--c: {typeColor(typeOf(t))}">{typeIcon(typeOf(t))}</span><b>{t.title}</b>
              </button>
              <input type="date" class:none={!runs(t)} class:red={pressing(t)} value={deadlineOf(t)} title="Date limite" aria-label="Date limite de {t.title}"
                onchange={(e) => setDeadline(t, e.currentTarget.value)} />
              <!-- Dans Today d'office quand c'est un appel ou le dernier jour : rien à basculer. -->
              <button class="sun" class:on={today} disabled={forced} onclick={() => toggleToday(t)}
                title={today ? 'Dans Today' : 'Mettre dans Today'} aria-label={today ? 'Dans Today' : 'Mettre dans Today'}>☀️</button>
              <button class="in" onclick={() => shelve(t, true)} title="Mettre au backlog" aria-label="Mettre {t.title} au backlog">
                <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8h16v11a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1zM3 4h18v4H3zM12 11v7M9 15l3 3 3-3" /></svg>
              </button>
              <button class="tune" onclick={() => flip(t)} title="Tout régler" aria-label="Régler {t.title}">⚙️</button>
            </div>
            {#if editing === t.id}<Task {t} bare drag={false} onclose={() => (editing = null)} />{/if}
          </div>
        {/each}
      {:else}
        <p class="vide">Rien en attente.</p>
      {/each}
    {/if}
    <button class="plus" onclick={() => (adding = true)} title={tip} aria-label={tip}>
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14" /></svg>
    </button>
  </div>
</div>
{#if adding}<Saisie into={tab} close={() => (adding = false)} edit={(t) => (editing = t.id)} />{/if}

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 8; }
  .panel {
    position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 9;
    width: min(660px, 94vw); max-height: 86vh; background: var(--card); border: 1px solid var(--line);
    border-radius: 18px; padding: 16px 16px 12px; display: flex; flex-direction: column;
  }
  .head { display: flex; align-items: center; justify-content: space-between; padding: 0 4px 8px; }
  h3 { margin: 0; font-size: 17px; }
  h4 { margin: 14px 4px 2px; font-size: 13px; font-weight: 900; color: var(--sub); }
  .x { font-size: 16px; color: var(--sub); padding: 4px 8px; }
  .seg { display: flex; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 8px; border-radius: 8px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .list { overflow: auto; padding: 4px 2px; }
  .one { border: 1px solid var(--line); border-radius: 14px; padding: 8px 10px 8px 12px; margin-top: 8px; }
  .row { display: flex; align-items: center; gap: 8px; }
  .name { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; text-align: left; padding: 4px 0; }
  .name b { font-weight: 700; overflow: hidden; text-overflow: ellipsis; }
  .dot { width: 28px; height: 28px; border-radius: 50%; display: grid; place-items: center; flex: none; font-size: 14px;
         border: 1.5px solid var(--c); background: color-mix(in srgb, var(--c) 14%, transparent); }
  .when { font-size: 13px; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .tune, .sun { font-size: 15px; padding: 5px 6px; border-radius: 8px; }
  .tune:hover, .sun:hover:not(:disabled) { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  .sun { filter: grayscale(1); opacity: .45; }
  .sun.on { filter: none; opacity: 1; }
  .sun:disabled { cursor: default; }
  .in, .out { display: grid; place-items: center; padding: 5px 6px; border-radius: 8px; color: var(--sub); }
  .out { color: var(--accent); }
  .in:hover, .out:hover { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  .in svg, .out svg { width: 19px; height: 19px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
  .when.late { color: var(--p0); }
  .days { display: flex; gap: 6px; align-items: center; padding: 5px 0 3px; }
  .days i { width: 32px; font-style: normal; font-size: 16px; }
  .days button { flex: 1; height: 34px; border-radius: 10px; border: 1.5px solid var(--line); font-weight: 900; font-size: 13.5px; color: var(--sub); }
  .days button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .rep { display: block; padding: 0 0 4px 38px; font-size: 13px; color: var(--sub); }
  input[type='date'] { width: 136px; font-size: 13px; font-weight: 700; padding: 4px 6px; }
  input.none { color: var(--sub); font-weight: 500; }
  input.red { color: var(--p0); border-color: var(--p0); }
  .plus { display: grid; place-items: center; width: 40px; height: 40px; margin: 12px auto 6px; border-radius: 50%;
          border: 2px solid var(--accent); color: var(--accent); }
  .plus:hover { background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .plus svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2.4; stroke-linecap: round; }
  .vide { color: var(--sub); margin: 12px 6px; }
</style>
