<script>
  // Un camembert, troué pour laisser lire son total. `only` : la seule part restée vive.
  // Le même qu'au téléphone (Donut, lib/kpi.dart).
  import { Tween } from 'svelte/motion';
  import { cubicOut } from 'svelte/easing';
  import { doux } from './motion.js';

  // parts : [clé, nom, nombre, couleur]
  let { parts, size, thick, center, under, id, only = '', pick = null } = $props();
  const r = $derived((size - thick) / 2);
  const tour = $derived(2 * Math.PI * r);
  const live = $derived(parts.filter((x) => x[2] > 0));
  const total = $derived(live.reduce((a, x) => a + x[2], 0));
  const arcs = $derived.by(() => {
    let from = 0;
    return live.map(([k, name, n, c]) => {
      const a = { k, name, n, c, from, part: n / total };
      from += a.part;
      return a;
    });
  });
  // Il se dessine en tournant quand on change de période, pas quand on filtre un genre.
  const t = new Tween(0, { easing: cubicOut });
  $effect(() => {
    id;
    t.set(0, { duration: 0 });
    t.set(1, { duration: doux(480) });
  });
  // Le chiffre tient toujours dans le trou : « 100 % » s'écrit plus petit que « 30 ».
  const big = $derived(Math.min(size * 0.27, (size - 2 * thick - 16) / (0.62 * String(center).length)));
  const gap = $derived(live.length > 1 ? 2.5 : 0);
</script>

<div class="donut" style="width: {size}px; height: {size}px">
  <svg viewBox="0 0 {size} {size}" role="img" aria-label={live.map((x) => `${x[1]} ${x[2]}`).join(', ')}>
    {#if !total}<circle cx={size / 2} cy={size / 2} {r} fill="none" stroke="var(--line)" stroke-width={thick} />{/if}
    {#each arcs as a (a.k)}
      <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
      <circle cx={size / 2} cy={size / 2} {r} fill="none" stroke={a.c} stroke-width={thick}
        stroke-dasharray="{Math.max(tour * a.part * t.current - gap, 0.8)} {tour}"
        stroke-dashoffset={-(tour * a.from * t.current + gap / 2)}
        transform="rotate(-90 {size / 2} {size / 2})"
        class:off={only && only !== a.k} class:tap={pick} onclick={() => pick?.(a.k)}>
        <title>{a.name} : {a.n} ({Math.round(100 * a.part)} %)</title>
      </circle>
    {/each}
  </svg>
  <div class="mid" style="padding: {thick + 4}px"><b style="font-size: {big}px">{center}</b><span>{under}</span></div>
</div>

<style>
  .donut { position: relative; flex: none; }
  svg { display: block; width: 100%; height: 100%; }
  circle { transition: opacity .15s; }
  circle.tap { cursor: pointer; }
  circle.tap:hover { opacity: .85; }
  circle.off { opacity: .22; }
  .mid { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center;
         pointer-events: none; text-align: center; }
  b { font-weight: 900; line-height: 1.05; white-space: nowrap; }
  span { font-size: 13.5px; font-weight: 700; color: var(--sub); line-height: 1.2; }
</style>
