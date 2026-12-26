<script>
  // Les séries, une par ligne : en cours, puis ce qui reste avant le rang suivant. Dans la fiche et les KPI.
  import Icone from './Icone.svelte';
  import { objectifs } from './series.js';
  const l = $derived(objectifs({ records: true }));
  const say = (o) => [
    o.attend && 'Hier à cocher',
    o.jours > 0 && o.prochain && `${o.prochain.nom} dans ${o.prochain.jours - o.jours} j`,
    o.record > o.jours && `Record ${o.record} j`,
    o.record === 0 && 'Pas encore commencée',
  ].filter(Boolean).join(' · ');
</script>

{#each l as o (o.id)}
  <div class="serie">
    <span class="ico" aria-hidden="true"><Icone k={o.icon} c={o.color} /></span>
    <div class="corps">
      <div class="haut"><span>{o.nom}</span><b class:zero={!o.jours}>{o.jours} j</b></div>
      {#if o.jours && o.prochain}<div class="barre"><i style="width: {(100 * o.jours) / o.prochain.jours}%; background: {o.prochain.a}"></i></div>{/if}
      <small>{say(o)}</small>
    </div>
    <span class="medaille" title={o.rang?.nom}>{#if o.rang}<Icone k={o.rang.icon} c={o.rang.a} />{/if}</span>
  </div>
{/each}

<style>
  .serie { display: flex; align-items: center; gap: 12px; padding: 8px 14px; }
  .ico { font-size: 20px; line-height: 1; width: 24px; text-align: center; }
  .corps { flex: 1; min-width: 0; }
  .haut { display: flex; justify-content: space-between; gap: 10px; font-size: 14.5px; font-weight: 700; }
  .haut span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .haut b { font-weight: 900; white-space: nowrap; }
  .zero { color: var(--sub); }
  .barre { height: 6px; margin: 5px 0 3px; border-radius: 99px; background: var(--line); overflow: hidden; }
  .barre i { display: block; height: 100%; border-radius: 99px; }
  small { color: var(--sub); font-size: 12.5px; }
  .medaille { width: 30px; font-size: 25px; line-height: 1; text-align: center; }
</style>
