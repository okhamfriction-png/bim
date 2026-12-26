<script>
  import { connected, offWhy, app, saveUi, link, POINT_TYPES, typePoints, setTypePoints } from './store.svelte.js';
  import Reseau from './Reseau.svelte';
  import { syncNotes } from './notes.svelte.js';
  import Google from './Google.svelte';

  let { close, liaison } = $props();
  let repo = $state(app.repo || 'okhamfriction-png/bim-data');
  let token = $state(app.token);

  function theme(v) {
    app.ui.theme = v;
    saveUi();
  }
</script>

<div class="veil" onclick={close} role="presentation"></div>
<div class="panel" role="dialog" aria-label="Réglages">
  <div class="top">
    <h2>Réglages</h2>
    <button class="btn" onclick={close}>Fermer</button>
  </div>

  <h3>Apparence</h3>
  <div class="seg">
    {#each [['system', 'Système'], ['light', 'Clair'], ['dark', 'Sombre'], ['auto', 'Horaire']] as [v, n]}
      <button class:on={app.ui.theme === v} onclick={() => theme(v)}>{n}</button>
    {/each}
  </div>
  {#if app.ui.theme === 'auto'}
    <p class="muted">
      Sombre à partir de
      <input class="hour" type="number" min="0" max="23" value={app.ui.darkFrom}
        onchange={(e) => { app.ui.darkFrom = Math.min(23, Math.max(0, +e.currentTarget.value || 0)); saveUi(); }} /> h,
      clair à partir de
      <input class="hour" type="number" min="0" max="23" value={app.ui.lightFrom}
        onchange={(e) => { app.ui.lightFrom = Math.min(23, Math.max(0, +e.currentTarget.value || 0)); saveUi(); }} /> h.
    </p>
  {/if}

  <h3>Points par type de tâche</h3>
  <p class="muted small">Ce que rapporte chaque chose faite. Pas de cible : les points s'additionnent,
    et le tableau de bord montre où tu en es, semaine après semaine.</p>
  {#each Object.entries(POINT_TYPES) as [k, [name, unit]]}
    <div class="pts">
      <span><b>{name}</b><small>{unit}</small></span>
      <button class="step" onclick={() => setTypePoints(k, typePoints(k) - 1)} disabled={typePoints(k) <= 0} aria-label="Moins pour {name}">−</button>
      <b class="n">{typePoints(k)}</b>
      <button class="step" onclick={() => setTypePoints(k, typePoints(k) + 1)} disabled={typePoints(k) >= 20} aria-label="Plus pour {name}">+</button>
    </div>
  {/each}

  <h3>Agendas Google</h3>
  <Google />

  <h3>Synchronisation</h3>
  <p class="muted">Le même fichier que sur le téléphone, dans ton dépôt GitHub privé.</p>
  {#if app.repo && app.token}
    <button class="btn primary" onclick={() => liaison('send')}>Relier un autre appareil</button>
  {:else}
    <button class="btn primary" onclick={() => liaison('receive')}>Relier avec un code de liaison</button>
    <p class="muted small">Le code se fait sur un appareil déjà relié : Réglages → Relier un autre appareil. Ou bien, à la main :</p>
  {/if}
  <label class="field">Dépôt<input bind:value={repo} autocomplete="off" placeholder="compte/bim-data" /></label>
  <label class="field">Jeton d'accès GitHub<input type="password" bind:value={token} autocomplete="off" /></label>
  <!-- Relié : le signe vert suffit. Sinon, la croix, et ce qui ne va pas. -->
  <p class="state" class:err={!connected()}><Reseau />{#if !connected()}<span>{offWhy()}</span>{/if}</p>
  <button class="btn primary" disabled={app.sync === 'sync'} onclick={() => link(repo, token).then(syncNotes)}>
    Relier et synchroniser
  </button>
</div>

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 10; }
  .panel {
    position: fixed; top: 0; right: 0; bottom: 0; width: min(420px, 100vw); z-index: 11;
    background: var(--card); border-left: 1px solid var(--line); padding: 20px; overflow: auto;
    display: flex; flex-direction: column; gap: 8px;
  }
  .top { display: flex; justify-content: space-between; align-items: center; }
  h2 { margin: 0; font-size: 20px; }
  h3 { margin: 18px 0 2px; font-size: 12px; letter-spacing: .5px; text-transform: uppercase; color: var(--sub); }
  .seg { display: flex; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 7px; border-radius: 8px; font-weight: 700; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .field { display: flex; flex-direction: column; gap: 4px; font-size: 12px; font-weight: 700; color: var(--sub); }
  .state { display: flex; align-items: flex-start; gap: 9px; margin: 6px 0 10px; font-weight: 600; color: var(--sub); }
  .state.err { color: var(--p0); }
  .primary { padding: 11px; }
  p { margin: 0; }
  .small { font-size: 12.5px; }
  input.hour { width: 58px; padding: 2px 6px; }
  .pts { display: flex; align-items: center; gap: 8px; padding: 3px 0; }
  .pts span { flex: 1; display: flex; flex-direction: column; line-height: 1.25; }
  .pts span b { font-weight: 700; }
  .pts small { color: var(--sub); font-size: 12.5px; }
  .pts .n { width: 26px; text-align: center; font-size: 16px; font-weight: 800; }
  .step { width: 30px; height: 30px; border-radius: 50%; border: 1px solid var(--line); font-size: 18px;
          font-weight: 800; line-height: 1; color: var(--ink); background: var(--card); }
  .step:disabled { opacity: .35; }
</style>
