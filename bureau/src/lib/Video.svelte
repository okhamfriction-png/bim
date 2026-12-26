<script>
  // Une vidéo de Publier. Ses étapes, son titre et son texte se règlent là-bas : ici on lit où elle en
  // est, et c'est tout. Fermée : son format, son titre, l'étape en cours. Dépliée : une ligne sur
  // l'idée, et les étapes ; un clic sur l'une d'elles ouvre Publier. Même ligne que lib/video.dart.
  import { PRIO, prioOf } from './store.svelte.js';
  import { PUBLIER, videoOf, nextStep } from './video.js';
  import Pastille from './Pastille.svelte';
  import Cartes from './Cartes.svelte';
  import VideoReglages from './VideoReglages.svelte';
  let { t, open, flip, said } = $props();
  let script = $state(false);
  let tuning = $state(false);
  const steps = $derived(t.subs ?? []);
  const next = $derived(nextStep(t));
  const done = $derived(steps.filter((s) => s.done).length);
  const color = $derived(videoOf(t).format === 'youtube' ? '#f03a2e' : '#8b5cf6');
  const text = $derived((t.note ?? '').trim());
</script>

<div class="row" style="--c: {color}">
  <!-- À la place de la case : le chemin parcouru. Il avance tout seul. -->
  <a class="ring" href={PUBLIER} target="_blank" rel="noreferrer" style="--part: {steps.length ? (done / steps.length) * 100 : 0}%"
    title="{done} étape{done > 1 ? 's' : ''} sur {steps.length} · Ouvrir Publier" aria-label="Ouvrir Publier"><i></i></a>
  <button class="line" onclick={flip} aria-expanded={open}>
    <Pastille {t} />
    <span class="names"><b class:full={open}>{t.title}</b>{#if !open && next}<small>{next.title}</small>{/if}</span>
    <span class="p" class:p0={prioOf(t) === 0} style="--c: var(--p{prioOf(t)})">{PRIO[prioOf(t)]}</span>
  </button>
</div>
{#if open}
  <div class="body" style="--c: {color}">
    {#if videoOf(t).sousTexte}<p class="sous">{videoOf(t).sousTexte}</p>{/if}
    <div class="steps">
      <ol>
        {#each steps as s (s.title)}
          <li class:done={s.done} class:next={s === next}>
            <a href={PUBLIER} target="_blank" rel="noreferrer" title="Ça se valide dans Publier">
              <i aria-hidden="true">{s.done ? '●' : s === next ? '◉' : '○'}</i>{s.title}</a>
          </li>
        {/each}
      </ol>
      <button class="more" onclick={() => (tuning = !tuning)} aria-expanded={tuning} title="Priorité, jour" aria-label="Priorité, jour">⋯</button>
    </div>
    <!-- Un short se dit face caméra : son texte est là, replié. Une YouTube n'en a pas. -->
    {#if text}
      <button class="fold" onclick={() => (script = !script)} aria-expanded={script}><i>{script ? '▴' : '▾'}</i>Script</button>
      {#if script}<Cartes x={{ hook: '', description: '', script: [], extras: [['Script', text]], any: true }} {color} flush />{/if}
    {/if}
    {#if tuning}<VideoReglages {t} {said} />{/if}
  </div>
{/if}

<style>
  .row { display: flex; align-items: center; gap: 8px; padding: 4px 12px; border-top: 1px solid var(--line); }
  .ring { width: 28px; height: 28px; display: grid; place-items: center; flex: none; }
  .ring i { width: 19px; height: 19px; border-radius: 50%;
            background: conic-gradient(var(--c) var(--part), color-mix(in srgb, var(--c) 24%, transparent) 0);
            mask: radial-gradient(circle, transparent 5.6px, #000 6.4px); -webkit-mask: radial-gradient(circle, transparent 5.6px, #000 6.4px); }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; background: none; border: none; font: inherit;
          color: inherit; text-align: left; cursor: pointer; padding: 5px 0; }
  .names { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .names b { font-size: 14px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .names b.full { white-space: normal; }
  .names small { font-size: 12.5px; line-height: 1.3; color: var(--sub); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .p { font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; flex: none;
       color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
  .body { padding: 2px 14px 12px 52px; }
  .sous { margin: 0 0 6px; font-size: 13.5px; line-height: 1.4; color: var(--sub); }
  .steps { display: flex; align-items: flex-end; }
  ol { flex: 1; min-width: 0; list-style: none; margin: 0; padding: 0; }
  li a { display: flex; align-items: center; gap: 9px; padding: 5px 6px; margin-left: -6px; border-radius: 10px; font-size: 14.5px;
         font-weight: 500; color: var(--sub); text-decoration: none; }
  li a:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  li i { width: 20px; text-align: center; font-style: normal; font-size: 18px; line-height: 1; opacity: .5; }
  li.done i { color: var(--ok); opacity: 1; }
  li.next a { color: var(--ink); font-weight: 800; }
  li.next i { color: var(--c); opacity: 1; }
  .more, .fold { background: none; border: none; font: inherit; color: var(--sub); cursor: pointer; border-radius: 10px; }
  .more { font-size: 18px; line-height: 1; padding: 6px 10px; }
  .fold { display: flex; align-items: center; gap: 9px; padding: 5px 10px 5px 6px; margin-left: -6px; font-size: 14.5px; font-weight: 600; }
  .fold i { width: 20px; text-align: center; font-style: normal; }
  .more:hover, .fold:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  @media (max-width: 480px) { .body { padding-left: 20px; } }
</style>
