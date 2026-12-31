<script>
  // La journée d'un trait, sous son compte : ce qui est fait, ce qui reste à faire, le repos en gris, et en
  // pointillés les heures qui manquent aux huit heures, là où il y a encore de la place. Un clic dit ce qui
  // compte. Même barre que BarreJour (lib/huit.dart).
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Heure from './Heure.svelte';
  import { app, ymd } from './store.svelte.js';
  import { compteDe, travailDe, trous, placee, finDe, dur, heureDite, JOURNEE_PLEINE } from './heures.js';
  let { lignes, jour, detail = true, action = null, said = () => {}, ouvrir = null } = $props(); // ouvrir : la fiche d'un bloc, d'un événement

  const c = $derived(compteDe(lignes));
  const now = $derived(new Date(app.now));
  const m = $derived(now.getHours() * 60 + now.getMinutes());
  const auj = $derived(ymd(now) === ymd(jour));
  const la = $derived(lignes.filter((x) => placee(x) && x.duree > 0));
  const debut = $derived(Math.floor(Math.min(480, ...la.map((x) => x.debut)) / 60) * 60);
  const manques = $derived(trous(la, c.manque, auj ? Math.max(m, debut) : debut));
  const fin = $derived(Math.min(1440, Math.ceil(Math.max(1080, ...la.map(finDe), ...manques.map(([, b]) => b)) / 60) * 60));
  const bouts = $derived([
    ...la.filter((x) => !x.travail && !x.libre).map((x) => ['repos', x.debut, finDe(x)]),
    ...manques.map(([a, b]) => ['manque', a, b]),
    ...travailDe(lignes).map(([a, b, fait]) => [fait ? 'fait' : 'faire', a, b]),
  ]);
  const x = (n) => ((Math.min(n, fin) - debut) / (fin - debut)) * 100;
  let open = $state(false);
  let regle = $state(null); // la ligne dont on règle l'heure
  function touche(l) {
    if (['tache', 'date', 'rappel'].includes(l.sorte)) regle = l;
    else if (ouvrir) { open = false; ouvrir(l); }
  }
</script>

{#snippet barre()}
  <span class="mot"><span class="ic" style="color: {c.couleur}"><Icone k={c.plein ? 'check_circle' : 'warning'} /></span>
    <span class="dit"><b>{c.dit}</b>{#if c.suite}<small>{c.suite}</small>{/if}</span></span>
  <span class="trait" style="--m: {c.couleur}" aria-hidden="true">
    {#each bouts as [k, a, b]}<i class={k} style="left: {x(a)}%; width: {x(b) - x(a)}%"></i>{/each}
    {#if auj && m >= debut && m <= fin}<i class="la" style="left: {x(m)}%"></i>{/if}
  </span>
  <span class="bornes" aria-hidden="true"><small>{heureDite(debut)}</small><small>{heureDite(fin)}</small></span>
{/snippet}

<div class="huit">
  {#if detail}
    <button class="tout" onclick={() => (open = true)} title="Ce qui compte dans les {dur(JOURNEE_PLEINE)} de travail">{@render barre()}</button>
  {:else}<div class="tout">{@render barre()}</div>{/if}
  {#if action}<div class="action">{@render action()}</div>{/if}
</div>

{#if open}
  <div class="veil" onclick={() => (open = false)} role="presentation"></div>
  <div class="panel" role="dialog" aria-label="Le travail de la journée">
    <header><span class="ic" style="color: {c.couleur}"><Icone k={c.plein ? 'check_circle' : 'warning'} /></span>
      <h3>{c.travail ? dur(c.travail) : '0 h'} / {dur(JOURNEE_PLEINE)}</h3>
      <button class="x" onclick={() => (open = false)} aria-label="Fermer">✕</button></header>
    <div class="list">
      {#each lignes.filter((l) => !['repere', 'rappel'].includes(l.sorte) && l.debut !== -1) as l (l.cle)}
        <button class="l" onclick={() => touche(l)}>
          <Pastille k={l.sujet} /><b>{l.nom}</b>
          {#if l.debut == null}<span class="aplacer">À placer</span>{:else}<span class:compte={l.travail}>{dur(l.duree)}</span>{/if}
          <span class="qui" style:color={l.travail ? (l.faite ? '#22c55e' : 'var(--accent)') : null} title={l.travail ? 'Compte' : 'Ne compte pas'}><Icone k={l.travail ? 'work' : 'self_improvement'} /></span>
        </button>
      {/each}
    </div>
  </div>
{/if}
{#if regle}<Heure x={regle} {jour} close={() => (regle = null)} {said} />{/if}
<svelte:window onkeydown={(e) => e.key === 'Escape' && !regle && (open = false)} />

<style>
  .huit { position: relative; border-top: 1px solid var(--line); }
  .tout { display: block; width: 100%; padding: 9px 14px 7px; text-align: left; border: none; background: none; font: inherit; color: inherit; }
  button.tout { cursor: pointer; }
  button.tout:hover { background: color-mix(in srgb, var(--sub) 6%, transparent); }
  .action { position: absolute; top: 9px; right: 12px; }
  .huit:has(.action) .mot { padding-right: 116px; }
  .mot { display: flex; align-items: center; gap: 10px; min-height: 36px; }
  .ic { font-size: 21px; line-height: 1; }
  .dit { min-width: 0; display: flex; flex-direction: column; }
  .dit b { font-size: 15px; line-height: 1.25; font-weight: 900; }
  .dit small { font-size: 12.5px; line-height: 1.3; font-weight: 600; color: var(--sub); }
  .trait { position: relative; display: block; height: 12px; margin: 8px 0 3px; }
  .trait::before { content: ''; position: absolute; left: 0; right: 0; top: 4.5px; height: 3px; border-radius: 2px; background: var(--line); }
  .trait i { position: absolute; top: 0; bottom: 0; border-radius: 4px; border: 1px solid var(--card); background-clip: padding-box; }
  .trait .repos { background-color: color-mix(in srgb, var(--sub) 45%, var(--card)); }
  .trait .faire { background-color: var(--accent); }
  .trait .fait { background-color: #22c55e; }
  .trait .manque { border: 1.6px dashed var(--m); background: color-mix(in srgb, var(--m) 16%, var(--card)); }
  .trait .la { top: -3px; bottom: -3px; width: 3px; margin-left: -1.5px; border: none; border-radius: 2px; background: var(--ink); }
  .bornes { display: flex; justify-content: space-between; font-size: 11px; font-weight: 700; color: var(--sub); }
  .bornes small { font-size: 11px; }
  .veil { position: fixed; inset: 0; z-index: 28; background: rgba(0, 0, 0, .35); }
  .panel { position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); z-index: 29; width: min(480px, 94vw); max-height: 84vh;
           display: flex; flex-direction: column; padding: 14px 16px 12px; background: var(--card); border: 1px solid var(--line); border-radius: 18px; }
  header { display: flex; align-items: center; gap: 10px; padding-bottom: 6px; }
  h3 { flex: 1; margin: 0; font-size: 20px; font-weight: 900; }
  .x { padding: 6px 10px; color: var(--sub); }
  .list { overflow: auto; }
  .l { width: 100%; display: flex; align-items: center; gap: 11px; padding: 7px 6px; border-radius: 10px; text-align: left; font-size: 14px; }
  .l:hover { background: var(--soft); }
  .l b { flex: 1; min-width: 0; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .l span { flex: none; font-weight: 800; font-size: 13px; color: var(--sub); }
  .l .compte { color: var(--ink); }
  .l .aplacer { color: #f59e0b; }
  .l .qui { font-size: 17px; }
</style>
