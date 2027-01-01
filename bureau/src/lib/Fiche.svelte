<script>
  // Une tâche de contenu dépliée : ses idées, un sujet et une ligne chacune. Le détail d'une idée et les
  // consignes du format sont là, repliés. Même fiche que lib/fiche.dart.
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Ranger from './Ranger.svelte';
  import Trame from './Trame.svelte';
  import { iconeIdee, rangerIdee } from './genres.js';
  import { instructions, ideaTitle } from './idees.js';
  import { suggestionsOn } from './themes.js';
  import { aTrame, sousIdee } from './trame.js';
  // `ecrire` : sa trame s'ouvre tout de suite, prête à remplir.
  let { task, idea = null, ecrire = false, said = () => {} } = $props();
  const items = $derived(idea ? [idea] : suggestionsOn(task, new Date()));
  const format = $derived(task.meta?.formatIdees);
  const note = $derived(instructions(task));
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
  {#if format==='jeu'}<strong><Icone k="theatre" /> À jouer</strong>{/if}
  {#if i.texte!==ideaTitle(i)}{@render list(steps(i))}{/if}
  {#if aTrame(i, task)}<Trame t={task} {i} {ecrire} />{/if}
  {#if format==='jeu'||format==='micro'}<strong><Icone k="video" /> Avant de filmer, demande l’accord pour la prise de vue et la diffusion.</strong>{/if}
{/snippet}
{#snippet ligne(i)}
  {@const k = iconeIdee(i, task)}
  {@const sous = sousIdee(i, task)}
  <details class="idee"><summary><span>{#if k}<Pastille {k} size={22} /> {/if}{ideaTitle(i)}{#if sous}<small>{sous}</small>{/if}</span>
    <Ranger onclick={() => said('Idée archivée', rangerIdee(task, i))} /></summary>{@render plan(i)}</details>
{/snippet}
{#if idea}
  {@render plan(idea)}
{:else}
  <section>
    {#each items.slice(0,3) as i (i.texte)}{@render ligne(i)}{/each}
    {#if items.length>3}
      <details>
        <summary><Icone k="lightbulb" c="#e9a217" /> Autres idées ({items.length-3})</summary>
        {#each items.slice(3) as i (i.texte)}{@render ligne(i)}{/each}
      </details>
    {/if}
    {#if note}
      <details open={!items.length}>
        <summary><Icone k="checklist" /> {format==='jeu'||format==='micro' ? 'Matériel et déroulé de la sortie' : 'Consignes du format'}</summary>
        {@render list(bullets(note))}
      </details>
    {/if}
  </section>
{/if}
<style>
 section{background:var(--soft);border-radius:14px;padding:12px 14px;margin:0 0 12px;overflow-wrap:anywhere}
 strong{display:block;font-size:13px;font-weight:650;color:var(--sub);margin:4px 0}
 small{display:block;font-size:12.5px;font-weight:400;line-height:1.35;color:var(--sub);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
 details[open]>summary small{display:none}
 ul{list-style:disc;padding:0 0 0 18px;font-size:14px;line-height:1.45;margin:6px 0 12px}
 li{margin:6px 0;overflow-wrap:anywhere}
 details{border-top:1px solid var(--line)}
 details:first-child{border:0}
 summary :global(.dot){margin-right:6px;vertical-align:middle}
 .idee summary{display:flex;align-items:center;gap:8px;padding:5px 0}
 .idee summary::-webkit-details-marker{display:none}
 .idee summary span{flex:1;min-width:0}
 summary{font-size:14px;cursor:pointer;font-weight:600;line-height:1.4;padding:11px 0}
</style>
