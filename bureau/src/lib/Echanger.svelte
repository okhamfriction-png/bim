<script>
  // Échanger : mettre une autre tâche à la place d'une ligne de la journée, à la même heure, ce jour-là seulement. On
  // choisit parmi ce qui existe déjà : ce qui revient, la musculation, le To do. Celle qui s'en va reviendra la fois
  // d'après, ou retourne dans To do ; si l'autre était déjà dans la journée, les deux échangent leur heure.
  // Même chose que lib/echanger.dart.
  import { onMount, untrack } from 'svelte';
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import { app, ymd, hm, repeats, PRIO, prioOf } from './store.svelte.js';
  import { croisent, ditMise, remplacants } from './heures.js';
  import { echanger, journee } from './journee.js';
  let { x, jour, said = null, close } = $props();
  // La ligne s'en va avec l'échange, parfois avec ce composant : tout est lu en ouvrant.
  const l = untrack(() => x), d = untrack(() => jour), dire = untrack(() => said);
  const la = untrack(() => journee(d));
  const choix = untrack(() => remplacants(la, l, d, app.doc.tasks, app.doc.schedule));
  const groupes = [['', choix.filter((y) => !y.tache || repeats(y.tache))], ['To do', choix.filter((y) => y.tache && !repeats(y.tache))]];
  // Déjà dans la journée : son heure dit où ira l'autre.
  const ici = (y) => croisent(la, l, y, d, new Date(app.now));
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (s) => s[0].toUpperCase() + s.slice(1);
  const quand = ymd(d) === ymd(new Date(app.now)) ? '' : cap(short.format(d));
  let dialog;
  onMount(() => dialog.showModal());
  function prendre(y) {
    const m = echanger(l, y, d);
    close();
    dire?.(ditMise(m, y.nom, { quand: quand && `${quand}, ` }), m.undo);
  }
</script>

<dialog bind:this={dialog} aria-label="Échanger" oncancel={close} onclick={(e) => e.target === dialog && close()}>
  <div class="in">
    <header>
      {#if l.tache}<Pastille t={l.tache} size={34} />{:else}<Pastille k={l.sujet} size={34} />{/if}
      <div><h2>{l.nom}</h2><small>{quand ? `${quand} · ` : ''}Remplacer par</small></div>
      <button type="button" class="x" aria-label="Fermer" onclick={close}>✕</button>
    </header>
    {#each groupes as [nom, liste] (nom)}
      {#if nom && liste.length}<h3>{nom}</h3>{/if}
      {#each liste as y (y.cle)}
        <button type="button" class="choix" onclick={() => prendre(y)}>
          {#if y.tache}<Pastille t={y.tache} />{:else}<Pastille k={y.sujet} />{/if}
          <b>{y.nom}</b>
          {#if ici(y)}<span class="h" title="Les deux échangent leur heure">{hm(y.debut)} <Icone k="swap_horiz" /></span>
          {:else if nom}{@const p = prioOf(y.tache)}<span class="p" class:p0={p === 0} style="--c: var(--p{p})">{PRIO[p]}</span>{/if}
        </button>
      {/each}
    {/each}
    {#if !choix.length}<p>Aucune autre tâche à mettre ici.</p>{/if}
  </div>
</dialog>

<style>
  dialog { width: min(94vw, 440px); max-height: 85dvh; margin: auto; padding: 0; border: none; border-radius: 20px;
           background: var(--card); color: var(--ink); overflow: auto; overscroll-behavior: contain; }
  dialog::backdrop { background: #0007; }
  .in { padding: 0 18px 14px; }
  header { position: sticky; top: 0; z-index: 1; display: flex; align-items: center; gap: 11px; padding: 14px 0 8px; background: var(--card); }
  header div { flex: 1; min-width: 0; }
  h2 { margin: 0; font-size: 18px; line-height: 1.2; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  small { font-size: 13.5px; color: var(--sub); }
  h3 { margin: 12px 0 2px; font-size: 13px; font-weight: 900; color: var(--sub); }
  button { font: inherit; color: inherit; background: none; border: none; cursor: pointer; }
  .x { flex: none; padding: 6px 8px; color: var(--sub); border-radius: 10px; }
  .x:hover { background: var(--soft); }
  .choix { display: flex; align-items: center; gap: 11px; width: calc(100% + 16px); margin: 0 -8px; padding: 7px 8px; border-radius: 12px; text-align: left; }
  .choix:hover, .choix:focus-visible { background: var(--soft); }
  .choix b { flex: 1; min-width: 0; font-size: 14.5px; line-height: 1.25; font-weight: 600; }
  .h { flex: none; display: flex; align-items: center; gap: 4px; font-size: 13px; font-weight: 900; color: var(--sub); white-space: nowrap; }
  .p { flex: none; font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
  p { color: var(--sub); font-size: 14.5px; }
</style>
