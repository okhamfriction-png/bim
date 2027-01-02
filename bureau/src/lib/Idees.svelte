<script>
  // Cocher une tâche de contenu : ce qu'on a fait, pris dans ses idées ou écrit sur le moment. Une ligne par idée,
  // autant de cases qu'on veut. Comme Idees sur le téléphone (lib/idees.dart). Toutes les idées, avec leurs
  // filtres : Carnet.svelte.
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import Fiche from './Fiche.svelte';
  import Ranger from './Ranger.svelte';
  import Rangee from './Rangee.svelte';
  import { onMount, untrack } from 'svelte';
  import { iconeIdee, rangerIdee } from './genres.js';
  import { suggestionsOn, themesOn } from './themes.js';
  import { touch, unitPoints } from './store.svelte.js';
  import { faceCam, ideasCount, appendIdea, sameIdea, writtenIdea, ideaTitle, suggestions } from './idees.js';
  import { trameDite } from './trame.js';
  // `choose` reçoit les idées réalisées ; aucune : la tâche est faite sans idée.
  let { task, close, choose } = $props();
  let dialog;
  // Ce qui était prévu aujourd'hui est en tête, déjà coché.
  const planned = untrack(() => themesOn(task, new Date()));
  let ticked = $state(untrack(() => suggestions(task).map(i=>i.texte).filter(x=>planned.includes(x))));
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  let fresh = $state([]);
  let line = $state('');
  let open = $state(null); // l'idée lue en entier
  // Celle qu'on vient d'archiver : sa place, et de quoi revenir.
  let gone = $state.raw(null);
  const written = $derived(writtenIdea(task, line));
  const twin = $derived(sameIdea(task, line));
  const known = $derived(twin?.etat !== 'faite' ? '' : twin.realiseeLe ? 'Cette idée est déjà faite' : 'Cette idée est dans tes archives');
  const chosen = $derived([...new Set([...ticked, ...(written ? [written] : [])])]);
  const list = $derived([...fresh.map(texte=>({texte})), ...suggestionsOn(task, new Date()).filter(i=>!fresh.includes(i.texte))]);
  const pts = $derived(chosen.length * unitPoints(task));
  onMount(()=>dialog.showModal());
  function away(i, n) {
    ticked = ticked.filter(x=>x!==i.texte);
    gone = { n, back: rangerIdee(task, i) };
  }
  /** Une idée de plus dans la liste, déjà cochée ; le champ se vide pour la suivante. */
  function another() {
    if (!written) return;
    if (!sameIdea(task, written) && !fresh.includes(written)) fresh.unshift(written);
    if (!ticked.includes(written)) ticked.push(written);
    line = '';
  }
  function save() {
    const picked = chosen;
    if (!picked.length) return;
    if (picked.map(x => appendIdea(task, x)).some(Boolean)) touch(task);
    choose(picked);
  }
</script>

{#snippet annuler()}<Rangee annuler={() => { gone.back(); gone = null; }} />{/snippet}

<dialog bind:this={dialog} aria-label="Choisir ses idées" oncancel={close}>
  <header>
    <h2><Pastille t={task} /> {task.title}</h2>
    <button aria-label="Fermer les idées" onclick={close}>✕</button>
  </header>
  <!-- Ce qu'on a fait n'était pas dans la liste : on l'écrit, une idée après l'autre. -->
  <form class="fresh" onsubmit={e=>{e.preventDefault(); another()}}>
    <Icone k="lightbulb" c="#e9a217" />
    <input aria-label="Idée nouvelle" bind:value={line} placeholder="Idée nouvelle" autocapitalize="sentences"/>
    {#if written}<button title="En ajouter une autre" aria-label="En ajouter une autre"><Icone k="add" /></button>{/if}
  </form>
  {#if known}<p class="known">{known}</p>{/if}
  <ul>
    {#each list as i, n (i.texte)}
      {@const k = iconeIdee(i, task)}
      {@const whole = open === i.texte}
      {#if gone?.n === n}{@render annuler()}{/if}
      <li>
        <div class="row">
          <label><input type="checkbox" bind:group={ticked} value={i.texte}/>{#if k}<Pastille {k} size={22} />{/if}<span class:whole>{ideaTitle(i)}</span></label>
          <!-- Écrite à l'instant, elle n'est pas encore dans la liste : la décocher suffit. -->
          {#if !fresh.includes(i.texte)}
            {#if i.texte.length > 58 || trameDite(i)}
              {@const dit = whole ? 'Replier' : 'Lire en entier'}
              <button class="more" title={dit} aria-label={dit} aria-expanded={whole} onclick={() => (open = whole ? null : i.texte)}><Icone k={whole ? 'expand_less' : 'expand_more'} /></button>
            {/if}
            <Ranger onclick={() => away(i, n)} />
          {/if}
        </div>
        {#if whole}<Fiche {task} idea={i}/>{/if}
      </li>
    {/each}
    {#if gone && gone.n >= list.length}{@render annuler()}{/if}
  </ul>
  <footer class="save">
    <button onclick={close}>Annuler</button>
    {#if !chosen.length && !faceCam(task)}<button onclick={()=>choose([])}>Terminer sans idée</button>
    {:else}<button class="action" disabled={!chosen.length} onclick={save}>{ideasCount(task)
      ? `Enregistrer · ${pts} pt${pts>1?'s':''}` : `Continuer · ${chosen.length} idée${chosen.length>1?'s':''}`}</button>{/if}
  </footer>
</dialog>

<style>
 dialog{width:min(94vw,520px);max-height:85dvh;margin:auto;padding:0 18px 16px;box-sizing:border-box;border:none;border-radius:20px;background:var(--card);color:var(--ink);overflow:auto;overscroll-behavior:contain}
 dialog::backdrop{background:#0007}
 header,footer,form{display:flex;align-items:center;gap:8px;justify-content:space-between}
 header{position:sticky;top:0;background:var(--card);padding:10px 0;z-index:1}
 h2{margin:0;font-size:18px;display:flex;align-items:center;gap:8px}
 button,input{font:inherit;font-size:13px;font-weight:650;color:inherit;background:var(--soft);border:1px solid var(--line);border-radius:12px;padding:8px 10px;min-height:40px}
 button{cursor:pointer}
 input{flex:1;min-width:0;font-size:16px}
 button:disabled{opacity:.5}
 .action{background:var(--ink);color:var(--card)}
 ul{list-style:none;padding:0;margin:0}
 li{border-bottom:1px solid var(--line)}
 .row{display:flex;align-items:center;min-height:42px;font-size:14px;line-height:1.45}
 label{flex:1;min-width:0;display:flex;align-items:center;gap:10px;min-height:42px;cursor:pointer}
 label span{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
 label span.whole{white-space:normal;overflow-wrap:anywhere}
 .more{flex:none;width:34px;height:38px;min-height:0;display:grid;place-items:center;padding:0;border:0;background:none;color:var(--sub);font-size:19px}
 label input{flex:none;width:20px;height:20px;min-height:0;padding:0;accent-color:var(--ink)}
 .fresh{margin:2px 0 8px;font-size:19px}
 .known{color:var(--p0);font-size:13px;margin:0 0 8px}
 .save{position:sticky;bottom:0;padding:10px 0;margin-top:10px;background:var(--card)}
</style>
