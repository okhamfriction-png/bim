<script>
  // À quelle heure, combien de temps, et si ça compte dans les huit heures. `pose` : la ligne n'est pas encore dans
  // ce jour, elle y entre à l'heure choisie. `ajout` : une activité de l'agenda, en plus de ses jours à elle. `debut` :
  // l'heure libre où il a cliqué. Dit ce qui a changé, avec de quoi revenir en arrière. Même fiche que
  // HeureSheet (lib/huit.dart).
  import { onMount, untrack } from 'svelte';
  import Pastille from './Pastille.svelte';
  import Heures from './Heures.svelte';
  import Corbeille from './Corbeille.svelte';
  import Echanger from './Echanger.svelte';
  import Icone from './Icone.svelte';
  import { app, ymd, hm, repeats } from './store.svelte.js';
  import { echangeable, heureAilleurs, heureLibre, heureProposee, heuresPrises, placee, dur, poser, ditMise, JOURNEE_PLEINE } from './heures.js';
  import { ajouterBloc, departsLigne, deplacer, journee, mettre, mettreLe, reglerDuree, reglerDate } from './journee.js';
  let { x, jour, pose = false, ajout = false, debut = null, close, said = () => {}, fait = null } = $props(); // fait(mise) : après l'avoir posée, à la place du message
  // Tout est lu à l'ouverture : la ligne bouge avec ce qu'on choisit.
  const l = untrack(() => x), d = untrack(() => jour);
  const la = untrack(() => journee(d));
  const now = untrack(() => new Date(app.now));
  const ailleurs = untrack(() => pose && !l.tache); // une ligne d'agenda qui change de jour
  let heure = $state(untrack(() => debut) ?? (ailleurs ? heureAilleurs(la, l, d, now) : placee(l) ? l.debut : l.tache ? heureProposee(la, journee(now), l.tache, d, now) : heureLibre(la, d, now)));
  let duree = $state(l.duree);
  let travail = $state(l.travail);
  const revient = !!l.tache && repeats(l.tache);
  const departs = untrack(() => (pose ? [] : departsLigne(l, d)));
  const switchable = untrack(() => !pose && echangeable(l, d));
  let echange = $state(false); // une autre tâche prend sa place : le choix remplace cette fiche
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
    const plus = ajout, dire = fait; // lu avant de refermer : il dit de quelle tâche et de quel jour on parle
    const retour = !change || ailleurs ? null : l.tache ? reglerDuree(l.tache, duree, travail, d) : reglerDate(l.fiche, duree, travail);
    close();
    const m = plus ? ajouterBloc(l, d, heure, { duree }) : ailleurs ? deplacer(l, d, heure, { duree, travail }) : pose ? mettreLe(l.tache, d, heure) : mettre(l, d, heure, toujours);
    if (!m) return;
    const undo = () => { m.undo(); retour?.(); };
    if (dire) return dire({ ...m, undo });
    said(ditMise(m, l.nom, { quand: pose && !auj ? `${cap(short.format(d))}, ` : '', toujours: !pose && toujours && m.heure === heure }), undo);
  }
</script>

{#if echange}<Echanger x={l} jour={d} {said} {close} />
{:else}<dialog bind:this={dialog} aria-label="Choisir l'heure" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <form onsubmit={valider}>
    <header><Pastille k={l.sujet} size={34} />
      <div><h2>{l.nom}</h2><small>{auj ? "Aujourd'hui" : cap(long.format(d))}</small></div>
      {#if switchable}<button type="button" class="x swap" title="Échanger avec une autre tâche" aria-label="Échanger avec une autre tâche" onclick={() => (echange = true)}><Icone k="swap_horiz" /></button>{/if}
      {#if departs.length}<Corbeille choix={departs} nom={l.nom} avant={close} {said} />{/if}
      <button type="button" class="x" aria-label="Fermer" onclick={close}>✕</button></header>
    <h3>À quelle heure</h3>
    <Heures bind:value={heure} prises={heuresPrises(la, l.cle)} />
    {#if l.sorte !== 'rappel'}
      <h3>Combien de temps</h3>
      <div class="durees">{#each durees as n}<button type="button" class:on={duree === n} aria-pressed={duree === n} onclick={() => (duree = n)}>{dur(n)}</button>{/each}</div>
      <!-- Un bloc fixe le dit par son nom : rien à retenir pour lui. -->
      {#if l.sorte !== 'bloc'}<label><span>Compte dans les {dur(JOURNEE_PLEINE)} de travail</span><input type="checkbox" role="switch" bind:checked={travail} /></label>{/if}
    {/if}
    {#if revient}
      <div class="seg">
        <button type="button" class:on={!toujours} onclick={() => (toujours = false)}>{auj ? "Aujourd'hui" : cap(short.format(d))}</button>
        <button type="button" class:on={toujours} onclick={() => (toujours = true)}>Chaque fois</button>
      </div>
    {/if}
    <button class="btn primary ok">Mettre à {hm(poser(la, l, heure, duree).heure)}</button>
  </form>
</dialog>{/if}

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
  .swap { font-size: 20px; line-height: 1; color: #0d9488; }
  .durees { display: flex; flex-wrap: wrap; gap: 8px; }
  .durees button { padding: 6px 13px; border: 1.5px solid var(--line); border-radius: 12px; font-size: 14px; font-weight: 700; color: var(--sub); }
  .durees button.on { border-color: var(--accent); color: var(--ink); background: color-mix(in srgb, var(--accent) 18%, transparent); }
  label { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin: 14px 0 4px; font-weight: 700; cursor: pointer; }
  label input { width: 20px; height: 20px; margin: 0; padding: 0; accent-color: var(--accent); cursor: pointer; }
  .seg { display: flex; margin-top: 10px; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 7px; border-radius: 8px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .ok { position: sticky; bottom: 12px; box-shadow: 0 0 0 12px var(--card); margin-top: 16px; padding: 11px; font-size: 15px; font-weight: 800; }
</style>
