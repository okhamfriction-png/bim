<script>
  // Un rang atteint : la médaille arrive au milieu de l'écran, après le panier. Plus le rang est haut,
  // plus ça brille. Comme sur le téléphone (RangFete, lib/rangs.dart).
  import Icone from './Icone.svelte';
  import { untrack } from 'svelte';
  import { app, ymd } from './store.svelte.js';
  import { objectifs, dureeSerie } from './series.js';

  let o = $state(null);
  let prev = null, attente, fin;
  const vus = new Set(); // une case décochée puis recochée ne refait pas la fête
  $effect(() => {
    const l = objectifs();
    // Pas de fête pour ce qui arrive par la synchro d'un autre appareil.
    if (prev && untrack(() => app.sync) !== 'sync') {
      for (const x of l) {
        const cle = `${x.id} ${x.index} ${x.debut && ymd(x.debut)}`;
        if (x.index > (prev.get(x.id) ?? 99) && !vus.has(cle)) {
          vus.add(cle);
          clearTimeout(attente);
          attente = setTimeout(() => fire(x), 2150);
          break; // la plus longue d'abord
        }
      }
    }
    prev = new Map(l.map((x) => [x.id, x.index]));
  });
  function fire(x) {
    clearTimeout(fin);
    o = x;
    fin = setTimeout(() => (o = null), 2800);
  }
  const eclats = $derived(o ? Array.from({ length: 14 + 10 * o.index }, (_, i, n = 14 + 10 * o.index) => {
    const a = (2 * Math.PI * (i + Math.random())) / n, d = 90 + (130 + 24 * o.index) * (0.4 + Math.random() * 0.7);
    return { x: Math.cos(a) * d, y: Math.sin(a) * d, s: 5 + Math.random() * 7, c: i % 2 ? '#facc15' : o.rang.a };
  }) : []);
</script>

{#if o}
  {#key o}
    <div class="fete" aria-hidden="true" style="--a: {o.rang.a}; --b: {o.rang.b}; --l: {130 + 26 * o.index}px">
      <div class="scene">
        <div class="rond">
          {#if o.index >= 2}<div class="rayons"></div>{/if}
          {#each eclats as e}<i style="--x: {e.x}px; --y: {e.y}px; --s: {e.s}px; --c: {e.c}"></i>{/each}
          <span><Icone k={o.rang.icon} /></span>
        </div>
        <b>{dureeSerie(o.jours)}</b>
        <strong>Rang {o.rang.nom}</strong>
        <em>{o.nom}</em>
      </div>
    </div>
  {/key}
{/if}
<span class="sr" role="status">{o ? `${o.nom} : ${dureeSerie(o.jours)}, rang ${o.rang.nom}` : ''}</span>

<style>
  .sr { position: fixed; bottom: 0; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
  .fete { position: fixed; inset: 0; z-index: 61; pointer-events: none; display: grid; place-items: center; overflow: hidden;
    background: rgba(0, 0, 0, .62); animation: voile 2.8s ease both; }
  .scene { display: flex; flex-direction: column; align-items: center; text-align: center; color: #fff; text-shadow: 0 2px 8px rgba(0, 0, 0, .6);
    animation: pop .62s cubic-bezier(.34, 1.56, .64, 1) both; }
  .rond { position: relative; width: 136px; height: 136px; border-radius: 50%; margin-bottom: 20px; display: grid; place-items: center;
    background: linear-gradient(135deg, var(--a), var(--b)); }
  .rond span { position: relative; font-size: 82px; line-height: 1; text-shadow: none; }
  .rayons { position: absolute; left: 50%; top: 50%; width: calc(2 * var(--l)); height: calc(2 * var(--l)); margin: calc(-1 * var(--l)); border-radius: 50%; z-index: -1;
    background: repeating-conic-gradient(color-mix(in srgb, var(--a) 75%, transparent) 0 11deg, transparent 11deg 30deg);
    mask: radial-gradient(circle, #000 20%, transparent 70%); animation: tourne 2.8s linear both; }
  .rond i { position: absolute; left: 50%; top: 50%; width: var(--s); height: var(--s); margin: calc(var(--s) / -2); border-radius: 50%; background: var(--c);
    animation: part 1.7s .28s cubic-bezier(.16, 1, .3, 1) both; }
  b { font-size: 46px; font-weight: 900; line-height: 1.1; }
  strong { font-size: 25px; font-weight: 800; color: #facc15; }
  em { margin-top: 8px; font-style: normal; font-size: 18px; font-weight: 700; }
  @keyframes voile { 0% { opacity: 0; } 10%, 86% { opacity: 1; } 100% { opacity: 0; } }
  @keyframes pop { from { transform: scale(.3); } to { transform: scale(1); } }
  @keyframes tourne { to { transform: rotate(65deg); } }
  @keyframes part { from { transform: translate(0, 0); opacity: 0; } 12% { opacity: 1; } to { transform: translate(var(--x), calc(var(--y) + 40px)); opacity: 0; } }
  @media (prefers-reduced-motion: reduce) {
    .scene, .rayons { animation: none; }
    .rond i { display: none; }
  }
</style>
