<script>
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import Fiche from './Fiche.svelte';
  import GenresIdee from './GenresIdee.svelte';
  import { onMount, tick, untrack } from 'svelte';
  import { genreDe, genreIdee, iconeIdee, noterIdee, changerGenre } from './genres.js';
  import { suggestionsOn, themesOn } from './themes.js';
  import { app, touch, repeats } from './store.svelte.js';
  import { faceCam, ideas, appendIdea, cleanIdea, sameIdea, writtenIdea, ideaTitle, ideaLine, archivedIdeas, suggestions, restoreIdea } from './idees.js';
  let { task = null, close, choose = null } = $props();
  let dialog;
  // Ce qui était prévu aujourd'hui est en tête, déjà coché.
  const planned = untrack(() => (task ? themesOn(task, new Date()) : []));
  let videos = $state(untrack(() => (faceCam(task) ? suggestions(task).map(i=>i.texte).filter(x=>planned.includes(x)) : [])));
  const multi = $derived(faceCam(task));
  let history = $state(false);
  let all = $state(false);
  // L'idée qui s'écrit : dans quel groupe, son texte, sa catégorie, ce qui manque.
  let into = $state(null);
  let draft = $state('');
  let genre = $state(null);
  let missing = $state('');
  // La dernière rangée : l'écran y va, et elle s'éclaire un instant.
  let placed = $state('');
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  let fresh = $state([]);
  let line = $state('');
  const written = $derived(task && writtenIdea(task, line));
  const known = $derived(task && sameIdea(task, line)?.etat === 'faite');
  const chosen = $derived([...new Set([...videos, ...(written ? [written] : [])])]);
  const tasks = $derived(task ? [task] : app.doc.tasks.filter(t => !t.deleted && !t.meta?.apercuIdees &&
    (ideas(t).length || (t.meta?.formatIdees && (repeats(t) || t.status==='todo'))))
    .sort((a,b)=>a.priority-b.priority || a.rank-b.rank));
  const groups = $derived(tasks.map(t=>({t, list:history ? archivedIdeas(t)
    : [...fresh.map(texte=>({texte})), ...(task ? suggestionsOn(t, new Date()) : suggestions(t)).filter(i=>!fresh.includes(i.texte))]})));
  const total = $derived(groups.reduce((sum,g)=>sum+g.list.length,0));
  onMount(()=>dialog.showModal());
  async function show(t, texte) {
    placed = t.id+'|'+texte;
    await tick();
    dialog.querySelector('.placed')?.scrollIntoView({block:'center', behavior:'smooth'});
  }
  /** « YouTube » les prend toutes : là, c'est à lui de dire laquelle. */
  function start(t) {
    const g = genreDe(t);
    into = t.id; draft = ''; missing = ''; genre = g === 'youtube' ? null : g;
    tick().then(() => dialog.querySelector('.add input')?.focus());
  }
  function add(t) {
    const texte = cleanIdea(draft);
    missing = !texte ? 'Écris ton idée' : !genre ? 'Choisis sa catégorie' : '';
    if (missing) return;
    const ou = noterIdee(texte, genre, t);
    if (!ou) { missing = 'Déjà dans tes idées'; return; }
    into = null;
    show(ou, texte);
  }
  function sort(t, texte, g) {
    const ou = changerGenre(texte, g, t);
    if (ou.id !== t.id) show(ou, texte);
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

{#snippet sujet(i, t)}
  {@const k = iconeIdee(i, t)}
  {#if k}<Pastille {k} size={22} /> {/if}{ideaTitle(i)}{#if ideaLine(i)}<small>{ideaLine(i)}</small>{/if}
{/snippet}

<dialog bind:this={dialog} aria-label={task ? 'Choisir une idée' : 'Idées'} oncancel={close}>
  <header>
    <h2>{#if task}<Pastille t={task} /> {task.title}{:else}<Icone k="lightbulb" c="#e9a217" /> Idées{/if}</h2>
    <button aria-label="Fermer les idées" onclick={close}>✕</button>
  </header>
  {#if task}
    <!-- Ce qu'on a tourné n'était pas dans la liste : on l'écrit, et on valide. -->
    <form class="fresh" onsubmit={e=>{e.preventDefault(); multi ? another() : save()}}>
      <Icone k="lightbulb" c="#e9a217" />
      <input aria-label="Idée nouvelle" bind:value={line} placeholder="Idée nouvelle" autocapitalize="sentences"/>
      {#if multi && written}<button title="Ajouter une autre vidéo" aria-label="Ajouter une autre vidéo"><Icone k="add" /></button>{/if}
    </form>
    {#if known}<p class="known">Cette idée est déjà faite</p>{/if}
  {:else}
    <nav>
      <button aria-pressed={!history} onclick={()=>history=false}>Idées</button>
      <button aria-pressed={history} onclick={()=>history=true}>Archives</button>
    </nav>
  {/if}
  {#if !total && !task}<p>{history ? 'Aucune idée archivée.' : 'Aucune idée disponible.'}</p>{/if}
  {#each groups as g (g.t.id)}
    {#if !task && (g.list.length || !history)}
      <h3><Pastille t={g.t} size={26} /> {g.t.title} · {g.list.length}</h3>
    {/if}
    <ul class:multi>
      {#each (task && !multi && !all ? g.list.slice(0,3) : g.list) as i (i.texte)}
        <li class:placed={placed === g.t.id+'|'+i.texte}>
          {#if multi}
            <label><input type="checkbox" bind:group={videos} value={i.texte}/><span>{@render sujet(i, g.t)}</span></label>
          {:else}
          <details open={!!task && planned.includes(i.texte)}>
            <summary>{@render sujet(i, g.t)}</summary>
            <Fiche task={g.t} idea={i}/>
            {#if history}
              <button onclick={()=>{restoreIdea(g.t,i.texte);touch(g.t)}}>Remettre dans les idées</button>
            {:else if task}
              <button class="action" onclick={()=>choose(i.texte)}>J’ai réalisé cette idée</button>
            {:else}
              <GenresIdee genre={genreIdee(i, g.t)} choisir={(x) => sort(g.t, i.texte, x)} />
            {/if}
          </details>
          {/if}
        </li>
      {/each}
    </ul>
    {#if task && !multi && g.list.length>3}
      <button onclick={()=>all=!all}>{all ? 'Voir les trois premières' : 'Toutes les idées ('+g.list.length+')'}</button>
    {/if}
    {#if !history && !task}
      {#if into === g.t.id}
        <form class="add" onsubmit={e=>{e.preventDefault();add(g.t)}}>
          <input aria-label="Idée de vidéo" bind:value={draft} oninput={()=>missing=''} placeholder="Idée de vidéo" autocapitalize="sentences"/>
          <GenresIdee {genre} choisir={(x) => { genre = x; missing = ''; }} />
          {#if missing}<p class="known" role="alert">{missing}</p>{/if}
          <footer><button type="button" onclick={()=>into=null}>Annuler</button><button class="action">Ajouter</button></footer>
        </form>
      {:else}
        <button class="plus" onclick={()=>start(g.t)}>＋ Ajouter une idée</button>
      {/if}
    {/if}
  {/each}
  {#if multi}
    <footer class="save">
      <button onclick={close}>Annuler</button>
      <button class="action" disabled={!chosen.length} onclick={save}>Enregistrer · {chosen.length} pt{chosen.length>1?'s':''}</button>
    </footer>
  {:else if task}
    <footer class="save"><button onclick={close}>Annuler</button>
      {#if written}<button class="action" onclick={save}>Enregistrer</button>
      {:else}<button onclick={()=>choose(null)}>Terminer sans archiver</button>{/if}</footer>
  {/if}
</dialog>

<style>
 dialog{width:min(94vw,520px);max-height:85dvh;margin:auto;padding:0 18px 16px;box-sizing:border-box;border:none;border-radius:20px;background:var(--card);color:var(--ink);overflow:auto;overscroll-behavior:contain}
 dialog::backdrop{background:#0007}
 header,nav,footer,form{display:flex;align-items:center;gap:8px;justify-content:space-between}
 header{position:sticky;top:0;background:var(--card);padding:10px 0;z-index:1}
 h2,h3{margin:0;font-size:18px;display:flex;align-items:center;gap:8px}
 h3{margin:18px 0 4px;font-size:15px}
 button,input{font:inherit;font-size:13px;font-weight:650;color:inherit;background:var(--soft);border:1px solid var(--line);border-radius:12px;padding:8px 10px;min-height:40px}
 button,summary{cursor:pointer}
 input{flex:1;min-width:0;font-size:16px}
 button:disabled{opacity:.5}
 nav button{flex:1}
 [aria-pressed=true],.action{background:var(--ink);color:var(--card)}
 ul{list-style:none;padding:0;margin:0}
 small{display:block;font-size:12.5px;line-height:1.35;color:var(--sub);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
 details[open]>summary small{display:none}
 label span{min-width:0}
 li{border-bottom:1px solid var(--line);padding-bottom:2px}
 summary{display:block;font-size:14px;line-height:1.45;padding:11px 0;overflow-wrap:anywhere}
 summary::-webkit-details-marker{display:none}
 summary::after{content:'＋';float:right;color:var(--sub)}
 details[open]>summary::after{content:'−'}
 .plus{border:0;background:none;color:var(--sub);padding-left:0}
 .add{display:block;padding:12px;margin:8px 0;border-radius:16px;background:var(--soft)}
 .add input{width:100%;box-sizing:border-box;background:var(--card);margin-bottom:8px}
 summary :global(.dot),label span :global(.dot){margin-right:6px;vertical-align:middle}
 .placed{border-radius:12px;animation:placed 1.8s ease-in}
 @keyframes placed{from{background:color-mix(in srgb,var(--accent) 24%,transparent)}to{background:transparent}}
 p{white-space:pre-line;overflow-wrap:anywhere;font-size:14px;line-height:1.5;margin:0 0 12px;color:var(--sub)}
 .multi{list-style:none;padding:0}
 .fresh{margin:2px 0 8px;font-size:19px}
 .known{color:var(--p0);font-size:13px;margin:0 0 8px}
 label{display:flex;align-items:center;gap:12px;min-height:48px;font-size:14px;cursor:pointer;overflow-wrap:anywhere}
 label input{flex:none;width:20px;height:20px;min-height:0;padding:0;accent-color:var(--ink)}
 .save{position:sticky;bottom:0;padding:10px 0;background:var(--card)}
 footer{margin-top:10px}
 li details>button{margin-bottom:10px}
</style>
