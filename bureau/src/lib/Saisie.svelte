<script>
  // La saisie rapide d'une tâche : ce qu'il y a à faire, son type, et où elle va. Ouverte par le petit
  // plus du récap, elle sait déjà ce qu'on ajoute (`into`) : une éphémère ('e') choisit ses jours, une
  // persistante ('p') sa boîte. Comme sur le téléphone (AddTaskSheet, lib/ajout.dart).
  import { app, ymd, addTask } from './store.svelte.js';
  import { TYPE_ORDER, TYPES, typeColor } from './types.js';
  import { focusNow } from './focus.js';

  let { into = '', close, said = () => {}, edit = () => {} } = $props();
  let text = $state('');
  let type = $state('video');
  let box = $state('todo'); // 'today' | 'todo'
  let days = $state([new Date(app.now).getDay() || 7]); // les jours où une éphémère revient
  let need = $state(false); // « Ajouter » pressé alors que rien n'est écrit
  let field = $state(null);

  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const NAMES = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
  // La catégorie d'une tâche posée d'ici, d'après son type.
  const HOMES = { video: 'Contenu', micro: 'Contenu', maxime: 'Contenu', drague: 'Personnel', admin: 'Mission', appel: 'Mission', rappel: 'Personnel' };

  /** Il reste toujours un jour : sans aucun, elle ne reviendrait jamais. */
  function flip(d) {
    const l = days.includes(d) ? days.filter((x) => x !== d) : [...days, d];
    if (l.length) days = l.sort();
  }
  /** Crée la tâche ; `all` : et ouvre aussitôt sa fiche, pour tout régler. */
  function add(all) {
    const s = text.trim();
    if (!s) {
      need = true;
      field?.focus();
      return;
    }
    const title = s[0].toUpperCase() + s.slice(1);
    const back = into === 'e';
    const today = box === 'today' && !back;
    const day = ymd(new Date(app.now));
    const t = addTask(title, {
      domain: HOMES[type] ?? 'Personnel',
      pickedOn: today ? day : null,
      // Un appel du jour passe devant tout ; un appel à passer un jour attend dans To do.
      call: type === 'appel' && today,
      meta: {
        type,
        ...(TYPES[type].unit ? { compte: TYPES[type].unit } : {}),
        ...(back ? { repete: 'jours', depuis: day, jours: [...days] } : {}),
      },
    });
    close();
    if (all) edit(t);
    else said(`${today ? 'Today' : 'To do'} : ${title}`);
  }
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && close()} />
<div class="veil" onclick={close} role="presentation"></div>
<form class="card" onsubmit={(e) => { e.preventDefault(); add(false); }}>
  <h3>✅ {into === 'e' ? 'Nouvelle éphémère' : into === 'p' ? 'Nouvelle persistante' : 'Nouvelle tâche'}</h3>
  <input class="text" class:need bind:this={field} use:focusNow bind:value={text} oninput={() => (need = false)}
    placeholder={need ? "Écris d'abord ta tâche ici" : 'Écris ta tâche ici'} />
  {#if into === 'e'}
    <div class="days" style="--c: {typeColor(type)}">
      {#each LETTERS as l, i}
        <button type="button" class:on={days.includes(i + 1)} onclick={() => flip(i + 1)} aria-pressed={days.includes(i + 1)}
          aria-label={NAMES[i]} title={NAMES[i]}>{l}</button>
      {/each}
    </div>
  {:else}
    <div class="seg">
      <button type="button" class:on={box === 'today'} onclick={() => (box = 'today')}>Today</button>
      <button type="button" class:on={box === 'todo'} onclick={() => (box = 'todo')}>To do</button>
    </div>
  {/if}
  <div class="types">
    {#each TYPE_ORDER as k}
      <button type="button" class="pick" class:on={type === k} style="--c: {typeColor(k)}" onclick={() => (type = k)}>
        <span class="dot">{TYPES[k].icon}</span><small>{TYPES[k].short}</small>
      </button>
    {/each}
  </div>
  <div class="actions">
    <button type="button" class="btn" onclick={() => add(true)} title="L'ajouter et ouvrir sa fiche">⚙️ Tous les réglages</button>
    <span class="grow"></span>
    <button type="button" class="btn" onclick={close}>Annuler</button>
    <button class="btn primary">Ajouter</button>
  </div>
</form>

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 16vh; left: 50%; transform: translateX(-50%); width: min(500px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 12px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  h3 { margin: 0; font-size: 18px; }
  .text { font-size: 16px; }
  .text.need { border-color: #ef4444; box-shadow: 0 0 0 3px color-mix(in srgb, #ef4444 18%, transparent); }
  .text.need::placeholder { color: #ef4444; }
  .seg { display: flex; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 7px; border-radius: 8px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .days { display: flex; gap: 6px; }
  .days button { flex: 1; height: 36px; border-radius: 10px; border: 1.5px solid var(--line); font-weight: 900; font-size: 13.5px; color: var(--sub); }
  .days button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .types { display: flex; gap: 4px; }
  .pick { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 3px; opacity: .45; color: var(--sub); }
  .pick.on { opacity: 1; color: var(--c); }
  .pick small { font-size: 10.5px; font-weight: 800; }
  .dot { width: 32px; height: 32px; border-radius: 50%; border: 2px solid var(--c); display: grid; place-items: center;
         font-size: 14px; background: color-mix(in srgb, var(--c) 10%, transparent); }
  .actions { display: flex; align-items: center; gap: 8px; padding-top: 4px; }
  .grow { flex: 1; }
</style>
