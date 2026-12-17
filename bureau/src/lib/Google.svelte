<script>
  // Dans les réglages : les agendas Google suivis, et de quoi en ajouter un. Comme GoogleSection
  // sur le téléphone (lib/google.dart).
  import { agendas, addAgenda, removeAgenda, renameAgenda, stateOf, failed, colorOf } from './google.svelte.js';
  import { focusNow } from './focus.js';

  let adding = $state(false);
  let text = $state('');
  let wrong = $state('');
  let leaving = $state(''); // l'agenda qu'on s'apprête à retirer
  function add(e) {
    e.preventDefault();
    wrong = addAgenda(text);
    if (!wrong) {
      text = '';
      adding = false;
    }
  }
</script>

<p class="muted">Tes réunions et tes entretiens apparaissent tout seuls dans ton agenda. Ce que tu ajoutes,
  modifies ou supprimes ici part aussi dans Google.</p>
{#each agendas() as a (a.id)}
  <div class="one">
    <i style="background: {colorOf(a.id)}"></i>
    <span>
      <input value={a.nom} aria-label="Nom de cet agenda" title="Clique pour renommer"
        onchange={(e) => { renameAgenda(a, e.currentTarget.value); e.currentTarget.value = a.nom; }} />
      <small class:err={failed(a)}>{stateOf(a)}</small>
    </span>
    <!-- Son adresse s'en va avec lui : on demande avant, il faudrait retourner la chercher. -->
    {#if leaving === a.id}
      <button class="btn" onclick={() => (leaving = '')}>Garder</button>
      <button class="btn no" onclick={() => removeAgenda(a)}>Retirer</button>
    {:else}
      <button class="x" onclick={() => (leaving = a.id)} title="Retirer cet agenda" aria-label="Retirer cet agenda">×</button>
    {/if}
  </div>
{/each}
{#if adding}
  <form onsubmit={add}>
    <ol>
      <li>Ouvre <a href="https://calendar.google.com/calendar/r/settings" target="_blank" rel="noreferrer">les paramètres
        de Google Agenda</a> avec le compte voulu.</li>
      <li>À gauche, clique sur le nom de l'agenda.</li>
      <li>Tout en bas, copie « Adresse secrète au format iCal » et colle-la ici.</li>
    </ol>
    <input class="url" class:bad={wrong} use:focusNow bind:value={text} oninput={() => (wrong = '')} autocomplete="off"
      placeholder="Adresse secrète au format iCal" aria-label="Adresse secrète au format iCal" />
    {#if wrong}<small class="err">{wrong}</small>{/if}
    <small>Un autre compte ? Recommence avec lui : tu peux en ajouter autant que tu veux. Cette adresse ouvre ton
      agenda, elle reste dans tes données privées.</small>
    <div class="acts">
      <button type="button" class="btn" onclick={() => { adding = false; wrong = ''; text = ''; }}>Annuler</button>
      <button class="btn primary" disabled={!text.trim()}>Ajouter</button>
    </div>
  </form>
{:else}
  <button class="btn" onclick={() => (adding = true)}>+ Ajouter un agenda Google</button>
{/if}

<style>
  p { margin: 0; }
  .one { display: flex; align-items: center; gap: 10px; }
  .one i { width: 13px; height: 13px; border-radius: 4px; flex: none; }
  .one span { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .one input { border: 1px solid transparent; background: none; font: inherit; font-weight: 700; color: var(--ink); padding: 2px 4px; margin-left: -5px; border-radius: 6px; }
  .one input:hover, .one input:focus { border-color: var(--line); }
  small { font-size: 12.5px; color: var(--sub); line-height: 1.4; }
  .err { color: var(--p0); }
  .x { border: none; background: none; color: var(--sub); font-size: 20px; line-height: 1; padding: 4px 8px; cursor: pointer; }
  form { display: flex; flex-direction: column; gap: 8px; border: 1px solid var(--line); border-radius: 12px; padding: 12px; }
  ol { margin: 0; padding-left: 20px; font-size: 13.5px; line-height: 1.45; }
  a { color: inherit; font-weight: 700; }
  .url.bad { border-color: var(--p0); }
  .acts { display: flex; justify-content: flex-end; gap: 8px; }
  .no { color: var(--p0); }
  .btn:disabled { opacity: .45; cursor: default; }
</style>
