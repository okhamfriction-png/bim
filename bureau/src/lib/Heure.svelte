<script>
  // À quelle heure, combien de temps, et si ça compte dans les huit heures. `pose` : la tâche n'est pas encore dans
  // ce jour, elle y entre à l'heure choisie. Dit ce qui a changé, avec de quoi revenir en arrière. Même fiche que
  // HeureSheet (lib/huit.dart).
  import { onMount, untrack } from 'svelte';
  import Pastille from './Pastille.svelte';
  import Heures from './Heures.svelte';
  import { app, ymd, hm, repeats } from './store.svelte.js';
  import { heureLibre, heuresPrises, placee, dur, JOURNEE_PLEINE } from './heures.js';
  import { journee, poserHeure, poserLe, placer, reglerDuree, reglerDate } from './journee.js';
  let { x, jour, pose = false, close, said = () => {}, fait = null } = $props(); // fait : après l'avoir posée, à la place du message
  // Tout est lu à l'ouverture : la ligne bouge avec ce qu'on choisit.
  const l = untrack(() => x), d = untrack(() => jour);
  const la = untrack(() => journee(d));
  let heure = $state(placee(l) ? l.debut : heureLibre(la, d, new Date(app.now)));
  let duree = $state(l.duree);
  let travail = $state(l.travail);
  const revient = !!l.tache && repeats(l.tache);
  // Sans heure à elle, ce qu'il choisit devient son habitude.
  let toujours = $state(revient && l.debut == null);
  const auj = ymd(d) === ymd(new Date(app.now));
  const long = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const short = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });
  const cap = (s) => s[0].toUpperCase() + s.slice(1);
  const durees = [...new Set([30, 60, 90, 120, 180, l.duree])].filter((n) => n > 0).sort((a, b) => a - b);
  let dialog;
  onMount(() => dialog.showModal());
  function valider(e) {
    e.preventDefault();
    const change = l.sorte !== 'rappel' && (duree !== l.duree || travail !== l.travail);
    if (change && l.tache) reglerDuree(l.tache, duree, travail, d);
    if (change && l.sorte === 'date') reglerDate(l.fiche, duree, travail);
    close();
    if (pose) {
      const undo = poserLe(l.tache, d, heure);
      return fait ? fait(undo) : said(`${auj ? hm(heure) : `${cap(short.format(d))}, ${hm(heure)}`} : ${l.nom}`, undo);
    }
    if (heure === l.debut && !toujours) return;
    const undo = l.tache ? poserHeure(l.tache, d, heure, toujours) : placer(l, d, heure);
    if (undo) said(`${hm(heure)}${toujours ? ', chaque fois' : ''} : ${l.nom}`, undo);
  }
</script>

<dialog bind:this={dialog} aria-label="Choisir l'heure" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <form onsubmit={valider}>
    <header><Pastille k={l.sujet} size={34} />
      <div><h2>{l.nom}</h2><small>{auj ? "Aujourd'hui" : cap(long.format(d))}</small></div>
      <button type="button" class="x" aria-label="Fermer" onclick={close}>✕</button></header>
    <h3>À quelle heure</h3>
    <Heures bind:value={heure} prises={heuresPrises(la, l.cle)} />
    {#if l.sorte !== 'rappel'}
      <h3>Combien de temps</h3>
      <div class="durees">{#each durees as n}<button type="button" class:on={duree === n} aria-pressed={duree === n} onclick={() => (duree = n)}>{dur(n)}</button>{/each}</div>
      <label><span>Compte dans les {dur(JOURNEE_PLEINE)} de travail</span><input type="checkbox" role="switch" bind:checked={travail} /></label>
    {/if}
    {#if revient}
      <div class="seg">
        <button type="button" class:on={!toujours} onclick={() => (toujours = false)}>{auj ? "Aujourd'hui" : cap(short.format(d))}</button>
        <button type="button" class:on={toujours} onclick={() => (toujours = true)}>Chaque fois</button>
      </div>
    {/if}
    <button class="btn primary ok">Mettre à {hm(heure)}</button>
  </form>
</dialog>

<style>
  dialog { width: min(94vw, 460px); max-height: 90dvh; margin: auto; padding: 0; border: none; border-radius: 20px; background: var(--card); color: var(--ink); }
  dialog::backdrop { background: #0007; }
  form { display: flex; flex-direction: column; padding: 14px 18px 18px; }
  header { display: flex; align-items: center; gap: 11px; }
  header div { flex: 1; min-width: 0; }
  h2 { margin: 0; font-size: 18px; line-height: 1.2; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  small { font-size: 13.5px; color: var(--sub); }
  h3 { margin: 16px 0 8px; font-size: 13px; font-weight: 900; color: var(--sub); }
  .x { padding: 6px 8px; color: var(--sub); border-radius: 10px; }
  .durees { display: flex; flex-wrap: wrap; gap: 8px; }
  .durees button { padding: 6px 13px; border: 1.5px solid var(--line); border-radius: 12px; font-size: 14px; font-weight: 700; color: var(--sub); }
  .durees button.on { border-color: var(--accent); color: var(--ink); background: color-mix(in srgb, var(--accent) 18%, transparent); }
  label { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin: 14px 0 4px; font-weight: 700; cursor: pointer; }
  label input { width: 20px; height: 20px; margin: 0; padding: 0; accent-color: var(--accent); cursor: pointer; }
  .seg { display: flex; margin-top: 10px; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 7px; border-radius: 8px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .ok { margin-top: 16px; padding: 11px; font-size: 15px; font-weight: 800; }
</style>
