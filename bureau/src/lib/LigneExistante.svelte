<script>
  // Une tâche qui existe déjà, à choisir : son icône, son nom, combien d'idées elle porte, et son heure si elle est déjà
  // dans la journée. Une tâche du To do dit sa priorité. Même ligne que LigneExistante (lib/echanger.dart).
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import { hm, PRIO, prioOf } from './store.svelte.js';
  import { suggestions } from './idees.js';
  import { seRefait } from './themes.js';
  let { y, heure = null, echange = false, onclick } = $props(); // echange : les deux échangent leur heure
  const n = $derived(y.tache ? suggestions(y.tache).length : 0);
  const p = $derived(y.tache && !seRefait(y.tache) ? prioOf(y.tache) : null);
</script>

<button type="button" class="choix" {onclick}>
  {#if y.tache}<Pastille t={y.tache} />{:else}<Pastille k={y.sujet} />{/if}
  <b>{y.nom}</b>
  {#if n}<span class="h" title="{n} idée{n > 1 ? 's' : ''}"><Icone k="lightbulb" c="#e9a217" /> {n}</span>{/if}
  {#if heure != null}<span class="h" title={echange ? 'Les deux échangent leur heure' : null}>{hm(heure)}{#if echange} <Icone k="swap_horiz" />{/if}</span>
  {:else if p != null}<span class="p" class:p0={p === 0} style="--c: var(--p{p})">{PRIO[p]}</span>{/if}
</button>

<style>
  .choix { display: flex; align-items: center; gap: 11px; width: calc(100% + 16px); margin: 0 -8px; padding: 7px 8px; border: none; border-radius: 12px;
           background: none; font: inherit; color: inherit; text-align: left; cursor: pointer; }
  .choix:hover, .choix:focus-visible { background: var(--soft); }
  .choix b { flex: 1; min-width: 0; font-size: 14.5px; line-height: 1.25; font-weight: 600; }
  .h { flex: none; display: flex; align-items: center; gap: 4px; font-size: 13px; font-weight: 900; color: var(--sub); white-space: nowrap; }
  .p { flex: none; font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
</style>
