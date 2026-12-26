<script>
  import { suggestions, instructions, ideaTitle } from './idees.js';
  let { task, idea = null } = $props();
  const items = $derived(idea ? [idea] : suggestions(task));
  const format = $derived(task.meta?.formatIdees);
  const note = $derived(instructions(task));
  const headings = {jeu:'🎭 Défi proposé',micro:'🎤 Question à poser',story:'📱 Story à publier',face:'🎬 Face cam à tourner',youtube:'▶️ Épisode proposé',montage:'✂️ Extrait à monter'};
  function bullets(text) {
    return text.split(/\n|(?<=[.!?])\s+(?!»)/u)
      .map(s=>s.trim().replace(/^(?:\d+[.)]|[-•*])\s+/, '')).filter(Boolean);
  }
  function steps(i) {
    const text = i.texte.replace(/^Un rôle, une réplique · \d+ — /,'');
    const opening = /^L’entretien impossible — (.+?\?)(.*)$/s.exec(text);
    if (format==='jeu' && opening) {
      return ['Joue le recruteur face à un volontaire.', 'Dis « '+opening[1]+' »', ...bullets(opening[2])];
    }
    const prefix = ideaTitle(i)+' — ';
    return bullets(text.startsWith(prefix) ? text.slice(prefix.length) : text);
  }
</script>

{#snippet list(lines)}
  <ul>{#each lines as line}<li>{line}</li>{/each}</ul>
{/snippet}
{#snippet plan(i)}
  {#if format==='jeu'}<strong>🎬 À jouer</strong>{/if}
  {#if i.texte!==ideaTitle(i)}{@render list(steps(i))}{/if}
  {#if format==='jeu'||format==='micro'}<strong>🎥 Avant de filmer, demande l’accord pour la prise de vue et la diffusion.</strong>{/if}
{/snippet}
{#if idea}
  {@render plan(idea)}
{:else}
  <section>
    {#if items.length}
      <strong>{headings[format] ?? '💡 Idée proposée'}</strong>
      <h3>{ideaTitle(items[0])}</h3>
      {@render plan(items[0])}
      {#if items.length>1}
        <details>
          <summary>💡 Autres idées ({items.length-1})</summary>
          {#each items.slice(1) as i (i.texte)}
            <details><summary>{ideaTitle(i)}</summary>{@render plan(i)}</details>
          {/each}
        </details>
      {/if}
    {/if}
    {#if note}
      <details open={!items.length}>
        <summary>📋 {format==='jeu'||format==='micro' ? 'Matériel et déroulé de la sortie' : 'Consignes du format'}</summary>
        {@render list(bullets(note))}
      </details>
    {/if}
  </section>
{/if}
<style>
 section{background:var(--soft);border-radius:14px;padding:12px 14px;margin:0 0 12px;overflow-wrap:anywhere}
 strong{display:block;font-size:13px;font-weight:650;color:var(--sub);margin:4px 0}
 h3{font-size:17px;line-height:1.28;margin:5px 0 12px}
 ul{list-style:disc;padding:0 0 0 18px;font-size:14px;line-height:1.45;margin:6px 0 12px}
 li{margin:6px 0;overflow-wrap:anywhere}
 details{border-top:1px solid var(--line)}
 details:first-child{border:0}
 summary{font-size:14px;cursor:pointer;font-weight:600;line-height:1.4;padding:11px 0}
</style>
