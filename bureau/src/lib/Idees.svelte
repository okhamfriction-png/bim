<script>
  // Cocher une tâche de contenu : ce qu'on a tourné, pris dans ses idées ou écrit sur le moment.
  // Comme Idees sur le téléphone (lib/idees.dart). Toutes les idées, avec leurs filtres : Carnet.svelte.
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import Fiche from './Fiche.svelte';
  import Ranger from './Ranger.svelte';
  import Rangee from './Rangee.svelte';
  import { onMount, untrack } from 'svelte';
  import { iconeIdee, rangerIdee } from './genres.js';
  import { suggestionsOn, themesOn } from './themes.js';
  import { touch } from './store.svelte.js';
  import { faceCam, appendIdea, sameIdea, writtenIdea, ideaTitle, suggestions } from './idees.js';
  import { sousIdee } from './trame.js';
  let { task, close, choose } = $props();
  let dialog;
  // Ce qui était prévu aujourd'hui est en tête, déjà coché.
  const planned = untrack(() => themesOn(task, new Date()));
  let videos = $state(untrack(() => (faceCam(task) ? suggestions(task).map(i=>i.texte).filter(x=>planned.includes(x)) : [])));
  const multi = $derived(faceCam(task));
  let all = $state(false);
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  let fresh = $state([]);
  let line = $state('');
  // Celle qu'on vient d'archiver : sa place, et de quoi revenir.
  let gone = $state.raw(null);
  const written = $derived(writtenIdea(task, line));
  const twin = $derived(sameIdea(task, line));
  const known = $derived(twin?.etat !== 'faite' ? '' : twin.realiseeLe ? 'Cette idée est déjà faite' : 'Cette idée est dans tes archives');
  const chosen = $derived([...new Set([...videos, ...(written ? [written] : [])])]);
  const list = $derived([...fresh.map(texte=>({texte})), ...suggestionsOn(task, new Date()).filter(i=>!fresh.includes(i.texte))]);
  const shown = $derived(multi || all ? list : list.slice(0,3));
  onMount(()=>dialog.showModal());
  function away(i, n) {
    videos = videos.filter(x=>x!==i.texte);
    gone = { n, back: rangerIdee(task, i) };
  }
  /** Une vidéo de plus dans la liste, déjà cochée ; le champ se vide pour la suivante. */
  function another() {
    if (!written) return;
    if (!sameIdea(task, written) && !fresh.includes(written)) fresh.push(written);
    if (!videos.includes(written)) videos.push(written);
    line = '';
  }
  function save() {
    const picked = multi ? chosen : written ? [written] : [];
    if (!picked.length) return;
    if (picked.map(x => appendIdea(task, x)).some(Boolean)) touch(task);
    choose(multi ? picked : picked[0]);
  }
</script>

{#snippet sujet(i)}
  {@const k = iconeIdee(i, task)}
  {@const sous = sousIdee(i, task)}
  {#if k}<Pastille {k} size={22} /> {/if}{ideaTitle(i)}{#if sous}<small>{sous}</small>{/if}
{/snippet}
{#snippet annuler()}<Rangee annuler={() => { gone.back(); gone = null; }} />{/snippet}

<dialog bind:this={dialog} aria-label="Choisir une idée" oncancel={close}>
  <header>
    <h2><Pastille t={task} /> {task.title}</h2>
    <button aria-label="Fermer les idées" onclick={close}>✕</button>
  </header>
  <!-- Ce qu'on a tourné n'était pas dans la liste : on l'écrit, et on valide. -->
  <form class="fresh" onsubmit={e=>{e.preventDefault(); multi ? another() : save()}}>
    <Icone k="lightbulb" c="#e9a217" />
    <input aria-label="Idée nouvelle" bind:value={line} placeholder="Idée nouvelle" autocapitalize="sentences"/>
    {#if multi && written}<button title="Ajouter une autre vidéo" aria-label="Ajouter une autre vidéo"><Icone k="add" /></button>{/if}
  </form>
  {#if known}<p class="known">{known}</p>{/if}
  <ul>
    {#each shown as i, n (i.texte)}
      {#if gone?.n === n}{@render annuler()}{/if}
      <li>
        {#if multi}
          <div class="row"><label><input type="checkbox" bind:group={videos} value={i.texte}/><span>{@render sujet(i)}</span></label>
            <!-- Écrite à l'instant, elle n'est pas encore dans la liste : la décocher suffit. -->
            {#if !fresh.includes(i.texte)}<Ranger onclick={() => away(i, n)} />{/if}</div>
        {:else}
          <details open={planned.includes(i.texte)}>
            <summary><span>{@render sujet(i)}</span><Ranger onclick={() => away(i, n)} /></summary>
            <Fiche {task} idea={i}/>
            <button class="action" onclick={()=>choose(i.texte)}>J’ai réalisé cette idée</button>
          </details>
        {/if}
      </li>
    {/each}
    {#if gone && gone.n >= shown.length}{@render annuler()}{/if}
  </ul>
  {#if !multi && list.length>3}
    <button onclick={()=>{all=!all; gone=null}}>{all ? 'Voir les trois premières' : 'Toutes les idées ('+list.length+')'}</button>
  {/if}
  <footer class="save">
    <button onclick={close}>Annuler</button>
    {#if multi}<button class="action" disabled={!chosen.length} onclick={save}>Enregistrer · {chosen.length} pt{chosen.length>1?'s':''}</button>
    {:else if written}<button class="action" onclick={save}>Enregistrer</button>
    {:else}<button onclick={()=>choose(null)}>Terminer sans archiver</button>{/if}
  </footer>
</dialog>

<style>
 dialog{width:min(94vw,520px);max-height:85dvh;margin:auto;padding:0 18px 16px;box-sizing:border-box;border:none;border-radius:20px;background:var(--card);color:var(--ink);overflow:auto;overscroll-behavior:contain}
 dialog::backdrop{background:#0007}
 header,footer,form{display:flex;align-items:center;gap:8px;justify-content:space-between}
 header{position:sticky;top:0;background:var(--card);padding:10px 0;z-index:1}
 h2{margin:0;font-size:18px;display:flex;align-items:center;gap:8px}
 button,input{font:inherit;font-size:13px;font-weight:650;color:inherit;background:var(--soft);border:1px solid var(--line);border-radius:12px;padding:8px 10px;min-height:40px}
 button,summary{cursor:pointer}
 input{flex:1;min-width:0;font-size:16px}
 button:disabled{opacity:.5}
 .action{background:var(--ink);color:var(--card)}
 ul{list-style:none;padding:0;margin:0}
 small{display:block;font-size:12.5px;line-height:1.35;color:var(--sub);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
 li{border-bottom:1px solid var(--line)}
 summary,.row{display:flex;align-items:center;gap:8px;min-height:48px;font-size:14px;line-height:1.45;overflow-wrap:anywhere}
 summary{padding:5px 0;box-sizing:border-box}
 summary::-webkit-details-marker{display:none}
 summary span,label span{flex:1;min-width:0}
 summary :global(.dot),label span :global(.dot){margin-right:6px;vertical-align:middle}
 label{flex:1;min-width:0;display:flex;align-items:center;gap:12px;min-height:48px;cursor:pointer}
 label input{flex:none;width:20px;height:20px;min-height:0;padding:0;accent-color:var(--ink)}
 .fresh{margin:2px 0 8px;font-size:19px}
 .known{color:var(--p0);font-size:13px;margin:0 0 8px}
 .save{position:sticky;bottom:0;padding:10px 0;margin-top:10px;background:var(--card)}
 details>button{margin-bottom:10px}
</style>
