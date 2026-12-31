<script>
  // Levé plus tard : « je commence à 11 h », et le reste de la journée suit. On voit ce que ça donne avant de
  // décider. Même fiche que DecalerSheet (lib/huit.dart).
  import { onMount, untrack } from 'svelte';
  import Icone from './Icone.svelte';
  import Heures from './Heures.svelte';
  import Huit from './Huit.svelte';
  import { app, ymd, hm } from './store.svelte.js';
  import { decaler, avecHeures, premiereDe, finDuTravail, heureDite } from './heures.js';
  import { journee, decalerA } from './journee.js';
  let { jour, close, said = () => {} } = $props();
  const d = untrack(() => jour);
  const avant = untrack(() => journee(d)), premiere = premiereDe(avant);
  let heure = $state(untrack(() => {
    const n = new Date(app.now), suite = Math.ceil((n.getHours() * 60 + n.getMinutes()) / 30) * 30;
    return ymd(n) === ymd(d) && suite > premiere.debut ? Math.min(suite, 23 * 60 + 30) : premiere.debut;
  }));
  const apres = $derived(avecHeures(avant, decaler(avant, heure)));
  const change = $derived(heure !== premiere.debut);
  let dialog;
  onMount(() => dialog.showModal());
  function valider(e) {
    e.preventDefault();
    close();
    const undo = decalerA(d, heure), fin = finDuTravail(journee(d));
    said(`Début à ${hm(heure)}${fin == null ? '' : ` · fin à ${heureDite(fin)}`}`, undo);
  }
</script>

<dialog bind:this={dialog} aria-label="Décaler la journée" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <form onsubmit={valider}>
    <header><span class="ic"><Icone k="update" /></span><h2>Je commence à {hm(heure)}</h2>
      <button type="button" class="x" aria-label="Fermer" onclick={close}>✕</button></header>
    <p>Prévu à {hm(premiere.debut)} : {premiere.nom.split(' · ')[0]}. Le reste suit.</p>
    <Heures bind:value={heure} />
    <div class="apres"><Huit lignes={apres} jour={d} detail={false} /></div>
    <button class="btn primary ok" disabled={!change}>{change ? 'Décaler la journée' : 'Choisis une autre heure'}</button>
  </form>
</dialog>

<style>
  dialog { width: min(94vw, 460px); max-height: 90dvh; margin: auto; padding: 0; border: none; border-radius: 20px; background: var(--card); color: var(--ink); }
  dialog::backdrop { background: #0007; }
  form { display: flex; flex-direction: column; padding: 14px 18px 18px; }
  header { display: flex; align-items: center; gap: 10px; }
  .ic { font-size: 23px; line-height: 1; color: var(--accent); }
  h2 { flex: 1; margin: 0; font-size: 20px; font-weight: 900; }
  .x { padding: 6px 8px; color: var(--sub); }
  p { margin: 2px 0 12px; font-size: 13.5px; color: var(--sub); }
  .apres { margin-top: 6px; border: 1px solid var(--line); border-radius: 14px; overflow: hidden; }
  .apres :global(.huit) { border-top: none; }
  .ok { margin-top: 14px; padding: 11px; font-size: 15px; font-weight: 800; }
  .ok:disabled { opacity: .5; cursor: default; }
</style>
