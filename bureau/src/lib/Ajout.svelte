<script>
  // Ajouter : deux icônes qui flottent en bas à droite de l'ordre du jour, une pour une tâche, une
  // pour un rappel. Chacune ouvre sa saisie. Comme sur le téléphone (lib/ajout.dart).
  import { app, ymd, addTask } from './store.svelte.js';
  import { TYPE_ORDER, TYPES, typeColor } from './types.js';
  import { focusNow } from './focus.js';
  import Rappel from './Rappel.svelte';

  let { said = () => {}, edit = () => {} } = $props();
  let open = $state(''); // '' | 'tache' | 'rappel'
  let text = $state('');
  let type = $state('video');
  let box = $state('todo'); // 'today' | 'todo'
  let need = $state(false); // « Ajouter » pressé alors que rien n'est écrit
  let field = $state(null);

  // La catégorie d'une tâche posée d'ici, d'après son type.
  const HOMES = { video: 'Contenu', micro: 'Contenu', maxime: 'Contenu', drague: 'Personnel', admin: 'Mission', appel: 'Mission', rappel: 'Personnel' };

  function start(kind) {
    open = kind;
    text = '';
    type = 'video';
    box = 'todo';
    need = false;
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
    const today = box === 'today';
    const t = addTask(title, {
      domain: HOMES[type] ?? 'Personnel',
      pickedOn: today ? ymd(new Date(app.now)) : null,
      // Un appel du jour passe devant tout ; un appel à passer un jour attend dans To do.
      call: type === 'appel' && today,
      meta: { type, ...(TYPES[type].unit ? { compte: TYPES[type].unit } : {}) },
    });
    open = '';
    if (all) edit(t);
    else said(`${today ? 'Today' : 'To do'} : ${title}`);
  }
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && (open = '')} />

<div class="fab">
  <button style="--c: {typeColor('rappel')}" onclick={() => start('rappel')} title="Nouveau rappel" aria-label="Nouveau rappel">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 9a6 6 0 1 0-12 0c0 6-2.5 7.5-2.5 7.5h17S18 15 18 9M10.3 20.5a2 2 0 0 0 3.4 0M12 7v5M9.5 9.5h5" /></svg>
  </button>
  <button style="--c: var(--accent)" onclick={() => start('tache')} title="Nouvelle tâche" aria-label="Nouvelle tâche">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.5 10.5A8.7 8.7 0 1 1 15 4M8 11.5l3.2 3.2L20 6M18.5 15v6M15.5 18h6" /></svg>
  </button>
</div>

{#if open === 'rappel'}
  <Rappel close={() => (open = '')} done={said} />
{:else if open === 'tache'}
  <div class="veil" onclick={() => (open = '')} role="presentation"></div>
  <form class="card" onsubmit={(e) => { e.preventDefault(); add(false); }}>
    <h3>✅ Nouvelle tâche</h3>
    <input class="text" class:need bind:this={field} use:focusNow bind:value={text} oninput={() => (need = false)}
      placeholder={need ? "Écris d'abord ta tâche ici" : 'Écris ta tâche ici'} />
    <div class="seg">
      <button type="button" class:on={box === 'today'} onclick={() => (box = 'today')}>Today</button>
      <button type="button" class:on={box === 'todo'} onclick={() => (box = 'todo')}>To do</button>
    </div>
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
      <button type="button" class="btn" onclick={() => (open = '')}>Annuler</button>
      <button class="btn primary">Ajouter</button>
    </div>
  </form>
{/if}

<style>
  .fab { position: fixed; right: 34px; bottom: 26px; z-index: 5; display: flex; flex-direction: column; gap: 10px; }
  .fab button { width: 48px; height: 48px; border-radius: 50%; display: grid; place-items: center; cursor: pointer;
                border: 2px solid var(--c); color: var(--c); background: var(--card);
                box-shadow: 0 6px 20px rgba(0, 0, 0, .28); transition: transform .12s; }
  .fab button:hover { transform: translateY(-2px); }
  .fab svg { width: 24px; height: 24px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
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
  .types { display: flex; gap: 4px; }
  .pick { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 3px; opacity: .45; color: var(--sub); }
  .pick.on { opacity: 1; color: var(--c); }
  .pick small { font-size: 10.5px; font-weight: 800; }
  .dot { width: 32px; height: 32px; border-radius: 50%; border: 2px solid var(--c); display: grid; place-items: center;
         font-size: 14px; background: color-mix(in srgb, var(--c) 10%, transparent); }
  .actions { display: flex; align-items: center; gap: 8px; padding-top: 4px; }
  .grow { flex: 1; }
</style>
