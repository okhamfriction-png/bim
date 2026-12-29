<script>
  // Des barres côte à côte, leurs morceaux empilés. `focus` : celle qu'on regarde reste vive, les
  // autres s'effacent un peu. Les mêmes qu'au téléphone (Columns, lib/kpi.dart).
  // cols : { label, name, parts: [[nombre, couleur]], on, other } — `other` : celle d'en face, en gris
  let { cols, focus = false, pick, hover = null } = $props();
  const total = (c) => c.parts.reduce((a, [n]) => a + n, 0);
  const hi = $derived(Math.max(1, ...cols.map((c) => Math.max(total(c), c.other ?? 0))));
  const two = $derived(cols.some((c) => c.other != null));
  // Peu de barres : chacune dit son total. Beaucoup : la plus haute seulement, et celle touchée.
  const says = (c) => total(c) > 0 && (cols.length <= 10 || c.on || (!focus && total(c) === hi));
</script>

<div class="cols" role="group">
  {#each cols as c, i}
    <button type="button" class:dim={focus && !c.on} class:on={c.on} aria-pressed={c.on} aria-label="{c.name} : {total(c)}{two ? ` contre ${c.other}` : ''} points"
 title="{c.name} : {two ? `${total(c)} contre ${c.other}` : `${total(c)} pt${total(c) > 1 ? 's' : ''}`}" onclick={() => pick(i)}
      onmouseenter={() => hover?.(i)} onmouseleave={() => hover?.(null)} onfocus={() => hover?.(i)} onblur={() => hover?.(null)}>
      <span class="plots" class:two>
        <span class="plot">
          <b>{says(c) ? total(c) : ''}</b>
          <span class="bar" style="height: {(100 * total(c)) / hi}%">
            {#each c.parts.filter(([n]) => n > 0).toReversed() as [n, color]}<i style="flex: {n}; background: {color}"></i>{/each}
          </span>
        </span>
        {#if two}
          <span class="plot">
            <b class="gris">{cols.length <= 10 && c.other ? c.other : ''}</b>
            <span class="bar" style="height: {(100 * c.other) / hi}%">{#if c.other}<i style="flex: 1; background: var(--face)"></i>{/if}</span>
          </span>
        {/if}
      </span>
      <small>{c.label}</small>
    </button>
  {/each}
</div>

<style>
  .cols { display: flex; height: 172px; }
  button { flex: 1; min-width: 0; display: flex; flex-direction: column; padding: 0; align-items: stretch; border-radius: 8px; }
  button:hover { background: var(--soft); }
  .cols { --face: color-mix(in srgb, var(--sub) 55%, var(--card)); }
  .plots { flex: 1; min-height: 0; display: flex; justify-content: center; border-bottom: 1px solid var(--line); }
  .two { gap: 2px; }
  .two .plot { flex: 0 1 18px; min-width: 0; }
  .two .plot b { font-size: 11.5px; }
  .two .bar { width: 100%; }
  .plot b.gris { color: var(--sub); }
  .plot { flex: 1; min-height: 0; padding-top: 18px; display: flex; flex-direction: column; justify-content: flex-end; align-items: center; position: relative; }
  .plot b { font-size: 12.5px; font-weight: 900; line-height: 18px; height: 18px; flex: none; margin-top: -18px; }
  .bar { width: min(66%, 26px); display: flex; flex-direction: column; gap: 2px; border-radius: 4px 4px 0 0; overflow: hidden;
         transition: height .35s cubic-bezier(.33, 1, .68, 1), opacity .15s; }
  .bar i { min-height: 1px; }
  .dim .bar { opacity: .38; }
  .dim .plot b { color: var(--sub); }
  small { height: 22px; line-height: 22px; font-size: 11.5px; font-weight: 600; color: var(--sub); text-align: center; white-space: nowrap; overflow: visible; }
  .on small { color: var(--ink); font-weight: 900; }
  @media (prefers-reduced-motion: reduce) { .bar { transition: none; } }
</style>
