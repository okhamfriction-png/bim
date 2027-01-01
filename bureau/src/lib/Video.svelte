<script>
  // Une vidéo de Publier. Ses étapes, son titre et son texte se règlent là-bas : ici on lit où elle en
  // est, et c'est tout. Fermée : son format, son titre, l'étape en cours. Dépliée : une ligne sur
  // l'idée, et les étapes ; un clic sur l'une d'elles ouvre Publier. Même ligne que lib/video.dart.
  import { app, ymd, dateOf, PRIO, prioOf } from './store.svelte.js';
  import { PUBLIER, videoOf, nextStep } from './video.js';
  import { taskColor } from './types.js';
  import Pastille from './Pastille.svelte';
  import Nom from './Nom.svelte';
  import Icone from './Icone.svelte';
  import Corbeille from './Corbeille.svelte';
  import VideoReglages from './VideoReglages.svelte';
  let lecteur = $state();
  const titres = new Set(['COLD OPEN','HOOK','LE CHAT DANS LE FOUR','ET','MAIS','DONC','MAIS / DONC','TRANSMISSION','RÉSOLUTION','SIGNATURE','JEU THÉÂTRAL',"TEXTE À L'ÉCRAN",'ACCROCHE','CORPS','CHUTE']);
  const blocs = $derived(text.split(/\n\s*\n/).map(x => {
    const [nom,...reste] = x.split('\n');
    return titres.has(nom.trim()) ? [nom.trim(),reste.join('\n')] : ['',x];
  }));
  let { t, open, flip, said, avant = null, duree = 0, apres = null } = $props(); // dans la journée : son heure et sa durée, puis son calendrier
  let script = $state(false);
  // Posée un jour à venir, elle attend dans To do : son jour se lit sur sa ligne.
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  let tuning = $state(false);
  const steps = $derived(t.subs ?? []);
  const next = $derived(nextStep(t));
  const done = $derived(steps.filter((s) => s.done).length);
  const color = $derived(taskColor(t));
  const text = $derived((t.note ?? '').trim());
</script>

<div class="row" class:avant style="--c: {color}">
  {@render avant?.()}
  <!-- À la place de la case : le chemin parcouru. Il avance tout seul. -->
  <a class="ring" href={PUBLIER} target="_blank" rel="noreferrer" style="--part: {steps.length ? (done / steps.length) * 100 : 0}%"
    title="{done} étape{done > 1 ? 's' : ''} sur {steps.length} · Ouvrir Publier" aria-label="Ouvrir Publier"><i></i></a>
  <button class="line" onclick={flip} aria-expanded={open}>
    <Pastille {t} />
    <span class="names"><Nom {duree} full={open}>{t.title}</Nom>{#if !open && next}<small>{next.title}</small>{/if}</span>
    {#if t.pickedOn > ymd(new Date(app.now))}<span class="when">{cap(short.format(dateOf(t.pickedOn)))}</span>{/if}
    {#if !open && !avant}<span class="p" class:p0={prioOf(t) === 0} style="--c: var(--p{prioOf(t)})">{PRIO[prioOf(t)]}</span>{/if}
  </button>
  {#if open}<Corbeille {t} {said} />{/if}
  {@render apres?.()}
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
      <div class="top">
        <button class="fold" onclick={() => (script = !script)} aria-expanded={script}><i>{script ? '▴' : '▾'}</i>{script ? 'Replier' : 'Script'}</button>
        <button class="copy" title="Copier" aria-label="Copier le script" onclick={async () => {
          try { await navigator.clipboard.writeText(text); said?.('Script copié'); }
          catch { said?.('Copie indisponible sur ce navigateur'); }
        }}><Icone k="copy" /></button>
      </div>
      <button class="fold" onclick={() => { lecteur.showModal(); lecteur.scrollTop=0; }}><i><Icone k="open_in_full" /></i>Mode tournage</button>
      {#snippet trame()}
        {#each blocs as [nom, contenu]}
          <section data-step={nom}>{#if nom}<strong>{nom}</strong>{/if}<p>{contenu}</p></section>
        {/each}
      {/snippet}
      {#if script}{@render trame()}{/if}
      <dialog bind:this={lecteur} aria-label="Mode tournage">
        <header><span>{t.title}</span><button onclick={() => lecteur.close()}>Fermer ×</button></header>
        <main>{@render trame()}</main>
      </dialog>
    {/if}
    {#if tuning}<VideoReglages {t} {said} calendrier={!apres} />{/if}
  </div>
{/if}

<style>
  dialog{position:fixed;inset:0;width:100%;height:100dvh;max-width:none;max-height:none;background:#10131a;color:white;padding:0;border:0;margin:0;overscroll-behavior:contain}
  header{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:18px 5%;position:sticky;top:0;background:#171d29}
  header span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  header button{font:inherit;color:white;background:#323d50;padding:12px;border:0;border-radius:12px;cursor:pointer;white-space:nowrap}
  main{max-width:980px;margin:auto;padding:12px 6% 25vh}
  section{padding:10px 0;overflow-wrap:anywhere}
  section p{white-space:pre-wrap;margin:6px 0;line-height:1.4}
  main section{padding:24px 0;border-bottom:1px solid #ffffff30;color:#95caff}
  main section[data-step=MAIS]{color:#ffac99}
  main section[data-step=DONC],main section[data-step=RÉSOLUTION]{color:#77e4b7}
  main strong{font-size:clamp(16px,2vw,24px);letter-spacing:.06em}
  main p{font-size:clamp(23px,3vw,40px);color:white}

  .row { display: flex; align-items: center; gap: 8px; padding: 4px 12px; border-top: 1px solid var(--line); }
  .ring { width: 28px; height: 28px; display: grid; place-items: center; flex: none; }
  .ring i { width: 19px; height: 19px; border-radius: 50%;
            background: conic-gradient(var(--c) var(--part), color-mix(in srgb, var(--c) 24%, transparent) 0);
            mask: radial-gradient(circle, transparent 5.6px, #000 6.4px); -webkit-mask: radial-gradient(circle, transparent 5.6px, #000 6.4px); }
  .line { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; background: none; border: none; font: inherit;
          color: inherit; text-align: left; cursor: pointer; padding: 5px 0; }
  .row.avant { padding: 2px 8px 2px 4px; }
  .row.avant .line { padding: 2px 0; }
  .names { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .names small { font-size: 12.5px; line-height: 1.3; color: var(--sub); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .p { font-size: 12px; font-weight: 900; padding: 2px 8px; border-radius: 6px; flex: none;
       color: color-mix(in srgb, var(--c) 55%, var(--ink)); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .p.p0 { color: #fff; background: var(--c); }
  .when { font-size: 12.5px; font-weight: 800; color: var(--sub); white-space: nowrap; }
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
  .top { display: flex; align-items: center; justify-content: space-between; }
  .copy { flex: none; display: grid; place-items: center; width: 34px; height: 34px; padding: 0; border: none; border-radius: 50%;
          font-size: 16px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 13%, transparent); cursor: pointer; }
  .copy:hover { background: color-mix(in srgb, var(--c) 24%, transparent); }
  .fold i { width: 20px; text-align: center; font-style: normal; }
  .more:hover, .fold:hover { background: color-mix(in srgb, var(--sub) 10%, transparent); }
  @media (max-width: 480px) { .body { padding-left: 20px; } }
</style>
