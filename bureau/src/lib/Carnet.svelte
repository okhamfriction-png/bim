<script>
  // Toutes les idées de vidéo, au même endroit : où va la vidéo (Short, Story, Micro-trottoir, YouTube), puis, pour un short,
  // de quelle sorte. Chacune s'archive d'un clic, au bout de sa ligne. Comme CarnetIdees sur le téléphone
  // (lib/carnet_idees.dart).
  import { onMount, tick } from 'svelte';
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import Plus from './Plus.svelte';
  import Fiche from './Fiche.svelte';
  import GenresIdee from './GenresIdee.svelte';
  import Ranger from './Ranger.svelte';
  import Rangee from './Rangee.svelte';
  import { LOOKS } from './icones.js';
  import { lookOf } from './types.js';
  import { GENRES_IDEE, FORMATS_IDEES, formatDe, carnetsIdees, carnetPour, genreDe, genreIdee, noterIdee, changerGenre, rangerIdee } from './genres.js';
  import { touch } from './store.svelte.js';
  import { priorityOf, score, inTrash, putBackIdea, trashIdea, cleanIdea, sameIdea, ideaTitle, archivedIdeas, suggestions } from './idees.js';
  import { ideaOf } from './themes.js';
  import { sousIdee } from './trame.js';
  let { close } = $props();
  let dialog, liste = $state();
  let view = $state(0);
  const archives = $derived(view !== 0);
  let prio = $state(null);
  function change({t,i},p){
    gone=null;
    if(p===null) trashIdea(t,i);
    else {
      const {ordreIdee,...rest}=i;
      putBackIdea(t,{...rest,priorite:p});
    }
    touch(t);
  }
  // Le filtre (FORMATS_IDEES), puis sa précision (GENRES_IDEE) ; rien, c'est tout.
  let format = $state(null);
  let genre = $state(null);
  // L'idée qui s'écrit : son texte, sa catégorie, ce qui manque.
  let adding = $state(false);
  let draft = $state('');
  let kind = $state(null);
  let missing = $state('');
  // La dernière posée : l'écran y va, et elle s'éclaire un instant. Une face cam s'ouvre sur sa trame.
  let placed = $state('');
  let writing = $state('');
  // Celle qu'on vient de ranger : sa place, dans quel sens, et de quoi revenir.
  let gone = $state.raw(null);

  const key = (x) => x.t.id + '|' + x.i.texte;
  const when = ({ i }) => i.corbeilleLe ?? i.realiseeLe ?? i.rangeeLe ?? '';
  const carnets = $derived(carnetsIdees());
  const live = $derived(carnets.flatMap((t) => suggestions(t).map((i) => ({ t, i, g: genreIdee(i, t) }))).sort((a,b)=>score(a.i)-score(b.i)));
  // La dernière archivée d'abord.
  const old = $derived(carnets.flatMap((t) => archivedIdeas(t).map((i) => ({ t, i, g: genreIdee(i, t) })))
    .sort((a, b) => when(b).localeCompare(when(a))));
  const trash=$derived(old.filter(x=>inTrash(x.i)));
  const kept=$derived(old.filter(x=>!inTrash(x.i)));
  const every = $derived(view===2 ? trash : archives ? kept : live);
  const keeps = (g) => !format || (genre ? g === genre : FORMATS_IDEES[format][2].includes(g));
  const visible = $derived(every.filter(x=>keeps(x.g)));
  const list=$derived(visible.filter(x=>prio===null||priorityOf(x.i)===prio));
  const count = (genres) => every.filter((x) => genres.includes(x.g)).length;
  // Archiver la dernière d'une sorte ne fait pas bouger les filtres : la liste reste sous la souris.
  const kinds = $derived(FORMATS_IDEES.short[2].filter((g) => [...live, ...old].some((x) => x.g === g)));
  // Le filtre dit déjà la catégorie : pas de redite.
  const told = $derived(!!format && (format !== 'short' || !!genre));

  onMount(() => dialog.showModal());
  function filter(f, g = null) {
    format = f; genre = g; gone = null; placed = '';
    liste?.scrollTo(0, 0);
  }
  async function show(t, texte, g) {
    gone = null; view=0; prio=null;
    // Elle a changé de place : le filtre la suit.
    if (!keeps(genreIdee(ideaOf(t, texte), t))) { format = formatDe(g); genre = null; }
    placed = t.id + '|' + texte;
    await tick();
    dialog.querySelector('.placed')?.scrollIntoView({ block: 'center', behavior: 'smooth' });
  }
  function start() {
    adding = !adding; draft = ''; missing = '';
    kind = genre ?? (format === 'short' ? null : format);
    if (adding) tick().then(() => dialog.querySelector('.add input')?.focus());
  }
  function add() {
    const texte = cleanIdea(draft);
    missing = !texte ? 'Écris ton idée' : !kind ? 'Choisis sa catégorie' : '';
    if (missing) return;
    const de = carnets.find((t) => genreDe(t) === 'youtube') ?? carnets.find((t) => genreDe(t)) ?? carnets[0];
    const t = noterIdee(texte, kind, de);
    if (!t) { missing = sameIdea(carnetPour(kind, de), texte)?.etat === 'faite' ? 'Déjà dans tes archives' : 'Déjà dans tes idées'; return; }
    adding = false;
    const g = genreIdee(ideaOf(t, texte), t);
    writing = g === 'face' ? t.id + '|' + texte : '';
    show(t, texte, g);
  }
  function sort(t, texte, g) { show(changerGenre(texte, g, t), texte, g); }
  function away({ t, i }, n) { gone = { n, ressortie: archives, back: rangerIdee(t, i) }; }
</script>

{#snippet filtre(nom, k, c, n, on, choisir)}
  <button class="f" class:on style="--c: {c}" aria-pressed={on} onclick={choisir} title={nom}><i><Icone {k} /> <b>{n}</b></i>{nom}</button>
{/snippet}
{#snippet annuler()}<Rangee ressortie={gone.ressortie} annuler={() => { gone.back(); gone = null; }} />{/snippet}

<dialog bind:this={dialog} aria-label="Idées" oncancel={close}>
  <header>
    <Icone k="lightbulb" c="#e9a217" />
    <nav>
      <button aria-pressed={!archives} onclick={() => { view=0; prio=null; filter(format, genre); }}>Idées {live.length}</button>
      <button aria-pressed={view===1} onclick={() => { view=1; prio=null; filter(format, genre); }}>Archives {kept.length}</button>
      <button aria-pressed={view===2} onclick={()=>{view=2;prio=null;filter(format,genre)}}>Corbeille {trash.length}</button>
    </nav>
    <span></span>
    {#if carnets.length}<Plus tip="Ajouter une idée" color="#e9a217" onclick={start} />{/if}
    <button class="x" aria-label="Fermer les idées" onclick={close}>✕</button>
  </header>
  <div class="filtres" role="group" aria-label="Filtrer les idées">
    {@render filtre('Tout', 'apps', 'var(--ink)', every.length, !format, () => filter(null))}
    {#each Object.entries(FORMATS_IDEES) as [k, [nom, look, genres]] (k)}
      {@render filtre(nom, look, LOOKS[look].color, count(genres), format === k, () => filter(k))}
    {/each}
  </div>
  {#if format === 'short' && kinds.length > 1}
    <div class="sortes" role="group" aria-label="Quelle sorte de short">
      <button class:on={!genre} style="--c: var(--ink)" aria-pressed={!genre} onclick={() => filter('short')}>Tous</button>
      {#each kinds as g (g)}
        {@const [nom, look] = GENRES_IDEE[g]}
        <button class:on={genre === g} style="--c: {LOOKS[look].color}" aria-pressed={genre === g} onclick={() => filter('short', g)}>
          <Icone k={look} c={LOOKS[look].color} /> {nom} {count([g])}</button>
      {/each}
    </div>
  {/if}
  {#if !archives}
    <nav class="priorites" aria-label="Priorités">
      {#each [0,1,2,3,4] as p}
        <button aria-pressed={prio===p} onclick={()=>{prio=prio===p?null:p;filter(format,genre)}}>P{p} · {visible.filter(x=>priorityOf(x.i)===p).length}</button>
      {/each}
    </nav>
  {/if}
  {#if adding}
    <form class="add" onsubmit={(e) => { e.preventDefault(); add(); }}>
      <input aria-label="Idée de vidéo" bind:value={draft} oninput={() => (missing = '')} placeholder="Idée de vidéo" autocapitalize="sentences" />
      <GenresIdee genre={kind} choisir={(x) => { kind = x; missing = ''; }} />
      {#if missing}<p class="known" role="alert">{missing}</p>{/if}
      <footer><button type="button" onclick={() => (adding = false)}>Annuler</button><button class="action">Ajouter</button></footer>
    </form>
  {/if}
  <ul bind:this={liste}>
    {#each list as x, n (key(x))}
      {@const sous = sousIdee(x.i, x.t)}
      {#if gone?.n === n}{@render annuler()}{/if}
      <li class:placed={placed === key(x)}>
        <details open={writing === key(x)}>
          <summary>
            {#if !archives}<b class="prio" data-n={priorityOf(x.i)}>P{priorityOf(x.i)}</b>{/if}
            {#if !told}<Pastille k={x.g ? GENRES_IDEE[x.g][1] : lookOf(x.t)} size={28} />{/if}
            <span>{ideaTitle(x.i)}{#if sous}<small>{sous}</small>{/if}</span>
            <Ranger archivee={archives} onclick={() => away(x, n)} />
          </summary>
          <div class="sortes">
            {#if !archives}
              {#each [0,1,2,3,4] as p}<button class:on={priorityOf(x.i)===p} style="--c:var(--ink)" onclick={()=>change(x,p)}>P{p}</button>{/each}
            {/if}
            {#if view!==2}<button onclick={()=>change(x,null)}>Mettre à la corbeille</button>
            {:else}<small>{x.i.realiseeLe?'Réalisée':'Écartée'} le {when(x)}</small>{/if}
          </div>
          <Fiche task={x.t} idea={x.i} ecrire={writing === key(x)} />
          {#if !archives}<GenresIdee genre={x.g} choisir={(g) => sort(x.t, x.i.texte, g)} />{/if}
        </details>
      </li>
    {/each}
    {#if gone && gone.n >= list.length}{@render annuler()}{/if}
    {#if !list.length}<li class="vide">{view===2?'Corbeille vide':archives ? 'Aucune idée archivée' : 'Aucune idée ici'}</li>{/if}
  </ul>
</dialog>

<style>
  .priorites{margin-top:8px}.priorites button{flex:1;padding:4px 1px}
  .prio{font-size:12px;padding:5px;border-radius:8px;color:#202634;background:#e1e4e9}
  .prio[data-n="0"]{background:#ffd6d6}.prio[data-n="1"]{background:#ffe2bf}
  .prio[data-n="2"]{background:#dae7ff}.prio[data-n="3"]{background:#e6def6}
  @media(max-width:500px){header{flex-wrap:wrap}header nav{width:100%;order:4}header nav button{flex:1;padding:4px 1px}}

  dialog { width: min(94vw, 560px); height: 85dvh; margin: auto; padding: 0 18px; box-sizing: border-box; border: none; border-radius: 20px;
           background: var(--card); color: var(--ink); overflow: hidden; }
  dialog[open] { display: flex; flex-direction: column; }
  dialog::backdrop { background: #0007; }
  header { flex: none; display: flex; align-items: center; gap: 8px; padding: 12px 0; font-size: 21px; }
  header > span { flex: 1; }
  button, input { font: inherit; color: inherit; }
  button { cursor: pointer; }
  nav { display: flex; padding: 3px; border-radius: 12px; background: var(--soft); border: 1px solid var(--line); }
  nav button { min-height: 32px; padding: 4px 12px; border: 0; border-radius: 9px; background: none; font-size: 13.5px; font-weight: 700; color: var(--sub); }
  nav [aria-pressed=true] { background: var(--ink); color: var(--card); }
  .x { width: 36px; height: 36px; border: 0; border-radius: 50%; background: none; font-size: 16px; }
  .x:hover { background: var(--soft); }
  .filtres { flex: none; display: flex; gap: 6px; }
  .f { flex: 1; min-width: 0; padding: 0; border: 0; background: none; display: flex; flex-direction: column; align-items: center; gap: 4px;
       font-size: 12px; font-weight: 600; color: var(--sub); white-space: nowrap; }
  .f i { width: 100%; height: 42px; display: flex; align-items: center; justify-content: center; gap: 5px; border-radius: 12px; font-style: normal;
         font-size: 17px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 13%, transparent); transition: background .15s; }
  .f b { font-size: 15px; font-weight: 900; color: var(--ink); }
  .f:hover i { background: color-mix(in srgb, var(--c) 24%, transparent); }
  .f.on { color: var(--ink); font-weight: 850; }
  .f.on i { background: var(--c); color: #fff; }
  .f.on b { color: inherit; }
  .f.on:first-child i { color: var(--card); }
  .sortes { flex: none; display: flex; flex-wrap: wrap; gap: 6px; margin-top: 10px; }
  .sortes button { padding: 6px 11px; border: 1.5px solid var(--line); border-radius: 99px; background: none; font-size: 13px; font-weight: 700; }
  .sortes .on { border-color: var(--c); background: color-mix(in srgb, var(--c) 20%, transparent); font-weight: 850; }
  ul { flex: 1; min-height: 0; margin: 8px -18px 0; padding: 0 18px 14px; list-style: none; overflow: auto; overscroll-behavior: contain; }
  li { border-bottom: 1px solid var(--line); }
  summary { display: flex; align-items: center; gap: 11px; min-height: 50px; padding: 5px 0; box-sizing: border-box; font-size: 14px; font-weight: 600;
            line-height: 1.4; cursor: pointer; overflow-wrap: anywhere; }
  summary::-webkit-details-marker { display: none; }
  summary span { flex: 1; min-width: 0; }
  small { display: block; font-size: 12.5px; font-weight: 400; line-height: 1.35; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  details[open] > summary small { display: none; }
  .vide { padding: 28px 0; border: 0; text-align: center; font-size: 14px; color: var(--sub); }
  .add { flex: none; padding: 12px; margin: 12px 0 0; border-radius: 16px; background: var(--soft); }
  .add input { width: 100%; min-height: 42px; padding: 8px 11px; box-sizing: border-box; border: 1px solid var(--line); border-radius: 12px;
               background: var(--card); font-size: 16px; margin-bottom: 8px; }
  .add footer { display: flex; justify-content: space-between; margin-top: 10px; }
  .add footer button { min-height: 40px; padding: 8px 14px; border: 1px solid var(--line); border-radius: 12px; background: var(--card); font-size: 13px; font-weight: 650; }
  .add .action { background: var(--ink); color: var(--card); }
  .known { margin: 0; font-size: 13px; color: var(--p0); }
  .placed { border-radius: 12px; animation: placed 1.8s ease-in; }
  @keyframes placed { from { background: color-mix(in srgb, var(--accent) 24%, transparent); } to { background: transparent; } }
  @media (max-width: 430px) { dialog { padding: 0 14px; } ul { margin: 8px -14px 0; padding: 0 14px 14px; } .f { font-size: 11px; } nav button { padding: 4px 9px; } }
</style>
