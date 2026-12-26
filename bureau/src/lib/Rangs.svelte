<script>
  // En tête de l'ordre du jour : une médaille par objectif tenu depuis au moins sept jours. Rien avant.
  // Un clic ouvre la fiche des rangs. Comme sur le téléphone (lib/rangs.dart).
  import Icone from './Icone.svelte';
  import { objectifs, dureeSerie } from './series.js';
  import Series from './Series.svelte';
  const l = $derived(objectifs().filter((o) => o.rang));
  let fiche = $state(false);
</script>

{#if l.length}
  <div class="bande">
    {#each l as o (o.id)}
      <button class="medaille" class:attend={o.attend} class:brille={!o.attend && o.index >= 3} style="--a: {o.rang.a}; --b: {o.rang.b}; --i: {o.index}"
        aria-label="{o.nom} : {dureeSerie(o.jours)}, rang {o.rang.nom}" title={o.nom} onclick={() => (fiche = true)}>
        <span class="rang" aria-hidden="true"><Icone k={o.rang.icon} /></span>
        <span class="texte">{#if l.length === 1}<em>{o.nom}</em>{/if}<b>{dureeSerie(o.jours)}</b>
          <small>{o.attend ? 'Hier à cocher' : `${o.rang.nom}${o.jours >= 14 && o.jours > o.rang.jours ? ` · ${o.jours} j` : ''}`}</small></span>
        <span class="but" aria-hidden="true"><Icone k={o.icon} /></span>
      </button>
    {/each}
  </div>
{/if}
{#if fiche}<Series close={() => (fiche = false)} />{/if}

<style>
  .bande { display: flex; flex-wrap: wrap; gap: 10px; flex: none; }
  .medaille { flex: 1 1 165px; min-width: 0; max-width: 100%; display: flex; align-items: center; gap: 11px; padding: 10px 14px; border: 1.5px solid transparent;
    border-radius: 16px; background: linear-gradient(135deg, var(--a), var(--b)) border-box; color: #fff; font: inherit; text-align: left; cursor: pointer; }
  .brille { box-shadow: 0 0 calc(10px + 2px * var(--i)) color-mix(in srgb, var(--a) 45%, transparent); }
  .attend { background: color-mix(in srgb, var(--a) 10%, var(--card)); border-color: var(--a); color: var(--ink); }
  .rang { font-size: 30px; line-height: 1; }
  .attend .rang { color: var(--a); opacity: .7; }
  .texte { display: flex; flex-direction: column; min-width: 0; }
  .texte em { font-style: normal; font-size: 12.5px; font-weight: 700; opacity: .9; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .texte b { font-size: 19px; font-weight: 900; line-height: 1.15; white-space: nowrap; }
  .texte small { font-size: 12.5px; font-weight: 700; opacity: .9; white-space: nowrap; }
  .but { margin-left: auto; font-size: 20px; line-height: 1; }
</style>
